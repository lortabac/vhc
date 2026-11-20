# Benchmark suite

The suite of spec §2.4: what VHC is measured on against `ghc -O1`
(§1.1, D117, D178). Not in `make ci`: runs are long and their numbers
need an idle machine.

Status: `build`, `run`, `record` and `fetch` work for `ghc --make`
programs (P/S01.T02) and cabal projects (T03), and `report` works
(T04). Groups A, B, C come in S02 to S04, step 0 in S05. Until then
`step0` says "not implemented yet" and `BENCH_TIMINGS=1` is refused.
A group with no programs is fine: it says "no programs".

## Layout

    bench/
      README.md      this file
      <group>/       a, b, c (spec §2.4), or smoke (the runner's own test)
        <prog>/      one program
      results/       the human's reference runs (TSV) and MACHINE.md, committed

A program dir `bench/<group>/<prog>/` holds:

| File | What |
|---|---|
| `Main.hs` (or `Main.lhs`, not both) and the other sources | a `ghc --make` program, built and run in its own dir; it must not write files |
| `cabal.project`, its packages, `cabal.project.freeze` | instead: a cabal project (group B). Its workload is the executable named `<prog>`. No `hc-opts`: flags go in `cabal.project` |
| `hc-opts` | optional: more compiler flags, split on white space |
| `args` | one line per mode: the mode (`norm` or `slow`), then the program's arguments, split on white space. The first line is the measured mode |
| `stdin` | optional: the program's standard input |
| `stdin.<mode>` | optional: the standard input in that mode, instead of `stdin` |
| `expected/<mode>/stdout` | the output of GHC's build in that mode (bytes) |
| `expected/<mode>/exit` | its exit code, a number on one line |
| `expected/<mode>/stderr` | optional: without it, stderr must be empty |
| `SOURCE` | where it comes from: origin, commit or version, licence, what we changed |

Every subdir of a group is a program and must have `SOURCE`. Group C
programs are only compiled: no `args`, no `expected/`. S04 adds the
details, and a build-only group file for them: until then `report` has
no group c rows. Group and program names use `a-z`, `0-9`, `-` and
`_`, and do not start with `-`. Dot-dirs and plain files in a group are skipped.
`out`, `cabal`, `obj` and `results` are not group names; `dist`, `obj`
and `run` are not program names.

## Targets

    make bench-build GROUP=a
    make bench-run GROUP=a PROGS="anna infer"

| Target | What |
|---|---|
| `bench-fetch` | for each cabal project whose deps step fails offline: `cabal update`, then its dependencies into the store (see "How a program is built and run"). The only step that uses the network: the coordinator runs it, never an agent. It refuses with `BENCH_OFFLINE=1`. A `ghc --make` program has nothing to fetch |
| `bench-build` | removes the program's TSV files, builds it from clean `BENCH_BUILD_RUNS` times, prints a `B` row |
| `bench-run` | runs each built program, checks every run's output, prints an `R` row and `ok` |
| `bench-record` | runs each built program once and writes its `expected/<mode>/`. Only GHC's build: it refuses if `BENCH_RUN_PREFIX` is set or `BENCH_HC` is not `GHC`. It warns if the exit code is not 0 |
| `bench-step0` | S05, not implemented yet: builds with `-ddump-timings` and sums GHC's phases (§2.2) |
| `bench-report` | Markdown tables, and with `BENCH_REF` ratios and geometric means, from the group files (see "Report"). `GROUP=all` reports every group file there is (the other targets refuse `all`). It reads no program dir: a group file is enough |

Each is `sh tools/bench-suite.sh VERB GROUP [PROG...]`, VERB the
target without `bench-`. `sh tools/bench-suite.sh list GROUP` prints
the programs. `GROUP` is needed. `PROGS` defaults to the whole group,
in name order; a name not in the group, or given twice, is an error. A group with no
programs (`GROUP=none`: there is no `bench/none`) says "no programs"
and exits 0. Exit 0: all ok; 1: a program failed (build error, wrong
output, timeout); 2: usage or setup error.

`bench-run` and `bench-record` need a `bench-build` first, with the
same `BENCH_HC`, `BENCH_HC_OPTS` and GHC version (`hc_version`), else
they fail (`bench-run` first removes that program's TSV file). A
program that fails (build error, wrong output, timeout) says why on
stderr; the other programs still go, and the exit is 1.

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
| `BENCH_JOBS` | empty | N: each build also runs with `-jN` (`compile_jn_s`); empty: not measured (`-`). The reference run sets it to the number of cores (§1.1) |
| `BENCH_FETCH_TIMEOUT` | 3600 | seconds, cap on each step of `bench-fetch`, and on the deps step of `bench-build` |
| `CABAL` | `cabal` | cabal-install, for cabal projects |
| `GHC` | `ghc` | GHC's build: the default `BENCH_HC`, and the only compiler `bench-record` takes |
| `TIMEOUT` | `timeout -k 10` | make's timeout command; the runner gets it as `BENCH_TIMEOUT_CMD` |
| `BENCH_CABAL_DIR` | `$(CURDIR)/build/bench/cabal` | cabal's dir for every cabal project (config, index, tarballs, store). A worktree can share the main checkout's: `BENCH_CABAL_DIR=/abs/path/of/main/build/bench/cabal`. Only the coordinator shares it: builds write logs and locks there |
| `BENCH_RUN_PREFIX` | empty | words put before the executable in each run, not in builds, split on white space (another compiler's launcher, M5) |
| `BENCH_TIMINGS` | empty | S05, not implemented yet (any value is refused): `1` will build with `-ddump-timings` (step 0) |
| `BENCH_REF` | empty | a dir with reference group files of the same names (a copy of `BENCH_OUT`, or `bench/results/<date>/`), for `bench-report`'s ratios |
| `BENCH_OFFLINE` | empty | `1`: `bench-fetch` refuses to run (set it for agents). Any other value is an error |

## Where files go

Nothing is written under `bench/`, except `expected/` by
`make bench-record`. A build goes to `build/bench/<group>/<prog>/`:
the executable `<prog>`, `build.log`, `build.time` (the last timed
step's `/usr/bin/time` output), `build.tsv`, `run/` with the last
run's stdout, stderr, `+RTS -s` file and `time`, and `obj/` (`ghc --make`) or
`dist/` (cabal's `--builddir`), `noop.log` and `list-bin.out` and
`list-bin.log` (cabal). A failed step leaves its log: `deps.log`,
`plan.log` or `build-jn.log`. It is removed before each build. TSV
files go to `BENCH_OUT`. cabal never reads or writes `~/.cabal` or the
caller's `CABAL_DIR`: the runner sets `CABAL_DIR=$BENCH_CABAL_DIR` and
unsets `CABAL_CONFIG`, as `make plugin` does. `make clean` removes all
of `build/`. A toolchain change removes `build/` except `build/boot`,
`build/bench/cabal` and `build/bench/out` (only those names: a
`BENCH_CABAL_DIR` or `BENCH_OUT` elsewhere under `build/` goes). Set
them outside `build/` to keep them across `make clean`.

## How a program is built and run

    $BENCH_HC -package-env - $BENCH_HC_OPTS -j1 -rtsopts <hc-opts> \
      --make Main.hs -outputdir <build>/obj -o <build>/<prog>
    $BENCH_RUN_PREFIX <build>/<prog> +RTS -s<build>/run/stats -RTS <args> < stdin

`<build>` is `build/bench/<group>/<prog>`, as an absolute path. Both
commands run in the program's dir, as
`/usr/bin/time -f '%e %U %S %M' $BENCH_TIMEOUT_CMD $BENCH_TIMEOUT <command>`
(`BENCH_TIMEOUT_CMD` is make's `TIMEOUT`, by default `timeout -k 10`;
time outside, so the timeout's KILL reaches a program that ignores
TERM), with `LC_ALL=C.UTF-8` and
without `GHCRTS`. The user's locale and RTS flags change neither the
output nor the times. The input is `stdin.<mode>` if there is one,
else `stdin`, else `/dev/null` (nofib's rule). The mode is
`BENCH_MODE`, or if empty the program's measured mode. Each run is
one warm-up, not counted, then `BENCH_RUNS` runs. Every run is
checked, the warm-up too. A run passes if:

- its stdout bytes equal `expected/<mode>/stdout`;
- its exit code equals `expected/<mode>/exit`;
- its stderr is empty, or equals `expected/<mode>/stderr`.

Otherwise the runner prints a unified diff (its first 100 lines) or
the two exit codes, and the program fails. A failed program has no
row in the group file, so the report has no S for it either (even
when its build was fine).

A cabal project (a dir with `cabal.project`) is built in its dir with

    cabal build --offline --with-compiler=$BENCH_HC --builddir=<build>/dist \
      -j1 --ghc-options=-j1 --disable-shared --disable-executable-dynamic \
      --ghc-options=-rtsopts --ghc-options="$BENCH_HC_OPTS" exe:<prog>

(`--ghc-options="$BENCH_HC_OPTS"` only when it is not empty.) These
flags reach the project's own packages only, except `--with-compiler`.
The dependencies come from the store of `BENCH_CABAL_DIR`, which a
build never removes. First, not timed, the runner runs the deps step:
the build command with `--only-dependencies`, `-j` and no
`--ghc-options=-j1`, capped by `BENCH_FETCH_TIMEOUT` (it is setup, not
a measurement). It does nothing when `bench-fetch` built them, and
fails (offline) when their tarballs are missing. A timeout says so. A
timed build that adds to the store fails. Each timed build starts with
`<build>` removed. Also timed: `cabal build --dry-run` with `<build>`
removed (`plan_s`), and the same build again with nothing to do
(`noop_s`). The executable is copied from `cabal list-bin` (same
flags) to `<build>/<prog>` and run as above.

`bench-fetch` first runs the deps step offline. If it passes, the
project is up to date and nothing is fetched. Else it runs
`cabal update` once (it downloads the whole Hackage index, into
`BENCH_CABAL_DIR`; `index-state` pins what cabal sees), then the deps
step without `--offline`. It downloads the tarballs and builds the
dependencies into the store.

The runner does not check `cabal.project.freeze` or `index-state` yet
(S03.T01).

## Output

TSV rows, tab separated, the tag first:

| Tag | Columns |
|---|---|
| `B` | `group prog compile_s compile_cpu_s compile_rss_kb noop_s plan_s compile_jn_s` |
| `R` | `group prog mode compile_s run_s init_s run_minus_init_s rss_kb` |
| `I` | `group prog key value`: `hc`, `hc_version`, `hc_opts`, `prog_hc_opts`, `shape` (`ghc` or `cabal`), `cabal` and `cabal_version` (cabal only), `rts_way`, `build_runs`, `jobs` (N or `-`), `runs`, `mode`, `args`, `run_prefix`, `date`, `git`, `host` |

All values are medians:

- `compile_s`: build wall time, over the builds;
- `compile_cpu_s`: build user plus system time;
- `run_s`: wall time of a run, over the counted runs;
- `init_s`: the `INIT` elapsed time of `+RTS -s`;
- `run_minus_init_s`: per run, wall minus INIT, with at most 0.5 s
  taken off (spec §1.1), never below 0;
- `rss_kb`: max RSS from `/usr/bin/time` (not GHC's "maximum
  residency");
- `noop_s`: a cabal project's build with nothing to do, right after a
  build (cabal's own cost, D178 (4));
- `plan_s`: a cabal project's `--dry-run` from clean (reading the
  index and solving; part of `compile_s`);
- `compile_jn_s`: build wall time with `-jN`, N the `jobs` I row
  (cabal: `-jN --ghc-options=-jN`).

`-` is "not measured" (`noop_s` and `plan_s` for `ghc --make`,
`compile_jn_s` without `BENCH_JOBS`). The report skips it.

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
  `$BENCH_OUT/<group>.<mode>.tsv`. With no program file to put in, the
  group file is removed (no empty file).

`bench-build` and `bench-run` also rebuild the group files that are
already there. A group file takes only the program files of the
current `BENCH_HC`, its version and `BENCH_HC_OPTS`, and names the others on
stderr. So use one `BENCH_OUT` per compiler or flag set.

A reference run copies the group file to `bench/results/`. The first
one makes that dir, with `MACHINE.md` (the reference machine, D178
(6)). A report
over several groups reads several files; the group column tells them
apart.

## Report

`make bench-report GROUP=a` reads `$BENCH_OUT/a.tsv` (`a.<mode>.tsv`
with `BENCH_MODE`). `GROUP=all` reads every `$BENCH_OUT/<g>.tsv` there
is, in name order. A missing file is exit 2, naming its path. A file
with no `B` or `R` row is exit 1 ("no rows in FILE"). It prints
Markdown. Per group, a table with a row per program: `compile_s`,
`noop_s`, `plan_s`, `compile_jn_s`, `run_s`, `init_s`,
`run_minus_init_s`, `rss_kb` (seconds with 3 decimals, `-` as `-`).
`noop_s` and `plan_s` are information: never added to or taken off
`compile_s`.

With `BENCH_REF=DIR` it also reads `DIR/<same file name>` and prints,
per program (matched by group, program and mode):

- `S` = ref `compile_s` / `compile_s`;
- `R` = `run_minus_init_s` / ref `run_minus_init_s`;
- a flag `R > 5` (spec §1.1: R <= 5 per program), also in group c's
  table.

Above each ratio table: each side's `hc`, `hc_version` and `hc_opts` (from
the `I` rows), with a warning if both sides have the same `hc` and
version (probably the same compiler) or different `hc_opts`.

A program on one side only is "missing". A ratio with `-` or 0 on
either side is `n/a`. Both are named in a note and left out of the
means (no log of 0, no division by 0). Then a summary (spec §1.1, D117):

- S: the geometric mean over group b only. Group a's S is "fixed costs
  (H10)", not in the target. Group c's S is information;
- R: the geometric mean of group a's and group b's geometric means (if
  only one has R ratios, it says so, and whether the other is not there
  or has no R ratios, and gives that one);
- the programs of a and b with R > 5 (group c's flags are not listed);
- the target line: S >= 2*max(R,1), R <= 5, and R <= 5 for each
  program of a and b. It says "met", or "not met" with the rules that
  failed (S, aggregate R, per-program R with the names), or "not
  evaluated" without both S and R.

Ratios have 2 decimals. The output order is stable: groups and
programs in file order, then the programs only in the ref in the ref's
order. `GROUP=all` takes only files with a group name (`[a-z0-9_-]`,
not starting with `-`): others are skipped with a warning. `PROGS` must
be empty for `report`. A bad row in a new or ref file is exit 1, naming
the file and line.

## What is measured

As spec §1.1 says:

- build: wall time of the whole build command, `-j1`, from clean, link
  included, with `/usr/bin/time`; dependencies prebuilt and not counted;
  for a cabal project, the `cabal build` of its workload executable
  with its build dir removed, the dependencies in the store, one way
  (`--disable-shared`, static executable);
- run: wall time of the process minus the runtime's `INIT` time
  (`+RTS -s`), up to 0.5 s; max RSS; programs are linked with
  `-rtsopts`;
- output: stdout bytes and exit code against `expected/<mode>/`.

Sandbox numbers are for before/after only (D117). Numbers in the spec
come from the human's runs on the reference machine, in
`bench/results/`.

## Adding a program

1. Make `bench/<group>/<prog>/` with the sources and `SOURCE`.
2. Write `args`, and `stdin` if it reads input (`stdin.<mode>` if a
   mode reads another input).
   A cabal project: `cabal.project` and its packages, the workload
   executable named `<prog>`. No `source-repository-package` (cabal
   clones it into the build dir, which each build removes; the runner
   refuses it), and no `import:` (the imported file could hold one, or
   be a URL; the runner refuses it too). A patched or unreleased dependency goes in as a
   tarball in `packages:` or a local no-index repo, never as a dir in
   `packages:` (that is built in place and counted in `compile_s`).
   The coordinator runs `make bench-fetch GROUP=<group> PROGS=<prog>`
   before step 3.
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
