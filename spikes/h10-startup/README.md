# H10: start-up of a hello-world executable (S07.T05)

Spike for spec §14 item 1, D99, D100 (start-up budget 0.5 s) and
D117 (compiler criterion). Measurement only: no product code changes.
Not part of `make build` or `make ci`. Linux with GNU tools (`cp -s`,
`find -xtype`, `date +%N`).

    timeout 3000 spikes/h10-startup/run.sh [--quick] SCHEME R

The M4 reference run (step `h10`) is `spikes/m4-reference.sh`.

- `SCHEME`: the Chez binary (absolute).
- `R`: an absolute dir outside the repo (and outside the main
  checkout), and fresh: exit 2 if `R/vobj*` exists. We write only
  there: `src/`, `build/` (the exes and the trunk-hc and ghc
  outputs), `rt/`, `vobj*/` (the vfasl mirror trees), `out/` (stats,
  walks, plans, logs, `result.tsv`).
- Env: `BOOT_DIR` and `TRUNK_OBJ` (absolute, required; `TRUNK_OBJ` is
  never written; its objects may be plain fasl or vfasl, see "The kind
  of the store"), `GHC` (default `ghc`, must be 9.14.1), `BENCH_CPU`
  (see "What is pinned"), `H10_GROUPA` (see "Group A").
- `--quick`: 5 runs, 1 build, vfasl on the closure only, about 50 s
  (about 2.5 minutes with group A). The full run: 20 runs, 5 builds,
  vfasl on all the modules of `TRUNK_OBJ` (and the uncompressed
  variant), about 6 to 10 minutes. Agents run only `--quick`; the
  coordinator runs the full one.
- stdout is TSV: `H` rows (date and load at the start, `load-end` at
  the end), then `TAG CHEZ MEDIAN MIN MAX UNIT N NOTE` (the
  `chez-pin` row format). Exit 0 ok, 1 wrong output (a program printed
  something else, or had a non-empty stderr, or a walk segment is not
  its `.so`), 2 anything else: bad setup, a failed build or step, a
  timeout, a row with no number. The no-new-files guard of
  `common.sh` runs on every exit path.

Rows with `vfasl` in the tag exist only on a `fasl` store; `sandbox.tsv`
below is a `fasl` store (H row `store-kind` is missing from it: it
came before that row).

`sandbox.tsv` is the FULL run on a fasl store (2026-12-10, sandbox,
load 1.2 to 1.5): 20 runs, 5 builds, vfasl on all 508 store modules
(and the uncompressed variant), pinned to CPU 0, with `H10_GROUPA` set
to a copy of `bench/a/rewrite` (5 rounds for group A). It is the run
the decision was made on. `sandbox-vfasl.tsv` is the full run on the
vfasl store after S07.T05b ("Applied" below). `reference.tsv` is the
reference run on the human's machine (2026-12-11, commit 3839a1d, on
the vfasl store; "Reference run" below). The same run is part of
`spikes/s07-reference.sh` (see `spikes/s2-trunk/README.md`,
"Reference runs").

## The kind of the store

Since S07.T05b `vhc-backend compile` writes vfasl objects, so a
`TRUNK_OBJ` from `make trunk-build` is vfasl. An older one is plain
fasl. `store-kind.ss` looks at every module object of `TRUNK_OBJ` at
setup (one fasl header, then vfasl entries only: the test of
`vfasl-object?` in `tests/unit-util.sls`, copied) and says `fasl` or
`vfasl` (a mix or an empty tree: exit 2). The run has the H row
`store-kind`.

- `store-kind fasl`: the run converts the objects to vfasl itself
  (step 4), builds the `*.vfasl*` exes and has their rows, as in the
  numbers of "Decided" below. A program's own objects that the backend
  already wrote as vfasl are only mirrored, not converted.
- `store-kind vfasl`: nothing to convert. There are no `*.vfasl*` exes,
  no `h10.vfasl.*`, `h10.scan.trial-load-vfasl`, `h10.walk.hello.vfasl.*`,
  `h10.d117.link-vfasl` or `h10.d117.ratio-vfasl*` rows. The `*.vhc`
  rows measure the vfasl objects, and the D117 rows the current link.

## What is pinned

With `BENCH_CPU=N` these run under `taskset -c N`: every timed run of
an exe and the floors, the D117 builds (`ghc` and `scheme` go through
small wrappers in `R/out/bin`, so every process inside `trunk-hc` is
pinned), the walks, `plan.ss`, the vfasl conversions and the `cat`.
Not pinned: the builds of step 2 (not timed), and the store check at
setup (its result is not a row). Without `BENCH_CPU` nothing is pinned
(`H cpu any`).

## Files

| file | what |
|---|---|
| `run.sh` | the whole run; sources `spikes/m2-bench/common.sh` (checks, pin, H rows, the no-new-files guard) |
| `Hello.hs` | `main = putStrLn "Hello, world!"` |
| `Heavy.hs` | `printf`, `read` at Int and Double, `show` of a list |
| `ConcHello.hs` | one `forkIO` and an `MVar` handoff, then a line; it also names `forkOS`, so the closure has `GHC.Internal.Conc.Bound` (M4/S07) |
| `empty.ss` | an empty script: the Chez floor |
| `reference-m4.tsv`, `sandbox-m4.tsv` | the S07.T04 runs (D314, "Result (M4)") |
| `walk.ss EXE MODLIST [--check]` | loads the fasl objects of an exe one entry at a time, as `load` does; times `fasl-read` and the run of each entry (on a vfasl exe an entry is a whole module: read maps and relocates it, run is its top-level init); segments: runtime, each module |
| `plan.ss WRITE ROOT.vcore DIR...` | what vhc-link does before it writes: `static-modules`, `plan-program`, `load-program!` (the trial load), a copy of the closure; the closure in load order; ref chains for the biggest modules |
| `store-kind.ss DIR` | `fasl` or `vfasl`: the kind of the module objects of an object tree |
| `vfasl.ss SRC DST all\|LIST [nocompress]` | a mirror of an object tree (symlinks), with some `.so` converted by `vfasl-convert-file`; exit 2 if DST exists or SRC has a symlinked dir |

`walk.ss` uses a Chez internal (`$make-load-binary`, what `load` runs
on each entry). That is fine for a spike. The Scheme programs follow
the formatting, naming and comment rules of STYLE.md; they are not
checked.

## What run.sh does

1. Setup: the checks, the sources, the expected outputs, the H rows.
2. Builds under `R/build`: `Hello`, `Heavy` and `ConcHello` with `tools/trunk-hc.sh
   -O1 -rtsopts` and with `ghc -package-env - -O1 -rtsopts`; `rtonly`,
   an exe of the runtime objects and a tiny `main` (the core fixtures
   of `tests/run/core`, no store).
3. `plan.ss` on Hello, Heavy and ConcHello (and the group A program) against
   `V/obj` and `TRUNK_OBJ`: the closure (D99) per unit against the
   `.vbi` count, the static scan, the plan, the trial load, the write.
4. vfasl (only on a `fasl` store): `vfasl.ss` on the closures (quick) or on every module (full)
   into `R/vobj`; the `Main` objects into `R/vobj-main.*`; `hello.vfasl`
   and `heavy.vfasl` are linked against those trees. Full also builds
   the uncompressed variant (`hello.vfasl-nc`).
5. D117: Hello from clean (`rm -rf` of the out dir), 1 or 5 times:
   `ghc -O1`, `ghc -O1 -no-link`, `trunk-hc` whole, and the parts of
   trunk-hc with `tools/trunk-lib.sh`'s own functions (store check,
   GHC with the plugin, `vhc-backend compile`, `vhc-link`), then
   `vhc-link` against the vfasl trees.
6. Runs: one warm-up of each exe, then N rounds, round robin. Each
   round: one wall run (`date +%s%N` around the process; exit status,
   stdout and an empty stderr checked), then one `+RTS -s<file> -RTS`
   run, read for `INIT` elapsed (the awk of `tools/bench-suite.sh`
   `run_once`) and `Total`; a missing line is exit 2. After the rounds
   one run under `/usr/bin/time -f %M` for the RSS. Floors: `true` and
   `scheme --script empty.ss`.
7. `walk.ss` three times on `hello.vhc` and on `hello.vfasl`; the first
   walk of each compares every segment byte for byte with its `.so`
   (`--check`), and checks that each module starts on an entry
   boundary.
8. The guard of `common.sh`, the rows.

## Group A

`H10_GROUPA=/abs/dir/of/a/group-A/program` (for example
`bench/a/rewrite`; read only, it is copied to `R/groupa`), quick or
full. It is built and run as `tools/bench-suite.sh` does: the main
file is `Main.hs` or `Main.lhs`, the flags come from `hc-opts`, the
args are the `norm` line of `args` without its first word, stdin is
`stdin.norm`, else `stdin`, else `/dev/null`, and the run must give
`expected/norm/stdout` and the exit status of `expected/norm/exit`
(stderr empty, or `expected/norm/stderr`). Three exes: `groupa.vhc`
(trunk-hc), `groupa.ghc` (`ghc -O1`) and `groupa.vfasl`; rows
`h10.groupa.*` as for the others, `GA_RUNS` rounds (2 quick, 5 full).
Its wall is the whole run, so only its `INIT` is judged against the
budget. Tested on `bench/a/rewrite` (a `Main.lhs`) in the sandbox.

## Rows

| tag | unit | what |
|---|---|---|
| `h10.NAME.wall`, `.init`, `.outside-init` | s | wall, `INIT` elapsed, and (wall of the `-s` run) minus `Total` elapsed. NAME: `hello.vhc`, `hello.ghc`, `heavy.vhc`, `heavy.ghc`, `conchello.vhc`, `conchello.ghc`, `rtonly`, `hello.vfasl`, `heavy.vfasl` (full: `hello.vfasl-nc`), `groupa.vhc`, `groupa.ghc`, `groupa.vfasl` |
| `h10.NAME.exe-bytes`, `.rss` | bytes, KiB | size, max RSS of one run |
| `h10.floor.true.wall`, `h10.floor.chez.wall` | s | exec of `true`; Chez with an empty script |
| `h10.hello.vhc.cat` | s | `cat` of the exe, page cache (83 MB on a fasl store, 26 MB on a vfasl one) |
| `h10.PROG.closure-modules`, `.closure-bytes`, `.closure.UNIT` | count, bytes | the closure (D99) per unit; the note has the unit's `.vbi` count |
| `h10.hello.closure-conc-bound`, `h10.conchello.closure-conc-bound` | count | 1 if `GHC.Internal.Conc.Bound` is in the closure, else 0 (M4/S07) |
| `h10.store.vbi` | count | `.vbi` files in the dirs (508 in the store, plus `Main`) |
| `h10.scan.*` | ms | `static-all` (`static-modules` over `V/obj` and `TRUNK_OBJ`), `static-store`, `plan`, `trial-load`, `trial-load-vfasl`, `write` |
| `h10.walk.NAME.*` | ms, count | `runtime` (read + run), `read`, `run`, `entries`, `bytes`, `gc-count`, `total` of the walk; `h10.walk.hello.top.MODULE-{ms,bytes,entries}` for the 10 biggest modules |
| `h10.vfasl.*` | s, bytes, count | conversion time, bytes before and after, module count, failures (`fasl` store only) |
| `h10.d117.*` | s, ratio | the build times, `ours` (backend + link), the ratios (`link-vfasl` and `ratio-vfasl*` on a `fasl` store only) |

Each start-up row of a vhc exe notes `budget 0.5 s (D100), near 0.25 s`
and one of `over`, `near` (above 0.25 s) or `under`.

## Reading the numbers

These are the numbers of the fasl store (`sandbox.tsv`). For the vfasl
store see "Where the time goes on the vfasl store" in "Applied".

- A vhc exe is: a `#!` line, the runtime objects (0.45 MB), the module
  objects of the closure, a trailer that calls `hs-main`. Chez loads
  it like any `--script`: fasl-read each object, run its entries.
- Where Hello's start-up goes (sandbox full run): exec and the Chez
  boot about 0.033 s (the `floor.chez` row); reading the 83 MB exe
  from the page cache about 0.007 s; the fasl-read of the module
  objects is the bulk (425 ms of the walk, 146100 entries);
  running the entries (top-level init) 79 ms; the runtime objects
  3.6 ms. The walk's clock calls add overhead, so read the shares,
  not the sum: the walk's total (0.585 s) is close to `INIT`.
- The planner's probe (not this script) says the load cost is mostly
  per fasl entry, not per byte: each top-level form is its own fasl
  entry, with its own compressed frame and symbol interning. The
  numbers here do not separate the two.
- The seven biggest modules are 254 ms of the walk: `Types` 88 ms (14.2 MB, 29099 entries), `Classes` 66 ms (11.6 MB, 16361 entries), `Foreign.C.Types` 27 ms (4.4 MB, 8891 entries), `System.Posix.Types` 25 ms (4.1 MB, 8177 entries), `Generics` 17 ms (2.9 MB, 5375 entries), `Tuple` 17 ms (2.6 MB, 5725 entries), `Heap.Closures` 15 ms (2.6 MB, 4199 entries).
  Hello uses a few bindings of them (the closure is by module, D99).
  `chain` lines in `R/out/plan.hello.tsv` give one ref chain from
  `Main` for each of the 10 biggest modules.
- GC during the load is not the driver (52 collections in the walk;
  the planner's probe: GC off 0.62 s, a 64 MB trip 0.60 s). The `-s`
  GC line is 0 because it leaves out the load.
- The static scan (`static-modules` over every `.vbi`) is not done at
  exe start. It runs in `vhc-run --main` and in `vhc-link`, about
  14 ms here. It is small next to vhc-link's trial load of the
  closure (538 ms): vhc-link loads all the objects once to find
  what would make the exe fail at its start (Note [Executable]).
- The stage said about 550 `.vbi` files in the store. There are 508
  (241 `base`, 266 `ghc-internal`, 1 `ghc-prim`), plus the program's
  own `Main`. Hello's closure is 166 modules: 165 of
  `ghc-internal`, none of `base`, `Main`. Heavy adds one `base` module.
- `Heavy` costs almost the same as Hello: the closure of Hello is
  already most of what a program needs. A group A program (rewrite) has INIT 0.573 s as vhc exe and 0.261 s with vfasl: 0.005 s more than Hello.

## Decided (2026-12-10)

Both H10 criteria failed (start-up over 0.5 s; compiler ratio under
2), so this was a stop-and-ask (S07.T05). The human decided:

- **Executables:** lever 1 (vfasl per module object, written by
  `vhc-backend compile`) is applied now, as task S07.T05b. D257
  records it and T05b amends D257 with the result.
- **Compiler (D117):** carried to M5/M8. The trial load is vhc-link's
  safety check, and even both levers together estimate 1.82,
  under 2. A fix needs the driver work (M8) and finer dead code
  elimination (§14 item 1).

Numbers are from `sandbox.tsv`, the full run (20 runs, 5 builds,
pinned to CPU 0, `rewrite` as group A). Medians. The D117 rows are
medians of 5 builds.

Executables, against D100's 0.5 s (near: above 0.25 s):

| program | wall | INIT | exe | RSS | verdict |
|---|---|---|---|---|---|
| Hello, trunk-hc `-O1` | 0.577 s | 0.568 s | 83.3 MB | 161 MiB | over |
| Heavy, trunk-hc `-O1` | 0.580 s | 0.571 s | 83.9 MB | 161 MiB | over |
| Hello, `ghc -O1` | 0.003 s | 0.000 s | 1.3 MB | 3.5 MiB | reference |
| runtime only (`rtonly`) | 0.040 s | 0.035 s | 0.5 MB | 47 MiB | under |
| Hello, vfasl per object | 0.268 s | 0.258 s | 26.3 MB | 179 MiB | near |
| Hello, vfasl uncompressed | 0.238 s | 0.229 s | 154.7 MB | 175 MiB | under |
| Heavy, vfasl per object | 0.272 s | 0.260 s | 26.5 MB | 172 MiB | near |
| Group A rewrite, trunk-hc (wall is the whole run) | 6.727 s | 0.573 s | 84.1 MB | 221 MiB | over |
| Group A rewrite, `ghc -O1` | 0.288 s | 0.000 s | 1.5 MB | 7.5 MiB | reference |
| Group A rewrite, vfasl | 6.309 s | 0.261 s | 26.6 MB | 191 MiB | near |

Compiler (D117), Hello from clean. The store check (0.264 s) and
GHC's frontend with the plugin (0.066 s) are shown apart and are
not in "ours", which is `vhc-backend compile` + `vhc-link`:

| part | s |
|---|---|
| `ghc -O1` whole | 0.325 |
| trunk-hc whole | 1.147 |
| store check (`trunk-native.ss`; a trunk tool) | 0.264 |
| GHC + plugin, `-no-link` | 0.066 |
| `vhc-backend compile` | 0.069 |
| `vhc-link` | 0.717 (the trial load of the closure is 0.538 of it) |
| ours (backend + link) | 0.788 |
| ratio ghc / ours (D117 wants at least 2) | 0.41 |

Levers, with the full run's numbers:

| # | lever | Hello wall | exe | RSS | D117 ratio | cost, risk |
|---|---|---|---|---|---|---|
| 0 | none | 0.577 s | 83.3 MB | 161 MiB | 0.41 | |
| 1 | vfasl per module object, written by `vhc-backend compile` | 0.268 s (near) | 26.3 MB | 179 MiB | 0.81 (link 0.340 s) | converting all 508 store objects: 8.96 s, 131 MB to 42 MB, 0 failures; a user module costs ms; the `.so` format changes, so `TRUNK_OBJ` is rebuilt; a separate task with tests and a D entry. Checked on Hello, Heavy and the group A rewrite; level 2 and the static pointer table are for T05b |
| 2 | uncompressed vfasl (`hello.vfasl-nc`) | 0.238 s (under) | 154.7 MB | 175 MiB | | 0.029 s less than lever 1 for an exe 5.9 times bigger (the store: 245 MB against 42 MB); not worth it |
| 3 | vfasl of the whole exe at link | planner's probe: 0.34 to 0.36 s | 25 MB | 480 MiB | | 9 s and 1.9 GB per link: rejected. Not in this script |
| 4 | vhc-link without the trial load, or a cheaper check (the runtime fingerprint of the store objects, Note [Executable]) | no change | | | 1.30 alone; 1.82 with lever 1 (estimates: the load time of `plan.ss`, timed in another process, taken off the link) | link 0.717 s becomes about 0.18 s; with lever 1 the ratio gets closer to 2, but it stays an estimate (one build, and a subtraction of a load timed in another process). The trial load is a safety check: dropping it moves the failure from link time to start-up |
| 5 | a smaller closure: reachability per binding (§14 item 1's finer DCE, §9.3) | not measured | | | | the seven big modules are 254 ms and Hello uses few of their bindings; medium to large work; M5 |
| 6 | lazy module loading | not measured | | | | large; Chez has no autoload for top-level variables; not now |
| 7 | `petite` boot | at most -0.015 s (planner's probe) | | | | fails today (exit 2); no |

The numbers of levers 3 and 7 come from the planner's probe, not
from this script.

Lever 1 takes Hello from 0.577 to 0.268 s: under the budget, above
0.25 s. Lever 4 and finer dead code elimination (lever 5) are not
applied; D117 stays open for M5/M8. The numbers are in D257 and §14
item 1.

## Applied (S07.T05b)

`vhc-backend compile` now writes vfasl objects (D257), so
`make trunk-build` gives a vfasl store (`store-kind vfasl`).
`sandbox-vfasl.tsv` is the full run on it: 20 runs, 5 builds, pinned
to CPU 0, `rewrite` as group A (2026-12-10, sandbox, load about 1.2).
Its H row `commit af1a803-dirty` is the scripts at af1a803 plus
T05b's spike edits, which were not committed yet; they went in as
8a2c905. `sandbox.tsv` is kept: the fasl-store run the decision was
made on.
The `*.vhc` rows of the new run are the vfasl objects; the table
compares them with the `*.vhc` rows of the old run.

| program | fasl: wall | INIT | exe | RSS | vfasl: wall | INIT | exe | RSS |
|---|---|---|---|---|---|---|---|---|
| Hello | 0.577 s | 0.568 s | 83.3 MB | 160 MiB | 0.271 s | 0.262 s | 26.3 MB | 171 MiB |
| Heavy | 0.580 s | 0.571 s | 83.9 MB | 160 MiB | 0.274 s | 0.259 s | 26.5 MB | 171 MiB |
| Group A rewrite (wall: the whole run) | 6.727 s | 0.573 s | 84.1 MB | 221 MiB | 6.654 s | 0.267 s | 26.6 MB | 191 MiB |

Start-up is now under D100's 0.5 s for every program measured:
Hello 0.262 s INIT, Heavy 0.259 s, `rewrite` 0.267 s. The five group A
programs on the trunk (one run each, `ga-run.log`, not in this tsv)
have INIT 0.27 to 0.29 s. The 0.262 s of Hello is the median of the 20
runs of `sandbox-vfasl.tsv`; the 0.267 to 0.300 s in D256 are
medians of other full runs (the S2 runs, `spikes/s2-trunk`). The runtime alone is 0.035 s, so the closure's load is about
0.23 s of Hello's 0.262 s. Hello is above 0.25 s ("near"), as the
lever 1 estimate said.

D117 (Hello from clean, 5 builds, medians), fasl store against vfasl
store:

| part | fasl store | vfasl store |
|---|---|---|
| `ghc -O1` whole | 0.325 s | 0.330 s |
| `vhc-backend compile` | 0.069 s | 0.070 s |
| `vhc-link` | 0.717 s | 0.337 s |
| ours (backend + link) | 0.788 s | 0.409 s |
| ratio ghc / ours | 0.41 | 0.80 |
| ratio without the trial load (estimate) | 1.30 | 1.91 (range 1.65 to 2.02) |

D117 is still under 2 (0.80), and the estimate without the trial load
(1.91) is a subtraction from another process, not a measure. It stays
carried to M5/M8, as decided: the trial load is vhc-link's safety
check, and finer dead code elimination is the next lever.

### Where the time goes on the vfasl store

From the `h10.walk.hello.*` rows of `sandbox-vfasl.tsv` (3 walks,
medians), against `sandbox.tsv`. On a vfasl object an entry is a
whole module, so Hello has 166 entries, not 146100. "Read" is
`fasl-read`, which on vfasl is `S_vfasl`: it unpacks the image,
interns the symbols and fixes the code relocations (`c/vfasl.c`).
"Run" is the module's top-level init (`run-outer` of the vector that
the read gives, `s/7.ss`). The split moved: read 425 to 84 ms, run 79
to 131 ms. We did not find why run grew, so compare read + run.

| | fasl store | vfasl store |
|---|---|---|
| read | 425 ms | 84 ms |
| run | 79 ms | 131 ms |
| read + run | 504 ms | 215 ms |
| runtime objects | 3.6 ms | 3.6 ms |
| walk total | 0.585 s | 0.220 s |
| entries | 146100 | 166 |
| collections | 52 | 22 |

The biggest modules (read + run, vfasl; fasl in brackets): `Types`
33 ms (88), `Classes` 23 (66), `Foreign.C.Types` 9 (27),
`System.Posix.Types` 8 (25), `Generics` 6 (17), `Heap.Closures` 5
(15), `Tuple` 4 (17). The seven are 88 ms, 41% of the 215 (254 ms and
51% before). The other 159 modules are 127 ms, about 0.8 ms each.
So the load is now spread over the closure more than it was: finer
dead code elimination (§14 item 1) is still the lever for start-up,
but it has no big few-module chunk left to cut.

Cost of the change, from `make trunk-build` (508 objects, all ok):
`ghc-internal` 38.3 s of CPU (38.6 s wall), peak RSS 2490 MB (the
conversion of its big modules); `base` 4.1 s. `make trunk-check`: 56
of 56 programs ok, peak RSS 189 MB (272 MB before).

## Reference run (S07.T09)

Reference machine, 2026-12-11, commit 3839a1d (clean), `run.sh` full
(20 runs, 5 builds, `rewrite` as group A with 5 rounds), on the vfasl
store, load 1.0 at the start. `BENCH_CPU=0` pins the runs and the
D117 builds; the builds of step 2 are not pinned (h10 does not read
`S2_BUILD_CPUS`). Rows in
`reference.tsv`. Medians. Sandbox: `sandbox-vfasl.tsv` (Hello 0.271 s
wall, INIT 0.262 s; D117 ratio 0.80).

| row | wall | INIT | exe | RSS |
|---|---|---|---|---|
| Hello, trunk-hc `-O1` | 0.265 s | 0.255 s | 26.3 MB | 172 MiB |
| Heavy, trunk-hc `-O1` | 0.267 s | 0.254 s | 26.5 MB | 172 MiB |
| runtime only (`rtonly`) | 0.039 s | 0.034 s | 0.5 MB | 47 MiB |
| Hello, `ghc -O1` | 0.0035 s | 0.000 s | 1.3 MB | 3.8 MiB |
| Group A rewrite, trunk-hc (wall is the whole run) | 6.736 s | 0.255 s | 26.6 MB | 191 MiB |
| Group A rewrite, `ghc -O1` | 0.284 s | 0.000 s | 1.5 MB | 7.9 MiB |

Hello is under D100's 0.5 s budget (and above 0.25 s, so "near"), as in
the sandbox. Chez on an empty script: 0.032 s. The closure is the same:
166 modules for Hello, 167 for Heavy and `rewrite`; 508 `.vbi` files in the store (509 with `Main`).
The walk: read 82 ms, run 126 ms, total 0.214 s.

D117, Hello from clean (5 builds, median, s):

| part | s |
|---|---|
| `ghc -O1` whole | 0.325 |
| trunk-hc whole | 0.762 |
| store check (a trunk tool, not ours) | 0.268 |
| GHC + plugin, `-no-link` (not ours) | 0.067 |
| `vhc-backend compile` | 0.070 |
| `vhc-link` | 0.329 |
| ours (backend + link) | 0.399 |
| ratio ghc / ours (D117 wants at least 2) | 0.817 (0.801-0.827) |
| same, without the trial load (estimate) | 1.897 (1.843-1.937) |

The estimate is under 2 in every build here (the sandbox's range,
1.65 to 2.02, crossed 2). D117 is still not met; carried to M5/M8.

## M4 (S07)

What changed since the reference run:

- The store is the post-S06 one (vfasl, `store-kind vfasl`).
- `rtonly` now links the runtime roots `runIO`/`runNonIO`;
  `tophandler.vcore` is in `order`.
- `trunk-native.ss` also lists ghc-internal's stub library (for
  `forkOS_entry`, D309).

**ConcHello.** `ConcHello.hs` forks one thread with `forkIO`, hands a
string back in an `MVar`, and prints it. Built by trunk-hc and by
`ghc -O1`, as Hello. Rows `h10.conchello.*`. Why: a program whose
closure has `GHC.Internal.Conc.Bound` pays the `forkOS_entry` fill at
start (about 0.56 ms, see Result). Hello does not.

What decides is not the import of `Control.Concurrent`. It is a
reference that reaches a binding of `GHC.Internal.Conc.Bound`:
`forkOS`, `forkOSWithUnmask`, `isCurrentThreadBound`,
`runInBoundThread`, `runInUnboundThread` or `rtsSupportsBoundThreads`
(the closure is by module reachability, D99). So plain `forkIO` and
`MVar` users don't pay the fill, and `System.Timeout.timeout` users do
(it uses `rtsSupportsBoundThreads`). D309 (18) says "imports
Control.Concurrent"; D314 (T04) corrects it.

The planned program (`forkIO` alone) imports `Control.Concurrent` but
reaches no such binding: its closure was Hello's, 166 modules. So
ConcHello also names `forkOS`, in a branch on
`rtsSupportsBoundThreads`. That is `False` on VHC and on `ghc` without
`-threaded`, so `forkIO` runs and the output is the same. Now the
closure has the module (167 modules).

**The closure check.** `h10.PROG.closure-conc-bound` is 1 if the
closure has `GHC.Internal.Conc.Bound`. ConcHello must have it, else
exit 2: it would not test the fill. Hello's value is only a row (0).

**Budget.** Hello and ConcHello medians under 0.5 s (D100, D257). Over
0.5 s is a stop-and-ask. The fill itself is too small to see in wall
time; T03's micro measures it.

**Who runs what.** Agents run `--quick` (with `H10_GROUPA`). The
coordinator and the human run the full one (the human through
`spikes/m4-reference.sh`, T03).

**A note.** The D117 "parts" (step 5) don't call `trunk_stubs`. That
is a no-op for Hello, which has no C stubs.

**Sandbox quick (2026-12-31, not a result).** `--quick` with
`H10_GROUPA=bench/a/rewrite`, pinned to CPU 0, load about 5 (other
work on the machine). Medians: Hello wall 0.353 s (INIT 0.336 s),
ConcHello wall 0.333 s (INIT 0.299 s), Heavy wall 0.347 s, rtonly
0.053 s, rewrite INIT 0.295 s. All under 0.5 s. `closure-conc-bound`
0 for Hello, 1 for ConcHello. D117 ratio 0.84.

### Result (M4, D314)

Data: `reference-m4.tsv` and `sandbox-m4.tsv`, from
`spikes/m4-reference.sh` (step `h10`, `H10_GROUPA=bench/a/rewrite`),
commit 7b7a29d (94d5df2 after the rebase onto master, the same code),
pinned to CPU 0, 20 runs, 5 builds, store kind `vfasl`. Reference
(sandbox), medians:

| Program | Wall (s) | INIT (s) |
|---|---|---|
| Hello | 0.273 (0.274) | 0.259 (0.259) |
| ConcHello | 0.276 (0.278) | 0.260 (0.262) |
| Heavy | 0.276 (0.280) | 0.265 (0.266) |
| `rewrite` (group A) | 6.94 (6.81) | 0.269 (0.271) |
| runtime alone | 0.0445 (0.0453) | 0.039 (0.039) |

- All under D100's 0.5 s, and within 0.01 s of M3's reference
  (Hello 0.265 s, Heavy 0.267 s; D257).
- Exe sizes: Hello 26.5 MB, ConcHello 26.6 MB, Heavy 26.7 MB. RSS
  174 MiB for the three (D257: 172 MiB).
- `closure-conc-bound`: Hello 0, ConcHello 1. ConcHello pays the
  `forkOS_entry` fill (0.56 ms cold, `m4-micro`). It is not visible in
  the wall time (0.276 s against 0.273 s).
- D117, Hello from clean: ratio 0.79 (0.81), 1.82 (1.84) without the
  trial load (D257 reference: 0.82 and 1.90).

### Decision (M4, D314)

No budget problem: D257's 0.27 s holds on the post-S06 store. The
fill stays as it is (under 1 ms): a note for S08. D309 (18) is corrected: the fill
needs a reference to a `GHC.Internal.Conc.Bound` binding, not just the
import of `Control.Concurrent`.
