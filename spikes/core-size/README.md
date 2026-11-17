# Core size spike (M1/S02.T08)

Throughput of the Core reader and printer on a big synthetic module.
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

`gen-big.ss` writes a canonical module of about 20 MB (6469 lines)
with the same seed every time. It has:

- about 6400 top-level bindings with deep `app`/`lam`/`let`/`case`
  expressions, `forall` types, `rec` groups, `info` with unfoldings,
  newtype casts with coercions, and calls with type arguments and
  dictionary arguments;
- 3000 extids over 48 modules in 4 units, with class-like types
  (`Eq a =>`, `tcon` applications), extdecls, a header with deps;
- literals (ints, words, chars, doubles, `#vu8` strings), and escapes
  in occs, including `\x3bb;` (a real lambda);
- 6 "long line" entries in the same file (every 1000th binding, a
  nest of 3000 lets, about 500 KB each; the longest line is 970 KB).

`bin/vhc-core check` on it gives `ok`.

## Cases

- baseline: one Chez `get-datum` loop over a string port on the text.
  No canonical check, no typed values. baseline-lines (the text split
  with `get-line`, a port per line) is a second row.
- read: `read-core-text`, with `current-intern-names?` on and off.
- print: `vcore->string`, and `for-each-vcore-line`.
- check: read, then print and compare every line with the text (what
  `bin/vhc-core check` does after the decode).

Each case runs after a full collect `(collect (collect-maximum-generation))`.
ms is wall time, cpu is CPU time, alloc is `sstats-bytes` (total
allocated, not peak). The file text is read once before the cases, so
the numbers leave out the UTF-8 decode of the file and the process
start. Medians of 5 rounds. Also printed: the retained heap of one
read (full collect with the vcore held, then `bytes-allocated`), the
size of the text string, and the peak RSS of the run (VmHWM).

## Machine

Sandbox. Times are only good as relative numbers (D117).

## Results (5 rounds, medians, 20.0 MB)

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
  peak RSS was 26 times the file size here.
- `--pretty` is not measured. Its output grows with indent x lines
  (quadratic in the nesting: each long-line entry gives about 100 MB),
  so don't use it on big modules (boot modules in S06/S07).
