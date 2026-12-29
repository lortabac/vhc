;;; The source of tests/lower/static-diag.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore.
;;;
;;; A static form whose e has a construct M2 doesn't lower (a dynamic
;;; capi call). Its new top goes at the end of the module, but the diag
;;; must point at the line of the entry it came from (lab).
;;; unpackCString# is an extid already: float-statics must not add it
;;; again.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "StaticDiag" occ))
(define (sp-name occ) `(e "ghc-internal" "GHC.Internal.StaticPtr" ,occ))
(define make-static `(e "ghc-internal" "GHC.Internal.StaticPtr.Internal" "makeStatic"))
(define (sp-t a) `(tcon ,(sp-name "StaticPtr") ,a))
(define info-t `(tcon ,(sp-name "StaticPtrInfo")))
(define word64-u (prim-t "Word64#"))
(define loc-t (tup2-t int-t int-t))

;; The decls makeStatic's TYPE names, as the plugin's externals give
;; them (GHC.Internal.StaticPtr), and the prims they need.
(define static-decls
  (list
   `(prim ,(prim-name "Addr#") () ,(prim-t "TYPE" addr-rr))
   `(prim ,(prim-name "Word64#") () ,(prim-t "TYPE" `(tprom ,(types-name "Word64Rep"))))
   (data (sp-name "StaticPtr") (list (tcb "a" 0))
         (list (con (sp-name "StaticPtr") 1 (sp-t (tv "a" 0))
                    `((,word64-u word64) (,word64-u word64) (,info-t lifted)
                      (,(tv "a" 0) lifted)))))
   (data (sp-name "StaticPtrInfo") '()
         (list (con (sp-name "StaticPtrInfo") 1 info-t
                    `((,(list-t char-t) lifted) (,(list-t char-t) lifted)
                      (,loc-t lifted)))))))

;; makeStatic :: forall a. (Int, Int) -> a -> StaticPtr a
(define make-static-extid
  (vanilla-extid make-static
                 (forall "a" 0 type-lifted (arrs loc-t (tv "a" 0) (sp-t (tv "a" 0))))))

;; makeStatic @ty (line, col) e
(define (static ty line col e)
  (app (gvar make-static) (tyarg ty) (tup2 int-t int-t (boxed line) (boxed col)) e))

(define unpack `(e "ghc-internal" "GHC.Internal.CString" "unpackCString#"))

`((vhc-core 2)
  (header "main" "StaticDiag" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Base"))
          ((export nsvar ,(me "lab"))) #t)
  ,@(sorted-extids
     (append (list make-static-extid
                   (vanilla-extid unpack (arr (prim-t "Addr#") (list-t char-t))))
             (ghc-extids '("I#" "(,)"))))
  ,@(sorted-extdecls (append ghc-extdecls (as-extdecls static-decls)))
  ;; val = I# 42#
  ,(top-bind (me "val") int-t (boxed 42))
  ;; lab = makeStatic @[Char] (1, 2) (unpackCString# (dyn "f"#)), dyn
  ;; a dynamic capi call (unsupported)
  ,(top-bind (me "lab") (sp-t (list-t char-t))
             (static (list-t char-t) 1 2
                     (app (gvar unpack)
                          (app `(fcall capi unsafe dynamic #f
                                       ,(arr (prim-t "Addr#") (prim-t "Addr#")))
                               '(lit (string #vu8(102)))))))
  ;; after = val
  ,(top-bind (me "after") int-t (gvar (me "val"))))
