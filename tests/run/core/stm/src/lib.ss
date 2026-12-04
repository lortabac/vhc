;;; The source of tests/run/core/stm/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the stm program: an Int-like box N,
;;; a result R, a pair P, and newT (a new TVar# holding a value).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define n-t `(tcon ,(me "N")))
(define r-t `(tcon ,(me "R")))
(define p-t `(tcon ,(me "P")))
(define lifted-lev `(tprom ,(types-name "Lifted")))
(define rw-t (prim-t "RealWorld"))
(define tv-t (tvar-t lifted-lev n-t))
(define new-res (utup2-t zero-rr unlifted-rr state-t tv-t))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ;; data N = N Int#
  ,(data (me "N") '() (list (con (me "N") 1 n-t `((,int-u int)))))
  ;; data R = Ok N | Caught N | Dflt
  ,(data (me "R") '() (list (con (me "Ok") 1 r-t `((,n-t lifted)))
                            (con (me "Caught") 2 r-t `((,n-t lifted)))
                            (con (me "Dflt") 3 r-t '())))
  ;; data P = P R R
  ,(data (me "P") '() (list (con (me "P") 1 p-t `((,r-t lifted) (,r-t lifted)))))
  ,@(ghc-extids '("newTVar#"))
  ,@ghc-extdecls
  ;; newT = \v s -> newTVar# @Lifted @N @RealWorld v s
  ,(top-bind (me "newT") (arrs n-t state-t new-res)
     (lam (list (id "v" 0 n-t 'lifted) (id "s" 1 state-t 'zero))
       (app (gvar (prim-name "newTVar#"))
            (tyarg lifted-lev) (tyarg n-t) (tyarg rw-t) (loc "v" 0) (loc "s" 1)))))
