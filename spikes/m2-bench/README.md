# M2 bench harness (S06.T00)

Shared timing and compile harness for the S06 spikes (S2, S3, S6 and
the M2 numbers: T01–T04). Not part of `make ci`. `run.sh` is its
self-test.

    timeout 900 sh spikes/m2-bench/run.sh [--quick] SCHEME SCRATCH

SCRATCH must be absolute and outside the repo (and outside the main
checkout, for a worktree). We write only there. `--quick` takes a few
seconds, the full run about 4 minutes (the cp0-off loops are slow).

## Files

| file | what |
|---|---|
| `common.sh` | shell part, sourced: checks, pin, timeout, `/usr/bin/time`, H rows, the no-new-files guard |
| `runtime-obj.sh LEVEL OUT` | builds `(vhc runtime)` at level 2 or 3 into the object root OUT |
| `harness.ss` | Scheme part, `(m2-bench harness)`: timed loops (micro.ss), rows, compile and load helpers, merge |
| `compile.ss` | compile, load or merge, one run per process |
| `toy.ss` | a hand-written module in `--dump-scheme` shape |
| `selftest.ss` | times the toy loops; the template of the T01/T02 drivers |
| `run.sh` | the self-test |

## API for T01–T04

### Shell (`common.sh`)

Set `M2_BENCH` to this dir, then source it:

    M2_BENCH=$(CDPATH= cd -- "$(dirname "$0")/../m2-bench" && pwd -P)
    . "$M2_BENCH/common.sh"
    m2_init "$1" "$2"

| function | what |
|---|---|
| `m2_init SCHEME SCRATCH` | SCHEME must be absolute; checks the tools and paths, sets `SCHEME`, `SCRATCH`, `CHEZ` (version), `pin`; makes `$SCRATCH/out` |
| `m2_check_dir DIR NAME` | DIR absolute, outside the repo and the main checkout, no `.`/`..` part, no space, `:`, `;`, quote or backslash; checked on the deepest existing parent (`cd -P`) before it makes DIR |
| `m2_libdirs RT` | the libdirs of a runtime root: `ROOT::RT/obj:RT/build/gen` |
| `m2_scheme LEVEL RT SECS OUT TIMEFILE SCRIPT ARG...` | runs SCRIPT with `--script` at `--optimize-level LEVEL` against RT (`""`: no libdirs), under `timeout -k 10 SECS`, `/usr/bin/time` and the pin; stdout to OUT. Returns 0, 1 or 2 (timeout and anything else) |
| `m2_proc_rows TAG TIMEFILE` | rows `TAG-proc-wall` (s), `TAG-proc-cpu` (s), `TAG-rss` (KiB) |
| `m2_h_rows SCRIPT` | the H rows: script, chez, date, commit (`-dirty`), kernel, nproc, load-start, cpu, binary, rts-variant, quick |
| `m2_guard_start`, `m2_guard_check` | no file under the repo newer than the start (`.git`, `.worktrees` aside), nor under the main checkout's `build/` and `vhc/` (from a worktree), else exit 2 with the list |
| `m2_die MSG` | message on stderr, exit 2 |

`m2_scheme` exports nothing itself: set `M2_N`, `M2_RUNS` and the like
in the env, in a subshell if only for one call (an assignment before
a function call may stay set in POSIX sh).

### Runtime roots (`runtime-obj.sh`)

    SCHEME=... sh runtime-obj.sh LEVEL OUT

Builds `vhc/runtime.sls` and `vhc/runtime/*.sls` (and the generated
`(vhc runtime config)`, variant internal) with `tools/build.ss` at
`--optimize-level LEVEL`. One OUT per level. It writes `OUT/stamp`,
`OUT/obj`, `OUT/build/gen` and `OUT/build.log`, and prints the row
`m2.rt.runtime.objects.lLEVEL` (sum of the `.so` bytes).

- `tools/rts-config.sh` only takes a FILE under `build/` (relative):
  it runs with cwd OUT.
- `tools/build.ss` runs from the repo root with `VHC_OBJ_DIR=OUT/obj`:
  it checks file names against library names and prunes orphans by
  source paths relative to the cwd. An empty `VHC_OBJ_DIR` would prune
  `build/obj`.
- No `build/` dir in the libdirs: with `--compile-imported-libraries`
  a stale library there would be rewritten. Same idea as the
  Makefile's `LIBDIRS_PORTABLE`. Only the runtime is needed, so no
  YCHR roots.
- The stamp holds level, Chez version, variant and commit. A different
  stamp wipes `OUT/obj` and `OUT/build`. A stamp that does not start
  with `level `, or a non-empty OUT with no stamp, is refused (exit 2):
  we never delete a dir we did not make.
- SCHEME must be an absolute path (the build runs from the repo
  root).
- Chez does not record the level in a `.so`. The separate roots and
  the stamp are the guarantee; the size row is a hint (level 3 is a
  bit smaller).
- Objects compiled against one root load only with that same build
  of that root ("different compilation instance"). Build the root at
  the start of each run, before any compile.

### Scheme (`harness.ss`)

A script loads it in memory (nothing is written), then imports it:

    (load (string-append (getenv "M2_BENCH") "/harness.ss"))
    (import (m2-bench harness))

| export | what |
|---|---|
| `(fail code msg)` | msg on stderr, exit code |
| `(run-main name main)` | calls `(main args)`, args the script's arguments; an error raised out of it is exit 2 (name and the error on stderr) |
| `(env-count name default)` | env var as a fixnum > 0, exit 2 if bad; opaque to cp0 |
| `(opaque-int what s)` | the exact integer in s (an argument), exit 2 if not |
| `(chez-version)` | `"10.4.1"` |
| `(print-h key value)`, `(print-row tag chez value lo hi unit runs note)` | output; `print-row` exits 2 if the process already printed the tag |
| `fixed3`, `show-count`, `show-num` | number formats (`show-num`: exact integer as is, else 3 decimals) |
| `(config-tag level cp0 trip [rt])` | the reference for the config part of a tag (no script calls it: see "Tags and exit codes"), e.g. `"l3.cp0off.trip64.rtl2"`: level 2/3, cp0 `"off"`/`"once"`/`"default"` (→ `def`), trip `"default"` (→ `def`) or MB as a string, rt 2/3 (optional). `#f` leaves a part out |
| `(make-bench tag note expected copies)` | a timed loop: copies is a list of thunks (the same loop at different places, Note [Loop copies] in micro.ss), each gives the result, which must = expected; unit ns per iteration |
| `(run-group benches n runs chez)` | micro.ss's method; rows per bench below. A loop that raises exits 1 (the kernel's fault, like a wrong result) |
| `median`, `smallest`, `largest` | stats |
| `(check! tag got expected)` | exit 1 with "got X, expected Y" unless `=` |
| `(sample-thunk thunk)` | one call, measured: `sample-value`, `sample-wall-ns`, `sample-cpu-ns`, `sample-bytes`, `sample-gc-count`, `sample-gc-cpu-ns`, `sample-gc-real-ns`. No collect: the caller chooses |
| `(load-runtime!)` | loads `(vhc runtime)` and runs all its libraries, so later timings don't pay for it. Exit 2 ("stale runtime root") if `(vhc runtime thunk)` did not come from the root's obj dir: with a stale `.so` Chez silently loads the source |
| `(load-so! path)` | loads an object into the interaction environment, gives its sample; exit 2 on a failure, with a hint for "different compilation instance" |
| `(top-proc sym)` | the top-level procedure sym, exit 2 if unbound |
| `(file-bytes path)` | file size |
| `(condition-text c)` | a condition as Chez prints it |
| `(read-rows file)` | the rows of a row file (H rows, blank lines skipped) as records: `row-tag`, `row-chez`, `row-value`, `row-lo`, `row-hi`, `row-unit`, `row-runs`, `row-note` (`make-row` takes them in that order, `row?`); exit 2 on a bad line or a tag twice in the file |
| `(prefix? s t)` | is s a prefix of t? |
| `(merge-rows files)` | one row per tag over row files: median of values, smallest min, largest max, runs = row count; H rows skipped; exit 2 if a tag is twice in one file, or has two units or two Chez versions |

### `compile.ss`

Run with `m2_scheme` against a runtime root. One run per process.

    compile --level 2|3 --cp0 off|once|default --trip default|MB
            --tag BASE --so OUT.so [--preload SO]...
            [--check SYM ARG EXPECTED] FORMS.ss
    load --tag BASE [--check SYM ARG EXPECTED] SO...
    merge FILE...

- **compile** sets `collect-trip-bytes` (MB × 2^20; `default` leaves
  it), runs `load-runtime!` and reads all the forms of FORMS.ss (both
  untimed), collects, resets `maximum-memory-bytes`, then times
  `compile-to-port` into OUT.so with `write-object!`'s parameters
  (vhc/backend/main.sls) plus `run-cp0`. Rows, runs 1: `BASE` (wall
  ms), `BASE-cpu` (ms), `BASE-alloc` (bytes), `BASE-gc` (GC real ms),
  `BASE-gc-count` (collections), `BASE-peak` (`maximum-memory-bytes`),
  `BASE-retained` (heap after a full collect, forms dropped, minus the
  same before the read), `BASE-so` (bytes). `--check` then loads the
  `--preload` SOs in order (the modules OUT.so needs, e.g. a Lib
  compiled first), then OUT.so, in the same process, and checks
  `(SYM ARG)` = EXPECTED.
- SYM is the bare symbol name, as the dump prints it, with no `|…|`
  bars: `--check main:S2Dispatch.check 1000 …`. It goes through
  `string->symbol`, so bars would become part of the name.
- **load** runs `load-runtime!`, then loads each SO in order, each
  timed after a `(collect)`. Rows: `BASE-load` (ms, all files),
  `BASE-load-alloc` (bytes), `BASE-retained` (heap growth); with more
  than one SO also `BASE.NAME-load` per file (NAME: the file name
  without `.so`).
- **merge** is `merge-rows`: run N fresh compile processes, then merge
  their row files.
- Exit 0 ok; 1 wrong result (`--check` gave another value, or
  raised: a missing `--preload` shows up here as an unbound
  variable); 2 bad arguments, missing file, load failure or any other
  error.

### Tags and exit codes

- A tag is `SPIKE.GROUP.KERNEL.VARIANT[.CONFIG…]`, then a `-suffix`
  for a metric: `m2.self.compile.toy.l2.cp0off.rtl2-peak`,
  `m2.self.loop.sum.l3.cp0def.rtl3-bytes`. SPIKE is `s2`, `s3`,
  `s6` or `m2`.
- The config parts go last, in `config-tag` order: `l2|l3`,
  `cp0off|cp0once|cp0def`, `trip8|trip64|tripdef`, `rtl2|rtl3`.
  Only the axes a spike varies go in its tags. Its fixed settings go
  in one H row, e.g. `H config l3.cp0def.tripdef.rtl2` (the self-test
  writes `H config tripdef`).
- Variant names are hyphenated words, never dotted (`tagtab-tree`).
- Units: `ns` per iteration for every loop time row, `bytes` per
  iteration for its `-bytes` row.
- Suffixes. The primary row (no suffix) is wall time (`compile.ss`
  and `load-each.ss` add `-cpu`); `-gc` is GC real time; `-bytes` is bytes per iteration
  of a loop, `-alloc` the total bytes of a step; `-retained` is the
  heap after a full collect (`current-memory-bytes`) minus the same
  before. Scripts that differ: `s6-compile/core-read.ss` (primary row
  CPU, with `-wall`; `-gc` GC CPU), `s6-compile/passes.ss` (`-gc` GC
  CPU; `-bytes` the pass's total), `s6-compile/load-each.ss`
  (`-retained` from `bytes-allocated`). The row's note says which.
- `config-tag` is the reference for the config part. The shell
  scripts make it themselves: `m2-bench/run.sh` and
  `s6-compile/run.sh` have a `cfg_tag` that gives the same parts in
  the same order; S2 and S3 write `rtl2|rtl3` (S3: `rtguarded` and the
  other roots too), and `s6_retag` puts the cp0 part before it.
- Every script: exit 0 ok, 1 wrong result (or a kernel that raises
  inside a timed loop or a `--check`), 2 bad setup, an uncaught error
  outside the loops, or a timeout.

### How T01–T04 use it

- **T01/T02**: committed `baseline.ss` and variant forms files;
  `run.sh` sources `common.sh`, builds `rt-l2` (and `rt-l3` for T01a),
  `compile.ss compile` per variant with `--check`, then a driver in
  the `selftest.ss` pattern loads the `.so` files and runs
  `run-group` on 3 copies of each loop.
- **T03**: `compile.ss compile` per (module dump × `config-tag`), 3
  fresh processes, then `merge`; `compile.ss load` for cp0-off load
  and run. The real dumps must read back with `read`: the toy does not
  prove it.
- **T04**: `compile.ss load` for `.so` load time; `m2_scheme` and
  `m2_proc_rows` for RSS around `bin/vhc-backend`.

## Rows (self-test)

| tag | unit | what |
|---|---|---|
| `m2.rt.runtime.objects.l2`, `….l3` | bytes | runtime `.so` files per root |
| `m2.self.compile.toy.CFG` and `-cpu`, `-alloc`, `-gc`, `-gc-count`, `-peak`, `-retained`, `-so` | ms, bytes, count | compile of `toy.ss` (compile.ss) |
| `m2.self.compile.toy.CFG-proc-wall`, `-proc-cpu`, `-rss` | s, KiB | the compile process |
| `m2.self.loop.empty.CFG` and `-bytes`, `-gc`, `-gc-count` | ns, bytes per iteration; count per run | the empty loop |
| `m2.self.loop.sum.CFG` and the same | | one Box per iteration, field read |
| `m2.self.run.toy.CFG-proc-wall`, `-proc-cpu`, `-rss` | s, KiB | the selftest process |
| `m2.self.load.toy.l2.cp0off.rtl2-load`, `-load-alloc`, `-retained` | ms, bytes | load mode |
| `m2.self.load.toy.l2.cp0off.rtl2-proc-wall`, `-proc-cpu`, `-rss` | s, KiB | the load process |

CFG is `l2|l3` (code level) × `cp0off|cp0def` against the level-2
runtime (`rtl2`), plus `l3.cp0def.rtl3` against the level-3 runtime.
The trip is fixed (`H config tripdef`). In `--quick`,
`m2.self.compile.toy.l2.cp0off.rtl2*` is merged from 2 processes (to
test merge); in the full run every config is merged from 3.

The self-test also checks the failure paths. Each must give its exit
code, else `run.sh` exits 1 ("wrong-result path broken"):

| case | exit |
|---|---|
| `compile --check` with a wrong EXPECTED | 1 |
| `selftest.ss` with `M2_WRONG=1` | 1 |
| `compile` of a missing forms file | 2 |
| a script past its timeout (`m2_scheme` with SECS=1) | 2 |
| an uncaught error in a script | 2 |
| a raise inside a timed loop (`run-group`) | 1 |

The probe scripts are written to `SCRATCH/probe`. The guard firing is
not tested: it would need a write in the repo.

## Method

- **Loops** as `spikes/chez-pin/micro.ss`: 3 copies of each loop, 1
  warm-up and N counted rounds, copy-major order, `(collect)` before
  each timed run, the result checked (exit 1 if wrong), median, min
  and max over all copies and rounds. Inputs come from the env or the
  command line, so cp0 can't fold them. Full run: N = 10^8, 5 rounds;
  `--quick`: 10^6, 2 rounds.
- **Memory rows**: every time row has `-bytes` (`sstats-bytes` per
  iteration), `-gc` (GC real time per iteration) and `-gc-count`; the
  process has `-rss` (max RSS from `/usr/bin/time`).
- **Compile**: one fresh process per compile config (Chez state such
  as the heap and the symbol table carries over within a process).
  `-peak` is the Chez heap (`maximum-memory-bytes`, reset just before
  the compile, so the read forms are in it); `-rss` is the whole
  process; `-retained` is what stays live after the compile. Chez
  sizes its heap in segments, so `-retained` moves in steps (0 or
  about 2 MB on the toy): only large differences mean anything.
- **run-cp0** (Chez 10.4.1 source): the default is
  `(lambda (cp0 x) (cp0 (cp0 x)))`, cp0 and cptypes twice
  (`s/cmacros.ss` `default-run-cp0`). `off` is `(lambda (cp0 x) x)`,
  which also skips cptypes; cpletrec still runs. `once` is
  `(lambda (cp0 x) (cp0 x))`.
- **Runtime load**: `vhc-backend` loads `(vhc runtime)` with
  `environment` before its timer. `load-runtime!` also runs the code
  of every runtime library, so the expand-time `make-con-rtd` calls in
  the timed compile don't pay for the first run of `(vhc runtime
  data)`.
- **Toy**: `toy.ss` is hand-written in the shape of `--dump-scheme`
  (idioms copied from dumps of `tests/run/core`): a `%rtd` con, three
  copies of an empty counting loop and of a loop that builds a Box per
  step and reads its field, a CAF. It is not a capture: T01/T02 use
  real captures (`baseline.ss`, `regen.sh`).

## Rules

- Write only to SCRATCH. Never into `build/` (nor next to the
  sources). `run.sh` checks at the end that no file under the repo is
  newer than its start (exit 2 if so). Another process writing in the
  repo at the same time (a `make`) trips it too.
- Everything runs under `timeout`.
- `BENCH_CPU=N` pins every timed process to CPU N with `taskset`. Off
  by default.
- Compile and load only through `compile.ss` against a root from
  `runtime-obj.sh`. Never `make boot-*`, nor `bench-build`/`bench-run`/
  `bench-step0` on groups a, b, c.
- Numbers are sandbox numbers, relative only (D117).

## Known limits

- The level-3 runtime may hide bugs that level 2 would raise; the toy
  is too small to show them.
- The empty loop's timing is mostly placement noise (sub-ns effects,
  chez-pin): it proves the machinery, nothing more.
- POSIX is checked with `sh -n` and `bash --posix -n` only (no dash
  here).
- Nothing in `make ci` loads `harness.ss`: only `run.sh --quick`
  catches a broken harness.
