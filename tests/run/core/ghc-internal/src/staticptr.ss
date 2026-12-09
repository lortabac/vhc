;;; The source of tests/run/core/ghc-internal/staticptr.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. A small GHC.Internal.StaticPtr: StaticPtr and
;;; StaticPtrInfo, from (tests core-src), for tests/run/core/static.
(import (chezscheme) (tests core-src))

`((vhc-core 2)
  (header "ghc-internal" "GHC.Internal.StaticPtr" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Tuple")
           (dep "ghc-internal" "GHC.Internal.Types"))
          () #t)
  ,@staticptr-decls
  ,@(as-extdecls (append prim-decls static-prim-decls types-decls tuple-decls)))
