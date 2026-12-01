;;; The source of tests/run/core/ghc-internal/tuple.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. A small GHC.Internal.Tuple for the programs of
;;; tests/run/core: () and (,), from (tests core-src).
(import (chezscheme) (tests core-src))

`((vhc-core 2)
  (header "ghc-internal" "GHC.Internal.Tuple" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Types")) () #t)
  ,@tuple-decls
  ,@(as-extdecls (append prim-decls types-decls)))
