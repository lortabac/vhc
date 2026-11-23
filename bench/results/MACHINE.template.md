# Machine for the run of <YYYY-MM-DD>

Copy this file to `bench/results/<date>/MACHINE.md`. Fill every field.
Write `unknown` if you can't find a value (a missing file is `unknown`).

## Machine

- CPU model: (e.g. AMD Ryzen AI 9 HX 370)
- Cores and threads: (4 Zen 5 + 8 Zen 5c, SMT, 24 threads). The
  `host` `I` row of a.tsv shows the pin set's count, not this one;
  the `cpus_all` row must match the threads
- Max MHz of the pinned cores (`lscpu -e`):
- RAM:
- OS:
- Kernel (`uname -r`):
- Frequency driver (`cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver`)
  and amd_pstate mode (`cat /sys/devices/system/cpu/amd_pstate/status`):
- For each pinned CPU N, from `/sys/devices/system/cpu/cpuN/cpufreq/`
  (they are per policy): `scaling_governor`,
  `energy_performance_preference` (active mode only), `boost`:
- Fallback for boost: `cpupower frequency-info` ("boost state support"):
- Power profile (`powerprofilesctl get`, on Fedora it sets EPP):
- AC power: yes / no

## Software

- GHC: the `hc`, `hc_version` and `hc_opts` of the `I` rows of a.tsv
  (or the value of `BENCH_HC`; it may not be the `ghc` on PATH):
- Chez, if used (`scheme --version`, and the pin):
- cabal, if used (`cabal --version`):
- nofib commit (`git -C deps/nofib rev-parse HEAD`):
- YCHR commit, group b (the `upstream` field of the `b-monomorphic` `I` row):
- VHC git commit (`git rev-parse HEAD`); it must match the `git` `I`
  row (`git describe --dirty`):
- Repetitions: `BENCH_BUILD_RUNS` and `BENCH_RUNS` (defaults: 3 and 5,
  plus one warm-up run; medians):

## Conditions

- What else ran during the run (apps, services, other builds):
- Load average before (`uptime`):
- Load average after (`uptime`):
- Start time and end time:

## Pinning

- Build pin set (`taskset -c ...`) and `BENCH_JOBS`:
- Run pin set (N), and which CPU is its idle SMT sibling:
- The `build_affinity` and `run_affinity` `I` rows match the pin sets: yes / no
- How you chose the cores (`lscpu -e`: MAXMHZ and CORE, short):

## Commands

The exact command lines, as typed (with `NOFIB_DIR`, `BENCH_OUT` and
any other variable):

    make bench-import GROUP=a NOFIB_DIR=...
    taskset -c ... make bench-build GROUP=a BENCH_JOBS=... BENCH_OUT=...
    taskset -c N make bench-run GROUP=a BENCH_OUT=...
    make bench-report GROUP=a BENCH_OUT=...
    (group c: only `taskset -c ... make bench-build GROUP=c BENCH_JOBS=...
    BENCH_OUT=...` and the report; no bench-run)

## Notes

Anything odd: failed programs, a noisy moment, a changed setting.
