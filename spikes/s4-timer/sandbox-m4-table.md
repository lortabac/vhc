| Program | off (s) | on (s) | nok (s) | off spread |
|---|---|---|---|---|
| anna | 21.227 | 22.361 | 21.497 | 23.022% |
| infer | 16.564 | 16.431 | 16.373 | 19.917% |
| prolog | 19.782 | 19.776 | 19.409 | 30.149% |
| rewrite | 81.400 | 79.402 | 80.328 | 13.655% |
| veritas | 16.875 | 17.530 | 17.409 | 22.063% |

Effect E and noise S against off, 12 rounds. `on` decides D267; the others are for information. RSS, GC time and collections are reported, not judged.

S is the interquartile range of the paired per-round ratios; Range is max - min of them (the old S).

| Config | Role | E | S | Reliable | Verdict | RSS | GC time | Collections | Range |
|---|---|---|---|---|---|---|---|---|---|
| on | decides | -0.006% | 2.729% | unreliable | below | -0.589% | 2.141% | -0.002% | 8.234% |
| nok | info | 0.447% | 1.248% | reliable | below | -0.355% | 1.031% | -0.002% | 8.524% |

Per program against off: the median over rounds of the paired ratio minus 1 (q1 to q3), the median paired delta in s (q1 to q3), the expiries of the count run, and us per expiry (the delta over the expiries; n/a with no count).

| Program | Config | Paired | Delta (s) | Expiries | us/expiry |
|---|---|---|---|---|---|
| all | on | - | -1.118 (-2.340 to 3.838) | 7054 | -158.6 |
| all | nok | - | -0.167 (-1.632 to 2.253) | 6986 | -23.9 |
| anna | on | 0.914% (0.095 to 10.461) | 0.183 (0.014 to 2.265) | 912 | 200.1 |
| anna | nok | 0.355% (-0.274 to 3.884) | 0.077 (-0.055 to 0.851) | 905 | 85.6 |
| infer | on | -0.579% (-1.007 to 0.929) | -0.101 (-0.166 to 0.144) | 618 | -163.4 |
| infer | nok | -0.625% (-3.127 to 1.018) | -0.095 (-0.530 to 0.163) | 596 | -158.6 |
| prolog | on | 0.390% (-2.149 to 1.639) | 0.071 (-0.424 to 0.315) | 887 | 79.5 |
| prolog | nok | -1.033% (-2.985 to 0.906) | -0.194 (-0.596 to 0.177) | 896 | -216.0 |
| rewrite | on | -0.718% (-3.344 to 1.362) | -0.603 (-2.713 to 1.044) | 3848 | -156.7 |
| rewrite | nok | -0.296% (-2.436 to 1.773) | -0.227 (-2.046 to 1.448) | 3808 | -59.5 |
| veritas | on | 2.465% (-0.094 to 4.832) | 0.428 (-0.015 to 0.817) | 789 | 541.8 |
| veritas | nok | 2.049% (-0.798 to 3.483) | 0.329 (-0.132 to 0.582) | 781 | 421.9 |

The -K walk: on against nok, paired in the same round: the median delta in s (q1 to q3) and the paired ratio minus 1 (q1 to q3).

| Program | Delta (s) | Paired |
|---|---|---|
| all | 0.045 (-2.479 to 2.175) | - |
| anna | 0.446 (0.023 to 1.850) | 2.148% (0.127 to 8.080) |
| infer | 0.082 (-0.240 to 0.445) | 0.481% (-1.420 to 2.959) |
| prolog | 0.131 (-0.230 to 0.399) | 0.681% (-1.141 to 2.109) |
| rewrite | -1.501 (-4.277 to 0.898) | -1.936% (-5.162 to 1.147) |
| veritas | 0.062 (-0.104 to 0.254) | 0.381% (-0.550 to 1.353) |

Load before the rounds: 0.7.
