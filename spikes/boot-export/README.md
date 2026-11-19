# Boot export measurements (M1/S07.T03)

Throwaway scripts that measure the boot export of ghc-internal,
ghc-prim and base. Not in the build, not in `make ci`.

**Sandbox, relative only (D117).** All numbers: x86_64-Linux, 24 cores,
62 GB, 2026-11-19, `-j8`, GHC 9.14.1, commit c073042 (M1/S07 T02b) with
the branch's final plugin (sha256 83f96a0d…cfc1f7). Medians of 3 runs.
Time is `/usr/bin/time -f '%e %U %S %M'`: wall, user, sys, max RSS. CPU
is user + sys. The human's reference run is at the end (D117).
Units: MB is 10^6 bytes. Sizes on disk come from `du -sk` (KiB) and are
converted with the right factor. RSS in GB is the `%M` value (KiB)
divided by 10^6, good for comparing, not for exact limits.

## Scripts

| Script | What |
|---|---|
| `measure-all.sh BOOT_DIR SCRATCH` | numbers 1 and 4: forces the package steps 3 times, then runs `boot-check` 3 times |
| `run.sh SRC_BOOT_DIR SCRATCH` | number 2: the plugin's cost |
| `core-size.sh BOOT_DIR SCRATCH` | number 3: size of the Core and disk |
| `*.awk` | medians and summaries used by the three |

Run them from the repo root. SCRATCH is absolute and not under
`build/`. `run.sh` and `core-size.sh` write only under SCRATCH
(`core-size.sh` reads BOOT_DIR). `measure-all.sh` also rewrites
BOOT_DIR's stamps, logs, core and dist (it runs the export). Output is
TSV with a tag in the first column, described in each script's header.
The scripts fail (non-zero exit) when a summary step fails.

    sh spikes/boot-export/measure-all.sh $PWD/build/boot SCRATCH/measure
    sh spikes/boot-export/run.sh $PWD/build/boot SCRATCH/plugin-cost
    sh spikes/boot-export/core-size.sh $PWD/build/boot SCRATCH/size

`measure-all.sh` runs about 12 min and peaks at 3.3 GB RSS. `run.sh`
(3 rounds) runs about 12 min and peaks at 3.4 GB. `core-size.sh` takes
2 s. Run them one at a time: they disturb each other's timing.

## Method

1. **Export time.** 3 times: remove `stamps/ghc-internal*`,
   `stamps/ghc-prim` and `stamps/base`, then `tools/boot-export.sh all`.
   The step times are the `logs/*.time` files. A second run, with all
   stamps current, is the no-op. `genprim` is not forced: it ran once
   (the stamps were stale), and its `.time` file was read again in
   runs 2 and 3. So genprim is one sample, not a median. The "all
   steps" time of run 1 includes genprim, runs 2 and 3 do not, so its
   median is run 2's.
2. **The plugin's cost.** The same `Setup build -j8` of ghc-internal
   and base, with and without the two plugin `--ghc-option`s. 3 rounds
   each, the order alternates. Before each build, `dist/NAME/build`
   is removed and the configure outputs are put back.
   - The setup-config of a finished BOOT_DIR cannot be copied. It keeps
     the absolute builddir of the source dir, and `Setup build` writes
     there. So `run.sh` copies `pkg/NAME`, `setup/NAME` and `db/`
     (as `db-NAME`: the earlier packages, not NAME and later ones),
     and runs `Setup configure` again with the arguments of
     `tools/boot-export.sh`. Only the build is timed.
   - The built libraries of the earlier packages are read from the
     source BOOT_DIR. Nothing is written there (checked: 0 files newer
     than the start).
3. **Core size.** awk over `core/*/*.vcore`, in bytes (`LC_ALL=C`). An
   entry is a line. The kind is the head symbol. The name prefix is
   the text `(e "UNIT" "MODULE" "` before each external name, counted
   by deleting it from a copy of the line; `core-size.sh` also counts
   the names (4,931,776). (An earlier count, 206.6 MB / 57.7%, was made with
   `grep -o | wc -c`, which also counts one newline per name:
   201,721,166 + 4,931,776 = 206,652,942.)
4. **boot-check.** `tools/boot-check.ss` on `core/`, 3 runs, output in
   SCRATCH. The totals come from `modules.tsv`. ms per MB is the main
   rate. ms per 1000 lines is also given. A line is an entry (4.5 KB
   on average, up to 34 MB), so it is a poor unit.
5. **The S02 reference probe** is a constant from the goal file, not
   measured here.

The first `measure-all.sh` run crashed in its summary awk (an array and
a scalar with the same name). The export and check rows were already
written, so the MT and P rows below come from running the fixed awk on
the same `measure-rows.tsv` (no re-measure). The first plugin-cost try
failed (a shared `db/` without the earlier packages); the numbers are
from the later, complete run.

## 1. Export time per step (sandbox)

Median of 3 forced runs (genprim: one sample).

| Step | Wall | Peak RSS |
|---|---|---|
| genprim | 2.0 s | 0.23 GB |
| ghc-internal-configure | 18.9 s | 0.59 GB |
| ghc-internal (build with the plugin) | 158.3 s | 2.97 GB |
| ghc-prim | 3.8 s | 0.59 GB |
| base | 12.6 s | 0.71 GB |
| all steps, one `tools/boot-export.sh all` | 195.4 s wall, 278.3 s CPU | 2.97 GB |
| no-op second run | 0.4 s wall, 0.4 s CPU | 0.08 GB |

Single runs, wall: ghc-internal 167.7, 157.5, 158.3 s; all steps
205.3 (with genprim), 195.4, 192.2 s.

## 2. The plugin's cost (sandbox)

Same `Setup build -j8`, medians of 3 rounds (alternating order).

| Package | Plugin | Wall | CPU (user + sys) | Peak RSS |
|---|---|---|---|---|
| ghc-internal | with | 168.1 s | 237.8 s | 3.06 GB |
| ghc-internal | without | 81.4 s | 121.2 s | 0.89 GB |
| ghc-internal | with / without | 2.06 | 1.96 | 3.4 |
| base | with | 8.3 s | 22.9 s | 0.70 GB |
| base | without | 6.0 s | 16.9 s | 0.47 GB |
| base | with / without | 1.38 | 1.35 | 1.5 |

The plugin costs about 2 extra CPU-minutes (116.6 s) and 87 s of wall
for ghc-internal (the export of 327 MB of text), and 6 CPU-seconds for
base. Noise: CPU is about as noisy as wall. Across the 3 rounds
ghc-internal "with" ranged 217.0 to 246.8 s of CPU (14%) and 151.8 to
178.6 s of wall; "without" 110.9 to 125.7 s of CPU (13%) and 74.8 to
87.5 s of wall. Round 1 was the fastest in both modes, so there is a
drift that alternating the order only partly cancels. The CPU ratio of
ghc-internal over separate sessions was 1.88, 2.14 and 1.96 (the
table): read it as about 2.0, plus or minus 7%. The "with" median wall
(168 s) is 6% above the export step's 158 s for the same build, from
noise as far as we know. With the plugin, all rounds exported 266 and
241 modules.

## 3. Core size (sandbox)

508 files, 79,911 entries (lines), 358.0 MB (358,024,548 bytes).

| Unit | Files | Bytes | Lines |
|---|---|---|---|
| ghc-internal | 266 | 327.0 MB | 68,347 |
| base-4.22.0.0-2cc2 | 241 | 31.0 MB | 11,548 |
| ghc-prim-0.13.1-60a4 | 1 | 14 KB | 16 |
| all | 508 | 358.0 MB | 79,911 |

No `.error` files.

Bytes per entry kind (all units):

| Kind | Entries | Bytes | Share |
|---|---|---|---|
| `nonrec` | 38,355 | 285.6 MB | 79.8% |
| `rec` | 1,768 | 28.2 MB | 7.9% |
| `extdecl` | 17,990 | 26.1 MB | 7.3% |
| `extid` | 18,852 | 9.3 MB | 2.6% |
| `axiom` | 436 | 2.3 MB | 0.6% |
| `header` | 508 | 1.9 MB | 0.5% |
| `prim` | 127 | 1.4 MB | 0.4% |
| `data` | 452 | 1.4 MB | 0.4% |
| `class` | 157 | 1.1 MB | 0.3% |
| `rule` | 570 | 0.5 MB | 0.1% |
| `newtype`, `family`, `fexport`, `vhc-core` | 154, 33, 1, 508 | 0.16 MB | 0.0% |

Bindings (`nonrec` + `rec`) are 313.8 MB, 87.6%. Externals (`extid` +
`extdecl`) are 35.4 MB, 9.9%.

Name prefixes (`(e "UNIT" "MODULE" "`): 4,931,776 names, 201.7 MB,
56.3% of all bytes (ghc-internal 4,500,781 names, 184.0 MB, 56.3%;
base 430,786 names, 17.7 MB, 57.0%).

The 10 biggest modules:

| Module | Bytes | Entries | Share |
|---|---|---|---|
| `GHC.Internal.Classes` | 104.2 MB | 5,038 | 29.1% |
| `GHC.Internal.TH.Syntax` | 43.7 MB | 2,287 | 12.2% |
| `GHC.Internal.LanguageExtensions` | 36.5 MB | 262 | 10.2% |
| `GHC.Internal.Generics` | 17.5 MB | 1,468 | 4.9% |
| `GHC.Internal.Heap.Closures` | 17.4 MB | 704 | 4.9% |
| `GHC.Internal.ClosureTypes` | 9.5 MB | 197 | 2.7% |
| `GHC.Internal.RTS.Flags` | 7.2 MB | 645 | 2.0% |
| `GHC.Internal.Types` | 6.9 MB | 9,411 | 1.9% |
| `GHC.RTS.Flags` (base) | 6.8 MB | 613 | 1.9% |
| `GHC.Internal.Data.Data` | 5.6 MB | 1,062 | 1.6% |

The first three hold 51.5% of all bytes. `Classes` is the
constraint-tuple instances `$fCTuple2…64`, each up to 443 KB on one
line.

The biggest entry: `$cfrom` of `Generic Extension` in
`GHC.Internal.LanguageExtensions`, a `nonrec` of 33,998,464 bytes (10%
of ghc-internal). Its size is type arguments: each `L1`, `R1` and `M1`
application prints the full `Rep Extension` type again. 34,293 of its
34,561 `:+:` are inside its 4,106 `tyarg` forms (about 33.5 MB,
98.6%). Its 136 coercion summaries are 258 KB (0.76%).

Disk of BOOT_DIR (`du -sk`, total 685 MB):

| Part | MB |
|---|---|
| `core` | 359 (ghc-internal 327.5, base 31.5, ghc-prim 0.016) |
| `src` | 176 |
| `dist` | 77 |
| `setup` | 54 |
| `pkg` | 13 |
| `gen` | 5.5 |
| `check`, `db`, `logs`, `stamps` | under 1 |

## 4. boot-check (sandbox)

3 runs on the 508 files, status 0 (no diag, no error). Medians.

| | Value |
|---|---|
| Wall (process) | 12.9 s |
| CPU (process) | 12.8 s |
| Peak RSS | 1.87 GB |
| read | 4.93 s |
| print (and compare) | 3.89 s |
| lint | 1.53 s |

| Rate | read | print | lint | read + print | all |
|---|---|---|---|---|---|
| ms per MB | 13.8 | 10.9 | 4.3 | 24.6 | 28.9 |
| ms per 1000 lines | 61.7 | 48.7 | 19.1 | | 129.5 |

Per module (median over the runs of each module's time):

| Phase | Median module | Biggest module | Biggest |
|---|---|---|---|
| read | 0.40 ms | `ghc-internal/GHC.Internal.Classes` | 1,708 ms |
| print | 0.20 ms | `ghc-internal/GHC.Internal.Classes` | 1,039 ms |
| lint | 0.00 ms | `ghc-internal/GHC.Internal.Classes` | 561 ms |

Compared with the synthetic file of `spikes/core-size/README.md`:
read + print is 24.6 ms/MB here, against 22 ms/MB there (master's
boot run gave 22 too). Peak RSS is 1.87 GB because `boot-check` reads
one file at a time; the biggest file is 104 MB.

## 5. The S02 reference probe (recorded, not measured here)

Synthetic file of 300 MB (M1/S02, 2026-11-18): check 7.07 s (linear
with the 20 MB file), 5.01 times its baseline (a plain `get-datum`
loop), text 1.14 GB, retained vcore 714 MB (interning on), peak RSS
8.2 GB for the probe process. This is one file in memory, which the
real boot Core never needs: its biggest file is 104 MB.

## Against the budget estimates

| Step | Budget | Measured | |
|---|---|---|---|
| source (download, extract) | under 1 min, 34 MB tarball, 300-400 MB tree | not measured (done before; tree 176 MB on disk here) | |
| genprim | under 1 min, under 1 GB | 2 s, 0.23 GB | under |
| ghc-internal | 5-20 min, 4-10 GB, dist 0.5-1 GB | 3 min (with configure), 3.0 GB; all of dist 77 MB | under |
| ghc-prim + base | 2-8 min, 3-6 GB, 0.3-0.6 GB dist | 16 s, 0.7 GB; their dist is within the 77 MB total | under |
| core | 50-250 MB | 359 MB on disk (358 MB of text) | outside the range: 1.4 times the top, under 2 times |
| boot-check | under 1 min, under 2 GB | 13 s, 1.87 GB | in range (7% under the 2 GB cap) |

Nothing is over 2 times a budget. The core size is the only number
outside the range; it is the §14 item 10 case (D176).

## Reference run (the human's)

One run on master 0e4e18c, 2026-11-19, `make boot-export && make
boot-check`, from `build/boot/logs/*.time` and the printed table.

| Step | Wall | Peak RSS |
|---|---|---|
| genprim | 3.6 s | 0.23 GB |
| ghc-internal-configure | 26.8 s | 0.59 GB |
| ghc-internal | 262.4 s | 3.06 GB |
| ghc-prim | 5.5 s | 0.57 GB |
| base | 18.7 s | 0.71 GB |
| all steps (sum of the steps) | 317 s | 3.06 GB |

`boot-check`: status 0, 508 files, 358.0 MB, 0 diags, 0 errors; read
8.6 s, print 6.2 s, lint 2.3 s (24.0, 17.4 and 6.5 ms per MB); peak RSS
1.83 GB. Times are 1.4 to 1.8 times the sandbox medians above (about
1.6 in all); memory is about the same.
