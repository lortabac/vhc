### Step 0, group b

GHC 9.14.1, hc_opts `-O1`, 3 rounds, 8 programs.

% of the build's CPU:

| Program | CPU s | Wall s | Parse | Rename+typecheck | Desugar | Simplifier | Other Core passes | Code generation | Link | Other (driver) | Uncovered |
|---|---|---|---|---|---|---|---|---|---|---|---|
| b-aeson-generic | 31.670 | 31.710 | 0.0 | 1.7 | 0.1 | 77.7 | 5.2 | 4.3 | 2.6 | 0.3 | 7.9 |
| b-generic-aeson | 196.990 | 197.340 | 0.1 | 1.3 | 0.1 | 78.1 | 5.3 | 10.0 | 0.8 | 0.4 | 3.7 |
| b-lens | 20.990 | 20.970 | 0.6 | 10.0 | 1.6 | 23.2 | 3.9 | 33.1 | 4.7 | 1.1 | 21.8 |
| b-modules | 84.120 | 84.280 | 0.6 | 4.3 | 0.9 | 50.1 | 6.9 | 27.0 | 1.1 | 0.4 | 8.8 |
| b-monomorphic | 34.690 | 34.730 | 0.6 | 3.7 | 1.0 | 48.6 | 6.8 | 27.6 | 1.8 | 0.4 | 9.6 |
| b-mtl | 14.090 | 14.070 | 0.3 | 4.7 | 0.7 | 41.3 | 5.9 | 20.5 | 3.9 | 0.9 | 21.8 |
| b-servant | 9.150 | 9.090 | 0.6 | 11.1 | 0.5 | 21.5 | 2.9 | 11.0 | 10.7 | 1.7 | 39.9 |
| b-vector | 6.180 | 6.160 | 0.1 | 1.8 | 0.1 | 41.5 | 5.6 | 4.4 | 7.1 | 1.3 | 37.8 |
| all, time-weighted | 397.880 | 398.350 | 0.3 | 3.0 | 0.5 | 63.6 | 5.7 | 16.2 | 1.7 | 0.5 | 8.6 |
| all, mean of programs | 49.735 | 49.794 | 0.4 | 4.8 | 0.6 | 47.7 | 5.3 | 17.2 | 4.1 | 0.8 | 18.9 |

Seconds:

| Program | CPU s | Wall s | Parse | Rename+typecheck | Desugar | Simplifier | Other Core passes | Code generation | Link | Other (driver) | Uncovered |
|---|---|---|---|---|---|---|---|---|---|---|---|
| b-aeson-generic | 31.670 | 31.710 | 0.005 | 0.547 | 0.038 | 24.628 | 1.649 | 1.369 | 0.812 | 0.088 | 2.518 |
| b-generic-aeson | 196.990 | 197.340 | 0.140 | 2.551 | 0.270 | 154.047 | 10.525 | 19.666 | 1.597 | 0.839 | 7.305 |
| b-lens | 20.990 | 20.970 | 0.134 | 2.092 | 0.332 | 4.865 | 0.818 | 6.945 | 0.994 | 0.230 | 4.578 |
| b-modules | 84.120 | 84.280 | 0.530 | 3.608 | 0.770 | 42.274 | 5.782 | 22.712 | 0.918 | 0.372 | 7.432 |
| b-monomorphic | 34.690 | 34.730 | 0.219 | 1.292 | 0.330 | 16.866 | 2.356 | 9.603 | 0.616 | 0.126 | 3.340 |
| b-mtl | 14.090 | 14.070 | 0.039 | 0.664 | 0.102 | 5.813 | 0.829 | 2.881 | 0.549 | 0.133 | 3.074 |
| b-servant | 9.150 | 9.090 | 0.054 | 1.012 | 0.047 | 1.963 | 0.270 | 1.007 | 0.984 | 0.154 | 3.664 |
| b-vector | 6.180 | 6.160 | 0.007 | 0.113 | 0.008 | 2.549 | 0.345 | 0.271 | 0.437 | 0.081 | 2.329 |
| all (sum) | 397.880 | 398.350 | 1.130 | 11.878 | 1.897 | 253.005 | 22.574 | 64.453 | 6.907 | 2.023 | 34.241 |

Units, % of the unit's labels:

| Program | Unit | Labels s | Parse | Rename+typecheck | Desugar | Simplifier | Other Core passes | Code generation | Link | Other (driver) |
|---|---|---|---|---|---|---|---|---|---|---|
| b-aeson-generic | b-aeson-generic-0.1/x/b-aeson-generic/build/b-aeson-generic/b-aeson-generic-tmp | 0.444 | 0.3 | 46.4 | 0.5 | 36.9 | 4.0 | 7.8 | 0.3 | 3.6 |
| b-aeson-generic | b-aeson-generic-types-0.1/build | 27.687 | 0.0 | 1.2 | 0.1 | 88.2 | 5.9 | 4.3 | 0.0 | 0.1 |
| b-generic-aeson | b-generic-aeson-0.1/x/b-generic-aeson/build/b-generic-aeson/b-generic-aeson-tmp | 0.484 | 0.5 | 24.6 | 0.8 | 40.2 | 9.4 | 20.2 | 0.8 | 3.4 |
| b-generic-aeson | telegram-bot-api-7.4.5/build | 183.157 | 0.1 | 1.0 | 0.1 | 83.8 | 5.7 | 9.0 | 0.0 | 0.1 |
| b-lens | b-lens-0.1/x/b-lens/build/b-lens/b-lens-tmp | 0.451 | 0.4 | 31.7 | 0.9 | 39.8 | 6.4 | 16.1 | 0.8 | 3.6 |
| b-lens | diagrams-lib-1.6/build | 12.432 | 0.7 | 11.9 | 1.8 | 34.4 | 5.9 | 44.1 | 0.0 | 0.9 |
| b-lens | diagrams-svg-1.5.1/build | 1.360 | 0.6 | 33.0 | 7.4 | 29.7 | 4.3 | 23.7 | 0.0 | 1.2 |
| b-modules | Cabal-3.16.1.0/build | 33.914 | 0.8 | 5.1 | 1.3 | 57.5 | 7.3 | 27.5 | 0.0 | 0.5 |
| b-modules | Cabal-syntax-3.16.1.0/build | 38.542 | 0.5 | 4.6 | 0.9 | 58.3 | 8.6 | 27.1 | 0.0 | 0.3 |
| b-modules | b-modules-0.1/x/b-modules/build/b-modules/b-modules-tmp | 0.335 | 0.4 | 29.0 | 0.8 | 46.9 | 3.5 | 14.5 | 0.4 | 4.8 |
| b-monomorphic | b-monomorphic-0.1/x/b-monomorphic/build/b-monomorphic/b-monomorphic-tmp | 0.366 | 0.4 | 25.2 | 0.8 | 46.2 | 6.3 | 16.3 | 0.3 | 4.3 |
| b-monomorphic | ychr-0.1.0.0/build | 29.311 | 0.7 | 4.1 | 1.1 | 57.0 | 7.9 | 29.0 | 0.0 | 0.2 |
| b-mtl | b-mtl-0.1/x/b-mtl/build/b-mtl/b-mtl-tmp | 4.766 | 0.0 | 1.1 | 0.1 | 66.0 | 8.3 | 24.2 | 0.0 | 0.3 |
| b-mtl | b-mtl-lang-0.1/build | 1.322 | 0.3 | 11.4 | 0.8 | 52.8 | 6.9 | 26.2 | 0.0 | 1.2 |
| b-mtl | megaparsec-9.7.1/build | 3.995 | 0.8 | 11.6 | 2.2 | 49.1 | 8.7 | 26.9 | 0.0 | 0.7 |
| b-servant | b-servant-0.1/x/b-servant/build/b-servant/b-servant-tmp | 0.699 | 0.3 | 15.4 | 1.1 | 56.5 | 7.0 | 16.8 | 0.5 | 2.4 |
| b-servant | b-servant-api-0.1/build | 1.722 | 0.4 | 22.9 | 1.1 | 51.8 | 5.1 | 17.8 | 0.0 | 0.9 |
| b-servant | servant-server-0.20.3.0/build | 1.864 | 1.6 | 27.7 | 1.1 | 36.6 | 7.2 | 23.7 | 0.0 | 2.1 |
| b-vector | b-vector-0.1/x/b-vector/build/b-vector/b-vector-tmp | 2.727 | 0.3 | 2.7 | 0.2 | 78.8 | 10.1 | 7.1 | 0.0 | 0.7 |
| b-vector | b-vector-gen-0.1/build | 0.582 | 0.1 | 6.8 | 0.3 | 73.8 | 12.5 | 4.3 | 0.0 | 2.3 |

Nested labels (in the rows above, not summed):

| Label | Phase | Programs | s | % of CPU |
|---|---|---|---|---|
| ConsistencyCheck | Rename+typecheck | 8 | 0.806 | 0.2 |
| systool:hs-cpp | Parse | 4 | 0.009 | 0.0 |
| Simplify [expr] | Rename+typecheck | 2 | 0.004 | 0.0 |
| CorePrep [expr] | Rename+typecheck | 2 | 0.003 | 0.0 |
| GHC.StgToByteCode | Rename+typecheck | 2 | 0.007 | 0.0 |

Medians per cell over 3 rounds, so a row need not add up to 100%.

