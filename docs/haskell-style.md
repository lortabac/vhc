# Haskell Style Guide

Haskell in VHC is the Core exporter plugin (`plugin/`). Comments and
plain-language rules are as in STYLE.md.

- Boot packages only: what GHC 9.14.1 ships (`base`, `ghc`, `bytestring`,
  `containers`, `directory`, `filepath`, …). No Hackage, so `make plugin`
  builds offline.
- `-Wall -Werror` (in `vhc-export.cabal`). Fix warnings. A local
  `-Wno-…` needs a comment saying why.
- Import the GHC API from the module that defines a name (`GHC.Core`,
  `GHC.Types.Var`, …), with an import list or `qualified`. Not
  `GHC.Plugins` wholesale.
- Plain functions and data types. No Template Haskell, lenses or
  type-level tricks.
- Output goes through `VHC.Export.Sexp`. Never `show` for output text.
- Errors: a `GhcException` whose message starts with `vhc-export:`, not
  `error` or `panic`. With keep-going the same line goes to MOD.error
  (D174).
- One short comment above every top-level definition. Two-space indent,
  no tabs, lines up to about 90 characters.
