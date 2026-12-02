# Core

Core is the compiler's input language, as System FC. A GHC plugin
exports it from GHC 9.14.1, and the Scheme side reads, prints and
lints it. This file is the user guide: how to run things, what they
say, where the tests are. The spec is the reference: §6, §6.1 (the
format, "Core Lint level 1") and D158 to D176.

## What it is

- **Core files**: one `.vcore` file per module, text, one entry per
  line. The format is in spec §6.1.
- **The exporter plugin** (`plugin/`): a GHC plugin. It writes a
  module's Core while GHC compiles it.
- **The reader and the printer** (`(vhc core ...)`): read the text,
  print it again. The text is canonical: `print(read(F))` is
  byte-identical to `F` (D160).
- **Lint 1**: scoping, counts of arguments, representations. It does
  not check types (that is later: Lint 2 in M5, Lint 3 in M7).
- **`bin/vhc-core`**: the command line for the reader, the printer and
  Lint.
- **The boot export**: the plugin run over `ghc-internal`, `ghc-prim`
  and `base`, then every file checked. Not in `make ci`.
- **The backend**: compiles `.vcore` files to Chez objects and runs
  them (`vhc-backend`, `vhc-run`). See docs/backend.md.

## Quick start

    make ci                           # build, plugin, test, check

Export one module by hand. Run it from the repo root, after `make
plugin`:

    ghc -package-env - --make -no-link -itests/core/hs \
      -outputdir build/hand/obj \
      "-fplugin-library=$PWD/build/plugin/libvhc-export.so;vhc-export;VHC.Export.Plugin;[\"$PWD/build/hand/out\",\"externals\"]" \
      -O1 tests/core/hs/Hello.hs

The file is `build/hand/out/main/Hello.vcore` (`<out>/<unit>/<Module>.vcore`).
The plugin path must be absolute (GHC dlopens it), with no space, quote,
colon, semicolon or backslash: it goes into one string, split on `;`.
The out dir may be relative (the fixtures pass one); here it is
absolute. `tests/core-util.sls` builds a line like it. Then:

    bin/vhc-core check --lint build/hand/out/main/Hello.vcore
    bin/vhc-core print build/hand/out/main/Hello.vcore
    bin/vhc-core print --pretty build/hand/out/main/Hello.vcore

`check --lint` prints `PATH: ok`. `print` writes the canonical text,
`--pretty` an indented layout for humans (never compared). Don't use
`--pretty` on big modules: its output grows with the square of the
nesting (3000 nested lets, 500 KB, give about 100 MB). The result
is the same as the golden `tests/core/golden/main/Hello.vcore`.

## The format in brief

Spec §6.1 has all of it. This is the short version.

A file is a list of entries, one per line, in this order: the format
line, the header, the type declarations, the externals, the class-op
marks, the bindings, the rules, the `spec` requests, the foreign
exports.

- **`(vhc-core 2)`**: line 1. `2` is the format version. A reader
  rejects another one. Version 1 (M1) had no `dictsel` entries.
- **`header`**: line 2. Unit, module, the effective flags (`-O` level
  and the flags on and off), the imported modules, the exports, and
  EXTERNALS (`#t` if the file has an externals section).
- **Type declarations**: `data`, `newtype`, `class` (a dictionary
  type), `family`, `axiom` (of a newtype or a family), `prim` (a
  primitive tycon: `Int#`, unboxed tuples and sums).
  `abstract` is a tycon seen through an hs-boot file, only inside an
  `extdecl` (D170).
- **Externals**: `extid` is the type of an external value, `extdecl`
  is the declaration of an external type. They make the file
  self-contained for Lint.
- **Class-op marks**: `(dictsel NAME CLASS N)`, one per selector of
  each class of the module: NAME selects field N of CLASS's
  constructor (superclasses first, then methods). It is GHC's
  `ClassOpId`. The backend finds selectors by it, not by the shape of
  their right-hand side. Imported selectors are `extid ... classop`.
- **Bindings**: `nonrec` and `rec`. There are no implicit bindings:
  wrappers, class selectors and record selectors are ordinary
  bindings. Each class selector also has a `dictsel` mark.
- **After the bindings**: `rule` (a rewrite rule), `spec` (a request
  from an imported `SPECIALISE`, D114/D168), `fexport` (a foreign
  export) and `fwrapper` (the label of a `wrapper` import).

Some points that surprise people:

- **Names.** `(e UNIT MODULE OCC)` is a top-level thing. `(l OCC N)`
  is a local one, `N` a serial per entry. GHC uniques are never
  printed, so editing one binding doesn't change the text of the
  others (D161).
- **Reps.** Every value binder has a rep: `lifted`, `unlifted`, `int`,
  `int8` ... `int64`, `word`, `word8` ... `word64`, `addr`, `float`,
  `double`, `zero`, `(tuple ...)`, `(sum
  ...)`. The plugin computes it from GHC's types.
- **`info`.** The inline pragma, the unfolding and its guidance. It is
  `#f` when everything is the default.
- **Coercions** are summaries: `(co ROLE FROM TO)`, no structure
  (D158).
- **Dropped or changed.** Ticks are dropped (D162). Join points are
  demoted to plain `let`s: nothing marks them (D91). The unfolding of
  `unsafeCoerce#` is not exported (D175).
- **Canonical text.** One entry per line, one space between elements,
  no indentation or comment, one LF at the end. The reader accepts
  this text only (D163).

An excerpt of `tests/core/golden/main/Hello.vcore` (the source is one
binding, `greeting = "hello"`). Long lines are cut with `...`:

    (vhc-core 2)
    (header "main" "Hello" (flags 1 ("-fcross-module-specialise" ...) ("-fexpose-all-unfoldings" ...)) ((dep "base-4.22.0.0-2cc2" "Prelude")) ((export nsvar (e "main" "Hello" "greeting"))) #t)
    (extid (e "ghc-internal" "GHC.Internal.CString" "unpackCString#") (arrow tt many (tcon (e "ghc-internal" "GHC.Internal.Prim" "Addr#")) (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tcon (e "ghc-internal" "GHC.Internal.Types" "Char")))) lifted vanilla)
    ...
    (extid (e "ghc-internal" "GHC.Internal.Types" "TrNameS") ... lifted worker)
    ...
    (extdecl (prim (e "ghc-internal" "GHC.Internal.Prim" "Addr#") () (tcon ... "TYPE" (tprom ... "AddrRep"))))
    ...
    (extdecl (data (e "ghc-internal" "GHC.Internal.Types" "Char") () ...))
    ...
    (nonrec (id (e "main" "Hello" "greeting") (tcon (e "ghc-internal" "GHC.Internal.Types" "List") (tcon (e "ghc-internal" "GHC.Internal.Types" "Char"))) lifted #f) (app (var (e "ghc-internal" "GHC.Internal.CString" "unpackCString#")) (lit (string #vu8(104 101 108 108 111)))))
    (nonrec (id (e "main" "Hello" "$trModule") ...) (app (var ... "Module") ...))

## The plugin

The code is in `plugin/` (a cabal package, `vhc-export`). `make plugin`
builds it offline into `build/plugin/` and puts the library at
`build/plugin/libvhc-export.so` (needs GHC 9.14.1 and cabal 3.16 or
newer; see `docs/checker.md`). `make test` runs it first. To change
the Haskell, read `docs/haskell-style.md`.

You give it to GHC with `-fplugin-library=SO;vhc-export;VHC.Export.Plugin;OPTIONS`.
`OPTIONS` is a Haskell list of strings:

    [OUTDIR, "externals"?, "verbose"?, "keep-going"?]

- `OUTDIR` comes first and is required (not empty). The fixtures pass a
  relative one.
- `"externals"`: write the externals section. Lint needs it. The
  fixtures and the boot export always use it.
- `"verbose"`: say on stderr how many join points were demoted.
- `"keep-going"`: a plugin error does not fail the module (D174). See
  below.
- An unknown or a repeated option fails the compile.

The boot export also passes `-fplugin-trustworthy`. The plugin makes
GHC mark every module unsafe, and `base`'s `Safe` modules could not
import `ghc-internal` without it. It doesn't change the Core (D173).
The fixtures don't need it.

`GHC.Internal.Prim` gets no file: GHC has no bindings for it.
`hs-boot` files get none either.

**Imported unfoldings.** Before GHC desugars a module, the plugin's
typecheck hook drops the unfolding of each imported id it uses
(`plugin/src/VHC/Export/Strip.hs`, Note [Imported unfoldings]). The
`.hi` unfoldings hold the other module's *optimized* Core, and GHC's
desugarer would inline it: a `$dm` body into an instance method, or a
CAF's body into a `case` on it. Then our Core would name binders like
`fromJust1` that no desugared Core has (spec 14 item 25). What GHC must
inline stays: `unsafeCoerce#`, `coerce`, primops, constructor workers
and wrappers, class-op selectors. So `-ddump-ds` of a module compiled
with the plugin is not plain GHC's (less inlining), and nor are its
`.o` and `.hi`. VHC never uses them.

**Plugin errors.** The plugin refuses what the format can't say. The
message is `vhc-export: MODULE: ...`, with the binder named (or, for a
newtype, the type, the constructor and the field). The main ones:

- a `VecRep` binder;
- a binder with a levity-polymorphic or unknown rep;
- a rep-polymorphic newtype;
- a rule on a local binder (a `SPECIALISE` of a `where` function);
- a `prim` or `javascript` foreign call or export;
- an imported `SPECIALISE` the plugin can't desugar;
- a kind that is not `TYPE` or `CONSTRAINT`;
- an `-O` level outside 0..2.

(A rep-polymorphic newtype gives the generic "its representation is not
known".)

Example (`tests/core/plugin-fail/VecRep.hs`):

    vhc-export: VecRep: f: x: a VecRep representation is not supported

Without `keep-going` the compile fails. With it, the plugin prints the
same line, writes it to `OUTDIR/UNIT/MODULE.error`, removes an old
`MODULE.vcore`, and GHC goes on, so one build lists all the errors
(D174). A module that works removes an old `.error`. A GHC error or a
GHC panic still fails the build.

**The one exception (D175).** `unsafeCoerce#` is a `RepPolyId`.
Its stub is `error "...not unfolded"`, and its compulsory unfolding
binds a variable `v :: a`, with `a :: TYPE r1`, and no rep can describe it. The
plugin exports the binder with `nounf` and drops that unfolding. GHC
inlines it at every use, so no other Core names it (the boot export has three
`export` lines for it, no `var`). Any other unknown rep is still an
error.

## bin/vhc-core

    bin/vhc-core check [--lint] FILE...    # read, print again, compare
    bin/vhc-core lint FILE...              # read and lint, no round trip
    bin/vhc-core print [--pretty] FILE...  # canonical (or pretty) text

It is a launcher like `bin/vhc-check`: run `make build` first.

- `check` writes `PATH: ok` for a good file. With `--lint` it lints
  the good ones too. A file with a BOM is ok (the BOM is dropped). D163 calls this a
  known deviation from §6.1's "no byte order mark": don't write one.
- A diag is `PATH:LINE:COL: error: MESSAGE` on stderr, lowercase, no
  final period. Example:

      tests/core/lint/fail/arity-coarg-let.vcore:19:189: error: coarg outside an argument position

- At most 20 diags per file (the first found, sorted by line and
  column).
- With `lint`, the column is the canonical text's: the file's only if
  the file is canonical. `check --lint` checks that.

Exit status:

- 0: no diag;
- 1: a diag in some file;
- 2: bad usage, a missing file or a directory, a file that can't be
  read or is not UTF-8, a file with no externals section (when
  linting), or an internal error. A `vhc-core:` line says which. A bad
  file is found before anything is printed. A file with no externals
  section is different: it gets one message in file order, the others
  are still linted, and the status is 2 at the end.

## Lint 1

Spec §6.1, "Core Lint level 1" (D159, D171). It reads one module and
its externals. In short:

1. **Names.** A name is declared once, in one of three spaces: values,
   type-level names, constructors.
2. **Scoping.** Every `var` and `tv` is bound, with the scope rules of
   the spec. Every `tcon`, `tprom`, `acon`, `dfun` and axiom names a
   declaration. `fexport` and `fwrapper` name things of the module.
   `dictsel` names a selector of a class of the module: a top-level
   binder with a selector type, a field that exists, one mark each.
3. **Positions.** `tyarg` and `coarg` only as arguments (`coarg` also
   as a body or an alternative's right-hand side, D172). The type and
   value arguments of a call follow its type's `forall`s and `arrow`s.
   Workers, primops and `fcall`s are counted: no over-application,
   except after a bare `tv` result.
4. **Alternatives.** `default` first, the others strictly increasing,
   the `acon` fits the case binder's type, its binders fit the
   constructor, an `alit` has a `default`.
5. **Representations.** Literal reps, the reps of alternative binders,
   the case binder against the scrutinee, `rec` binders `lifted`, a
   local `nonrec` binder that is not `lifted` and not `zero` is not
   bound to a lambda.

It does **not** check: the types of arguments, results, scrutinees and
alternatives (Lint 2, M5); coercion endpoints (Lint 3, M7);
multiplicities; kinds; the header's exports and deps; a rule's or
`spec`'s head; the worker and wrapper names of constructors; uses of a
`type data` worker; an application whose head is not a `var` or
`fcall`; an unapplied worker or primop. The
rule list with the id of each fixture is in `tests/core/README.md`
(`lint/`).

## The boot export

The boot export runs the plugin over the three boot packages, then
`boot-check` reads, prints, compares and lints every file. It is the
test for what fixtures can't reach. Not in `make ci` (CI has no
export). This is the guide: what to run and what you get.

    make boot-source        # get the GHC 9.14.1 source into $(BOOT_DIR)/src
    make boot-export        # make plugin, boot-source, then the export
    make boot-check         # verify, then read, print, compare and lint

`make boot-check` needs the export. Against an export that exists (here
the one in this checkout):

    make boot-check BOOT_DIR=$PWD/build/boot

It ends with `boot-check: status N`. Make fails on any non-zero (as
2), so read that line.

### Variables

- `BOOT_DIR`: where everything goes. Default `build/boot` here.
  Absolute, no space, quote, colon, semicolon or backslash.
- `VHC_GHC_SRC`: the source. A release tarball (`.tar.xz`) or an
  extracted tree. With no `VHC_GHC_SRC`, `boot-source` downloads the
  pinned tarball (34 MB, `curl`) only if there is no stamp at all (see
  "The source").
- `VHC_PLUGIN`: the plugin `.so`. Not a make variable (the recipes set
  it): it matters only when you run `tools/boot-export.sh` directly.
  Same path rule.
- `GHC`, `CABAL`, `GHC_PKG`: the tools. `GHC_PKG` defaults to the
  `ghc-pkg` next to `GHC`, and must say the same version.
- `BOOT_JOBS=N`: `Setup build -j` (default 8). `BOOT_STEP=ghc-prim`:
  run that step and what it needs (default `all`).
- Timeouts, seconds: `BOOT_SOURCE_TIMEOUT` (900), `BOOT_EXPORT_TIMEOUT`
  (10800, all steps), `BOOT_CHECK_TIMEOUT` (1800, verify and check
  each).

### The source

- With a **tarball**: its sha256 is checked against `tools/ghc-src-sha256`
  and it is extracted to `src/ghc-9.14.1`. The stamp `src/.done` holds
  the sha.
- With a **tree**: it is used in place and never written. The stamp
  holds `tree PATH`.
- With a tree stamp and no `VHC_GHC_SRC`, `boot-source` uses the stamped
  tree again, says so, and leaves the stamp (so no step runs again). If
  the tree is gone it exits 1, with no download.
- To go back to the tarball: remove `$(BOOT_DIR)/src/.done`.
- **Keep the tarball outside `build/`.** Pass it as `VHC_GHC_SRC` every
  time, or keep a copy in `src/`. With a sha stamp and no tarball in
  `src/`, a plain run exits 1 and does not download, even if the tree is
  complete. Set `VHC_GHC_SRC` (a tarball or a tree), or remove
  `$(BOOT_DIR)/src/.done` to download.

### Store layout

`BOOT_DIR` has:

| Dir | What |
|---|---|
| `core/<unit>/` | the output: one `.vcore` per module (`.error` with `keep-going`) |
| `src/` | the source: stamp `.done`, the tree `ghc-9.14.1`, maybe the tarball |
| `gen/` | genprimopcode, `primops.txt`, `PrimopWrappers.hs`, `Prim.hs` |
| `pkg/`, `setup/` | a copy of each package, and its `Setup` |
| `dist/<pkg>/` | Cabal's build dir, `vhc-modules` (the registered modules) |
| `db/` | a package db with `rts` and the three packages |
| `stamps/`, `logs/` | one stamp per step; `STEP.log` and `STEP.time` (wall, max RSS) |
| `check/` | `boot-check`'s `modules.tsv` and `diags.txt` |
| `obj/` | `make run-check`'s objects of the 11 (default `RUN_CHECK_OBJ`; `docs/backend.md`) |

### Units and modules

| Unit (dir in `core/`) | Modules |
|---|---|
| `ghc-internal` | 266 (267 minus `GHC.Internal.Prim`, which gets no file) |
| `ghc-prim-0.13.1-60a4` | 1 |
| `base-4.22.0.0-2cc2` | 241 |

The `ghc-prim` and `base` ids are the installed GHC's. `ghc-internal`
is the unit string; its registered id is `ghc-internal-9.1401.0-20f5`
(D173). The steps are `genprim`,
`ghc-internal-configure`, `ghc-internal`, `ghc-prim`, `base`. After each
package, the files must match the modules Cabal registered. A step with
a current stamp says `STEP: up to date`. A new plugin `.so` runs the
three package steps again. After you edit a tree used in place, remove
`$(BOOT_DIR)/stamps`.

### What boot-check prints

A table per unit (modules, MB, lines, ms per step, diags, errors), the
first 50 diags on stderr, and two files in `check/`: `modules.tsv`
(unit, module, bytes, lines, read ms, print ms, lint ms, diag count,
status; status is `ok`, `diag`, `problem` or `error`) and `diags.txt`.
`.error` files count as errors. The exit status:

- 0: every file is ok;
- 1: a diag or an `.error`;
- 2: a problem file (not UTF-8, no externals), a failed verify, or a
  tool problem.

The table of this checkout's export:

    unit                   modules     MB    lines  read ms  print ms  lint ms  diags  errors
    base-4.22.0.0-2cc2         241   31.0    11548    356.8     303.9     98.8      0       0
    ghc-internal               266  326.9    68347   4139.3    3324.9   1230.7      0       0
    ghc-prim-0.13.1-60a4         1    0.0       16      0.1       0.0      0.0      0       0
    total                      508  358.0    79911   4496.3    3628.9   1329.6      0       0

### Worktrees and clean

A worktree can share the main checkout's export: pass
`BOOT_DIR=/abs/path/of/main/build/boot` to every boot target. Take care
when the worktree's plugin `.so` differs from the one that made the
export (the plugin's sha is in the step keys). `make boot-check` then
fails the verify (status 2) and runs nothing again. `make boot-export`
rebuilds the main checkout's shared export. `make clean` deletes all of `build/`. A change of toolchain
deletes `build/` except `build/boot` and the bench suite's
`build/bench/cabal` and `build/bench/out`. A `BOOT_DIR` under `build/`
with another name goes too.

### Time and size

Sandbox numbers (24 cores, 62 GB, `-j8`), good only to compare (D117,
D176). Method and tables: `spikes/boot-export/README.md`.

- Export, all steps: about 195 s wall (ghc-internal 158 s, peak RSS 3
  GB). A rerun with all stamps current: 0.4 s.
- The plugin doubles the ghc-internal build (2.06 times the wall).
- Core: 358 MB of text (359 MB on disk) in 508 files. `GHC.Internal.Classes`
  (104 MB) and two more big modules are 51.5% of it. All of `BOOT_DIR`: about 685 MB, and
  about 28 MB more for `obj/` once `make run-check` has run.
- `boot-check`: about 13 s, 1.9 GB peak RSS.
- The human's reference run (one run, D176) took about 1.6 times as long:
  export 317 s, against 195 s here; about the same memory.

## Tests

The tests are in `tests/core/`. `tests/core/README.md` has every
fixture, the table of where each construct is used, and the rules of
each directory.

- `hs/*.hs`: the fixtures. Each is compiled with the plugin, and every
  `.vcore` is compared byte for byte with `golden/<unit>/<Module>.vcore`.
  Then `bin/vhc-core check --lint` runs on all outputs. A first line
  `-- vhc: -O1` sets the flags (default `-O1`).
- `sexp/pass`, `sexp/fail`: hand-written files for the reader and the
  printer. A fail file has a `.expected` with the exact stderr.
- `lint/pass`, `lint/fail`: the same for Lint 1.
- `plugin-fail/`: modules the plugin must reject, with the message.
- `plugin-skip/`: `Prim.hs` (skipped as `GHC.Internal.Prim`) and
  `UnsafeCoerce.hs` (the `RepPolyId` case, D175).

Run:

    make test TESTS=tests/unit/export.ss                    # the fixtures
    make test TESTS=tests/unit/export.ss UPDATE_GOLDEN=1    # rewrite the goldens

Read the golden diff before you commit: it is the real change.

**Add a fixture:**

1. Write `tests/core/hs/Name.hs`. The name is a module name. Put helper
   modules in a subdirectory (`hs/Name/Lib.hs`). Add `-- vhc: -O0` (or
   other flags) on the first line if you need them.
2. `make test TESTS=tests/unit/export.ss UPDATE_GOLDEN=1`. It writes
   `golden/main/Name.vcore` (and the helpers').
3. Read the new golden. Check the interesting lines against GHC's
   dumps (`tests/core/README.md` has the commands).
4. Add a note in "Fixtures" of `tests/core/README.md`, and the rows of
   the constructs it covers in "Where each construct is used".
5. If `tests/unit/export.ss` needs a check on it (a count, a line), add
   one.
6. `make ci`.

## When something fails

- **A plugin error** (`vhc-export: MODULE: ...`). Look at the binder it
  names. The cases are in "The plugin" above. In the boot export, the
  `.error` files are in `core/<unit>/`; `make boot-check` lists them
  (the tool's status is 1; make exits 2, so read `boot-check: status N`).
- **`boot-check: status 1`**: a diag or an `.error`. Read
  `check/diags.txt` and the `diag` and `error` rows of `modules.tsv`.
  A diag line is `path:line:col: error: message`: the path is a
  `.vcore` under `core/`.
- **`boot-check: status 2`**: a problem file or a tool problem, or the
  verify failed. The first message says which. Read it above the table (a failed verify prints no table).
- **A failed verify** (`boot-export: verify: ...`): a step is not up to
  date, or a `core/<unit>` has a missing or extra file. Run `make
  boot-export` again. After you edited a tree used in place, remove
  `$(BOOT_DIR)/stamps` first.
- **A stale stamp**: a step that should run says `up to date`, or the
  other way round. The stamp key has the GHC version, the plugin's
  sha, the scripts' sha and the source id. Remove the stamp of the
  step (`$(BOOT_DIR)/stamps/STEP`) to force it. In tree mode the key has
  the tree's path, not its files.
- **`vhc-core` says `no externals section`**: the file was exported
  without the `"externals"` option. Export it again with it.
- **A diag in a golden** after you change the plugin: run the export
  tests, read the golden diff, and decide if the plugin or Lint is
  wrong. Don't rewrite goldens to hide a diag.
