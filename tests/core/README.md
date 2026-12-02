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
  AbsBoot was one until D170; it is now a fixture in `hs/`.
  `plugin.ss` also runs RepPoly with `keep-going` (D174): GHC exits 0,
  `RepPoly.error` holds the same message, and there is no `.vcore`.
  `RepPolyUse.hs` is not a fail case: it imports RepPoly, and that
  `--make` run checks it still gets a `.vcore`.
- `plugin-skip/Prim.hs`: an empty `GHC.Internal.Prim`. `plugin.ss`
  compiles it as unit `ghc-internal` (the plugin skips it, no `.vcore`)
  and as unit `foo` (exported).
- `plugin-skip/UnsafeCoerce.hs`: a cut-down
  `GHC.Internal.Unsafe.Coerce`. `plugin.ss` compiles it as unit
  `ghc-internal`, so the desugarer turns `unsafeCoerce#` into a
  `RepPolyId` with a compulsory unfolding (D175). Its imports are then
  home modules, and one-shot GHC finds their `.hi` files only through
  `-i`: so the test passes `-i` with the installed `ghc-internal`
  import dir (from `ghc-pkg`) and no `-outputdir` (it sets `-hidir`,
  and GHC then looks only there). It checks: exit 0, a `.vcore` and no
  `.error`, `unsafeCoerce#` has `(info (pragma inline always #f
  funlike) nounf)` and REP `lifted`, the stub calls `error`, and Lint
  is clean. Run it through make: `GHC_PKG` must match `GHC`, and a
  bare `ghc-pkg` may be another GHC's. If a later GHC finds home
  modules some other way, the boot export is the fallback test.

## Fixtures

A short note each. The helpers (files in subdirectories, and the
`hs-boot` files) are at the end.

- `AbsBoot`: an import cycle through `AbsBoot.hs-boot`, whose `T`,
  class `C` and closed family `F` have no body. The helper
  `AbsBoot/Use` sees them through a `{-# SOURCE #-}` import, so its
  externals have three `(extdecl (abstract …))` lines (D170). Check
  them against the boot's interface (`type T :: *`, `type C :: * ->
  GHC.Internal.Types.Constraint`, `type F :: * -> *`):

      ghc -package-env - -fno-code -O1 -ddump-hi -dsuppress-uniques \
        -itests/core/hs tests/core/hs/AbsBoot.hs

- `Big` (-O1): an INLINABLE function with a sum of 20 terms. GHC
  gives it the `unfnever` guidance (the body is over the unfolding
  creation threshold; 10 terms are enough).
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
- `Default` (-O1): references to imported binders (spec 14 item 25).
  The plugin drops imported unfoldings before GHC desugars (Note
  [Imported unfoldings] in `plugin/src/VHC/Export/Strip.hs`). An
  `instance C T` with every method left out (of the helper
  `Default/Lib`: one calls `fromJust`, one has a default signature,
  one an INLINE pragma), a derived `Show`, and a case on the helper's
  CAF `cfg`. So each `$c…` is a call to its `$dm`, and `f` is a case
  on `cfg`. Plain GHC would inline the `$dm` bodies (with base's
  `fromJust1`) and `cfg`'s optimized body (`cfg2`). The rest is plain
  GHC's Core: `unsafeCoerce#` and `coerce` still inline, and `k`
  (through the wrapper `$WS`) is unchanged. `export.ss` checks these.
- `Default0` (-O0): Default and its helper `Default0/Lib` at -O0. The
  `.hi` has no unfolding for `cfg`, but GHC would still inline the
  `$dm` bodies.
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
- `FFIUse` (-O1): a `wrapper` import and a capi import, both not
  exported, each used once by an exported function. GHC keeps their
  bindings: `export.ss` checks there is one fwrapper and that the capi
  call has the C name and header. Kept apart so FFI's golden stays as
  it is.
- `Facts` (-O1): optimization facts. Every user pragma: INLINE with
  and without a phase, INLINE CONLIKE, INLINABLE, NOINLINE with and
  without a phase, OPAQUE. An INLINE on a `where` binder, an
  INLINABLE loop breaker, a join point in a template. RULES on a
  function of this module and on an imported one (an orphan). A
  SPECIALISE of a function of this module, a `dfun`, a unary class's
  dfun and a default method (`$dm…` has GHC's compulsory unfolding).
  `instance Show T` defines `show` only, so `$cshowList` and
  `$cshowsPrec` are calls to base's `$dmshowList` and `$dmshowsPrec`
  (plain GHC inlines their bodies, see `Default`).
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

Helpers:

- `A/B`: a helper with a dotted module name. No fixture imports it.
  Only `plugin.ss` compiles it, so it has no golden.
- `AbsBoot/Use`: imports `AbsBoot` with `{-# SOURCE #-}` (AbsBoot's
  cycle).
- `AbsBoot.hs-boot`: the boot file of `AbsBoot`, with the kinds
  written out (GHC would infer poly-kinds for `C` and `F` that don't
  match the module's). It writes no Core.
- `Boot/Use`: imports `Boot` with `{-# SOURCE #-}` (Boot's cycle).
- `Boot.hs-boot`: the boot file of `Boot`. It writes no Core.
- `Default/Lib`, `Default0/Lib`: the class, the CAF and the strict
  constructor of `Default` and `Default0`, at -O1 and -O0.
- `Ext/Lib`: what `Ext` uses from another module.
- `Fam/Base`: families and instances used by `Families`.
- `ImpSpec/Lib`: the INLINABLE overloaded functions that `ImpSpec` and
  `ImpSpec0` specialise.

## Where each construct is used

Every construct of the schema (`vhc/chr/core.chr`, spec section 6.1):
148 of them, one per head symbol or enum symbol. 145 are in a golden,
and all 148 are in a reader fixture of `sexp/pass/`. Three need
Core that source can't give, so only a reader fixture has them: they
are marked "boot-export grep". The boot-export grep of the boot export (266 + 241 + 1
modules) found none of the three: `(tco `, `(co phantom` and `nulladdr`
each 0. Also 0: `(alit (string` and `(spec `. So the boot export
adds no case for them, and the reader fixtures stay their only test.
`Module:N`
is a line of `golden/main/Module.vcore`. A pass file is in
`sexp/pass/`. Lines are for the current goldens.

### Entries

| Feature | Where |
|---|---|
| `vhc-core` line, `header`, `flags`, `dep`, `export` | every golden, lines 1 and 2; pass `header` |
| `data` | Data:3; pass `decls` |
| `newtype`, `axiom` | Decls:8; pass `decls`, `full` |
| `class` | Decls:4; pass `decls` |
| `family` | Families:6, Ext.Lib:3; pass `decls` |
| `prim` (as an `extdecl`) | Case:23; pass `decls` |
| `abstract` (only as an `extdecl`) | AbsBoot.Use:19; pass `externals-types` |
| `extid`, `extdecl` | Case:4, Case:20; pass `externals-types`, `full` |
| `dictsel` | Decls:90; pass `decls` |
| `nonrec` | every golden; pass `exprs` |
| `rec` and `def` | Facts:67, Names:43, Join:43; pass `exprs` |
| `rule` | Facts:101, ImpSpec:51; pass `rules` |
| `spec` | ImpSpec:52; pass `rules` |
| `fexport`, `fwrapper` | FFI:91, FFI:93; pass `foreign` |

### Header

| Feature | Where |
|---|---|
| ns `nsvar`, `nstc` | Case:2; pass `header` |
| ns `nsdata` | Data:2; pass `misc` |
| ns `nsfield` | Decls:2, Records:2; pass `misc` |
| name `e`, `l` | everywhere; pass `header`, `decls` |

### Representations

| Feature | Where |
|---|---|
| `lifted`, `unlifted` | Case:4, Boot:9; pass `decls`, `misc` |
| `int`, `int8`, `int16`, `int32`, `int64` | Case:20, Lits:40, Lits:37, Lits:38, Lits:39; pass `literals` |
| `word`, `word8`, `word16`, `word32`, `word64` | Boot.Use:10, Lits:82, Lits:79, Lits:80, Case:41; pass `literals` |
| `addr`, `float`, `double`, `zero` | Boot.Use:16, Lits:69, Ext.Lib:45, Case:11; pass `literals`, `decls` |
| `tuple`, `sum` | Reps:125, Reps:129; pass `externals-types` |

### Binders and INFO

| Feature | Where |
|---|---|
| `id`, `tybndr` | everywhere; pass `exprs`, `decls` |
| `cobndr` | Types:67; pass `exprs` |
| `info`, `pragma` | Data:37; pass `info` |
| spec `inline`, `nopragma` | Decls0:70, Data:37; pass `info` |
| spec `inlinable`, `noinline`, `opaque` | Facts:69, Facts:96, Facts:95; pass `info` |
| act `always`, `never` | Facts:64, Data:37; pass `info` |
| act `final` (the wrappers) | Decls0:70; pass `info` |
| act `before`, `after` | Facts:97, Facts:99; pass `info` |
| match `conlike`, `funlike` | Decls0:70, Data:37; pass `info` |
| `nounf` | Data:37; pass `info` |
| `unfolding` with `srcuser`, `srcsystem`, `srccompulsory` | Facts:68, Decls0:70, Facts:91; pass `info` |
| `dfun` | Facts:67, Ext.Lib:64; pass `info` |
| `unfwhen`, `unfifargs` | Decls0:70, Facts:69; pass `info` |
| `unfnever` | Big:27 (the INLINABLE `big`); pass `info` |

`BootUnfolding` is printed as `nounf`, so no golden shows it.

### Types and coercions

| Feature | Where |
|---|---|
| `tv`, `tcon`, `tprom`, `arrow` | everywhere; pass `exprs`, `externals-types` |
| `tapp` | Ext:5; pass `externals-types` |
| `forall` | Boot:4; pass `exprs` |
| `tnum`, `tchar` | Types:65; pass `externals-types` |
| `tstr` | Mode0:10; pass `externals-types` |
| `tcast`, `co` | Types:74; pass `externals-types`, `exprs` |
| `tco` | boot-export grep: 0 in the boot export (it needs a promoted constructor with an equality context, which GHC rejects: GHC-28374); pass `misc` |
| arrow `tt`, `ct`, `cc` | everywhere, Case:8, Types:22; pass `externals-types` |
| arrow `tc` (a kind like `Type -> Constraint`) | Mode0:6, Lits:21; pass `misc` |
| mult `many`, `one` | everywhere; pass `externals-types` |
| mult `(mult TYPE)` | Types:77; pass `externals-types` |
| vis `required` | Types:73; pass `externals-types` |
| vis `specified`, `inferred` | Case:6, Decls:4; pass `externals-types` |
| role `nominal`, `representational` | Decls0:70, Decls0:20; pass `decls` |
| role `phantom` | boot-export grep: 0 in the boot export (only a `tco` can hold a phantom coercion, and `tco` is not reachable); pass `misc` |

### Literals and expressions

| Feature | Where |
|---|---|
| `num` (all reps above), rational | Lits:94; pass `literals` |
| `bignat`, `char` | Lits:96, Lits:97; pass `literals` |
| `string` | Boot.Use:20; pass `literals` |
| `label`, `isfunction`, `isdata` | FFI:79, FFI:80; pass `foreign`, `literals` |
| `nulladdr` | boot-export grep: 0 in the boot export (desugared Core has `nullAddr#` as a variable, spec 6.1); pass `literals` |
| `var`, `lit`, `app`, `lam` | everywhere; pass `exprs` |
| `let` | Case:49, Facts:93; pass `exprs` |
| `case`, `alt`, `acon` | Case:46, Data:45; pass `exprs` |
| `alit` | Case:46; pass `exprs` |
| altcon `default` | Case:46; pass `exprs` |
| `cast` | Decls0:73, Ext.Lib:59; pass `exprs` |
| `tyarg` | Case:49; pass `exprs` |
| `coarg` | Types:62; pass `exprs` |
| `fcall`, `ccall`, `static`, `unsafe` | FFI:68; pass `exprs`, `foreign` |
| `safe`, `interruptible` | FFI:70, FFI:72; pass `exprs` |
| `capi` (with a header) | FFI:76; pass `exprs` |
| `dynamic` | FFI:81; pass `exprs` |
| `primcall` | FFI:84; pass `exprs` |

### Declarations

| Feature | Where |
|---|---|
| `tcb`, tcvis `anon` | Case:21; pass `decls` |
| tcvis `named` | Decls0:5, Ext:21; pass `decls` |
| `con`, `field`, `reparg` | Decls:3; pass `decls` |
| `branch` | Decls:25; pass `decls` |
| `srcbang`, `unpnone`, `strnone` | Case:20; pass `decls` |
| srcbang `unpack`, `nounpack` | Decls0:9, Decls0:11; pass `misc` |
| srcbang `strlazy` | DeclsStrict:3; pass `misc` |
| srcbang `strstrict` | Case:35; pass `decls` |
| implbang `lazy`, `strict`, `unpacked` | Case:20, Data:26, Decls0:58; pass `decls` |
| field with a label, a con with a wrapper | Decls0:3, Decls0:18 (a label); pass `decls` |

### Externals, rules, foreign

| Feature | Where |
|---|---|
| idkind `vanilla`, `worker` | Case:4, Boot.Use:3; pass `externals-types` |
| idkind `primop` | Ext:7, Join:9; pass `externals-types` |
| idkind `classop` | Case:8; pass `externals-types` |
| conv `ccall`, `capi`, `primcall` | as the `fcall` rows; `fexport` FFI:91; pass `foreign` |

### The boot export

The boot export (`make boot-export`, then `make boot-check`; see
`docs/core.md`) is the coverage for what fixtures can't reach: a
real `ghc-internal`, `ghc-prim` and `base`. It has, for example, 3352
`(arrow tc ` and 63 `(tcast `, 570 rules, 12 `(abstract `, the
tuple and unboxed tuple and sum declarations, and 127 `prim` entries. All
508 modules read, print, compare and lint clean (no diag). It runs by
hand, not in `make ci`.

### Not reached

Values that no source can give, so only a reader fixture has them: the
rule flag AUTO `#t` (desugared Core has `#f`) and a negative
`unfifargs` discount (GHC's discounts are never negative).

## What the test does

The plugin always runs with the `externals` option (D162), so every
golden has the externals section. Lint 1 checks that every name has a
declaration or an `extid` (`tests/unit/core-lint.ss` lints every
golden). `tests/unit/externals.ss` checks what Lint does not: every
`extid` is used, every `extdecl` is reached, both sections are
sorted, the primops are of `GHC.Internal.Prim`, EXTERNALS is `#t`, and
the corpus has each IDKIND, an unboxed tuple, a class and an abstract.

For each fixture it runs GHC with the plugin (`--make`, no link) and
compares every `.vcore` the compile wrote, helpers included, with the
golden at the same relative path. The comparison is byte for byte. On
a mismatch it prints the line and column of the first difference and a
`diff -u`. A missing golden and a golden that no fixture produces are
failures. If two fixtures give different Core for the same module, the
test fails too (and no golden is written for that module): give the
helper's users the same flags. If a fixture has a bad first line or
GHC fails on it, that fixture fails and the others still run.

Then it runs one `bin/vhc-core check --lint` on every output (one
file per module, the first fixture that wrote it). It wants exit 0, a
`PATH: ok` line per file and nothing on stderr, and prints stderr if
not. So every output must read back with the Core reader and pass
Lint 1.

Also, for each fixture, each `vanilla` extid of unit `main` whose
module the same fixture wrote must be a top-level binder of that
module's `.vcore`, not a `spec` copy (spec 14 item 25, the rule of
`make extid-sweep`, on the fixtures).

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

Plain GHC inlines more than the plugin lets it: the plugin drops
imported unfoldings first (see `Default`). So a `$c…` that calls a
`$dm`, or a case on an imported CAF, differ. Add the
`-fplugin-library` flag of the fixture command (`plugin-flag` in
`tests/core-util.sls`) to get the same Core.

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
synonyms, and some tycons have no `extdecl`. The Lint fixtures are in
`tests/core/lint/` (see `lint/` below).

`sexp/fail/*.vcore` are full files (format line, header, ...) with one
or more errors. Each has a `.expected` next to it: the exact stderr of
`bin/vhc-core check` on it, with the path as `tests/core/sexp/fail/NAME.vcore`
(run from the repo root). Make one with
`scheme --script bin/vhc-core check NAME.vcore 2> NAME.expected` and read
it before you commit. Each fixture must have one error only: fix that error
and the file must read `ok` (check this by hand when you add one). A `.expected` with no fixture is a failure.

`tests/unit/core-fixtures.ss` runs them through the CLI, one process per
file:

    bin/vhc-core check [--lint] FILE...
    bin/vhc-core lint FILE...
    bin/vhc-core print [--pretty] FILE...

`check` reads each file, prints it again, compares with the file, and
writes `PATH: ok` on stdout for a good one. One exception: a leading BOM
is dropped on read, so a file with a BOM is `ok` too (D163). `check
--lint` then lints a good file, and `lint` reads and lints with no
round trip (see `lint/` below). With `lint`, a diag's column is the
canonical text's: it is the file's only if the file is canonical
(`check --lint` checks that). `print` writes the canonical text (or
the `--pretty` layout) on stdout. Diags go to stderr, as
`path:line:col: error: message`. Output comes file by file, in order.
Exit status: 0 ok, 1 a diag in some file, 2 bad usage, a missing file
or a directory, a file that can't be read or is not UTF-8, a file with
no externals section to lint, or an internal error (a `vhc-core:` line
on stderr). A bad file is found before anything is printed, so then
that line is all you get. A file with no externals section is
different: its line comes in file order, and the other files are still
linted.

## lint/

Hand-written `.vcore` files for Lint 1 (`tests/unit/core-lint-fixtures.ss`
runs them through the CLI, one process per file).

Layout:
- `pass/prelude.vcore` is the prelude: the format line, a header with
  EXTERNALS `#t`, and the few `extdecl`s the fixtures need (`Int#`,
  `TYPE`, `Int`, `Levity` and a pruned `RuntimeRep`; every name they
  use is declared too). The other pass files are built on it.
- `pass/*.vcore` lint `ok`. `names.vcore` and the `scope*.vcore`,
  `arity.vcore`, `case.vcore` and `rep.vcore` files are the bases of
  the fail files. `scope.vcore` has the tricky scopes,
  `scope-decls.vcore` a newtype, a class, an axiom and a `dfun`,
  `scope-foreign.vcore` an `fcall`, an `fexport` and an `fwrapper`,
  `dictsel.vcore` the `dictsel` marks of a unary class and of a class
  with a superclass,
  `coarg.vcore` a `coarg` as a tail: the selector of `~` and two
  nested cases (D172).
- `fail/NAME.vcore` and `fail/NAME.expected`. Names start with the
  area: `names-`, `scope-`, `arity-`, `case-`, `rep-`.
- `no-externals.vcore` has EXTERNALS `#f`: `lint` on it is exit 2.

Every lint fixture must read and pass plain `check`. The test also runs
`check --lint` on each one.

To make a fail fixture:
1. Copy a pass file (the one nearest to your case).
2. Make one edit, so the file has one error.
3. Make the `.expected` with the CLI, from the repo root:
   `scheme --script bin/vhc-core lint tests/core/lint/fail/NAME.vcore 2> tests/core/lint/fail/NAME.expected`
4. Read it. It must have one diag, with the message you wanted. Check
   the column by hand: count to the offending datum in that line (it
   is the datum, not the entry). Undo the edit: the file must lint
   `ok`.

A `.expected` with no fixture is a failure.

Rules and fixtures. The ids are those of `lint.sls`'s Notes; the
phrases are from the spec's Lint 1 section (§6.1, "Core Lint level 1"). A rule without a
fail fixture says why.

| Id | Spec text | Fail fixtures |
|----|-----------|---------------|
| U1 | One name, one thing | `names-binder-twice`, `names-rec-twice`, `names-spec-binder`, `names-worker-binder`, `names-decl-twice`, `names-con-twice`, `names-own-extid`, `names-own-extdecl`, `names-foreign-binder` (a binder that is not of the module, D161). Pass: `names-own-unboxed-worker` |
| S1 | Scoping: every `(var NAME)` is bound | `scope-unbound-var`, `scope-own-unbound`, `scope-spec-var` |
| S2 | Scoping: every `(tv NAME)` | `scope-tv-binder`, `scope-tv-branch`, `scope-tv-decl-field`, `scope-tv-forall-kind` |
| S3 | Scoping: `tcon`, `tprom`, `acon`, `dfun`, AXIOM, axiom tycon | `scope-tcon-binding`, `scope-tcon-extdecl`, `scope-tcon-axiom`, `scope-tprom-con`, `scope-acon-con`, `scope-dfun-con`, `scope-newtype-axiom`, `scope-axiom-data` |
| S4 | Scopes (the list after "Scopes") | `scope-let-self`, `scope-case-binder-scrut`, `scope-alt-binder-outside`. The rest (`rec`, left to right lists, unfoldings) is in `pass/scope.vcore` and in `core-lint.ss` |
| S5 | A `worker` `extid` names a `CON` | `scope-worker-extid` |
| S6 | Foreign entries | `scope-fexport-unbound`, `scope-fwrapper-label`, `scope-fcall-type` (an S2 diag) |
| S7 | Class-op marks | `scope-dictsel-unbound` (S7a), `scope-dictsel-class` (S7b), `scope-dictsel-index` (S7c), `scope-dictsel-type` (S7d), `scope-dictsel-twice` (S7e, one per NAME). Pass: `dictsel`. One per (CLASS, N) with two names is in `core-lint.ss` |
| A1 | Arity and positions: the arguments follow the head's type | `arity-value-for-tyarg`, `arity-tyarg-for-value` |
| A2 | Arity and positions: counted heads | `arity-worker-few-tyargs`, `arity-worker-many-tyargs`, `arity-worker-over`, `arity-primop-over`, `arity-fcall-over`, `arity-dfun-args` |
| A3 | `tyarg` only as arguments; `coarg` also as a lam/let body or alt rhs (D172) | `arity-tyarg-let`, `arity-coarg-let`. Pass: `coarg`. The other positions are in `core-lint.ss` |
| A4 | Alternatives: order and shape | `case-default-not-first`, `case-default-binders`, `case-alit-binders`, `case-alit-no-default`, `case-alit-twice`, `case-tag-order`, `case-prim-twice` |
| A5 | Alternatives: the `acon` fits the case binder's type | `case-acon-newtype`, `case-acon-abstract`, `case-acon-tv`, `case-acon-other-type` |
| A6 | Alternatives: the `acon`'s binders | `case-binders-data`, `case-binders-prim`, `case-id-for-cobndr` |
| A7 | Alternatives: an `alit` needs a rep a literal can have | `case-alit-lifted` |
| R1 | Representations: literal reps | `rep-alit` |
| R2 | Representations: the binders of an alternative | `rep-alt-binder` |
| R3 | Representations: the case binder and the scrutinee | `rep-case-var`, `rep-case-lit`, `rep-case-unlifted-worker` |
| R4 | Representations: `rec` binders are `lifted` | `rep-rec-int` |
| R5 | Representations: a local `nonrec` binder and a lambda | `rep-let-lambda` |
| X1 | A file with no externals section (spec: "a file with no externals section", in the exit status; the `vhc-core:` line) | no fail fixture: the error is not a diag, it is exit 2 and a `vhc-core:` line. `no-externals.vcore` is run by `core-lint-fixtures.ss` and `core-lint.ss` |

The cap of 20 diags, the order of the diags and the helper hooks
are tested in `core-lint.ss` only: one error per fixture leaves no room
for them. Every golden lints clean there too.
