ns per op, median over the rounds (min to max); bytes per op, median.
E: x / base - 1, iqr: of that ratio, Delta: median of x - base (paired).

| Group | Config | Shape | ns | Bytes | Base | E | IQR | Delta ns | Verdict |
|---|---|---|---|---|---|---|---|---|---|
| bare | armed | call | 2.529 (2.453 to 3.705) | 0.0 | none:call | 104.21% | 8.94% | 1.288 | - |
| bare | none | call | 1.236 (1.210 to 1.580) | 0.0 | - | - | - | - | - |
| bare | armed | loop | 0.508 (0.486 to 0.684) | 0.0 | none:loop | 1.05% | 1.95% | 0.005 | - |
| bare | none | loop | 0.503 (0.479 to 0.769) | 0.0 | - | - | - | - | - |
| bare | armed | alloc | 2.103 (2.053 to 3.044) | 16.0 | none:alloc | 0.11% | 1.63% | 0.002 | - |
| bare | none | alloc | 2.102 (2.051 to 2.574) | 16.0 | - | - | - | - | - |
| callback | incall | - | 1311.995 (1283.919 to 1337.633) | 1777.5 | - | - | - | - | - |
| event | armed | call | 2.414 (2.264 to 2.560) | 0.0 | none:call | 100.30% | 13.71% | 1.223 | - |
| event | none | call | 1.219 (1.013 to 1.317) | 0.0 | - | - | - | - | - |
| event | armed | loop | 0.505 (0.484 to 0.590) | 0.0 | none:loop | 0.83% | 3.98% | 0.004 | - |
| event | expiry | loop | 0.511 (0.486 to 0.575) | 0.0 | armed:loop | 0.71% | 3.62% | 0.004 | - |
| event | none | loop | 0.501 (0.481 to 0.583) | 0.0 | - | - | - | - | - |
| event | armed | alloc | 2.093 (2.062 to 2.144) | 16.0 | none:alloc | 0.16% | 0.92% | 0.003 | - |
| event | none | alloc | 2.089 (2.058 to 2.138) | 16.0 | - | - | - | - | - |
| ffi | unsafe-1 | - | 41.681 (40.896 to 43.017) | 0.0 | - | - | - | - | - |
| ffi | unsafe-2 | - | 41.657 (40.920 to 43.013) | 0.0 | unsafe-1 | -0.03% | 0.66% | -0.013 | - |
| ffi | safe | - | 48.748 (48.053 to 49.275) | 0.0 | unsafe | 17.03% | 1.68% | 7.092 | above |
| ffi | plain+hooks | - | 47.293 (47.051 to 47.502) | 0.0 | unsafe | 13.35% | 0.80% | 5.551 | above |
| ffi | cs+hooks | - | 80.887 (79.677 to 81.630) | 16.0 | unsafe | 93.92% | 1.75% | 39.169 | above |
| ffi | abs-unsafe | - | 6.758 (6.652 to 6.882) | 0.0 | - | - | - | - | - |
| ffi | abs-old | - | 3.365 (3.324 to 3.535) | 0.0 | abs-unsafe | -50.09% | 1.00% | -3.371 | below |
| ffi | abs-vhc | - | 6.760 (6.646 to 6.973) | 0.0 | abs-unsafe | 0.15% | 2.72% | 0.010 | near |
| ffi | dyn | - | 44.584 (43.117 to 45.698) | 16.0 | dyn-unsafe | 6.08% | 1.72% | 2.555 | - |
| ffi | dyn-unsafe | - | 42.081 (41.652 to 42.697) | 0.0 | - | - | - | - | - |
| force | master-1 | A | 8.193 (7.974 to 8.892) | 32.0 | - | - | - | - | - |
| force | master-2 | A | 8.534 (7.974 to 9.219) | 32.0 | master-1:A | 3.09% | 5.04% | 0.251 | - |
| force | on | A | 8.007 (7.871 to 8.489) | 32.0 | master-1:A | -2.43% | 2.71% | -0.198 | near |
| force | claim | A | 5.478 (5.376 to 6.248) | 32.0 | master-1:A | -33.13% | 2.38% | -2.708 | below |
| force | master-1 | B | 8.581 (8.405 to 9.025) | 32.0 | - | - | - | - | - |
| force | master-2 | B | 8.614 (8.357 to 9.161) | 32.0 | master-1:B | 0.25% | 2.22% | 0.022 | - |
| force | whnf | B | 8.323 (8.194 to 8.582) | 32.0 | master-1:B | -2.98% | 1.79% | -0.255 | below |
| force | on | B | 8.646 (8.462 to 9.236) | 32.0 | master-1:B | 0.95% | 2.51% | 0.080 | near |
| force | claim | B | 6.089 (5.985 to 6.499) | 32.0 | master-1:B | -29.04% | 1.38% | -2.485 | below |
| mask | shipped | mask | 19.937 (18.235 to 20.299) | 80.0 | shipped:base | 1084.41% | 27.58% | 18.261 | - |
| mask | shipped | bracket | 60.303 (58.081 to 61.042) | 336.1 | shipped:base | 3483.75% | 19.35% | 58.606 | - |
| mask | shipped | same | 37.141 (36.813 to 38.432) | 160.0 | shipped:base | 2111.47% | 17.85% | 35.462 | - |
| mask | shipped | handler | 48.000 (47.712 to 48.542) | 289.2 | shipped:base | 2751.98% | 16.11% | 46.321 | - |
| mask | shipped | base | 1.680 (1.671 to 1.725) | 0.0 | - | - | - | - | - |

| Export | Median | Min | Max | Unit |
|---|---|---|---|---|
| cold | 0.561 | 0.550 | 0.626 | ms |
| new-sig | 278.394 | 273.677 | 286.221 | us |
| cached | 0.616 | 0.601 | 0.666 | us |

| Q | Delta | q1 | q3 | CI lo | CI hi | Ratio | How | Verdict |
|---|---|---|---|---|---|---|---|---|
| ctrl-force-A | 0.2118 | 0.1057 | 0.4262 | 0.1617 | 0.3102 | - | paired | - |
| ctrl-force-B | 0.0019 | -0.0726 | 0.0825 | -0.0481 | 0.0481 | - | paired | - |
| q4-A | 0.2029 | 0.1357 | 0.3383 | 0.1745 | 0.2680 | 1.0253 | paired:ctrl=0.3102 | within |
| q4-B | -0.0703 | -0.1877 | -0.0062 | -0.1051 | -0.0340 | 0.9918 | paired:ctrl=0.0481 | within |
| q4 | 0.2029 | 0.1357 | 0.3383 | 0.1745 | 0.2680 | 1.0253 | paired:A | within |
| whnf-B | -0.2632 | -0.3144 | -0.2083 | -0.2959 | -0.2351 | - | paired | - |
| on-claim-A | 2.5270 | 2.5078 | 2.5518 | 2.5172 | 2.5432 | - | paired | - |
| on-claim-B | 2.5569 | 2.5249 | 2.6842 | 2.5347 | 2.5923 | - | paired | - |
| abs-A | 8.1930 | 8.1330 | 8.4090 | 8.1612 | 8.2421 | 1.0504 | abs | above |
| abs-B | 8.5814 | 8.5286 | 8.6714 | 8.5565 | 8.6182 | 1.1002 | abs | above |
| hooks | 7.1319 | 6.5719 | 7.2654 | 6.5836 | 7.2391 | - | paired | - |
| copy | -1.4671 | -1.5801 | -1.2723 | -1.5773 | -1.2772 | - | paired | same |
| collect-safe | 33.6292 | 33.2697 | 33.8650 | 33.3038 | 33.8649 | - | paired | - |
| q2 | 40.5636 | 40.1364 | 40.8533 | 40.1466 | 40.8437 | 1.9718 | paired | over |
| vhc-old | 3.4266 | 3.3615 | 3.4461 | 3.3622 | 3.4455 | - | paired | - |
| dyn | 2.5864 | 2.2785 | 3.0423 | 2.2819 | 3.0282 | 1.0613 | paired | - |
| callback | 1311.9951 | 1299.9493 | 1318.5279 | 1300.4181 | 1315.8718 | 1.0250 | abs | - |
| leak | -1408 | - | - | - | - | - | bytes | ok |
| q5 | 0.5610 | 0.5573 | 0.5660 | 0.5580 | 0.5650 | 0.5610 | abs | under |
| mask-mask | 18.2653 | 18.0693 | 18.2960 | 18.0635 | 18.3063 | - | paired | info |
| mask-bracket | 58.6155 | 58.4830 | 58.7693 | 58.4604 | 58.7835 | - | paired | info |
| mask-same | 35.5104 | 35.3563 | 35.6298 | 35.3474 | 35.7323 | - | paired | info |
| mask-handler | 46.3913 | 46.2121 | 46.4389 | 46.2052 | 46.4446 | - | paired | info |
| ns-per-event-call | 1.2343 | 1.1572 | 1.2758 | 1.2064 | 1.2427 | - | paired | - |
| pct-at-rate-call | 0.0309 | 0.0289 | 0.0319 | 0.0302 | 0.0311 | - | tpm=250000 | - |
| ns-per-event-loop | 4.3247 | -2.9684 | 14.8617 | 2.8270 | 6.5360 | - | paired | - |
| pct-at-rate-loop | 0.1081 | -0.0742 | 0.3715 | 0.0707 | 0.1634 | - | tpm=250000 | - |
| ns-per-event-alloc | 3.6182 | -4.3658 | 10.8554 | 1.8820 | 4.9060 | - | paired | - |
| pct-at-rate-alloc | 0.0905 | -0.1091 | 0.2714 | 0.0470 | 0.1226 | - | tpm=250000 | - |
| event-bound | 0.1634 | - | - | 0.0311 | 0.1634 | - | max-hi | differs |
| us-per-expiry | 0.7019 | -1.0477 | 1.9659 | 0.3432 | 1.0189 | - | paired:180 | - |
| bare-ns-per-event-call | 1.2862 | 1.2634 | 1.3109 | 1.2811 | 1.2913 | - | paired | - |
| runtime-vs-bare-call | -0.0519 | - | - | - | - | - | medians | - |
| bare-ns-per-event-loop | 5.7300 | 1.9644 | 9.7672 | 4.8635 | 6.4585 | - | paired | - |
| runtime-vs-bare-loop | -1.4053 | - | - | - | - | - | medians | - |
| bare-ns-per-event-alloc | 0.6647 | -9.5638 | 14.3587 | -1.8940 | 3.1670 | - | paired | - |
| runtime-vs-bare-alloc | 2.9535 | - | - | - | - | - | medians | - |
