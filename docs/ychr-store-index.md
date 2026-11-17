# YCHR: store index changes for VHC's checker

Status: implemented in YCHR #112, #113, #114 (head `1486ac9b`), pinned
by VHC in `tools/ychr-commit`. The rest is the record of the request.

Three changes to YCHR's constraint store, so that a lookup costs what
its matches cost. Found by VHC's H5 scale spike (spec D155). This is
a spec for a YCHR change; VHC makes no workaround.

Files (YCHR): `src/YCHR/Internal/Backend/Scheme.hs` (`compileForeach`),
`scheme/ychr/store.sls`, and their Haskell counterparts
`src/YCHR/Internal/Runtime/Index.hs`, `Store.hs` and the interpreter's
`driverKey`. Keep the two backends in step, as today.

## The problem

VHC's checker keeps facts like `sig(Origin, Name, Sigs)` and looks them
up with rules like

    sig(O, N, Ss) \ lookup_global(O, N, R) <=> ...

Both `O` and `N` are ground. The index has one position per key, and
`compileForeach` drives the loop with the *first* eligible condition
(here `O`). Every name of the library being checked has the same
`O`, so each lookup gets the whole bucket of own names. Then
`candidate-suspensions` copies that bucket into a new vector. So the
cost of a library grows with the square of its top-level names.

Second, `kill-constraint` only clears `alive`. The store is
append-only, so a scan with no index condition (VHC's group-end rules:
`open_res`, `local`, `opt_elem`, …) walks every fact of the type ever
stored in the session, dead ones included.

Measured on VHC (sandbox, `types_ms` = the CHR session): a generated
library of 20k lines and 3076 top-level names takes 880 ms; with `N`
put first in VHC's facts (a test only), 500 ms; the rest (~90 ms at
20k) is the dead-suspension scan. VHC's real code (7788 lines) is far
from the limit; the issue is how it grows.

## Change 1: drive the loop from the smallest candidate set

In `compileForeach` (and the interpreter's `driverKey`): when several
eligible conditions name an indexed, ground position, evaluate all
their keys (they are total, `nonRaising`), and drive from the one whose
candidate set is smallest. The candidate set of a position is its
bucket for the key plus that position's non-ground fallback set.

- Comparing sizes must not cost more than the scan it saves. Either
  keep a count per bucket (and per fallback set), or compare by walking
  the lists side by side and stopping at the shorter one.
- With one eligible condition, nothing changes. With none indexed yet
  (below `index-threshold`), nothing changes.
- Correctness does not change: the candidate set is still a superset
  of the matches, and the per-candidate check still decides.
- Iteration order: ascending slot order, as today, whichever position
  drives.

Test: a type with two indexed positions, many facts sharing the first
key and few sharing the second; a lookup ground on both must scan only
the second's bucket (count the candidates, e.g. through a debug
counter, or time N = 1k vs 10k and check it stays flat).

## Change 2: don't copy the candidates

`candidate-suspensions` builds a fresh vector of the merged slots on
every lookup. Instead, let the loop walk the slots in place:

- Keep each bucket and each fallback set as slots in **ascending**
  order (e.g. a growable vector of slots per key, or a list with a tail
  pointer), so no `reverse` is needed.
- The loop walks the bucket and the fallback set together with two
  cursors, taking the smaller slot each step (a merge with no
  allocation), and reads the suspension from the storage vector it
  captured at loop entry.
- A loop must not see slots added after it started (as today, it reads
  up to the count it captured).
- Search undo still works: a trailed write restores a bucket's old
  count (instead of the old list).

If keeping two cursors in the generated code is too much, a first step
is fine: return the bucket's slots when the fallback set is empty (the
common case for ground positions), and copy only when both are
non-empty.

## Change 3: compact dead suspensions

Keep a dead count per type (`kill-constraint` increments it: the
suspension needs its session, or the count lives on the type's
growable). When a type's dead count is larger than its live count, and
its bucket is at least `index-threshold`, compact it:

- Build a **new** storage vector with only the live suspensions, in
  their old order, and a new index for the type (as `file-backlog!`
  does). Never mutate the old vector or the old bucket lists: a loop
  that is running holds them, and must keep seeing its snapshot.
- Only when no search is active (`trail-active?` is false): undo
  relies on counts into an append-only vector.
- Where to check: at a store of that type, or at a scan with no index
  (`store-snapshot`), whichever is simpler; not inside a running loop's
  iteration step.
- Iteration order of the live suspensions stays the same.

Test: store and kill 100k facts of one type, keeping 10 alive; a scan
must visit about 10, not 100k (a debug counter, or time it). And the
existing search golden tests must still pass.

## What VHC checks after the pin bump

- `make ci` green (no behaviour change is expected).
- `sh spikes/h5-checker/run.sh`: `flat`, `group20` and `deferred`
  should grow linearly by the spike's rule; `groupall` (one group of
  2500 names) may stay above, from observer fan-out on one shared
  variable (a finding, not part of this change).
- `make bench-check` on the checked set: CHR time ≈ 89 ms or less (it
  was 102 ms in the sandbox).

## Related

- VHC spec §12 req 4 (observer cost) and req 7 (indexing); D155.
- The probe: VHC with the name first in `sig`/`top` and their lookups;
  see D155.
