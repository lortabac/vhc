# Core fixtures

Haskell fixtures for the Core exporter, and the Core we expect from
them. `tests/unit/export.ss` runs them as part of `make test`.

## Layout

- `hs/*.hs`: the fixtures. Every top-level file is one fixture. The
  name must look like a module name (`[A-Z][A-Za-z0-9_]*`): any other
  top-level `.hs` file fails the test, except dotfiles (editor lock
  files), which are skipped.
  Files in subdirectories (`hs/A/B.hs`) are helpers: they are compiled
  only when a fixture imports them.
- `golden/<unit>/<Module>.vcore`: the expected Core of module
  `<Module>` of unit `<unit>`. The unit is `main` unless the fixture
  sets `-this-unit-id`. Dots in module names are kept (`A.B.vcore`).

## What the test does

For each fixture it runs GHC with the plugin (`--make`, no link) and
compares every `.vcore` the compile wrote, helpers included, with the
golden at the same relative path. The comparison is byte for byte. On
a mismatch it prints the line and column of the first difference and a
`diff -u`. A missing golden and a golden that no fixture produces are
failures. If two fixtures give different Core for the same module, the
test fails too (and no golden is written for that module): give the
helper's users the same flags. If a fixture has a bad first line or
GHC fails on it, that fixture fails and the others still run.

The output is in `build/test-core/out/<Fixture>/<unit>/<Module>.vcore`
and the objects in `build/test-core/obj/<Fixture>/`. The test removes
`build/test-core` at the start.

## First line

A fixture can start with `-- vhc:` and GHC flags:

    -- vhc: -O1
    -- vhc: -O0 -fno-full-laziness

- At most one of `-O0`, `-O1`, `-O2`. The default is `-O1`. A bare
  `-O` is an error.
- The harness puts the level first and the other flags after it, in
  the order written (`-O1` turns on flags that an earlier `-fno-...`
  turned off).
- Flags may use only `A-Za-z0-9_=.,:+/-`. The harness owns
  `-fplugin*`, `-outputdir`, `-odir`, `-hidir`, `-dumpdir`, `-stubdir`,
  `-hiedir`, `-tmpdir`, `-package-env*`, `-o`, `-c`, `--make`,
  `-no-link`, `-i` and `-i<dir>`: they are errors. (`-ignore-*` and
  `-include-*` are allowed.)
- The line must start with `-- vhc:` (a BOM at the start and a CR at
  the end are ignored). A first line that starts with `--` and has
  `vhc` in it, in any case, but does not start with `-- vhc:` is an
  error, so a typo can't fall back to `-O1`.
- Only the first line of the root file counts. Helpers get the flags
  of the fixture that imports them; a helper that needs its own flags
  uses `OPTIONS_GHC`.

To test the same code at two levels, use two files with different
module names.

## Regenerate the goldens

    make test TESTS=tests/unit/export.ss UPDATE_GOLDEN=1

It creates and rewrites goldens, and deletes goldens that no fixture
produces (only if GHC succeeded for every fixture). It prints a line
at the start. Only the make command line turns it on: an
`UPDATE_GOLDEN` in the environment is ignored. Read the golden diff
before you commit: it is the real change.

## sexp/

Hand-written `.vcore` files for the reader (`tests/unit/core-read.ss`)
and the printer (`tests/unit/core-print.ss`, `core-pretty.ss`). The
schema-driven test of both, `tests/unit/core-conform.ss`, makes its
own samples and uses no file here.
`sexp/pass/` files must read with no diag, and must be canonical:
printing what was read gives the file back, byte for byte. They are
plausible but not Lint-clean: kinds use the `Type`/`Constraint`
synonyms, and some tycons have no `extdecl`. S05 adds the Lint fixtures, in
`tests/core/lint/`.
