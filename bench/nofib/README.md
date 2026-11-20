# bench/nofib: our side of group A

Group A (spec §2.4) is 30 nofib programs. nofib is not in this repo
(D180): `make bench-import GROUP=a` makes `bench/a` (gitignored) from
a local nofib clone and the files here. bench/README.md has the
runner side ("Group A").

## Files

| File | What |
|---|---|
| `commit` | the nofib commit, one line |
| `programs.tsv` | the list, tab separated: `name path first norm_args slow_args pkgs` |
| `expected.tsv` | `name mode file bytes sha256` of every `bench/a/<name>/expected/<mode>/<file>` |
| `patches/<name>.patch` | optional: our patch for a program (applied with `git apply -p1` in `bench/a/<name>`, the converted dir). Its first line says what it does; SOURCE says `Patched: bench/nofib/patches/<name>.patch` |
| `expected/<name>/<mode>/<file>` | optional: our own expected file, used instead of nofib's |

`programs.tsv` columns:

- `name`: the program dir in `bench/a`;
- `path`: the dir in nofib;
- `first`: the measured mode (`norm` or `slow`): `slow` for all 30;
- `norm_args`, `slow_args`: `-` keeps nofib's args, anything else
  replaces them (a scaled arg, D178 (3); SOURCE says so);
- `pkgs`: packages besides `base`, comma separated, or `-`. Each
  program is built with `-hide-all-packages -package base` plus these.
  nofib's `SRC_DEPS` must be in it.

## Import

You need the nofib clone at `commit`, by default in `deps/nofib`.
In a worktree, pass `NOFIB_DIR=<main checkout>/deps/nofib` yourself,
to make and to `sh tools/bench-import.sh` (nothing sets it for you):

    git clone https://gitlab.haskell.org/ghc/nofib deps/nofib
    git -C deps/nofib checkout d4750745a96ee293612cef0fedd8ed2c9ae8d1a0
    make bench-import GROUP=a

It reads the clone with `git rev-parse` and `git archive` only (the
work tree is not used), so no network and no writes there. It ends
with "30 programs, nofib d4750745a96e, sums ok". Run it again after
any change here: the runner refuses a stale `bench/a`.

A re-import throws away what `bench-record` wrote in `bench/a`. To
keep an output, copy it to `expected/<name>/<mode>/` here first.

## Changing the list or an output

The runner refuses a `bench/a` imported `--unchecked`, so sums come
first, then the build.

1. Edit `programs.tsv` (or add a patch or an own expected file).
2. `sh tools/bench-import.sh import a --unchecked`.
3. `sh tools/bench-import.sh sums a > build/sums.tsv`, diff it against
   `expected.tsv` (only the rows you meant to change), then
   `mv build/sums.tsv bench/nofib/expected.tsv`.
4. `make bench-import GROUP=a`: "sums ok".
5. Check the output: `make bench-build GROUP=a PROGS=<name>`, then
   `make bench-record GROUP=a PROGS=<name> BENCH_MODE=<mode>` for each
   mode (GHC's build). Then `sh tools/bench-import.sh sums a` and diff
   it against `expected.tsv`: no diff, done.
6. If the bytes differ: copy the recorded file to
   `expected/<name>/<mode>/` here, then steps 2 to 4 again. A
   program whose `-O1` output differs from nofib's file is a question
   for the human (the spec wants GHC's output).

The first time, steps 2 to 4 made `expected.tsv` from nofib's own
files (it held only its header).

## The list

Probe times: sandbox, GHC 9.14.1 `-O1`, one run (P/S01 probe report).
Relative only (D117). All run in slow mode.

| Kind | Program | nofib path | Probe slow s | pkgs | Note |
|---|---|---|---|---|---|
| Integer | integer | spectral/integer | 1.90 | - | digest patch |
| Integer | primetest | spectral/primetest | 2.20 | - | |
| Integer | rsa | real/rsa | 7.29 | - | near 8 s |
| Integer | exact-reals | spectral/exact-reals | 2.48 | - | |
| Integer | gcd | spectral/gcd | 3.20 | - | |
| Double | sphere | spectral/sphere | 3.56 | - | |
| Double | hartel-fft | spectral/hartel/fft | 3.40 | array, ghc-prim | Fast2haskell.hs |
| Double | hartel-genfft | spectral/hartel/genfft | 5.08 | array, ghc-prim | Fast2haskell.hs |
| Double | linear | real/linear | 5.25 | - | |
| Double | gamteb | real/gamteb | 4.70 | array | |
| Double | fft2 | spectral/fft2 | 5.24 | - | digest patch |
| Double | mandel | spectral/mandel | 2.26 | - | digest patch |
| Double | fem | real/fem | 2.43 | array | digest patch |
| Interpreter | anna | real/anna | 4.92 | - | |
| Interpreter | infer | real/infer | 2.56 | - | |
| Interpreter | prolog | real/prolog | 1.75 | - | |
| Interpreter | veritas | real/veritas | 3.31 | - | |
| Interpreter | lambda | spectral/lambda | 2.69 | transformers | |
| Interpreter | rewrite | spectral/rewrite | 1.29 | - | slow arg scaled 1200000 -> 3000000: 3.85 s in the sandbox |
| lazy/data | boyer | spectral/boyer | 3.91 | - | |
| lazy/data | circsim | spectral/circsim | 4.75 | - | |
| lazy/data | fibheaps | spectral/fibheaps | 4.67 | array | digest patch |
| lazy/data | knights | spectral/knights | 3.92 | array | |
| lazy/data | life | spectral/life | 2.81 | - | |
| lazy/data | treejoin | spectral/treejoin | 7.25 | - | near 8 s |
| lazy/data | sorting | spectral/sorting | 2.95 | - | |
| string/IO | compress2 | real/compress2 | 2.49 | - | |
| string/IO | grep | real/grep | 2.87 | - | |
| string/IO | hpg | real/hpg | 3.99 | - | |
| string/IO | parser | real/parser | 3.44 | - | |

Digest patch: nofib has no expected output for these 5 (or an empty
one). `patches/` makes each print a digest of the result it already
computes, printed once (not per iteration), and `expected/` has GHC's
output. The measured work stays the same: GHC's slow time with the
patch is within -2% to +2% of the unpatched one (pinned to one core),
with the same allocation, except fft2: 4% faster at the same
allocation, probably code layout.

- integer prints one line per op: `<op> <Int digest> <Integer digest>`,
  a fold over the values `seqlist` already forces. `return $! h + 1`
  at the end lets GHC unbox the fold (plain `return h` keeps it boxed:
  +30% allocation, +10% time). The patch changes 25 lines, over the
  ~20 limit: a constraint and a return type per signature, and the
  dropped `return ()`s.
- mandel shows and hashes the pixmap in the last iteration only, in
  place of `rnf`: sharing it in every iteration keeps it alive and
  costs 8%.
- fem folds the hashes it already computes; `replicateM` (a list of
  them) was 5% slower, from code layout only.
- fem's norm and slow differ only in the iteration count.
- fibheaps checks and hashes the sorted list in the last iteration
  only. `{-# INLINE randoms #-}` keeps GHC's fusion of `test` in
  iterations 1 to 199 (without it the new branch changes inlining and
  each iteration allocates 1.3% more).

What VHC needs for these digests:

- fft2: the shown Doubles are rounding leftovers (about 1e-13), so
  bit-exact IEEE results, the same libm (sin, cos) and GHC's
  `show Double`;
- fem: the same for `show Float`;
- `hash`: 64-bit wrapping Int;
- integer: one `fromEnum` per element through the `Enum` dictionary,
  unless the compiler specialises it (GHC does).

The patches keep blank context lines (`" "`), so `.gitattributes`
turns off whitespace checks for them: an editor that strips trailing
spaces breaks them.

`pkgs` comes from each program's imports, all modules (nofib-common's
NofibUtils.hs and hartel's Fast2haskell.hs included): `Data.Array` is
array, `GHC.Prim` is ghc-prim, `Control.Monad.Trans.State` is
transformers. `GHC.Base` is in base.

## Reserve

48 programs that build, have ok (or weak) output and a probe time in
1–10 s. Use one to replace a listed program that fails. All run
slow; "(norm x)" is the norm time.

| Program | Kind | Probe s | Note |
|---|---|---|---|
| spectral/ansi | string/IO | 2.06 | |
| spectral/atom | Double | 1.55 | |
| spectral/boyer2 | lazy/data | 2.73 | |
| spectral/calendar | string/IO | 4.04 | |
| spectral/cichelli | lazy/data | 4.86 | |
| spectral/clausify | symbolic | 3.09 | array |
| spectral/constraints | search | 3.54 | |
| spectral/cryptarithm1 | search | 1.89 | |
| spectral/cryptarithm2 | search | 3.16 | transformers |
| spectral/cse | symbolic | 3.24 | weak |
| spectral/dom-lt | graph | 4.71 | containers |
| spectral/eliza | string/IO | 3.29 | |
| spectral/expert | interpreter | 2.71 | |
| spectral/fish | Double | 2.83 | weak |
| spectral/hartel/comp_lab_zift | lazy/data | 5.33 | Fast2haskell.hs |
| spectral/hartel/wave4main | Double | 3.02 | Fast2haskell.hs |
| spectral/hartel/wang | symbolic | 2.46 | Fast2haskell.hs |
| spectral/hartel/typecheck | interpreter | 4.59 | Fast2haskell.hs |
| spectral/hartel/transform | Double | 4.93 | Fast2haskell.hs |
| spectral/hartel/solid | Double | 2.60 | Fast2haskell.hs |
| spectral/hartel/sched | lazy/data | 3.20 | Fast2haskell.hs |
| spectral/hartel/nucleic2 | Double | 2.25 | weak |
| spectral/hartel/parstof | string/IO | 3.01 | Fast2haskell.hs |
| spectral/hartel/listcopy | lazy/data | 3.60 | Fast2haskell.hs |
| spectral/hartel/listcompr | lazy/data | 3.75 | Fast2haskell.hs |
| spectral/hartel/ida | search | 5.93 (norm 1.21) | Fast2haskell.hs, ghc-prim |
| spectral/hartel/event | lazy/data | 4.84 (norm 1.03) | Fast2haskell.hs |
| spectral/lcss | string/IO | 1.81 | |
| spectral/mate | search | 1.38 | at risk: under 1.5 s |
| spectral/minimax | search | 3.16 | weak |
| spectral/multiplier | lazy/data | 2.33 | |
| spectral/para | string/IO | 3.51 | weak |
| spectral/power | Integer | 2.70 | weak |
| spectral/puzzle | search | 2.13 | weak |
| spectral/simple | Double | 5.32 (norm 1.42) | weak, array |
| real/bspt | Double | 3.05 | slow stdout 2.5 MB |
| real/cacheprof | string/IO | 2.54 | weak |
| real/compress | string/IO | 1.38 | at risk |
| real/fluid | Double | 2.21 | weak, array |
| real/fulsom | Double | 2.11 | |
| real/gg | lazy/data | 1.37 | at risk |
| real/hidden | Double | 1.75 | array; nofib runs it with -K1m |
| real/lift | interpreter | 2.11 | |
| real/mkhprog | string/IO | 5.09 | weak (empty by design) |
| real/pic | Double | 1.66 | weak, array |
| real/reptile | Double | 1.63 | |
| real/scs | lazy/data | 1.38 | at risk, array |
| real/symalg | symbolic | 2.32 | nofib runs it with -M140m |

Fast2haskell.hs imports Data.Array and GHC.Prim: those need array and
ghc-prim. Check `pkgs` against the imports anyway: the build with
`-hide-all-packages` tells you.

To swap one in: replace the old row in `programs.tsv` (a name with no
`/`, like `hartel-event`), delete the old program's
`patches/<old>.patch` and `expected/<old>/` if there are any, then
follow "Changing the list" from step 2 (the new sums drop the old
rows). After step 5, also `make bench-run GROUP=a PROGS=<name>` with
`BENCH_MODE=norm` and `slow`. Keep the kinds spread as above.

## Excluded

| Program | Why |
|---|---|
| real/maillist | writes `runtime_files/{norm,slow}.tex` |
| spectral/banner | expected output too big (236 MB) |
| spectral/awards | expected output too big (35 MB) |
| spectral/secretary | needs random (and nofib's SUBDIRS skips it) |
| real/smallpt | needs unboxed-ref |
| real/ben-raytrace | needs parallel, primitive, random |
| spectral/last-piece, pretty, scc; real/eff/* (CS, S, FS, VS, VSM, CSD, VSD) | no args: 0.00–0.57 s, can't be scaled |
| spectral/mandel2 | 0.32 s, weak; mandel covers the kind |

## RTS flags

nofib's RTS flags are dropped, for both compilers (human's decision,
2026-11-20): `-V0` for all, circsim's `-H30m`, and in the reserve
hidden's `-K1m` and symalg's `-M140m`. Each SOURCE says which
("RTS flags dropped").

## Licence

nofib has no licence we can rely on (D180), so none of its files are
in this repo: `bench/a` is made from your clone. Some notes:

- hpg and anna carry copyrights with no grant, and so do mkhprog and
  multiplier (reserve);
- mandel's PortablePixmap.lhs quotes a ppm(5) man page, "Copyright
  (C) 1989, 1991 by Jef Poskanzer";
- gamteb has a Los Alamos (LANL) notice;
- grep's stdin is Wikipedia text (a MediaWiki export).

Don't commit `bench/a` or `deps/nofib`, and don't copy their files here.

## Frontend risk

hartel-fft and hartel-genfft use Fast2haskell.hs (`GHC.Prim`,
`GHC.Base`, `-fglasgow-exts`), and compress2's WriteRoutines.hs uses
MagicHash and GHC.Base primops (`word2Int#`, `and#`, `shiftL#` ...).
VHC must handle those, or they fail to build.
