# Benchmark suite

The suite of spec §2.4: what VHC is measured on against `ghc -O1`
(§1.1, D117, D178). Not in `make ci`: runs are long and their numbers
need an idle machine.

Status: layout and targets only. The runner comes in P/S01.T02 and
T03, the report in T04, groups A, B, C in S02 to S04, step 0 in S05.
Until then the verbs say "not implemented yet". A group with no
programs is fine: it says "no programs".

## Layout

    bench/
      README.md      this file
      <group>/       a, b, c (spec §2.4), or smoke (the runner's own test)
        <prog>/      one program
      results/       the human's reference runs (TSV), committed

A program dir `bench/<group>/<prog>/` holds:

| File | What |
|---|---|
| `Main.hs` (or `Main.lhs`) and the other sources | a `ghc --make` program |
| `cabal.project`, `cabal.project.freeze` | instead: a cabal project (group B) |
| `hc-opts` | optional: more compiler flags, split on white space |
| `args` | one line per mode: the mode (`norm` or `slow`), then the program's arguments, split on white space |
| `stdin` | optional: the program's standard input |
| `expected/stdout` | the output of GHC's build (bytes) |
| `expected/exit` | its exit code, a number on one line |
| `expected/stderr` | optional: without it, stderr must be empty |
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
| `bench-build` | builds each program from clean, times the build |
| `bench-run` | runs each program, checks its output, prints a TSV row |
| `bench-record` | runs each program once and writes its `expected/` |
| `bench-step0` | builds with `-ddump-timings` and sums GHC's phases (§2.2) |
| `bench-report` | tables, ratios and geometric means from the TSV files |

Each is `sh tools/bench-suite.sh VERB GROUP [PROG...]`, VERB the
target without `bench-`. `sh tools/bench-suite.sh list GROUP` prints
the programs. `GROUP` is needed. `PROGS` defaults to the whole group,
in name order; a name not in the group, or given twice, is an error. A group with no
programs (`GROUP=none`: there is no `bench/none`) says "no programs"
and exits 0. Exit 0: all ok; 1: a program failed (build error, wrong
output, timeout); 2: usage or setup error.

| Variable | Default | What |
|---|---|---|
| `GROUP` | none | the group |
| `PROGS` | all | programs of the group |
| `BENCH_HC` | `$(GHC)` | the compiler |
| `BENCH_HC_OPTS` | `-O1` | its flags (the target is `-O1`) |
| `BENCH_BUILD_RUNS` | 3 | timed builds per program; the median counts |
| `BENCH_RUNS` | 5 | timed runs per program, after one warm-up run; the median counts |
| `BENCH_MODE` | `norm` | which `args` line: `norm` or `slow` |
| `BENCH_TIMEOUT` | 900 | seconds, cap on each build or run of one program |
| `BENCH_OUT` | `build/bench/out` | TSV files and logs |
| `BENCH_CABAL_DIR` | `$(CURDIR)/build/bench/cabal` | cabal's dir for group B (store, tarballs) |
| `BENCH_RUN_PREFIX` | empty | a command put before each run of a program (another compiler's executable, M5) |
| `BENCH_TIMINGS` | empty | `1`: build with `-ddump-timings` (step 0) |
| `BENCH_REF` | empty | a reference TSV for `bench-report`'s ratios |
| `BENCH_OFFLINE` | empty | `1`: `bench-fetch` refuses to run (set for agents) |

## Where files go

Nothing is written under `bench/`, except `expected/` by
`make bench-record`. A build goes to `build/bench/<group>/<prog>/`,
removed before each build. TSV files and logs go to `BENCH_OUT`.
cabal never reads or writes `~/.cabal`: it gets `BENCH_CABAL_DIR` and
no `CABAL_CONFIG`, as `make plugin` does. `make clean` removes all of
`build/`, and so does a toolchain change (except `build/boot`). Set
`BENCH_CABAL_DIR` outside `build/` to keep the fetched tarballs.

## What is measured

As spec §1.1 says:

- build: wall time of the whole build command, `-j1`, from clean, link
  included, with `/usr/bin/time`; dependencies prebuilt and not counted;
- run: wall time of the process minus the runtime's `INIT` time
  (`+RTS -s`), up to 0.5 s; max RSS; programs are linked with
  `-rtsopts`;
- output: stdout bytes and exit code against `expected/`.

Sandbox numbers are for before/after only (D117). Numbers in the spec
come from the human's runs on the reference machine, in
`bench/results/`.

## Adding a program

1. Make `bench/<group>/<prog>/` with the sources and `SOURCE`.
2. Write `args`, and `stdin` if it reads input.
3. `make bench-build GROUP=<group> PROGS=<prog>`.
4. `make bench-record GROUP=<group> PROGS=<prog>`, and check
   `expected/` by hand (for nofib: against its `.stdout` file).
5. `make bench-run GROUP=<group> PROGS=<prog>` prints `ok`.

## Other benchmarks

`make bench-check` (the Scheme-checker against Chez, H5) and
`make bench-core` (the Core reader and printer) are older
micro-benchmarks. They share the `bench-` prefix, `BENCH_RUNS` and
`BENCH_TIMEOUT` (for `bench-check` a cap on the whole run), not this
layout. `bench-check` writes `build/bench/obj`.
