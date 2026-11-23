# Reference runs

The human's reference runs of the benchmark suite (spec D178 (6), (9)).
Numbers in the spec come from here. Sandbox numbers do not (D117). The
spec gives summaries (geometric means, per-group figures), never
per-module tables, and links to this dir.

## Layout

    bench/results/
      README.md              this file
      MACHINE.template.md    copy it to <date>/MACHINE.md and fill it
      <YYYY-MM-DD>/          one dir per run
        MACHINE.md           the machine and the exact commands
        a.tsv                group A, as `BENCH_OUT` names it
        b.tsv, c.tsv         the other groups, when they were run

The files are the group files that `bench-run` writes (group c:
`bench-build`), copied as they are. Don't edit them. So `BENCH_REF=bench/results/<date>` works with
`make bench-report`.

A new run gets a new dir. Never overwrite an old one. Two runs on the
same day: `<date>-2`.

## The machine

The reference machine is an AMD Ryzen AI 9 HX 370: 4 Zen 5 cores and
8 Zen 5c cores, with SMT, so 24 hardware threads.

Unpinned wall times vary by up to about 50% between runs here, because
a process can land on a Zen 5 or a Zen 5c core. So the reference run is
pinned to Zen 5 cores.

## Before the run

- Idle machine. Close the browser, the IDE, editors, other builds and
  other benchmarks. Stop heavy services if you can.
- On AC power.
- Note the load average (`uptime`) before. Wait until it is low.
- Find the Zen 5 cores with `lscpu -e`: the highest MAXMHZ. Where they
  exist, `cpuN/cpufreq/amd_pstate_prefcore_ranking` and
  `amd_pstate_highest_perf` are firmer. CPUs 0-3 are probably Zen 5,
  but that is a guess: check.
- SMT: look at the CORE column. Pick 4 CPUs with 4 distinct CORE
  values (not SMT siblings like 0 and 12): that is the build pin set.
  Pick N from it for the run, and leave N's sibling idle.
- Don't run anything else during the run. Don't run other make targets
  of the repo in parallel.

## The commands

Use a clean checkout at a known commit, with the pinned GHC.
`OUT` is outside `build/`, or under `build/bench/out/` (a toolchain
change removes the rest of `build/`).

    make bench-import GROUP=a          # NOFIB_DIR=... in a worktree
    taskset -c 0-3 make bench-build GROUP=a BENCH_JOBS=4 BENCH_OUT=OUT
    taskset -c N   make bench-run   GROUP=a BENCH_OUT=OUT
    make bench-report GROUP=a BENCH_OUT=OUT
    mkdir -p bench/results/<date>
    cp OUT/a.tsv bench/results/<date>/a.tsv

(`0-3` stands for your 4-core pin set, N is one of its CPUs.)

Rules:

- One `bench-build`. It measures the `-jN` build and the `-j1` build in
  the same round and writes one row. A second `bench-build` wipes the
  first. So the `-j1` builds run under the 4-core set too: they may move
  between those cores, all Zen 5, which is fine. To pin `-j1` to one
  core, leave `BENCH_JOBS` out: then there is no `-jN` number.
- `bench-run` is pinned to the single core N.
- Leave `BENCH_BUILD_RUNS` and `BENCH_RUNS` at their defaults (3 builds,
  5 runs after one warm-up run): the TSV has medians (D178 (6)), and
  each single sample in `BS` and `RS` rows (bench/README.md, "Output").
  `2026-11-20/a.tsv` is older: no samples, no `cpus_all` or affinity
  rows.
- Don't set `BENCH_MODE`: each program runs in its measured mode, and
  the group file is `a.tsv`.
- Use the same `BENCH_OUT` for build and run, and one `BENCH_OUT` per
  compiler or flag set (see bench/README.md, "Output").
- `bench-import` needs the nofib checkout (`NOFIB_DIR`, default
  `deps/nofib`). Note its commit in MACHINE.md.
- To compare with an older run: `make bench-report GROUP=a
  BENCH_OUT=OUT BENCH_REF=bench/results/<old-date>`.

## Group b

Same rules as above (clean checkout, idle machine, same pinning, one
`bench-build`, defaults for the repetitions), with these changes:

- `make bench-fetch GROUP=b` first (network, the only such step). It
  gets the tarballs into `BENCH_CABAL_DIR`'s cache, imports them (as
  `make bench-import GROUP=b`, offline, would: that one is needed only
  after a pull or checkout change) and builds the deps into the store.
  `YCHR_DIR` must hold the YCHR clone (for `b-monomorphic`);
  `BENCH_CABAL_DIR` defaults to `build/bench/cabal`. `BENCH_HC` should
  be named `ghc` (bench/README.md). Note the YCHR commit
  in MACHINE.md (pinned in `bench/b/b-monomorphic/upstream.tsv`; it is
  also the `upstream` field of the `b-monomorphic` `I` row).
- The deps in the store are not counted in `compile_s`: `bench-fetch`
  built them. Only the upstream packages built in place, our packages
  and the workload count.
- Pin as for group a:

      taskset -c 0-3 make bench-build GROUP=b BENCH_JOBS=4 BENCH_OUT=OUT
      taskset -c N   make bench-run   GROUP=b BENCH_OUT=OUT
      make bench-report GROUP=b BENCH_OUT=OUT
      mkdir -p bench/results/<date>
      cp OUT/b.tsv bench/results/<date>/b.tsv

- Group b runs on a Zen 5c core take 1.6 to 1.9x as long as on a Zen 5
  core (the "up to about 50%" above was unpinned group a), so pin the
  build and the run as above.
- The `host` row says `1 cpus` in b.tsv too: that is `nproc` under
  `taskset`. `cpus_all` has the machine's count, `build_affinity` and
  `run_affinity` the pin sets. MACHINE.md gives the CPU model and the
  core types.

## Group c

Compile only: build, no run. Same rules as above (clean checkout, idle
machine, same pinning, one `bench-build`), with these changes:

- Offline: the cases are in the repo (`bench/c/`). No fetch, no import.
- A cool-down: no `make ci` or other build just before; start when the
  1-min load is under 1 (`uptime`). Group c is short (a few minutes),
  so a busy moment shows in the numbers.
- Build only, with the same pin set as group a and `BENCH_JOBS=4`:

      taskset -c 0-3 make bench-build GROUP=c BENCH_JOBS=4 BENCH_OUT=OUT
      make bench-report GROUP=c BENCH_OUT=OUT
      mkdir -p bench/results/<date>
      cp OUT/c.tsv bench/results/<date>/c.tsv

- No `bench-run`: it says "compile only, nothing to run".
- `BENCH_BUILD_RUNS` stays at its default (3).
- MACHINE.md: run pin set and `run_affinity` are `-` (no run).
- The report (S, flag `small`) is information only: group c never counts
  (spec D186). The `host` row says `4 cpus` (`nproc` under the pin set);
  `cpus_all` has the machine's count.

## After the run

- Look at the report. A failed program has no rows: find out why before
  you commit the run.
- A program with `run_s` over 10 s is out of group A's range: it gets a
  reserve swap ("Reserve" in bench/nofib/README.md) or a scaled arg, as a commit
  after the hand-off. The run is still committed as it is.
- The `host` `I` row says `$(nproc) cpus` as the pinned process sees
  it (1 for `bench-run` on one core), not the machine's count. That is
  `cpus_all`. Check that `build_affinity` is the build pin set and
  `run_affinity` is N. MACHINE.md has the CPU model and core types.
- Note the load average (`uptime`) after.
- Copy the template to `bench/results/<date>/MACHINE.md` and fill every
  field. Write `unknown` if you can't find a value (a missing sysfs
  file is `unknown`). Don't leave blanks.
- Commit the dir.

## See also

bench/README.md (the runner, "Output", "Report", "Group A", "Group B",
"Group C"), bench/nofib/README.md (the import), bench/b/README.md
(group b) and bench/c/README.md (group c).
