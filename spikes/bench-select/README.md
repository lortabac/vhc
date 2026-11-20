# nofib probe (P/S01.T05)

Throwaway: not in the build, not in `make test` or `make ci`. It builds
and times every nofib spectral and real program at `-O1` with the
runner (`tools/bench-suite.sh`), so T06 can propose group A.
Sandbox numbers: good for picking programs, not for the spec (D117).

## Files

| File | What |
|---|---|
| `probe.sh NOFIB_DIR SCRATCH [PATH...]` | the driver |
| `test.ss` | the probe test, run by hand |

The converter moved to `tools/` (P/S02.T02), with its test
(`tests/unit/nofib-convert.ss`, in `make test`):

| File | What |
|---|---|
| `tools/nofib-convert.sh NOFIB_TREE PATH DEST` | one nofib program into one bench program dir |
| `tools/nofib-vars.awk` | the variables of one program Makefile, as `key<TAB>value` |
| `tools/nofib-lib.sh` | nofib's rules on those variables (args, stdin, RUNTEST_OPTS), for both scripts |

## Use

Run from the repo root. SCRATCH is absolute, not a symlink, and its
parent must exist. Keep it outside `build/`: a toolchain change wipes
`build/`.

    timeout 10800 sh spikes/bench-select/probe.sh \
      /home/lorenzo/Development/ghc/nofib SCRATCH > SCRATCH.log 2>&1

All of it takes about 60 to 90 min. A program that already has a
row in `SCRATCH/probe.tsv` is skipped. So after a crash or a timeout,
run the same command again. To redo one program, delete its `P` row.

Before a resume, wait until `pgrep -f bench-suite.sh` is empty. A
killed probe leaves its last build or run going (the runner's
`timeout` puts it in its own process group), and a resume would race
with it. The probe checks it too: it refuses while a process uses
`SCRATCH/build/`. It also takes a lock (`SCRATCH/.lock`, with its
pid): a second probe on the same SCRATCH is refused, and the lock of a
dead pid is removed with a message.

A resume is refused, use a new SCRATCH, when:

- the copy is of another nofib commit, or NOFIB_DIR is not a git tree
  (its old copy can't be checked);
- `hc`, `hc_version`, `hc_opts`, `build_timeout` or `run_timeout`
  differ from the `I` rows.

    PROBE_VARS_ONLY=1 sh spikes/bench-select/probe.sh NOFIB_DIR SCRATCH

only checks our variables against nofib's `make show` (about 1 min, no
builds, rows in `SCRATCH/vars.tsv`).

| Variable | Default | What |
|---|---|---|
| `GHC` | `ghc` | the compiler |
| `PROBE_BUILD_TIMEOUT` | 600 | seconds, cap on a build |
| `PROBE_RUN_TIMEOUT` | 120 | seconds, cap on a run |
| `PROBE_MAKE_CHECK` | 1 | `1`: fill the `vars` column (about 0.5 s per program) |
| `PROBE_VARS_ONLY` | empty | `1`: only that check |
| `PROBE_KEEP` | empty | `1`: keep each build's `obj/` and `run/` |

The test:

    make test TESTS=spikes/bench-select/test.ss

It runs `probe.sh` on a read-only fake nofib (4 tiny GHC builds), and
the `vars` check against a fake nofib `make show`. The extractor and
converter checks are in `tests/unit/nofib-convert.ss`.

## Method

1. Copy `mk`, `nofib-common`, `spectral` and `real` to `SCRATCH/src`
   (20 MB) and touch `SCRATCH/.start`. After that NOFIB_DIR is read
   again only for the commit check (`git rev-parse`) on a resume.
   Nothing is written there: after a run,
   `find NOFIB_DIR -newer SCRATCH/.start` must be empty.
2. The programs: `SUBDIRS` of `spectral/` and `real/`, one level more
   for a dir with its own `SUBDIRS` (hartel, eff), plus any direct
   subdir with a Makefile that `SUBDIRS` leaves out (note
   `not-in-SUBDIRS`: secretary). 95 programs. Bench names: the leaf
   name, or `<parent>-<leaf>` (`hartel-event`, `eff-cs`), lowercased.
   The group is `spectral` or `real`.
3. Per program:
   - Read the Makefile variables.
   - A `SRC_DEPS` entry missing from GHC's global package db makes the
     row `excluded`, with no build.
   - Convert into `SCRATCH/bench/<group>/<name>`.
   - Run the runner's `build` with `BENCH_HC_OPTS=-O1` and
     `BENCH_BUILD_RUNS=1`.
   - Then `run` with `BENCH_RUNS=1` in norm and in slow. That is one
     warm-up plus one counted run per mode.
   - The runner's dirs are `SCRATCH/bench`, `SCRATCH/build` and
     `SCRATCH/out`. No `BENCH_*` from the caller is used.
4. The conversion follows nofib's `mk/opts.mk`, `mk/target.mk` and
   `runstdtest`:
   - `args`: `RUNTEST_OPTS` (with nofib's default
     `-ghc-timing +RTS -V0 -RTS`), then the mode's `PROG_ARGS`.
     runstdtest's own flags are dropped, `-x N` becomes
     `expected/<mode>/exit`, and `+RTS ... -RTS` groups are dropped and
     noted as `rts:`. Norm comes first, so it is the measured mode.
   - `stdin` comes from `<prog>.stdin`. `stdin.slow` comes from
     `<prog>.slowstdin`, but only if it differs.
   - `expected/<mode>/stdout` comes from `<prog>.<mode>stdout`, else
     `<prog>.stdout`, else empty (note `noref`: then the program must
     print nothing, as in runstdtest). Stderr follows the same rule;
     without a file, stderr must be empty. Only that first file is
     kept, while runstdtest accepts a match with any of
     `<prog>.<mode>stdout*` and `<prog>.stdout*`. This can only add
     false `stdout` failures, never hide a wrong output.
   - `hc-opts` gets `-package X` for each `SRC_DEPS`. nofib's `-O2`,
     `-H*` and `-Rghc-timing` are dropped.
   - All other files are copied, plus `nofib-common/NofibUtils.hs`.
     `#include "../X"` copies X from the parent dir and rewrites the
     line (hartel).
   - A program with `boot.sh` and a boot rule (awards, banner) gets
     `bash boot.sh SRC OUT ghc <mode>` per mode in a temp dir, and the
     generated files become `expected/` and `stdin`.
   - `tools/nofib-convert.sh` refuses a program with no
     `Main.hs`/`Main.lhs` or both, a `.Z` expected file, or a file named like the bench layout.
5. A failed run is classified from the runner's files in
   `build/<group>/<name>/run/` (`time`, `stdout`, `stderr`). The diff
   goes to `logs/<name>.<mode>.diff`. Files that a run writes in its
   dir are noted as `writes:`.
6. The `vars` check runs `make -s show VALUE=V mode=M` in the copy for
   `PROG_ARGS` and `STDIN_FILE` (norm and slow), `RUNTEST_OPTS` and
   `SRC_DEPS`. It compares the results with ours, white space
   normalised. Details are in `logs/<name>.vars`.

The probe reads runner internals: `run/time`, and its messages
("timed out after", "stderr differs", "no INIT line"). A runner change
can break it. That is fine for a spike.

## Output

`SCRATCH/probe.tsv`, tab separated, the tag first:

- `I key value`: `nofib_commit`, `hc`, `hc_version`, `hc_opts`,
  `build_timeout`, `run_timeout`, `date`, `host`.
- `P path name build reason deps compile_s norm_s norm_out norm_rss_kb
  slow_s slow_out slow_rss_kb pick vars notes`, one row per program.

| Column | Values |
|---|---|
| `build` | `y`, `n` (build or conversion failed), `excluded` (missing packages) |
| `reason` | `needs X,Y`, `missing module M`, `build timeout`, `convert: ...`, the first error line; `-` if none |
| `deps` | `SRC_DEPS`, comma-separated, or `-` |
| `compile_s` | build wall time |
| `*_s`, `*_rss_kb` | run wall time and max RSS. A failed run gives its time too, from `run/time` |
| `*_out` | `ok`, `ok-empty` (expected output empty: a weak check), `stdout`, `stderr`, `exit N`, `signal N`, `timeout`, `noinit`, `fail` (did not run, or matches no other class), `-` |
| `pick` | the first of norm and slow that is ok with a run time in [1, 10] s, else `-` (see below). T06 decides |
| `vars` | `same`, `differs:V.mode,...`, `error:make`, `skip` |
| `notes` | `;`-separated, see below; `-` if none |

Notes:

- `rts:<flags>`: RTS flags dropped from the args (`-V0` is in every program).
- `noref`: no expected file, so the output must be empty.
- `patched:include`: a `#include "../X"` was rewritten.
- `generated`: `boot.sh` made the expected output.
- `data:<dirs>`: subdirs that were copied (S02 prunes them).
- `slow=norm`: same args, stdin and expected output; slow is not run
  and gets norm's numbers.
- `writes:<files>`: files a run wrote in its dir (bench/README says no).
- `ignored:<file>`: an extra `<prog>.stdout*` file, not used.
- `unknown:<vars>`: Makefile variables we don't read.
- `conditional`: the Makefile has `ifeq` and the like.
- `not-in-SUBDIRS`: found, but nofib's `SUBDIRS` leaves it out.

About `pick` (D178 (3) on sandbox numbers):

- it prefers norm when both modes fit;
- the time is the wall time, start-up included (not
  `run_minus_init_s`);
- it rests on a single counted run;
- programs with no args can't be scaled (last-piece, pretty, scc,
  eff/*): out of the range, they need an exclusion or a patch.

Logs are in `SCRATCH/logs`: `<name>.convert`, `.build`, `.<mode>.err`,
`.<mode>.diff` and `.vars`.

## Open questions

- nofib has no top-level licence file (only `shake/LICENSE`).
  D177 (5) and S02.T01 assume BSD-3.
- GHC RTS flags in nofib's args are dropped: `-V0` everywhere, circsim
  `-H30m`, hidden `-K1m`, symalg `-M140m`. VHC's executables can't
  take them, and both compilers must get the same args. `-H30m` changes
  GC a little. Keep, drop or exclude?
- About 20 programs have no expected output and print nothing. Only
  the exit code and the empty output are checked: a weak check.
- Programs that write files (maillist; maybe hpg and mkhprog) break
  bench/README's rule. Exclude or patch them?
- Output at `-O1` can differ from nofib's `-O2` reference (floating
  point). The probe reports it as `stdout`.
- Generated outputs are big (banner slow about 206 MB, awards slow
  30 MB): too big to commit in S02.
- Each mode runs twice (warm-up plus 1). Programs near 1 s or 10 s can
  land on either side of `pick`: the reference run decides (D117).
