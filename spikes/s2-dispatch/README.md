# S2: dispatch, forcing, thunk slots (S06.T01a)

The M2 part of spike S2 (spec §13), on the m2-bench harness
(`spikes/m2-bench/README.md`). T01a: constructor dispatch, forcing,
lazy field write-back, thunk slot reads, con size. T01b adds calls,
linkage, imported paps and alias CAFs. Not part of `make ci`.

    timeout 900 sh spikes/s2-dispatch/run.sh [--quick] SCHEME SCRATCH
    timeout 900 sh spikes/s2-dispatch/regen.sh SCHEME SCRATCH

SCRATCH: absolute, outside the repo. `--quick` takes about 15 s once
the runtime roots are built in SCRATCH, the full run about 6 min.
`run.sh` needs no `make build`; `regen.sh` does.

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
| `regen.sh` | rebuilds the .vcore files, re-dumps, re-runs edit.ss, diffs all against the committed files; also writes expand/optimize of S2Dispatch and its tree variants to SCRATCH/regen/opt |
| `sandbox.tsv` | a full run in the sandbox |

## Kernels

Cons are numbered from 1 in tag order (con 1 ... con K).

- **S2Lib**:
  - Types: `T2`, `T5`, `T20` (cons with one lazy Int field),
    `M5 = N0 | N1 | R2 Int | R3 Int | R4 Int`, `Box Int`,
    `P2 = Q1 Int Int | Q2 Int Int`.
  - Funs and values: `add1`, `add3`, `add8` (1 + the sum); `keep1`,
    `keep2` (a case on a T2 / P2); Int tops `i0`–`i20`; one element
    top per con; `box1 = Box i1`; `evOne = add1 i0` (a CAF).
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
- Decision rule (stage): ≥ 10% on the kernel, min/max ranges
  disjoint, local, no contract change. Also, a gap under 0.5 ns
  decides nothing (placement noise, chez-pin), so K = 2 decides
  nothing.
- Not measured:
  - `.unsafe-prims` (`record-ref/unchecked` is not in the
    `(vhc runtime)` umbrella; internal variant only).
  - The jump-table analogue: an indirect call through a vector of
    per-alt procedures, indexed by a tag. One indirect mispredict per
    element, so it might not lose on random streams; but in Chez
    each alt becomes a closure or a lifted procedure with its free
    variables as args, which likely costs more than it saves.

## Result (sandbox, `sandbox.tsv`)

Load 1.56 at the start, nproc 24, no pin. Medians, ns per element.
Floor 1.44.

| kernel | eqchain | recchain | tagtab | tagtab-tree | eqht | eqht-tree | rtdtag | rtdtag-tree | parenttree | tagfield | tagfield-tree |
|---|---|---|---|---|---|---|---|---|---|---|---|
| K2 uniform | 1.56 | 1.57 | 5.86 | | 2.73 | | 1.49 | | | 1.55 | |
| K5 uniform | 1.84 | 1.97 | 6.22 | | 3.15 | | 1.66 | | | 1.64 | |
| K5 skewfirst | 1.58 | 1.67 | 7.40 | | 2.96 | | 1.54 | | | 1.47 | |
| K5 skewlast | 2.02 | 2.16 | 7.54 | | 3.20 | | 1.92 | | | 1.97 | |
| K5 random | 6.52 | 6.82 | 16.02 | | 12.15 | | 7.19 | | | 6.47 | |
| K5 randomlast | 2.78 | 3.08 | 7.58 | | 4.75 | | 2.69 | | | 2.68 | |
| K20 uniform | 3.36 | 3.83 | 7.04 | 6.09 | 4.11 | 3.10 | 2.76 | 1.83 | 2.49 | 2.73 | 1.76 |
| K20 skewfirst | 1.71 | 1.78 | 7.58 | 7.63 | 2.94 | 3.21 | 1.61 | 1.76 | 2.31 | 1.55 | 1.70 |
| K20 skewlast | 5.11 | 6.27 | 9.30 | 8.17 | 6.41 | 3.60 | 4.58 | 2.14 | 3.06 | 4.40 | 2.02 |
| K20 random | 8.68 | 9.62 | 16.42 | 20.57 | 13.50 | 17.84 | 8.87 | 13.27 | 15.78 | 8.00 | 12.46 |
| K20 randomlast | 5.48 | 6.28 | 10.00 | 8.13 | 6.77 | 5.36 | 4.54 | 3.39 | 4.51 | 4.20 | 3.31 |
| M5 uniform | 1.57 | 1.68 | 4.25 | | 2.36 | | 1.58 | | | 1.61 | |

- `eq?` chain, predicted branches: about 0.19 ns per failed test
  (K20 skewlast 5.11 − floor 1.44 over about 19 tests). On a random
  stream it costs about one mispredict plus about K/2 cheap tests:
  K5 random 5.1 ns over the floor, K20 random 7.2 ns.
- `record?` chain: slower everywhere. `data->tag`: a call, 4–10 ns
  over the chain. A module eq-hashtable: about 1.2 ns over a
  first-test hit, much more on random streams.
- A fixnum tag with a tree (`rtdtag-tree`, `tagfield-tree`):
  - wins on predictable or skewed streams: K20 uniform 3.36 → 1.83
    (−46%), skewlast 5.11 → 2.14 (−58%), randomlast 5.48 → 3.39
    (−38%); ranges disjoint;
  - loses on a uniform random stream: K20 random 8.68 → 13.27
    (+53%; tagfield-tree +44%). Likely about 2 mispredicts per
    element against 1 for the chain (an estimate);
  - skewfirst: no change (the chain hits its first test).
- Linear `rtdtag`/`tagfield` (a fixnum `case`, still a chain): a
  little better than the chain on predictable streams (K20 uniform
  2.76 vs 3.36: `eq?` against an immediate, not a relocated rtd
  constant), about the same on random ones (8.87 / 8.00 vs 8.68).
- `parenttree`: between the two. K20 uniform −26%, skewlast −40%,
  randomlast −18%, but skewfirst +35% and random +82% (a `record?`
  test with ancestry costs more than an `fx<`).

| alloc | ns | bytes/iter |
|---|---|---|
| con1 (A2): base / tagfield | 2.18 / 2.31 | 16 / 32 |
| con2 (Q1): base / tagfield | 2.24 / 2.66 | 32 / 32 |

Chez rounds objects up to 16 bytes, with one header word. So a tag
field adds 16 bytes to every con with an odd number of fields (1
field: 16 → 32, 3 fields: 32 → 48) and nothing to a con with an even
number (it fills the spare slot). Nullary cons are fixnums either
way.

| forcing | ns | bytes/iter |
|---|---|---|
| value: whnf / noforce | 0.97 / 0.82 | 0 |
| evaluated thunk: whnf, rtl2 / rtl3 | 2.13 / 1.87 | 0 |
| cheap thunk: thunk / direct / alloc-only | 7.07 / 1.63 / 2.76 | 32 / 0 / 32 |
| field holding a value: wb / plain / whnf | 1.51 / 1.07 / 1.48 | 0 |
| fresh Box of an evaluated thunk: wb / plain (strict) / whnf | 2.62 / 2.49 / 2.96 | 16 |

- A cheap thunk: about 1.1 ns to allocate (32 bytes; `alloc-only`
  also pays a `set!` with its write barrier), about 4.3 ns for claim,
  link, update and the extra call.
- whnf on a value: 0.15 ns.
- Lazy fields: write-back adds about 0 over a plain whnf (wb 1.51,
  whnf 1.48): the store is not on the path when the field holds a
  value. The 0.44 ns over `plain` is the `thunk?` test that any lazy
  field needs; a strict field saves it. In the FieldwbT row `whnf`
  (2.96) is above `wb` (2.62) with overlapping ranges: placement
  noise, nothing to read in it.

| slots | rtl2 | rtl3 | unsafe (rtl2) | bytes/iter |
|---|---|---|---|---|
| thunk1 | 7.02 | 6.99 | | 32 |
| thunk3 | 8.79 | 7.94 | 8.31 | 48 |
| thunk8 | 13.16 | 11.57 | 11.72 | 80 |

- Unsafe accessors in the code procedure: −0.48 ns on thunk3 (5.4%,
  under the 0.5 ns floor) and −1.45 ns on thunk8 (11%, ranges
  disjoint). The earlier run gave 9.5% / 8.7%: thunk8 sits at the
  10% line.
- The level-3 runtime: thunk3 −10%, thunk8 −12%. It also speeds up
  `force-thunk` and `whnf`, not only the slot reads.

## Decides (input for T01b / D221)

- Dispatch:
  - The `eq?` chain stays right for small types (K ≤ 5) and on the
    random streams measured (K5 and K20; K5 has no tree variant).
  - A fixnum tag with a tree wins 38–58% at K = 20 on predictable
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
- Unsafe slot accessors: thunk3 5%; thunk8 11% / 8.7% across runs:
  not a stable ≥ 10%, so carry by the rule. It would also tie
  codegen to the thunk layout (today `thunkN-sJ` hides it). The
  level-3 runtime gives the same thunk8 gain (11.57 vs 11.72 unsafe)
  with no codegen change.
- Forcing costs for D221: thunk alloc and update (about 1.1 + 4.3
  ns), the `thunk?` test of a lazy field (about 0.4 ns, saved by a
  strict field), write-back itself free when not taken.

## Reference run

To do by the human, on an idle machine:
`BENCH_CPU=0 timeout 900 sh spikes/s2-dispatch/run.sh $SCHEME <scratch>`,
then compare its variant ratios with `sandbox.tsv`.
