ns per op, median over the rounds (min to max); bytes per op, median.
E: x / base - 1, iqr: of that ratio, Delta: median of x - base (paired).

| Group | Config | Shape | ns | Bytes | Base | E | IQR | Delta ns | Verdict |
|---|---|---|---|---|---|---|---|---|---|
| bare | armed | call | 2.526 (2.442 to 2.658) | 0.0 | none:call | 104.65% | 7.50% | 1.286 | - |
| bare | none | call | 1.230 (1.209 to 1.329) | 0.0 | - | - | - | - | - |
| bare | armed | loop | 0.506 (0.499 to 0.523) | 0.0 | none:loop | 0.92% | 1.21% | 0.005 | - |
| bare | none | loop | 0.501 (0.478 to 0.519) | 0.0 | - | - | - | - | - |
| bare | armed | alloc | 2.106 (2.080 to 2.148) | 16.0 | none:alloc | 0.14% | 0.69% | 0.003 | - |
| bare | none | alloc | 2.103 (2.074 to 2.272) | 16.0 | - | - | - | - | - |
| callback | incall | - | 1304.078 (1279.144 to 1319.876) | 1777.5 | - | - | - | - | - |
| event | armed | call | 2.408 (2.250 to 2.600) | 0.0 | none:call | 123.20% | 34.53% | 1.316 | - |
| event | none | call | 1.075 (1.011 to 1.275) | 0.0 | - | - | - | - | - |
| event | armed | loop | 0.497 (0.483 to 0.584) | 0.0 | none:loop | 0.24% | 3.76% | 0.001 | - |
| event | expiry | loop | 0.500 (0.485 to 0.582) | 0.0 | armed:loop | 0.68% | 3.30% | 0.003 | - |
| event | none | loop | 0.495 (0.480 to 0.584) | 0.0 | - | - | - | - | - |
| event | armed | alloc | 2.084 (2.050 to 2.125) | 16.0 | none:alloc | 0.14% | 0.82% | 0.003 | - |
| event | none | alloc | 2.081 (2.053 to 2.117) | 16.0 | - | - | - | - | - |
| ffi | unsafe-1 | - | 41.186 (40.662 to 42.462) | 0.0 | - | - | - | - | - |
| ffi | unsafe-2 | - | 41.360 (40.668 to 42.361) | 0.0 | unsafe-1 | -0.04% | 0.54% | -0.018 | - |
| ffi | safe | - | 49.011 (48.408 to 49.420) | 0.0 | unsafe | 18.43% | 1.98% | 7.633 | above |
| ffi | plain+hooks | - | 48.386 (48.219 to 48.904) | 0.0 | unsafe | 17.28% | 2.02% | 7.131 | above |
| ffi | cs+hooks | - | 82.373 (81.683 to 83.833) | 16.0 | unsafe | 100.16% | 4.00% | 41.327 | above |
| ffi | abs-unsafe | - | 6.805 (6.680 to 7.014) | 0.0 | - | - | - | - | - |
| ffi | abs-old | - | 3.392 (3.337 to 3.478) | 0.0 | abs-unsafe | -50.02% | 0.88% | -3.394 | below |
| ffi | abs-vhc | - | 6.854 (6.683 to 7.004) | 0.0 | abs-unsafe | 0.80% | 2.19% | 0.054 | near |
| ffi | dyn | - | 44.754 (43.722 to 46.501) | 16.0 | dyn-unsafe | 4.93% | 4.89% | 2.103 | - |
| ffi | dyn-unsafe | - | 42.569 (41.987 to 43.227) | 0.0 | - | - | - | - | - |
| force | master-1 | A | 8.670 (7.919 to 9.028) | 32.0 | - | - | - | - | - |
| force | master-2 | A | 8.572 (7.966 to 9.421) | 32.0 | master-1:A | -0.12% | 5.61% | -0.011 | - |
| force | on | A | 7.963 (7.790 to 8.384) | 32.0 | master-1:A | -6.97% | 6.00% | -0.591 | below |
| force | claim | A | 5.415 (5.353 to 5.551) | 32.0 | master-1:A | -37.51% | 3.63% | -3.255 | below |
| force | master-1 | B | 8.862 (8.402 to 9.403) | 32.0 | - | - | - | - | - |
| force | master-2 | B | 8.879 (8.437 to 9.410) | 32.0 | master-1:B | 0.14% | 3.52% | 0.012 | - |
| force | whnf | B | 8.483 (8.242 to 9.077) | 32.0 | master-1:B | -3.89% | 4.47% | -0.343 | near |
| force | on | B | 8.811 (8.564 to 11.554) | 32.0 | master-1:B | 1.11% | 30.00% | 0.096 | near |
| force | claim | B | 6.059 (5.975 to 6.270) | 32.0 | master-1:B | -31.62% | 2.86% | -2.800 | below |
| mask | shipped | mask | 19.760 (18.178 to 20.077) | 80.0 | shipped:base | 1079.14% | 31.31% | 18.090 | - |
| mask | shipped | bracket | 60.671 (58.538 to 61.258) | 336.1 | shipped:base | 3521.60% | 39.59% | 58.997 | - |
| mask | shipped | same | 36.897 (36.172 to 37.559) | 160.0 | shipped:base | 2101.05% | 23.96% | 35.223 | - |
| mask | shipped | handler | 47.761 (47.127 to 48.460) | 289.2 | shipped:base | 2751.50% | 23.79% | 46.091 | - |
| mask | shipped | base | 1.675 (1.666 to 1.732) | 0.0 | - | - | - | - | - |

| Export | Median | Min | Max | Unit |
|---|---|---|---|---|
| cold | 0.562 | 0.552 | 0.581 | ms |
| new-sig | 281.019 | 275.587 | 290.334 | us |
| cached | 0.616 | 0.601 | 0.671 | us |

| Q | Delta | q1 | q3 | CI lo | CI hi | Ratio | How | Verdict |
|---|---|---|---|---|---|---|---|---|
| ctrl-force-A | 0.0301 | -0.1683 | 0.1551 | -0.0278 | 0.0785 | - | paired | - |
| ctrl-force-B | 0.0282 | -0.1753 | 0.1251 | -0.1044 | 0.0790 | - | paired | - |
| q4-A | 0.6166 | 0.3655 | 0.9065 | 0.4342 | 0.7614 | 1.0766 | paired:ctrl=0.0785 | within |
| q4-B | -0.1001 | -2.3724 | 0.3253 | -2.1116 | 0.1133 | 0.9885 | paired:ctrl=0.1044 | within |
| q4 | 0.6166 | 0.3655 | 0.9065 | 0.4342 | 0.7614 | 1.0766 | paired:A | within |
| whnf-B | -0.3337 | -0.5552 | -0.1732 | -0.4262 | -0.2550 | - | paired | - |
| on-claim-A | 2.5557 | 2.5293 | 2.6017 | 2.5402 | 2.5631 | - | paired | - |
| on-claim-B | 2.7438 | 2.6166 | 5.1819 | 2.6625 | 5.0561 | - | paired | - |
| abs-A | 8.6702 | 8.3852 | 8.8917 | 8.5376 | 8.7561 | 1.1116 | abs | above |
| abs-B | 8.8618 | 8.6967 | 9.0581 | 8.8279 | 8.9308 | 1.1361 | abs | above |
| hooks | 7.6691 | 7.5381 | 7.8484 | 7.5394 | 7.8441 | - | paired | - |
| copy | -0.5870 | -0.6611 | -0.5034 | -0.6576 | -0.5132 | - | paired | same |
| collect-safe | 33.9203 | 33.6710 | 34.3044 | 33.6767 | 34.1229 | - | paired | - |
| q2 | 41.6859 | 41.3586 | 42.1363 | 41.3957 | 42.1268 | 2.0134 | paired | over |
| vhc-old | 3.4470 | 3.4085 | 3.4947 | 3.4095 | 3.4904 | - | paired | - |
| dyn | 2.4066 | 1.6165 | 3.4150 | 1.6322 | 3.3877 | 1.0561 | paired | - |
| callback | 1304.0782 | 1294.7300 | 1310.8270 | 1297.4305 | 1307.1035 | 1.0188 | abs | - |
| leak | -1408 | - | - | - | - | - | bytes | ok |
| q5 | 0.5625 | 0.5583 | 0.5670 | 0.5590 | 0.5670 | 0.5625 | abs | under |
| mask-mask | 18.0750 | 17.7715 | 18.1990 | 17.6503 | 18.2010 | - | paired | info |
| mask-bracket | 59.0161 | 58.8838 | 59.1849 | 58.8170 | 59.1909 | - | paired | info |
| mask-same | 35.2328 | 35.1376 | 35.5196 | 35.1248 | 35.6545 | - | paired | info |
| mask-handler | 46.0377 | 45.9740 | 46.1525 | 45.9720 | 46.1541 | - | paired | info |
| ns-per-event-call | 1.3106 | 1.2277 | 1.3683 | 1.2980 | 1.3298 | - | paired | - |
| pct-at-rate-call | 0.0328 | 0.0307 | 0.0342 | 0.0325 | 0.0332 | - | tpm=250000 | - |
| ns-per-event-loop | 1.1792 | -7.5005 | 7.1779 | -1.1015 | 3.5855 | - | paired | - |
| pct-at-rate-loop | 0.0295 | -0.1875 | 0.1794 | -0.0275 | 0.0896 | - | tpm=250000 | - |
| ns-per-event-alloc | 4.2242 | -3.0559 | 10.5638 | 2.1655 | 5.7795 | - | paired | - |
| pct-at-rate-alloc | 0.1056 | -0.0764 | 0.2641 | 0.0541 | 0.1445 | - | tpm=250000 | - |
| event-bound | 0.0896 | - | - | 0.0332 | 0.0896 | - | max-hi | agrees |
| us-per-expiry | 0.4495 | -0.6809 | 1.8795 | 0.1439 | 0.9499 | - | paired:180 | - |
| bare-ns-per-event-call | 1.2889 | 1.2681 | 1.3123 | 1.2828 | 1.2941 | - | paired | - |
| runtime-vs-bare-call | 0.0217 | - | - | - | - | - | medians | - |
| bare-ns-per-event-loop | 4.5677 | 2.7564 | 7.1165 | 4.1325 | 5.0290 | - | paired | - |
| runtime-vs-bare-loop | -3.3885 | - | - | - | - | - | medians | - |
| bare-ns-per-event-alloc | 3.3065 | -2.9085 | 8.7174 | 1.7265 | 4.7400 | - | paired | - |
| runtime-vs-bare-alloc | 0.9177 | - | - | - | - | - | medians | - |
