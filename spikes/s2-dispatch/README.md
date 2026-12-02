# S2: dispatch, forcing, thunk slots, calls (S06.T01a, T01b)

The M2 part of spike S2 (spec §13), on the m2-bench harness
(`spikes/m2-bench/README.md`). T01a: constructor dispatch, forcing,
lazy field write-back, thunk slot reads, con size. T01b: unknown
calls (eval/apply), linkage, paps of imported funs, alias CAFs. Not
part of `make ci`.

    timeout 900 sh spikes/s2-dispatch/run.sh [--quick] SCHEME SCRATCH
    timeout 900 sh spikes/s2-dispatch/regen.sh SCHEME SCRATCH

SCRATCH: absolute, outside the repo. `--quick` takes about 20 s once
the runtime roots are built in SCRATCH. The full run takes about
6 min for dispatch and force, 3.5 min for calls: close to 10 min in
all, so `S2_GROUPS` picks groups (`dispatch`, `force`, `calls`; the
default is all three), e.g. `S2_GROUPS=calls`. `run.sh` needs no
`make build`; `regen.sh` does.

Expected drift: since S06.T01d, today's dump differs from
`baseline/S2Calls.ss`, and so does every `variants/S2Calls.*.ss`
(they are edits of it). goPapI* and goPapM* now build the pap
directly, and their `%t` thunk code is gone. edit.ss's `value` edit
then matches nothing in those loops. After S06.T01e, goAlias* call
`main:S2Lib.add1` directly, as the `direct` variant does: its edit
then matches nothing there, and the `eta` edit still rewrites `inc`,
which the loops no longer call. edit.ss dies on an edit that changes
nothing; `regen.sh` lets `value` be a no-op (`--noop-ok`). `direct`
still changes goAliasP*. `regen.sh` knows these 7 diffs (their cksums): it
prints a "known drift" note and exits 0 when the files differ only
by them, and exits 1 on any other diff. goAliasP* do not change
(`plusOne` is a primop pap, not an alias). The committed files are
kept as they are: they are the codegen T01b measured, and
`sandbox.tsv` matches them. Quick run with the new baseline swapped
in (sandbox): `s2.pap.imported.thunk` 21.68 → 12.94 ns, 80 → 48
bytes; `s2.pap.map.thunk` 80.85 → 62.97 ns, 320 → 288 bytes. Both
now match their `.value` rows. After T01e: `s2.alias.inc.caf` 3.65
→ 1.49 ns (`.direct` 1.56); `s2.alias.prim.caf` stays (3.43, 3.56).

## Files

| file | what |
|---|---|
| `kernels/src/*.ss`, `kernels/src/s2/decls.sls` | Core sources (tools/vcore-build.ss, `(tests core-src)`); decls.sls has the shared decls, pattern formulas and helpers |
| `kernels/*.vcore`, `kernels/order` | the built kernels, S2Lib first |
| `baseline/*.ss` | `vhc-backend compile --level 3 --dump-scheme` of each kernel |
| `variants/edit.ss` | makes every variant from the baselines; each file starts with a comment naming its edit |
| `variants/*.ss` | the variants (MODULE.VARIANT.ss) |
| `bench.ss` | the driver (selftest.ss pattern): one process per (group, variant, runtime root) |
| `run.sh` | builds rt-l2 and rt-l3, compiles every file with `compile.ss --check`, runs bench.ss |
| `regen.sh` | rebuilds the .vcore files, re-dumps, re-runs edit.ss, diffs all against the committed files; also writes expand/optimize of S2Dispatch, its tree variants, S2Calls and its variants to SCRATCH/regen/opt |
| `sandbox.tsv` | full runs in the sandbox: T01a's (dispatch, force) and T01b's (calls), see "Result" |
| `reference.tsv` | the human's reference run (pinned), see "Reference run" |

## Kernels

Cons are numbered from 1 in tag order (con 1 ... con K).

- **S2Lib**:
  - Types: `T2`, `T5`, `T20` (cons with one lazy Int field),
    `M5 = N0 | N1 | R2 Int | R3 Int | R4 Int`, `Box Int`,
    `P2 = Q1 Int Int | Q2 Int Int`.
  - Funs and values: `add1`, `add3`, `add8` (1 + the sum); `keep1`,
    `keep2` (a case on a T2 / P2); Int tops `i0`–`i20`; one element
    top per con; `box1 = Box i1`; `evOne = add1 i0` (a CAF).
  - For S2Calls (T01b): `add2`, `add4`, `add5`, `add9` (1 + the sum);
    `mk1` (arity 1, gives a fun of 1 more arg) and `mk3` (arity 3,
    gives a fun of 2 more): 1 + the sum of all their args; `twice f
    x = f (f x)`; `addc a b`: `a + 2 (b rem 6) + 1` by a 6-arm case
    on `b rem 6` (big enough that cp0 does not inline it, see
    Method); `mapI`, `sumAcc` (a lazy map and a strict sum over
    `[Int]`); `xs3 = [1, 2, 3]` (static con tops). Adding them
    changed no T01a define (only new defines).
  - Regular patterns: eight cyclic lists of period 200 as static con
    tops (one rec group each, built in reverse order, so only one
    patch per list). `u`: element i is con (i mod K) + 1. `f`: 90%
    con 1, the rest cycle over the others. `l`: 90% con K, the rest
    cycle over the others. The branch predictor learns all of these.
  - Random patterns: `pat5r`, `pat5rl`, `pat20r`, `pat20rl`, 2^20
    elements each, longer than any predictor's history. Static tops
    would be far too big, so a CAF builds each list at its first
    force (the warm-up round), from an LCG (minstd:
    s' = s · 48271 rem 2^31 − 1, a fixed seed per list). `r`: con
    (s rem K) + 1. `rl`: con K unless s rem 10 = 9, else con
    ((s quot 10) rem (K − 1)) + 1. The builder forces each element
    before it goes in the list, so the cars are the same element
    values as in the static lists: the per-element whnf is the same
    in every pattern and variant.
  - A con top whose field is `I# k` itself becomes a CAF (the arg is
    not an atom); so are cells holding a nullary con. Hence the Int
    and element tops.
- **S2Dispatch**:
  - `goKA n xs acc` walks the list and does
    `case x of C1 a -> ... acc +# 1#; ... Ck a -> ... acc +# k#`.
    The field is unused (cp0 drops its read).
  - The random lists end: their go also takes the head and starts
    again from it at `[]` (once every 2^20 steps). `--quick` and the
    `check 1000` never get that far: only the full run checks the
    restart.
  - `floor` has only a DEFAULT alt: whnf of the element, no dispatch.
  - `goAlloc1`/`goAlloc2` build an `A2` (one field) or a `Q1` (two
    fields) per step and pass it to `keep1`/`keep2`, so it can't be
    dropped.
  - Three copies A, B, C of each.
- **S2Force**: the forced value is a loop parameter passed on
  unchanged, not a list element (list write-back would replace an
  evaluated thunk by its value after one pass).
  - `Value` (x = i1), `Evald` (x = evOne).
  - `Cheap`: `let t = add1 (I# acc) in case t of ...`.
  - `Fieldwb`: `case box1 of Box f -> case f of ...`.
  - `FieldwbT`: `let b = Box evOne in case b of Box f -> ...`.
  - `Slot1/3/8`: `let t = addK x i0 ... in case t of ...`, a thunk1,
    thunk3 or thunk8 per step.
- **S2Calls** (T01b): `goK n [f] acc`, one step adds to acc. `f` is a
  fun param, given by `loopK` (an S2Lib fun), so a call of `f` is an
  unknown call: `(apply1 (whnf f) ...)`. Three copies A, B, C.
  - `Ap1`, `Ap2`, `Ap3`, `Ap4`, `Apf`: `f` gets exactly its arity
    (`add1` ... `add5`; args `I# acc`, `I# n`, then `i0`s).
  - `Ap1d`, `Ap2d`, `Apfd`: the same call of `add1`, `add2`, `add5`
    by name, a known call through S2Lib's top-level variable.
  - `Ap2o`, `Apfo`: `Ap2`'s and `Apf`'s code with `f = mk1` / `mk3`
    (over-application: call, then apply the result).
  - `Ap1u`: `case f (I# acc) of g -> g (I# n)`, `f = add2`: apply1
    builds a table pap, a second apply1 calls it. `Ap1w`: the same
    with `add9`, so the pap is a wrapper (9 > 8 params), called by
    apply-fn with 8 args. `Apfu`: apply-fn with 5 args to `add8`
    (a pap of 5 args is always a wrapper), then apply3.
  - `Link`: `addc (I# acc) (I# n)` then `addc` again on the result:
    two calls of S2Lib's `addc` per step.
  - `PapI`: `let h = add2 (I# n) in twice h (I# acc)`. `add2` is
    imported, so lowering makes `h` a thunk (`make-thunk1` whose code
    builds the pap lambda; D216 (9)). `PapO`: the same with
    `add2own`, a copy of `add2` in S2Calls: an own fun's pap is a
    value, a lambda built at once. `PapM`:
    `sumAcc (mapI (add2 (I# n)) xs3) 0#` added to acc: the stage's
    `map (f x) xs`, 3 elements per step.
  - `Alias`: `inc (I# acc)`, `inc = add1` a top of S2Calls: a CAF
    (D216 (2)), so each call is `(apply1 (whnf inc) acc)`. `AliasP`:
    `plusOne acc`, `plusOne = (+#) 1#`: also a CAF (its thunk gives
    the eta lambda of the primop).
  - Each step adds `c + d*n` to acc (n counts down to 1), so a loop
    gives `c*N + d*N(N+1)/2`; `Link` adds `2*(2 (n rem 6) + 1)`.
    bench.ss has c, d and the Link sum.

## Rows

All loop rows: ns per iteration, plus `-bytes` (per iteration), `-gc`
(GC ns per iteration) and `-gc-count` (per run). Every process has
`s2.run.GROUP.VARIANT.rtlN-proc-wall`, `-proc-cpu`, `-rss`. H rows:
the m2-bench ones plus `n`, `rounds`, `period 200`,
`config l3.cp0def.tripdef` (generated code at level 3, cp0 default,
trip default; the dispatch and alloc rows run against the level-2
runtime).

| row | spec | what |
|---|---|---|
| `s2.dispatch.{K2,K5,K20,M5}.PATTERN.VARIANT` | §8.1 | one dispatch per element. PATTERN: `uniform`, `skewfirst`, `skewlast` (regular, period 200); `random`, `randomlast` (LCG, 2^20). K2 and M5: uniform only; random patterns: K5 and K20 |
| `s2.dispatch.floor.uniform.VARIANT` | | the loop without dispatch, in each variant's process |
| `s2.alloc.{con1,con2}.{base,tagfield}` | §8.1 | one A2 (1 field) / Q1 (2 fields) built per step, today's layout vs a tag field; the `-bytes` row is the con's size |
| `s2.force.value.{whnf,noforce}.rtlN` | §8.2 | whnf on a fixnum; noforce: none |
| `s2.force.evald-thunk.whnf.rtlN` | §8.2 | whnf on an evaluated thunk |
| `s2.force.cheap-thunk.{thunk,direct,alloc-only}.rtlN` | §8.2 | thunk1 of add1 built and forced / add1 called / thunk built and stored in `%sink`, add1 called |
| `s2.force.field-wb.{wb,plain,whnf}.rtlN` | §8.2, D212 | lazy field holding a value: write-back test (today) / field as read / whnf, no store |
| `s2.force.field-wb-thunk.{wb,plain,whnf}.rtlN` | §8.2 | fresh Box of an evaluated thunk: force and store (today) / strict field (whnf at build) / force, no store |
| `s2.slot.{thunk1,thunk3,thunk8}.base.{rtl2,rtl3}` | §8.2, §9.1 | thunk built and forced, its code reads and clears its slots with the runtime's accessors; runtime at level 2 or 3 |
| `s2.slot.{thunk3,thunk8}.unsafe.rtl2` | §9.1 | the same with `record-accessor`/`record-mutator` on the quoted thunk rtd |
| `s2.call.{apply1,apply2,apply3,apply4,applyfn}.exact` | §8.5, D199 | `Ap1` ... `Apf`: eval + applyN / apply-fn, exact arity |
| `s2.call.{apply1,apply2,applyfn}.direct` | §8.5 | `Ap1d`, `Ap2d`, `Apfd`: the same call, known |
| `s2.call.apply2.over`, `s2.call.applyfn.over` | §8.5 | `Ap2o`, `Apfo`: more args than the arity |
| `s2.call.apply1.under`, `.under-wrapper`, `s2.call.applyfn.under` | §8.5, D199 | `Ap1u` (table pap), `Ap1w`, `Apfu` (wrapper paps): pap built and called per step |
| `s2.link.addc.VARIANT` | §9.1, D78 | `Link`: VARIANT `cell-other` (today: S2Lib's top-level variable), `cell-same`, `known`, `inlined` |
| `s2.pap.imported.{thunk,value}`, `s2.pap.own.value` | §7.3, D216 | `PapI` today (thunk) and as a value; `PapO` |
| `s2.pap.map.{thunk,value}` | §7.3 | `PapM`, per step (3 elements) |
| `s2.alias.{inc,prim}.{caf,direct,eta}` | D216 (2) | `Alias`, `AliasP` today (caf), calling the target, an eta lambda top |

Dispatch variants (one process each; tree variants give only the K20
and floor rows):

| variant | §8.1 | record part of a case |
|---|---|---|
| `eqchain` | yes | today: `(let ([%r (record-rtd s)]) (cond [(eq? %r RTD) ...] ...))` |
| `recchain` | yes | `(cond [(record? s RTD) ...] ...)` |
| `tagtab`, `tagtab-tree` | yes | `(case (data->tag s) ...)`: the runtime's eq-hashtable, a call |
| `eqht`, `eqht-tree` | yes | `(case (eq-hashtable-ref %tags (record-rtd s) #f) ...)`, one module table |
| `rtdtag`, `rtdtag-tree` | yes, internal only | the tag lives in the con's rtd: an instance of `s2:con-rtd`, a subtype of `#!base-rtd`, made with Chez's undocumented `$make-record-type-descriptor`; `(case ((record-accessor %crr 0) (record-rtd s)) ...)` |
| `parenttree` | no (con rtd with a parent, D200) | T20's con rtds get field-less, non-sealed parent rtds that form a balanced binary tree; a tree of `(record? s NODE)` tests. Documented API, objects unchanged. The runtime's tag table refuses an rtd with a parent, so S2Lib.parenttree drops T20's (data->tag would fail on T20: not used here). K20 only |
| `tagfield`, `tagfield-tree` | no (reference) | tag as field 0 of a common parent `s2:tagged`: `(case ((record-accessor %prtd 0) s) ...)` |

`-tree`: the K = 20 part is a balanced tree of `(fx< %t TAG)` tests
(depth 4–5); the others stay linear. `rtdtag`, `parenttree` and
`tagfield` also change S2Lib, where the objects are built
(`variants/S2Lib.*.ss`).

Calls variants (one process each; each gives only the rows of the
loops it changes; the baseline process gives all calls rows):

| variant | rows | edit of `baseline/S2Calls.ss` |
|---|---|---|
| (baseline) | all | `link.addc.cell-other`, `pap.*.thunk`, `pap.own.value`, `alias.*.caf`, `call.*` |
| `cell-same` | `link` | S2Lib's `addc` copied in as `main:S2Calls.addc`, called through that variable |
| `known` | `link` | `(define goLinkX (letrec ([%addc ADDC]) LOOP))`: a known procedure |
| `inlined` | `link` | each call is `(ADDC X Y)`; cp0 puts the body in the loop |
| `value` | `pap.imported`, `pap.map` | `(make-thunk1 CODE ARG)` → `(let ([PARAM ARG]) BODY)`, BODY the thunk code's body: the pap lambda built at once (what T01d would emit) |
| `direct` | `alias` | the loop calls the target: `(main:S2Lib.add1 X)`, or plusOne's lambda applied (cp0 inlines it) |
| `eta` | `alias` | `inc` and `plusOne` are lambda tops (`(lambda (%x) (main:S2Lib.add1 %x))`, the primop's eta lambda), called by name |

## Method

- The m2-bench method: 3 copies per loop, 1 warm-up and 5 counted
  rounds (`--quick`: 2), `(collect)` before each, result checked
  (closed form over the pattern weights, `bench.ss`; for the random
  lists bench.ss runs the same LCG), n from the env (3·10^7;
  `--quick` 10^6; a multiple of the period). Every file is also
  compiled with `compile.ss --check` (`check`: the A loops on 1000
  steps).
- The result check catches a wrong con→alt mapping: in the random
  lists each con has its own count, so swapping two alts changes the
  sum.
- Baseline = today's codegen, captured as `--dump-scheme`. Variants
  are mechanical edits made by `variants/edit.ss`: the dumps read back
  and print byte for byte with `pretty-print`, so
  `diff baseline/X.ss variants/X.V.ss` shows only the edit, and
  `regen.sh` keeps them in step with codegen.
- One process per variant file, so code placement and heap state are
  alike and a crash stays local. The floor row in each dispatch
  process shows process-to-process drift (1.43–1.45 ns).
- Chez's `case` is a chain of `eq?` tests, not a jump table (`$case`
  in `s/syntax.ss`). A table variant can therefore only win with a
  hand-written tree (or the jump-table analogue below, not
  measured), hence the `-tree` variants.
- Regular patterns measure predicted branches; random patterns
  measure mispredicts. Estimate, not measured (no perf counters):
  the `eq?` chain mispredicts about once per element (its exit), a
  tree of about 4.3 data-dependent tests about twice. Both sides are
  reported.
- `-rss` differs by variant for a reason that is not the variant:
  the tree processes run only the K20 rows, so they build only the
  two K20 random lists (about 93 MB against 160 MB). The timed runs
  allocate nothing (`-bytes` and `-gc` are 0 in every dispatch row).
- Level-3 rows: the kernel is compiled against each root (the inlined
  thunk accessors come from the root's own compile). `rtl3` rows give
  the cost of the runtime's checks, nothing else (a level-3 runtime may
  hide bugs).
- `expand/optimize` (SCRATCH/regen/opt) shows cp0 keeps the `eq?`
  chain and the trees, and drops the unused field reads.
- Calls (T01b):
  - Every call site sees one `f` each step, so the indirect call in
    applyN is always predicted. A site that sees many funs (a
    `map` over different funs) also pays a mispredict there (not
    measured): today's apply rows are a lower bound.
  - Linkage: `addc`'s arm comes from `n rem 6`, so it cycles
    (predicted). It is the same body in all four variants; the rows
    compare the call, not the body. The body also calls
    `prim:remInt^` out of line (the runtime's `remInt#` is not
    inlined; T02's question), the same in all four.
  - cp0 check (regen.sh, SCRATCH/regen/opt): in `known`, `%addc`
    stays a call (two call sites, the body is over cp0's inline
    limit); in `inlined` no call to addc is left; `cell-same` calls
    `main:S2Calls.addc` through its variable. The `value` variant's
    pap lambda is built in the loop and passed to `twice`; `direct`
    of `plusOne` folds to a `+`; `eta` calls the tops by name.
- Decision rule (stage): ≥ 10% on the kernel, min/max ranges
  disjoint, local, no contract change. Also, a gap under 0.5 ns
  decides nothing (placement noise, chez-pin), so K = 2 decides
  nothing.
- Not measured:
  - `.unsafe-prims` (`record-ref/unchecked` is not in the
    `(vhc runtime)` umbrella; internal variant only).
  - Unknown calls at a site that sees many funs (see Method).
  - The jump-table analogue: an indirect call through a vector of
    per-alt procedures, indexed by a tag. One indirect mispredict per
    element, so it might not lose on random streams; but in Chez
    each alt becomes a closure or a lifted procedure with its free
    variables as args, which likely costs more than it saves.

## Result (`reference.tsv`; `sandbox.tsv` has the first numbers)

The numbers below are from `reference.tsv`: the human's run on an
idle, pinned machine (2026-12-01, commit d0bd179, see "Reference
run"). Where a line says "sandbox", it is a number from `sandbox.tsv`
that the reference run changed in a way that matters (the notes name
them). Ratios were close in the two runs: most medians moved under
5%.

`sandbox.tsv` holds two full runs: T01a's dispatch and force groups
(`H t01a.*`, commit 01768e8's parent, load 1.56), kept as they were,
and T01b's calls group (`S2_GROUPS=calls`, the plain H rows). The
three groups together take close to 10 min, so T01b did not re-run
the T01a groups. T01b added defines to S2Lib (only new ones; the
dispatch and force code is the same), so T01a's rows still stand.

### Dispatch, forcing, slots (T01a)

Pinned (cpu 0), load 0.60 at the start, nproc 24. Medians, ns per
element. Floor 1.42.

| kernel | eqchain | recchain | tagtab | tagtab-tree | eqht | eqht-tree | rtdtag | rtdtag-tree | parenttree | tagfield | tagfield-tree |
|---|---|---|---|---|---|---|---|---|---|---|---|
| K2 uniform | 1.52 | 1.55 | 5.92 | | 2.69 | | 1.51 | | | 1.43 | |
| K5 uniform | 1.81 | 1.94 | 5.98 | | 3.10 | | 1.71 | | | 1.57 | |
| K5 skewfirst | 1.53 | 1.62 | 7.12 | | 2.71 | | 1.51 | | | 1.50 | |
| K5 skewlast | 1.98 | 2.15 | 7.22 | | 3.21 | | 1.90 | | | 1.86 | |
| K5 random | 6.35 | 6.67 | 14.37 | | 11.26 | | 7.01 | | | 6.39 | |
| K5 randomlast | 2.66 | 3.03 | 8.02 | | 4.58 | | 2.63 | | | 2.69 | |
| K20 uniform | 3.31 | 3.62 | 7.38 | 6.33 | 4.10 | 3.12 | 2.72 | 1.90 | 2.45 | 2.71 | 1.76 |
| K20 skewfirst | 1.68 | 1.82 | 7.33 | 7.50 | 2.92 | 3.21 | 1.65 | 1.68 | 2.26 | 1.60 | 1.69 |
| K20 skewlast | 5.01 | 6.51 | 10.35 | 8.02 | 6.41 | 3.40 | 4.56 | 2.17 | 3.16 | 4.33 | 1.96 |
| K20 random | 8.41 | 9.54 | 18.69 | 20.31 | 14.06 | 17.28 | 8.57 | 12.82 | 15.45 | 7.77 | 12.01 |
| K20 randomlast | 5.24 | 6.26 | 10.42 | 8.04 | 6.17 | 4.95 | 4.44 | 3.44 | 4.43 | 4.38 | 3.32 |
| M5 uniform | 1.54 | 1.67 | 4.24 | | 2.52 | | 1.53 | | | 1.50 | |

- `eq?` chain, predicted branches: about 0.19 ns per failed test
  (K20 skewlast 5.01 − floor 1.42 over about 19 tests). On a random
  stream it costs about one mispredict plus about K/2 cheap tests:
  K5 random 4.9 ns over the floor, K20 random 7.0 ns.
- `record?` chain: slower everywhere. `data->tag`: a call, 4–10 ns
  over the chain. A module eq-hashtable: about 1.2 ns over a
  first-test hit, much more on random streams.
- A fixnum tag with a tree (`rtdtag-tree`, `tagfield-tree`):
  - wins on predictable or skewed streams: K20 uniform 3.31 → 1.90
    (−43%), skewlast 5.01 → 2.17 (−57%), randomlast 5.24 → 3.44
    (−34%); ranges disjoint, except `rtdtag-tree` randomlast (one
    slow round: max 5.40 against the chain's min 5.18; the
    `tagfield-tree` range is disjoint, 3.32 [3.24, 3.60]);
  - loses on a uniform random stream: K20 random 8.41 → 12.82
    (+52%; tagfield-tree +43%). Likely about 2 mispredicts per
    element against 1 for the chain (an estimate);
  - skewfirst: no change (the chain hits its first test).
- Linear `rtdtag`/`tagfield` (a fixnum `case`, still a chain): a
  little better than the chain on predictable streams (K20 uniform
  2.72 vs 3.31: `eq?` against an immediate, not a relocated rtd
  constant), about the same on random ones (8.57 / 7.77 vs 8.41).
- `parenttree`: between the two. K20 uniform −26%, skewlast −37%,
  randomlast −15%, but skewfirst +34% and random +84% (a `record?`
  test with ancestry costs more than an `fx<`).

| alloc | ns | bytes/iter |
|---|---|---|
| con1 (A2): base / tagfield | 2.14 / 2.23 | 16 / 32 |
| con2 (Q1): base / tagfield | 2.20 / 2.09 | 32 / 32 |

Chez rounds objects up to 16 bytes, with one header word. So a tag
field adds 16 bytes to every con with an odd number of fields (1
field: 16 → 32, 3 fields: 32 → 48) and nothing to a con with an even
number (it fills the spare slot). Nullary cons are fixnums either
way.

| forcing | ns | bytes/iter |
|---|---|---|
| value: whnf / noforce | 0.98 / 0.80 | 0 |
| evaluated thunk: whnf, rtl2 / rtl3 | 2.10 / 1.85 | 0 |
| cheap thunk: thunk / direct / alloc-only | 7.00 / 1.54 / 2.78 | 32 / 0 / 32 |
| field holding a value: wb / plain / whnf | 1.50 / 1.10 / 1.26 | 0 |
| fresh Box of an evaluated thunk: wb / plain (strict) / whnf | 2.76 / 2.44 / 2.74 | 16 |

- A cheap thunk: about 1.2 ns to allocate (32 bytes; `alloc-only`
  also pays a `set!` with its write barrier), about 4.2 ns for claim,
  link, update and the extra call.
- whnf on a value: 0.18 ns.
- Lazy fields: write-back has no measurable cost over a plain whnf
  (wb 1.50, whnf 1.26: 0.24 ns, ranges overlap, under the 0.5 ns
  floor; sandbox 1.51 vs 1.48): the store is not on the path when the
  field holds a value.
  The `thunk?` test that any lazy field needs costs 0.16 ns (whnf −
  plain: 1.26 − 1.10); a strict field saves it. `wb` is 0.40 over
  `plain`: that test plus the 0.24 ns above, which is not measurable. In
  the FieldwbT row `wb` (2.76)
  and `whnf` (2.74) are equal with overlapping ranges: placement
  noise, nothing to read in it.

| slots | rtl2 | rtl3 | unsafe (rtl2) | bytes/iter |
|---|---|---|---|---|
| thunk1 | 7.21 | 6.80 | | 32 |
| thunk3 | 8.70 | 8.22 | 8.28 | 48 |
| thunk8 | 13.04 | 11.31 | 11.85 | 80 |

- Unsafe accessors in the code procedure: −0.42 ns on thunk3 (4.8%,
  under the 0.5 ns floor) and −1.19 ns on thunk8 (9.1%, ranges
  disjoint, under 10%). The sandbox runs gave 5.4% / 11% and 9.5% /
  8.7%: thunk8 sits at the 10% line.
- The level-3 runtime: thunk3 −5.5%, thunk8 −13% (sandbox: −10% and
  −12%). §14 item 33 stays carried to M3. It also speeds up
  `force-thunk` and
  `whnf`, not only the slot reads.

### Calls (T01b)

Pinned (cpu 0), load 0.60 at the start, nproc 24. Medians in ns per
step, [min, max], bytes per step.

| eval/apply | ns | [min, max] | bytes |
|---|---|---|---|
| apply1 exact / direct | 2.88 / 1.45 | [2.66, 3.00] / [1.42, 1.52] | 0 / 0 |
| apply2 exact / direct | 3.67 / 2.32 | [3.49, 3.88] / [2.07, 2.41] | 0 / 0 |
| apply3 exact | 3.48 | [3.47, 3.54] | 0 |
| apply4 exact | 4.35 | [3.95, 4.45] | 0 |
| apply-fn exact (5 args) / direct | 12.91 / 3.45 | [12.57, 13.55] / [3.34, 3.65] | 80 / 0 |
| apply2 over (mk1: call + apply1) | 6.41 | [6.26, 6.50] | 16 |
| apply-fn over (mk3: call + apply-fn of 2) | 26.07 | [24.88, 26.86] | 160 |
| apply1 under: table pap + apply1 | 8.23 | [7.70, 8.69] | 32 |
| apply1 under-wrapper: wrapper pap + apply-fn of 8 | 43.23 | [42.74, 44.30] | 352 |
| apply-fn under: wrapper pap of 5 + apply3 | 41.12 | [39.62, 42.08] | 272 |

- An exact unknown call costs about 1.4 ns over a direct call by
  name, for apply1 and apply2 (2.88 vs 1.45, 3.67 vs 2.32; only these
  two and apply-fn have a direct row).
- apply-fn costs about 9.5 ns over a direct call with 5 args: it takes
  a rest list (5 pairs, 80 bytes) and calls through `apply`.
- A table pap: built and called, about 5 ns over an exact apply1 and
  32 bytes. A wrapper pap is about 5× that (41–43 ns, 270–350 bytes):
  the rest list, `append`, `apply`. Every pap of 5 or more args is
  a wrapper.

| linkage (2 calls of addc per step) | ns | [min, max] |
|---|---|---|
| cell-other (today: S2Lib's variable) | 6.74 | [6.68, 7.06] |
| cell-same (own top-level variable) | 7.13 | [6.74, 7.52] |
| known (letrec) | 6.23 | [6.13, 6.50] |
| inlined | 5.65 | [5.59, 5.85] |

No row allocates (`-bytes` 0).

- A known call is a little faster than a call through a top-level
  variable: 6.74 vs 6.23 per step (2 calls; 0.5 ns, 0.25 per call,
  7.5%, ranges disjoint): small but stable, under the 10% line, so
  D78 stays. In the sandbox the ranges overlapped (6.81 vs 6.31, 7%)
  and in 2 of 4 runs (2 full, 2 quick) `known` was slower than
  `cell-other`; its min is about 6.2 in all. Same
  module or another `.so`: 7.13 vs 6.74 (sandbox 6.95 vs 6.81),
  overlapping: same mechanism.
- `addc` also calls `prim:remInt^` out of line (a third call per
  step), which dilutes the percentages; the ns gaps are what count.
- Inlining the body: 6.74 → 5.65 per step, 1.1 ns (16%, ranges
  disjoint), on a small callee.

| paps | ns | [min, max] | bytes |
|---|---|---|---|
| imported: thunk (today) / value | 21.54 / 13.34 | [21.23, 22.20] / [12.87, 14.07] | 80 / 48 |
| own: value (reference) | 14.02 | [13.42, 14.27] | 48 |
| map over 3 elements: thunk / value | 80.44 / 67.56 | [79.40, 82.15] / [65.32, 69.57] | 320 / 288 |

- A pap of an imported fun as a value saves 8.20 ns per pap (−38%)
  and 32 bytes (the thunk1), ranges disjoint. It then costs the same
  as an own fun's pap (13.34 vs 14.02, overlapping).
- In `map (add2 n) xs` with 3 elements: −16% (12.9 ns per step,
  about 4.3 ns per element), ranges disjoint. More than the saved
  thunk (8.20 ns): with a thunk each `f y` also forces `h` (an
  evaluated thunk after the first), an estimate of where the rest
  goes.

| alias tops | caf (today) | direct | eta | bytes |
|---|---|---|---|---|
| inc = add1 | 3.84 [3.59, 3.93] | 1.50 [1.42, 1.82] | 2.04 [1.80, 2.24] | 0 |
| plusOne = (+#) 1# | 3.63 [3.37, 3.75] | 0.84 [0.81, 0.87] | 1.30 [1.28, 1.53] | 0 |

- A call through an alias CAF is whnf of the top + apply1: about
  2.3 ns over calling the target (−61%), 1.8 ns over an eta lambda top
  (−47%). For a primop pap, direct lets cp0 fold the call to a `+`.

## Decides (input for D221)

- Dispatch:
  - The `eq?` chain stays right for small types (K ≤ 5) and on the
    random streams measured (K5 and K20; K5 has no tree variant).
  - A fixnum tag with a tree wins 34–57% at K = 20 on predictable
    streams or streams skewed toward late cons (no change when
    skewed toward con 1), but loses about 50% on a uniform random
    one. It is no clear win: which side real code sits on (an
    interpreter's opcode stream, say) decides. M3's group-A
    interpreters can tell.
  - The tag field (reference) is against §8.1 and adds 16 bytes to
    every con with an odd number of fields (one-field cons double,
    16 → 32): the stop-and-ask on §8.1 carries both the speed (both
    sides) and the size. It buys nothing over `rtdtag` (same speed),
    so its only case is avoiding `rtdtag`'s undocumented Chez entry.
  - `rtdtag` gives the tag's speed with unchanged objects (§8.1
    holds) but needs an undocumented Chez entry
    (`$make-record-type-descriptor`; fasl of extended rtds checked
    here only). So: internal variant only, D entry and §14 item for
    M3, not T01c.
  - `parenttree`: documented API, no field, objects unchanged, but
    con rtds with a parent (against D200 / §8.1's "sealed, no
    parent", and the runtime tag table must accept them). Gains
    smaller than the tag tree, losses larger. A candidate for the
    §14 item, not T01c.
  - `eqht-tree` (portable): wins on K20 skewlast only and loses at
    K ≤ 5 and on random streams.
  - Slope for M3's interpreters: about 0.19 ns per extra con before
    the match with predicted branches; about 5–7 ns per element on a
    random stream (a mispredict dominates).
- Unsafe slot accessors: thunk3 5%; thunk8 11% / 8.7% / 9.1% across
  runs (the last is the reference run): not a stable ≥ 10%, so carry
  by the rule. It would also tie
  codegen to the thunk layout (today `thunkN-sJ` hides it). The
  level-3 runtime gives as much or more thunk8 gain (13%, 11.31, vs
  9.1% for unsafe, 11.85) with no codegen change.
- Forcing costs for D221: thunk alloc and update (about 1.2 + 4.2
  ns), the `thunk?` test of a lazy field (about 0.16 ns, saved by a
  strict field), write-back itself without measurable cost when not
  taken.
- Coordinator's call on the dispatch question (not a stop-and-ask):
  no variant beats the chain on every stream, and the tag field buys
  nothing over `rtdtag`, so §8.1 holds; `rtdtag` with a tree, or a
  K-dependent hybrid, goes to M3 (§14). The unsafe slot accessors and
  the level-3 runtime go to M3 too.
- Eval/apply (T01b): D199's design holds; an exact apply1 or apply2
  is about 1.4 ns over a direct call. apply-fn (9.5 ns over a direct
  call with 5 args) and wrapper paps (41–43 ns) are the slow spots: a
  fixed `apply5`…`apply8` entry, or a bigger pap table, would cut
  them. Not under the rule here (no S06 task asks for them, and they
  change the runtime's apply contract): an idea for M3, to weigh on
  group A's counts of such calls.
- Linkage (D78): a known call is 0.25 ns per call faster than the
  variable (7.5%, ranges disjoint; sandbox 7%, overlapping): small
  but stable, under the 10% line: D78 stays. Inlining saves 1.1 ns per
  step on this small callee; the
  fix is the M5 simplifier's interface unfoldings (§9.1), not a
  linkage change.
- Imported paps as values: 38% faster on `PapI` (a gap of 8.20 ns,
  ranges disjoint), −16% on the map kernel, 32 bytes less per pap. Local
  (lowering's `value-app?`), no contract change (top kinds stay,
  D216 (2)): by the stage rule, task T01d in S06.
- Alias CAFs: 61% faster calling the target, 47% with an eta top,
  ranges disjoint, about 2.3 ns per call. Any top whose rhs is a var
  with no args (own or imported target) or a primop pap is a CAF
  (`pap-kind` in `(vhc backend rep)`). The kernel calls `inc` from
  its own module:
  - same module: lowering can call the target, as `alias-target`
    does for local aliases, and the top stays a `caf` in the `.vbi`.
    Local, no contract change: in S06 (T01e, the coordinator's call;
    the S06 detail had planned a carry);
  - other modules: the top's interface kind must change, a contract
    change (D216 (2)): carried to M5 (§14 item 34).

## Reference run

The reference run is in `reference.tsv` (2026-12-01, commit d0bd179,
pinned to cpu 0, idle machine). Command (`$R` is an absolute dir
outside the repo: the guard fails a run if a repo file is newer than
its start):

    BENCH_CPU=0 timeout 900 sh spikes/s2-dispatch/run.sh $SCHEME $R/s2 > $R/s2.tsv
    cp $R/s2.tsv spikes/s2-dispatch/reference.tsv

All three groups take close to 10 min: on a slower machine, run them
one at a time with `S2_GROUPS` (one file per group). Its variant
ratios agree with `sandbox.tsv`, apart from the notes in "Result"
(level-3 runtime on thunk3, linkage ranges, write-back vs whnf).
Load was 0.60 at the start.
