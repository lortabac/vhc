| Program | base (s) | arm (s) | clock (s) | link (s) | walk (s) | base spread |
|---|---|---|---|---|---|---|
| anna | 19.309 | 20.010 | 19.392 | 19.307 | 19.396 | 2.030% |
| infer | 14.619 | 14.704 | 14.584 | 14.702 | 15.101 | 13.996% |
| prolog | 18.181 | 18.117 | 18.008 | 18.003 | 18.276 | 3.933% |
| rewrite | 76.745 | 78.889 | 77.540 | 77.486 | 81.873 | 11.861% |
| veritas | 15.752 | 15.666 | 15.921 | 15.953 | 15.896 | 25.248% |

Effect E and noise S against base, 10 rounds. `link` decides D267; the others are for information. RSS, GC time and collections are reported, not judged.

| Config | Role | E | S | Reliable | Verdict | RSS | GC time | Collections |
|---|---|---|---|---|---|---|---|---|
| arm | info | 1.148% | 6.011% | unreliable | near | 0.835% | 0.605% | 0.000% |
| clock | info | -0.018% | 2.734% | unreliable | below | -0.188% | 0.316% | 0.002% |
| link | decides | 0.176% | 3.889% | unreliable | near | -0.124% | 0.505% | 0.002% |
| walk | info | 1.839% | 1.911% | reliable | near | 2.907% | 0.271% | 0.263% |

Load before the rounds: 0.61.
