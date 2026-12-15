| Program | base (s) | arm (s) | clock (s) | link (s) | walk (s) | base spread |
|---|---|---|---|---|---|---|
| anna | 19.267 | 19.232 | 19.312 | 19.252 | 19.601 | 7.240% |
| infer | 14.758 | 14.812 | 14.896 | 14.851 | 15.088 | 2.473% |
| prolog | 18.273 | 18.116 | 18.794 | 18.828 | 18.602 | 31.964% |
| rewrite | 77.733 | 78.090 | 81.014 | 81.113 | 83.054 | 1.209% |
| veritas | 15.739 | 15.646 | 15.784 | 15.772 | 15.853 | 2.211% |

Effect E and noise S against base, 10 rounds. `link` decides D267; the others are for information. RSS, GC time and collections are reported, not judged.

| Config | Role | E | S | Reliable | Verdict | RSS | GC time | Collections |
|---|---|---|---|---|---|---|---|---|
| arm | info | -0.082% | 6.533% | unreliable | near | 0.137% | -0.567% | 0.000% |
| clock | info | 1.568% | 3.691% | unreliable | near | -0.058% | -0.384% | -0.002% |
| link | decides | 1.305% | 5.348% | unreliable | near | 0.045% | -0.502% | -0.002% |
| walk | info | 2.578% | 5.923% | unreliable | near | 3.407% | 0.205% | 0.328% |

Load before the rounds: 0.61.
