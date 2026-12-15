# Proposal: release dependents after the frontend

Status: proposal, not in the spec. Written 2026-12-15 from a reading of
`docs/spec.md` (§1, §2, §3, §9.2, §10, M8, M9, D216, D217) and of
AIHC's driver. Of VHC's code only Note [Core-only check] in
`vhc/backend/main.sls` was read. Nothing here is measured on VHC.

## Summary

Today's plan (§10.7, D39): a worker compiles one module, frontend and
backend, and the dependents wait for the whole module.

Proposal: a dependent's frontend waits only for the frontend of its
imports. A backend waits for the backend of an import only when it
needs facts that the import's Core alone cannot give.

This is a rule about the edges of the module graph. It needs no
threads and keeps the worker processes.

## Where it comes from

AIHC (https://github.com/ai-haskell-compiler/aihc, read at commit
`936c33823`; paths below are in that repository) states on aihc.app an `-O0` compile
time of 0.12× GHC's (wall-clock, all cores, 13 benchmarks). The figure
is not in its repository and was not reproduced. How much of it the
task graph explains is not measured either; it is the part that can be
copied.

The graph (`bin/aihc/src/Aihc/Cli/Install.hs`, `installGraph` and the
unit tasks). A unit is an SCC of modules. The graph covers all units of
all packages:

- resolve waits for the resolve of the units below;
- type check waits for its own resolve and the type checks below;
- desugar waits for its own type check and the desugars below;
- backend waits only for its own desugar.

These edges are the same at every level. Two things make that work:

- a call of an imported function uses an entry computed from its type
  alone (`docs/compilation.md`, "Object artifacts"), so codegen needs
  no backend facts of another module;
- at `-O1` the unfoldings and rules a module offers are taken from its
  **desugared** code, before its own passes
  (`bin/aihc/compiler/fc/src/Aihc/Fc/Interface.hs`). The desugar task
  writes
  them. That is why desugar is a chain and the backend is not.

So the backend, the slow part, is never on the critical path. Its own
survey (`docs/hackage-perf-survey.md`, `-O1`, CPU time on one core, 50
packages): parse to type check runs at a median of 12.5 thousand tokens
per second, desugar to object at 1.7. The numbers do not map exactly on
F and B below, since F includes the desugarer.

## What VHC already has

- Two interface halves with separate fingerprints (§9.2, D82).
- `vcore->iface` (D216 (2), used by D217 (2)): the binders, tycons and
  static entries of a module from its Core alone. It is checked against
  the real `.vbi` when the module compiles. A file compiled against it
  reads nothing else (Note [Core-only check]).
- `-O0` uses no interface unfoldings (§1.2).

Two things the proposal assumes and the spec does not say:

- the frontend half is all a dependent's frontend needs. The list in
  §9.2 does not name the constructor facts the desugarer puts in Core
  (worker fields, strict marks, unpacking). They must be in it;
- the frontend takes no backend facts. §10.6 (D233) only says the
  desugarer has no unfoldings.

## The rule

Per module M: F(M), the frontend is done and its Core exists; B(M),
the backend is done (object and `.vbi`).

"Core-only" below means: I's real backend interface is known to equal
`vcore->iface` of I. True today for every module (D216 (2)). From M5
it is true only if I is compiled with no pass that changes binder
kinds or adds facts, which is `-O0`. The level is **I's**, not M's:
`OPTIONS_GHC` can set it per module (D113).

| Edge | When |
|---|---|
| F(M) waits for F(I) | I a direct import |
| F(M) waits for I's hs-boot interface, not F(I) | I a `SOURCE` import |
| B(M) waits for F(M) | always |
| B(M) waits for B(I) | I a direct import, I not Core-only, I not in M's cycle |
| F(M) waits for B(I), I in the closure of M's imports | M has a splice (M9) |

Notes on the rows:

- When every import is Core-only, B(M) can start right after F(M):
  the modules M's Core takes facts from are in the import closure,
  whose F events F(M) already waited for. The one exception is a
  module reached only through a `SOURCE` import; D217 (2) serves it on
  demand, as today.
- At `-O1` the edge is to every direct import, not to "the modules M's
  Core names". The backend also reads orphan-rule modules, the module
  of each rule head met, and modules that only an inlined unfolding
  names (§9.2, D118; D217 (2) counts 88 such pairs in one SCC). The
  set is not known before B(M) runs. Direct imports give the closure.
- Inside an hs-boot cycle the B edges would deadlock. The cycle keeps
  today's order and Core-only interfaces at every level (D217 (2)).
  What that means once `.vbi`s carry unfoldings is an open point of
  the spec already, not of this proposal.
- Splices: the worker loads the compiled objects of the splice's
  imports (M9 item 1). The driver must know that M has a splice before
  it schedules F(M): from the extension flags, or after the parse. If
  the closure goes through a `SOURCE` import back to M, the row
  deadlocks; the spec has no rule for that case yet (M9 item 5).
  `reify` may also read `template-haskell`'s backend interface (M9
  item 8). AIHC is different here: it waits for the type checks below
  and compiles the modules below again for the splice.

## How to do it with workers

No Core is sent between processes. Two ways, to choose by measure:

a. F and B of a module in a row on one worker. Simple. But a worker is
   busy with a backend while frontends are ready: on a chain of
   modules, N workers keep the frontends moving only if
   N ≥ (f + b) / f, with f and b the two times.
b. A worker keeps the Core of the modules it has checked and takes a
   ready frontend before its own pending backends. The frontends never
   wait. The cost is memory: Core of several modules alive per worker.

AIHC does the opposite of (b), backends first, to bound memory; it can
because any thread can take any task.

Either way:

1. The worker runs the frontend of M and tells the driver "F(M) done",
   with the frontend half.
2. The driver marks the dependents whose edges are met as ready.
3. The worker runs the backend of M, now or later, and tells
   "B(M) done".

The driver needs two states per module where it has one. The protocol
gets one more message.

## What must change in the spec

The frontend half and the Core-only interface must reach other workers
before B(M) ends. Today:

- there is one interface file per module (§9.2), the `.hi` Cabal
  installs (M8 item 4);
- a failed module gets no file (D217 (5), D210);
- a Core-only interface is built in memory and never written
  (D217 (2), amending D216 (5));
- the product hands Core to the backend in memory (§10.3 step 4), so
  there is no `.vcore` to build it from in another process.

So the proposal needs a run-scoped channel, not the installed file:
either the driver relays both to the workers that ask, or they go to
temporary files of the run that are never taken for up-to-date
outputs. The installed `.hi` is still written once, when B(M)
succeeds. This keeps D217 (5).

Failures stay as D217 (3): a module that fails makes the ones that
need it skip; one already compiled against its Core-only interface
keeps its output; the run exits non-zero. With this proposal "already
compiled" also covers frontends, and more modules are in that case.

## What it gives

- `vhc` builds at `-O0` with `-jN`: the backends are independent, the
  critical path is the chain of frontends.
- A type-check-only build is the F chain alone, with the same driver.
- `-O1`: only the overlap. The frontend of M runs while the backends of
  its imports still run. The gain is at most the frontend's share of
  the critical path (H1: small for GHC; ours is unknown until S1).
- Not `:reload`: it compiles in the REPL's own process (M9), one
  process, no gain.

## Two ways to get more at `-O1`

Not proposed, listed to be measured with the rest:

1. Release B's dependents when the `.vbi` exists. It is built from the
   IR before codegen (D217 (5)), so the Chez compile leaves the
   critical path. Small change, same facts as today.
2. AIHC's way: unfoldings and rules from the desugared Core, written
   by the frontend. Then no B edge at all. But strictness and
   worker/wrapper signatures (§7.4) need the import's analysis, so
   either they stay behind a B edge or callers lose them. A real
   change of §7 and §9.2, with a runtime cost to measure.

## Limits

- The target of §1.1 is measured at `-j1`. This proposal does not move
  M = S / R. It only moves the `-jN` times, which are reported.
- §10.7 measured 2× for 4 processes (pinned to 4 cores, Chez `compile`
  only). One data point, but it says cores slow each other down.
- Cabal calls `vhc` per package, so the rule works inside one package.
  AIHC's graph covers all packages, with its own build tool. A compile
  server (H10's fallback) could lift this.
- No finer grain than the module: a CHR session is sequential, and
  threads in one Chez process scale badly (§10.7, D182).

## Invariants to add to the spec

They cost nothing while there is no frontend. Later, one frontend
lookup into a `.vbi`, or one `.vbi` fact used at `-O0`, puts the B
edge back for every module.

1. The frontend reads frontend halves only, never a `.vbi`.
   Exceptions: a module with splices (objects, and `reify` per M9
   item 8).
2. The frontend half of M is available to the run before B(M) starts.
3. From a Core-only import, a backend takes only the facts of
   `vcore->iface`. A `.vbi` fact that needs lowering or analysis of
   the import exists only for imports compiled above `-O0`.

## Open points

- Recompilation. D82 records the two halves apart, but the unit of
  recompilation is the module, and the product does not keep Core. So
  "frontend half unchanged, backend half changed" cannot rerun the
  backend alone. Out of scope here; the rule does not make it worse.
- Whether the printed tycon line the Core-only check compares holds
  the record uid (D102). If not, check the uid some other way before
  relying on Core-only interfaces outside cycles.
- (a) or (b) above, and the order of ready work.

## Suggested place in the plan

- Now: the three invariants; the two assumptions under "What VHC
  already has" checked against §9.2 and §10.6.
- M7: the frontend half is complete before the desugarer's output goes
  to the backend.
- M8: the driver with two states per module. Measure `-O0` and `-O1` at
  `-jN` on group B, with and without the rule, before keeping it.
