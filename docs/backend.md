# vhc-backend

vhc-backend compiles .vcore files (Core exported with the externals
option) to Chez objects and backend interfaces, and prints interfaces.
It is a developer tool until `vhc` (M8). Spec: §2.2, §9.1, §9.2,
D191 (2), D195, D210, D216, D217.

## Commands

    vhc-backend compile [--out DIR] [--iface-dir DIR]... [--level 2|3]
                        [--dump-ir] [--dump-scheme] [--timings] FILE...
    vhc-backend iface FILE.vbi

Options come before the files. A path that starts with `-` is given
as `./-x`.

## compile

Options:
- `--out DIR` (default `.`, made if missing): where the files go.
- `--iface-dir DIR` (each must exist): where the .vbi of modules not
  given in this run are found, after --out, in order.
- `--level 2|3` (default 3): Chez's optimize-level; 2 is the checked
  build. Not the Core's -O level, which the .vbi records.
- `--dump-ir`, `--dump-scheme`: print each module's IR or Scheme code
  on stdout (not a stable format).
- `--timings`: per-phase CPU ms (below).

Files written, per module, named by the Core header, not the path:
`DIR/<unit>/<Module>.so` and `DIR/<unit>/<Module>.vbi`. Each goes
to a `.tmp` file first and is renamed; if the .vbi can't be written,
the new .so is deleted. So a module that fails gets neither, and an
older pair from an earlier run stays as it was (unless the .vbi write
failed after the new .so replaced the old one).

### Order

The files may be given in any order. compile first reads line 2 of
each file (the header) and compiles a file after the given files its
header imports (its deps). It walks the files in command-line order
and puts each file's deps first, depth first, deps in command-line
order. An order that already has deps first is kept as is. In an
import cycle (hs-boot) the walk skips a file it is still visiting,
so the file reached first is compiled last. A file whose line 2
doesn't parse has no deps; its own read reports the problem. Such a
file is also no given module, so a file that imports it is compiled
against its .vbi found on disk (an old one in --out, say). The run
still exits non-zero: the bad file fails.

Two files of the same module (same unit and module in the header)
are an error before anything is compiled: "PATH2: module
UNIT:MODULE is also given as PATH1", exit 2.

### Interfaces of imports

A module needs the .vbi of each module whose facts its Core uses
(the modules of its vanilla, classop and worker extids and of its
data, newtype, class and prim extdecls). GHC.Internal.Prim's is built
in.
- A module given in this run is taken only from this run, never from
  a .vbi on disk: once compiled, its new .vbi; before that (an hs-boot
  cycle, or a need the headers don't show, like an inlined
  unfolding's), its Core-only interface, built once from its .vcore
  and kept in memory, not written. When the module compiles, its own
  .vbi replaces it, after a check that the two agree (a difference is
  an internal error, exit 2). If that module then fails instead, the
  files already compiled against its Core-only interface keep their
  output, and no check runs; the run exits non-zero anyway.
- Any other module: --out, then each --iface-dir in order, the first
  `<dir>/<unit>/<Module>.vbi` found.

### Exit status

0 every file compiled. 1 some file has a diag: a Core reader error,
or a construct M2 does not lower ("unsupported in M2: …" at the
entry's line). 2 a tool error: bad usage, a missing file or a
directory, an --iface-dir that doesn't exist, two files of the same
module (nothing is compiled), a file that can't be read or isn't
UTF-8, a file with no externals section, an import with no .vbi or a
bad one, an interface mismatch, no build, or an internal error (an
IR lint problem included). 2 wins over 1.

A problem in one file doesn't stop the run: the message names the
file and the next file is compiled. A file that needs a given module
that did not compile is not compiled: "PATH: not compiled: needs
UNIT:MODULE, which did not compile". That note sets no status (the
failed module already did), and the files that need the skipped file
are skipped too. Only a file that can't be read or isn't UTF-8 stops
the run at its turn; the files before it keep their output. Messages
go to stderr as `vhc-backend: …`, diags as `PATH:LINE:COL: error: …`,
in compile order.

### --timings

On stdout, after each module that compiled, or stopped on a tool
error once its Core was read (an import or lowering problem, say),
one `timing UNIT MODULE PHASE MS` line per phase that ran; at the end one `timing-total PHASE MS`
per phase, over the whole run. CPU ms, 3 decimals. Phases: read
(bytes, hash, decode, parse), lower (lowering, join points, IR lint),
codegen, chez (the compile, which writes the .so), iface (reading and
cross-checking the imports' .vbi, a Core-only interface built for a
given module not compiled yet, building and writing the .vbi), driver
(the rest, dumps included). The header pre-reads are in the totals
only (read, driver). A file with a diag, or skipped, has no module
lines; its time is in the totals. A run with status 2 prints
no totals.

## iface

Prints the .vbi as text, one s-expression per line. A bad file is
exit 2 with the reader's message.
