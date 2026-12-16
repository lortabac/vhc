;;; The source of tests/run/core/ghc-internal/weak-finalize.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. A small GHC.Internal.Weak.Finalize for
;;; tests/run/core/main: runFinalizerBatch is a runtime root, so it
;;; must be there. A stub: an IO () that does nothing (base's takes a
;;; count and an array). Nothing calls it yet (S04 will).
(import (chezscheme) (tests core-src))

`((vhc-core 2)
  (header "ghc-internal" "GHC.Internal.Weak.Finalize" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Tuple")
           (dep "ghc-internal" "GHC.Internal.Types"))
          () #t)
  ,@(ghc-extids '("(#,#)" "()"))
  ,@main-extdecls
  ,(io-top! `(e "ghc-internal" "GHC.Internal.Weak.Finalize" "runFinalizerBatch")
            (io-of unit-t)
     (lambda () (io-lam (lambda (s) (ret-unit s))))))
