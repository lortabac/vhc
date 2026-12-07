;;; The source of tests/lower/reppoly.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Rep-polymorphic primop results: one value, as GHC (#21868). The
;;; last top gives the diag, so the test lowers the tops one at a
;;; time.
;;;
;;; Serials go up in text order in each top: fresh! gives them, and
;;; the builders call it in that order (let*).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Reppoly" occ))
(define (types-t occ) `(tcon ,(types-name occ)))
(define lifted-lev `(tprom ,(types-name "Lifted")))
(define rw-t (prim-t "RealWorld"))
;; (# State# RealWorld, Int# #) and its rep
(define io-int-t (utup2-t zero-rr int-rr state-t int-u))
(define io-int-rr (utup2-rr zero-rr int-rr))
;; (# Int#, Int# #) and its rep
(define two-t (utup2-t int-rr int-rr int-u int-u))
(define two-rr (utup2-rr int-rr int-rr))

(define counter 0)
(define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
(define (top occ ty build) (set! counter 0) (top-bind (me occ) ty (build)))

;; (# s, v #), v of type vt and rep vr
(define (ret vr vt s v)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg vr) (tyarg state-t) (tyarg vt)
       s v))

;; (# a, b #) of Int#s
(define (two a b)
  (app (gvar (types-name "(#,#)"))
       (tyarg int-rr) (tyarg int-rr) (tyarg int-u) (tyarg int-u)
       a b))

;; \s -> (body s)
(define (io-lam body)
  (let* ([s (fresh!)])
    (lam (list (id "s" s state-t 'zero)) (body (loc "s" s)))))

;; \e s -> (body s), e :: Int
(define (h-lam body)
  (let* ([e (fresh!)] [s (fresh!)])
    (lam (list (id "e" e int-t 'lifted) (id "s" s state-t 'zero))
         (body (loc "s" s)))))

;; catch# @vr @Lifted @vt @Int io h s
(define (catch-app vr vt io h s)
  (let* ([io-e (io)] [h-e (h)])
    (app (gvar (prim-name "catch#"))
         (tyarg vr) (tyarg lifted-lev) (tyarg vt) (tyarg int-t)
         io-e h-e s)))

;; keepAlive# @Lifted @(TupleRep '[TupleRep '[], IntRep]) @Int
;; @RealWorld @(# State# RealWorld, Int# #) x s k
(define (keep-app x s k)
  (let* ([k-e (k)])
    (app (gvar (prim-name "keepAlive#"))
         (tyarg lifted-lev) (tyarg io-int-rr) (tyarg int-t) (tyarg rw-t) (tyarg io-int-t)
         x s k-e)))

;; case scrut of (# s1, i #) -> (# s1, i +# 1# #)
(define (bump scrut)
  (let* ([t (fresh!)] [s1 (fresh!)] [i (fresh!)])
    (case-of scrut (id "t" t io-int-t '(tuple zero int)) io-int-t
      (list (alt-con (types-name "(#,#)")
                     (list (id "s1" s1 state-t 'zero) (id "i" i int-u 'int))
              (ret int-rr int-u (loc "s1" s1)
                   (app (gvar (prim-name "+#")) (loc "i" i) (int 1))))))))

(define (io-int-of k) (lambda () (io-lam (lambda (s) (ret int-rr int-u s (int k))))))
(define (h-int-of k) (lambda () (h-lam (lambda (s) (ret int-rr int-u s (int k))))))

`((vhc-core 2)
  (header "main" "Reppoly" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  ,@(ghc-extids '("catch#" "keepAlive#" "raise#" "+#" "(#,#)"))
  ,@ghc-extdecls
  ;; cInt = \s -> catch# @IntRep @Lifted @Int# @Int (\s -> (# s, 1# #))
  ;;   (\e s -> (# s, 2# #)) s: at Int#, in tail
  ,(top "cInt" (arr state-t io-int-t)
     (lambda ()
       (io-lam (lambda (s) (catch-app int-rr int-u (io-int-of 1) (h-int-of 2) s)))))
  ;; cBound = \s -> case catch# … s of (# s1, i #) -> (# s1, i +# 1# #):
  ;; at Int#, bound (a let-values of one value)
  ,(top "cBound" (arr state-t io-int-t)
     (lambda ()
       (io-lam (lambda (s)
                 (bump (catch-app int-rr int-u (io-int-of 1) (h-int-of 2) s))))))
  ;; kTup = \x s -> keepAlive# x s (\s -> (# s, 3# #)): at
  ;; (# State# RealWorld, Int# #), in tail
  ,(top "kTup" (arrs int-t state-t io-int-t)
     (lambda ()
       (let* ([x (fresh!)] [s (fresh!)])
         (lam (list (id "x" x int-t 'lifted) (id "s" s state-t 'zero))
              (keep-app (loc "x" x) (loc "s" s) (io-int-of 3))))))
  ;; kBound = \x s -> case keepAlive# x s (\s -> (# s, 3# #)) of
  ;;   (# s1, i #) -> (# s1, i +# 1# #): bound
  ,(top "kBound" (arrs int-t state-t io-int-t)
     (lambda ()
       (let* ([x (fresh!)] [s (fresh!)])
         (lam (list (id "x" x int-t 'lifted) (id "s" s state-t 'zero))
              (bump (keep-app (loc "x" x) (loc "s" s) (io-int-of 3)))))))
  ;; err = \@r @(a :: TYPE r) (e :: Int) -> raise# @Lifted @r @Int @a e:
  ;; the shape of GHC.Internal.Err.error, raise# at a rep variable
  ,(top "err"
     (forall "r" 0 (types-t "RuntimeRep")
       (forall "a" 1 (prim-t "TYPE" (tv "r" 0))
         (arr int-t (tv "a" 1))))
     (lambda ()
       ;; The TYPE's binders take serials 0 and 1.
       (let* ([ty-r (fresh!)] [ty-a (fresh!)] [r (fresh!)] [a (fresh!)] [e (fresh!)])
         (lam (list (tybndr "r" r (types-t "RuntimeRep"))
                    (tybndr "a" a (prim-t "TYPE" (tv "r" r)))
                    (id "e" e int-t 'lifted))
              (app (gvar (prim-name "raise#"))
                   (tyarg lifted-lev) (tyarg (tv "r" r)) (tyarg int-t) (tyarg (tv "a" a))
                   (loc "e" e))))))
  ;; cTwo = \s -> catch# @(TupleRep '[IntRep, IntRep]) @Lifted
  ;;   @(# Int#, Int# #) @Int (\s -> (# s, (# 1#, 2# #) #)) h s:
  ;; two values, GHC doesn't support it (#21868). The diag.
  ,(top "cTwo" (arr state-t (utup2-t zero-rr two-rr state-t two-t))
     (lambda ()
       (io-lam
        (lambda (s)
          (catch-app two-rr two-t
                     (lambda ()
                       (io-lam (lambda (s1) (ret two-rr two-t s1 (two (int 1) (int 2))))))
                     (lambda ()
                       (h-lam (lambda (s2) (ret two-rr two-t s2 (two (int 3) (int 4))))))
                     s))))))
