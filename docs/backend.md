# vhc-backend

vhc-backend compiles .vcore files (Core exported with the externals
option) to Chez objects and backend interfaces, and prints interfaces.
vhc-run loads the objects of a program and prints some of its binders,
or runs its `main`. vhc-link writes a program's executable. They are
developer tools until `vhc` (M8). The file also has the object
layout, the name mangling, the debug level, the portable runtime and
a recipe for a Scheme REPL. Spec: §2.2, §9.1,
§9.2, D124, D191 (2), D195, D210, D216, D217, D218, D219, D220, D221
(6) and (7), D227, D228, D229, D247, D248, D249, D250, D251, D252,
D253, D254, D257.

## Commands

    vhc-backend compile [--out DIR] [--iface-dir DIR]... [--level 2|3]
                        [--dump-ir] [--dump-scheme] [--timings] FILE...
    vhc-backend iface FILE.vbi
    vhc-run [--obj DIR]... [--trace] --core FILE.vcore [--] [NAME...]
    vhc-run --main [--obj DIR]... [--native LIB]... [--trace]
            --core FILE.vcore [--] [ARG...]
    vhc-link [--obj DIR]... [--native LIB]... --out EXE [--] ROOT.vcore
    make run-check [BOOT_DIR=/abs/path] [RUN_CHECK_OBJ=DIR]
    make trunk-build [BOOT_DIR=/abs/path] [TRUNK_OBJ=DIR]
    make trunk-check [BOOT_DIR=/abs/path] [TRUNK_OBJ=DIR] [TRUNK_CHECK_KEEP=1]
    make extid-sweep [BOOT_DIR=/abs/path]
    make boot-prune [BOOT_DIR=/abs/path] [PRUNE_ARGS=-n]
    tools/trunk-hc.sh GHC-ARG...
    tools/trunk-cabal.sh PROJECT-DIR WORK-DIR EXE-NAME [CABAL-ARG...]

Options come before the files. A path that starts with `-` is given
as `./-x`.

## Layout

Per module, `OUT` being compile's `--out` (or vhc-run's `--obj`):

    OUT/<unit>/<Module>.so      the Chez object (vfasl, D257)
    OUT/<unit>/<Module>.vbi     the backend interface (fasl)
    OUT/<unit>/<Module>.capi.c  the C stub, only with capi calls or
                                foreign exports

The names come from the .vcore header, not the path (`A.B` is
`A.B.so`, no subdirs). `object-path`, `iface-path` and `capi-path` in
`(vhc backend names)` build them.

The `.so` is compiled to `<Module>.so.fasl.tmp` (plain fasl), then
`vfasl-convert-file` makes the vfasl `<Module>.so.tmp` (compressed),
which is renamed. A vfasl object loads about 2x faster. Only `load`
it or copy its bytes: it can't be stripped or converted again. The
runtime's own objects (`build/obj`) stay plain fasl: Chez's library
manager reads a library object's first entry for its recompile-info
(in a vfasl file that is a vector), so with `compile-imported-libraries`
it would quietly recompile the library and write a plain object over
it (Note [Compiling the code] in `vhc/backend/main.sls`). A failed conversion is an internal (or i/o)
error of the file (exit 2).

## Names

A top-level binder `OCC` of module `M` in unit `U` is the Chez
variable `U:M.OCC`. `%` is the escape char: in the unit `%` is `%%`
and `:` is `%:`, in the module `%` is `%%`, in the occ `%` is `%%`
and `.` is `%.`. Spec §9.1 "Names" has the rules, `Note [Mangled
names]` in vhc/backend/names.sls the why. Examples:

    main:Main.five                          five of main:Main
    ghc-internal:GHC.Internal.Base.%.       the (.) of GHC.Internal.Base
    main:Main.five%t0                       code of the thunk of five
    main:Lib.Pair%rtd%6671491b290157fb      record type of the con Pair
                                            (the printed name has the uid)

In code: `top-symbol`/`decode-top`, `thunk-code-symbol`/
`decode-thunk-code`, `rtd-symbol`/`decode-rtd` (the rtd symbol is
`main:Lib.Pair%rtd`; the record's own uid adds the hash).

A name Chez can't read plain (a `#` inside, a space) needs bars:
`'|main:Main.f#|`, or `(string->symbol "main:Main.f#")`. Chez prints
it back as `main:Main.f\x23;`.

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

Files written, per module, as in Layout above. Each goes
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

A module with static forms (see Static forms below) also needs the
.vbi of `GHC.Internal.CString` and `GHC.Internal.StaticPtr`: the
float adds their extids before the imports are read.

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
codegen, chez (the compile and the vfasl conversion, which write the
.so), iface (reading and
cross-checking the imports' .vbi, a Core-only interface built for a
given module not compiled yet, building and writing the .vbi), driver
(the rest, dumps included). The header pre-reads are in the totals
only (read, driver). A file with a diag, or skipped, has no module
lines; its time is in the totals. A run with status 2 prints
no totals.

## iface

Prints the .vbi as text, one s-expression per line. A bad file is
exit 2 with the reader's message. The lines are the format line
`(vhc-iface 3)`, the iface line (unit, module, level, core hash,
runtime hash, capi flag), then each binder, tycon, ref and static
entry. A static entry is `(static #xK1 #xK2 "TOP")`: the 128-bit key
of one static form, as two 64-bit halves, and the binder that holds
its `StaticPtr` (Note [Static entries] in `vhc/chr/iface.chr`), one
per `$static:K` binder, in K order (see Static forms). The capi
flag is `#t` when the module has a C stub: capi calls or foreign
exports (see capi stubs and Foreign exports). A
.vbi of an older version is exit 2:
"vhc-backend: PATH: backend interface version 2, this vhc-backend
reads 3: compile the module again".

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

- A Haskell exception: MSG is `displayException`'s text when `base`
  is loaded, else the exception's message (`divide by zero`, `<<loop>>`,
  `Haskell exception` for a `raise#`). A placeholder payload (a
  symbol: a runtime raise whose `base` name is not loaded) gives the
  message too. A newline in MSG prints as `\n`, so each NAME stays one
  line. If displaying raises anything (a Haskell exception, a panic,
  a Chez error), MSG is the message: that raise is not shown.
- A Chez error: MSG is Chez's text.
- A panic (`stg_paniczh`, `stg_absentErrorzh`): `*** panic: MSG`.

After a raise vhc-run resets the Haskell state (the tool rule,
docs/runtime.md). Before that, for a Haskell exception, the thunks
the raise left under evaluation get the re-raise update: a later NAME
that shares one raises the same exception again, not `<<loop>>`.
After a Chez error or a panic it gets `<<loop>>`.

A thread that a NAME forks (M4) runs when the NAME's code yields. Its
raises don't reach the NAME's catcher: vhc-run sets
`base-exception-handler` before the first NAME, as `hs-main` does. A
Haskell exception nothing caught ends that thread, silently; a Chez
error or a panic there is `vhc-run: internal error: TEXT`, exit 2
(Note [Running] in `(vhc backend run)`). Threads still queued at the
end never run.

Limits, for cyclic and infinite values: a list prints 100 elements at
most, then `,...]` (a string: `"abc"...`); a NAME prints 10000 values
at most, then `...` ends the line.

Exit status: 0 ok. 1 printing some NAME raised (a panic too). 2 anything else, before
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

### vhc-run --main

Runs the program, as its executable would (D247). `--main` may come
anywhere among the options. The rest (or what follows `--`) are the
program's ARGs. argv is the `--core` path without `.vcore`, then the
ARGs: `Main.vcore` runs as `Main`, like `ghc Main.hs`'s executable.
The ARGs are re-encoded as UTF-8 from Chez's decoded command line, so
a byte that is not UTF-8 arrives as U+FFFD (GHC passes raw bytes).
A `+RTS … -RTS` block among the ARGs is the runtime's, as in the
executable (D254): `vhc-run --main --core Main.vcore -- a +RTS -s
-RTS` runs `main` with the ARG `a` and prints the `-s` report.

- `--native LIB`: a C library to load before `main` runs, after the
  modules (the package's `libvhc-<unit>.so`, from
  `tools/native-lib.sh`). Repeat it for several, loaded in order. A
  relative LIB is made absolute. Only with `--main`.
- `--trace`: also `load native LIB` for each LIB, after the module
  lines.

It runs `:Main.main` (GHC's `runMainIO main`, D195 (5)). That name
is always in unit `main`, whatever the unit of the `--core` module
(GHC's `rOOT_MAIN`): cabal compiles an exe in a unit of its own, such
as `hello-0.1-inplace-hello` (D251 (10)). It loads
the modules of NAMEs mode, and also the modules of the roots:
`runMainIO` and the names the runtime looks up (exception values,
`displayException` and its dictionary, `flushStdHandles`). The list
is `program-roots` in `(vhc backend roots)`. Then the static modules:
every `<unit>/<Module>.vbi` in the `--obj` dirs with a static entry
(the first dir wins), even if nothing refers to it, since its load
fills the static pointer table (D248). Checks before the program
runs, each exit 2:

- no `:Main.main` in the `--core` file: `PATH: no :Main.main in U:M
  (not a main module)`;
- a bad `.vbi` anywhere in the `--obj` dirs (the static scan reads
  them all): the reader's message; a dir it can't read: `DIR: can't
  read the directory`;
- a root's module missing: `no object for U:M (a runtime root)`;
- a root with no binder in its `.vbi`, or not bound after load:
  `unresolved external U:M.occ`;
- the NAMEs-mode checks, a missing or bad LIB, or a LIB that does not
  load (`LIB: load failed: TEXT`).

Then `hs-main` ((vhc runtime entry), docs/runtime.md) runs it and
the exit status is the program's: 0 when `main` returns, n for
`exitWith (ExitFailure n)`, 1 for an uncaught exception (`base`'s
`topHandler`, which flushes stdout first), 250 for an exception that
escapes `main` (no `runMainIO`), 2 for a panic or a Chez error
(`vhc-run: internal error: …`, after a flush of stdout). The usage
errors print the `--main` usage line once `--main` was seen.

`tests/run/core/main` has hand-written programs for each of these,
with a small TopHandler that buffers stdout (tests/run/core/README.md).

## vhc-link

    vhc-link [--obj DIR]... [--native LIB]... --out EXE [--] ROOT.vcore

Writes EXE, the development executable of the main program whose root
module is ROOT.vcore (§9.1, D86, D248). It loads the same modules as
`vhc-run --main`, with the same checks and messages (prefix
`vhc-link: `). It also loads them in its own process, as vhc-run
does, so an object that would not load in the exe (say one built
against another build of the runtime) is exit 2 now, not a Chez
error when the exe starts. Then it writes:

1. `#!S --script`. S is the Chez binary that runs vhc-link
   (`/proc/self/exe`, symlinks resolved). The line must be at most 255
   bytes, and S can't have a space, a tab or a newline (Linux's rules
   for `#!`), else exit 2;
2. the objects of the runtime's libraries, each after its imports;
3. the program's objects, in load order;
4. a trailer compiled at link time, `(hs-main (list LIB...) #f
   'main::Main.main (path-last (car (command-line))))`.

The objects are copied as they are: Chez's `load` skips the `#!` line
and reads every fasl object to the end of the file. The program's
objects are vfasl, the runtime's and the trailer plain fasl: each
entry says its kind, so they mix.

- `--obj DIR` (default `.`): as vhc-run's; the first DIR with the
  module wins.
- `--native LIB`: a C library the exe loads before `main`, after the
  modules, by its absolute path. Repeat it for several.
- `--out EXE`: written as `EXE.tmp`, made 755, then renamed. On a
  problem EXE is left as it was. Its directory must exist.

Exit status: 0 and nothing printed, or 2 with `vhc-link: MSG`. There
is no `--trace`.

The exe runs anywhere on this machine, from any cwd, while Chez and
the LIBs stay where they are. Its status is the program's, as with
`vhc-run --main`. Its messages, and the C prog name, use its own
basename (a renamed exe says its new name). A LIB that is gone is
`PROG: LIB: load failed: TEXT`, exit 2. If the runtime is rebuilt
after the link, the exe still runs: it holds its own copy of the
runtime's objects. Only a new Chez at another path breaks it (the
`#!` line): link again.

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
   root, the content of `$(BOOT_DIR)/stamps/ghc-internal` (it changes
   on every export), path, size and mtime of the `.so` files under
   `build/obj/vhc` and `build/gen`, and of the 11 `.vcore`). So `make build` after a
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

### After a plugin change

A new plugin `.so` (`make plugin` after a change in `plugin/`) can
change the exported Core, so the boot store is old until it is
exported again.

1. `tools/boot-export.sh verify` (and so `make boot-check`) says the
   package steps are stale: `boot-export: verify: ghc-internal is not
   up to date: an input changed (the stamp has another key)`. The
   steps' keys have the plugin's sha256. It builds nothing.
2. `make boot-export` runs the three package steps again (about 3 h;
   `genprim` and `configure` stay up to date).
3. `make run-check` compiles the 11 again, because the re-export
   rewrites the `.vcore` files and changes the key's export stamp
   (`$(BOOT_DIR)/stamps/ghc-internal`). A new plugin alone, with no
   re-export, does not.
4. `make extid-sweep` reads the store: every `vanilla` and `classop`
   extid must name a top binder of its defining module's `.vcore`. A
   `spec` copy name does not count (the backend can't resolve it
   yet). It prints each bad reference as `importer: unit module
   binder`, then a count, `extid-sweep: N bad references in M modules
   (...)`, and exits 1 if there is one (2 for a tool problem). It
   skips `GHC.Internal.Prim` (virtual) and `GHC.Internal.Magic.nospec`
   (wired in, no binder). A module that has only a `.error` file shows
   up as a bad reference too. Not in `make ci`. The store before the
   unfoldings were stripped has 52 bad references in 33 modules.

## trunk-build

`make trunk-build` compiles every package of the boot store with
`vhc-backend` (D249). Not in `make ci`. It needs the boot export; a
worktree passes the main checkout's, and its own obj dir:

    make trunk-build BOOT_DIR=/abs/main/build/boot TRUNK_OBJ=/abs/scratch/obj

Steps (`tools/trunk-build.ss CORE-DIR OBJ-DIR WORK-DIR`; the db is
`CORE-DIR/../db`). WORK-DIR is wiped first, so a WORK-DIR that is
the current dir, CORE-DIR, the store, OBJ-DIR or a dir above one of
them, or a dir inside the store or OBJ-DIR (links and `..` resolved),
is exit 2.

1. Read every `$(BOOT_DIR)/db/*.conf`: name, id, depends,
   include-dirs, exposed and hidden modules (a reexport, `M from
   unit:N`, is not a module of the package). A package with no module
   of its own (rts) has nothing to compile. Sort them so deps come
   first (ties by id). An unknown dep, a cycle or a bad conf is exit
   2, before any work.
2. Find each package's unit dir: `core/<id>`, else `core/<name>`
   (`ghc-internal`'s unit is its name). None is exit 2, and so is an
   id or name that is empty, `.`, `..` or has a `/`. Objects go to
   `$(TRUNK_OBJ)/<unit>` (default `$(BOOT_DIR)/obj`).
3. Remove a dir of `$(TRUNK_OBJ)` that is not a unit of the db and
   has a `trunk-build.stamp` whose `root` is this checkout (a unit
   whose id changed). Other such dirs stay, with a note. Plain files
   stay.
4. Per package, in order: skip it when a dep is not ok. Else export
   its overlays (see "Overlays" below), then compile it when stale, in
   one `vhc-backend compile --timings --out OBJ --iface-dir OBJ` over
   every `.vcore` of the unit dir (hidden modules too). Before the
   compile the stamps (`trunk-build.stamp`, `run-check.stamp`) and the
   old `.so` (not `libvhc-*.so`), `.vbi`, `.capi.c` and `.tmp` files
   go, so a module that fails has no old pair and no stray `.vbi`
   stays.
5. When the package is ok, build its C library when stale (see "C
   libraries" below).

A package is stale when `OBJ/<unit>/trunk-build.stamp` is missing or
is not the key followed by the output lines. The stamp is text, one
fact per line, so a diff says what changed:

    trunk-build 1
    root /abs/checkout
    runtime a6a8e0f532febb70
    backend <sha256> build/obj/vhc/backend/lower.so
    ...
    plugin none
    dep ghc-internal <sha256 of its stamp>
    vcore Fake.B store <sha256>
    vcore Fake.C overlay <sha256>
    error Fake.E <sha256>
    output Fake.B.so 30440 1796831234.512345678
    output Fake.B.vbi 1702 1796831234.498765432

`dep` lines chain: a rebuilt `ghc-internal` rebuilds `base`.
Hashes are of the content (`sha256sum`), so a `touch` of the store
rebuilds nothing, but `make build` after a backend or runtime change rebuilds
everything. A new plugin alone does not: the store doesn't change
(see "After a plugin change"). Only a package with an overlay has the
plugin's sha in its `plugin` line. The `output` lines are the size and
mtime of each `.so`, `.vbi` and `.capi.c`: a file that something else
rewrote, or a stub gone, makes the package stale. The stamp is written after a compile with
status 0 that gave every module its `.so` and `.vbi`.

A `<M>.error` in the store (a module the export could not write) is a
row with status `export`: the rest of the package compiles, but the
package is not ok, so its dependents are skipped. So is a module the
conf lists (exposed or hidden, not a reexport) that has neither a
`.vcore` nor a `.error`, with a note. GHC's virtual modules
(`GHC.Internal.Prim`, `GHC.Prim`) have no file and are left out.

It prints a module table, a package table and the totals:

    unit                  module                                         action    read  lower codegen   chez iface  status
    ghc-internal          GHC.Internal.CString                         compiled       1      0       0      2    12  ok
    ...
    unit                   modules   action    cpu ms   wall ms  rss MB  native  status
    ghc-internal                 3 compiled        23       133      52    none  ok
    fake-d                       1   reused         -         -       -   built  ok

Module status: ok, compile (no `.so` or `.vbi` after the compile),
export (a `.error`, or the overlay's export failed), skipped. Package
status: ok, export, compile (`vhc-backend` status 1, or a module with
no `.so` or `.vbi`: say, a header that names another unit), native
(`native-lib.sh` status 1), error (status 2, or a hook that wrote no
good `.vcore`), timeout, killed (a signal before the cap: an OOM kill
looks like this), skipped. Native: none, built, reused, failed,
removed (the package compiled but is not ok: its old library goes,
since its stubs are new), skipped. With no
`/usr/bin/time` the RSS is `-` (empty in the TSV). The rows are also in
`build/trunk-build/modules.tsv` (unit, module, source (`store` or
`overlay`), action, read, lower, codegen, chez, iface ms, status) and
`packages.tsv` (unit, id, modules, action, CPU ms, wall ms, peak RSS
MB, native, status). A compile's stdout and stderr are in
`build/trunk-build/<unit>.compile.out` and `.err`, an export's in
`<unit>.<M>.export.log`, native-lib's in `<unit>.native.out` and
`.err` (`seed.native.*` for the seed); the notes on stderr show the
first 20 lines.

The tool exits 0 all ok, 1 a failed row, 2 a tool problem
(`vhc-backend` status 2, a timeout or a kill included). Make fails on any
non-zero, so read the last line, `trunk-build: status N`.
`TRUNK_COMPILE_TIMEOUT` (7200 s) caps one package's compile,
`TRUNK_BUILD_TIMEOUT` (14400 s) the run.

`TRUNK_OBJ` and `RUN_CHECK_OBJ` default to the same dir, and the 11
are modules of `ghc-internal`. Neither tool reuses the other's files:
a trunk-build compile of `ghc-internal` deletes `run-check.stamp`, so
run-check compiles the 11 again; a run-check compile rewrites 22 files,
so their `output` lines change and trunk-build compiles `ghc-internal`
(and its dependents) again. Pass your own `TRUNK_OBJ` or
`RUN_CHECK_OBJ` to avoid the churn.

### Overlays

`overlay/<name>/<M>.hs` replaces module M of the package named name
(`VHC_OVERLAY_DIR`, default `overlay`; `""` turns them off). See
`overlay/README.md`. Before any work, exit 2 for an overlay dir that
names no package (or two, or one with no modules), a `.hs` whose
module is not in the store, or no hook.

Each run exports every overlay again with the hook
(`VHC_OVERLAY_EXPORT`, default `tools/overlay-export.sh`):

    BOOT_DIR=/abs/boot VHC_PLUGIN=/abs/plugin.so \
      sh HOOK OUTDIR UNIT NAME MODULE SRC DEP-ID...

OUTDIR is `build/trunk-build/overlay`; the hook must write
`OUTDIR/<UNIT>/<MODULE>.vcore`. That file is compiled instead of the
store's, and its sha and the plugin's go in the key. An overlay may
also replace a module the store has as `<M>.error`: then there is no
`export` row for it. Hook status 1:
an `export` row, the package is not compiled, status 1. No file, a
header with another unit or module, or another status: status 2.

`tools/overlay-export.sh` runs `ghc -c` with the flags of the store's
export (-O2, `-this-unit-id`, the boot db, the build dir's `.hi`
files, the cabal macros), plus the lines of
`overlay/<name>/ghc-options`. GHC writes only under OUTDIR. On the
store, a copy of a module's own source gives its `.vcore` byte for
byte for 474 of 481 modules. The other 7 modules have the same Core;
only their `extdecl`s are narrower. They reach a type defined through
an hs-boot cycle, which one-shot GHC sees as abstract. That is
harmless for the compile.

### C libraries

When a package is ok (compiled or reused) and has C (sources that
`native-lib.sh sources --pkg $(BOOT_DIR)/pkg/<name>` lists, or
`.capi.c` stubs in `OBJ/<unit>`), `tools/native-lib.sh` builds
`OBJ/<unit>/libvhc-<unit>.so` (see "The package's C library"). The
first one of a run builds the seed `OBJ/libvhcrts.so` first. Flags:
`--pkg` (and the `cbits/*.h` lines in the key) when `native-lib.sh
sources` lists a file, `-I` for the conf `include-dirs` of
the package and of all its deps (not rts), `--rts-include` the rts
conf's include dir.

Each has a stamp like the package's: `OBJ/libvhcrts.stamp` (the sha of
`vhcrts.c` and `native-lib.sh`, `cc`) and
`OBJ/<unit>/libvhc-<unit>.stamp`:

    native-lib 1
    seed <sha256 of libvhcrts.so>
    script <sha256 of native-lib.sh>
    cc cc
    rts-include /ghc/lib/rts-1.0.3/include
    pkg /abs/boot/pkg/ghc-internal
    include /abs/boot/pkg/ghc-internal/include
    c <sha256> /abs/boot/pkg/ghc-internal/cbits/...c
    h <sha256> /abs/boot/pkg/ghc-internal/include/HsBase.h
    capi <sha256> GHC.Internal.Foo.capi.c
    output libvhc-ghc-internal.so 812345 1796831234.5

A compile rewrites the stubs, so their content counts, not their time:
same stubs, no new library. The package stamp's output lines cover
the stubs too, so a stub changed or gone by hand makes the package
compile again. `CC` (default `cc`) picks the compiler. A package with
no C loses its old library, and so does a package that compiled but
is not ok (native `removed`): an old library with new stubs would
call the wrong wrapper. A failed build leaves no library and makes the
package `native` (status 1), but its dependents still compile: they
don't need it. A failed `native-lib.sh sources` run makes the package
`error` (or `timeout`, `killed`), and its library goes.

`make test` runs `tests/unit/trunk-build.ss`: a fake store with an
rts, a small `ghc-internal` (Types, Tuple, hidden CString), `fake-b`
and `fake-d` (Core in `tests/trunk-build`); overlays through a sh
stand-in for the hook (no GHC: `tests/overlay/README.md`); a `cbits`
file for `fake-d` when `cc` is on PATH.

## trunk-check

`make trunk-check` runs the programs of `tests/run/main` and
`tests/run/ghc` as real executables against the objects of `make
trunk-build` (D250, D269; the programs and their files are in
`tests/run/main/README.md` and `tests/run/ghc/README.md`). Program
names are unique across the two dirs: the work dirs are
`build/trunk-check/<lvl>/<P>`. Not in `make ci`. A worktree passes
the main checkout's store and the obj dir it built:

    make trunk-check BOOT_DIR=/abs/main/build/boot TRUNK_OBJ=/abs/scratch/obj

It does not run trunk-build, but it checks its work. Each package
with modules must have `$(TRUNK_OBJ)/<unit>/trunk-build.stamp`, and
the stamp must be the key trunk-build would compute now, then the
current output lines (the same code, in `(tests trunk)`). So a change
to the store, an overlay, the backend or the runtime (`make build`),
or a rewritten object, is exit 2: "run make trunk-build". Two parts
of the key are not checked: an overlay module's `vcore` line and the
`plugin` line are taken from the stamp, because checking them would
mean exporting the overlay again. Which modules have an overlay is
checked, so set `VHC_OVERLAY_DIR` as for trunk-build. A package whose
store export failed (a `.error` with no overlay, or a module of the
conf with no file) is exit 2 too: trunk-build can't fix it, so the
message says "fix the export or add an overlay".

Environment: `SCHEME`, `GHC`, `TIMEOUT`, `TRUNK_CHECK_KEEP`, `CC`,
and as for trunk-build `VHC_OVERLAY_DIR` and `VHC_PLUGIN` (default
`build/plugin/libvhc-export.so`).

Steps (`tools/trunk-check.ss CORE-DIR OBJ-DIR WORK-DIR`; the db is
`CORE-DIR/../db`). Exit 2 before any program, for:
- usage;
- a WORK-DIR that is or holds the current dir, CORE-DIR, its parent
  or OBJ-DIR, or is inside the store (`CORE-DIR/..`) or OBJ-DIR;
- no db or a bad one.
Then WORK-DIR is wiped, and exit 2 for:
- a failed store export, or a missing or stale package stamp
  (above);
- a missing or stale C library (below);
- no plugin (or an empty file); no GHC, or a GHC other than 9.14.1;
- bad program files in `tests/run/main` or `tests/run/ghc` (each
  problem starts with its dir).

For each level (`O0`, then `O1`), for each program P that runs at it,
`tests/run/main`'s first, in `build/trunk-check/<lvl>/<P>`. A program
runs at both levels, unless it has `P.levels` (one level per line).

1. Export: GHC with the plugin, the flags of `P.ghc-opts` (one per
   line), `-clear-package-db -package-db $(BOOT_DIR)/db` (the db the
   store was built from), into `out/`;
   GHC's own files go in `ghc/`. Exactly one `out/main/Main.vcore`,
   every `.vcore` in unit `main`, and no `.error`.
2. Compile: `vhc-backend compile --timings --out obj --iface-dir
   $(TRUNK_OBJ)` over all of `out/main/*.vcore`.
3. Link: when the compile wrote C stubs (`obj/<unit>/*.capi.c`), build
   them into `cstub/libvhc-main.so` (see "The program's C stubs").
   Then `vhc-link --obj obj --obj $(TRUNK_OBJ) --native LIB... --out
   P out/main/Main.vcore`, with the stub library as the first LIB.
   The program's own obj dir comes first, so one program's static
   roots stay out of another's link.
4. Run it in a fresh `cwd/`, as the README says (`env -i
   LC_ALL=C.UTF-8`, `.args`, `.stdin` through a pipe), stdout and
   stderr into `run/`. Compare stdout, then the exit status, then
   stderr, byte for byte. With the marker `P.ignore-stdout` (an empty
   file, in place of `P.stdout`), stdout is not compared.

The `--native` libraries come from the db, not from trunk-build's
`packages.tsv` (WORK-DIR is wiped on each run). For each package with
modules, deps first (trunk-build's order), a unit has C when
`$(TRUNK_OBJ)/<unit>` has a `.capi.c` stub or `native-lib.sh sources
--pkg $(BOOT_DIR)/pkg/<name>` lists a file. Such a unit must have
`$(TRUNK_OBJ)/<unit>/libvhc-<unit>.so`, and its stamp must be the key
trunk-build would compute now (same code; `CC` is in the key, so pass
the one trunk-build had). When there is a library, the seed
`$(TRUNK_OBJ)/libvhcrts.so` must be there with a current stamp. A unit
with no C gives no library. On the store: `ghc-internal`, then `base`
(`ghc-prim` has no C).

Caps: an export 120 s, a compile 120 s, a link 60 s, a run 60 s. The
stub library and vhc-link share the link's 60 s: the stubs get up to
59 s, vhc-link what they left (at least 1 s), and the link column is
the sum. On the store each takes under 1 s. `TRUNK_CHECK_TIMEOUT`
(91080 s) caps the whole run: enough for 253 rows (main's 70, batch
1's 38, batch 2's 85, batch 3's 18, batch 4's 20, batch 5's 12 and
batch 6's 10) where each step takes up to its cap.

It prints a table, a row as soon as it is done, then the summed
`timing-total` phases (CPU ms) and the peak RSS of the vhc-backend
and vhc-link runs:

    program             level  export  compile   link    run    MB  status
    Args                   O0     122       16    841    589    79  ok
    threadstatus-9333      O1     101       13    740    682    79  ok

export, link and run are wall ms; compile is the `timing-total` sum
(CPU ms); MB is the executable's size. The program column is as wide
as the longest name needs (at least 14). Status: ok, export (GHC
failed, not one `Main.vcore`, a `.vcore` not in unit `main`, or a
`.error`), compile, link (the stub library or vhc-link), diff
(stdout), run (the exit status or stderr). The notes say when a step
hit its cap (124 or 137). Each row's line also goes to
`build/trunk-check/programs.tsv` (program, level, export, compile,
link, run ms, size in bytes, status), and its notes (diffs, the first
lines of stderr) to stderr, as soon as the row is done. So a run that
is killed keeps what it did.

An ok row's executable is deleted: about 26 MB each, about 1.5 GB for
all. `TRUNK_CHECK_KEEP=1` keeps them:

    make trunk-check ... TRUNK_CHECK_KEEP=1
    ./build/trunk-check/O1/Hello/Hello
    ./build/trunk-check/O1/threadstatus-9333/threadstatus-9333

The tool exits 0 all ok, 1 a failed row, 2 a tool problem. Make fails
on any non-zero, so read the last line, `trunk-check: status N`.

`make test` (`tests/unit/run-main.ss`) only exports the programs of
both dirs (global db, no store), one of them into a path with a
space. It checks `tests/run/ghc/SOURCES.tsv`, and the markers and dir
rules on fake dirs. On a fake store it checks `stamp-problem` and
`native-libs` (stale stamps, an overlay, a failed export, stubs, the
seed, cbits), `main-stubs` and `build-main-stubs!` (with cc: no
stubs, no seed, a boot call with and without its library, a bad
stub), and the tool's exit 2 problems.
`tests/unit/run-main-ghc.ss` builds and runs both dirs with GHC
9.14.1 natively.

## trunk-hc

`tools/trunk-hc.sh` is a `ghc` for the trunk (D251). It takes GHC's
arguments and gives a VHC executable:

    BOOT_DIR=/abs/main/build/boot TRUNK_OBJ=/abs/scratch/obj \
      tools/trunk-hc.sh -O1 --make Main.hs -outputdir /tmp/o -o /tmp/prog
    /tmp/prog

Environment: `BOOT_DIR` (absolute; default `build/boot`), `TRUNK_OBJ`
(absolute; default `$BOOT_DIR/obj`), `VHC_PLUGIN` (absolute; default
`build/plugin/libvhc-export.so`), `VHC_OVERLAY_DIR` (as trunk-build's:
the store check reads which modules have an overlay), `GHC`, `SCHEME`
(the Chez of `make build`). `VHC_TRUNK_DB` (default `$BOOT_DIR/db`)
is for the tests only. trunk-hc sets `VHC_TRUNK_HC` for GHC; if it is
already set, exit 2 (`GHC` is trunk-hc itself, which would loop).
Needs `make build` and `make plugin`, and a current `make
trunk-build` in `TRUNK_OBJ`.

A build, with V the VHC dir (`-outputdir D`, else `-odir D`, gives
`D/vhc-trunk`; else `-o EXE` gives `EXE.vhc-trunk`; else the one
source `S.hs` gives `S.vhc-trunk`):

1. Check the store, as trunk-check does: every package stamp and C
   library must be current (`tools/trunk-native.ss`, which also gives
   the `--native` libraries). Else exit 2, "run make trunk-build" (or
   "fix the export or add an overlay" for a failed store export).
   About 0.3 s.
2. GHC with `-package-env - -clear-package-db -package-db
   $BOOT_DIR/db -no-link` and the plugin, then the user's arguments.
   Ours come first, so a user `+RTS` with no `-RTS` can't take them.
   The `.vcore` files go in `V/core/<unit>/`. GHC never links: its
   link would need the store's `libHS*.a`.
3. The root is the `.vcore` that defines `:Main.main`. None and an
   `-o`: GHC's own error ("Output was redirected with -o..."), exit 1.
   None and no `-o`: no link, as GHC. More than one: exit 2.
4. `vhc-backend compile --out V/obj --iface-dir $TRUNK_OBJ` over every
   `.vcore`, in one run.
5. When the compile wrote C stubs (`V/obj/<unit>/*.capi.c`), build
   them into `V/lib/libvhc-main.so` (`tools/trunk-native.ss --stubs`,
   see "The program's C stubs"). Then `vhc-link --obj V/obj --obj
   $TRUNK_OBJ --native LIB... --out EXE ROOT`, with the stub library
   as the first LIB, unless the user gave `-no-link`. EXE is `-o`,
   else `S`. The exe needs `V/lib` and `$TRUNK_OBJ` at run time. So
   two builds into one V (the same `-outputdir`) break the first
   exe's stubs: the second wipes `V/lib`. Give each program its own.

V holds a marker file, `.trunk-hc`. `V/core`, `V/obj`, `V/lib` and
`V/work` are wiped on each build, but only in a V with the marker:
an existing V without it is exit 2, and nothing is removed. stdout
is GHC's; our messages and the VHC tools' go to stderr. Exit 0 done;
1 GHC failed, a vhc-backend diag, or no Main with `-o`; 2 anything
else (bad usage, the store, a failed stub library, a vhc-link
failure). A GHC status above 128 is passed on.

Info flags (`--numeric-version`, `--info`, `--print-*`, ...) go to
GHC as they are, with no check. GHC's other modes (`--show-packages`,
`--backpack`, `-fno-code`, `-M`, `-E`, `--interactive`, ...) run GHC
with the boot db and no VHC step; the exit status is GHC's. GHC reads
its mode flags before the others, so trunk-hc does too: `-c` counts
even right after a flag that wants a value. Refused (exit 2): `@FILE`,
`-c`, `-unit`, `-working-dir`, `-l`, and GHC's other inputs and
objects (`.c .cc .cpp .cxx .m .mm .S .s .cmm .cmmcpp .hc .js .ll .bc
.C .M .lm_s .o .a .so`). A file with any other extension goes to
GHC's linker, so VHC drops it. A flag that takes its value as
the next argument (`-o`, `-package`, `-optc`, ... as GHC 9.14.1's
flag table says) has that value skipped, and so does all between
`+RTS` and `-RTS`.

How it differs from GHC (D251):
- the boot db replaces the global db, and there is no default package
  environment;
- `-outputdir` and `-odir` count only as separate arguments
  (`-odir d`, not `-odird` or `-odir=d`); with no `-o`, several
  sources and a Main, it asks for `-o`;
- the flags above are refused;
- the executable takes `+RTS … -RTS` with only `-s[<file>]`,
  `--info` and `-?` (D254): any other RTS option is an error, and
  every exe takes `-s<file>` as if linked with `-rtsopts`.
  `-rtsopts` and `-with-rtsopts` do nothing;
- `-dynamic`, `-prof` and Template Haskell fail;
- the C stubs get fewer of GHC's flags (D310 (11)): no `-iquote` for
  a module found through `-i`; no flags from `OPTIONS_GHC` or a cabal
  `ghc-options`; a relative path inside a `-optc` flag is read from
  the repo root (cc runs there), not the caller's dir; a value is
  passed as it is, where GHC drops one leading `=` and trims spaces
  (`-optc=-DX`, `-I=dir`); the `-optc` flags come before the include
  dirs, where GHC puts them last;
- a build is slower: GHC's own code generation, then ours.

As `BENCH_HC` for `make bench-build` (bench/README.md "For M2"): the
Makefile passes `SCHEME`, `BOOT_DIR`, `TRUNK_OBJ` and `VHC_PLUGIN`.
Only the ghc and compile-only shapes; the bench can't build a cabal
project this way (see "trunk-cabal" for a manual build). `bench-run`
works: the runner's `+RTS -s<file> -RTS` gives the report it reads
INIT from, and the build's `+RTS --info` probe gives the way `vhc`
(D254).

`make test` (`tests/unit/trunk-hc.ss`) runs the real GHC and plugin
against GHC's global db, with a fake `SCHEME` for the helper,
vhc-backend and vhc-link (the fake backend can write a stub, so the
`--stubs` call is checked too). The helper passes only on a real
store, so `make test` runs it only on its failures and on `--stubs`
with no stubs.

## trunk-cabal

`tools/trunk-cabal.sh` builds one executable of a cabal project for
the trunk (D251 (9)):

    BOOT_DIR=/abs/main/build/boot TRUNK_OBJ=/abs/scratch/obj \
      tools/trunk-cabal.sh tests/run/cabal/hello /tmp/w hello
    /tmp/w/hello

Usage: `trunk-cabal.sh PROJECT-DIR WORK-DIR EXE-NAME [CABAL-ARG...]`.
The CABAL-ARGs go to `cabal build` (say `-O0` or `-v2`). Environment:
as trunk-hc, plus `GHC_PKG` (default: the one next to `GHC`) and
`CABAL` (default `cabal`). `GHC` and `GHC_PKG` must be found as
absolute paths. `GHC` set to trunk-hc is exit 2.

All it writes goes in WORK-DIR, which holds the marker `.trunk-cabal`
(as trunk-hc's V: an existing dir without it is exit 2):

1. Wipe `dist`, `vhc`, `hc`, `cabal`, `store` and the old EXE-NAME
   (a failed run leaves no exe). So EXE-NAME can't be one of these,
   or `.trunk-cabal`: exit 2.
2. Check the store, as trunk-hc.
3. Write two shims in `hc/`: `ghc` runs GHC with `-clear-package-db
   -package-db $BOOT_DIR/db`, `ghc-pkg` runs ghc-pkg with
   `--global-package-db=$BOOT_DIR/db`. So the boot db is cabal's
   global db. cabal's own `--package-db` flags are not enough: a
   library fails at register.
4. In PROJECT-DIR: `cabal build --offline` with the shims, static,
   `-no-link` and the plugin, for `exe:EXE-NAME`. cabal gets
   `CABAL_DIR=WORK-DIR/cabal` (a config with no repository) and
   `--store-dir WORK-DIR/store`, so it never reads or writes
   `~/.cabal`. The `.vcore` files go in `vhc/core/<unit>/`: the
   library in `hello-0.1-inplace`, the exe in
   `hello-0.1-inplace-hello`.
5. The root, compile, C stubs and link as trunk-hc, into
   `WORK-DIR/EXE-NAME`. The stub library goes in `vhc/lib`; a stub of
   the project's library unit counts too.

stdout is cabal's. Exit 0 done; 1 cabal failed or a vhc-backend diag;
2 anything else, and no root or more than one. A cabal status above
128 is passed on.

Limits:
- dependencies are the boot packages only: a Hackage package built
  in the store would not get the plugin (M5);
- one exe per run;
- no `c-sources` or other C of the project: there is no C library per
  package yet (M5). The stubs vhc-backend writes (capi imports,
  foreign exports) are fine;
- no Template Haskell (M5, M9);
- static only: the store has no `.dyn_hi`;
- each run builds everything again, and cabal's compile and link
  calls both export the exe's modules.

`make test` (`tests/unit/trunk-cabal.ss`) builds `tests/run/cabal/hello`
with the real cabal, GHC and plugin against GHC's global db, and the
fake `SCHEME` of trunk-hc's test.

## The boot store

The tools above read these parts of `$(BOOT_DIR)` (§14 item 27):
`core/`, `db/`, `obj/`, `pkg/<name>/{cbits,include}`, in
`dist/*/build` the `.hi`, `.hi-boot`, `include/` and `autogen/`,
`gen/primops.txt` and `stamps/`. `boot-export.sh verify` also wants
each step's outputs (the `Setup` binaries, the `.a` files, one object
per package) and the dir `src/ghc-9.14.1`. `make boot-prune`
(`tools/boot-prune.sh`, D253) removes the rest that is big: the
contents of `src/ghc-9.14.1` when `src/.done` is a sha and the tarball
is kept (the dir stays; `boot-source` extracts it again), and the
other objects under `dist/*/build`: about 197 MB in all (168 MB of
tree, 29 MB of objects). It runs verify
before and after, and `PRUNE_ARGS=-n` only lists. The last line is
`boot-prune: status N`. It leaves symlinks
alone, and a killed run leaves `src/.prune-old`, which the next prune
removes. The tools' keys don't change. The human runs it, not agents.
After a prune, re-export with `make boot-export` (it runs
`boot-source` first), not with a `tools/boot-export.sh` step.

## dataToTag# at a type variable

`dataToTagSmall# @l @T x` and `dataToTagLarge#` give 0 when T's one
con is a transparent box (`I#`, `D#`, ...), as GHC: the box is the
field itself, so the tag can't be read from it. When T is a type
variable lowering can't tell, so it is always the prim (`data->tag`
on the forced value, D229). GHC gives 0 for any box. Here:

- a box whose field is a fixnum (`Int`, `Char`, a small `Word` or
  `IntN`) gives the field: `dataToTag# (I# 5)` is 5;
- any other box (`Double`, `Float`, an `Int#` or `Word#` out of
  fixnum range, `Addr#`, an unlifted field) makes `data->tag` raise.

Only the two wrappers of `GHC.Internal.PrimopWrappers` do this. A
type app headed by a variable (`f Int`) is still an internal error
("type arg with no tycon head"): GHC solves `DataToTag` only at a
concrete tycon, and the store has none. `tagToEnum#` at a type
variable is an internal error too (GHC rejects it). Note [Primops]
in `(vhc backend lower)`.

## Static forms

`static e` (GHC's StaticPointers) reaches the Core as
`makeStatic @a loc e`, an extid of
`GHC.Internal.StaticPtr.Internal`. Before anything else reads the
module, compile floats each such call, at any depth, to a new top
(`float-statics`, Note [Static forms] in `(vhc backend statics)`):

    $static:K = /\tvs. let LETS in
                  StaticPtr @a K1 K2
                    (StaticPtrInfo (unpackCString# "UNIT")
                                   (unpackCString# "MODULE") loc)
                    e

and the site becomes `$static:K @tvs`. As in GHC, the top is the
`StaticPtr` value itself, and the table holds it.

- K counts the forms of the module from 0: entries in module order,
  left to right, then the new tops (so a form inside e comes after
  all the others).
- tvs: every type binder in scope at the site (lams and alts), outer
  first.
- LETS: a copy of each local let group that `loc` and `e` use,
  transitively, in its original group and order (GHC accepts a free
  variable let-bound to something closed, GHC-88431, and floats the
  let with the form). The let also stays where it was. Core is pure,
  so the copy is safe; the binding may be evaluated twice. A copy is
  a second object, so code that relies on sharing (unsafePerformIO,
  pointer equality, StableName) can tell. Usually there is none.
  A strict let, `let !x = rhs` (a case with one DEFAULT alt in Core,
  also every variable binding under `Strict`), is copied as that case:
  forcing the new top evaluates rhs first, as the original does before
  the site (a lookup by key forces it too, without passing the site).
  Note [Closed local lets].
- The key is the FNV-1a 128 of `UNIT:MODULE:K` (UTF-8): K1 is its high
  64 bits, K2 the low ones, two `Word64#` literals. Not GHC's MD5.
- `$static:K` is a caf, not exported. Its .vbi gets a static entry
  (see iface). The float adds the extids of `unpackCString#` and of
  the two workers when they are missing.
- At load, the module puts each entry in the static pointer table:
  `(spt-insert! K1 K2 U:M.$static:K)`, after all its defines and
  patches. Only when the runtime exports `spt-insert!` (checked at
  compile time, like primops); without it nothing is emitted. The
  runtime side (`spt-insert!`, `hs_spt_lookup` and friends) is `(vhc
  runtime spt)` (`docs/runtime.md`).
- A module with static entries is a root of `vhc-run --main` and
  `vhc-link`, even when nothing refers to it (D248).
- Internal errors (exit 2): a free variable of `loc` or `e` bound by
  a lambda, an alt or a case that is no strict let, or by a let that
  needs one (the message names the form's variable). Also: an under-
  or over-applied or bare `makeStatic`; no extdecl for `StaticPtr` or
  `StaticPtrInfo`; a `makeStatic` that reaches lowering.
- The module now needs `GHC.Internal.CString`, which its header deps
  may not name, so the compile order may not put CString first. When
  CString is given in the same run but not compiled yet, its Core-only
  interface is used, as for any need the headers don't show.
- A diag in a new top ("unsupported in M2: …") is at the line of the
  entry the form came from.

## capi stubs

A `foreign import capi` call can't go to C directly: the label may
be a macro (`S_ISDIR`, `SEEK_END`), and only the header knows the
real prototype. Like GHC, compile writes a C wrapper per call shape,
and the Haskell side calls the wrapper with a plain ccall.

- Lowering turns each static capi call into a ccall of
  `vhc_capi_<zU>_<zM>_<K>`. zU and zM are the unit and the module,
  z-encoded as GHC does (`ghc-internal` is `ghczminternal`, `.` is
  `zi`, `_` is `zu`; no tuple case, and a leading digit stays), so
  the name is unique across units. K counts the module's entries
  from 0. One entry per distinct (label, header, function or value,
  arg reps, result rep): two calls of
  `write` share one, `fcntl` with 2 and 3 args gets two. The safety
  stays on the call, so a safe capi call runs between the
  scheduler's hooks (D306). Note [capi calls] in
  `(vhc backend lower)`, Note [capi names] in `(vhc backend names)`.
- A dynamic capi call is "unsupported in M2" (exit 1). A dynamic
  ccall lowers (see "Dynamic calls").
- A header that can't go inside `#include "…"` (empty, a `"`, a `\`,
  not printable ASCII) is "unsupported in M2" too, and so is a label
  that is not an ASCII C identifier (GHC also takes unicode letters,
  `.` and `@`).
- A stub whose bytes did not change is not written again, so its
  mtime stays. The C library must be rebuilt whenever a stub
  changes: K has no hash, so an old library would call the wrong
  wrapper with no error.
- compile writes `OUT/<unit>/<Module>.capi.c` with the wrappers
  and the export stubs (see Foreign exports), through a `.tmp` and a
  rename, as the `.so`. A module with no capi call and no foreign
  export gets no stub, and an old one is deleted. `--dump-ir` shows
  the entries as `(capi K LABEL HEADER ISFUN (REP …) RES)` lines.
- The file: a comment, `#define _GNU_SOURCE 1` inside `#ifndef
  _GNU_SOURCE … #endif` (HsBase.h needs it, and it must come before
  any system header), `#include <stdint.h>`, `#include <stdlib.h>`
  when there are exports,
  one `#include "H"` per distinct header, the `errorBelch` prototype
  when there are exports, then the wrappers and the export stubs. Types
  are `<stdint.h>` ones (`int32_t`, `uint64_t`, `void *` for `Addr#`
  and unlifted args, `float`, `double`), matching what `foreign-call`
  passes. A function is called with `a1 … an`, a value is read, and
  the result is cast to its type. No `HsFFI.h`, so no GHC include dir
  is needed unless a header asks for one (`HsBase.h` does). Note
  [capi stubs] in `(vhc backend capi)`.
- The .vbi's capi flag is `#t` when the module has a stub: a capi
  call or a foreign export.
- vhc-backend never runs cc. `tools/native-lib.sh` compiles the
  stubs into the unit's C library (see below). A program's own stubs
  go into a library of their own (see "The program's C stubs"):
  run-core's harness, trunk-check, trunk-hc and trunk-cabal build
  it; run-check doesn't (its programs have no FFI). Without that
  library the module still loads, but the first call of a stub raises Chez's
  `foreign-call: unresolved foreign symbol vhc_capi_…` (not a Haskell
  exception).

## The package's C library

`tools/native-lib.sh` builds `OUT/<unit>/libvhc-<unit>.so` and the C
seed `OUT/libvhcrts.so` (spec §5.5, D246). Linux only in M3.

    native-lib.sh seed -o OUT/libvhcrts.so
    native-lib.sh lib --seed OUT/libvhcrts.so [--pkg PKGDIR] [-I DIR]…
                  [--rts-include DIR] [--lib LIB.so]… [--cflag FLAG]…
                  -o OUT/<unit>/libvhc-<unit>.so [--] [FILE.c]…
    native-lib.sh sources --pkg PKGDIR

- `seed` compiles `vhc/runtime/c/vhcrts.c` with `-Wall -Wextra`, no
  `-Werror` (the unit test has it). OUT must be named `libvhcrts.so`
  (the SONAME).
- `lib` compiles `PKGDIR/cbits/*.c` (C order) and the FILE.c given
  (the unit's `.capi.c` stubs) with `cc -fPIC -O2
  -fno-strict-aliasing -include ghcversion.h`, as GHC does. Then it
  links with `-shared -Wl,--no-undefined -lm`, the seed by path
  (DT_NEEDED) and a RUNPATH (`--enable-new-dtags`) to the seed's
  absolute dir. That dir must not have `,`, `:` or `$`.
- Each `--lib` is linked the same way, before the seed: DT_NEEDED on
  its SONAME and a RUNPATH to its dir (same rules; it must be a file
  ending in `.so`, else exit 2). A program's stub library uses it to
  call into the boot libraries.
- Each `--cflag` goes to cc as it is, in order, before the include
  dirs.
- Include dirs, in order: `PKGDIR/include`, each `-I`, then GHC's rts
  dir: `--rts-include` (exit 2 if it is not a dir), else
  `${GHC_PKG:-ghc-pkg} field rts include-dirs` (exit 1 if that
  fails). For ghc-internal pass `-I
  $(BOOT_DIR)/dist/ghc-internal/build/include`; base has no C of its
  own, so give it no `--pkg` and both of ghc-internal's include dirs.
- `sources` prints the `cbits` files that `lib --pkg` compiles, one
  per line (trunk-build uses it to know if a package has C).
- Skipped by basename: `consUtils.c`, `Win32Utils.c`, `IOutils.c`,
  `DarwinUtils.c`, `Stack_c.c`, `RtsIface.c`, `gmp_wrappers.c`.
  `.cmm` is never looked at. C++ or assembly in `cbits/` is refused
  (exit 2).
- OUT is replaced by a rename only when everything worked, so a
  failed build leaves the old one, and no temp dir is left (also on
  HUP, INT, TERM). Each run rebuilds all. Quiet on success; exit 1
  when cc fails, 2 on a usage error.
- Only `seed_src` and `seed_link_setup` in the script know where the
  seed is and how it links.
- `tests/unit/native-lib.ss` runs it on a fake package (when cc is on
  PATH).
- `make trunk-build` runs it for each package with C, with a stamp
  (see "trunk-build", "C libraries").

## The program's C stubs

A program's capi wrappers and export stubs (`PROG-OBJ/<unit>/*.capi.c`,
unit `main`, and a cabal library's unit) need a library of their own
(D310). trunk-check, trunk-hc and trunk-cabal build it with
`build-main-stubs!` of `(tests run-main)` (Note [Program stubs]):

    native-lib.sh lib --seed OBJ/libvhcrts.so [--rts-include RTS]
      [-I DIR]… [--lib LIB]… [--cflag FLAG]… -o …/libvhc-main.so
      -- STUB…

- OBJ is `TRUNK_OBJ`. RTS is the boot db's rts include dir; the `-I`
  dirs are the include closure of each package with modules, deps
  first, no repeats; the `--lib`s are the boot libraries
  (`native-libs`). So a capi import of a boot package's C function
  resolves at load, as in GHC.
- The `--cflag`s are what GHC gives cc for a stub, as far as the
  tool knows it: `-iquote` for the source dirs (trunk-check: the
  program's dir and its `P/`; trunk-hc: the dir of each source on the
  command line), and in trunk-hc each `-I` dir and `-optc` flag.
  trunk-cabal gives none. GHC's `-D` goes only to CPP, so not here.
- The seed must be there with a current stamp: an export stub calls
  `errorBelch`.
- The library is the first `--native`, then the boot ones. It lives
  outside the obj dir and stays after the link, since the exe loads
  it by absolute path: `WORK-DIR/<lvl>/<P>/cstub/` (trunk-check),
  `V/lib/` (trunk-hc), `WORK-DIR/vhc/lib/` (trunk-cabal). It is
  deleted before each build and has no stamp.
- trunk-hc and trunk-cabal go through `tools/trunk-native.ss --stubs
  CORE-DIR OBJ-DIR WORK-DIR PROG-OBJ OUT.so [LIB…] [-- CFLAG…]`
  (`trunk_stubs` in `tools/trunk-lib.sh`; a shell glob first, so a
  program with no stubs pays nothing). It prints OUT.so (nothing with
  no stubs), exit 0, or the problem, exit 2. It checks no stamp: the
  caller has run the first form, which does. Cap 120 s.
- With no cc the library can't be built: trunk-check's row is
  `link`, trunk-hc and trunk-cabal exit 2.

## Dynamic calls

A `foreign import ccall "dynamic"` call is an fcall with target
`dynamic`. GHC has already unboxed the `FunPtr`, so the first arg is
its `Addr#`.

- Lowering keeps it as `prim (foreign ccall S dynamic ARGS RES)`,
  any safety. GHC's `$wccall` for it is an eta fun, the address
  first, as for a static call. A first flat arg rep that is not
  `addr` is "unsupported in M2: dynamic foreign call with no Addr#
  first arg" (only hand-written Core). The IR lint checks it too
  ("dynamic address"). A dynamic capi call and a dynamic primcall
  are unsupported.
- Codegen binds one `(define U:M.%dK (foreign-call-dynamic '(R …)
  'RES 'S))` per distinct (reps after the address, result, safety),
  K from 0 in first-use order. A safe and an unsafe call get two.
  The site is `(U:M.%dK ADDR A …)`. `--dump-scheme` shows the `%dK`
  defines after the `%fK` ones.
- The runtime makes the C procedure from the address at each call
  (docs/runtime.md, ffi). errno, the pinned rule and the safe-call
  hooks work as for a static call. A NULL `FunPtr` is undefined, as
  in GHC.

## Label literals

A label literal `&sym` (`(lit (label "sym" FOD))` in Core: GHC's
`foreign import ccall "&sym"`) is an `Addr#` atom, a `lit` in the IR.

- Codegen binds one `(define U:M.%lK (foreign-label "sym" 'data))`
  (or `'function`) per distinct (sym, FOD) of the module, K from 0 in
  first-use order. Each use is the call `(U:M.%lK)`. `--dump-scheme`
  shows them after the `%fK` and `%dK` defines.
- The address is found at the first use, not at load (docs/runtime.md,
  label literals): an `rts:` data entry (`RtsFlags`,
  `enabled_capabilities`), else the C symbol, else a Chez error
  "unresolved foreign symbol sym" at that use. So a module always
  loads, and a `--native` library loaded after it still serves the
  label.
- A top that holds a label (`finalizerFree = FunPtr &free`) is a caf,
  never a static con: a static con is built at load. The IR lint
  checks it (IR-G4).
- A foreign import wrapper's label (the `fwrapper` STRING) is not a
  `lit`. It becomes a `str` of the wrapper's signature string, which
  `rts:createAdjustor` reads (see Wrapper labels).

## Wrapper labels

A `foreign import ccall "wrapper"` binding is GHC's: `newStablePtr`,
then an unsafe ccall of `createAdjustor` with the C stub's label and
GHC's typestring. We have no stubs. Lowering turns the label into a
`str` of the signature string (`RUN ARG* > RES`, spec §8.7), made
from the `fwrapper` TYPE (Note [Wrapper signatures] and Note
[Foreign types] in (vhc backend lower-env)):

- `Int32 -> IO Int32` is `"io int32 > int32"`, `Double -> Double` is
  `"pure double > double"`, `IO ()` is `"io > void"`.
- `Bool` is `bool`, `Char` is `word32`, a box is its field's rep
  (`Ptr`, `FunPtr`, `StablePtr`: `addr`).
- Each string is made once, and goes in the module's strings at the
  label's place, as a string literal would. `--dump-ir` shows it as
  a `(str K BYTES)` line.
- A TYPE with no C type for some part is a diag (exit 1),
  "unsupported in M2: foreign import wrapper L: no C type for T". GHC
  checks the types, so only hand-written Core gets it.

The `createAdjustor` call is an ordinary ccall; at run time it calls
`rts:createAdjustor` (docs/runtime.md, callback).

## Foreign exports

A `foreign export ccall "foo" f :: T` is an `fexport` of the vcore,
on a binder `$fstable…` that GHC binds to `f`. Lowering makes one
entry of the IR module's `fexports` per `fexport`, in order, K its
position (Note [Foreign exports] in `(vhc backend lower)`):

- the C name, the C signature from T as for a wrapper (a rep, or
  `bool`; a `()` result is void), io (`IO t`) or pure, and the
  binder's var;
- `--dump-ir` shows it as `(fexport K CNAME (CTYPE …) RES IO BNDR)`,
  RES `#f` for void;
- a C name that is no ASCII C identifier or starts with `vhc_capi_`
  or `vhc_export_`, or a part of T with no C type, is a diag (exit 1)
  at the binder's line: "unsupported in M2: foreign export C name
  not an ASCII C identifier: N", "unsupported in M2: foreign export
  C name with a reserved prefix: N", "unsupported in M2: foreign
  export N: no C type for T";
- the IR lint checks it (IR-M2).

The stub gets, per export K, a slot and the C function (Note [Export
stubs] in `(vhc backend capi)`):

    int32_t (*vhc_export_main_FFI_0)(int32_t) = 0;

    int32_t vhc_twice(int32_t a1)
    {
      if (vhc_export_main_FFI_0 == 0) {
        errorBelch("%s: foreign export called before the Haskell side is loaded", "vhc_twice");
        exit(1);
      }
      return vhc_export_main_FFI_0(a1);
    }

The slot name is `vhc_export_<zU>_<zM>_<K>` (Note [capi names] in
`(vhc backend names)`). `errorBelch` is the seed's, so the library
must link the seed (`native-lib.sh lib --seed`). Codegen adds one
`(register-foreign-export! "SLOT" "CNAME" "SIG" U:M.x)` per export
at the end of the module, after the `spt-insert!`s, but only when
the runtime exports `register-foreign-export!`. SIG is the signature
string, as a wrapper's. A program's export stubs go into its own stub
library (see "The program's C stubs").

## Rep-polymorphic primop results

The result of a continuation-style primop (`catch#`, the `mask*#`
ops, `atomically#`, `catchRetry#`, `catchSTM#`, `keepAlive#`,
`annotateStack#`, `control0#`) has a rep variable. It is one value,
as GHC: GHC's return frames give back one word (primops.txt.pp,
"RuntimeRep polymorphism in continuation-style primops", #21868).
Zero-width parts don't count, so `(# State# s, Int# #)` is fine.

Lowering reads the result rep from the primop's TYPE and the type
args. Two non-zero values or more, like `catch#` at `(# Int#, Int#
#)`, is a diag (exit 1): "unsupported in M2: catch# with a result of
more than one value (#21868)". GHC calls this shape unsupported but
compiles it (at `-O0` it even runs), so VHC is stricter here. A rep
with a part it can't read yet (a rep variable) passes, and the IR
lint checks the let-values that binds it (IR-P7). `raise#`,
`raiseIO#`, `raiseDivZero#` and friends are not checked: they never
return, so any result is fine, also a rep variable in the tail of a
rep-polymorphic function (the shape of `GHC.Internal.Err.error`).
Note [One-value results] in `(vhc backend primops)`.

## Debug level

`--level 3` (default) is Chez's `optimize-level 3`: unchecked, fast.
`--level 2` is the checked build: a backend bug (a wrong cast, a bad
arity) is a Chez error, not a crash. It is a compile option, not a
vhc-run one. If the modules were compiled at level 2, vhc-run finds a
stale cross-module read of static data while loading ("unresolved
external", see vhc-run); at level 3 it is undefined behaviour. The
runtime is built at level 2 by the Makefile, so its inlined prims stay
checked even in level 3 code (docs/runtime.md "Inlining"). Use level 2
when something crashes, then compare with 3.

## Portable prims

The runtime has two bodies for its Chez internals (docs/runtime.md
"Variants"): internal (default) and portable (documented Chez only).
To use the portable one:

    make build VHC_PORTABLE_RTS=1

then compile your modules again and use the same `build/obj` dirs
everywhere. Objects are tied to one build of `(vhc runtime)`: after a
variant switch, or any runtime rebuild, rebuild with the same
`VHC_PORTABLE_RTS` value (a plain `make build` goes back to internal)
and compile again. A stale object fails at load (see vhc-run; in a
REPL: "compiled program requires a different compilation instance of
(vhc runtime)").

`make test` has a portable pass for the `rt-*` tests, only when the
build is internal. It builds just the runtime, in
`build/portable/{obj,gen}`. No program is compiled against it, so
don't use those dirs for a REPL.

## Scheme REPL

Compiled modules are plain Chez objects: load them in a REPL and call
things. The example is tests/run/core/arith; from the repo root, after
`make build`:

    bin/vhc-backend compile --out OUT tests/run/core/ghc-internal/types.vcore \
        tests/run/core/ghc-internal/tuple.vcore
    bin/vhc-backend compile --out OUT --iface-dir OUT \
        tests/run/core/arith/lib.vcore tests/run/core/arith/main.vcore

Start the Chez of `build/.toolchain` (the Makefile's `$(SCHEME)`) with
the Makefile's `LIBDIRS` (same in bin/launch.ss):

    YCHR_DIR=$(sed -n 's/^ychr dir: //p' build/.toolchain)
    scheme --libdirs ".::build/obj:build/gen:$YCHR_DIR/scheme::build/ychr-rt" \
           --libexts .sls

Then:

    > (import (vhc runtime))
    > (load "OUT/main/Lib.so")      ; deps first
    > (load "OUT/main/Main.so")
    > (whnf main:Main.five)         ; force a top-level thunk
    5
    > (define n (whnf main:Main.five))
    > (whnf (main:Lib.plus n n))    ; call a top-level function
    10

Notes:
- `N` is a box with one `Int#` field, so its REPL value is the raw
  number. `vhc-run` prints `five = N 5#`.
- Load order: deps first. `vhc-run --obj OUT --trace --core
  FILE.vcore` prints it (`load UNIT:MODULE SO` on stderr).
- A top-level thunk stays a thunk until forced: use `whnf`, exported
  by `(vhc runtime)`. A function takes its N args (values or thunks)
  and may return a thunk, so wrap the call in `whnf`. An unlifted
  value (`Int#`) is a raw number.
- A name not loaded: Chez says "variable X is not bound".
- A Haskell exception is a Chez condition: `(whnf main:Main.divZero)`
  prints `Exception: divide by zero`.
- To print Haskell values nicely use `vhc-run NAME`.
