# Group C

21 compile-only programs from GHC 9.14.1's testsuite
(`testsuite/tests/perf/compiler/`), copied, not imported: BSD-3, about
490 KB, no network. Commit `902339d332fb4ce2b3c87dcac1ee6495d41ad886`
(ghc-9.14.1 release, = `ghc --info` Project Git commit id). Licence:
`LICENSE` (verbatim `testsuite/LICENSE`). Group C never counts in the
score; it tells where the compiler is slow. The runner's side is in
bench/README.md ("How a program is built and run", "Output").

Dir names are lowercase (the runner's rule for program names). The root
source keeps the upstream name.

## Five kinds

| Kind | Cases |
|---|---|
| large records | largerecord, t13253, recordupdperf |
| deriving | t5642, t13056, t9630, manyconstructors |
| large modules | t14683, t9233, t13379, t15164, manyalternatives |
| deep type-level | t9872d, t12227, t18140, t18223, t5321fun, t5321fd, t5030, coopt_singletons |
| many modules | multilayermodules |

## Cases

all.T = the flags of the all.T entry. Ours = `hc-opts` without
`-hide-all-packages -package base` (always there) and the extra
packages. Size: lines, or the generator's size. compile_s: -j1, median of
5 builds of the quiet re-run (2026-11-23), pinned to CPUs 0-3, sandbox,
so relative only (spec D186 (7)). Under 0.5 s the report flags it `small`.

| dir | all.T | ours | extra packages | dropped | size | compile_s |
|---|---|---|---|---|---|---|
| largerecord | multimod -v0 -O | -O | | -v0 | 100 + 603 lines | 0.860 |
| t13253 | -v0 -O | -O | transformers, bytestring | -v0 | 122 lines | 0.250 |
| recordupdperf | multimod -fno-code -v0 | -O0 -fno-code | | -v0 | gen: 15 records x 41 fields, 75 updates, 2282 lines | 0.300 |
| t5642 | -O | -O | | | 18 lines (100-constructor Generic) | 0.350 |
| t13056 | optasm -O1 | -O1 | | the optasm way (-O -fasm; -O1 wins, -fasm is the default) | 31 lines | 0.190 |
| t9630 | multimod -v0 -O | -O | bytestring | -v0 | 21 + 100 lines | 0.470 |
| manyconstructors | multimod -v0 | -O0 | | -v0 | gen: SIZE=10000, 10003 lines | 2.250 |
| t14683 | multimod -v0 | -O0 | array | -v0 | 3870 lines, 266 KB | 1.740 |
| t9233 | multimod -v0 -O2 -fno-spec-constr | -O2 -fno-spec-constr | | -v0 | 12 + 128 lines | 0.350 |
| t13379 | none | -O0 | | | 372 lines, 48 KB | 0.170 |
| t15164 | -v0 -O | -O | | -v0 | 501 lines | 0.580 |
| manyalternatives | multimod -v0 | -O0 | | -v0 | gen: SIZE=1000, 2003 lines | 0.330 |
| t9872d | none | -O0 | | | 265 lines | 0.340 |
| t12227 | -O2 -ddump-hi -ddump-to-file +RTS -M1G | -O2 | | dump flags, RTS flags | 139 lines | 0.150 |
| t18140 | -v0 -O | -O | | -v0 | 57 lines | 0.070 |
| t18223 | -v0 -O | -O | mtl | -v0 | 92 lines | 0.210 |
| t5321fun | none | -O0 | | | 109 lines | 0.220 |
| t5321fd | none | -O0 | | | 102 lines | 0.160 |
| t5030 | -freduction-depth=300 | -O0 -freduction-depth=300 | | | 208 lines | 0.150 |
| coopt_singletons | -v0 -O | -O | | -v0 | 1083 lines | 0.450 |
| multilayermodules | multimod -v0 +RTS -ki2k -kb2k -RTS | -O0 | | -v0, RTS flags | gen: DEPTH=15 WIDTH=40, 641 modules, 24681 lines | 1.950 |

Not taken (D186): T9872a/b/c, T10547 (expected to fail), T16875 (needs
`-package ghc`), T9872b_defer (5.7 s, 1.75 GB, unsure how much is error
text).

## Flag rules

- The optimisation level is explicit and comes first. `-O0` where all.T
  has none (all.T "no flags" is `-O0`; at -O1 some cases take 1.5 to 3
  times as long).
- Then the all.T flags, minus `-v0`, `+RTS ... -RTS` and dump flags
  (`-ddump-*`).
- Then `-hide-all-packages -package base` and the boot packages the case
  imports.
- The runner adds `-no-link` and `-outputdir`. No `-o`.
- No `+RTS` in any `hc-opts` (the test checks it).
- `-fno-code` stays (recordupdperf: a front-end test).
- Generator sizes are the ones all.T's own script has (fixed inside the
  script).
- The all.T options that are not flags are dropped too: `only_ways`
  (the normal way adds no flag), `pre_cmd` + `extra_files` (= `gen.sh`
  and the copied files), `compile_timeout_multiplier` (we use
  `BENCH_TIMEOUT`), `collect_*` (GHC's own stats), and `compile` vs
  `multimod_compile` (we always run `--make <root> -no-link`). Each
  `SOURCE` lists them.
- Small cases stay (the report flags them `small`).
- `gen.sh` runs with `sh` (all four are POSIX sh plus `seq`; a new one
  must be too).

## Per program files

| File | What |
|---|---|
| upstream sources | byte for byte, same names |
| `gen.sh` | the upstream generator, unchanged; no `.hs` in the dir then |
| `compile-only` | one line, the root source file |
| `hc-opts` | flags, see above |
| `files.sha256` | `sha256sum -c` format, equal to the pinned tree |
| `SOURCE` | URL, path, commit, licence, all.T entry, our flags, what was dropped, ticket, size, and `inputs_sha256` for generated cases |

`inputs_sha256` is the sum the runner records (bench/README.md). The
test `tests/unit/bench-c-tree.ss` runs each `gen.sh` and checks it.

## Add a case

1. Copy the upstream files into `bench/c/<lowercase name>/`, a generator
   as `gen.sh`.
2. `compile-only` with the root file; `hc-opts` by the flag rules.
3. `files.sha256` (`sha256sum <files> > files.sha256` in the dir) and
   `SOURCE`; for a generated case, `inputs_sha256`: `sh gen.sh` in an
   empty dir, then the `find ... | sha256sum` line of bench/README.md.
4. `make bench-build GROUP=c BENCH_BUILD_RUNS=1`, `make test
   TESTS=tests/unit/bench-c-tree.ss`; change the count 21 in the test.
