# The Scheme-checker

The Scheme-checker reads the project's Scheme and checks it. It looks
for forms that are not in the subset, unbound names, type errors and
bad `match` forms. The rules are in spec §2.3. This file is the user
guide: how to run it, what it says, where the tests are.

## Run it

    make build            # first, or after any edit
    make check            # the checked set: typed list, then vhc/runtime untyped
    bin/vhc-check [OPTION...] PATH...

`bin/vhc-check` loads the objects in `build/` and never compiles to
disk (a source newer than its object is loaded in memory). After an
edit, run `make build`, or it may run old code (an edited `.chr` file
for sure). The same goes for `bin/vhc-core`, `bin/vhc-backend`,
`bin/vhc-run` and `bin/vhc-link`: the launchers load `bin/launch.ss`,
which sets the library paths.

`PATH` is a file or a directory. A directory gives every `*.sls` under
it. Options may come anywhere. The libraries a checked file imports are
found under the library roots and checked too.

Options:

- `--no-types`: syntax and scope only, no typing. The default is typed.
- `--max-type-errors N`: show at most N type diags per library (the
  first by position), then a warning `M more type errors not shown`.
  The default is 50. `0` means no cap: use it to count all the errors.
  N is digits only.
- `--stats`: timing lines on stdout (below).
- `--dump-ast`, `--dump-scope`, `--dump-groups`, `--dump-interface`:
  print what the checker found, on stdout, for the given libraries
  only. One dump at a time. Dumps are for debugging the checker and for
  tests. `--dump-interface` shows the type of each exported value and
  each record.
- `--schema-dir DIR`: where the generated schemas are. The default is
  `build/gen`, right for the repo.

Exit status:

- 0: no errors (warnings are fine);
- 1: errors in the checked code;
- 2: bad usage, a missing path, a file that can't be read or isn't
  UTF-8, a bad schema dir, a bad signature table, no build, or an
  internal error. A checker library missing from `build/` is a Chez
  error, status 255. (A missing project library in checked code is
  a normal diag: status 1.)

A dump doesn't change the status.

`--stats` prints timing lines on stdout, after any dump. One line per
library, in check order (chased ones too), then a total:

    stats PATH lines N front_ms N types_ms N match_ms N store N alloc_kb N
    stats-total units N typed N lines N front_ms N types_ms N match_ms N store_max N alloc_kb N run_ms N cpu_ms N gc_ms N

Fields are `key value` pairs, always in this order. What they mean:

- Times are wall clock, in ms, rounded down.
- `front_ms`: read, header, scope, AST, groups and facts. The first
  library that imports a library or schema pays for reading it (about
  200 ms for `(ychr generated checker)`).
- `types_ms`: the CHR session. `match_ms`: the match checks.
- `store`: alive constraints when the session ends, the told signature
  facts included (about 270 even for a tiny library). Not the peak.
- `alloc_kb`: KB allocated in the step's windows.
- `run_ms`, `cpu_ms`, `gc_ms`: the whole run up to the stats. `run_ms`
  well above `cpu_ms` means the machine was busy.

A `-` means the step didn't run (`--no-types`, errors, an import not
typed). On the total line only `store_max` can be `-` (nothing typed);
the sums are then 0.

Per-library times are noisy (a library can pay for a GC of the one
before): use the totals. Exit status and stderr are the same with or
without the flag. Spec D154 has the details.

## What it checks

Spec §2.3 has the rules. In short:

- **The closed subset.** Only the forms the spec lists are accepted:
  `define`, `lambda`, `case-lambda`, `let`, `let*`, `letrec`, named
  `let`, `let-values`, `let*-values`, `begin`, `if`, `cond`, `case`,
  `when`, `unless`, `and`, `or`, `set!` (not of an imported name or a
  record's name), `quote`, `quasiquote`, `assert`, `guard`,
  `parameterize`, `define-record-type` and `match`. Any other form
  (`do`, `define-syntax`, `delay`, `letrec*`, ...) is an error, never
  typed as a call. A name with no signature has no type: `no type for call/cc`.
  A binding may not reuse a syntax name (`else`, `_`, `values`,
  `error`, a constructor, ...). Names are resolved through the imports
  as R6RS does. A generated library is imported with `prefix` only.
- **Types and `opt`.** Types are inferred, Hindley-Milner style, one
  group of mutually recursive top-level definitions at a time, in
  YCHR. There is no overloading and no graduality: `number` is one
  type, `any` is opaque and `unsafe-cast` is the only way out. Locals
  are never generalized. `opt(t)` is a `t` or `#f`. It is built with
  `some` and `none`, and consumed by a test.
- **Refinement.** A test on a local variable `x : opt(t)` gives `x : t`
  where the test holds (`if`, `cond`, `when`, `assert`). Where a
  plain variable test fails, `x` is `#f` and its type doesn't change
  (`unless`, an `else` arm). `not` and `or` refine on the fail side. A
  variable that is `set!` anywhere is never refined. `[e => f]` passes
  the value of `e` to `f`. A test on anything that is not a variable
  is valid and refines nothing.
- **Records.** Schema types come from `.chr` files: constructors,
  accessors (`C-field` and `C-with-field` for types with one
  constructor only), `C?` and `T-type?`. A `define-record-type` is a
  private record (top level; `fields`, `sealed` and `nongenerative`
  only, each once): its field types come from how it is used in the
  library, and every record is in the library's interface. `parent` is
  only allowed with `--no-types` (no subtyping in the types): the
  parent must be a record of the same library, defined above. The
  runtime needs it for its thunk records.
- **`match` exhaustiveness.** `match` on a schema type, a list or a
  pair is checked for missing cases (the error shows an example of the
  missing value) and for redundant clauses and a redundant `else`.
  These diags count as type diags. `match` never tests `#f`, so a
  `match` on an `opt` is a type error: test the value first.

It does not check: partial primitives (`car` of an empty list, an index
out of range), the kinds of number, the trusted parts (the signature
tables, the `match` rule, schemas, CHR terms), the runtime, and what
hides behind `unsafe-cast`.

`make check` runs two checks. The typed one covers `checker/`,
`tests/sample/`, `vhc/chr/`, `vhc/core/`, `vhc/backend/`,
`vhc/std.sls` and `vhc/match.sls`. The list is `CHECK_TYPED` in the
Makefile: a new typed dir must be added there. The second one runs
`--no-types` on `vhc/runtime/`. In the typed list, `std.sls` and
`match.sls` are read, not checked. Like `(chezscheme)` and the
`(ychr ...)` libraries they are trusted: their types come from the
signature tables (`(vhc match)` is a form with its own rule,
`(ychr ground-types X)` comes from the schema). `(vhc runtime prims)`
(`vhc/runtime/prims.sls`, Chez internals) is trusted too: the checker
reads its header for the exports, never its body, and types them from
`checker/prims/vhc-runtime-prims.scm`. So runtime files can import it.
`(vhc runtime exception)` (`vhc/runtime/exception.sls`) is trusted the
same way, with `checker/prims/vhc-runtime-exception.scm`: it uses
`define-condition-type`, which is not in the subset. The umbrella
`(vhc runtime)` (`vhc/runtime.sls`) is trusted too: it only
re-exports the runtime for generated code, and a checked library
can't re-export. Its table, `checker/prims/vhc-runtime.scm`, has only
the names the tools use: `whnf`, `data->tag`, `force-field!`,
`force-car!`, `force-cdr!` and `value->number`, all for `vhc-run`'s
printer, `(vhc backend show)` (D218, D219): a checked
library may import it, but any other name is "no type for NAME". All
three are in the runtime list, and the checker drops them there, like
`std.sls` in the typed one.

## CI and make targets

The Core targets (the exporter plugin, `bin/vhc-core`, the boot export)
are explained in `docs/core.md`, the guide. The list below only names
the targets and variables.

- `make check`: the typed checker on `CHECK_TYPED`, then `--no-types`
  on `vhc/runtime/` and `vhc/runtime.sls` (`CHECK_RUNTIME`; the
  trusted `prims.sls`, `exception.sls` and `runtime.sls` are
  dropped). It must print nothing. `CHECK_FLAGS`
  goes to the typed run only.
- `make plugin`: builds the Core exporter plugin (`plugin/`, a GHC
  plugin) with cabal, offline, into `build/plugin/`, and puts the
  library at `build/plugin/libvhc-export.so`. Needs GHC 9.14.1 and
  cabal 3.16 or newer (`tools/check-tools.sh` checks; set `GHC` and
  `CABAL` to pick others). `make test` runs it first.
- Chez: exactly 10.4.1 (`tools/check-tools.sh` checks; set `SCHEME`
  to pick another). `tools/install-chez.sh 10.4.1 PREFIX` downloads,
  checks the sha256 and builds it into `PREFIX`. Then set
  `SCHEME=PREFIX/bin/scheme`, and put `PREFIX/bin` first on `PATH`:
  `bin/vhc-check` and `bin/vhc-core` use the first `scheme` on `PATH`
  when run directly, with no version check.
- `make test UPDATE_GOLDEN=1`: rewrites the Core goldens in
  `tests/core/golden` (use it with `TESTS=tests/unit/export.ss`). The
  fixture output is written to `build/test-core/out/<Fixture>/`.
- `make test` runs the `tests/unit/rt-*.ss` files twice: against the
  runtime variant of the build, then against the portable one, in
  `build/portable/`. `VHC_PORTABLE_RTS=1` builds the portable
  variant (then there is one pass). See `docs/runtime.md`.
- `bin/vhc-core check [--lint]|lint|print FILE...`: the Core reader,
  Lint and printer CLI (a launcher like `bin/vhc-check`, needs `make
  build`; its code, `(vhc core main)`, is in the checked set). See
  `tests/core/README.md`.
- `bin/vhc-backend`, `bin/vhc-run` and `bin/vhc-link` (launchers like
  `bin/vhc-core`, need `make build`): compile `.vcore` files to Chez
  objects, load and print or run a program, and write its
  executable. See `docs/backend.md`.
- `make run-check`: compiles the 11 primitive modules and runs the
  `tests/run/hs/` programs. Not in `ci`. Needs the boot store
  (`BOOT_DIR`) and GHC. `RUN_CHECK_OBJ` (default `$(BOOT_DIR)/obj`; a
  worktree passes its own scratch dir), `RUN_CHECK_TIMEOUT` (1800).
  See `docs/backend.md` ("run-check").
- `make extid-sweep`: reads every `.vcore` under `$(BOOT_DIR)/core`
  and checks that each `vanilla` and `classop` extid names a top
  binder of its defining module (not `nospec`, not a `spec` copy).
  Prints the bad references and a count; exits 1 if any. Not in `ci`.
  Run it after a re-export. Needs the export. The code is `tools/extid-sweep.ss`; see `docs/backend.md`
  ("After a plugin change").
- `make trunk-build`: compiles every package of the boot store into
  `TRUNK_OBJ` (default `$(BOOT_DIR)/obj`; a worktree passes the main
  `BOOT_DIR` and its own `TRUNK_OBJ`), then each package's C library.
  Only stale packages compile. Not in `ci`. Timeouts, in seconds:
  `TRUNK_BUILD_TIMEOUT` (14400, the run), `TRUNK_COMPILE_TIMEOUT`
  (7200, one package). The last line is `trunk-build: status N`. Run it
  after `make ci`, not before: `ci` makes the stamps stale. See
  `docs/backend.md` ("trunk-build").
- `make trunk-check`: exports, compiles, links and runs the programs
  of `tests/run/main` and `tests/run/ghc` at `-O0` and `-O1` (or the
  levels of `P.levels`) against `TRUNK_OBJ`, and compares their
  output. Needs `BOOT_DIR` (the store's `core` and `db`). Not in `ci`.
  It does not run `trunk-build`. `TRUNK_CHECK_TIMEOUT` (72360, the
  run); `TRUNK_CHECK_KEEP=1` keeps the executables of `ok`
  rows (else deleted, about 26 MB each). The last line is
  `trunk-check: status N`. See `docs/backend.md` ("trunk-check").
- `make boot-prune`: removes from `BOOT_DIR` what no tool reads (the
  `src` tree, and the objects under `dist/*/build` that verify
  doesn't check). `PRUNE_ARGS=-n` only lists them. It runs
  verify before and after, so it needs an up-to-date store. Not in
  `ci`. See `docs/backend.md` ("The boot store").
- `tools/trunk-hc.sh` and `tools/trunk-cabal.sh`: not make targets.
  The first takes GHC's arguments and gives a VHC executable; the
  second does the same for one executable of a cabal project. Both
  need `trunk-build`'s objects. See `docs/backend.md` ("trunk-hc",
  "trunk-cabal").
- `make gen-primops`: writes `vhc/backend/primop-table.sls`. Not in
  `ci`; reads `PRIMOPS_TXT` (default `$(BOOT_DIR)/gen/primops.txt`). See
  spec §7.3 ("Primop table").
- `make gen-vcore-fixtures`: rebuilds the `.vcore` fixtures from
  `tools/vcore-build.ss`. See `tests/lower/README.md`.
- The boot targets below share `BOOT_DIR` (default `build/boot`
  here). `BOOT_DIR`, `VHC_GHC_SRC` and `VHC_PLUGIN` follow one rule:
  absolute, with no space, quote, colon, semicolon or backslash (they
  go into the `-fplugin-library` string). The Makefile checks
  `BOOT_DIR` first; both scripts check all three with `check_path` in
  `tools/boot-lib.sh`. `make clean` deletes all of `build/`. A
  toolchain change deletes `build/` except `build/boot`,
  `build/bench/cabal` and `build/bench/out` (only those names: a
  `BOOT_DIR` elsewhere under `build/` goes). The boot steps'
  keys (GHC version, plugin sha, the scripts' sha, ...) say what runs
  again. Timeouts, in seconds: `BOOT_SOURCE_TIMEOUT`
  (900), `BOOT_EXPORT_TIMEOUT` (10800, all steps), `BOOT_CHECK_TIMEOUT`
  (1800, the verify and the check each).
- `make boot-check`: builds the plugin (`make plugin`, its sha is in
  the keys), then runs `tools/boot-export.sh verify`, which builds
  nothing: every step must be up to date (the same test as `STEP: up
  to date`), and each `core/<unit>` must have one file per module of
  `dist/<pkg>/vhc-modules`, no other file, and no other entry in
  `core/`. If verify fails it says why and the status is 2. Then it
  reads, prints, compares and lints every `.vcore` under
  `$(BOOT_DIR)/core`, one file at a time. `.error` files count as
  plugin errors. It prints a table per unit (modules, MB, lines, ms
  per step, diags, errors), then the first 50 diags on stderr, and
  writes `$(BOOT_DIR)/check/modules.tsv` and `diags.txt`. The tool
  exits 0 all ok, 1 a diag or an error, 2 a problem file (not UTF-8,
  no externals) or a tool problem. Make turns any non-zero into its
  own failure (2), so read the last line, `boot-check: status N`, or
  run `tools/boot-check.ss` directly. Not in `make ci`. Needs the
  export.
  The columns of `modules.tsv`: unit, module, bytes, lines, read ms,
  print ms, lint ms, diag count, status. Status is `ok`, `diag`,
  `problem` or `error`. An `error` row has the `.error` file's bytes
  and lines and times 0: for per-line numbers use `ok` and `diag` rows
  only. On exit 2 from the tool itself the output is partial. The code
  is `tools/boot-check.ss` and `(vhc core boot-check)`.
- `make boot-source`: gets the GHC 9.14.1 source release into
  `$(BOOT_DIR)/src` (`tools/boot-source.sh`; the pin is
  `tools/ghc-src-sha256`). `VHC_GHC_SRC` (make or environment) is a
  release tarball or an extracted tree. It is made absolute, then
  checked with the path rule above. With no stamp and no tarball in
  `src/` (and no `VHC_GHC_SRC`), the script downloads the pinned tarball with curl
  (34 MB; `GHC_SRC_URL` picks a mirror, the sha still applies) and keeps
  it in `src/`.
  - A tarball is checked against the pin and extracted to
    `src/ghc-9.14.1`. On a mismatch it exits 1 and extracts nothing. A
    bad download is deleted.
  - The stamp `src/.done` holds the sha (for a tree: `tree PATH`). A
    second run with a complete tree does nothing.
  - With a tree stamp and no `VHC_GHC_SRC`, the stamped tree is used
    again and the stamp stays. If the tree is gone or broken: exit 1,
    no download. To go back to the tarball, remove `src/.done`.
  - With a sha stamp, no `VHC_GHC_SRC` and no tarball in `src/`: exit 1,
    no download. Set `VHC_GHC_SRC` (a tarball or a tree), or remove
    `src/.done` to download.
  - A tree is used in place and never written. It must have
    `libraries/ghc-internal/configure`,
    `libraries/ghc-internal/include/HsBaseConfig.h.in` and
    `utils/genprimopcode/Lexer.hs`.
  - Not in `make ci`. The test uses a fake tarball and file://.
- `make boot-export`: `make plugin` and `boot-source`, then
  `tools/boot-export.sh all` (D173). It exports the three boot packages
  with the plugin into `$(BOOT_DIR)/core/<unit>`: `ghc-internal`,
  `ghc-prim-0.13.1-60a4` and `base-4.22.0.0-2cc2`, the installed GHC's
  ids (`<name>-<version>-<hash>`).
  - Steps, in order: `genprim` (genprimopcode, `PrimopWrappers.hs`,
    `Prim.hs`), `ghc-internal-configure`, `ghc-internal`, `ghc-prim`,
    `base`. Each package is copied to `pkg/`, configured with Cabal's
    `Setup` against `$(BOOT_DIR)/db` only, built with the plugin flags,
    and registered there. `ghc-prim` and `base` use a `defaultMain`
    `Setup` (`setup/ghc-prim`, `setup/base`).
  - After each package, the module files must match the registered
    modules by name (`GHC.Internal.Prim` has none; re-exports don't
    count). With `keep-going`, a `<Module>.error` stands for a module
    the plugin failed on.
  - Each step has a stamp. A rerun prints `STEP: up to date` for a
    step whose inputs did not change. A new plugin `.so` (by sha256)
    runs the three package steps again. After editing a source tree
    used in place, remove `$(BOOT_DIR)/stamps`.
  - `BOOT_STEP=ghc-prim` runs that step and what it needs.
    `BOOT_JOBS=N` sets `-j` (default 8). Logs and times are in
    `$(BOOT_DIR)/logs`.
  - `GHC_PKG` defaults to the `ghc-pkg` next to `$(GHC)` (same suffix:
    `ghc-9.14.1` gives `ghc-pkg-9.14.1`), else `ghc-pkg`. The script
    refuses a `ghc-pkg` whose `--version` is not GHC's version.
  - Not in `make ci`. The test uses a fake `ghc`, `ghc-pkg` and `Setup`.
- `make ci`: `build`, `plugin`, `test`, `check`. It is the check to
  keep green; the human makes the workflow job `ci` a required check
  on GitHub once it is green.
- `.github/workflows/ci.yml`: runs `make ci` on a push to `master` and
  on every pull request (fedora:43). YCHR is built from source at the
  commit in `tools/ychr-commit` with Fedora's GHC, cached by that
  commit. GHC 9.14.1 and cabal 3.16 for the plugin come from ghcup
  (pinned ghcup binary with a sha256 check, installed in
  `/opt/.ghcup`, cached by version, not on `PATH`; the
  workflow passes `GHC` and `CABAL` to make). No boot export in CI.
- `make bench-check`: times the typed checker against Chez compiling
  the same files. It is not in `make ci`: it is slow, and its numbers
  need an idle machine. It prints a report on stdout. Variables:
  `BENCH_RUNS` (default 5), `BENCH_PATHS` (default `CHECK_TYPED`), `BENCH_COMPILE=0` to skip
  the Chez compile. Scratch is in `build/bench`.
- `spikes/h5-checker/` is the scale spike: synthetic libraries of
  1k to 20k lines in six shapes, one process per file. It answers if
  the time grows linearly with the size of a library. Run it with
  `sh spikes/h5-checker/run.sh`; it writes only under
  `build/h5-scale`. Its method and results are in spec D155.

## Read a diag

    path:line:col: error: message
    path:line:col: note: message

A note belongs to the error before it. Warnings use `warning`. All diags
go to stderr, sorted by file, line and column. Diags at the same place
keep their order. On success nothing is printed.

One failed unification gives one error. For example:

    f.sls:7:20: error: this expression has type number, but string was expected

The position is the expression that doesn't fit. When a library has
many errors, only the first N type diags are shown (see
`--max-type-errors`); to see them all, use `--max-type-errors 0`.
The checker's own messages (bad usage, bad paths) are `vhc-check: ...`
lines.

A library with any front-end error (syntax, scope, imports) is not
typed, and neither is a library that imports it, or that is in an
import cycle. So its type errors don't show until the front-end errors
are fixed. A type error in an import does not stop the importer from
being typed.

## Add things

- **A primitive.** Add a signature to the table of its library:
  `checker/prims/chez.scm` for `(chezscheme)`, `std.scm` for
  `(vhc std)`, `ychr-runtime.scm`, `ychr-generated-checker.scm`,
  `vhc-runtime-prims.scm` for `(vhc runtime prims)`,
  `vhc-runtime-exception.scm` for `(vhc runtime exception)`. The
  format is in the Note at the top of `checker/sigs.sls` and in spec
  D137: `(NAME (PARAM ...) -> RESULT)`, `T *` for a rest argument,
  `a`...`z` for type variables, `(opaque NAME)` for a type with no
  structure, `(NAME : TYPE)` for a value. Two signatures of a name must
  not take the same argument count (a bad table is exit 2).
  `tests/unit/prims.ss` checks that each name in `chez.scm` is a Chez
  export and that Chez accepts every argument count in the table.
  There are no type predicates (`string?`, `list?`): use the
  `datum-...` readers of `(vhc std)`.
- **A schema.** Put a `.chr` file in the top `chr/` dir (shared), in
  `checker/`, or in a `chr/` dir under `tests/`. The file name is the
  module name and must be unique in the repo. `make build` generates `(ychr ground-types NAME)`. Import it with `prefix`
  only (no `only`, `except` or `rename`): `match` needs `C?` next to
  `C`.

## Tests

- Fixtures are in `tests/checker/`: `pass/` is accepted, `fail/` is
  rejected with the exact stderr in `NAME.expected`.
  `tests/checker/README.md` has the table from each diag code, and
  from each rule of spec §2.3, to the fixture that covers it.
  `tests/unit/fail-corpus.ss` checks that every code has a row and a
  fixture (`duplicate_library` is covered by unit tests).
- Unit tests of each part are in `tests/unit/`. `self-typing.ss` types
  the checker's own libraries.
- The sample compiler `tests/sample/` is checked code. Its README says
  where it uses each rule.
