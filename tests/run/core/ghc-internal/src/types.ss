;;; The source of tests/run/core/ghc-internal/types.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. A small GHC.Internal.Types for the programs of
;;; tests/run/core: the decls are in (tests core-src).
(import (chezscheme) (tests core-src))

`((vhc-core 2)
  (header "ghc-internal" "GHC.Internal.Types" (flags 1 () ()) () () #t)
  ,@types-decls
  ,@(as-extdecls prim-decls))
