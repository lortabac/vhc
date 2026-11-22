# Feasibility check: hand-compiled programs on Chez

Date: 2026-11-12. Status: findings of an informal check made before M0,
not a spike of §13. The code is in `spikes/feasibility/` (untracked).

Note (2026-11-22): measured on Chez 10.3.0; not redone in P (gap 10):
M2's real code generation supersedes the hand-compiled programs (D178
(10), D182).

**Question.** Is the runtime target of the specification (R ≤ 5 against
`ghc -O1`, §1.1) realistically attainable with the design of §7–§9?

**Answer, for first-order lazy code: yes, with margin.** Four small
programs, compiled by hand to what VHC's `-O1` pipeline should produce,
run 1.3–2.1× slower than `ghc -O1` (geometric mean 1.75), **provided the
runtime installs its own GC policy**. With Chez's default policy the lazy
programs reach 3.9–5.8×. The families named as the main risks (H6, H9,
H11) are not covered by this check.

## 1. Method

### 1.1 Programs

| Program | What it exercises | GHC run time |
|---|---|---|
| `Collatz` | Strict `Int` loop, `even`/`quot`, no allocation | 1.03 s |
| `Queens` | Lazy list of solutions (n = 13), explicit recursion, lazy accumulators | 0.88 s |
| `RBTree` | Okasaki red-black tree, lazy fields, 10⁶ inserts and lookups, a 10⁶-deep thunk chain (`build` is lazy in the tree) | 2.49 s |
| `Sieve` | Turner's sieve (`primes !! 12000`), a list comprehension per prime, thunks and closures | 0.60 s |

### 1.2 Translation

Each program was compiled with `ghc -O1 -ddump-ds`, and its desugared
Core, the backend's actual input (§4, D41), was translated by hand,
applying what the specification says `-O1` does:

- **simplifier-lite** (§7.2): known dictionaries resolved; INLINE
  wrappers inlined (`quot`, `mod`, `rem`, `==`, `max`, `abs` on `Int`);
  `even` specialized (INLINABLE) into a copy that is **not** inlined;
  `build`/`foldr` inlined in phases 1 and 0 when there is no consumer;
  constant folding left to Chez's `cp0` (§6);
- **demand analysis, W/W and cheap eagerness** (§7.4): first-order
  strictness per argument; strict `Int` arguments passed evaluated; cheap
  arithmetic on known-evaluated operands computed eagerly;
- **lowering** (§7.3): the desugarer's join points (demoted by the
  plugin, D91) recognized again as local procedures called in tail
  position; results in WHNF (D123);
- **codegen** (§9.1): top-level bindings are Chez top-level variables
  with mangled names (D78), compiled with `compile-file` at
  `optimize-level 3`, no inspector information; local functions stay
  local; thunk code procedures are closed static procedures.

Where a choice was open, the pessimistic one was taken: no float-in of
`let` into case branches (not a listed transformation), the specialized
`even` and the small `next` not inlined, and forcing an evaluated thunk
calls `force-thunk` out of line, as §8.1's `(if (thunk? v) (force-thunk
v) v)` does.

### 1.3 Runtime

A minimal `(vhc rt)` library, following §8:

- **data** (§8.1): nullary constructors as fixnums, one sealed record
  type per constructor with fields, transparent boxes (`Int` is the
  integer), lists as pairs;
- **thunks** (§8.2): one record type per free-variable count with a
  common parent; claim, link into the update list held in a global,
  call `(code t fv₁)`, slots 2…k copied and cleared by the code
  procedure; update with the state test after the writes; write-back
  when a case forces a field;
- **`Int#`** (§8.3): exact integers in [-2⁶³, 2⁶³), generic arithmetic
  with a fixnum fast path, wrap on the slow path; `modInt#` transcribed
  from `GHC.Internal.Classes`;
- **timer** armed with one thread (§8.6, D126), its handler only
  re-arming.

Not implemented: frozen, resumed and waiters states (detected, not
handled), selector-thunk sweep, guardians, finalizers, `errno`.
Their normal-path costs (update list, state test, blackholing) are
included.

`base` is replaced by a separate object (`base.ss`) defining the few
functions the programs call (`eftInt`, `lenAcc`, `!!`), with the same
code as `ghc-internal`'s, reached through top-level variables.

### 1.4 Measurement

Chez 10.3.0 (not the ≥ 10.4.0 of §8.8), GHC 9.14.1 with its default
RTS, AMD Ryzen AI 9 HX 370, every run pinned to CPU 2 (`taskset -c 2`),
`hyperfine` with 7 runs. Executables are concatenated objects run with
`scheme --script`, as §9.1's development packaging. Following §1.1, our
start-up (36 ms for an empty program) is subtracted. Output is
identical to GHC's for every program and variant.

## 2. Results

| Program | `ghc -O1` | VHC | R | R, Chez's default GC | R, known calls within the module |
|---|---|---|---|---|---|
| Collatz | 1.03 s | 2.05 s | **1.95** | 1.87 | 1.59 |
| Queens | 0.88 s | 1.16 s | **1.28** | 1.76 | 1.34 |
| RBTree | 2.49 s | 5.26 s | **2.10** | ≈ 3.9 (σ 2 s) | 2.41 (noisy) |
| Sieve | 0.60 s | 1.12 s | **1.81** | 5.84 | 1.83 |

"VHC" uses the GC policy of §3. Geometric mean of R: 1.75.

Split between mutator and collector (Chez's `sstats`, VHC policy):

| Program | Allocated | Collections | GC time | GHC GC time |
|---|---|---|---|---|
| Collatz | 0 | 2 | 0 | 0 |
| Queens | 521 MB (GHC: 4.4 GB) | 63 | 1–7 ms | 2 ms |
| RBTree | 1.9 GB (GHC: 1.6 GB) | 423, 16 major | 2.9 s | 0.8 s |
| Sieve | 3.6 GB (GHC: 6.8 GB) | 425, 0 major | 0.12–0.23 s | 0.07 s |

We allocate less than GHC on lists (16-byte pairs, §8.10) and more on
thunk-heavy data.

## 3. Finding: Chez's default GC policy does not fit lazy code

### 3.1 The problem

Updating a thunk is a write of a young value into an object that may be
old. In a lazy stream, a thunk that is live at a collection (being
evaluated, or the next one to be forced) is promoted; it is updated
shortly after with a young cell and dies, but it stays in the old
generation, where minor collections treat it as a root. The young cell,
its tail thunk, that thunk's value, and so on for **everything the
stream produces afterwards**, survive every minor collection until the
old generation is collected. This is generational nepotism, and lazy
evaluation produces it on every thunk update.

Chez makes it worse in two ways:

- **no aging**: `(collect g tg)` sends every survivor of generations
  0…g to generation `tg`, so a nursery object live at one collection is
  promoted at once (checked with every combination of `g` and `tg`);
- **the default policy** collects generation g every 4^g collections
  (`collect-generation-radix` 4, `collect-maximum-generation` 4), so a
  chain that reaches generation 4 lives for 256 collections (≈ 2 GB of
  allocation with the default 8 MB nursery).

Observed: 70–100% of each nursery survived minor collections in Queens,
Sieve and a plain `length [1..2·10⁷]`, although their live data is a
few kilobytes; the maximum heap reached 1.6 GB (GHC: under 100 KB of
maximum residency). A mutation chain with plain records, without any of
our runtime, reproduces it.

### 3.2 The policy

Installed with `collect-request-handler`, about 25 lines
(`install-gc-policy!` in `ss/rt.sls`), using only documented Chez
features (`collect`, `collect-request-handler`, `bytes-allocated`,
`collect-trip-bytes`):

- **minor collection**: `(collect 0 0)`, so survivors **stay in
  generation 0** and are copied again at the next collection (unbounded
  aging); if the young survivors exceed a quarter of the nursery, they
  are promoted with `(collect 0 1)`;
- **major collection** `(collect (collect-maximum-generation))` when the
  old generation has doubled since the last major one (GHC's `-F2`),
  with a floor of 8 nurseries; sizes are measured from the heap at
  start-up, not from zero (the boot heap alone is 16 MB, which
  otherwise made every collection a major one).

Promoting only when survivors accumulate means a lazy stream, whose
survivors are a few objects, is never promoted, so no chain starts.
Effect: Queens' GC time fell from 150–700 ms to 1–7 ms, Sieve's from
2.5 s to 0.12–0.23 s, `length [1..2·10⁷]` from 0.22–0.42 s to 1 ms.

The intermediate attempts (a GHC-like two-generation policy with
`(collect 0 1)` minors; `(collect 1 2)` minors as an attempt at aging;
promotion every fourth collection) all kept the chains, because each
promotion of an in-flight thunk starts one.

### 3.3 Complexity and open points

The code is small; the work is in design and tuning.

1. **It shares the handler with existing duties.** §8.2 and §8.6
   already put the selector-thunk sweep, unreachable-thread detection
   and finalizers there, and D108's extra collection must fit into the
   same policy.
2. **Its parameters are unvalidated**: the promotion threshold (a
   quarter of the nursery), the doubling factor and the floor were set
   on four programs. A minor collection recopies at most a quarter of
   the nursery: a bounded cost, but not zero. They need tuning on the
   benchmark suite and a mapping to RTS options (`-A` is already
   `collect-trip-bytes`, §8.9; `-F` would be the factor).
3. **It makes nepotism rarer, not impossible.** Every promotion can
   start a chain. Programs whose live set grows promote often; this is
   part of RBTree's GC cost. A real fix needs aging in the collector,
   which Chez does not have.
4. **Its accounting is approximate**: Chez gives no cheap per-generation
   size, so the old generation's size is estimated from `bytes-allocated`
   after each promotion. Enough for the policy; `-M` (§8.9) and
   `GHC.Stats` need something exact.
5. **`-threaded`** (M12): the handler runs with all threads stopped and
   the collector stays parallel (D119); to be checked, no change
   expected.

### 3.4 The static generation step

The policy first moved everything existing at start-up into Chez's
static generation (`(collect (collect-maximum-generation) 'static)`), so
that major collections never copy it. Measured with and without it:

| Program | With | Without | Major collections |
|---|---|---|---|
| Empty program | 39 ms | 39 ms | 0 |
| Queens | GC 7 ms | GC 7 ms | 0 |
| Sieve | GC 234 ms | GC 230 ms | 0 |
| RBTree (6 runs) | 5.32 s ± 0.10 | 6.19 s ± 0.73 | 16 |

Chez's boot heap is already static, so here the step moves only what
our objects add, about 500 KB; the RBTree difference is mostly noise and
cannot be explained by that volume. It matters with the real `base`:
every major collection copies all non-static loaded code and static data
(the synthetic program of §9.1 has 7.4 MB of object code), at a cost
proportional to code size times the number of major collections, to be
measured at M3. Static objects are never freed, against `:reload` and
live reloading (M9, M11), so only the boot packages should be made
static, never home modules loaded in a REPL. A later optimization, not
part of the policy's core. Switch: `VHC_NOSTATIC=1`.

## 4. Other findings

### 4.1 RBTree is bound by its live heap

GC is 2.9 s of its 5.3 s. It makes as many major collections as GHC (16
against 18), but its live heap is about 100 MB against GHC's 49 MB
maximum residency: 48-byte `T` records (GHC 40), 32-byte thunks, and
evaluated thunks still referenced from tree fields until a `case`
writes them back. It copies 2–3× more than GHC (GHC: 882 MB copied in
total). The levers are write-back (§8.2, S5), thunk avoidance (§7.4) and
smaller thunks, more than the policy.

### 4.2 Linkage through top-level variables (D78) is cheap

Wrapping a module's body in one `let`, so that calls inside the module
are known calls, changed only Collatz (1.95 → 1.59, where every
iteration calls the specialized `even` through a variable). The other
programs did not change measurably. Inlining the small specialized copy
would recover most of it. Input for S2.

### 4.3 Exact 64-bit `Int` costs about 30% on arithmetic loops

Collatz with plain fixnum operations (`fx+`, `fxquotient`, …) runs in
1.26 s (R ≈ 1.2) against 1.64 s with the exact semantics of §8.3, both
with known calls in the module. Also observed: `[2..]` is
`eftInt 2 maxInt#`, and `maxInt` is a bignum in Chez, so the comparison
with the bound takes the slow path on every element. Input for S3; a
lowering that compares against a constant bound above the fixnum range
could fold it.

### 4.4 Float-in made no difference

In Sieve, floating `let r = go ys` into the case branches (so that a
rejected element tail-calls `go` instead of allocating and forcing a
thunk) changed nothing measurable (1.81 → 1.79): most elements pass most
filters and need the thunk anyway.

## 5. What this check does not cover

- the families named as the main risks: overloaded code where
  specialization fails (H9, S12), `Generic`/aeson code (H6, S7), stream
  fusion (H11, S13);
- unknown calls and PAPs (none survive in these programs), `case` on
  types with several constructors with fields (S2);
- `base`'s real `String`, `Show` and IO code, `Integer`;
- start-up with `base` loaded (H10; excluded by §1.1 up to 0.5 s);
- compile time (S): at R ≈ 2 the target requires S ≥ 4 (§1.1);
- the accuracy of the hand compilation: it assumes the simplifier-lite
  and demand analysis do what the specification says; a real
  implementation may miss inlinings that were assumed here, and may
  also find some that were pessimistically left out.

So there is about 2.5× of margin left on these programs for what the
check does not model.

## 6. Proposed changes to the specification

Not applied; for review.

1. **A decision on the GC policy.** The runtime installs its own
   `collect-request-handler` policy: survivors stay in generation 0 and
   are promoted only when they exceed a fraction of the nursery; major
   collections when the old generation has grown by a factor (GHC's
   `-F`); parameters tuned on the suite and mapped to RTS options
   (`-A`, `-F`). Reason: §3.1. Fallback: an aging mode in Chez's
   collector, an upstream contribution like D58.
2. **S5 extended** with the policy's parameters, the survival rate of
   minor collections on group A, and live-heap size against GHC's
   maximum residency.
3. **M3** measures the copy cost of the loaded `base` in major
   collections, and decides whether the boot packages go to the static
   generation (§3.4).
4. **S3** includes comparisons against `maxBound`-like constants above
   the fixnum range (§4.3).

## 7. Reproducing

```
cd spikes/feasibility/ss
scheme -q --libdirs . build.ss
cat rt.so base.so Sieve.so > Sieve.exe
VHC_GC=young VHC_STATS=1 taskset -c 2 scheme --script Sieve.exe
```

GHC side: `ghc -O1 -rtsopts hs/Sieve.hs` and `+RTS -s`.

| Variable | Effect |
|---|---|
| `VHC_GC=young` | The policy of §3.2 (unset: Chez's default) |
| `VHC_A=<MB>` | Nursery size (`collect-trip-bytes`; default 8) |
| `VHC_NOSTATIC=1` | Skip the static generation step |
| `VHC_STATS=1` | Collections, allocation, CPU and GC time |
| `VHC_GCDEBUG=1` | Live heap after each major collection |

Variants: `XLocal` (known calls within the module), `SieveFloat`
(float-in), `CollatzFx` (fixnum-only arithmetic), `Stream`
(`length [1..2·10⁷]`), `Empty` (start-up).
