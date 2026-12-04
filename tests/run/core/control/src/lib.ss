;;; The source of tests/run/core/control/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the control program: an Int-like box
;;; N, a result R, a pair P, newFull (a new MVar# holding a value),
;;; newT (a new TVar# holding a value) and key (a static N, the key of
;;; a weak).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define n-t `(tcon ,(me "N")))
(define r-t `(tcon ,(me "R")))
(define p-t `(tcon ,(me "P")))
(define lifted-lev `(tprom ,(types-name "Lifted")))
(define rw-t (prim-t "RealWorld"))
(define mv-t (mvar-t lifted-lev n-t))
(define tv-t (tvar-t lifted-lev n-t))
(define mv-res (utup2-t zero-rr unlifted-rr state-t mv-t))
(define tv-res (utup2-t zero-rr unlifted-rr state-t tv-t))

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
  ,@(ghc-extids '("newMVar#" "putMVar#" "newTVar#" "(#,#)"))
  ,@ghc-extdecls
  ;; newFull = \v s -> case newMVar# @Lifted @RealWorld @N s of
  ;;   { (# s1, m #) -> case putMVar# m v s1 of s2 { DEFAULT -> (# s2, m #) } }
  ,(top-bind (me "newFull") (arrs n-t state-t mv-res)
     (lam (list (id "v" 0 n-t 'lifted) (id "s" 1 state-t 'zero))
       (case-of (app (gvar (prim-name "newMVar#"))
                     (tyarg lifted-lev) (tyarg rw-t) (tyarg n-t) (loc "s" 1))
                (id "t" 2 mv-res '(tuple zero unlifted)) mv-res
         (list (alt-con (types-name "(#,#)")
                        (list (id "s1" 3 state-t 'zero) (id "m" 4 mv-t 'unlifted))
                 (case-of (app (gvar (prim-name "putMVar#"))
                               (tyarg lifted-lev) (tyarg rw-t) (tyarg n-t)
                               (loc "m" 4) (loc "v" 0) (loc "s1" 3))
                          (id "s2" 5 state-t 'zero) mv-res
                   (list (alt-default
                          (app (gvar (types-name "(#,#)"))
                               (tyarg zero-rr) (tyarg unlifted-rr)
                               (tyarg state-t) (tyarg mv-t)
                               (loc "s2" 5) (loc "m" 4))))))))))
  ;; newT = \v s -> newTVar# @Lifted @N @RealWorld v s
  ,(top-bind (me "newT") (arrs n-t state-t tv-res)
     (lam (list (id "v" 0 n-t 'lifted) (id "s" 1 state-t 'zero))
       (app (gvar (prim-name "newTVar#"))
            (tyarg lifted-lev) (tyarg n-t) (tyarg rw-t) (loc "v" 0) (loc "s" 1))))
  ;; key = N 1#
  ,(top-bind (me "key") n-t (app (gvar (me "N")) (int 1))))
