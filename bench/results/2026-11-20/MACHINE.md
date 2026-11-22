# Machine for the run of 2026-11-20

Copy this file to `bench/results/<date>/MACHINE.md`. Fill every field.
Write `unknown` if you can't find a value (a missing file is `unknown`).

## Machine

- CPU model: AMD Ryzen AI 9 HX 370
- Cores and threads: 4 Zen 5 + 8 Zen 5c, SMT, 24 threads
- Max MHz of the pinned cores (`lscpu -e`): 5157.8950
- RAM: 64G
- OS: Fedora Linux 43 (Workstation Edition)
- Kernel (`uname -r`): 7.2.13-100.fc43.x86_64
- Frequency driver (`cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_driver`)
  and amd_pstate mode (`cat /sys/devices/system/cpu/amd_pstate/status`): amd-pstate-epp active
- For each pinned CPU N, from `/sys/devices/system/cpu/cpuN/cpufreq/`
  (they are per policy): `scaling_governor`,
  `energy_performance_preference` (active mode only), `boost`:
  0 powersave balance_performance 1
  1 powersave balance_performance 1
  2 powersave balance_performance 1
  3 powersave balance_performance 1
- Fallback for boost: `cpupower frequency-info` ("boost state support"): not needed
- Power profile (`powerprofilesctl get`, on Fedora it sets EPP): balanced
- AC power: yes

## Software

- GHC: the `hc`, `hc_version` and `hc_opts` of the `I` rows of a.tsv
  (or the value of `BENCH_HC`; it may not be the `ghc` on PATH): /home/lorenzo/.ghcup/bin/ghc, 9.14.1, -O1
- Chez, if used (`scheme --version`, and the pin): not used
- cabal, if used (`cabal --version`): not used
- nofib commit (`git -C deps/nofib rev-parse HEAD`): d4750745a96ee293612cef0fedd8ed2c9ae8d1a0
- VHC git commit (`git rev-parse HEAD`); it must match the `git` `I`
  row (`git describe --dirty`): ffe53e4dc697bf5da34cc6062083cdc9929d750e
- Repetitions: `BENCH_BUILD_RUNS` and `BENCH_RUNS` (defaults: 3 and 5,
  plus one warm-up run; medians): the defaults, 3 builds and 5 runs

## Conditions

- What else ran during the run (apps, services, other builds): unknown
- Load average before (`uptime`): unknown
- Load average after (`uptime`): unknown
- Start time and end time: 15:21 - 15:29 2026-11-20 UTC (when the result rows were written; the build started earlier)

## Pinning

- Build pin set (`taskset -c ...`) and `BENCH_JOBS`: 0-3 BENCH_JOBS=4
- Run pin set (N), and which CPU is its idle SMT sibling: 0, 12
- How you chose the cores (`lscpu -e`: MAXMHZ and CORE, short):
  CPUs 0-3 and 12-15 have the highest MAXMHZ (5157.8950); 12 is CPU 0's SMT sibling (same CORE)

## Commands

The exact command lines, as typed (with `NOFIB_DIR`, `BENCH_OUT` and
any other variable):

    make bench-import GROUP=a
    taskset -c 0-3 make bench-build GROUP=a BENCH_JOBS=4 BENCH_OUT=OUT
    taskset -c 0 make bench-run GROUP=a BENCH_OUT=OUT
    make bench-report GROUP=a BENCH_OUT=OUT

## Notes

None
