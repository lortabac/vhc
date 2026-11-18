# Core fixtures

Haskell fixtures for the Core exporter, and the Core we expect from
them. `tests/unit/export.ss` runs them as part of `make test`.

## Layout

- `hs/*.hs`: the fixtures. Every top-level file is one fixture. The
  name must look like a module name (`[A-Z][A-Za-z0-9_]*`): any other
  top-level `.hs` file fails the test, except dotfiles (editor lock
  files), which are skipped.
  Files in subdirectories (`hs/A/B.hs`) are helpers: they are compiled
  only when a fixture imports them. So is an `hs-boot` file
  (`hs/Boot.hs-boot`): it writes no `.vcore`, and a `{-# SOURCE #-}`
  import of it is a DEP. (The plugin's skip of hs-boot typechecks is
  defensive: no fixture can show it.)
- `golden/<unit>/<Module>.vcore`: the expected Core of module
  `<Module>` of unit `<unit>`. The unit is `main` unless the fixture
  sets `-this-unit-id`. Dots in module names are kept (`A.B.vcore`).
- `plugin-fail/*.hs`: modules the plugin must reject, with a
  `vhc-export:` message. `tests/unit/plugin.ss` compiles them and
  checks the message; `export.ss` does not look here. VecRep, RepPoly
  (a representation-polymorphic newtype) and LocalSpec (a SPECIALISE
  on a `where` function, so a rule on a local binder) stay errors.
  AbsBoot is an import cycle through `AbsBoot.hs-boot`: `AbsBoot/Use`
  sees the boot's abstract `T`, which has no declaration for the
  externals (spec §14 item 20). It is compiled with `--make` and the
  `externals` option.

## Fixtures

A short note each. The per-construct table comes at the end of S04.

- `Boot`: an import cycle through `Boot.hs-boot`. The helper `Boot/Use`
  imports Boot with `{-# SOURCE #-}`.
- `Case`: Int#/Word#/Char# literal alternatives in GHC's order, nested
  patterns, a string pattern, a used case binder, EmptyCase.
  `plugin.ss` also compiles it with `-g` and `-fhpc` (ticks).
- `Data`: a data type and a match on it, and the Typeable bindings
  (`$krep`, `$tc`, the neverInline pragma).
- `Decls` (-O1): type declarations. Strict, unpacked, UNPACK and
  NOUNPACK fields, an unpacked newtype and sum, an existential, a
  GADT (an equality, a universal that is not the TCB's variable, a
  boxed `~`), a linear field, a poly-kinded type, newtypes and their
  axioms, classes (unary too), `type data`. `export.ss` checks that
  some field is `unpacked` and that two classes are unary.
- `Decls0` (-O0): the data types of Decls, at -O0. No field is
  `unpacked`.
- `DeclsStrict`: StrictData, and a `~` field.
- `Ext` (-O1): the externals section (D167). From the helper
  `Ext/Lib` it uses a newtype through `coerce` (its axiom comes too),
  a closed family in a signature (its axiom too), a match on a data
  instance (`R:DFInt`, no `D:R:` axiom), a promoted constructor, a
  record selector, a class method (the class and its superclass come,
  the associated family does not), an instance and a constructor. Also
  a case on an unboxed sum with a primop, a foreign export whose TYPE
  alone names `Double`, and an instance of a Lib family that only its
  axiom names. `export.ss` checks these lines.
- `FFI` (-O1): foreign declarations (D169). ccall imports with each
  safety, one with a header (HEADER is `#f`), a stdcall one (printed
  `ccall`), capi function and `value` imports, `&sym` imports (a
  function and data), `dynamic` and `wrapper` imports, a `prim`
  import, a ccall on `Int#`, and two exports. The exports move GHC's
  capi stub counter, so a printed GHC label would differ from the C
  name. An unused capi import and an unused wrapper import are dropped
  by GHC. `export.ss` checks each fcall form, that no GHC capi label
  is printed, the fexport order and TYPE, the fwrapper label and the
  entry order. GHC compiles the capi stubs with gcc, so the headers
  must exist: they are system ones. Check the fcalls against
  `-ddump-ds` (Facts' command below works): the `{__ffi_…}` FCallIds
  are in the `$wccall` workers, or in the import for one with no
  argument.
- `Facts` (-O1): optimization facts. Every user pragma: INLINE with
  and without a phase, INLINE CONLIKE, INLINABLE, NOINLINE with and
  without a phase, OPAQUE. An INLINE on a `where` binder, an
  INLINABLE loop breaker, a join point in a template. RULES on a
  function of this module and on an imported one (an orphan). A
  SPECIALISE of a function of this module, a `dfun`, a unary class's
  dfun and a default method (`$dm…` has GHC's compulsory unfolding).
  `export.ss` checks that each kind shows up. `plugin.ss` also
  compiles it with `-g` and `-fhpc` (ticks in templates) and checks
  the verbose join count.
- `Families` (-O1): open, closed (with an incompatible branch),
  empty closed and injective families; data families with data and
  newtype instances (`R:…` tycons, an eta-reduced axiom). A class with
  an associated type (with a default) and an associated data family.
  Two instances of the class: one takes `Item` from the default.
  Instances of the families of the helper `Fam/Base`.
  `export.ss` checks that `Item` follows its class, that some branch
  has incomps `(0)`, that `Never` has no axiom, that `U`'s `Item` has
  an axiom and that `R:SlotT` is declared.
- `Flags`: `OPTIONS_GHC -O0 -funbox-strict-fields` over `-O1`, so the
  header shows the effective flags.
- `Hello`: the smallest module: the header and one string binding.
- `ImpSpec` (-O1): SPECIALISE pragmas for functions of the helper
  `ImpSpec/Lib` (INLINABLE, overloaded): a new-form one, an old-form
  one with two types, `SPECIALISE INLINE [1]`, one with a wildcard
  (`@_`, so the spec has binders), one with a type forall (binders
  that need `scopedSort`) and one with a list literal (a cons list:
  rewrite rules are off). Seven `spec` entries; GHC's `$s`
  copies and `USPEC` rules are not there. A user rule on an imported
  function (`plusTwo/two`) stays. `export.ss` checks the count, the
  pragma, the copy names, the rules, the order and the list.
- `ImpSpec0`: ImpSpec's body with `OPTIONS_GHC -O0` over `-O1`, so
  `ImpSpec/Lib` is compiled at -O1 for both. GHC drops the pragmas:
  `export.ss` checks there is no `spec` and no `$s`.
- `Join` (-O1): the desugarer's join points demoted to let/letrec.
  `plugin.ss` checks the verbose count.
- `Lits`: every literal: sized numbers at min and max, exact
  Float#/Double# rationals, bignat, Char#, Addr# bytes.
- `Main`: a Main module and GHC's root binder `:Main.main`.
- `Mode0`, `Mode1`, `Mode2`: the same body at -O0/-O1/-O2 (assert, a
  list comprehension, a list literal, an enumeration). `export.ss`
  checks D69's differences.
- `Names`: shadowing, local let/letrec with forward references, a
  nested forall, dictionary arguments, a top-level rec, a re-exported
  import (`fromMaybe`, so one EXPORT is not in `main`).
- `PatSyn`: a pattern synonym exported twice, giving one EXPORT.
- `Records`: field names (D164). DuplicateRecordFields with three
  `foo` fields, NoFieldSelectors with a field `x` and a function `x`,
  a field selection, a record update, pattern synonym fields
  (exported, their selectors are NoFieldSelectors placeholders).
- `Reps`: every binder rep: primitive, unlifted boxed, zero, unboxed
  tuples and sums.
- `Types`: the type forms reachable from source: rank-N, type
  literals, a promoted constructor, a GADT match (cobndr), a newtype
  match (cast), coerce (coarg), linear and multiplicity-polymorphic
  arrows, a `cc` arrow from a quantified constraint, tapp, a visible
  forall, tcast. Also its declarations: a GADT, a newtype and a
  closed family with their axioms.
No fixture imports `A/B` (a helper with a dotted module name). Only
`plugin.ss` compiles it, so it has no golden.

## What the test does

The plugin always runs with the `externals` option (D162), so every
golden has the externals section. `tests/unit/externals.ss` checks it
on every golden, as a small Lint 1 scoping run: every name that needs
a declaration or an `extid` has one, and nothing more is there.

For each fixture it runs GHC with the plugin (`--make`, no link) and
compares every `.vcore` the compile wrote, helpers included, with the
golden at the same relative path. The comparison is byte for byte. On
a mismatch it prints the line and column of the first difference and a
`diff -u`. A missing golden and a golden that no fixture produces are
failures. If two fixtures give different Core for the same module, the
test fails too (and no golden is written for that module): give the
helper's users the same flags. If a fixture has a bad first line or
GHC fails on it, that fixture fails and the others still run.

Then it runs one `bin/vhc-core check` on every output (one file per
module, the first fixture that wrote it). It wants exit 0, a
`PATH: ok` line per file and nothing on stderr, and prints stderr if
not. So every output must read back with the Core reader.

The test can't tell whether IMPLBANG and the REPARGs are GHC's
decision: read them against GHC's own dumps (-fno-code: nothing is
written):

    ghc -package-env - -fno-code -O1 -ddump-hi -dsuppress-uniques \
      -itests/core/hs tests/core/hs/Decls.hs
    ghc -package-env - -fno-code -O1 -ddump-types -dppr-debug \
      -dsuppress-uniques -itests/core/hs tests/core/hs/Decls.hs

In the first, a field with no bang is `lazy`, `!` is `strict` and
`{-# UNPACK #-} !` is `unpacked`. In the second, under TYPE
SIGNATURES, `Decls.MkT{v}` is the worker's type: the REPARGs in order.
A `Decls.$WMkT{v}` line is there when the constructor has a wrapper.

Nor can it tell whether INFO and the rules are GHC's: read them
against `-ddump-ds` (`InlPrag=`, `Unf=`, `RULES:` and the rules for
imported ids at the end). Use `-c` with an output dir under `build/`,
not `-fno-code`. GHC ignores a SPECIALISE of an imported function
when it makes no code, or without `-fspecialise` (`tcImpPrags`,
`backendRespectsSpecialise`). Then `tcg_imp_specs` is empty, so there
is no copy and no rule. The fixtures compile with `-c`:

    ghc -package-env - -c -O1 -outputdir build/dump -ddump-ds \
      -dsuppress-uniques -itests/core/hs tests/core/hs/Facts.hs

The implicit bindings (class-op selectors and constructor wrappers,
first in the bindings) are GHC's CorePrep ones. Check their order and
right-hand sides against `-ddump-prep`, up to CorePrep's ANF. Prep
shows `InlPrag=` but not the unfolding (`Unf=OtherCon []`): a
wrapper's unfolding is `mkDataConRep`'s (`Id/Make.hs`).

    ghc -package-env - -c -O1 -outputdir build/dump -ddump-prep \
      -dsuppress-uniques -itests/core/hs tests/core/hs/Decls.hs

The goldens hold the unit ids of the installed GHC, for example
`(dep "base-4.22.0.0-2cc2" "Prelude")`. Another GHC build (another
hash) changes them: regenerate.

Types in the goldens have synonyms expanded, kinds too: `String` is
`List Char` and `Type` is `TYPE ('BoxedRep 'Lifted)`, so the lines get
long. `grep '"Type")'` on the goldens should find nothing.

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
module names (`Mode0`, `Mode1` and `Mode2` are the example).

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

`sexp/fail/*.vcore` are full files (format line, header, ...) with one
or more errors. Each has a `.expected` next to it: the exact stderr of
`bin/vhc-core check` on it, with the path as `tests/core/sexp/fail/NAME.vcore`
(run from the repo root). Make one with
`scheme --script bin/vhc-core check NAME.vcore 2> NAME.expected` and read
it before you commit. Each fixture must have one error only: fix that error
and the file must read `ok` (check this by hand when you add one). A `.expected` with no fixture is a failure.

`tests/unit/core-fixtures.ss` runs them through the CLI, one process per
file:

    bin/vhc-core check FILE...
    bin/vhc-core print [--pretty] FILE...

`check` reads each file, prints it again, compares with the file, and
writes `PATH: ok` on stdout for a good one. One exception: a leading BOM
is dropped on read, so a file with a BOM is `ok` too (D163). `print`
writes the canonical text (or the `--pretty` layout) on stdout. Diags go
to stderr, as `path:line:col: error: message`. Output comes file by
file, in order. Exit status: 0 ok, 1 a diag in some file, 2 bad usage,
a missing file or a directory, a file that can't be read or is not
UTF-8, or an internal error (a `vhc-core:` line on stderr). A bad file
is found before anything is printed, so then that line is all you get.
