# GHC testsuite programs (concurrency, continuations)

Programs from GHC 9.14.1's testsuite (`testsuite/tests/` of the
ghc-9.14.1 source tree), run by `make trunk-check` next to
`tests/run/main` (D269). The library is `(tests run-main)`. The files,
the run and the checks are those of `tests/run/main/README.md`, with
the differences below. `LICENSE` is the testsuite's
(`testsuite/LICENSE`); none of the GPL files it names is here.

`SOURCES.tsv` has a row for each program: the testsuite files it was
copied from, the `all.T` line and entry, and every change made.

Files of a program P:
- `P.hs` and its other modules (in `P/`): copied unchanged.
- `P.stdout`: the testsuite's, byte for byte. When the testsuite has
  none (its driver then expects empty stdout), an empty `P.stdout`.
- `P.exit`: from the entry's `exit_code(N)`.
- `P.args`: from `extra_run_opts`, one argument per line, without the
  tuning flags D264 drops (`-H`; `-ki`, `-kc`, `-kb`). An `+RTS ...
  -RTS` block left empty goes.
- `P.stderr`: regenerated with GHC 9.14.1, not copied: GHC prints call
  sites with the path it compiled (`tests/run/ghc/P.hs`). Compared by
  eye with the testsuite's.
- `P.ignore-stdout`: an empty file, for the entry's `ignore_stdout`.
  Stdout is not compared, and there is no `P.stdout`.
- `P.levels`: the levels P runs at, one per line (`O0` or `O1`), for
  an entry that passes `-O` (`O1`) or `-O0` (`O0`). None: both.

Names are the testsuite's (lowercase, digits, `_` and `-` are fine)
and must not be the name of a program in `tests/run/main`: the work
dirs are `build/trunk-check/<lvl>/<P>`.

Vendoring a test:
1. Its `all.T` entry runs in the `normal` way (not `only_ways` of the
   threaded ways, not `skip`, not `-N`).
2. Copy `P.hs`, its modules and `P.stdout` (check for `-ws-32` or
   platform variants: take the 64-bit Linux one).
3. Write `.exit`, `.args` and the markers from the entry.
4. `make test TESTS=tests/unit/run-main-ghc.ss` builds and runs it
   natively at its levels (`P.levels`, else both) and compares. A
   program that prints on stderr fails there: copy
   `build/run-main-ghc/O0/P/stderr` to `P.stderr`, check that O1's is
   the same, and compare it with the testsuite's `P.stderr` (only
   paths may differ).
5. Add its row to `SOURCES.tsv`; `make test` checks the rows.
6. The coordinator runs `make trunk-check`.

| Batch (stage) | Tests |
|---|---|
| 1 (M4/S01): fork, MVar, delay, status | AtomicPrimops, conc001, conc002, conc003, conc004, conc006, conc013, conc025, conc026, conc027, conc028, conc051, conc071, readMVar1, readMVar3, T5421, threadstatus-9333, tryReadMVar1, tryReadMVar2 |
| 2 (M4/S02): async exceptions, `-K` | (vendored in S02) |
| 3 (M4/S03): STM | (S03) |
| 4 (M4/S04): finalizers, deadlock | (S04) |
| 5 (M4/S05): continuations | (S05) |
| 6 (M4/S06): safe FFI, callbacks | (S06) |

Not vendored, with the reason: conc069, conc069a, conc070, conc072,
numsparks001, conc037, conc038, foreignInterruptible,
setnumcapabilities001, T21651, T21969, hs_try_putmvar001,
hs_try_putmvar003, concprog001, T13615 (threaded ways only, or `-N`);
T4262, conc036 (`skip`); T5558 (concurrent ways only); conc059,
hs_try_putmvar002 (a C `main`, `-no-hs-main`, the `hs_try_putmvar`
API); allocLimit4 (`-xq`); T13916_Bracket (not in `all.T`; needs `stm`
and `vector`); stack002, stack003, stack004 (`-k`, `-kc`, `-kb`;
stack004 reads `GHC.RTS.Flags`).
