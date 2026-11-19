# Core size spike (M1/S02.T08, S05.T06)

Throughput of the Core reader, printer and Lint on a big synthetic module.
Throwaway: not part of `make ci`.

## Run

    make bench-core            # RUNS=n for the rounds (default 5)

It runs `gen-big.ss` (plain `scheme --script`) and then `run.ss` (through
the build's libdirs). Both are wrapped in `timeout` (CORE_SIZE_TIMEOUT,
default 600 s). Scratch is in `build/spikes/core-size/`. To only make
the file:

    scheme --script spikes/core-size/gen-big.ss [OUT [BYTES]]

For a file the size of the boot check input (a reference run for the
S06/S07 risk: time and RSS):

    make bench-core CORE_SIZE_BYTES=300000000

CORE_SIZE_BYTES is the size passed to `gen-big.ss` (empty: 20 MB).

## The file

`gen-big.ss` writes a canonical module of about 20 MB (6973 lines)
with the same seed every time. It has:

- about 3900 top-level bindings with deep `app`/`lam`/`let`/`case`
  expressions, `forall` types, `rec` groups, `info` with unfoldings,
  newtype casts with coercions, and calls with type arguments and
  dictionary arguments;
- 3000 extids over 48 modules in 4 units, with class-like types
  (`Eq a =>`, `tcon` applications), extdecls, a header with deps;
- literals (ints, words, chars, doubles, `#vu8` strings), and escapes
  in occs, including `\x3bb;` (a real lambda);
- 4 "long line" entries in the same file (every 1000th binding, a
  nest of 3000 lets, about 500 KB each; the longest line is 1.01 MB).

The file is Lint-clean: it has the declarations its names need
(abstract tycons, boxed `Int`/`Word`/`Char`/`Double`, an own newtype
with its axiom). `bin/vhc-core check --lint` on it gives `ok`.

## Cases

- baseline: one Chez `get-datum` loop over a string port on the text.
  No canonical check, no typed values. baseline-lines (the text split
  with `get-line`, a port per line) is a second row.
- read: `read-core-text`, with `current-intern-names?` on and off.
- print: `vcore->string`, and `for-each-vcore-line`.
- check: read, then print and compare every line with the text (what
  `bin/vhc-core check` does after the decode).
- lint: `lint-vcore` on the vcore already read (it must give no diag).
- check-lint: read, lint, then print and compare (`check --lint`).

Each case runs after a full collect `(collect (collect-maximum-generation))`.
ms is wall time, cpu is CPU time, alloc is `sstats-bytes` (total
allocated, not peak). The file text is read once before the cases, so
the numbers leave out the UTF-8 decode of the file and the process
start. Medians of 5 rounds. Also printed: the retained heap of one
read (full collect with the vcore held, then `bytes-allocated`), the
size of the text string, and the peak RSS of the run (VmHWM). The
retained heap after a lint and after a check-lint is measured the
same way (the call's result is held, so only diags can stay).

## Machine

Sandbox. Times are only good as relative numbers (D117).

## Results (5 rounds, medians, 20.0 MB; S02 generator, not re-measured)

| case | ms | cpu ms | alloc MB | time/base | alloc/base |
|---|---|---|---|---|---|
| baseline (get-datum loop) | 94 | 93 | 106.4 | 1.00 | 1.00 |
| baseline-lines | 147 | 147 | 287.5 | 1.56 | 2.70 |
| read, interning on | 262 | 261 | 138.5 | 2.79 | 1.30 |
| read, interning off | 270 | 269 | 138.5 | 2.87 | 1.30 |
| print (vcore->string) | 174 | 173 | 201.1 | 1.85 | 1.89 |
| print (for-each-vcore-line) | 108 | 107 | 225.2 | 1.15 | 2.12 |
| check, interning on | 446 | 444 | 363.7 | 4.74 | 3.42 |
| check, interning off | 462 | 460 | 363.7 | 4.91 | 3.42 |

Text string: 76.3 MB. Retained by the vcore: 47.4 MB with interning,
82.4 MB without. Peak RSS of the run: 525 MB. (A run with 9 rounds
gave check 4.67x and 4.79x.)

## Reading the numbers

- `check` takes 0.45 s on 20 MB (limit 10 s). The ratio to the baseline
  is 4.7x with interning and 4.9x without (limit 5x): not crossed, but
  the margin is only 2-7%, and it moves with the baseline's timing.
  A later run on a loaded sandbox (load 4) gave 5.2x and 5.4x
  (check 495 ms, baseline 96 ms): the 5x line is inside the noise.
  The baseline is lenient: it does no canonical check and builds plain
  data.
- 0.45 s x 15 = 6.7 s is a throughput figure for many separate
  modules. It is not a forecast for one 300 MB heap: major GC cost
  grows with live data, and the numbers leave out the decode.
- Interning does not change allocation: the substring is made before
  it is interned. It saves retained memory (35 MB less of 82 MB here)
  and about 3% of read time.
- Memory is the bigger risk: the text is 4 bytes per char (76 MB for
  20 MB), so a 300 MB file is about 1.2 GB of text alone, and the
  peak RSS was 26 times the file size here (S02 generator; with
  the T06 generator it is about 28 times).
- `--pretty` is not measured. Its output grows with indent x lines
  (quadratic in the nesting: each long-line entry gives about 100 MB),
  so don't use it on big modules (boot modules in S06/S07).

## Lint results (S05.T06)

Medians of 5 rounds, from `make bench-core` with CORE_SIZE_BYTES set.
Times are real ms (CPU ms is within 1-2 ms).

| size | read ms | lint ms | lint/read | lint alloc / read alloc | check ms | check --lint ms | retained after lint |
|---|---|---|---|---|---|---|---|
| 10 MB | 146 | 45 | 0.31 | 0.30 | 243 | 299 | 0 |
| 20 MB | 297 | 101 | 0.34 | 0.30 | 448 | 632 | 0 |
| 40 MB | 548 | 214 | 0.39 | 0.30 | 936 | 1158 | 0 |

Thresholds (20 MB): lint at most 2x read (0.34, pass); allocation at
most read's (0.30, pass); nothing retained after the call (0.0 MB for
lint and check --lint, pass); about linear (lint 10 to 20 MB is 2.2x,
20 to 40 MB is 2.1x: pass). The excess over 2.0 is not in Lint: lint/read
stays flat (0.31 to 0.39), a review run had read growing 2.2x too, and
lint allocation is exactly linear (20.8 to 41.2 MB, 1.98x). Lint is 0.31-0.39 of read, so it is under the 1x target too.
`make test TESTS=tests/unit/core-lint.ss` takes 0.74 s.

Peak RSS: 293 MB (10 MB file), 564 MB (20 MB), 1079 MB (40 MB). The
lint cases may add some to the peak (not measured without them).

For 300 MB, a straight x15 from 20 MB gives lint about 1.5 s and
check --lint about 8.5 s (limits 8 s and 15 s: both pass, lint
is far under). The 20 MB check --lint point (632 ms) looks high: check
plus lint is 549 ms, and the 10 and 40 MB points fit that sum. The
8.5 s comes from the trend of all three points. As above, this is a throughput figure, not a forecast
for one 300 MB heap.
