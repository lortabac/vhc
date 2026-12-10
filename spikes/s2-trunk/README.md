# S2 on the trunk: group A's R (S07.T04)

The M3 part of spike S2 (spec §13, D256). The M2 part, on micro
kernels, is `spikes/s2-dispatch/` (D221). Here: the five group A
interpreters that build against `base` alone (`anna infer prolog
rewrite veritas`; `lambda` needs `transformers`, M5), built with GHC
`-O1` and with `tools/trunk-hc.sh`, run on the same machine. R per
program and its geometric mean. Measurement only: no product code.
Not part of `make build` or `make ci`.

T04a is R (this part). The profile (`trunk-root.sh`, `profile.sh` and
friends) is S07.T04b.

    timeout 3600 spikes/s2-trunk/run.sh [--quick] SCHEME R

- `SCHEME`: the Chez binary (absolute).
- `R`: an absolute dir outside the repo (and outside the main
  checkout), fresh: exit 2 if `R/ghc-out`, `R/vhc-out`, `R/ghc-build`
  or `R/vhc-build` exists. We write only there: `ghc-out/`,
  `vhc-out/` (each compiler's `BENCH_OUT`), `ghc-build/`, `vhc-build/`
  (each compiler's `BENCH_BUILD_DIR`), `stats/` (each program's last
  `+RTS -s`, `<hc>.<prog>.stats`), `out/` (make logs, the check
  files), `sandbox.tsv`, `table.md`, `report.md`.
- Env:
  - `BOOT_DIR`: the boot store (absolute, required). A worktree passes
    the main checkout's `build/boot`.
  - `TRUNK_OBJ`: the objects of `make trunk-build` (absolute; default
    `build/trunk-obj` of this checkout). Only read. Its stamps must be
    current: `make ci` rebuilds `build/obj`, so run `make trunk-build`
    after it.
  - `BENCH_CPU`: pins the runs (`taskset -c N make bench-run`).
  - `S2_BUILD_CPUS`: pins the builds (a taskset list like `0-3`;
    default: not pinned).
  - `BENCH_JOBS`: passed to `bench-build` if set.
  - `S2_PROGS`: the programs (default the five; `--quick`: `rewrite`).
- `--quick`: `rewrite` in `norm` mode, 1 build, 1 run: about 20 s.
  For agents. The full run: the five in their measured mode (`slow`),
  3 builds, 1 warm-up and 5 runs each: about 20 minutes (VHC 6 runs
  of about 16 to 77 s each, GHC about 1.5 minutes, builds about
  1.5 minutes). The coordinator runs it, in the background:

      BENCH_CPU=0 S2_BUILD_CPUS=0-3 BENCH_JOBS=4 \
        BOOT_DIR=/path/to/build/boot \
        timeout 3600 spikes/s2-trunk/run.sh SCHEME R

- stdout: nothing. The rows go to `R/sandbox.tsv` ("Rows").
- Exit 0 ok; 1 wrong result: a run failed or printed something else
  (the runner checks `expected/`), a VHC `rts_way` is not `vhc` (or a
  GHC one is), an R is `n/a`, or `rows.awk` and `bench-report`
  disagree on R; 2 anything else: bad setup, a build failure, a
  missing `build.tsv`, a timeout (of one run, the runner's
  `BENCH_TIMEOUT`, or of a whole `make` step). The
  no-new-files guard of `spikes/m2-bench/common.sh` runs on every
  exit path. A `make build` or an editor save in the repo during a
  run trips it.

## Files

| file | what |
|---|---|
| `run.sh` | the run; sources `spikes/m2-bench/common.sh` (checks, pin, H rows, the guard) |
| `rows.awk` | GHC's and VHC's group files to `RH`/`RATIO`/`GEOMEAN` rows, the table, or the check lines |
| `sandbox.tsv` | the coordinator's full run in the sandbox (see "Result") |

## What it does

1. H rows into `R/sandbox.tsv`.
2. `make bench-build GROUP=a PROGS="$S2_PROGS"` with GHC (the default
   `BENCH_HC`), then with `BENCH_HC=tools/trunk-hc.sh`. Each with
   `BENCH_OUT=R/<hc>-out`, `BENCH_BUILD_DIR=R/<hc>-build` (env: the
   runner reads it, `make` passes it through), `SCHEME`, `BOOT_DIR`,
   `TRUNK_OBJ`, `BENCH_OFFLINE=1`. Each VHC program's `I rts_way` must
   be `vhc` (a real trunk exe, T01's `--info`), and no GHC one may be
   (a GHC side that is not GHC). `run.sh` unsets `BENCH_HC`,
   `BENCH_HC_OPTS`, `BENCH_RUN_PREFIX`, `BENCH_ROOT` and
   `BENCH_TIMEOUT` first, so the caller's env can't change either
   side (the Makefile's defaults apply).
3. Program by program: `make bench-run PROGS=<prog>` with GHC, then
   with trunk-hc. After each, its last `+RTS -s` goes to `R/stats/`.
4. `rows.awk` on the two group files (`a.tsv`, or `a.norm.tsv` in
   quick mode): rows into `sandbox.tsv`, the table into `table.md`.
5. `make bench-report GROUP=a BENCH_OUT=R/vhc-out BENCH_REF=R/ghc-out`
   into `report.md`. Its R column and group a mean must equal
   `rows.awk`'s, both to 2 decimals (bench-report's rounding), else
   exit 1. Its S column means nothing here: ignored.

The bench targets have no prerequisites, so `make` builds nothing in
the repo; the runner writes only under `BENCH_OUT` and
`BENCH_BUILD_DIR`.

## Rows

`sandbox.tsv`, tab separated:

- `H key value`: `common.sh`'s rows (script, chez, date, commit,
  kernel, nproc, load-start, cpu, binary, rts-variant, quick), then
  `boot-dir`, `trunk-obj`, `progs`, `mode` (`measured` or `norm`),
  `bench-runs`, `build-runs`, `build-cpus`; `load-end` last.
- `RH hc a prog mode compile_s run_s init_s run_minus_init_s rss_kb
  runs`: each compiler's `R` row (`hc` is `ghc` or `vhc`), with the
  number of counted runs. Medians over the runs, as the runner's
  (`tools/bench-rows.awk`).
- `RATIO prog R`: VHC `run_minus_init_s` / GHC `run_minus_init_s`, 3
  decimals. If either is 0, R would be `n/a`: `rows.awk` exits 1
  instead (`bench-report` would leave it out of the mean; here it
  means something broke).
- `GEOMEAN R`: the geometric mean of the ratios.

`rows.awk` needs `LC_ALL=C` (`run.sh` sets it): with a decimal comma
locale awk misreads the numbers.

## Method

- R is `bench-report`'s: VHC `run_minus_init_s` over GHC's, both from
  the same session, machine and pin (D117: sandbox numbers are
  relative). The mean is geometric (nofib-analyse's, as
  `tools/bench-report.awk`). `rows.awk` computes it again from the
  group files and `run.sh` checks the two agree.
- INIT: the runner takes INIT off the wall time, at most 0.5 s (D100,
  `tools/bench-rows.awk`). GHC's INIT is `hs_init`, 0.000. Ours is the
  code load: 0.267 to 0.300 s in the full run (medians), under the
  runner's 0.5 s cap since vfasl objects (S07.T05b, D257), so all of
  it is taken off and R has no start-up in it. Before T05b it was
  0.62 to 0.68 s, and 0.12 to 0.18 s stayed in R (T03's numbers
  below).
- `compile_s` of trunk-hc is shown, but it is not S: it includes GHC's
  own frontend and code generation with the plugin (D251 (5)), then
  `vhc-backend` and `vhc-link`.
- Order: all builds first, then the runs program by program, GHC then
  VHC. Finer rounds (GHC run, VHC run, again) would go through the
  runner once per round, and each call pays a warm-up run (VHC's
  `slow` runs are up to about 80 s) and replaces the program's TSV
  file. So drift in the machine's load hits a whole program's runs,
  not single runs. Pin and keep the load low.
- Modes: the full run uses each program's measured mode (the first
  line of its `args`: `slow` for the five). `--quick` uses `norm`;
  its R is not the full run's (start-up and short runs weigh more).

## Result

Full run (`sandbox.tsv`; coordinator, sandbox, 2026-12-10, commit
f48b458, on the vfasl store after T05b): runs pinned to CPU 0, builds
to CPUs 0-3 with `BENCH_JOBS=4`, 3 builds, 1 warm-up and 5 runs, load
1.9 at the start and 1.7 at the end.

| prog | GHC run_s | init_s | run−init | rss_kb | VHC run_s | init_s | run−init | rss_kb | R | trunk-hc compile_s |
|---|---|---|---|---|---|---|---|---|---|---|
| anna | 3.650 | 0.000 | 3.650 | 15152 | 20.470 | 0.292 | 20.190 | 242828 | 5.53 | 7.420 |
| infer | 2.140 | 0.000 | 2.140 | 24132 | 14.710 | 0.267 | 14.431 | 227320 | 6.74 | 1.620 |
| prolog | 1.770 | 0.000 | 1.770 | 13140 | 18.900 | 0.285 | 18.633 | 199160 | 10.53 | 1.340 |
| rewrite | 3.320 | 0.000 | 3.320 | 8264 | 77.570 | 0.300 | 77.303 | 495264 | 23.28 | 1.500 |
| veritas | 1.970 | 0.000 | 1.970 | 9184 | 15.940 | 0.281 | 15.660 | 205788 | 7.95 | 6.570 |
| geometric mean | | | | | | | | | 9.38 | |

Times in s, medians of 5 runs (`slow` mode), RSS in KiB. `run−init`
is `run_minus_init_s`: the median of each run's wall minus INIT, not
`run_s` minus `init_s` of the medians (`tools/bench-rows.awk`).

R: anna 5.53, infer 6.74, prolog 10.53, rewrite 23.28, veritas 7.95;
geometric mean 9.38. `bench-report` gives the same R and mean
(`run.sh`'s cross-check passed). INIT 0.267 to 0.300 s. RSS 194 to
484 MiB against GHC's 8 to 24 MiB (rewrite the most: 484 against 8).
trunk-hc's `compile_s` is about 1.8 to 2.1 times GHC's here, but it
is not S (see "Method").

Rough, one run, before vfasl objects (T05b), from S07.T03 (sandbox,
`slow`, GHC `-O1` in the same session): anna 22.98/3.72 = 6.2, infer
16.15/2.60 = 6.2, prolog 20.00/1.80 = 11.1, rewrite 77.16/3.44 = 22.4,
veritas 17.08/1.95 = 8.8; geometric mean about 9.7. INIT 0.62 to
0.68 s (0.12 to 0.18 s of it in R). RSS about 225 to 460 MiB against
GHC's 8 to 25 MiB.

Quick run (rewrite, `norm`, 1 run, pinned to CPU 0, 2026-12-10, on
vfasl objects): GHC 0.270 s, VHC 6.790 s (INIT 0.313), R 23.99; RSS
192 MiB against 8 MiB.

No requirement on R at M3: it is M5's (R ≤ 5 per program, spec §1.1).
`bench-report` flags each R > 5; that is information here.

## Limits

- Sandbox numbers only. The human's reference run (same script,
  pinned, on the reference machine) goes into `reference.tsv` in T09.
- No finer interleaving (see "Method").
- The stats in `R/stats/` are the last counted run's only.

## Profile

S07.T04b.
