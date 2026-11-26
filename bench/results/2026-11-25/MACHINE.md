# Machine for the run of 2026-11-25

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
- Chez, if used (`scheme --version`, and the pin): 10.4.1
- cabal, if used (`cabal --version`): 3.16.1.0
- nofib commit (`git -C deps/nofib rev-parse HEAD`): d4750745a96ee293612cef0fedd8ed2c9ae8d1a0
- YCHR commit, group b (the `upstream` field of the `b-monomorphic` `I` row): 7670ffa28ecbb7c9c16e6d8edd84c260fb219200
- VHC git commit (`git rev-parse HEAD`); it must match the `git` `I`
  row (`git describe --dirty`): 3479ab1eca29eac700fd200549c73e35cd3986d3
- Repetitions: `BENCH_BUILD_RUNS` and `BENCH_RUNS` (defaults: 3 and 5,
  plus one warm-up run; medians): the defaults, 3 builds and 5 runs

## Conditions

- What else ran during the run (apps, services, other builds): unknown
- Load average before (`uptime`): unknown
- Load average after (`uptime`): unknown
- Start time and end time (when the result rows were written; the
  builds started earlier):
  - c: 20:09 - 20:10 2026-11-25 UTC
  - b: 05:45 - 05:47 2026-11-26 UTC (build and run)
  - step 0 (a, b, c): 06:35 - 07:34 2026-11-26 UTC

## Pinning

- Build pin set (`taskset -c ...`) and `BENCH_JOBS`: 0-3 BENCH_JOBS=4
- Run pin set (N), and which CPU is its idle SMT sibling: 0, 12
- The `build_affinity` and `run_affinity` `I` rows match the pin sets: yes
- How you chose the cores (`lscpu -e`: MAXMHZ and CORE, short):
  CPUs 0-3 and 12-15 have the highest MAXMHZ (5157.8950); 12 is CPU 0's SMT sibling (same CORE)

## Commands

The exact command lines, as typed (with `NOFIB_DIR`, `BENCH_OUT` and
any other variable):

    taskset -c 0-3 make bench-build GROUP=c BENCH_JOBS=4 BENCH_OUT=OUT
    make bench-report GROUP=c BENCH_OUT=OUT
    cp OUT/c.tsv bench/results/2026-11-25/c.tsv

    taskset -c 0-3 make bench-build GROUP=b BENCH_JOBS=4 BENCH_OUT=OUT
    taskset -c 0   make bench-run   GROUP=b BENCH_OUT=OUT
    make bench-report GROUP=b BENCH_OUT=OUT
    mkdir -p bench/results/2026-11-25
    cp OUT/b.tsv bench/results/2026-11-25/b.tsv

    make bench-import GROUP=a
    taskset -c 0-3 make bench-step0 GROUP=a BENCH_OUT=OUT > OUT/step0-a.md
    taskset -c 0-3 make bench-step0 GROUP=b BENCH_OUT=OUT > OUT/step0-b.md
    taskset -c 0-3 make bench-step0 GROUP=c BENCH_OUT=OUT > OUT/step0-c.md
    mkdir -p bench/results/2026-11-25/step0
    cp -r OUT/step0/a OUT/step0/b OUT/step0/c bench/results/2026-11-25/step0/
    cp OUT/step0/*.phases.tsv OUT/step0-?.md bench/results/2026-11-25/step0/

## Notes

- The dir is named after the start day (c ran on 2026-11-25, the rest
  on 2026-11-26).
- Load wasn't noted. The build rounds are close (b-generic-aeson:
  194.56, 194.83, 194.56 s), so the machine looks quiet.
- Step 0: stderr said `step0 ok` for each program, no warnings.
