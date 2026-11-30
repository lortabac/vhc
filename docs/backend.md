# vhc-backend

vhc-backend compiles .vcore files (Core exported with the externals
option) to Chez objects and backend interfaces, and prints interfaces.
vhc-run loads the objects of a program and prints some of its
binders. They are developer tools until `vhc` (M8). Spec: §2.2,
§9.1, §9.2, D191 (2), D195, D210, D216, D217, D218, D219, D220.

## Commands

    vhc-backend compile [--out DIR] [--iface-dir DIR]... [--level 2|3]
                        [--dump-ir] [--dump-scheme] [--timings] FILE...
    vhc-backend iface FILE.vbi
    vhc-run [--obj DIR]... [--trace] --core FILE.vcore [--] [NAME...]
    make run-check [BOOT_DIR=/abs/path] [RUN_CHECK_OBJ=DIR]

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

## vhc-run

Loads the program whose root module is FILE.vcore's (its header), then
prints each NAME, a top-level binder of that module, as `NAME = TEXT`
on stdout. With no NAME it only loads. Options come first; the
NAMEs are the rest, or what follows `--` (for a NAME like `-->`).
After the first NAME everything is a NAME, `--` too.

- `--obj DIR` (default `.`): where the compiled modules are, as
  compile's --out. Repeat it to search several dirs: the first
  `<dir>/<unit>/<Module>.vbi` found wins, and its .so must be next
  to it.
- `--trace`: print `load UNIT:MODULE SO` on stderr for each object,
  before it loads.
- `--core FILE.vcore`: the root module's Core, the file it was
  compiled from (its hash must be the .vbi's core_hash).

The modules to load are the root and every module its .vbi refs name,
transitively. They load deps first. In an hs-boot cycle the module
whose static data reads the other's top (a con top's field) goes
second. Two modules whose static data read each other are "cycle with
static data", exit 2: no placeholders in M2.

TEXT is what GHC's `show` gives with derived `Show` instances (D219,
Note [Show] in `(vhc backend show)`). The printer reads the NAME's
TYPE and the decls in FILE.vcore, so it needs no `Show` instance:

- `Some (-3)`, `Rec {ra = 1, rb = True}`, `(1,True)`, `[1,2]`,
  `"hi\n"`, `1.0e-2`, and `(-1) :| [2,3]` for a `:|` with no fixity
  declaration. GHC's boxes (Int, Word, Char, Double,
  Float, IntN, WordN) print as literals. Any other box prints as
  derived Show does: `data N = N Int#` gives `N 5#`.
- An operator con with two fields prints infix at infixl 9, also
  when declared prefix; a con declared infix with backticks prints
  prefix (Core has no fixities and no "declared infix" mark yet).
  GHC's NonEmpty (`infixr 5`) prints `-1 :| [2,3]`, so differs.
- Gaps: a field whose type is a family app, a data-family value and
  a top of type `forall a. a` print `<?>` (the last is not forced).
- Unlifted fields as derived Show: `3#`, `3##`, `'c'#`, `-3#Int8`.
  Other unlifted values (Addr#, arrays, State#, unboxed tuples): `<#>`.
- Markers, never forced: `<function>`, `<dictionary>` (a class), `<?>`
  (a type it can't see: a type variable, a family, an existential).
- Integer and Natural print as their cons for now (`IS 3#`, M3).

Printing forces what it prints, like `show`. Evaluated thunks are
written back, so a later NAME sees them. When a force raises, the
line is the text so far, then `*** exception: MSG`, as in GHCi: `r =
[1,2,*** exception: divide by zero` when an element raises, `r =
[1,2*** exception: divide by zero` when the tail does. The next NAME
still runs.

Limits, for cyclic and infinite values: a list prints 100 elements at
most, then `,...]` (a string: `"abc"...`); a NAME prints 10000 values
at most, then `...` ends the line.

Exit status: 0 ok. 1 printing some NAME raised. 2 anything else, before
any NAME is forced: bad usage, a missing file or dir, a .vcore that
doesn't read or has no externals section, a NAME with no binder in the
root module, a module with no .vbi or a bad one, a .vbi with no .so,
a root .vbi compiled from another .vcore, an object compiled against
another runtime, a cycle with static data, a load error, an unresolved
external, no build, or an internal error.

"unresolved external U:M.occ" is checked at three points:
- before loading: a vanilla or classop extid of the root whose module
  is loaded but whose .vbi has no such binder (same at level 2 and 3);
- while loading, level 2 only: static data that reads a variable no
  loaded module defines (Chez's "variable X is not bound");
- after loading: a NAME whose variable is not defined.

References between modules other than the root are not checked
before loading. A stale one is "unresolved external" when static data
reads it at load at level 2; otherwise (level 3, or a read when the
code runs) it is undefined behaviour or a Chez error while forcing.

Any rebuild of the runtime makes every object stale: Chez refuses to
load a .so compiled against another build of (vhc runtime). vhc-run
says "run make build, then compile it again".

## run-check

`make run-check` runs the programs of `tests/run/hs` on the 11
primitive modules of the boot store (D220; the programs are described
in `tests/run/hs/README.md`). Not in `make ci`. It needs the boot
export (`make boot-export`); a worktree passes the main checkout's:

    make run-check BOOT_DIR=/abs/main/build/boot RUN_CHECK_OBJ=/abs/scratch/obj

Steps (`tools/run-check.ss`):

1. Compile the 11 from `$(BOOT_DIR)/core/ghc-internal` into
   `$(RUN_CHECK_OBJ)/ghc-internal` (default `$(BOOT_DIR)/obj`), in one
   `vhc-backend compile` run. Only when stale: an output is missing,
   or the stamp `run-check.stamp` there is not the current key (repo
   root, path, size and mtime of the `.so` files under `build/obj/vhc`
   and `build/gen`, and of the 11 `.vcore`). So `make build` after a
   runtime change, or another checkout, compiles them again: Chez
   won't load objects built against another runtime build. Pass your
   own `RUN_CHECK_OBJ` when the boot store is shared.
2. Load each of the 11 with `vhc-run` and no NAME.
3. For each program, at `-O0` and at `-O1 -fno-enable-rewrite-rules`:
   export it with the plugin, compile it against the 11, run it with
   the NAMEs of its first line and compare with its `.expected`
   (stdout, status, empty stderr). Work files go in `build/run-check`.

It prints two tables, then the summed `timing-total` phases (CPU
ms) and the peak RSS of the vhc-backend and vhc-run runs:

    module                           action    read  lower codegen   chez iface   load  status
    GHC.Internal.Classes           compiled    2922    307     331   4129    20   3392  ok
    ...
    program                        level  export  compile    run  status
    Arith                             O0     107       42    329  ok

`action` is `compiled` or `reused`. A module's status is ok, compile
(no .so or .vbi after a failed compile) or load. A program's is ok,
names (a bad `-- vhc-run:` line), export, compile, run (wrong status
or some stderr), diff (stdout) or skipped (the 11 did not compile).
GHC and a program's compile get 300 s each, the 11 1200 s, a load or
run 120 s. The
rows are also in `build/run-check/modules.tsv` and `programs.tsv`;
diffs and stderr come after the tables, on stderr.

The tool exits 0 all ok, 1 a failed row, 2 a tool problem (no boot
store, no GHC or plugin, `vhc-backend` status 2 on the 11, an internal
error). Make fails on any non-zero, so read the last line,
`run-check: status N`. `RUN_CHECK_TIMEOUT` (1800 s) caps the run.

`make test` (`tests/unit/run-hs.ss`) only exports the programs: no
boot store needed. It checks that each imports and needs no module
outside the 11, and that its NAMEs and `.expected` agree.
