| Program | off (s) | on (s) | nok (s) | off spread |
|---|---|---|---|---|
| anna | 19.938 | 20.014 | 19.966 | 0.873% |
| infer | 15.277 | 15.265 | 15.249 | 3.744% |
| prolog | 18.677 | 19.130 | 18.767 | 2.051% |
| rewrite | 80.811 | 81.012 | 80.067 | 2.601% |
| veritas | 15.849 | 16.093 | 15.904 | 3.256% |

Effect E and noise S against off, 12 rounds. `on` decides D267; the others are for information. RSS, GC time and collections are reported, not judged.

S is the interquartile range of the paired per-round ratios; Range is max - min of them (the old S).

| Config | Role | E | S | Reliable | Verdict | RSS | GC time | Collections | Range |
|---|---|---|---|---|---|---|---|---|---|
| on | decides | 0.924% | 0.773% | reliable | below | -0.492% | 0.325% | -0.002% | 3.208% |
| nok | info | 0.030% | 0.457% | reliable | below | -0.485% | 0.312% | -0.002% | 2.335% |

Per program against off: the median over rounds of the paired ratio minus 1 (q1 to q3), the median paired delta in s (q1 to q3), the expiries of the count run, and us per expiry (the delta over the expiries; n/a with no count).

| Program | Config | Paired | Delta (s) | Expiries | us/expiry |
|---|---|---|---|---|---|
| all | on | - | 1.309 (0.235 to 1.701) | 7021 | 186.4 |
| all | nok | - | -0.183 (-0.988 to 0.048) | 6942 | -26.4 |
| anna | on | 0.597% (-0.228 to 2.526) | 0.118 (-0.045 to 0.503) | 815 | 145.4 |
| anna | nok | 0.465% (-0.120 to 1.616) | 0.092 (-0.024 to 0.323) | 855 | 108.2 |
| infer | on | -0.195% (-0.979 to 1.762) | -0.030 (-0.152 to 0.266) | 590 | -50.0 |
| infer | nok | -0.411% (-1.601 to 1.564) | -0.063 (-0.246 to 0.238) | 589 | -106.1 |
| prolog | on | 2.086% (1.425 to 3.198) | 0.388 (0.269 to 0.594) | 906 | 428.8 |
| prolog | nok | 0.165% (-0.229 to 1.292) | 0.031 (-0.043 to 0.239) | 876 | 35.4 |
| rewrite | on | 0.802% (-0.826 to 1.183) | 0.647 (-0.666 to 0.947) | 3950 | 163.8 |
| rewrite | nok | -0.978% (-1.556 to -0.113) | -0.790 (-1.260 to -0.091) | 3873 | -203.8 |
| veritas | on | 1.594% (0.541 to 2.473) | 0.254 (0.086 to 0.389) | 760 | 334.2 |
| veritas | nok | 0.634% (0.099 to 0.939) | 0.100 (0.016 to 0.148) | 749 | 133.5 |

The -K walk: on against nok, paired in the same round: the median delta in s (q1 to q3) and the paired ratio minus 1 (q1 to q3).

| Program | Delta (s) | Paired |
|---|---|---|
| all | 1.405 (0.957 to 1.998) | - |
| anna | 0.010 (-0.172 to 0.232) | 0.048% (-0.855 to 1.164) |
| infer | -0.006 (-0.296 to 0.333) | -0.038% (-1.941 to 2.220) |
| prolog | 0.287 (0.207 to 0.529) | 1.521% (1.099 to 2.811) |
| rewrite | 0.812 (0.235 to 1.653) | 1.012% (0.295 to 2.067) |
| veritas | 0.196 (0.051 to 0.265) | 1.226% (0.321 to 1.674) |

Load before the rounds: 0.7.
