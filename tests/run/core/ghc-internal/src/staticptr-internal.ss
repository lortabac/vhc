;;; The source of tests/run/core/ghc-internal/staticptr-internal.vcore:
;;; make gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit
;;; this, not the .vcore. A small GHC.Internal.StaticPtr.Internal:
;;; makeStatic, whose interface the static program's extid needs. The
;;; float replaces every call, so it never runs: it just loops.
(import (chezscheme) (tests core-src))

(define name `(e "ghc-internal" "GHC.Internal.StaticPtr.Internal" "makeStatic"))
(define a (tv "a" 1))

`((vhc-core 2)
  (header "ghc-internal" "GHC.Internal.StaticPtr.Internal" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.StaticPtr")
           (dep "ghc-internal" "GHC.Internal.Tuple"))
          () #t)
  ,@static-extdecls
  ;; makeStatic = \@a loc v -> makeStatic @a loc v
  ,(top-rec name (forall "a" 0 type-lifted (arrs loc-t (tv "a" 0) (sp-t (tv "a" 0))))
     (lam (list (tybndr "a" 1 type-lifted) (id "loc" 2 loc-t 'lifted)
                (id "v" 3 a 'lifted))
       (app (gvar name) (tyarg a) (loc "loc" 2) (loc "v" 3)))))
