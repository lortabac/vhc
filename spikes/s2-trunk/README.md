# S2 on the trunk: group A's R (S07.T04)

The M3 part of spike S2 (spec §13, D256). The M2 part, on micro
kernels, is `spikes/s2-dispatch/` (D221). Here: the five group A
interpreters that build against `base` alone (`anna infer prolog
rewrite veritas`; `lambda` needs `transformers`, M5), built with GHC
`-O1` and with `tools/trunk-hc.sh`, run on the same machine. R per
program and its geometric mean. Measurement only: no product code.
Not part of `make build` or `make ci`.

T04a is R (`run.sh`, below). T04b is a counter profile of the runtime
on the same programs (`profile.sh`, see "Profile"). T06 runs them on
runtime variants (`variants.sh`, see "Variants (T06)"). T08 counts
the `case` dispatch of the generated code (`profile.sh --gen`, see
"Dispatch counts (T08)").

    timeout 3600 spikes/s2-trunk/run.sh [--quick] SCHEME R

The M4 reference run (step `s2`) is `spikes/m4-reference.sh`.

- `SCHEME`: the Chez binary (absolute).
- `R`: an absolute dir outside the repo (and outside the main
  checkout), fresh: exit 2 if `R/ghc-out`, `R/vhc-out`, `R/ghc-build`
  or `R/vhc-build` exists. We write only there: `ghc-out/`,
  `vhc-out/` (each compiler's `BENCH_OUT`), `ghc-build/`, `vhc-build/`
  (each compiler's `BENCH_BUILD_DIR`), `stats/` (each program's last
  `+RTS -s`, `<hc>.<prog>.stats`), `out/` (make logs, the check
  files), `sandbox.tsv`, `table.md`, `report.md`.
- Env:
  - `BOOT_DIR`: the boot store (absolute, required). A worktree passes
    the main checkout's `build/boot`.
  - `TRUNK_OBJ`: the objects of `make trunk-build` (absolute; default
    `$BOOT_DIR/obj`, like the Makefile). Only read. A worktree must pass
    its own, the one it gave `make trunk-build`. Its stamps must be
    current: `make ci` rebuilds `build/obj`, so run `make trunk-build`
    after it.
  - `BENCH_CPU`: pins the runs (`taskset -c N make bench-run`).
  - `S2_BUILD_CPUS`: pins the builds (a taskset list like `0-3`;
    default: not pinned).
  - `BENCH_JOBS`: passed to `bench-build` if set.
  - `S2_PROGS`: the programs (default the five; `--quick`: `rewrite`).
- `--quick`: `rewrite` in `norm` mode, 1 build, 1 run: about 20 s.
  For agents. The full run: the five in their measured mode (`slow`),
  3 builds, 1 warm-up and 5 runs each: about 20 minutes (VHC 6 runs
  of about 16 to 77 s each, GHC about 1.5 minutes, builds about
  1.5 minutes). The coordinator runs it, in the background:

      BENCH_CPU=0 S2_BUILD_CPUS=0-3 BENCH_JOBS=4 \
        BOOT_DIR=/path/to/build/boot \
        timeout 3600 spikes/s2-trunk/run.sh SCHEME R

- stdout: nothing. The rows go to `R/sandbox.tsv` ("Rows").
- Exit 0 ok; 1 wrong result: a run failed or printed something else
  (the runner checks `expected/`), a VHC `rts_way` is not `vhc` (or a
  GHC one is), an R is `n/a`, or `rows.awk` and `bench-report`
  disagree on R; 2 anything else: bad setup, a build failure, a
  missing `build.tsv`, a timeout (of one run, the runner's
  `BENCH_TIMEOUT`, or of a whole `make` step). The
  no-new-files guard of `spikes/m2-bench/common.sh` runs on every
  exit path. A `make build` or an editor save in the repo during a
  run trips it.

## Files

| file | what |
|---|---|
| `run.sh` | the run; sources `spikes/m2-bench/common.sh` (checks, pin, H rows, the guard) |
| `rows.awk` | GHC's and VHC's group files to `RH`/`RATIO`/`GEOMEAN` rows, the table, or the check lines |
| `sandbox.tsv` | the coordinator's full run in the sandbox (see "Result") |
| `sandbox-2.tsv` | a second full run of the same, before the profile run (see "Result") |
| `profile.sh` | the profile run (see "Profile") |
| `trunk-root.sh` | builds a scratch trunk root: a fake checkout with its own runtime, tools and trunk objects ("Trunk root"); for T06-T08's variants too |
| `build-prof.ss` | `tools/build.ss` with `compile-profile 'source` when `S2_PROFILE=1` |
| `prof-launch.ss` | runs a `--script` with `compile-profile 'source`: the profiled root's `scheme` wrapper uses it; defines `s2-gen-forms` for `--gen` |
| `hook.ss` | writes the exit hook object that dumps the counters |
| `prof-rows.ss` | a dump, the runtime sources and the `-s` files to `P`, `PB`, `G`, `M`, `MSUM` and `PX` rows |
| `dispatch-sites.ss` | `--dump-scheme` code to `K`, `KT`, `KF` and `KS` rows |
| `dispatch-counts.ss` | with `--gen`: a dump and the `.gen.ss` files to `D`, `DT`, `DS` and `DM` rows ("Dispatch counts (T08)") |
| `dispatch.tsv` | the coordinator's full `--gen` run ("Dispatch counts (T08)") |
| `profile.tsv` | the coordinator's full profile run ("Profile result") |
| `variants.sh` | the runtime variant run (see "Variants (T06)") |
| `build-score40.ss` | `build-prof.ss` with `cp0-score-limit` 40: the `s40` and `nowrap` roots' build wrapper |
| `var-rows.awk` | the `V` rows to `VS`, `VG` and `VGEO` rows, or the variants table |
| `variants.tsv` | the coordinator's full `l2` against `l3` run ("Variants result") |
| `reference.tsv`, `reference-profile.tsv`, `reference-variants.tsv` | the human's runs on the reference machine (2026-12-11, commit 3839a1d): `run.sh`, `profile.sh` and `variants.sh … l3`; same format as the sandbox files, made by `spikes/s07-reference.sh` ("Reference runs") |

## What it does

1. H rows into `R/sandbox.tsv`.
2. `make bench-build GROUP=a PROGS="$S2_PROGS"` with GHC (the default
   `BENCH_HC`), then with `BENCH_HC=tools/trunk-hc.sh`. Each with
   `BENCH_OUT=R/<hc>-out`, `BENCH_BUILD_DIR=R/<hc>-build` (env: the
   runner reads it, `make` passes it through), `SCHEME`, `BOOT_DIR`,
   `TRUNK_OBJ`, `BENCH_OFFLINE=1`. Each VHC program's `I rts_way` must
   be `vhc` (a real trunk exe, T01's `--info`), and no GHC one may be
   (a GHC side that is not GHC). `run.sh` unsets `BENCH_HC`,
   `BENCH_HC_OPTS`, `BENCH_RUN_PREFIX`, `BENCH_ROOT` and
   `BENCH_TIMEOUT` first, so the caller's env can't change either
   side (the Makefile's defaults apply).
3. Program by program: `make bench-run PROGS=<prog>` with GHC, then
   with trunk-hc. After each, its last `+RTS -s` goes to `R/stats/`.
4. `rows.awk` on the two group files (`a.tsv`, or `a.norm.tsv` in
   quick mode): rows into `sandbox.tsv`, the table into `table.md`.
5. `make bench-report GROUP=a BENCH_OUT=R/vhc-out BENCH_REF=R/ghc-out`
   into `report.md`. Its R column and group a mean must equal
   `rows.awk`'s, both to 2 decimals (bench-report's rounding), else
   exit 1. Its S column means nothing here: ignored.

The bench targets have no prerequisites, so `make` builds nothing in
the repo; the runner writes only under `BENCH_OUT` and
`BENCH_BUILD_DIR`.

## Rows

`sandbox.tsv`, tab separated:

- `H key value`: `common.sh`'s rows (script, chez, date, commit,
  kernel, nproc, load-start, cpu, binary, rts-variant, quick), then
  `boot-dir`, `trunk-obj`, `progs`, `mode` (`measured` or `norm`),
  `bench-runs`, `build-runs`, `build-cpus`; `load-end` last.
- `RH hc a prog mode compile_s run_s init_s run_minus_init_s rss_kb
  runs`: each compiler's `R` row (`hc` is `ghc` or `vhc`), with the
  number of counted runs. Medians over the runs, as the runner's
  (`tools/bench-rows.awk`).
- `RATIO prog R`: VHC `run_minus_init_s` / GHC `run_minus_init_s`, 3
  decimals. If either is 0, R would be `n/a`: `rows.awk` exits 1
  instead (`bench-report` would leave it out of the mean; here it
  means something broke).
- `GEOMEAN R`: the geometric mean of the ratios.

`rows.awk` needs `LC_ALL=C` (`run.sh` sets it): with a decimal comma
locale awk misreads the numbers.

## Method

- R is `bench-report`'s: VHC `run_minus_init_s` over GHC's, both from
  the same session, machine and pin (D117: sandbox numbers are
  relative). The mean is geometric (nofib-analyse's, as
  `tools/bench-report.awk`). `rows.awk` computes it again from the
  group files and `run.sh` checks the two agree.
- INIT: the runner takes INIT off the wall time, at most 0.5 s (D100,
  `tools/bench-rows.awk`). GHC's INIT is `hs_init`, 0.000. Ours is the
  code load: 0.267 to 0.300 s in the full run (medians), under the
  runner's 0.5 s cap since vfasl objects (S07.T05b, D257), so all of
  it is taken off and R has no start-up in it. Before T05b it was
  0.62 to 0.68 s, and 0.12 to 0.18 s stayed in R (T03's numbers
  below).
- `compile_s` of trunk-hc is shown, but it is not S: it includes GHC's
  own frontend and code generation with the plugin (D251 (5)), then
  `vhc-backend` and `vhc-link`.
- Order: all builds first, then the runs program by program, GHC then
  VHC. Finer rounds (GHC run, VHC run, again) would go through the
  runner once per round, and each call pays a warm-up run (VHC's
  `slow` runs are up to about 80 s) and replaces the program's TSV
  file. So drift in the machine's load hits a whole program's runs,
  not single runs. Pin and keep the load low.
- Modes: the full run uses each program's measured mode (the first
  line of its `args`: `slow` for the five). `--quick` uses `norm`;
  its R is not the full run's (start-up and short runs weigh more).

## Result

Full run (`sandbox.tsv`; coordinator, sandbox, 2026-12-10, commit
f48b458, on the vfasl store after T05b): runs pinned to CPU 0, builds
to CPUs 0-3 with `BENCH_JOBS=4`, 3 builds, 1 warm-up and 5 runs, load
1.9 at the start and 1.7 at the end.

| prog | GHC run_s | init_s | run−init | rss_kb | VHC run_s | init_s | run−init | rss_kb | R | trunk-hc compile_s |
|---|---|---|---|---|---|---|---|---|---|---|
| anna | 3.650 | 0.000 | 3.650 | 15152 | 20.470 | 0.292 | 20.190 | 242828 | 5.53 | 7.420 |
| infer | 2.140 | 0.000 | 2.140 | 24132 | 14.710 | 0.267 | 14.431 | 227320 | 6.74 | 1.620 |
| prolog | 1.770 | 0.000 | 1.770 | 13140 | 18.900 | 0.285 | 18.633 | 199160 | 10.53 | 1.340 |
| rewrite | 3.320 | 0.000 | 3.320 | 8264 | 77.570 | 0.300 | 77.303 | 495264 | 23.28 | 1.500 |
| veritas | 1.970 | 0.000 | 1.970 | 9184 | 15.940 | 0.281 | 15.660 | 205788 | 7.95 | 6.570 |
| geometric mean | | | | | | | | | 9.38 | |

Times in s, medians of 5 runs (`slow` mode), RSS in KiB. `run−init`
is `run_minus_init_s`: the median of each run's wall minus INIT, not
`run_s` minus `init_s` of the medians (`tools/bench-rows.awk`).

R: anna 5.53, infer 6.74, prolog 10.53, rewrite 23.28, veritas 7.95;
geometric mean 9.38. `bench-report` gives the same R and mean
(`run.sh`'s cross-check passed). INIT 0.267 to 0.300 s. RSS 194 to
484 MiB against GHC's 8 to 24 MiB (rewrite the most: 484 against 8).
trunk-hc's `compile_s` is about 1.8 to 2.1 times GHC's here, but it
is not S (see "Method").

`sandbox-2.tsv` is a second full run of the same (2026-12-10, commit
062d58f, same pins, load 1.6 to 1.2), made right before the profile
run in the same `R`: R anna 5.76, infer 6.59, prolog 10.20, rewrite
21.73, veritas 8.31; geometric mean 9.31.

Rough, one run, before vfasl objects (T05b), from S07.T03 (sandbox,
`slow`, GHC `-O1` in the same session): anna 22.98/3.72 = 6.2, infer
16.15/2.60 = 6.2, prolog 20.00/1.80 = 11.1, rewrite 77.16/3.44 = 22.4,
veritas 17.08/1.95 = 8.8; geometric mean about 9.7. INIT 0.62 to
0.68 s (0.12 to 0.18 s of it in R). RSS about 225 to 460 MiB against
GHC's 8 to 25 MiB.

Quick run (rewrite, `norm`, 1 run, pinned to CPU 0, 2026-12-10, on
vfasl objects): GHC 0.270 s, VHC 6.790 s (INIT 0.313), R 23.99; RSS
192 MiB against 8 MiB.

No requirement on R at M3: it is M5's (R ≤ 5 per program, spec §1.1).
`bench-report` flags each R > 5; that is information here.

## Limits

- Sandbox numbers above. The human's reference run (same script,
  pinned, on the reference machine) is in `reference.tsv`: see
  "Reference runs".
- No finer interleaving (see "Method").
- The stats in `R/stats/` are the last counted run's only.

## Profile

S07.T04b. Where does VHC's time go on these programs? Exact counts
of the runtime's procedures (forcing, eval/apply, PAPs, primops),
GC and allocation from `+RTS -s`, and a static count of the `case`
sites. Time shares come from the counts times D221's unit costs
(and assumed primop costs): a model, see "Profile method".

    timeout 7200 spikes/s2-trunk/profile.sh [--quick] [--gen] SCHEME R [PROG...]

- `SCHEME`: the Chez binary (absolute).
- `R`: an absolute dir outside the repo, with no `prof-out`,
  `prof-build` or `prof` in it. It may be `run.sh`'s `R`: then the
  `-s` files of `R/stats` (unprofiled) are used for GC, MUT and
  allocation, when `run.sh` ran in the same mode (its `H mode` row).
  Else the profiled run's `-s`. We write only there: `prof-out/`
  (`BENCH_OUT`), `prof-build/` (`BENCH_BUILD_DIR`; the profiled exes
  in `prof-build/a/<prog>/prof/`), `prof/` (dumps `<prog>.dump.tsv`,
  `-s` files, outputs, `--dump-scheme` code `<prog>.dump.ss`),
  `out/` (logs), `profile.tsv`, and the root (`S2_ROOT`).
- `PROG`: default the five; `--quick`: `rewrite`.
- `--gen`: count the generated code too, then dispatch rows (T08, see
  "Dispatch counts (T08)").
- Env: `BOOT_DIR` (required), `S2_ROOT` (the trunk root, absolute;
  default `R/root`; reused when current), `BENCH_CPU` (pins the
  profiled runs), `S2_BUILD_CPUS`, `BENCH_JOBS`, `GHC`.
- `--quick`: `norm` mode; the first program runs twice and its two
  dumps must be equal. About 1 minute in all with a fresh root (the
  root about 45 s of it, peak RSS 2.3-2.5 GB). For agents and
  reviewers. The full run:
  the five in their measured mode (`slow`), once each, about 10
  minutes. The coordinator runs it after `run.sh`, in the same `R`,
  in the background:

      BENCH_CPU=0 S2_BUILD_CPUS=0-3 BENCH_JOBS=4 \
        BOOT_DIR=/path/to/build/boot \
        timeout 7200 spikes/s2-trunk/profile.sh SCHEME R

- stdout: nothing. The rows go to `R/profile.tsv` ("Profile rows").
- Exit 0 ok; 1 wrong result: a run's exit, stdout or stderr is not
  `expected/`, a `rts_way` is not `vhc`, the quick dumps differ, a
  dump is empty, a key define has no count (`force-thunk`, `whnf`,
  and `apply1` and `prim:==^` in the full run, `apply-fn` and
  `prim:+^` in quick); 2 anything else
  (setup, the root or a build fails, a timeout). The no-new-files
  guard runs on every exit path.

### Trunk root

    trunk-root.sh SCHEME F [--profile] [--level N] [--runtime-src DIR] [--build-wrapper FILE]

A fake checkout `F` outside the repo, so a variant runtime never
touches `build/`, the trunk objects (`TRUNK_OBJ`) or the store. `F` gets a copy of
`vhc/`, symlinks `bin tools tests overlay` to the repo, copies of
`build/.toolchain` and `build/gen` (its objects dropped), a symlink
`build/plugin`, then its own `build/obj`, `build/ychr-rt` and
`trunk-obj/`, and `F/scheme`, the `SCHEME` to use with it. Steps:
`rts-config.sh` and `rts-platform.sh` in `F`; the runtime with
`build-prof.ss` (or `--build-wrapper FILE`) at level N; the tools
`trunk-hc.sh` and `trunk-build.ss` need, plain, at level 2 (Chez
leaves the runtime objects alone: they are current; checked, their
mtimes must not change); then
`tools/trunk-build.ss BOOT_DIR/core F/trunk-obj F/trunk-work` from
`F`, so `bin/vhc-backend` resolves to `F`'s objects (`launch.ss`
takes the root from the launcher's path). Then
`SCHEME=F/scheme TRUNK_OBJ=F/trunk-obj F/tools/trunk-hc.sh` builds a
program against `F`'s runtime. About 1 minute (41-52 s here), peak
RSS 2.3-2.5 GB (ghc-internal). `F` is reused when `F/s2-root.done`
holds the same key: the options, the repo's path, Chez (version,
path, sha256 of the binary and its boot files), `BOOT_DIR` and the
store's stamps, and the sha256 of `vhc/`, `tools/`, `bin/`,
`tests/*.sls`, `.toolchain`, `build/gen/ychr`, YCHR's `scheme/`, the
plugin and the spike's own files. `S2_ROOT_FORCE=1` builds anyway.
Only an empty `F` or one with `F/s2-root` is wiped. After the wipe,
`common.sh`'s no-new-files guard runs on every exit path, so a
direct call (T06-T08) is checked too.

`--profile` does four things:

1. the runtime compiles with `compile-profile 'source`: each source
   expression counts how often it runs;
2. `F/scheme` is a wrapper that runs every `--script` under
   `prof-launch.ss`, with `compile-profile 'source` on. Chez counts
   an inlined copy of a profiled procedure only when the code it is
   inlined into is compiled with profiling too (checked on a toy:
   without it, `whnf` showed 21 entries on rewrite instead of about
   1.1 billion; `prim:+^` none). Generated code has no source
   annotations, so it gets no counters of its own: only the
   runtime's inlined copies count. So the trunk objects, the program
   and the exe's trailer go through the wrapper;
3. `F`'s copy of `write-object!` (`vhc/backend/main.sls`) writes plain
   fasl objects, not vfasl. Chez registers a code object's counters
   only when it reads plain fasl (`c/fasl.c`); a vfasl object's
   counters run but nobody can dump them (checked on the toy). Only
   start-up changes; the exe's code is the same;
4. `F`'s copy of `write-object!` also passes the forms through
   `s2-gen-forms` when `prof-launch.ss` defines it (a guarded edit,
   used by `--gen`: "Dispatch counts (T08)").

T06-T08 use `--level 3`, `--runtime-src DIR` (files copied over
`F/vhc`, e.g. `DIR/runtime/primops-int.sls`) or `--build-wrapper`
(e.g. a `cp0-score-limit` wrapper like `spikes/s3-int64/build-rt.ss`;
it gets `S2_BUILD_SS` and `S2_PROFILE` and must end with
`(load-program build.ss)`), with or without `--profile`.

### What profile.sh does

1. H rows into `R/profile.tsv`.
2. `trunk-root.sh SCHEME F --profile`.
3. `make bench-build GROUP=a` with `BENCH_HC=F/tools/trunk-hc.sh`,
   `SCHEME=F/scheme`, `TRUNK_OBJ=F/trunk-obj`, 1 build. Each
   `rts_way` must be `vhc`.
4. `hook.ss` writes `prof/hook.so`: one fasl object that wraps
   `exit-handler`. At exit it writes `(profile-dump-list #f)` to
   `$S2_PROFILE_OUT` (`count path bfp efp`), then calls the old
   handler. The runtime ends through Chez's `exit` (`hs-main`,
   `shutdownHaskellAndExit`), after the `-s` report. Not
   `shutdownHaskellAndSignal`: it kills the process itself, so a
   program that dies by a signal leaves no dump (then its exit is
   not `expected/` anyway: exit 1). Each exe is copied as its `#!` line, then
   `hook.so`, then the rest (Note [Executable] in
   `vhc/backend/link.sls`), same basename.
5. Each program runs once in its mode, from its dir, with its args
   and stdin, as the runner does, with `+RTS -s`. Its exit, stdout
   and stderr must match `expected/`. The dump is sorted. Quick: the
   first program runs twice and the dumps must be equal, leaving out
   `(vhc runtime stats)` (the `-s` report formats the times, so its
   counts move).
6. `prof-rows.ss` on the dump, the `-s` files and `F/vhc`.
7. `vhc-backend compile --dump-scheme` of the program's own modules
   against `F/trunk-obj`, then `dispatch-sites.ss` on that code.
8. With `--gen` only: `dispatch-counts.ss` on the dump ("Dispatch
   counts (T08)").

### Profile rows

`profile.tsv`, tab separated:

- `H key value`: `common.sh`'s rows, then `boot-dir`, `root`,
  `progs`, `mode`, `build-cpus`; per program `stats-<prog>`
  (`unprofiled`: `run.sh`'s `-s`; `profiled`: this run's);
  `load-end` last.
- `P prog file define entries`: each top-level define of the
  runtime that ran, most entries first. `entries` is the largest
  count of the expressions directly in its lambda body (summed over
  `case-lambda` clauses): its calls, inlined ones included. A
  define with no lambda gets its value's count. Defines inside
  `meta-cond` count as top-level.
- `PB prog name count`: four probes: `force-thunk-claim` (the
  claim branch: a thunk forced the first time),
  `force-thunk-not-procedure` (an evaluated thunk, plus the rare blackhole), `over-application`
  (the nested `applyK` calls in `apply2..4-slow`), `whnf-on-thunk`
  (`whnf`'s call of `force-thunk`).
- `G prog key value`: from `-s`: `vhc-bytes-allocated`, `vhc-mut-s`,
  `vhc-gc-s` (elapsed), `vhc-gc-pct` (GC over MUT + GC); with GHC's
  `-s`, `ghc-bytes-allocated` and `alloc-ratio`.
- `M prog part count ns-per-count ms pct-of-MUT`: the model (below).
- `MSUM prog ms pct-of-MUT`: the modelled parts summed.
- `PX prog file:line count`: the 200 busiest lines (the largest entry
  that starts on the line), for what `P` hides.
- `K prog k sites tests`: record dispatch sites (`(cond [(eq? %r
  RTD) …] …)` on `record-rtd`) by the type's number of constructors
  `k`, from its tag table; `?` for a type of another package.
  `tests`: their `eq?` tests, summed (a chain with all arms has one
  test less than arms: the last is the `else`).
- `KT prog type k sites tests`: the same per type, for k ≥ 12.
- `KF prog sites arms`: `case` on fixnum keys (nullary tags or
  literals: the code doesn't say which).
- `KS prog sites tests`: all record sites.

### Profile method

Why Chez's source profiler: it gives exact counts with no change to
the runtime's code. Block profiling needs a source file
(`s/cpnanopass.ss`), and the generated code has none (it is compiled
from s-expressions, Note [Compiling the code] in
`vhc/backend/main.sls`), so the generated code itself is not
counted. `perf` can't name Scheme code (Chez writes no perf map),
and GC is in `-s` anyway. A hand-counted runtime would give the same
counts with more work.

The counts are exact (two runs give the same dump, `(vhc runtime
stats)` aside) but come from a profiled build: counters cost time,
and profile forms may change what cp0 inlines a bit. So MUT and GC
should come from an unprofiled run: the full run is `run.sh` then
`profile.sh` in the same `R`, and `prof-rows.ss` reads `run.sh`'s
`R/stats` (`H stats-<prog> unprofiled`). With no such stats (quick,
or another mode) it falls back to the profiled run's `-s` (`H
stats-<prog> profiled`): its MUT is about 9-10% longer (rewrite
`norm`: 6.55-6.84 s against 6.05-6.18 unprofiled), so the shares come
out a bit smaller. Counters don't allocate, but the profiled exe
loads plain fasl at start-up: about 0.6% more bytes on rewrite
`norm` (INIT 0.70 against 0.31 s).

Internal checks that hold: `force-thunk` = claims + not-procedure;
`apply1..3-slow` = `function-arity`; `pap1` = `apply1-slow`.

Not counted: record constructors (`make-thunk1..8`, `make-thunkv`:
`define-record-type` makes them, no source expression), so thunks
built but never forced are missing; the generated code's own work
(the `case` chains, allocation, calls); Chez primitives.

The model: count × unit cost. The forcing and apply costs are the
micro numbers of D221 (2) and (4) (reference machine, M2). D222 gives
no cost per primop, so the three primop costs are assumptions, not
measured: the least sure part of the model.

| part | count | ns |
|---|---|---|
| `force-claim` | `force-thunk-claim`: thunk built and forced (1.2 alloc + 4.2 claim, link, update) | 5.5 |
| `whnf-evaluated` | `force-thunk-not-procedure` | 1.1 |
| `whnf-value` | `whnf` − `whnf-on-thunk` | 0.18 |
| `apply-fast` | `apply1..4` − 2 × `over-application` | 1.4 |
| `apply-over` | `over-application` (D221 (4): `apply2` on arity 1, the nested apply included) | 6.4 |
| `apply-fn` | `apply-fn`: 5 args or more | 9.5 |
| `pap-table` | `pap1..4` built (D221 (4): built and called, over an exact `apply1`) | 5 |
| `pap-wrapper` | `pap-rest` built | 42 |
| `prim-compare` | compare primops (`==^ /=^ <^ <=^ >^ >=^`, `eqWord^`, `ltChar^`, …): assumed | 1 |
| `prim-int-add-sub` | `prim:+^` + `prim:-^`: assumed | 2 |
| `prim-other` | every other define of `primops-*.sls`: assumed | 2 |

No path is charged twice. An over-application has two `applyN`
entries (the slow outer one and the nested one): both leave
`apply-fast`, and `apply-over` pays for the pair. A slow `applyN`
that builds a PAP stays in `apply-fast`, and the PAP is in
`pap-table` (5 ns over an exact apply, D221 (4)). A slow `applyN`
that calls an arity wrapper stays in `apply-fast`.

Why those primop guesses: D222 (1) puts all compares at about 2.1 ns
of a 15.5 ns knights gap, and Chez inlines them, so 1 ns each; D222
(3) gives `+ -` and the others only against `fx` (−0.2 ns for
`nowrap`), not a cost of their own. On rewrite about 99% of the
primop count is compares.

The unit costs are micro numbers on loops, good to about a factor
1.5 on real code (cache misses, mispredicts), worse for the primops.
So read the ranking and the order of magnitude, not the percent.
`MSUM` against MUT: the rest is the generated code, allocation
outside the runtime and Chez's own primitives. `case` dispatch is
not modelled here: static sites only. T08 counts it with `--gen`
("Dispatch counts (T08)"). D221 (1): about 0.19 ns per failed `eq?` test
when predicted, 5-7 ns per element on a random stream.

### Profile result

Quick runs (`rewrite`, `norm`, 2026-12-10, sandbox, not pinned, load
0.6-2.1, four runs): two dumps equal each time, and the counts of all
runs equal; output as `expected/`. Busiest runtime defines: `whnf`
1,116,203,605 entries (on a thunk 608,785,243), `force-thunk`
637,301,398 (claims 392,165,260; evaluated 245,136,138), `arity-mask`
393,391,271 (inside `apply1..4`), `apply1` 223,305,129, `apply2`
170,084,438, `prim:==^` 44,767,620, `prim:>=^` 39,250,265, `prim:<=^`
19,000,386, `function-arity` 11,005,837, `apply2-slow` 5,753,973
(3,003,611 over-applications), `apply1-slow` 5,250,767, `pap1`
5,250,767, `pap2` 2,751,459; `prim:+^` 1,002,890, `prim:-^` 250,334;
`apply-fn` 3, `pap-rest` 0. `-s` of the profiled runs: 21.56 GB
allocated, MUT 6.55-6.84 s (profiled MUT), GC 3.96-4.43% of MUT + GC.
Model, against the profiled MUT: forcing 36.8-38.4% (claims
31.6-32.9%), eval/apply 8.8-9.2%, primops 1.6-1.7% (Int `+ -`
0.04%); sum 47.2-49.3%. Sites: 36 record sites, all on types with k
= 2 or 3; 41 fixnum `case` sites.

Allocation: VHC 253.4 GB against GHC's 21.0 GB on rewrite `slow`
(T04a's full run, `R/stats`): 12×. Plan §12's line is 10×: an M5
finding, reported here, not a stop.

Full run (`profile.tsv`; coordinator, sandbox, 2026-12-10, commit
062d58f, on the vfasl store): one fresh `R`, `run.sh` (full, its
rows in `sandbox-2.tsv`) then `profile.sh` (full) in it, so GC, MUT
and the allocation ratio come from `run.sh`'s unprofiled `-s`
(`H stats-<prog> unprofiled`); runs pinned to CPU 0. Load 1.6 at the
start, 1.3 at the end. Each run's output was as `expected/`.

Shares as % of the unprofiled MUT (the model; primops assumed), GC
as % of MUT + GC:

| prog | MUT s | GC % | alloc × GHC | forcing % | eval/apply % | PAPs % | primops % (Int `+ -`) | modelled % of MUT |
|---|---|---|---|---|---|---|---|---|
| anna | 16.78 | 15.2 | 5.0 | 29.2 | 5.7 | 0.40 | 1.9 (0.26) | 37.2 |
| infer | 11.12 | 23.5 | 7.1 | 45.6 | 10.6 | 0.03 | 2.7 (0.02) | 58.9 |
| prolog | 16.82 | 5.7 | 3.5 | 29.1 | 8.5 | 0.40 | 3.3 (0.39) | 41.4 |
| rewrite | 67.75 | 2.6 | 12.1 | 44.6 | 9.9 | 0.71 | 1.9 (0.04) | 57.1 |
| veritas | 14.90 | 5.1 | 1.9 | 28.4 | 2.7 | 1.21 | 2.0 (0.49) | 34.3 |

forcing = `force-claim` + `whnf-evaluated` + `whnf-value`; eval/apply
= `apply-fast` + `apply-over` + `apply-fn`; PAPs = `pap-table` +
`pap-wrapper`. First-time forces alone (`force-claim`) are 19.9%
(anna) to 38.2% (rewrite) of MUT: the biggest part everywhere.
Allocation: 1.9× (veritas) to 12.1× (rewrite) GHC's bytes; rewrite's
12× is over plan §12's 10× line: an M5 finding, reported, not a stop.
GC is small except on infer (23.5%) and anna (15.2%).

Counts per run (`P` rows) and static sites (`K`, `KT`):

| prog | `force-thunk` claims | `whnf` | `apply-fn` (past `apply4`) | wrapper PAPs (`pap-rest`) | Int `+ -` calls (share) | record sites (tests) | sites with k ≥ 12 | fixnum `case` sites |
|---|---|---|---|---|---|---|---|---|
| anna | 607,562,488 | 2,554,991,354 | 20,115 | 0 | 21,926,906 (0.26%) | 473 (724) | `BaseDefs.Flag` k = 15: 16 sites, 19 tests | 408 |
| infer | 690,905,317 | 2,945,151,827 | 203 | 0 | 1,084,302 (0.02%) | 13 (17) | none | 14 |
| prolog | 713,159,323 | 2,742,362,996 | 238 | 0 | 32,639,042 (0.39%) | 15 (15) | none | 21 |
| rewrite | 4,704,165,306 | 13,389,453,763 | 3 | 0 | 15,003,229 (0.04%) | 36 (36) | none | 41 |
| veritas | 732,571,570 | 1,203,313,893 | 80,006 | 0 | 36,460,855 (0.49%) | 622 (893) | `Core_datatype.ITrm` k = 12: 121 sites, 243 tests; `Core_datatype.Attribute_Value` k = 24: 16 sites, 25 tests | 355 |

Static histogram of record sites by k (sites, `K` rows): anna k = 2:
39, 3: 105, 4: 126, 5: 25, 6: 9, 7: 74, 8: 79, 15: 16; infer 2: 10,
4: 3; prolog 2: 14, 6: 1; rewrite 2: 24, 3: 12; veritas 2: 171, 3:
82, 4: 106, 5: 40, 6: 42, 8: 44, 12: 121, 24: 16. No type of another
package (`?`) has a site. The chains are short: 1.6 tests per site on
`Attribute_Value`, 2.0 on `ITrm`, 1.2 on `Flag`.

What the numbers suggest (nothing is decided here; T06-T08 decide):

- Item 32 (`case` dispatch on big types, T08): only veritas
  (`ITrm` k = 12, `Attribute_Value` k = 24) and anna (`Flag` k = 15)
  have types with k ≥ 12, and their chains are short (1.2 to 2.0
  `eq?` tests per site). How often those sites run is not known: T08
  needs dynamic counts on veritas and anna first.
  T08 (D260) counts them ("Dispatch counts (T08)"): the chain costs
  under 0.1% of MUT predicted, at most 1.83% in the worst case, so
  item 32 is carried to M5.
- Item 33 (level-3 runtime, T06): forcing is the biggest modelled
  part on all five (28 to 46% of MUT; first-time forces 20 to 38%),
  and D221 (3)'s level-3 gain was on thunk code. If any runtime
  change reaches 10%, this is the likely one; rewrite and infer weigh
  the most.
- Item 35 (`apply5`… or a bigger PAP table, T07): `apply-fn` runs at
  most 80,006 times (veritas) and no wrapper PAP is built anywhere:
  modelled under 0.01% of MUT. These numbers suggest no gain.
  T07 (D259) carries it on these counts: `apply-fn` at 9.5 ns is
  0.0011% (anna), 0.00002% (infer), 0.00001% (prolog), ~0 (rewrite) and
  0.0051% (veritas) of MUT; `pap-rest` is 0 everywhere. Table PAPs are
  0.03 to 1.2%. Even at 10× the unit cost the worst case is 0.05%: no
  `apply5`… and no bigger table. Look again if group B makes such
  calls (M5).
- Item 36 (`nowrap` Int `+ -`, T06): Int `+ -` is 0.02 to 0.49% of
  MUT even at an assumed 2 ns per call, so removing all of it can't
  reach 10%. These numbers suggest no gain on group A.

### What T06-T08 take

- T06 (items 33, 36): `trunk-root.sh F --level 3`, or `--runtime-src`
  with S3's `nowrap` `primops-int.sls` and a score-40
  `--build-wrapper`; the programs built against `F` as in
  `profile.sh` step 3. The Int `+ -` counts bound item 36's gain.
- T07 (item 35): `apply-fn` and `pap-rest` counts per program and
  their modelled share.
- T08 (item 32): `K`/`KT` rows (veritas, anna). Dynamic counts by K
  are not done here. T08 adds them with `profile.sh --gen` ("Dispatch
  counts (T08)").

### Profile limits

- Runtime procedures only; the generated code is not counted.
- Shares are a model on M2's micro unit costs (see above).
- Profiled builds: `F`'s objects are plain fasl and counted; the
  exes are not the ones `run.sh` times.
- One run per program in the full run (counts are exact; the quick
  run checks that).

## Variants (T06)

S07.T06, §14 items 33 and 36, D258. Group A on runtime variants,
each against today's runtime built the same way.

    timeout 7200 spikes/s2-trunk/variants.sh [--quick] [--mode norm|measured] [--rounds N] SCHEME R [VARIANT...]

- `VARIANT`:
  - `l3`: the runtime at optimize-level 3 (item 33). The trunk
    objects and programs are at level 3 already (`--level 3` is
    vhc-backend's default).
  - `s40`: the runtime at `cp0-score-limit` 40 (`build-score40.ss`),
    nothing else changed: the control for `nowrap`.
  - `nowrap`: S3's Int# `+ -` body (item 36, D222), at score 40.
    Made at run time with `spikes/s3-int64/variants/rt-edit.ss
    nowrap` from today's `vhc/runtime/primops-int.sls` into
    `R/nowrap-src/` (S3's committed copy is older than the carry and
    bit primops).
  - `l2`, today's runtime, is always built: the baseline. Default
    variant: `l3`.
- `R`: absolute, outside the repo; fresh, or one `variants.sh` used
  before (`R/s2-variants`). Then the roots are kept (reused if
  current, `trunk-root.sh`'s key) and the rest, `out/` too, made
  again. We write
  only there: `root-V/` (the roots), `build-V/` and `out-V/`
  (`BENCH_BUILD_DIR`, `BENCH_OUT`), `nowrap-src/`, `runs/` (each
  run's `-s`, outputs, time), `out/` (logs), `variants.tsv`,
  `table.md`.
- Env: `BOOT_DIR` (required), `BENCH_CPU` (pins the runs),
  `S2_BUILD_CPUS` (pins the roots and builds), `BENCH_JOBS`,
  `S2_PROGS`, `GHC`.
- `--quick`: `rewrite` (`veritas` if `nowrap` is listed) in `norm`
  mode, 2 rounds, no warm-up. For agents. About 1 minute per fresh
  root (peak RSS about 2.5 GB, about 300 MB on disk each), then under
  a minute of runs. The full run: the five, measured mode (`slow`),
  1 warm-up, 5 rounds. `l2` against `l3` takes about 35 minutes.
  The coordinator runs it, in the background:

      BENCH_CPU=0 S2_BUILD_CPUS=0-3 BENCH_JOBS=4 \
        BOOT_DIR=/path/to/build/boot \
        timeout 7200 spikes/s2-trunk/variants.sh SCHEME R l3

- Exit 0 ok; 1 wrong result (a run's exit or output is not
  `expected/`, a `rts_way` not `vhc`, nowrap's edge test fails); 2
  anything else (setup, a root or build failure, a timeout, a variant
  that did not take effect). The no-new-files guard runs on every exit
  path.

### What variants.sh does

1. H rows into `R/variants.tsv`. With `nowrap`, `rt-edit.ss`.
2. Steps 2 to 4 run per variant, one at a time (memory). The root:
   `trunk-root.sh SCHEME R/root-V` (`l3`: `--level 3`; `s40`: `--build-wrapper
   build-score40.ss`; `nowrap`: that and `--runtime-src
   R/nowrap-src`). The score is in `build-score40.ss`, not in the
   env, so it is in the root's key.
3. Took effect? S3's `probe-inline.ss V nowrap` against the root
   (`H probe-V`). It lists the `primops-int` exports that stay calls
   at levels 2 and 3, and prints how `+` and `-` inline at level 3.
   `l2`'s expansions keep checked `#2%` calls (`fixnum?`, `+`); `l3`'s
   must have none. At score 40, 12 more exports inline (the carry
   ops, the Word2 ops, `mulIntMayOflo`, `byteSwap32`, left and
   logical shifts: 24 calls left of 36 at both levels): `s40` and
   `nowrap` must have fewer calls than `l2`. `nowrap`: `+` and `-`
   must inline (`all-inlined: yes`) with the no-wrap branch (`$fxx+`,
   `$fxx-`), and `edge-test.ss` at level 3 must pass (the 64-bit wrap
   on edge values). Else exit 2 (exit 1 for the edge test). The
   runtime `.so` bytes (`H rt-bytes-V`) are info only: a `.so`'s size
   moves a little between builds of the same source.
   `S2_TEST_L3_ROOT=DIR` probes `DIR` in place of `root-l3`, only to
   test the check: with `root-l2` it exits 2.
4. The programs, as in `profile.sh`, into a fresh `R/build-V` (the
   bench stamp doesn't see the objects). Each `rts_way` must be
   `vhc`.
5. The runs. The exes are run directly, not through `bench-run`: the
   runner's unit is one program's warm-up and runs, and D256 rejected
   interleaving through it. One untimed warm-up per root and program,
   then N rounds; in each round every root runs each program once,
   the root order rotated by one each round. Each run as the
   runner's (args, stdin, cwd, `expected/` check) with `+RTS -s`.
   Wall from `date +%s%N`; the metric is wall minus INIT, at most
   0.5 s off, as the runner's `run_minus_init`.
6. `var-rows.awk`: `VS`, `VG` and `VGEO` rows into `variants.tsv`, the
   table into `table.md`.

### Variant rows

`variants.tsv`, tab separated:

- `H key value`: `common.sh`'s rows, then `boot-dir`, `variants`,
  `progs`, `mode`, `rounds`, `warm-up`, `build-cpus`; per variant
  `root-V` (path and options), `rt-bytes-V` and `probe-V` (`#2%`
  count, calls at levels 2 and 3); with `nowrap`, `edge-test`;
  `load-end` last.
- `V prog variant round run_minus_init init mut gc rss_kb wall`: one
  per counted run; times in s (`-s` elapsed), RSS from
  `/usr/bin/time`.
- `VS prog variant runs median min max init mut gc rss_kb`: medians
  (`run_minus_init` median, min and max, then medians of the rest).
- `VG prog variant ref gain disjoint`: gain = (ref median − variant
  median) / ref median, in %, above 0 is faster; disjoint: the
  min..max ranges don't overlap. Refs: `l2` for all; `s40` too for
  `nowrap` when listed (same score).
- `VGEO variant ref gain`: 1 − the geometric mean of variant median /
  ref median over the programs, in %.

The bar (M2's): a program with a stable gain of 10% or more and
disjoint ranges.

### Variants result

Full run, `l2` against `l3` (`variants.tsv`; coordinator,
2026-12-10, commit 992651d, on the vfasl store): slow mode, 1 warm-up
and 5 rounds, root order rotated, runs pinned to CPU 0, builds on 0-3
with `BENCH_JOBS=4`. Load 3.4 at the start (above the workflow's 3:
the roots and builds), 1.2 at the end. Times in s.

| prog | variant | runs | run−init median | min | max | MUT | GC | rss_kb | gain (disjoint) |
|---|---|---|---|---|---|---|---|---|---|
| anna | l2 | 5 | 20.765 | 19.570 | 22.841 | 17.248 | 3.499 | 242424 |  |
| anna | l3 | 5 | 18.822 | 18.465 | 21.584 | 15.863 | 2.940 | 237836 | vs l2 +9.4% (no) |
| infer | l2 | 5 | 15.673 | 14.240 | 16.306 | 11.550 | 3.891 | 227264 |  |
| infer | l3 | 5 | 15.141 | 14.051 | 15.804 | 11.155 | 3.913 | 218364 | vs l2 +3.4% (no) |
| prolog | l2 | 5 | 18.272 | 17.747 | 19.198 | 17.116 | 1.126 | 198948 |  |
| prolog | l3 | 5 | 17.756 | 16.443 | 18.068 | 16.245 | 1.496 | 195596 | vs l2 +2.8% (no) |
| rewrite | l2 | 5 | 74.442 | 72.356 | 78.340 | 72.432 | 1.762 | 495052 |  |
| rewrite | l3 | 5 | 70.637 | 69.124 | 73.683 | 68.793 | 1.857 | 509276 | vs l2 +5.1% (no) |
| veritas | l2 | 5 | 16.076 | 15.593 | 17.339 | 15.006 | 1.054 | 205420 |  |
| veritas | l3 | 5 | 15.085 | 14.957 | 16.437 | 14.212 | 0.858 | 201868 | vs l2 +6.2% (no) |
| geometric mean | l3 | | | | | | | | vs l2 +5.4% |

Level 3 gains 2.8-9.4% (geometric mean 5.4%), but no program's
ranges are disjoint: under the M2 bar (a stable 10% or more with
disjoint ranges). Item 33 is carried to M5 (D258 (1)). It agrees with
D221 (3) (5.5% on thunk3, 13% on thunk8, micro kernels). anna's 9.4%
is near the bar and its ranges overlap. The human's reference run
(T09) should run `variants.sh … l3` too, to confirm.

Item 36 is not measured: the profile's counts bound it (D256 (4),
D258 (2)). Int `+ -` calls per run: anna 21.9M, infer 1.1M, prolog
32.6M, rewrite 15.0M, veritas 36.5M. Against the unprofiled MUT, at
20 ns a call, far above D222's per-op costs, that is at most
0.2-4.9%; at
nowrap's measured saving of 0.2 ns a call (D222), at most 0.05%. It
can't reach 10% on group A. A `nowrap` run would mostly measure the
score-40 effect, a different question. `nowrap` keeps Int semantics:
its fast branch takes only fixnum + fixnum, whose sum always fits in
Int#. Its cost is `cp0-score-limit` 40 for the whole runtime build.

### Variants limits

- Sandbox numbers above; the reference ones are in "Reference runs".
- `l2` is a root built like the variants, not `build/trunk-obj`: same
  steps, so only the variant differs.
- `l3` changes the whole runtime's level; the inlined runtime code in
  level-3 programs is then unchecked too (docs/backend.md "Debug
  level").
- `s40` and `nowrap` are in the script for quick runs and later
  (M5's Int-heavy programs), not measured here.

## Dispatch counts (T08)

S07.T08, §14 item 32, D260. How often do the `case` sites on big
types run, and how many `eq?` tests fail? T04b counts the runtime
only; here the generated code gets counters too.

    timeout 7200 spikes/s2-trunk/profile.sh --gen [--quick] SCHEME R [PROG...]

Same args, env and exit as `profile.sh` ("Profile"), plus exit 1 when
a count check fails and exit 2 when the `-s` file has no MUT (below).
`--quick`: give `veritas` or `anna` (the only big types); about 1
minute each with a fresh root. The full run is the coordinator's, in
a fresh `R` with T04b's unprofiled `R/stats/` and `R/sandbox.tsv`
copied in, so the shares are of the unprofiled MUT (`--gen`'s own MUT
is no good: counters on every expression of the generated code):

    BENCH_CPU=0 S2_BUILD_CPUS=0-3 BENCH_JOBS=4 \
      BOOT_DIR=/path/to/build/boot \
      timeout 3600 spikes/s2-trunk/profile.sh --gen SCHEME R anna veritas

### Method

- `trunk-root.sh --profile` already edits `F`'s copy of
  `write-object!` (plain fasl). A third guarded edit passes the forms
  through `s2-gen-forms` when it is defined:
  `(compile-to-port (let ([g …]) (if g (g forms path) forms)) port)`.
- `prof-launch.ss` defines `s2-gen-forms`. With `S2_GEN_PROFILE=1`
  it pretty-prints the forms to `X.gen.ss` next to the object `X.so`
  (in the program's own `V/obj`), reads them back with
  `get-datum/annotations`, checks they are `equal?` to the forms
  (else an error, and `vhc-backend` exits 2), and returns the
  annotated forms. Under `compile-profile 'source` every expression
  then gets a counter, named by `X.gen.ss`. Without the env var it
  returns the forms as they are, so the root and plain runs are as
  before.
- `profile.sh --gen` sets `S2_GEN_PROFILE=1` on the programs'
  `bench-build` only, never on the root's trunk build (it unsets it
  at the start). Same `.so` path, same `.vbi`, same runtime and
  compile instance: `vhc-link` sees nothing new. Only the program's
  own modules are counted, not `base` (the trunk objects).
- Then `dispatch-counts.ss PROG DUMP STATS MUT-SRC` (step 8 of "What
  profile.sh does"). It reads each `.gen.ss` of the dump again with
  annotations, takes the types from the tag tables, and finds the
  record sites as `dispatch-sites.ss` does:
  `(let ([%r (record-rtd s)]) (cond [(eq? %r RTD) rhs] … [else rhs]))`.
- K here is the type's **record** constructors (its `%rtd` entries in
  the tag table). Only those are in the chain and would be in a tag
  tree: nullary constructors are fixnums, tested apart (Note [Data]).
  So K is smaller than `dispatch-sites.ss`'s `K` rows, which count all
  constructors: `Attribute_Value` has 3 records of 24, `Flag` 5 of 15,
  `ITrm` 12 of 12. The rows show both.
- Per site, tests t1..tn then `else`: dispatches D = count(t1);
  failed tests F = count(t2) + … + count(tn) + count(else's code).
- Checks (exit 1), per site: what reaches t(i+1), or the else code
  after tn, is count(ti) − count(rhs i); the arms' counts sum to D;
  F ≤ tests × D. And some `.gen.ss` has a count above 0. Quick: the
  two dumps of the first program must be equal, the generated code's
  counts included.
- The model, against MUT:
  - predicted: a failed test costs 0.19 ns (D221 (1), predicted
    branches). A lower bound: it leaves out mispredicts.
  - a tree over K tags costs ⌈log2 K⌉ compares plus a tag load, so
    the most it saves on a site is max(0, F − D × (⌈log2 K⌉ − 1))
    tests (`tree-bound`, K ≥ 12), at 0.19 ns each.
  - worst case: D × 2.8 ns, the biggest tree gain D221 (1) measured
    per dispatch (skewed to the last con, 5.01 → 2.17 ns), on all
    record dispatches (`worst-all`) and on K ≥ 12 (`worst-k12`). As
    if a tree saved that much on every dispatch.
  - cross-check: D221 (1)'s tree gain at K = 20, 1.41 ns per dispatch
    (3.31 → 1.90), times D on K ≥ 20 (`d221-k20`).
  - a tree loses on an unpredictable stream (8.41 → 12.82 ns): each
    site's top-arm share says how skewed it is.

### Dispatch rows

In `profile.tsv`, after the program's `K` rows, tab separated. K is
the record constructors; `total` all constructors.

- `H mut-<prog> unprofiled|profiled`: whose MUT the shares are of;
  `H gen-files-<prog> N`: the `.gen.ss` files in the dump.
- `D prog k sites-run dispatches failed`: record sites by K
  (`?`: a type of another package).
- `DT prog type k total dispatches failed failed-per-dispatch`:
  K ≥ 12.
- `DS prog type k total file:line tests dispatches failed
  top-arm-share`: each K ≥ 12 site that ran, most failed tests first.
  `file:line`: the site in `<unit>/<Module>.gen.ss`.
- `DM prog part count ns ms pct-of-MUT`: `chain-all` (failed tests,
  all record sites), `chain-k12` (K ≥ 12), `tree-bound` (tests a
  tree could save at most, K ≥ 12), `d221-k20` (D on K ≥ 20 × 1.41
  ns), `worst-all` and `worst-k12` (D × 2.8 ns). Percents with 5
  decimals.
- `H gen 0|1` is in the header rows.

The gates (plan §2): chain cost ≥ 30% of MUT on anna or veritas is a
stop-and-ask (it would contradict D221 (1)); a tag-tree variant is
built only if 1.5 × `tree-bound` ≥ 10% of MUT on one of them; else
item 32 is carried to M5.

### Dispatch result

With K = record constructors, group A has one type with K ≥ 12:
veritas's `ITrm` (12). None has K ≥ 20, so `d221-k20` is 0.

Full run (`dispatch.tsv`; coordinator, 2026-12-10, `slow` mode,
pinned to CPU 0, load 0.6 to 1.3; the rows made again with the
reviewed `dispatch-counts.ss` on that run's dumps). Shares of T04b's
unprofiled MUT (anna 16.780 s, veritas 14.901 s). All checks pass.

| prog | dispatches K ≥ 12 | failed K ≥ 12 | record dispatches | failed, all | chain-all % | chain-k12 % | tree-bound % | worst-all % | worst-k12 % |
|---|---|---|---|---|---|---|---|---|---|
| veritas | 1,380,000 | 3,440,000 | 12,360,005 | 5,320,008 | 0.0068 | 0.0044 | 0.0003 | 0.23 | 0.026 |
| anna | 0 | 0 | 109,666,900 | 80,920,700 | 0.092 | 0 | 0 | 1.83 | 0 |

- veritas: `ITrm` 1,380,000 dispatches, 3,440,000 failed tests (2.49
  per dispatch). Busiest site `Unparse.gen.ss:3978`, 11 tests,
  1,000,000 dispatches, 2,560,000 failed, top arm 44%: no tree gain
  (2.56 failed per dispatch, under the tree's 3 extra compares). The
  tree bound, 220,000 tests, comes from four late-skewed sites (top
  arm 100%, where D221 says a tree wins): `Sub_Core3:463` (10 tests)
  and `Sub_Core3:1639` (7) 80,000 each, `Build_Tm:750` (11) 40,000,
  `Sub_Core1:4932` (11) 20,000. `Attribute_Value` (3 records):
  660,000 dispatches, none failed.
- anna: no type with K ≥ 12. `Flag` (5 records) 1,700 dispatches, 900
  failed. Its record sites are mostly on K = 3 (98,262,000
  dispatches, 61,826,500 failed) and K = 7 (7,087,200, 15,068,600).

Predicted, chain cost is under 0.1% of MUT and the tree bound under
0.001%. The worst case, a 2.8 ns gain on every record dispatch, is
1.83% (anna) and 0.23% (veritas); 0.026% on K ≥ 12. All far under the
gates: no variant, item 32 carried to M5.

Quick runs (`norm`, 2026-12-10, sandbox, pinned to CPU 0, a fresh `R`
and root each, load under 1; shares of the profiled MUT, which
counters make longer). Both exit 0, all checks pass. veritas (MUT
3.063 s, the run after the review): exactly 1/5 of the full run's
counts (276,000 `ITrm` dispatches, 688,000 failed; tree bound 44,000
tests; chain-all 0.0066%, worst-all 0.23%). anna (MUT 3.979 s, the
run before the review): 15,659,400 record dispatches, 12,943,300
failed; chain-all 0.062%, worst-all 1.10% (the reviewed script on its
dump).

### Dispatch limits

- Counts are exact, but only for the program's own modules: dispatch
  in `base` code is not counted.
- Only the record chains are counted. Not: the fixnum `case` of
  enumeration types, and the `(if (fixnum? s) …)` that splits a mixed
  type's nullary and record constructors. Sites with no `else` don't
  exist: `record-part` always emits one.
- The cost is a model: D221 (1)'s 0.19 ns per failed test with
  predicted branches, a lower bound. A mispredict costs far more (5-7
  ns per element on a random stream), but a tree would mispredict
  too; `worst-*` bounds that side.
- `--gen`'s MUT is no good (counters on every expression): shares
  need run.sh's unprofiled `R/stats`.
- The `.gen.ss` text is the `--dump-scheme` code; it round-trips
  through `pretty-print` and the reader (checked with `equal?`).

## Reference runs (T09)

Made by the human on the reference machine, 2026-12-11, commit
3839a1d (clean), with `spikes/s07-reference.sh`. Pins: runs on CPU 0
(`BENCH_CPU=0`), builds on CPUs 0-3 (`S2_BUILD_CPUS=0-3`),
`BENCH_JOBS=4`. Load 0.8 at the start of `run.sh`, 1.1 at
`profile.sh`, 1.0 at `variants.sh`.

`spikes/s07-reference.sh [--fresh] OUT [STEP...]` runs all the S07
reference runs in one go, from a checkout of `m3/s07-spikes`:

- `setup`: `make bench-import GROUP=a`, `make build plugin`, `make trunk-build`;
- `s2`: `run.sh` (about 20 min); `prof`: `profile.sh` in the same
  `R` (about 10 min); `h10`: `spikes/h10-startup/run.sh` (about
  10 min); `var`: `variants.sh l3` (about 35 min).

`OUT` is an absolute dir outside the repo. A step leaves
`OUT/<step>.done`; a rerun skips done steps and removes the old
outputs of the step it runs. `OUT/machine.txt` has the git HEAD, the
pins and the load before each step. Copy the rows into the spikes'
dirs by hand: `reference.tsv` is `OUT/s2/sandbox.tsv`,
`reference-profile.tsv` is `OUT/s2/profile.tsv`,
`reference-variants.tsv` is `OUT/var/variants.tsv`, and
`spikes/h10-startup/reference.tsv` is `OUT/h10.tsv`.

### Reference R

Same method as "Result" (3 builds, 1 warm-up and 5 runs, `slow`,
GHC `-O1` rows from the same session). Reference machine,
2026-12-11, commit 3839a1d. Times in s.

| prog | GHC run_s | init_s | run−init | rss_kb | VHC run_s | init_s | run−init | rss_kb | R | trunk-hc compile_s |
|---|---|---|---|---|---|---|---|---|---|---|
| anna | 3.410 | 0.000 | 3.410 | 15180 | 19.740 | 0.275 | 19.465 | 241152 | 5.71 | 6.190 |
| infer | 2.190 | 0.000 | 2.190 | 24240 | 15.160 | 0.261 | 14.899 | 227308 | 6.80 | 1.440 |
| prolog | 1.740 | 0.000 | 1.740 | 13156 | 18.360 | 0.260 | 18.101 | 199364 | 10.40 | 1.260 |
| rewrite | 3.380 | 0.000 | 3.380 | 8460 | 79.670 | 0.259 | 79.411 | 495304 | 23.49 | 1.340 |
| veritas | 1.990 | 0.000 | 1.990 | 9196 | 15.940 | 0.276 | 15.667 | 205772 | 7.87 | 5.950 |
| geometric mean | | | | | | | | | 9.43 | |

Sandbox: 5.53, 6.74, 10.53, 23.28, 7.95; 9.38. Every program is over
R 5 in both, in the same order. INIT 0.259 to 0.276 s (sandbox 0.267
to 0.300).

### Reference profile

`reference-profile.tsv`, from `profile.sh` in the same `R` as the
table above. The counts (`P`, `PB`, `K*` rows) and the allocation are
the same as the sandbox's (the counts are exact; three `stats.sls`
counts of prolog differ by 2 to 4). Shares are of the unprofiled MUT
(16.6, 11.9, 17.2, 77.3, 15.2 s), in % (anna, infer, prolog,
rewrite, veritas):

| part | reference | sandbox |
|---|---|---|
| GC of MUT + GC | 14.3, 20.2, 5.0, 2.1, 4.8 | 15.2, 23.5, 5.7, 2.6, 5.1 |
| forcing | 29.5, 42.7, 28.5, 39.1, 27.7 | 29.2, 45.6, 29.1, 44.6, 28.4 |
| eval/apply | 5.7, 9.9, 8.3, 8.7, 2.7 | 5.7, 10.6, 8.5, 9.9, 2.7 |
| PAPs | 0.41, 0.03, 0.39, 0.62, 1.19 | 0.40, 0.03, 0.40, 0.71, 1.21 |
| primops | 2.0, 2.5, 3.3, 1.7, 1.9 | 1.9, 2.7, 3.3, 1.9, 2.0 |
| sum | 37.5, 55.1, 40.5, 50.1, 33.5 | 37.2, 58.9, 41.4, 57.1, 34.3 |

Forcing is the biggest part everywhere, in both.

### Reference variants

`reference-variants.tsv`: `variants.sh … l3`, 1 warm-up and 5 rounds,
root order rotated, load 1.0 at the start. Times in s.

| prog | variant | runs | run−init median | min | max | MUT | GC | rss_kb | gain (disjoint) |
|---|---|---|---|---|---|---|---|---|---|
| anna | l2 | 5 | 19.468 | 19.409 | 19.599 | 16.671 | 2.779 | 242540 |  |
| anna | l3 | 5 | 18.367 | 18.338 | 18.429 | 15.611 | 2.730 | 236968 | vs l2 +5.7% (yes) |
| infer | l2 | 5 | 14.711 | 14.331 | 14.756 | 11.637 | 3.040 | 227308 |  |
| infer | l3 | 5 | 14.649 | 14.435 | 14.690 | 11.583 | 3.046 | 220724 | vs l2 +0.4% (no) |
| prolog | l2 | 5 | 18.306 | 18.204 | 19.378 | 17.405 | 0.898 | 199164 |  |
| prolog | l3 | 5 | 16.780 | 16.762 | 17.035 | 15.884 | 0.903 | 195400 | vs l2 +8.3% (yes) |
| rewrite | l2 | 5 | 79.216 | 78.407 | 80.004 | 77.456 | 1.713 | 495148 |  |
| rewrite | l3 | 5 | 74.543 | 73.248 | 75.612 | 72.705 | 1.806 | 510144 | vs l2 +5.9% (yes) |
| veritas | l2 | 5 | 15.701 | 15.552 | 15.856 | 14.894 | 0.784 | 205416 |  |
| veritas | l3 | 5 | 15.215 | 15.033 | 15.332 | 14.423 | 0.767 | 202140 | vs l2 +3.1% (yes) |
| geometric mean | l3 | | | | | | | | vs l2 +4.7% |

The ranges are disjoint on all programs but infer (the sandbox had
none). No gain reaches 10%: under the M2 bar, so item 33 stays
carried to M5. anna's gain is 5.7% here, not near the bar; prolog is
now the closest (+8.3%, disjoint ranges; sandbox +2.8%). The gains
moved a lot between the two sessions (anna 9.4 to 5.7, prolog 2.8 to
8.3, infer 3.4 to 0.4), more than the ranges inside one session, so
disjoint ranges in one session do not prove a repeatable gain. The
carry stands.

## M4 (S07)

`spikes/m4-reference.sh` runs `run.sh` (full) in its step `s2`, on the
post-S06 store, in the same session as the timer run. Data:
`reference-m4.tsv` and `sandbox-m4.tsv` (the run's `sandbox.tsv`), with
`reference-m4-table.md` and `sandbox-m4-table.md`. Commit 7b7a29d
(94d5df2 after the rebase onto master, the same code), pinned, 1
warm-up and 5 runs, 3 builds, GHC `-O1` rows from the same session.
Nothing in this spike changed.

### Result (M4, D314)

R, reference (sandbox), against D256's reference run:

| Program | R | D256 reference |
|---|---|---|
| anna | 5.80 (5.76) | 5.71 |
| infer | 6.86 (6.73) | 6.80 |
| prolog | 10.61 (10.60) | 10.40 |
| rewrite | 22.82 (21.88) | 23.49 |
| veritas | 8.07 (8.03) | 7.87 |
| geometric mean | 9.51 (9.37) | 9.43 |

- The mean is +0.8% on M3's, about the timer's share (s4's `on`
  against `off`: +0.9%).
- `bench-report` gives the same numbers (the script's own check
  passed).
- VHC `run_minus_init`, s: anna 20.07, infer 15.17, prolog 18.68,
  rewrite 80.32, veritas 15.90. GHC: 3.46, 2.21, 1.76, 3.52, 1.97.
- INIT 0.266 to 0.284 s (0.272 to 0.283).
- RSS, MiB: anna 254, infer 215, prolog 196, rewrite 456, veritas 203.
  GHC 8 to 23 MiB. D256 had 195 to 484 MiB (`rewrite` 484).

### Decision (M4, D314)

Reported only: the human set no threshold for R against M3. D267's
2% is about the timer delta only (`on` against `off`), and it is met
(s4-timer README). R is M5's.
