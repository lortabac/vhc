# Chez pin spikes

Checks done when the project pins its Chez version (spec §8.8). Not part
of `make ci`. S07 adds its own sections here.

## Primitive tables (§14 item 6)

`prims-diff.ss` compares the exports of a Chez with the tables of
`checker/prims/chez.scm`. It imports only `(chezscheme)`, needs no
`build/`, and runs from the repo root. Always run it with `--script`
under `timeout`: piping forms into the REPL can loop on a broken pipe.

    timeout 300 scheme --script spikes/chez-pin/prims-diff.ss list
    timeout 300 scheme --script spikes/chez-pin/prims-diff.ss check

- `list`: one line per export, `LIB NAME KIND MASK`, tab separated and
  sorted. LIB is `(chezscheme)`, `(scheme)`, `(chezscheme csv7)`,
  `(scheme csv7)` or an `(rnrs …)` library; KIND is proc or syntax
  (`value` for a non-procedure, which does not happen today); MASK is
  `procedure-arity-mask`. Two header lines give the version and the
  `(scheme-environment)` count.
- `check`: the table names are exported, the counts of every signature
  are accepted by the arity mask, and every `r6rs:X` twin of a table name
  is in the table. It prints the number of table names and of `r6rs:`
  exports, and exits 1 on a problem. With no argument the script runs
  both modes.

To compare two Chez versions:

    timeout 300 OLD --script spikes/chez-pin/prims-diff.ss list > build/old.txt
    timeout 300 NEW --script spikes/chez-pin/prims-diff.ss list > build/new.txt
    diff build/old.txt build/new.txt

`check` reads the table with its own copy of the §2.3 grammar, so it can
drift from `(checker sigs)`. `tests/unit/prims.ss` is the real test.

### Result: Chez 10.3.0 against 10.4.1 (the pinned one)

| change | names |
|---|---|
| new, in `(chezscheme)` and `(scheme)` | `char-indic-break-property` (mask 2), `cost-center-name` (mask 2), `current-errno-source` (mask 3, a parameter) |
| removed | none |
| arity | `make-cost-center`: mask 1 to 3 (an optional name) |
| `(rnrs …)` libraries | no change; 57 `r6rs:` names in both |
| syntax keywords | no change |

1712 names in `(scheme-environment)` on 10.3.0, 1715 on 10.4.1. None of
the new names is in the tables or used, so the tables and
`tests/unit/prims.ss` are unchanged. `check` exits 0 on both versions.
(The 10.4.0 release notes do not add the `flfma` flonum procedures:
those are 10.5.0.)

## Micro-benchmarks (§8.1, §8.2, §8.5, §8.10, §12 req. 1)

`micro.ss` times small loops and measures object sizes. `micro.sh` runs
it and adds the process rows:

    timeout 600 sh spikes/chez-pin/micro.sh SCHEME [SCRATCH]

About 30 s per binary. SCRATCH defaults to `build/spikes/chez-pin`; it
gets `micro.out` (the rows of `micro.ss`) and `micro.time`
(`/usr/bin/time`). Nothing else is written: the library is compiled in
memory by `load`, no `.so`. stdout is TSV: `H key value` rows first
(chez, date, binary, cpu), then rows `tag chez value min max unit runs
note`. Exit 1 is a wrong loop result (or, on 10.3.0, a wrong size),
exit 2 a bad setup (no `--optimize-level 3`, bad `MICRO_N` /
`MICRO_RUNS`).

- `MICRO_CPU=N` runs on CPU N (`taskset -c N`). Off by default. The
  2026-11 feasibility runs were pinned to CPU 2
  (`docs/feasibility-check.md`). This machine mixes core types, and in
  the T01 review CPU 2, 10 and 20 gave loop times up to about 2× apart
  (under load). The reference run pinned (`MICRO_CPU=0`,
  `THREADS_CPUS=0-3`; see *Pinning*).
- `MICRO_N` (iterations, default 10⁸) and `MICRO_RUNS` (counted rounds,
  default 5) are for development only. The reference run uses the
  defaults.

### Rows

| Row | Spec | Old value (10.3) | What it measures |
|---|---|---|---|
| `micro.loop-empty` | — | — | the loop below with an `eq?` test: the overhead |
| `micro.thunk-parent` | §8.2 l. 3497 (§8.1 l. 3426 relies on it) | 1.4 ns | `thunk?`, a check on the non-sealed parent type |
| `micro.thunk-sealed` | same | 1.2 ns | `thunk2?`, a sealed type |
| `micro.update-off` | §8.2 l. 3658 | 3.6 ns ("off") | a trivial thunk evaluated: no claim, no update list |
| `micro.update-claim` | same | 3.6 ns ("off") | the same with the blackhole claim, no update list |
| `micro.update-on` | same | 7.2 ns | the full §8.2 entry and update |
| `micro.update-*-gc`, `-gc-count` | — | — | GC real time per iteration (part of the row) and collections per run |
| `micro.arity-direct` | §8.5 l. 3798 | 0.25 s | 10⁸ calls of an unknown procedure |
| `micro.arity-mask` | same | 0.54 s | the same, checked with `procedure-arity-mask` |
| `micro.arity-code-mask` | same | 0.47 s | checked with `#%$code-arity-mask` of `#%$closure-code` |
| `micro.arity-record` | same | 0.82 s | a sealed record `fun` (`arity`, `proc`), arity checked |
| `size.thunk-1fv/2fv/3fv` | §8.10 l. 4153 | 32 / 32 / 48 | thunk records, 1–3 free variables |
| `size.double`, `size.just`, `size.pair` | same | 16 each | a flonum, a 1-field record, a pair |
| `size.tuple3` | same | 32 | a 3-field record |
| `size.chr-term-cell` | §12 req. 1 l. 4593 | 64 | the old YCHR list cell: a `term` record (functor, argument vector) holding `(vector H T)` |
| `compat.*` | as the `micro.*` row | as above | the same loops in top-level style (see *Reconstruction*) |
| `micro.process-wall/cpu/rss` | — | — | the whole run: wall, user + sys, max RSS (D117) |

The stage file says "§8.1 l. 3497": that line is in §8.2 (the Layout
paragraph). §8.1 l. 3426 ("`thunk?` checks the common parent record
type … inlined by Chez") relies on it.

### Method

- The `micro.*` rows are in a library, `(chez-pin micro)`, compiled at
  `optimize-level 3` (checked at start, else exit 2). In a library the
  record predicates and accessors are inlined, as §8.1 says.
- Inputs the compiler cannot know: `k = (length (command-line))`;
  inputs are built at run time into vectors; the procedure under test is
  fetched with `(vector-ref cell 0)` every iteration. A test on a
  loop-invariant record is hoisted (0.34 ns per iteration in a probe),
  so the tested object changes every iteration.
- Loop shape: `(let loop ([i 0] [acc 0]) (if (fx= i N) acc (loop (fx+ i 1) (fx+ acc BODY))))`,
  N = 10⁸ for every row.
- Every loop returns `acc`, checked against a closed form (exit 1 on a
  mismatch). So `cp0` cannot drop the loop.
- Code placement moves a sub-ns loop by up to about 0.3 ns: in the T01
  review, two identical copies of the parent loop ran at 0.70 and
  0.95 ns. So each predicate and arity loop is written three times
  (Note [Loop copies] in `micro.ss`). cp0 inlines the copies into
  `main`, so they are consecutive, separate code objects (Chez does not
  merge identical code). The row is over all copies: `runs` is 15
  (3 copies × 5 rounds).
  The update loops are long enough (3–9 ns) to have one copy.
- One warm-up round (not counted), then 5 counted rounds. Inside a
  round every copy of every row of a group runs in turn, copy-major
  (empty-a, parent-a, sealed-a, empty-b, …), so drift is spread.
  `(collect)` before each timed run. Clock:
  `(current-time 'time-monotonic)`. The row gives the median, min and
  max.
- ns rows are elapsed / N; arity rows are seconds per 10⁸ calls.
- Loop overhead is not subtracted: the old numbers look like whole
  iterations, and §8.2 calls 3.6 → 7.2 "an upper bound". GC time is in
  the update rows; the `-gc` rows say how much (`sstats-difference` of
  `(statistics)` around the run).
- The input patterns are fixed (period 2, one target procedure), so the
  branch predictor always wins. A best case.

**What is resolvable here.** A difference under about 0.3 ns between
two predicate medians is noise in this sandbox, even with the copies.
For such sub-ns gaps the minimum is the telling number. The arity rows
are steadier: single loops (round 1) moved by about 0.02 s per 10⁸,
but with the copies the minimums are steady to about 0.003 s across
runs.

Per row (body, then the check on `acc`):

- `loop-empty`: `(if (eq? (vector-ref v (fxand i 1023)) x0) 1 0)`, `x0`
  = element 0. `acc` = ⌈N / 1024⌉.
- `thunk-parent` / `thunk-sealed`: `v` has 1024 records, a `thunk2` at
  even indices and a `just` at odd ones, so the rtd test sees both a hit
  and a miss. Body `(if (P (vector-ref v (fxand i 1023))) 1 0)`, P is
  `thunk?` or `thunk2?`. `acc` = ⌈N / 2⌉.
- `update-off` / `update-claim` / `update-on`: each iteration makes
  `(make-thunk1 code i)` (`code` from a vector, `(lambda (t fv) fv)`),
  stores it in a box vector, reads it back and does
  `(if (thunk? x) (force x) x)`. `force` is fetched from a vector, so it
  is an out-of-line call into the runtime (D77). `acc` = N(N−1)/2.
  - `off`: read `code`; `#f` → `s1`; else call `(code t s1)`, then
    `s1 := v`, `code := #f`. No claim, no update list.
  - `claim`: `#f` → `s1`; `procedure?` → `code := blackhole`, call,
    `s1 := v`, `code := #f`. No update list, no state test.
  - `on`: as `force-thunk` in `spikes/feasibility/ss/rt.sls`: claim
    (`code := blackhole`), read `fv1`, `s1 := upd-head`, `upd-head := t`,
    call; then read the state, pop `upd-head`, `s1 := v`, `code := #f`,
    and test the state with `eq?` against the blackhole.
- `arity-*`: `f = (lambda (x) (fx+ x k))`, fetched every iteration.
  `direct`: `(f i)`. `mask`: `(if (fxbit-set? (procedure-arity-mask f) 1) (f i) (slow f i))`.
  `code-mask`: the same with `(#%$code-arity-mask (#%$closure-code f))`.
  `record`: `w` fetched, `(if (fx= (fun-arity w) 1) ((fun-proc w) i) (slow w i))`.
  `slow` raises an error. `acc` = N(N−1)/2 + N·k.
- `compat.*`: the same bodies with `=` and `+` (generic), and
  predicates and accessors defined at top level. One copy each.

Sizes: all static things (record types, `code`, the symbol
`prelude__.`) exist first; then `(collect (collect-maximum-generation))`,
then `(compute-size OBJ 0)` on a freshly made object with fixnum fields
(which add 0). Generation 0 counts only the fresh object. Without the
collect `compute-size` also counts the record type: a thunk reads 880
bytes. On 10.3.0 a size other than the spec's exits 1 (the spec's sizes
were measured there, so the method is broken); on another version it is
a warning on stderr and the row is kept (a finding).

`expand/optimize` probe (one-off, not committed), the parent and sealed
loops in a `let` at `optimize-level 3`, on both versions: the output is
the same. `thunk?` becomes `(#3%record? x '#<record type chez-pin:thunk>)`,
`thunk2?` becomes `(#3%$sealed-record? x '#<record type chez-pin:thunk2>)`,
both inside the loop. In the top-level style `c-thunk?` stays a call of
the top-level variable, and `+` is `#3%+`. The review's probe
(`build/review-t01/eo2-*.out`) adds: `fun-arity` and `fun-proc` are
unchecked `$object-ref`s, the code-mask primitives are inlined, and
`procedure-arity-mask` stays a primitive call.

### Reconstruction of the old numbers

The 2026-11 scripts behind the old numbers are lost. We rebuilt the
loops from the spec's text. Sizes match exactly. With the library
style the times do not:

- parent and sealed checks: about 0.6–0.8 ns here, against 1.4 / 1.2.
  The gap between them is at the noise floor: the best copy of parent
  is about 0.1 ns over the best sealed copy on both versions (minimums
  0.63–0.65 against 0.52–0.53 ns over four runs), and the medians vary
  in sign. Not a measurable cost: the parent check stays "free in
  practice".
- `update-on`: about 8.5 ns in the sandbox (reference run: 7.8 ns on
  10.4.1, 7.7 on 10.3.0), close to the old 7.2 but higher,
  while every other rebuilt row is faster than the old one. The old
  runs were on the same CPU model, so this is one more sign that the old
  script was different.
- arity: direct < record < code-mask < mask on both versions:
  about 0.09 / 0.11 / 0.12 / 0.19 s here (minimums over four runs
  0.091–0.093 / 0.106–0.107 / 0.120–0.121 / 0.191–0.192; the review's
  copy probe:
  0.068–0.073 / 0.078–0.095 / 0.104–0.106 / 0.170–0.204), against
  0.25 / 0.82 / 0.47 / 0.54 s in the same order. So the record wrapper
  is cheaper than both mask checks, about 15–35% over a direct call
  in the sandbox runs (reference run: 14% on both versions).
  The old order had it slowest. This bench measures **only the call
  path**: the wrapper also costs one more object (16+ bytes) per
  function value or PAP, its allocation, and unwrapping at Scheme
  interop. None of that is here, so this is not "the wrapper is free".

The spec's "off" (3.6 ns) has two readings:

1. no claim, no update list (`update-off`, about 3.1–3.6 ns here). Our
   first guess, because the number is close; weak evidence, since the
   other rebuilt rows do not match in absolute terms;
2. the claim and the writes, without the update list (`update-claim`,
   about 4.9–5.5 ns). §8.2 l. 3657 says the 3.6 → 7.2 cost is
   "maintaining the update list and checking the state at update", and
   `docs/feasibility-check.md` lists "update list, state test,
   blackholing" as separate costs. Both point to this reading.

The differences, for "update list + state test":

- reading 2: on − claim = 3.2 ns (10.3.0) and 3.6 ns (10.4.1). That
  matches the old on − off of 3.6 ns, one more point for reading 2;
- reading 1: on − off = 5.0–5.3 ns. It also includes the claim, the
  `procedure?` test and a write barrier, which the sentence does not
  put on the update list.

T07 took reading 2 (§8.2: 4.5 → 7.8 ns, D182).

What the old scripts probably were (we are not sure): top-level code.
The `compat.*` rows test this, but they change two things at once:
predicates and accessors called out of line, **and** generic `=`/`+`
(with `fxand` kept). They reproduce the old absolute values of the
parent and sealed checks (about 1.4–1.7 ns), but not the old gap
(0.05–0.1 ns here, 0.2 old). The arity rows get the old order (direct <
code-mask < mask < record), at a quarter to a half of the old values.

The library style is what generated code looks like (§8.1: "inlined by
Chez"), so the `micro.*` rows are the ones that count. The §8.5 order
change holds on 10.3.0 too: it comes from the method, not the version.

### Sandbox numbers

2026-11-20, AMD Ryzen AI 9 HX 370 (24 threads), Linux
7.2.13-100.fc43, master 07649e2 plus this task, not pinned. Other jobs
were running (load average 4–6). Medians (min–max for the noisy rows).
Relative only (D117); the spec takes the human's reference run (T06b).

| Row | Spec (10.3) | 10.3.0 | 10.4.1 |
|---|---|---|---|
| `micro.loop-empty` | — | 0.441 ns (0.438–0.498) | 0.638 ns (0.474–0.641) |
| `micro.thunk-parent` | 1.4 ns | 0.685 ns (0.652–1.296) | 0.749 ns (0.651–0.855) |
| `micro.thunk-sealed` | 1.2 ns | 0.731 ns (0.527–0.979) | 0.576 ns (0.532–0.729) |
| `micro.update-off` | 3.6 ns | 3.595 ns | 3.157 ns |
| `micro.update-claim` | 3.6 ns | 5.446 ns | 4.877 ns |
| `micro.update-on` | 7.2 ns | 8.626 ns | 8.456 ns |
| `micro.update-off/claim/on-gc` | — | 0.059 / 0.062 / 0.064 ns | 0.040 / 0.049 / 0.059 ns |
| `micro.update-*-gc-count` | — | 381 | 381 |
| `micro.arity-direct` | 0.25 s | 0.095 s | 0.093 s |
| `micro.arity-mask` | 0.54 s | 0.195 s | 0.192 s |
| `micro.arity-code-mask` | 0.47 s | 0.122 s | 0.121 s |
| `micro.arity-record` | 0.82 s | 0.108 s | 0.107 s |
| `compat.thunk-parent` | 1.4 ns | 1.524 ns | 1.685 ns |
| `compat.thunk-sealed` | 1.2 ns | 1.443 ns | 1.578 ns |
| `compat.arity-direct` | 0.25 s | 0.116 s | 0.119 s |
| `compat.arity-mask` | 0.54 s | 0.210 s | 0.230 s |
| `compat.arity-code-mask` | 0.47 s | 0.127 s | 0.129 s |
| `compat.arity-record` | 0.82 s | 0.252 s | 0.253 s |
| `size.thunk-1fv/2fv/3fv` | 32 / 32 / 48 | 32 / 32 / 48 | 32 / 32 / 48 |
| `size.double/just/pair` | 16 / 16 / 16 | 16 / 16 / 16 | 16 / 16 / 16 |
| `size.tuple3` | 32 | 32 | 32 |
| `size.chr-term-cell` | 64 | 64 | 64 |

GC is under 1% of the update rows: the thunks die young, so the 381
minor collections per run are cheap.

The whole run: 29.8 s wall, 29.7 s user + sys, 47 MB max RSS on
10.3.0; 29.4 s, 29.4 s, 47 MB on 10.4.1.

In this run the sealed median came out above parent on 10.3.0 and below
it on 10.4.1; the minimums put parent about 0.1 ns over sealed on both.
The gap is at the noise floor on both versions, so the pin changes
nothing here.

## Packaging and start-up (§9.1, §14 item 1)

`gen-program.ss` writes the synthetic program; `package.sh` builds it in
every packaging and times each step and each start-up:

    timeout 3000 sh spikes/chez-pin/package.sh SCHEME [SCRATCH [LIBS FUNS]]

Default 200 × 300, the spec's size: about 3–4 min per binary (a Long
run). `LIBS=4 FUNS=10` is the small mode (about 30 s). Everything goes
to `SCRATCH/package/VERSION` (removed first, so don't run two at once
with the same SCRATCH and version; `TMPDIR` points inside it, for gcc).
stdout is TSV as in *Micro-benchmarks*: `H` rows (chez, date, binary,
threaded, cpu, libs, funs, kdir, kernel, batch, fast-batch, runs,
long-runs), then the rows. Exit 1 is a failed check or step, exit 2 a
bad setup.

- `MICRO_CPU=N` pins every child to CPU N, as `micro.sh`.
- `PKG_RUNS` (default 5): counted rounds of the fast steps and the
  start-ups. `PKG_LONG_RUNS` (default 3): of compile and vfasl.
  `PKG_BATCH` (default 10): runs per timed batch. `PKG_FAST_BATCH`
  (default 100): the same for concat and embed.

`gen-program.ss LIBS FUNS DIR` alone writes `lNNN.ss`, `run.ss`,
`main.ss`, `boot-main.ss`, `expect`, and for T03 `module.ss` (one
`(synth module)` library form of FUNS functions) with `module.expect`
(the value of `(fE 7)`). `LIBS = 0` is the trivial program.
`package.ss` holds the in-process steps (`compile`, `compile-inspector`,
`compile-defaults`, `boot`, `vfasl`, `info`); `standalone-main.c` is the
C main.

### Rows

| Row | Spec | Old value (10.3) | What it measures |
|---|---|---|---|
| `pkg.gen` | — | — | `gen-program.ss`, one run |
| `pkg.compile`, `-process`, `-cpu`, `-rss` | — (S6 input) | — | in-process compile of all libraries, `run`, `main`, `boot-main`; then the whole process (wall, user + sys, max RSS) |
| `size.objects` | §9.1 l. 4276, §14 item 1 l. 4673, H10 l. 304 | 7.4 MB | sum of the library `.so` |
| `size.objects-all` | — | — | the same plus `run.so` and `main.so` |
| `check.size` | — | — | `size.objects` in 7.0–7.8 ×10⁶ bytes, only at 200 × 300; a warning, never fatal |
| `pkg.concat`, `-rss`, `size.dev` | §9.1 l. 4277 | 0.007 s | `printf` of the `#!` line + `cat` of the objects |
| `pkg.shebang`, `pkg.shebang-program` | §9.1 l. 4249, D86 | pass | the `#!` file runs with args (one with a space) and passes the exit code; the same with `--program` |
| `pkg.boot-file` (ms), `-rss`, `size.boot` | §9.1 l. 4277, D64 | 0.050 s | in-process `make-boot-file` (petite as base) |
| `pkg.boot-file-process` | same | 0.050 s | a whole `scheme` process doing one `make-boot-file` |
| `pkg.embed`, `-rss` | same | 0.010 s | `ld -r -b binary petite.boot prog.boot` |
| `pkg.cmain` | — | — | `gcc -O2 -c standalone-main.c`, once ("prebuilt", not in the sum) |
| `pkg.link`, `-rss`, `size.standalone` | same | 0.044 s | the gcc link below |
| `pkg.standalone` | §9.1, D64 l. 4931 | 0.104 s | sum of the boot-file, embed and link medians |
| `pkg.standalone-process` | same | 0.104 s | the same with `pkg.boot-file-process` |
| `pkg.standalone-check` | — | pass | the standalone runs with args and exit code |
| `pkg.vfasl`, `-rss`, `size.vfasl-boot` | §14 item 1 | 12.7 s, 63 MB | in-process `vfasl-convert-file` of `prog.boot` |
| `pkg.vfasl-inspector`, `-rss`, `size.objects-inspector`, `size.boot-inspector`, `size.vfasl-inspector-boot`, `pkg.vfasl-inspector-check` | — | — | the same with inspector information on |
| `pkg.vfasl-defaults`, … (the same six) | — | — | the same with Chez's default settings (`optimize-level 0`, inspector information on, `fasl-compressed`) |
| `start.trivial-dev/-boot/-standalone` | §14 item 1 | 0.02–0.04 s | the trivial program |
| `start.dev`, `start.standalone` | §14 item 1, H10 l. 304 (budget 0.5 s, D100) | 0.4 s | the 200 × 300 program |
| `start.boot` | — | — | `scheme -b prog.boot`: a boot packaging that 10.3.0 can run too |
| `start.boot-vfasl`, `start.standalone-vfasl` | §14 item 1 | 0.23 s | after vfasl |

Each `start.X` has `-entry` (ms) and `-rss` (KiB). On 10.3.0
(`/usr/bin/scheme`) every row that needs the static kernel is `n/a`:
Fedora's package has no `libkernel.a` or `scheme.h`. `pkg.embed` runs
there (it needs only `ld` and `petite.boot`).

Resolution: `/usr/bin/time` has a 10 ms step, so a batch row is
precise to 10 ms / batch: 0.1 ms for concat and embed (batch 100),
1 ms for link and the start-ups (batch 10), 10 ms for
`pkg.boot-file-process` and the compile process rows (one run). The
in-process rows use the monotonic clock (ns).

### Method

- **The program.** Library `(synth lNNN)` has `(define (f0 x) x)` and
  `(define (fj x) (if (fx< x j) (f{j-1} (fx+ x 1)) (fx- x j)))`: a call
  chain cp0 cannot fold. `(synth run)` imports the last exported
  function of every library and `main` calls each once, so every library
  is invoked at start-up. `main` prints the args, the sum and
  `entry-ms`, and returns 10 + the number of args. The expected output
  is computed by the generator from the definition of f, not from the
  compiled code; every start-up run is checked (exit 13, the value line).
- **The shape is a calibration.** fj is not exported when j mod 7 is 0
  or 3, so about 2 in 7 functions are local. We picked this to land on
  the spec's 7.4 MB: an export costs about 110 bytes of object, a local
  function about 24. With every function exported 200 × 300 is
  8.6–9.5 MB. The 2026-11 generator is lost, so this is not its shape.
- **Compile settings:** `optimize-level 3`, no inspector information, no
  procedure source information, `compile-imported-libraries #f`. Objects
  are `fasl-compressed` (Chez's default).
- **Sizes** move a little between runs: the SCRATCH path ends up in the
  objects, and even with the same path two runs differed by up to
  about 20 bytes in small mode and 371 bytes (0.05%) at 20 × 300
  (likely gensym names, compressed). Under 0.2% at full size.
- **Packagings.** dev: `#!SCHEME --script` + the library objects,
  `run.so`, `main.so` (a `compile-program` object). boot: the library
  objects, `run.so` and `boot-main.so` (which sets `scheme-start`) in
  `make-boot-file` with `petite` as base, run as `scheme -b prog.boot`.
  standalone: petite.boot and prog.boot embedded, and

      gcc -o standalone main.o boots.o KDIR/libkernel.a KDIR/liblz4.a \
        KDIR/libz.a -lncurses -ltinfo -lm -ldl -lpthread -rdynamic

  `-rdynamic` so `foreign-entry` finds symbols in the executable
  (§9.1). It is the normal kernel, not the curses-free one §9.1 wants.
  `standalone-main.c` checks `Skernel_version()` against `VERSION`,
  registers both boot files with `Sregister_boot_file_bytes`, then
  `Sbuild_heap` and `Sscheme_start`. The vfasl standalone embeds the
  vfasl `prog.boot` (petite.boot unchanged).
- **`pkg.standalone`** adds the in-process `make-boot-file` to the
  process walls of `ld` and gcc. That is what `vhc` will do: it makes
  the boot file inside its own process and runs the linker as a child.
  `pkg.standalone-process` is the other reading (see *Reconstruction*).
- **KDIR** (the kernel dir) is the directory of the binary with symlinks
  resolved, if it holds `petite.boot`; else
  `<prefix>/lib/csv<v>/<mt>` or `lib64` (Fedora), prefix being two
  levels above SCHEME. Both installs here hit the first rule
  (`bin/scheme` is a symlink into `lib{,64}/csv<v>/ta6le`).
- **Timing.** In-process steps use `(current-time 'time-monotonic)`
  after a `collect`, one warm-up round, then the counted rounds. Compile
  is one warm-up process and then fresh ones, since a second compile in
  the same process finds the libraries loaded. Shell steps (`cat`,
  `ld`, gcc link) and start-ups are timed in batches: one
  `/usr/bin/time` around a `sh` loop, value = wall / batch (see
  *Resolution* above). RSS is `%M` of the batch, which is the largest
  run. Start-ups: one warm-up round, then `PKG_RUNS` rounds; in each
  round every row runs one batch in turn, so drift is spread over the
  rows.
- **Two start-ups.** `start.X` is the whole process, start to exit.
  `start.X-entry` is `(real-time)` at `main`'s entry. Chez's clock
  starts in `S_stats_init`, which `Sbuild_heap` calls (`c/scheme.c`)
  after the boot files are registered. So `-entry` leaves out exec,
  ld.so, `Sscheme_init`, argument parsing and the boot-file search: it
  undercounts D100's "process start to the entry of `main`" by a few ms
  (whole minus entry is about 4 ms here, exit included). `start.X` is
  the upper bound.

### Reconstruction of the old numbers

The 2026-11 scripts are lost; this is a rebuild from the spec's text.
What the old numbers measured is a guess in places:

- "7.4 MB of object code": taken as the library `.so` sum in 10⁶ bytes.
  The `#!` file and the boot file are within about 1% of it.
- The old start-ups (0.4 s, 0.02–0.04 s) were probably whole-process
  wall, as `start.X`. `docs/feasibility-check.md` §1.4 timed its
  programs with hyperfine, pinned (`taskset -c 2`), so we guess the same
  here. A cross-check: §1.4's empty program took 36–39 ms, and
  `start.trivial-dev` is about 40 ms here.
- "boot file 0.050 s": in-process `make-boot-file` only copies the
  objects: 1.6 ms at 20 × 300, so about 0.016 s at full size. A
  `scheme -q` process doing one `make-boot-file` is 0.04–0.05 s in small
  mode (start-up included), which is the old number. So the old row
  likely timed a process: `pkg.boot-file-process` checks it at full
  size.
- "embedding 0.010 s", "static link 0.044 s": taken as `ld` and the gcc
  link, without the C main's compile (the spec says "prebuilt"). At
  20 × 300 embed is 0.003–0.007 s and the link 0.026–0.088 s (the
  higher numbers under load). The link is mostly a fixed cost (0.028 s
  in small mode). Whether they reproduce the old numbers can only be
  read from the full run.
- "concatenation 0.007 s": taken as a shell `cat`.
- The old standalone ran on 10.3.0, so it used a source-built 10.3.0
  with `libkernel.a` (§8.8's build). That build is gone, hence `n/a`.
- vfasl 12.7 s / 63 MB is not reproduced. The old run grew the file
  8.5× and took 12.7 / 7.4 ≈ 1.7 s per MB of objects. Here (20 × 300):
  - our settings: 2.6× and about 0.3–0.8 s per MB (0.21–0.61 s for
    0.73 MB, the high one under load);
  - inspector information on: 3.6× and about 0.4–0.5 s per MB;
  - Chez's defaults (`optimize-level 0` too): 3.4× and about 0.5 s
    per MB.
  None of them comes near 8.5×. `fasl-compressed #f` was not tried.
- Start-up at 200 × 300, from the 20 × 300 rows (cost per library times
  200, plus the trivial program): dev about 0.12 s, boot and standalone
  about 0.19–0.20 s. Per library, boot and standalone cost about twice
  dev (maybe the heap compaction after the boot files). All are under
  the old 0.4 s and H10's 0.5 s, but dev and standalone differ.

The outcome at full size is in `reference.tsv` (`pkg.*`, `start.*`,
`size.*` rows, both versions) and in spec §9.1 and §14 item 1.

### Sandbox numbers

2026-11-20, same machine as *Micro-benchmarks*, not pinned, load
average 4–7 (other jobs). Small mode on both binaries and one 20 × 300
run on 10.4.1. Full-size numbers: `sandbox.tsv` (relative) and
`reference.tsv` (the spec's, §9.1, §14 item 1). Relative only (D117).

| Row | 4 × 10, 10.3.0 | 4 × 10, 10.4.1 | 20 × 300, 10.4.1 |
|---|---|---|---|
| `pkg.compile` | 0.020 s | 0.010 s | 0.953 s |
| `pkg.compile-rss` | 47 MB | 47 MB | 56 MB |
| `size.objects` | 22,073 | 22,090 | 728,850 |
| `size.dev` / `size.boot` | 27,906 / 28,404 | 27,965 / 28,429 | 736,509 / 736,973 |
| `pkg.concat` | 0.0011 s | 0.0008 s | 0.0046 s |
| `pkg.boot-file` | 0.072 ms | 0.059 ms | 1.623 ms |
| `pkg.boot-file-process` | 0.050 s | 0.040 s | 0.100 s |
| `pkg.embed` | 0.0027 s | 0.0029 s | 0.0074 s |
| `pkg.link` | n/a | 0.028 s | 0.088 s |
| `pkg.standalone` / `-process` | n/a | 0.031 / 0.071 s | 0.097 / 0.195 s |
| `size.standalone` | n/a | 3,287,168 | 3,995,712 |
| `pkg.vfasl` / `size.vfasl-boot` | 0.004 s / 36,546 | 0.003 s / 36,512 | 0.611 s / 1,947,436 |
| `pkg.vfasl-rss` | 47 MB | 47 MB | 139 MB |
| `pkg.vfasl-inspector` / size | 0.005 s / 53,441 | 0.004 s / 53,397 | 0.551 s / 3,671,276 |
| `size.objects-inspector` | 28,533 | 28,524 | 1,016,658 |
| `pkg.vfasl-defaults` / size | 0.006 s / 54,238 | 0.006 s / 54,243 | 0.526 s / 3,752,054 |
| `size.objects-defaults` | 29,748 | 29,748 | 1,100,132 |
| `start.trivial-dev` / `-boot` / `-standalone` | 0.043 / 0.029 / n/a s | 0.041 / 0.027 / 0.029 s | 0.043 / 0.029 / 0.027 s |
| `start.dev` | 0.041 s | 0.042 s | 0.051 s |
| `start.boot` | 0.029 s | 0.028 s | 0.045 s |
| `start.standalone` | n/a | 0.029 s | 0.044 s |
| `start.boot-vfasl` / `start.standalone-vfasl` | 0.030 / n/a s | 0.029 / 0.027 s | 0.039 / 0.040 s |
| `start.dev-entry` / `start.standalone-entry` | 39 ms / n/a | 39 / 28 ms | 47 / 41 ms |
| `start.dev-rss` / `start.standalone-rss` | 47 MB / n/a | 47 / 33 MB | 47 / 47 MB |

An earlier 20 × 300 run (load 15–40, before these fixes) gave compile
0.73 s, link 0.026 s, vfasl 0.21 s and the same start-ups within 3 ms:
the steps that run gcc and the vfasl are the noisiest here. Sizes match
on both versions to within that run-to-run noise. 20 × 300 is 0.73 MB, so
200 × 300 should be about 7.3 MB (in the `check.size` range). The dev
start-up has a 38–40 ms floor: `--script` loads the whole `scheme.boot`.

## Threaded compile (§10.7, §9.1)

`threads.ss` runs units of compile work in one process, in the main
thread or on forked threads; `threads.sh` runs every setup of the
§10.7 table as fresh processes:

    timeout 1800 sh spikes/chez-pin/threads.sh SCHEME [SCRATCH [COMPILES [FUNS]]]

Default 40 compiles per unit, 300 functions (the spec's): about 3–5 min
per binary (a Long run). `COMPILES=2` is the small mode (about 12 s).
Everything goes to `SCRATCH/threads/VERSION` (removed first): the
module in `gen/`, every run's output in `raw/<setup>.<round>[.<proc>]`
(round 0 is the warm-up), the per-row values in `log/`. stdout is TSV
as in *Micro-benchmarks*: `H` rows (chez, date, binary, threaded, cpu,
funs, compiles, units, runs, nproc, load-start, `load-round-N` before
each round, load-end), then the rows. Exit 1 is a failed check or run, exit 2 a bad setup.

- `THREADS_RUNS` (default 5): counted rounds, after one warm-up round.
- `THREADS_CPUS=LIST` runs every child under `taskset -c LIST`, the
  same for every setup. Off by default. See *The machine* below for
  which CPUs to give it.
- `MICRO_CPU` is ignored (the `H cpu` row says so): one CPU would make
  the table meaningless. Ignored rather than refused, so `run-all.sh`
  can still export it.

### Rows

Each setup X has these rows (median, min, max over the counted runs):

| Row | What |
|---|---|
| `threads.X` | whole-process wall (`/usr/bin/time %e`), s: the main value |
| `-inproc` | the timed region inside `threads.ss`, s |
| `-cpu` | user + sys (`/usr/bin/time`) |
| `-pcpu` | `time-process` difference over the region |
| `-rss` | max RSS, KiB |
| `-gc-count`, `-gc-cpu`, `-gc-real` | `sstats` differences over the region |
| `-gc-share` | gc-real / inproc, % |
| `-alloc` | MB allocated in the region: about the same in every setup, more means extra work |
| `-live` | heap after a full collect (`collect-maximum-generation`) at the end, MB |
| `-busy` | threaded setups only: mean over the threads of thread CPU / thread wall, % (T04's candidate (0); GC counts in it, see *Method*) |

| Setup | Spec | Old value (10.3) |
|---|---|---|
| `seq`: 4 units in the main thread | §10.7 l. 4558 | 11.9 s |
| `seq-fork`: 4 units in a row on one forked thread | — (added) | — |
| `thr4`: 4 units on 4 threads | l. 4559 | 7.2 s |
| `seq-trip64`: as `seq`, `collect-trip-bytes` 64 MB | l. 4560 | 10.3 s |
| `thr4-trip64` | l. 4561 | 5.1 s |
| `proc4`: 4 processes of 1 unit, started together | l. 4562 | 3.4 s |
| `proc1`: one such process | l. 4562 | 3.1 s |
| `weak-1`, `weak-2`, `weak-8`: N units on N threads | — (for T04) | — |

`proc4` sums its GC rows, `-pcpu`, `-alloc`, `-live` and `-rss` over
the 4 processes (`-rss-max` is the largest); `-inproc` is the longest
of the 4 regions and `-gc-share` is the sum of gc-real over the sum of
the regions. `threads.weak-4` is `threads.thr4` (the same runs, not run
twice).

Ratio rows, from the medians of the main values (unit `x`):

| Row | Spec | Old value |
|---|---|---|
| `threads.speedup-thr4` = seq / thr4 | §10.7, D39 l. 4906 | 1.65 (11.9 / 7.2) |
| `threads.speedup-thr4-fork` = seq-fork / thr4 | — | — |
| `threads.speedup-thr4-trip64` = seq-trip64 / thr4-trip64 | same | 2.0 (10.3 / 5.1) |
| `threads.speedup-proc4` = seq / proc4 | same | ≈ 3.5 (11.9 / 3.4) |
| `threads.trip-saving` = 1 − seq-trip64 / seq, % | §9.1 l. 4228 | 13% (1 − 10.3 / 11.9) |
| `threads.weak-eff-N` = weak-1 / weak-N | — | ideal 1 |

`threads.checks` is pass or fail, with the number of checked compiles
of the counted runs in the runs column (the warm-up's are checked too,
through the exit code). D119 l. 4986 and §11's `-threaded` row
l. 4582 are context: T04 reads these rows.

### Method

- **The unit.** `gen-program.ss 0 FUNS DIR` writes `module.ss` (one
  `(synth module)` library form) and `module.expect`. Unit U is the
  form with only the name changed, to `(synth mU)`, compiled COMPILES
  times with `(compile form (interaction-environment))`, under the same
  name. Each compile replaces the library of the one before: checked on
  both versions (a library compiled again under the same name, already
  invoked, gives the new code, no error). Units running at the same
  time never share a name (`install-library` would race on the uid).
- **Replaced libraries are kept.** The live heap after a full collect
  grows by about 0.21 MB per compile, the same in `seq` and `thr4` and
  on both versions (4 units: 18.4 MB at COMPILES 2, 25.2 at 10, 33.7
  at 20, on 10.3.0; 10.4.1 is 0.2 MB higher). Likely the old
  descriptor, kept on the interned uid's property list (syntax.ss).
  So memory grows with COMPILES (at 40 about 50 MB live, an
  extrapolation), but by the same amount in every in-process setup:
  it is not a bias between them. The processes hold only their own
  unit's.
- **Settings**, set inside each thread with `parameterize` and checked:
  `optimize-level 3`, no inspector information, no procedure source
  information. `collect-trip-bytes` is global: set in main before the
  fork.
- **The check.** After each compile, in the same thread (csug: compiled
  code runs only in the thread that made it, or its children),
  `(fE 7)` is called through `(import (only (synth mU) fE))` and
  compared with `module.expect`. A mismatch or an exception (caught in
  the worker and stored, since a thread that dies with an exception is
  not safe to rely on) makes the run exit 1. The check's time is summed
  apart: 0.1–0.4% of the compile time in small mode.
- **The run.** A full collect, then `statistics`, `time-process` and the
  monotonic clock; the units run (main thread or forked, no barrier:
  the start offsets are recorded); after the last join the same three
  again, then a full collect and `bytes-allocated` as the live heap. Workers
  do no I/O: main writes everything after the joins.
- **Timing.** Every run is a fresh process under `timeout 600
  /usr/bin/time`. One warm-up round, then the counted rounds; in each
  round every setup runs once in a fixed order, so drift is spread over
  the rows. `proc4` is one `sh -c` under an outer `/usr/bin/time` (wall
  and the children's user + sys), with its own `/usr/bin/time` per
  child (for RSS) and a `wait` per PID (no lost exit code).
- **Whole process is the main value**, since it is the only reading
  `proc4` and `proc1` have. `-inproc` is the other reading. Which one
  the old in-process rows used is not known.
- **Main thread or forked thread.** `seq` runs in the main thread, the
  threaded setups on forked threads, and a forked thread is slower on
  its own: one compile takes about 17 / 16 ms in `seq` and 24 / 21 ms
  in `seq-fork` (10.3.0 / 10.4.1, small mode). So `speedup-thr4` mixes
  that with the scaling; `speedup-thr4-fork` compares like with like.
  `weak-eff-N` uses `weak-1` (forked) as its base, so it is clean.
- **CPU.** `sstats-cpu` is `time-thread`, the calling thread only: in
  main, blocked in `thread-join`, it is about 0. So `-pcpu` uses
  `time-process`. GC count, CPU and real time are process-wide.
  gc-cpu is a `time-process` difference, so it counts every sweeper
  thread. **gc-real is the wall time of the collection only: it leaves
  out the time threads take to reach the rendezvous.** T04 has to
  measure that itself.
- `-busy` uses each thread's `time-thread` difference over its own
  start-to-end wall. It is not a clean "waiting or working" test: GC
  sweeping done by a thread counts as work, and the time it is stopped
  for a collection counts as idle. In `thr4` gc-share is about 55% and
  busy about 50%, so much of the idle time may be GC stops. T04 must
  take GC out first.
- **Per-compile thread CPU doubles on 4 threads**: about 38–40 ms in
  `thr4` against 16–17 ms in `seq` (and a wall of about 73–75 ms).
  Since `-alloc` is the same, that extra CPU is not extra allocation.
- **Raw data for T04**, per run in `raw/`: a `run` line (the summary),
  a `thread` line per unit (start and end from the run's start, thread
  CPU, compile and check wall sums, Linux TID from `gettid`, or −1 if
  libc has none, checks), and a `compile` line per call (start, end,
  thread CPU, the CPU number from `sched_getcpu` at its end, or −1).
  Not in the TSV. The load average before each round is an H row. `threads.ss` keeps the workload, the
  timing and the writing apart, so T04 can add modes.
- **Noise.** Not pinned by default, and the machine mixes core types
  (below). The same 1-unit process can take about 15 ms per compile in
  one run and 25 ms in another (10.4.1 `proc1`, here and in the T03
  review): about 1.6×, as large as the 1.65× being measured. With few
  rounds the medians can flip: two small runs gave `trip-saving` 10.5%
  and −5.9% on 10.4.1. Hence 5 rounds by default, the load per round
  and the CPU number per compile.

### The machine

AMD Ryzen AI 9 HX 370: 12 cores, 4 Zen 5 and 8 Zen 5c, with SMT: 24
hardware threads, not 24 cores (the spec's "24 cores" was fixed by T07).
The 4 threads of `thr4` can land on SMT siblings or on 5c cores.

The sandbox hides `/sys`, so `lscpu -e` fails here. `/proc/cpuinfo`
gives core ids 0–3 and 8–15; CPUs N and N + 12 share a core. Core ids
0–3 (CPUs 0–3, siblings 12–15) ran at about 4.9 GHz and the others
at 2.35 GHz at most, so 0–3 are likely the Zen 5 cores. That is a
guess from the current clocks. To check, on the host: `lscpu -e`
(Zen 5 has the higher MAXMHZ, about 5.1 GHz against 3.3 GHz; the
CORE column gives the siblings). Then `THREADS_CPUS=0-3` pins every
child to 4 separate Zen 5 cores. It stays unset by default. The
reference run pinned (`MICRO_CPU=0`, `THREADS_CPUS=0-3`; see *Pinning*).

### Reconstruction of the old numbers

The 2026-11-09 scripts are lost. The denominators above are read from
the table: 2.0× is against sequential at 64 MB (the table gives that
row 1×), not against 11.9 s (that would be 2.33×). The old table was not
pinned to one CPU (4 processes could not reach 3.5× then), unlike
`docs/feasibility-check.md` §1.4's benchmarks.

What is not known about the old method:

- the shape of the old module (T02's shape is calibrated for object
  size, not compile time);
- whether it was a library form, a list of defines or a `lambda` body;
- one name or a fresh name per call;
- whether the checks were inside the timed region;
- in-process or whole-process wall for the in-process rows;
- whether main ran a unit itself;
- how the processes were started;
- whether anything was pinned;
- the inspector and procedure-source settings (§10.7 states only
  `optimize-level 3`; "no inspector information" is this stage's
  choice, not the old text);
- in-memory `compile` or compile to a file (writing the `.so`, fasl
  compression);
- the machine state (core type, clock, load).

The old method differed somehow. The old table gives 11.9 s / 160 ≈
74 ms per compile. Here one `compile` takes about 16–17 ms in `seq`
(small mode, both versions), while T02 timed `compile-library` of the
same shape at 40–90 ms. Candidates for the gap: `compile` against
compile to a file, inspector information, the module's shape, and core
type or clock. From 2 compiles per unit, `seq` would be about 3 s at
full size (an extrapolation, not a measurement). If the ratios still
do not match the old ones within the spread, that is a note here, not
a stop (only T04 finding threads viable is a stop).

Reference run (10.3.0, pinned 0-3): 2.70 / 1.65 / 2.58 / 1.40 / 1.36 /
0.75 s; thr4 1.64× reproduced, trip64 1.84× ≈ 2.0×, proc4 1.99× not
3.5× (pinned to 4 cores), trip-saving 4.4% not 13%. See spec §10.7.

### Sandbox numbers

2026-11-20, same machine as *Micro-benchmarks*, not pinned, load
average about 1.2–1.5. Small mode only (`COMPILES=2`, 5 counted
rounds). Full-size numbers: `sandbox.tsv` (relative) and
`reference.tsv` (the spec's, §10.7). In small mode a process
lives about 0.1–0.3 s, so the main values are mostly start-up and
`/usr/bin/time`'s 10 ms step: the ratios mean little. Median (min–max
where it matters). Relative only (D117).

| Row | 10.3.0 | 10.4.1 |
|---|---|---|
| `threads.seq` / `-inproc` | 0.19 / 0.139 s | 0.17 / 0.125 s |
| `threads.seq-fork` / `-inproc` | 0.19 / 0.144 s (0.127–0.277) | 0.19 / 0.132 s (0.124–0.274) |
| `threads.thr4` / `-inproc` | 0.21 / 0.159 s | 0.20 / 0.147 s |
| `threads.seq-trip64` / `-inproc` | 0.18 / 0.132 s | 0.18 / 0.127 s |
| `threads.thr4-trip64` / `-inproc` | 0.16 / 0.106 s | 0.16 / 0.104 s |
| `threads.proc4` / `-inproc` | 0.13 / 0.050 s | 0.12 / 0.051 s |
| `threads.proc1` / `-inproc` | 0.08 / 0.032 s | 0.08 / 0.030 s |
| `threads.weak-1` / `-2` / `-8` | 0.08 / 0.15 / 0.33 s | 0.09 / 0.13 / 0.33 s |
| `threads.seq-gc-share` / `thr4-gc-share` | 29.0 / 54.9% | 26.4 / 51.8% |
| `threads.seq-trip64-gc-share` / `thr4-trip64-gc-share` | 8.1 / 28.6% | 7.9 / 24.2% |
| `threads.thr4-pcpu` / `seq-pcpu` | 0.468 / 0.138 s | 0.477 / 0.125 s |
| `threads.thr4-busy` / `weak-8-busy` | 50.7 / 35.0% | 55.6 / 35.2% |
| `threads.seq-alloc` / `thr4-alloc` | 519.7 / 521.3 MB | 520.0 / 521.6 MB |
| `threads.seq-live` / `thr4-live` / `proc4-live` | 18.4 / 18.4 / 68.6 MB | 18.6 / 18.6 / 69.3 MB |
| `threads.seq-rss` / `thr4-rss` / `proc4-rss` | 48 / 74 / 191 MB | 48 / 69 / 192 MB |
| `threads.speedup-thr4` / `-thr4-fork` | 0.90 / 0.90 | 0.85 / 0.95 |
| `threads.speedup-thr4-trip64` / `-proc4` | 1.12 / 1.46 | 1.12 / 1.42 |
| `threads.trip-saving` | 5.3% | −5.9% |
| `threads.weak-eff-2` / `-4` / `-8` | 0.53 / 0.38 / 0.24 | 0.69 / 0.45 / 0.27 |
| `threads.checks` | pass (360) | pass (360) |

Already visible in small mode, on both versions: the 4 threads
allocate the same as `seq` (no extra work by that measure) but use
about 3.5× its CPU, and are busy only about half of their wall time
(GC included, see *Method*). Per-compile thread CPU goes from 16–17 ms
to 38–40 ms. With a full collect the live heap is the same in every
in-process setup (18.4 / 18.6 MB).

## Threaded compile profile (§10.7, D119, §11)

Where do the 4 threads of `threads.thr4` lose their time? `profile.sh`
runs `threads.ss` in its `prof` mode under several setups and writes
`profile.*` rows:

    timeout 3000 sh spikes/chez-pin/profile.sh SCHEME [SCRATCH [COMPILES [FUNS]]]

Default 40 compiles per unit, 300 functions: a Long run (about 12 min
per binary, about 2 more with `PROFILE_LONG=1`). `COMPILES=6` with
`PROFILE_RUNS=3` is the small mode (about 1 min per binary). Everything goes to `SCRATCH/profile/VERSION`
(removed first): the module in `gen/`, every run's files in
`raw/<setup>-<pin>.<round>[.<proc>]` (round 0 is the warm-up), the
per-run values in `log/`. stdout is TSV as in *Threaded compile*. Exit
1 is a failed check or run, exit 2 a bad setup.

- `PROFILE_RUNS` (default 5): counted rounds, after one warm-up.
- `PROFILE_PIN_FAST`, `PROFILE_PIN_SLOW`: CPU lists of at least 4
  cores of one type (the first 4 are used). Rows say `-fast` and
  `-slow`. Neither set: every run is unpinned and rows say `-any`
  ("not pinned: core placement is a confound"). A list that holds
  `MICRO_CPU` is refused.
- `PROFILE_ZEN5` (default `0-3,12-15`): the CPUs the placement rows
  count as Zen 5. A guess from clocks (*The machine*).
- `PROFILE_PLACE=0` skips the unpinned placement runs (for runs that
  must stay on given CPUs).
- `PROFILE_SAMPLE_TICKS` (default 10000): ticks between two samples of
  the Scheme sampler (E6).
- `PROFILE_LONG=1` adds gdb sampling (E3) and `perf record` (E7). Both
  stop or slow the process, so they give no time rows.
  `PROFILE_GDB_SAMPLES` (default 60) is the number of gdb attaches,
  `PROFILE_GDB_COMPILES` (default 200) the compiles per unit of the gdb
  run.

T04a did E0–E5, T04b E6, E3, E7 and the `profile.conclusion` row.

### Rows

Spec context: §10.7 table l. 4554–4564, §11 `-threaded` row l. 4582,
D39 l. 4906, D119 l. 4986. `<pin>` is `fast`, `slow` or `any`; `<P1>`
is the first pin set (fast if set). Values are medians over the
counted runs, min and max next to them. Ratio rows are ratios of
medians, and their note says whether the two min–max ranges overlap
(a claim needs them disjoint).

| Rows | Experiment |
|---|---|
| `profile.place.{thr4,proc4}-5c-share`, `-smt-pair-share`, `-inproc`, `profile.place.thr4-over-proc4` | E0, unpinned |
| `profile.cpu.{seq,thr4,proc4}-<pin>-per-compile-cpu`, `-inproc`; `profile.cpu.proc4-<pin>-together`; `profile.cpu.thr4-over-proc4-<pin>[-inproc]`; `profile.cpu.first-compile-ratio`; `profile.mhz.<pin>-min`, `-max` | E0, pinned |
| `profile.perf.{seq,thr4,proc4}-<pin>-{instructions,cycles,ipc,cache-misses,miss-rate}`, `profile.perf.thr4-over-proc4-<pin>-{instructions,cycles,cache-misses}`, `profile.perf.boot-<pin>-{instructions,cycles}`, `profile.perf.thr4-over-proc4-<pin>-{instructions,cycles}-noboot` | E0b |
| `profile.nogc.{seq,thr4,proc4}-<P1>[-inproc]`, `profile.nogc.thr4-<P1>-busy`, `profile.nogc.speedup-thr4`, `profile.nogc.thr4-over-proc4` | E1 |
| `profile.sched.{seq,thr4}-<pin>-{idle,rqwait,stopped-other,rest}` (% of thread wall), `-vol-per-compile`, `-nonvol-per-compile`, `-vol-nongc-per-compile` | E2 |
| `profile.gc.{seq,thr4,proc1}[-trip64]-{per-collection-real,per-collection-cpu,count,stopped-share}`, the same for `thr4-trip256` | E2b |
| `profile.gc.thr4-own-{inproc,per-collection-real,over-thr4,over-proc4}` | E2c |
| `profile.gc.speedup-thr4-trip{8,64,256}`, `profile.gc.thr4-over-proc4-trip{8,64,256}`, `profile.gc.thr4-trip256-over-proc4-trip64`, and the last two with `-slow` (the slow pin) | E2d |
| `profile.ctl.{compute,alloc,intern}-eff4-<pin>`, `-{1,4}-<pin>-per-call-cpu` | E5 |
| `profile.futex.{seq,thr4,nogc-thr4,ctl-alloc-4,nogc-alloc-4,ctl-intern-4}-calls`, `-calls-per-compile` | E4 |
| `profile.sampler.{seq,thr4}-top{1,2,3}` (% of samples, the frame in the note), `-samples`, `profile.sampler.max-shift`, `profile.sampler.overhead[-thr4]` | E6 |
| `profile.gdb.thr4-{scheme-code,gc-collecting,rendezvous-wait,tc-mutex-wait,alloc-mutex-wait,scheme-mutex-wait,other-mutex-wait,alloc-c,os-memory,other-c}` (% of worker samples), `profile.gdb.sweeper-{work,idle,lock}` (% of sweeper samples), `profile.gdb.lock-top{1,2,3}`, `profile.gdb.other-c-top{1,2,3}`, `profile.gdb.samples` | E3 |
| `profile.perf-record.{thr4,proc4}-{scheme-code,gc,alloc,intern,mutex,libc-other,other}` (% of cycles), `-samples` | E7 |
| `profile.mem.<setup>-<pin>-rss` (MiB), `-cpu` (whole-process user + sys) | every setup |
| `profile.sched.hot-runs`, `profile.runs-off-set`, `profile.failed-runs`, `profile.long-failed`, `profile.checks` | all |
| `profile.conclusion` (last row) | the D39 rule, below |

H rows as in *Threaded compile*, plus pins, the Zen 5 guess, perf /
strace / gdb presence, `preserve-ownership`, the default
`collect-trip-bytes`, `cores-seen` (no: `sched_getcpu` gave −1,
so pinning is not verified and every pinned row is n/a), `symbols`
(no: a stripped binary, so the gdb rows and the C-symbol rows of E7
are n/a), `long` and `sample-ticks`.

10.3.0 (`/usr/bin/scheme`) is stripped: it keeps the exported `S_*`
names but not the collector's static functions (`start_sweeper`,
`copy`, `sweep_*`). Its gdb rows and its `perf-record` `gc`, `alloc`,
`intern` and `other` rows are n/a; `scheme-code`, `mutex` and
`libc-other` need no Chez symbols and run.

### The D39 stop

Small mode cannot decide it. At C=6 the 256 MB runs have about 5
collections (thr4) and 1 per process (proc4): that is nearly GC off,
and `thr4-over-proc4-trip256` (0.86–0.96 in small runs) is within
noise of `profile.nogc.thr4-over-proc4` (1.01–1.13), ranges
overlapping. Small runs of 2–3 rounds move by 15–20%, the size of the
margin. GC off itself (`profile.nogc.*`, a 1.5 GB trip) is not a
setting we could keep: it tells the cause, not a fix.

The full run decides, read on 10.4.1 only (10.3.0 alone never stops).
Conditions: C=40, FUNS=300, `PROFILE_RUNS=5`, `PROFILE_PIN_FAST=0-3`
(Zen 5), `PROFILE_PIN_SLOW=4-7`, load below about 2 on the pinned
cores (`-rqwait` note: 0 runs over 5%), `profile.runs-off-set` 0.

- **Stop and ask** only if, on the fast pin,
  `profile.gc.thr4-over-proc4-trip256` ≤ 1.15 **and**
  `profile.gc.thr4-trip256-over-proc4-trip64` ≤ 1.15 (the same 64 MB
  of trip per worker), both "ranges disjoint" (if the ranges overlap:
  both medians ≤ 1.10 and the slow pin agrees: the two `-slow` rows
  ≤ 1.15). Also: RSS of
  `thr4-trip256` (`profile.mem.t256-thr4-fast-rss`) ≤ 512 MB, its
  whole-process CPU (`profile.mem.t256-thr4-fast-cpu`) quoted next to
  proc4's, and the thr4 collections in the trip256 row's note ≥ 30,
  so it is a GC-on result and not GC off again.
- **Otherwise D39 stands.** The wording, when it stands:
  "cause: serialized stop-the-world collections of one shared nursery
  (rows `nogc.*`, `sched.thr4-*-stopped-other`, `gc.*-stopped-share`,
  `gc.thr4-over-proc4-trip{8,64,256}`)", with the ~1000 non-alloc
  mutex waits per compile in the locks entry, named by gdb (E3) when
  it ran, else "not established".

When both fast ranges are disjoint, the slow pin is not read: that is
the rule as written.

Other "removable" candidates (`profile.gc.thr4-own-over-proc4`,
pinning alone via `profile.cpu.thr4-over-proc4-fast-inproc`,
`profile.gc.thr4-over-proc4-trip64`) have no slow-pin rows, so they
stop only at ≤ 1.15 with disjoint ranges. At ≤ 1.10 with overlapping
ranges the note says "the pattern also shows on X; check by hand",
without `stop-ask`. In small mode they are 1.2–2.0.

`profile.sh` applies this rule itself: the last row,
`profile.conclusion`, has a token as its value and the sentence in its
note. Nothing in it is written by hand; it is computed from the rows
above it (`CONCLUDE` in `profile.sh`).

- **Full run or not.** The conditions above: COMPILES ≥ 40, FUNS 300,
  `PROFILE_RUNS` ≥ 5, both pins set, no runs off set, no failed runs,
  `profile.sched.hot-runs` 0 (no counted run of any setup with a unit
  over 5% run-queue wait). A failed gdb or perf record run
  (`profile.long-failed`) only makes its own rows n/a. If one fails the token is
  `undecided`, and the note says which, then "this run reads: TOKEN;
  SENTENCE" for what the rule gives on these rows (`stop-ask` if the
  pattern shows).
- **`stop-ask`**: a removable setting passes (above), on 10.4.1 (the
  pin, `PINNED` in the script), in a full run. The note names the rows
  and their values and says to stop and ask. The same pattern on
  10.3.0 is only said in the note.
- **Otherwise the causes**, one test each (the plan's exclusion
  tests), joined by `+` in the token (`not-established` if none
  passed):
  - `gc-stop`: GC off brings thr4 to proc4
    (`profile.nogc.thr4-over-proc4` ≤ 1.15) and the threads are busy
    when nothing collects (`profile.nogc.thr4-<P1>-busy` ≥ 85%). The
    wording is "serialized stop-the-world collections of one shared
    nursery", or "longer stop-the-world collections of the parallel
    collector" if thr4's per-collection wall is ≥ 2× seq's. GC is
    excluded at ≥ 1.5.
  - `locks`: `profile.sched.thr4-<P1>-rest` ≥ 25% and gdb finds ≥ 10%
    of worker samples waiting on a mutex. Locks are excluded as the
    main cause when rest ≤ 10% and per-compile CPU thr4 / proc4 ≤ 1.15
    (no inflation as in the `intern` control); gdb's share and lock
    callers are quoted for the ~N non-alloc futex calls per compile
    (`futex.nogc-thr4` − `futex.nogc-alloc-4`), and thr4's
    `perf-record` mutex share of cycles as an upper bound on their CPU.
  - `placement`: not pinned, thr4 lands outside the Zen 5 set ≥ 10
    points more often than proc4, with pinned per-compile CPU thr4 /
    proc4 in 0.85–1.15. Excluded when not pinned only if that ratio is
    in 0.85–1.15 and the gap is under 10 points; any other case is not
    established. Excluded for the pinned gap when the ratio is
    0.85–1.15.
  - `memory`: IPC of thr4 ≤ 0.8× proc4's with more cache misses.
    Excluded when IPC is above 0.8× proc4's.
  - Not in the token, but excluded or not established in the note:
    the allocation mutex (excluded if gdb's `alloc-mutex-wait` < 3%
    and `profile.ctl.alloc-eff4-<P1>` ≥ 0.85) and extra Scheme work on
    global state (excluded if `profile.sampler.max-shift` ≤ 5 points;
    more is for a human to read).
- **n/a rows** give "not established (ROW n/a)", never a verdict.
- **The sentence** is "cause: … (rows); excluded: … (rows); not
  established: … (rows)" (gap 12). It always quotes the two trip256
  rows and their `-slow` rows: "D39 stands: trip 256 MB does not close
  the gap (…)" when one is over 1.15, or "D39 stands: …" with the
  reason (overlap, slow pin, memory, collection count) when the rest
  of the test fails.

### Method

- **`prof` mode.** `threads.ss prof MODULE EXPECT UNITS WORKERS
  COMPILES TRIP UNIT0 OUT WORK SAMPLE OWN`. The same units, timing and
  `run`/`thread`/`compile` lines as `run` (T03's mode is unchanged), plus
  a `sched` line per unit, a `gc` line per collection and, with
  `SAMPLE` > 0, `sample` lines (format in `threads.ss`).
- **Setups.** `seq` (4 units in the main thread, pinned to the first
  CPU of the set), `thr4` (4 threads, the 4 CPUs), `proc4` (4
  processes, child i on CPU i), `proc1` (one such process, first CPU),
  with the GC variants `t64-*`, `t256-*`, `nogc-*` and `own-thr4`, and
  the controls `ctl-W-1` (1 unit on 1 forked thread) and `ctl-W-4`.
  Every round runs every (setup, pin) pair once, in turn, so drift
  spreads over the rows.
- **Pinning is checked.** Each compile line has the CPU it ended on
  (`sched_getcpu`). A counted run with a compile outside its pin set is
  left out and counted in `profile.runs-off-set`.
- **E0, placement and CPU.** Unpinned `thr4` and `proc4`: the share of
  compiles that ended outside `PROFILE_ZEN5` (`-5c-share`), and the
  share whose SMT sibling (CPU ± nproc/2, from `/proc/cpuinfo` core
  ids) ran another unit of the same run (`-smt-pair-share`; not checked
  for overlap in time). Pinned: thread CPU per compile, compiles 1 and
  up only (compile 0 of a fresh thread is apart:
  `first-compile-ratio`). `time-thread` is time, not cycles: a slow
  core costs more ms for the same work, so CPU is compared only under
  the same pin. `cpu MHz` of the set before and after each run gives
  `profile.mhz.*`. The sandbox cannot see the governor.
- **E0b, perf stat.** The pinned `seq`, `thr4` and `proc4` runs run
  under `perf stat -x, -e cycles:u,instructions:u,cache-misses:u,cache-references:u`
  (hardware events, user space: paranoid 2 and no `/sys`, so no
  software events). Whole process: start-up and the boot files count,
  4 times for `proc4`. `boot` (perf stat of `package.ss info`, pinned
  to the first CPU) is that start-up alone, and the `-noboot` ratios
  take it out: (thr4 − 1 boot) / (proc4 − 4 boots). Same instructions
  with more cycles would be memory or caches; more instructions is
  extra work (in thr4: the sweepers).
- **E1, GC off.** `collect-trip-bytes` 1.5e9 and at most 3 compiles per
  unit (about 0.8 GB allocated in all, RSS to match). The `run` line's
  collection count must be 0, else the rows are void (n/a).
- **E2, waiting or working.** Each unit reads `/proc/thread-self/schedstat`
  (run ns, run-queue wait ns) and `/proc/thread-self/status`
  (voluntary and involuntary switches) at its start and end; the
  `sched` line has the differences. Small file reads in the workers,
  outside the per-compile times. Main wraps the global
  `collect-request-handler` before the fork: the last thread to reach
  the rendezvous runs it, under the tc-mutex, with the others stopped
  (`git show v10.4.1:s/7.ss`, `$collect-rendezvous` l. 1253,
  `collect-request-handler` l. 1299; csug `smgmt.stex` l. 331). The
  wrapper records the Chez thread id, the monotonic clock around the
  old handler and the `time-process` difference (so sweeper threads
  count). Per unit: idle = wall − thread CPU = rqwait + stopped-other
  + rest, where stopped-other is the part of the collections run by
  other threads inside the unit's interval, and rest is what is left:
  the wait for everyone to reach the rendezvous, mutex waits, page
  faults. `-vol-nongc-per-compile` takes out one switch per collection
  run by another thread.
- **proc4 on one clock.** Each process writes its region's start as
  an absolute monotonic `t0` line (system-wide clock), so
  `profile.cpu.proc4-<pin>-together` is the true wall of "4 at once"
  (last end − first start), and its note counts runs where the 4
  regions did not all overlap. `-inproc` stays the longest region.
- **E2b, per collection.** From the `gc` lines: handler wall and
  process CPU per collection, the count (the note has `sstats`'s, it
  should match) and the handler wall over the timed region. Source
  fact: with more than one thread waiting, Chez collects with
  `S_gc_par`, whose sweepers are separate pthreads; one thread alone
  takes the nursery-only `S_gc_011` (`git show v10.4.1:c/gcwrapper.c`
  l. 1320–1340; `c/gc.c` l. 3040–3083, `start_sweeper`). gc-cpu over
  gc-real then says how many sweepers were busy. In thr4 it is about
  3× at every trip (small mode: 1.14 / 3.05 ms; 3.2 / 8.3 ms at
  64 MB): during each stop the threads burn about 3 more cores, which
  proc4 does not. Hence the `profile.mem.*-cpu` rows next to any wall
  ratio.
- **E2c, ownership.** `own-thr4` calls `(thread-preserve-ownership!)`
  first in each unit (csug `threads.stex` l. 137, the only documented
  knob of the parallel collector; with it and 2 or more threads, Chez
  takes `S_gc_par` even when no other thread waits). Bound on both
  versions (H row).
- **E2d, trip series.** `seq`, `thr4` and `proc4` at 8 MB (the E0 runs
  of `<P1>`), 64 MB and 256 MB. 8 MB shared by 4 threads is 2 MB of
  allocation each between stops; `proc4` gets 8 MB per process. The
  note has the collection counts: in small mode the 256 MB runs have
  only a handful, so they are close to GC off.
- **E5, controls.** Same lines, pseudo-compiles instead of compiles,
  each with a checksum: `compute`, a fixnum loop of 10⁷ steps, no
  allocation (core and clock only); `alloc`, 4000 lists of 1000 pairs,
  about one compile's 64 MB of short-lived data, no symbols (allocator
  and GC only); `intern`, 8000 fresh names interned twice each, unique
  per unit and call (the tc-mutex in `c/intern.c`). eff4 = inproc of 1
  unit on 1 thread / 4 units on 4 threads; ideal 1. A compile with no
  fresh symbols is not possible (the expander gensyms every binding,
  `install-library` interns the uid), hence the `intern` control.
  It shows what a saturated tc-mutex looks like here: eff4 about 0.22
  and thread CPU per call up from 12 to 44 ms on 4 threads. A blocked
  pthread mutex costs no thread CPU (`S_mutex_acquire`, c/thread.c
  l. 388, goes straight to the lock), so the extra CPU is not the wait
  itself: cache-line bouncing, the lock handoff, symbol-table growth,
  and the collections the intern runs also have (`S_gc_par` CPU in the
  collecting thread). Compile shows the opposite: per-compile CPU in
  thr4 is about 0.9× proc4's under the same pin. That is what speaks
  against the tc-mutex as the main cause. E3/E7 (T04b) then named the
  lock: see *Conclusion* (gdb: the allocation mutex, no tc-mutex wait).
- **E4, futex.** One run each of `seq`, `thr4`, `nogc-thr4`,
  `ctl-alloc-4`, `nogc-alloc-4` (alloc at the GC-off trip, at most 3
  pseudo-compiles) and `ctl-intern-4` under `strace -f -c -e
  trace=futex`, after the timed rounds, on `<P1>`. Counts only: their
  times and their `sched` lines are never read (ptrace stops inflate
  the switch counts 5–10×). Chez's mutexes and conditions are pthread
  ones, so a contended lock or a wait shows here. No floor per
  collection is assumed: `run_sweeper` (c/gc.c l. 3154–3260) waits and
  signals per hand-off, so one parallel collection can cost hundreds
  of calls. Read by subtraction instead, per compile: GC's share =
  thr4 − nogc-thr4; allocation's = nogc-alloc-4 (the alloc mutex,
  `S_get_more_room_help`, c/alloc.c l. 513–556, taken at every
  allocation-area refill); what nogc-thr4 has over that is tc-mutex
  or dirty-card work, for E3/E7 to name. The reviewer's small run gave
  about 1460 per compile for nogc-thr4, 400 for nogc alloc, 135 per
  collection on top in thr4.
- **Checks.** Every compile is checked as in *Threaded compile*,
  controls by their checksum; `profile.checks` has the count of the
  counted and strace runs. A failed run (exit code, timeout, failed
  check) does not void the rest: its setup's rows are n/a,
  `profile.failed-runs` names it, the rows are printed, and the exit
  code is 1.
- **E6, Scheme sampler.** `smp-seq` and `smp-thr4` are seq and thr4
  with `SAMPLE` = `PROFILE_SAMPLE_TICKS`, on `<P1>`, every round. The
  sampler runs over the whole unit (compiles and checks). Each unit
  sets its own `timer-interrupt-handler` and timer (both are per
  thread, csug `system.stex`), so there is no shared state. The handler
  takes the continuation and counts the name of the first named frame
  under its own one (`inspect/object`, `'link`, `'code`, `'name`, at
  most 10 frames; `$event-and-resume`, Chez's code that runs the
  handler from inside `map` and the like, is skipped). Checked on
  10.4.1: names are there on compiled code (the boot files' compiler
  passes); anonymous lambdas have none, hence the walk. Ticks only run
  in Scheme code, so the sampler sees Scheme CPU and nothing of a
  thread blocked in C: that is the question of (e), does some helper
  of the shared state (property lists, the top-level environment)
  take a larger share in thr4? So it can exclude extra Scheme work on
  global state; blocking in C on a shared lock is E3's. A tick inside
  an anonymous lambda walks up to its named caller, so `map` at the top
  stands for all anonymous-lambda work of the passes. Shares are over all samples of the
  counted rounds; `max-shift` is the largest change of share, seq to
  thr4, over the top 10 frames of each. The overhead rows compare with
  the E0 runs, which are under `perf stat` and (seq) first in a round,
  so they are rough.
- **E3, gdb sampling** (`PROFILE_LONG=1`, needs the symbols). One thr4
  run on `<P1>` with `PROFILE_GDB_COMPILES` compiles per unit; every
  0.1 s, `gdb -p PID -batch -ex 'thread apply all bt 8'`, until
  `PROFILE_GDB_SAMPLES` attaches or, often, the end of the run (one
  cycle is about 0.2 s; `profile.gdb.samples` counts attempts, so an
  attach that races the end counts too). Each attach
  stops the process: the run's times are not used, only its check. The
  classifier (`GDBCLASS` in `profile.sh`, with 10.4.1's names from
  `nm`) leaves out the main thread (in `thread-join`), puts threads
  with `start_sweeper` apart (the sweeper pthreads of `S_gc_par`), and
  for a worker looks at its C frames above the first `??` (Scheme
  code has no symbols): a collector function (`S_do_gc`,
  `S_gc_par_entry`, `run_sweeper`, `sweep_*`, `copy`) is
  gc-collecting; `S_condition_wait` is rendezvous-wait (waiting for a
  collection to end or start); a mutex lock goes by the caller under
  `pthread_mutex_lock`/`S_mutex_acquire`: `S_intern*` (c/intern.c) is
  the tc-mutex, `S_get_more_room_help`, `S_find_more_gc_room`, … the
  allocation mutex, no C caller is Scheme's `mutex-acquire` (via
  `s_mutex_acquire`, c/prim5.c; in compile that is `with-tc-mutex`,
  s/cmacros.ss); allocator functions without a lock are alloc-c;
  `mmap` and friends os-memory; the rest other-c. The lock callers and
  the innermost function of other-c have their own top-3 rows. In a
  smoke run (10 attaches, 20 compiles per unit) on 10.4.1: workers
  31% Scheme code, 43% rendezvous-wait, 11% gc-collecting, 11% alloc-c,
  3% waiting on the allocation mutex, no tc-mutex wait; sweepers 81%
  idle.
- **E7, perf record** (`PROFILE_LONG=1`). One thr4 and one proc4 run on
  `<P1>` under `perf record -q -F 999 -e cycles:u` (user space, as for
  perf stat), then `perf report -n --stdio --sort dso,sym` (flat, no
  `-g`: Chez has no frame pointers, and DWARF unwinding is too heavy
  for a split). `perf report` works here without `/sys` (only a "max
  cpus" warning). Scheme code is in anonymous memory, which perf
  shows as `[JIT] tid N` or `[unknown]`: scheme-code. C functions of
  the binary go to gc (`S_gc*`, `S_do_gc`, `run_sweeper`, `sweep*`,
  `copy`, `S_scan_dirty`), alloc (`S_find_more_gc_room`,
  `S_get_more_room*`, `S_find_segments`, dirty cards), intern
  (`S_intern*`) or other; `pthread_mutex*`, `lll_lock*`, `S_mutex_*`
  are mutex (CPU in the lock code, not the time asleep, which is in
  the kernel); the rest of libc is libc-other. Shares are of cycles
  (perf report weighs samples by cycles). proc4 boots Chez 4 times,
  which shows in its other share and also inflates its scheme-code
  share (the boot files run Scheme code). A failed E3 or E7 run makes
  only its rows n/a (`profile.long-failed`, a warning on stderr, exit
  code unchanged).
- **The conclusion.** See *The D39 stop*.
- **Noise.** The load average per round is an H row. `-rqwait` says
  when another process took the CPU: its note counts runs with a unit
  over 5%.

### Conclusion

The human's reference run (`reference.tsv`, 2026-11-21, 10.4.1,
`PROFILE_LONG=1`, pins 0-3 / 4-7) is a full run: `profile.sched.hot-runs`
0, `profile.runs-off-set` 0, no failed runs. Its `profile.conclusion`
is `gc-stop`, copied here as it is:

> cause: serialized stop-the-world collections of one shared nursery (nogc.thr4-over-proc4 1.07, nogc.thr4-fast-busy 94.8%, sched.thr4-fast-stopped-other 40.8%, gc.thr4-stopped-share 54.4%, gc.thr4-over-proc4-trip8 1.31, gc.thr4-over-proc4-trip64 1.31, gc.thr4-over-proc4-trip256 1.16, gc.thr4-per-collection-real 0.72 ms against gc.seq-per-collection-real 0.64 ms, gdb.thr4-rendezvous-wait 44.8%, gdb.thr4-gc-collecting 14.6%, perf-record.thr4-gc 41.5% of cycles against perf-record.proc4-gc 26.5%); excluded: locks as the main cause (sched.thr4-fast-rest 6.5%, cpu.thr4-over-proc4-fast 0.70; gdb: 5.2% of worker samples wait on a mutex, callers S_get_more_room_help 4.7%, S_find_more_gc_room 0.5%, for the ~901 non-alloc futex calls per compile; perf-record.thr4-mutex 5.3% of cycles in lock code (an upper bound on their CPU)); memory and caches (perf.thr4-fast-ipc 2.466 against perf.proc4-fast-ipc 2.157); extra Scheme work on global state (sampler.max-shift 0.8 points, frame f); not established: CPU per compile under the same pin (cpu.thr4-over-proc4-fast 0.70); core placement when not pinned (place.thr4-5c-share 85.0% against place.proc4-5c-share 0.6%, cpu.thr4-over-proc4-fast 0.70); the allocation mutex (gdb.thr4-alloc-mutex-wait 5.2%, ctl.alloc-eff4-fast 0.80; excluded needs < 3% and >= 0.85); D39 stands: trip 256 MB does not close the gap (gc.thr4-over-proc4-trip256 1.16, gc.thr4-trip256-over-proc4-trip64 1.10, slow pin gc.thr4-over-proc4-trip256-slow 1.53, gc.thr4-trip256-over-proc4-trip64-slow 1.45)

So D39 stands (spec §10.7, §11, D182).

## Run-only measurements: H5 and the Chez build time (P/S07.T05)

Two long runs. The coordinator runs them on an idle machine, never in
`make ci`. Both print TSV as in *Micro-benchmarks* (`H` rows, then
`tag chez value min max unit runs note`). Exit 1 is a failed run, exit
2 a bad setup. Their arguments were tested with `--dry-run`-style
checks only.

### H5 bench-check

    timeout 2100 sh spikes/chez-pin/bench-check.sh SCHEME SCRATCH

Runs `make bench-check SCHEME=...` from the repo root (5 to 10 min),
writes the report to `SCRATCH/report.txt` (scratch of the bench in
`SCRATCH/bench-check.bench`, removed first) and prints its numbers as rows. The `make build` step
writes to `build/` of the repo, as always.

- It runs on the pinned Chez only (`tools/chez-version`).
  `check-tools.sh` refuses 10.3.0 (D179), and the script has no way
  round that: any other version gives `n/a` rows (runs 0).
- The 10.3.0 baseline is D155's number on the reference machine
  (2026-11-17): 0.89x, 0.053 s per 1000 lines. It is in every note, not
  measured again.
- `BENCH_CPUS=LIST` runs make under `taskset -c LIST`. `BENCH_RUNS`
  (make's default 5): counted rounds. `H5_TIMEOUT` (default 1800 s, so keep the outer
  `timeout` above it): the limit of the make run. The caller's
  `BENCH_COMPILE`, `BENCH_PATHS` and `BENCH_TIMEOUT` are not passed to
  make. `BENCH_RUNS` must be >= 1. `BENCH_REPORT=FILE` parses that report and runs nothing
  (tests).

| Row | What | Used in |
|---|---|---|
| `h5.ratio` | plain typed check / Chez compile of the same files, x. Min: best plain over worst compile; max: the reverse | §2.1 H5 row, §4 M0, §13 S1, D155 (amended by the new D entry) |
| `h5.per-1000-lines` | plain typed check, s per 1000 lines | the same |
| `h5.plain`, `h5.compile-sum`, `h5.lines` | the medians behind them | |

The runs column is the report's `runs: N` (5 by default). Min and max
are computed from the rounded numbers of the report: about 0.01 of
error. A report without the compile step is refused (exit 1).

| `h5.threshold` | `under` or `OVER` (flag if ratio > 10 or > 2 s per 1000 lines) | |

Sandbox numbers are not the reference machine's: the per-line threshold
is meant for the reference machine only (as the report says), the
ratio is relative.

### Chez build time

    timeout 2400 sh spikes/chez-pin/build-time.sh TARBALL SCRATCH

TARBALL is the absolute path of `csv10.4.1.tar.gz`. It runs

    CHEZ_URL=file://TARBALL TMPDIR=SCRATCH/build-time.tmp /usr/bin/time -f '%e %U %S %M' \
      sh tools/install-chez.sh $(cat tools/chez-version) SCRATCH/build-time.prefix

from the repo root (3 to 4 min, `-j$(nproc)`), then removes the prefix
(and `SCRATCH/build-time.tmp`; both names are removed first, and
nothing else; SCRATCH must not be `$HOME` or the repo root). No network: the
installer checks the tarball against `tools/chez-sha256` (a wrong sum is
exit 1). A missing tarball gives a skip row (`n/a`, runs 0, exit 0).
The script never touches `~/.local/share/chez`. `BUILD_CPUS=LIST` runs
it under `taskset -c LIST` (then `-j` and the `H jobs` row are the count of those CPUs).
`--dry-run` as third argument prints the command (also with a missing
tarball) and does nothing.

| Row | What | Used in |
|---|---|---|
| `build.chez-install` | wall of the whole installer, s; user, sys, max RSS and `-jN` in the note | §8.8 l. 4105 (the build fallback, "179 s on 24 cores for 10.3.0") |
| `build.chez-install-cpu` | user + sys, s | |
| `build.chez-install-inner` | the installer's own count, from before the `file://` copy to the end of `make install`, whole s | |

The human's `make` on 10.4.1, by hand: 197.65 s wall, 196.03 s user.
Likely serial (user is about wall) and `make` only, so not comparable
with the whole installer (D179). It is a note of the first row, not a
row of its own.

## Run everything: `run-all.sh` (P/S07.T06)

    sh spikes/chez-pin/run-all.sh OLD NEW [SCRATCH [--dry-run]]

OLD is Chez 10.3.0 (`/usr/bin/scheme`), NEW the pinned one
(`~/.local/share/chez/10.4.1/bin/scheme`). SCRATCH defaults to
`build/spikes/chez-pin`; the result is `SCRATCH/all.tsv`.

- It refuses to start (exit 2) if a binary does not answer
  `scheme-version` and `threaded?` (or is not threaded), if NEW is not
  the version in `tools/chez-version`, if OLD has the same version as
  NEW (they would share files), if SCRATCH has spaces or is `$HOME` or
  the repo root, if a pin variable is badly formed (`PROFILE_PIN_*` and
  `THREADS_CPUS` need 4 CPUs, `MICRO_CPU` one), or if `CHEZ_TARBALL` is
  not an absolute path to a file with the sha of `tools/chez-sha256`.
- Order, one script at a time: `micro.sh`, `package.sh`, `threads.sh`
  on OLD; the same and `profile.sh` on NEW; `bench-check.sh` on NEW;
  `build-time.sh` last (it loads every core), only if `CHEZ_TARBALL` is
  set (else an `H script` row says it was skipped).
- `all.tsv`: `H key value` rows first (date, kernel, nproc, load at
  start, git commit with `-dirty` if `spikes/` or `tools/` changed, the
  two binaries, every pin variable, `PROFILE_LONG`, `CHEZ_TARBALL`),
  then for each script an `H script "NAME VERSION"` row (3 columns,
  the value has one space) followed by its stdout as it is (its own `H`
  rows and TSV rows). Keys like `H date` or `H load-start` repeat for
  each script: read them under the `H script` row before them. `H load-end` is last.
  Progress goes to stderr.
- A failed script is named on stderr and in an `H failed` row; the
  others still run; the exit code is 1.
- `--dry-run` checks the binaries and prints the header and the
  commands, and runs no script (it makes SCRATCH and writes and removes
  a small version probe there; `all.tsv` is not touched).
- Ctrl-C stops run-all.sh and the script it runs (exit 130).

### Pinning

The environment is passed on to the scripts. A variable that is unset
means not pinned (the scripts' own default), and run-all.sh warns on
stderr. The reference run must pin: this machine mixes 4 Zen 5 and 8
Zen 5c cores (*The machine*, in *Threaded compile*). Find them on the
host with `lscpu -e` (Zen 5 has the higher MAXMHZ; CORE gives the SMT
siblings).

| Variable | Used by | Recommended |
|---|---|---|
| `MICRO_CPU` | `micro.sh`, `package.sh` | one Zen 5 core |
| `THREADS_CPUS` | `threads.sh` | 4 distinct Zen 5 cores |
| `PROFILE_PIN_FAST` | `profile.sh` | 4 distinct Zen 5 cores |
| `PROFILE_PIN_SLOW` | `profile.sh` | 4 Zen 5c cores |
| `BENCH_CPUS` | `bench-check.sh` | one Zen 5 core |
| `BUILD_CPUS` | `build-time.sh` | unset (§8.8's time is on all cores) |
| `PROFILE_LONG` | `profile.sh` | 1 (run-all.sh sets it by default) |
| `CHEZ_TARBALL` | `build-time.sh` | the local `csv10.4.1.tar.gz` |

`profile.sh` refuses a pin list that holds `MICRO_CPU`, so run-all.sh
gives it an empty `MICRO_CPU`. `threads.sh` ignores `MICRO_CPU`.

The guess of *The machine* (Zen 5 = CPUs 0–3, Zen 5c = 4–11, one
sibling per core in 12–23) gives this reference run, from the repo
root of the worktree, on an idle machine, no network (about 40 min):

    MICRO_CPU=0 THREADS_CPUS=0-3 PROFILE_PIN_FAST=0-3 PROFILE_PIN_SLOW=4-7 \
    BENCH_CPUS=0 CHEZ_TARBALL=/home/lorenzo/Development/learning/scratch01/csv10.4.1.tar.gz \
    sh spikes/chez-pin/run-all.sh /usr/bin/scheme ~/.local/share/chez/10.4.1/bin/scheme ~/chez-pin-ref

Check the CPU lists with `lscpu -e` first. The reference run is
`~/chez-pin-ref/all.tsv`, committed as `reference.tsv` (2026-11-21;
the spec's numbers, D182). `sandbox.tsv` is the coordinator's run on
this sandbox, relative numbers only.

### Spec location → script → row

Lines are those of `docs/spec.md` after T07's and the stage review's edits, on master
`ffe53e4` (the stage file's numbers are from `07649e2`, before S02).
D entries are amended by a new entry, D182, not edited (T07). The row
tables above and the notes in the TSVs keep the stage file's numbers
(master `07649e2`, before S02). `sandbox.tsv`'s `H commit 709fd55` is
`88bddfc` before the rebase on `ffe53e4`.

| Spec location | Script | Rows |
|---|---|---|
| §2.1 H5 row l. 303 | `bench-check.sh` | `h5.ratio`, `h5.per-1000-lines`, `h5.threshold` |
| §2.1 H10 row l. 308 | `package.sh` | `start.dev`, `start.standalone`, `size.objects` |
| §4 M0 "Early data on H5" l. 1207 | `bench-check.sh` | `h5.ratio`, `h5.per-1000-lines` |
| §8.1 l. 3440 (`thunk?` on the parent type) | `micro.sh` | `micro.thunk-parent`, `micro.thunk-sealed` |
| §8.2 l. 3511 (Layout: the `thunk?` test; the stage file says "§8.1 l. 3497") | `micro.sh` | `micro.thunk-parent`, `micro.thunk-sealed` |
| §8.2 l. 3677 (now 4.5 → 7.8 ns per thunk) | `micro.sh` | `micro.update-off`, `micro.update-claim`, `micro.update-on` |
| §8.5 table l. 3823–3826 | `micro.sh` | `micro.arity-direct`, `-mask`, `-code-mask`, `-record` |
| §8.8 build time l. 4130 | `build-time.sh` | `build.chez-install`, `-cpu`, `-inner` |
| §8.10 table l. 4179 | `micro.sh` | `size.thunk-1fv/2fv/3fv`, `size.double`, `size.just`, `size.pair`, `size.tuple3` |
| §9.1 `collect-trip-bytes` l. 4254 | `threads.sh` | `threads.trip-saving` |
| §9.1 `#!` check l. 4276 | `package.sh` | `pkg.shebang`, `pkg.shebang-program` |
| §9.1 packaging l. 4303–4311 | `package.sh` | `size.objects`, `pkg.concat`, `pkg.boot-file`, `pkg.embed`, `pkg.link`, `pkg.standalone` |
| §10.7 table l. 4586–4595 | `threads.sh` | `threads.seq`, `thr4`, `seq-trip64`, `thr4-trip64`, `proc4`, `proc1` and the `threads.speedup-*` rows |
| §10.7 profile (D119) l. 4599 | `profile.sh` (NEW only) | `profile.*`, `profile.conclusion` |
| §11 `-threaded` row l. 4619 | `profile.sh` | `profile.conclusion` (and the `threads.*` rows) |
| §12 req. 1 l. 4630 | `micro.sh` | `size.chr-term-cell` |
| §13 S1 l. 4696 | `bench-check.sh` | `h5.ratio`, `h5.per-1000-lines` |
| §14 item 1 l. 4710 | `package.sh` | `start.*`, `pkg.vfasl`, `size.vfasl-boot`, `size.objects` |
| D39 l. 4947 | `threads.sh`, `profile.sh` | `threads.speedup-thr4`, `-thr4-trip64`, `-proc4`; `profile.conclusion` |
| D64 l. 4972 | `package.sh` | `pkg.standalone`, `size.standalone`, `size.boot` |
| D119 l. 5027 | `profile.sh` | `profile.*`, `profile.conclusion` |
| D155 l. 5063 | `bench-check.sh` | `h5.*` (10.3.0 baseline is D155's own number, not measured again) |
| D182 l. 5090 (new: amends D39, D64, D99, D119, D155) | all | `reference.tsv` |
| `docs/feasibility-check.md` | — | not redone (gap 10), dated note |

Every location is covered by a script that runs on both binaries,
except these: `bench-check.sh` and `build-time.sh` run on NEW only
(10.3.0: D179, and the build time is measured on 10.4.1 only), the
standalone and vfasl rows are `n/a` on 10.3.0 (no `libkernel.a`), and
`profile.sh` runs on NEW only.
