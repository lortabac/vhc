# YCHR: generated names in `scheme-types` schemas

Status: implemented by YCHR #115 (`f425e2a4`), adopted in M1/S02.T03b.
The checker reads schema v2 only and takes the names from it; the
Core format line is `vhc-core` again (spec D160). The rest of this
file is the request as it was.

A spec for a YCHR change; VHC makes no further workaround.

Files (YCHR): `src/YCHR/Internal/Backend/SchemeTypes.hs`,
`src/YCHR/Internal/Compile/Names.hs` (`encodeIdentifier`),
`docs/reference/scheme-types.md`.

## The problem

`ychr scheme-types` uses two rules for names.

- The library: every type, constructor, label and module name goes
  through `encodeIdentifier`, which keeps only ASCII letters, digits,
  `_` and `$`, and escapes a leading non-letter. So the constructor
  `vhc-core` gives `make-vhc__u2d__core` and `vhc__u2d__core?`, the
  label `eta-tvs` gives `branch-eta__u2d__tvs`, and the module `a-b`
  gives `(ychr ground-types a__u2d__b)`.
- The schema: a name is written as a symbol when
  `isValidSchemeIdentifier` holds, so it shows `vhc-core` as is.

So a client that reads the schema (VHC's Scheme-checker, D71) can't
know the names the library exports. It must copy YCHR's escaping, and
it gets it wrong today. The doc (`scheme-types.md`, "Names come from
the source names") says only characters "not allowed in an
identifier" are escaped, but `-` is allowed in Scheme.

Also, `-` is the usual word separator in s-expressions and in Scheme
names. VHC wants `vhc-core` as the head of its Core format line, and
may want hyphenated labels later.

## Changes

1. **Keep `-` (and every other char valid in an R6RS identifier) in
   generated names.** Escape only what R6RS does not allow in an
   identifier, so `vhc-core` gives `make-vhc-core`, `vhc-core?`, and a
   label `eta-tvs` gives `branch-eta-tvs`. A name that still needs
   escaping keeps today's scheme. Keeping `-` makes new clashes
   possible (a nullary constructor `a-b` and the accessor of label `b`
   of a constructor `a` are both `a-b`), so the collision check
   (YCHR-50006) must run on the final names.
2. **The schema carries the generated names.** Each type, constructor
   and field entry gets the names the library exports for it, so a
   client never computes them. For example:

       (constructor vhc-core
         (scheme make-vhc-core vhc-core?)
         (field version int (scheme vhc-core-version vhc-core-with-version)))

   and per type its `T-type?` name, and the library name at the top.
   Bump the schema version. The exact shape is YCHR's choice: it only
   has to give every exported name with what it is for.
3. **Docs:** `scheme-types.md` says exactly which chars are escaped
   and that the schema gives the generated names.

Tests (YCHR): a type with hyphenated type, constructor, label and
module names compiles and loads on Chez and Guile; its schema's names
equal `library-exports`; a name with a char R6RS forbids is escaped
and the schema shows the escaped name.

## What VHC re-checks

After YCHR has it and the installed `ychr` binary is newer than the
change (part of `scheme-types` is Haskell), bump `tools/ychr-commit`,
then:

- `(checker schema)` reads the names from the schema; drop
  `plain-name?`, the bad-schema case for escaped names, and its
  fixtures in `tests/unit/data/scope/ychr/ground-types/`; rewrite
  Note [Generated names];
- the Core format line goes back to `(vhc-core 1)`: §6.1, D160 (an
  amendment), `vhc/chr/core.chr`, the plugin and the goldens;
- `make ci` green; `tests/unit/scope.ss` still compares the schema with
  `library-exports` for every generated library.
