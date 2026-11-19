# Benchmark suite

The suite of spec §2.4: what VHC is measured on against `ghc -O1`
(§1.1, D117, D178). Not in `make ci`: runs are long and their numbers
need an idle machine.

Status: `build`, `run` and `record` work for `ghc --make` programs
(P/S01.T02). cabal projects come in T03, the report in T04, groups
A, B, C in S02 to S04, step 0 in S05. Until then `fetch`, `step0`
and `report` say "not implemented yet". A group with no programs is
fine: it says "no programs".

## Layout

    bench/
      README.md      this file
      <group>/       a, b, c (spec §2.4), or smoke (the runner's own test)
        <prog>/      one program
      results/       the human's reference runs (TSV), committed

A program dir `bench/<group>/<prog>/` holds:

| File | What |
|---|---|
| `Main.hs` (or `Main.lhs`, not both) and the other sources | a `ghc --make` program, built and run in its own dir; it must not write files |
| `cabal.project`, `cabal.project.freeze` | instead: a cabal project (group B) |
| `hc-opts` | optional: more compiler flags, split on white space |
| `args` | one line per mode: the mode (`norm` or `slow`), then the program's arguments, split on white space. The first line is the measured mode |
| `stdin` | optional: the program's standard input |
| `expected/<mode>/stdout` | the output of GHC's build in that mode (bytes) |
| `expected/<mode>/exit` | its exit code, a number on one line |
| `expected/<mode>/stderr` | optional: without it, stderr must be empty |
| `SOURCE` | where it comes from: origin, commit or version, licence, what we changed |

Every subdir of a group is a program and must have `SOURCE`. Group C
programs are only compiled: no `args`, no `expected/` (S04 adds the
details). Group and program names use `a-z`, `0-9`, `-` and `_`, and do not start
with `-`. Dot-dirs and plain files in a group are skipped.
`out`, `cabal`, `obj` and `results` are not group names.

## Targets

    make bench-build GROUP=a
    make bench-run GROUP=a PROGS="anna infer"

| Target | What |
|---|---|
| `bench-fetch` | downloads group B's dependencies. Network: the coordinator runs it, never an agent |
| `bench-build` | removes the program's TSV files, builds it from clean `BENCH_BUILD_RUNS` times, prints a `B` row |
| `bench-run` | runs each built program, checks every run's output, prints an `R` row and `ok` |
| `bench-record` | runs each built program once and writes its `expected/<mode>/`. Only GHC's build: it refuses if `BENCH_RUN_PREFIX` is set or `BENCH_HC` is not `GHC`. It warns if the exit code is not 0 |
| `bench-step0` | builds with `-ddump-timings` and sums GHC's phases (§2.2) |
| `bench-report` | tables, ratios and geometric means from the TSV files |

Each is `sh tools/bench-suite.sh VERB GROUP [PROG...]`, VERB the
target without `bench-`. `sh tools/bench-suite.sh list GROUP` prints
the programs. `GROUP` is needed. `PROGS` defaults to the whole group,
in name order; a name not in the group, or given twice, is an error. A group with no
programs (`GROUP=none`: there is no `bench/none`) says "no programs"
and exits 0. Exit 0: all ok; 1: a program failed (build error, wrong
output, timeout); 2: usage or setup error.

`bench-run` and `bench-record` need a `bench-build` first, with the
same `BENCH_HC` (else `bench-run` fails, and first removes that
program's TSV file). A program that fails (build error, wrong output,
timeout) says why on stderr; the other programs still go, and the
exit is 1.

| Variable | Default | What |
|---|---|---|
| `GROUP` | none | the group |
| `PROGS` | all | programs of the group |
| `BENCH_HC` | `$(GHC)` | the compiler. A relative path with a `/` is from the repo root |
| `BENCH_HC_OPTS` | `-O1` | its flags (the target is `-O1`) |
| `BENCH_BUILD_RUNS` | 3 | timed builds per program; the median counts |
| `BENCH_RUNS` | 5 | timed runs per program, after one warm-up run; the median counts |
| `BENCH_MODE` | empty | which `args` line: empty for each program's measured mode, or `norm` or `slow` for all |
| `BENCH_TIMEOUT` | 900 | seconds, cap on each build or run of one program |
| `BENCH_OUT` | `build/bench/out` | TSV files (see "Output") |
| `BENCH_CABAL_DIR` | `$(CURDIR)/build/bench/cabal` | cabal's dir for group B (store, tarballs) |
| `BENCH_RUN_PREFIX` | empty | words put before the executable in each run, not in builds, split on white space (another compiler's launcher, M5) |
| `BENCH_TIMINGS` | empty | `1`: build with `-ddump-timings` (step 0) |
| `BENCH_REF` | empty | a reference TSV for `bench-report`'s ratios |
| `BENCH_OFFLINE` | empty | `1`: `bench-fetch` refuses to run (set for agents) |

## Where files go

Nothing is written under `bench/`, except `expected/` by
`make bench-record`. A build goes to `build/bench/<group>/<prog>/`
(the executable `<prog>`, `obj/`, `build.log`, `build.tsv`, and
`run/` with the last run's stdout, stderr and `+RTS -s` file); it is
removed before each build. TSV files go to `BENCH_OUT`. cabal never
reads or writes `~/.cabal`: it gets `BENCH_CABAL_DIR` and no
`CABAL_CONFIG`, as `make plugin` does. `make clean` removes all of
`build/`, and so does a toolchain change (except `build/boot`). Set
`BENCH_CABAL_DIR` and `BENCH_OUT` outside `build/` to keep them.

## How a program is built and run

    $BENCH_HC -package-env - $BENCH_HC_OPTS -j1 -rtsopts <hc-opts> \
      --make Main.hs -outputdir <build>/obj -o <build>/<prog>
    $BENCH_RUN_PREFIX <build>/<prog> +RTS -s<build>/run/stats -RTS <args> < stdin

`<build>` is `build/bench/<group>/<prog>`, as an absolute path. Both
commands run in the program's dir, as
`/usr/bin/time -f '%e %U %S %M' timeout -k 10 $BENCH_TIMEOUT <command>`
(time outside, so the timeout's KILL reaches a program that ignores
TERM), with `LC_ALL=C.UTF-8` and
without `GHCRTS`. The user's locale and RTS flags change neither the
output nor the times. Without a `stdin` file the input is
`/dev/null`. The mode is `BENCH_MODE`, or if empty the program's
measured mode. Each run is one warm-up, not counted, then
`BENCH_RUNS` runs. Every run is checked, the warm-up too. A run
passes if:

- its stdout bytes equal `expected/<mode>/stdout`;
- its exit code equals `expected/<mode>/exit`;
- its stderr is empty, or equals `expected/<mode>/stderr`.

Otherwise the runner prints a unified diff (its first 100 lines) or
the two exit codes, and the program fails.

## Output

TSV rows, tab separated, the tag first:

| Tag | Columns |
|---|---|
| `B` | `group prog compile_s compile_cpu_s compile_rss_kb` |
| `R` | `group prog mode compile_s run_s init_s run_minus_init_s rss_kb` |
| `I` | `group prog key value`: `hc`, `hc_version`, `hc_opts`, `prog_hc_opts`, `rts_way`, `build_runs`, `runs`, `mode`, `args`, `run_prefix`, `date`, `git`, `host` |

All values are medians:

- `compile_s`: build wall time, over the builds;
- `compile_cpu_s`: build user plus system time;
- `run_s`: wall time of a run, over the counted runs;
- `init_s`: the `INIT` elapsed time of `+RTS -s`;
- `run_minus_init_s`: per run, wall minus INIT, with at most 0.5 s
  taken off (spec §1.1), never below 0;
- `rss_kb`: max RSS from `/usr/bin/time` (not GHC's "maximum
  residency").

`rts_way` is the executable's "RTS way" from `+RTS --info` (`rts_v`:
the plain non-threaded runtime), or `unknown`. Wall times have
`/usr/bin/time`'s 0.01 s resolution. `bench-build` prints the `B`
row, `bench-run` the `R` row. `bench-run` writes:

- `$BENCH_OUT/<group>/<prog>.<mode>.tsv`: the `I`, `B` and `R` rows
  of the program's last good run in that mode. A failed run, and any
  build, removes it;
- a group file: those files for every program of the group, in name
  order. So a failed program has no rows there. With `BENCH_MODE`
  empty it is `$BENCH_OUT/<group>.tsv`, with each program's measured
  mode: the report reads this one. With `BENCH_MODE` set it is
  `$BENCH_OUT/<group>.<mode>.tsv`.

`bench-build` and `bench-run` also rebuild the group files that are
already there. A group file takes only the program files of the
current `BENCH_HC` and `BENCH_HC_OPTS`, and names the others on
stderr. So use one `BENCH_OUT` per compiler or flag set.

A reference run copies the group file to `bench/results/`. A report
over several groups reads several files; the group column tells them
apart.

## What is measured

As spec §1.1 says:

- build: wall time of the whole build command, `-j1`, from clean, link
  included, with `/usr/bin/time`; dependencies prebuilt and not counted;
- run: wall time of the process minus the runtime's `INIT` time
  (`+RTS -s`), up to 0.5 s; max RSS; programs are linked with
  `-rtsopts`;
- output: stdout bytes and exit code against `expected/<mode>/`.

Sandbox numbers are for before/after only (D117). Numbers in the spec
come from the human's runs on the reference machine, in
`bench/results/`.

## Adding a program

1. Make `bench/<group>/<prog>/` with the sources and `SOURCE`.
2. Write `args`, and `stdin` if it reads input.
3. `make bench-build GROUP=<group> PROGS=<prog>`.
4. `make bench-record GROUP=<group> PROGS=<prog>` (with GHC's build:
   `BENCH_HC` is `GHC` and `BENCH_RUN_PREFIX` is empty), then with
   `BENCH_MODE=<mode>` for each other mode in `args`. Check
   `expected/<mode>/` by hand (for nofib: against its `.stdout` file).
5. `make bench-run GROUP=<group> PROGS=<prog>` prints an `R` row and `ok`.

## Other benchmarks

`make bench-check` (the Scheme-checker against Chez, H5) and
`make bench-core` (the Core reader and printer) are older
micro-benchmarks. They share the `bench-` prefix, `BENCH_RUNS` and
`BENCH_TIMEOUT` (for `bench-check` a cap on the whole run), not this
layout. `bench-check` writes `build/bench/obj`.
