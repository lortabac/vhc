# Proposal: release dependents after the frontend

Status: proposal, not in the spec. Written 2026-12-15 from a reading of
`docs/spec.md` (§2, §3, §9.2, §10) and of AIHC's driver. No VHC code
was read or changed. Nothing here is measured on VHC.

## Summary

Today's plan (§10.7, D39): a worker compiles one module, frontend and
backend, and the dependents wait for the whole module.

Proposal: a dependent's frontend waits only for the frontend half of
its imports. The backend edges depend on the level: none at `-O0`,
backend-to-backend at `-O1`.

This is a rule about the edges of the module graph. It needs no
threads and keeps the worker processes.

## Where it comes from

AIHC (`ai-haskell-compiler/aihc`) claims an `-O0` build about 8 times
faster than GHC's, wall-clock, all cores. Most of it comes from its
task graph (`bin/aihc/src/Aihc/Cli/Install.hs`, `installGraph` and the
unit tasks):

- one graph for all modules of all packages;
- a resolve task waits for the resolve tasks of its imports;
- a type-check task waits for the type-check tasks of its imports;
- a backend task waits only for the desugar of its own module.

So only the frontend is on the critical path. Its frontend is much
faster than its backend (its own survey, at `-O1`: typically 10 to 30
thousand tokens per second against 1 to 2), and the backends all run
in parallel.

AIHC can drop the backend edges at `-O0` because a call of an imported
function uses an entry computed from its type alone. No module needs
backend facts from another one.

## What VHC already has

- Two interface halves with separate fingerprints (§9.2, D82). The
  frontend half is all a dependent's frontend needs.
- A frontend that takes no backend facts: the desugarer has no
  interface unfoldings (§10.6, D233).
- `vcore->iface` (§9.2, D217): the binders, tycons and static entries
  of a module from its Core alone, compared with the real `.vbi`. So
  at `-O0` what a backend needs from an import can come from the
  import's Core, before the import's backend runs.
- `-O0` uses no interface unfoldings (§1.2).

## The rule

Per module M, two events: F(M), the frontend is done (frontend half
and Core exist), and B(M), the backend is done (object and `.vbi`
exist).

| Edge | When |
|---|---|
| F(M) waits for F(I), each import I | always |
| B(M) waits for F(M) | always |
| B(M) waits for F(I), each module I its Core takes facts from | `-O0` |
| B(M) waits for B(I), same I | `-O1` and up |
| F(M) waits for B(I), each I in the closure of M's imports | M has a splice (M9) |

At `-O1` the backend half has strictness and worker/wrapper
signatures, unfoldings and rules, so the backend chain stays.

A module with Template Haskell splices loads compiled objects (M9
item 1), so its frontend waits for them. AIHC has the same exception.

## How to do it with workers

F and B of one module stay on one worker, in a row. No Core is sent
between processes.

1. The worker runs the frontend of M.
2. It writes the frontend half, and at `-O0` the Core-only backend
   interface, then tells the driver "F(M) done".
3. The driver marks the dependents whose edges are now all met as
   ready.
4. The worker goes on with the backend of M, then tells "B(M) done".

The driver needs two states per module where it has one, and the
table above. The worker protocol gets one more message.

Order of ready work: backends before frontends when both are ready is
AIHC's choice (it keeps fewer typechecked modules alive). With
processes this matters less. To be measured.

## What it gives

- `-O0`: the backends are independent. The critical path is the chain
  of frontends. This is the mode of the REPL, of `:reload` and of live
  reloading (goal 7).
- A type-check-only build (no code) is the F chain alone, with the
  same driver.
- `-O1`: only the overlap. The frontend of M starts while the backends
  of its imports still run. The gain is at most the frontend's share
  of the critical path. H1 says GHC's frontend share is small; ours
  is unknown until S1.

## Limits

- The target of §1.1 is measured at `-j1`. This proposal does not
  move M = S / R. It only moves the `-jN` times, which are reported.
- §10.7 measured 2× for 4 processes on the reference machine, pinned.
  More ready work does not lift that ceiling.
- Cabal calls `vhc` once per component. The rule works inside one
  call, not across packages. AIHC gets part of its gain from one graph
  over all packages, with its own build tool. A compile server (H10's
  fallback) could lift this; not proposed here.
- No finer grain than the module. A CHR session is sequential, and
  threads in one Chez process scale badly (§10.7, D182).

## Invariants to add to the spec

Cheap to state now, hard to get back once broken:

1. The frontend reads frontend halves only, never a `.vbi`. The
   splice case is the one exception.
2. The frontend half of a module is written before its backend
   starts.
3. At `-O0` the backend takes from an import only facts that come
   from the import's Core.

Invariant 1 extends §2 "Interfaces are the only channel between
modules". Invariant 2 changes §10.7. Invariant 3 is new and
constrains later `.vbi` versions: a fact that needs lowering or
analysis of the import can be used at `-O1` only.

## Open points

- Invariant 3 against the current `.vbi`: the refs and the capi flag
  are not in `vcore->iface`. Check that an importer's backend reads
  neither. The record uid comes from the `.vbi` (D102); check that the
  Core-only one gives the same.
- hs-boot cycles already use the Core-only interface "before its
  turn" (D217). The `-O0` rule makes that the normal case. Check that
  the comparison with the real `.vbi` still runs.
- Recompilation: D82 already records the two halves apart. Check that
  "frontend half unchanged" stops the dependents' frontends even when
  the backend half changed.
- Failures: F(M) done and B(M) failed. Dependents may have started.
  The driver must report M's error once and drop their results.
- Where the Core-only interface lives at `-O0`: in memory in the
  worker that made it is not enough, another worker needs it. A file
  next to the frontend half, or the `.vcore` itself.

## Suggested place in the plan

- Now: the three invariants, in §2 and §9.2.
- M7: the frontend writes its half before the desugarer's output goes
  to the backend.
- M8: the driver with two states per module. Measure `-O0` and `-O1`
  at `-jN` on group B, with and without the rule, before keeping it.
