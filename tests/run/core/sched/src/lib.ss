;;; The source of tests/run/core/sched/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the sched program: an Int-like box
;;; N, a result R, a pair P, and wait (spins on yield# until an MVar#
;;; is full, then takes it).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define n-t `(tcon ,(me "N")))
(define r-t `(tcon ,(me "R")))
(define p-t `(tcon ,(me "P")))
(define lifted-lev `(tprom ,(types-name "Lifted")))
(define rw-t (prim-t "RealWorld"))
(define mv-t (mvar-t lifted-lev n-t))
(define n-res (utup2-t zero-rr lifted-rr state-t n-t))
(define try-res (utup3-t zero-rr int-rr lifted-rr state-t int-u n-t))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ;; data N = N Int#
  ,(data (me "N") '() (list (con (me "N") 1 n-t `((,int-u int)))))
  ;; data R = Ok N | Dflt
  ,(data (me "R") '() (list (con (me "Ok") 1 r-t `((,n-t lifted)))
                            (con (me "Dflt") 2 r-t '())))
  ;; data P = P R R
  ,(data (me "P") '() (list (con (me "P") 1 p-t `((,r-t lifted) (,r-t lifted)))))
  ,@(ghc-extids '("tryTakeMVar#" "yield#" "(#,#)" "(#,,#)"))
  ,@ghc-extdecls
  ;; wait = \m s -> case tryTakeMVar# @Lifted @RealWorld @N m s of
  ;;   { (# s1, f, x #) -> case f of
  ;;     { DEFAULT -> (# s1, x #); 0# -> case yield# s1 of s2 { DEFAULT -> wait m s2 } } }
  ,(top-rec (me "wait") (arrs mv-t state-t n-res)
     (lam (list (id "m" 0 mv-t 'unlifted) (id "s" 1 state-t 'zero))
       (case-of (app (gvar (prim-name "tryTakeMVar#"))
                     (tyarg lifted-lev) (tyarg rw-t) (tyarg n-t) (loc "m" 0) (loc "s" 1))
                (id "t" 2 try-res '(tuple zero int lifted)) n-res
         (list (alt-con (types-name "(#,,#)")
                        (list (id "s1" 3 state-t 'zero) (id "f" 4 int-u 'int)
                              (id "x" 5 n-t 'lifted))
                 (case-of (loc "f" 4) (id "b" 6 int-u 'int) n-res
                   (list (alt-default
                          (app (gvar (types-name "(#,#)"))
                               (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t)
                               (tyarg n-t) (loc "s1" 3) (loc "x" 5)))
                         (alt-int 0
                           (case-of (app (gvar (prim-name "yield#")) (loc "s1" 3))
                                    (id "s2" 7 state-t 'zero) n-res
                             (list (alt-default
                                    (app (gvar (me "wait"))
                                         (loc "m" 0) (loc "s2" 7))))))))))))))
