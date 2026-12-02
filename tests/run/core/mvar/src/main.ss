;;; The source of tests/run/core/mvar/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the mvar program: the eight MVar#
;;; primops, and the raise where GHC would block (caught and not).
;;;
;;; Serials go up in text order in each top: fresh! gives them, and
;;; the builders call it in that order (let*).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define n-t `(tcon ,(lib "N")))
(define r-t `(tcon ,(lib "R")))
(define p-t `(tcon ,(lib "P")))
(define lifted-lev `(tprom ,(types-name "Lifted")))
(define rw-t (prim-t "RealWorld"))
(define mv-t (mvar-t lifted-lev n-t))
(define io-res (utup2-t zero-rr lifted-rr state-t r-t))
(define (nn k) (app (gvar (lib "N")) (int k)))
(define (ok x) (app (gvar (lib "Ok")) x))
(define dflt (gvar (lib "Dflt")))
(define (pp a b) (app (gvar (lib "P")) a b))
(define (rw) (gvar (prim-name "realWorld#")))

;;; Serials

;; A counter: the builders nest, and the numbers must go up in text
;; order. A mutable global is fine in a fixture source.
(define counter 0)
(define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
(define (top occ ty build) (set! counter 0) (top-bind (me occ) ty (build)))

;;; Builders. ty is the type of the case they build; k builds the body.

;; occ @Lifted @RealWorld @N args
(define (mv-op occ . args)
  (apply app (gvar (prim-name occ)) (tyarg lifted-lev) (tyarg rw-t) (tyarg n-t) args))

;; case scrut of t { (# s1, m #) -> k s1 m }, scrut gives a new MVar#
(define (bind-mvar scrut ty k)
  (let* ([t (fresh!)] [s1 (fresh!)] [m (fresh!)])
    (case-of scrut
             (id "t" t (utup2-t zero-rr unlifted-rr state-t mv-t) '(tuple zero unlifted))
             ty
      (list (alt-con (types-name "(#,#)")
                     (list (id "s1" s1 state-t 'zero) (id "m" m mv-t 'unlifted))
              (k (loc "s1" s1) (loc "m" m)))))))

;; newMVar# s
(define (new-mvar s ty k) (bind-mvar (mv-op "newMVar#" s) ty k))

;; Lib.newFull v s
(define (new-full v s ty k) (bind-mvar (app (gvar (lib "newFull")) v s) ty k))

;; case putMVar# m v s of s1 { DEFAULT -> k s1 }
(define (put m v s ty k)
  (let* ([s1 (fresh!)])
    (case-of (mv-op "putMVar#" m v s) (id "s1" s1 state-t 'zero) ty
      (list (alt-default (k (loc "s1" s1)))))))

;; case occ m s of t { (# s1, x #) -> k s1 x }, x :: N
(define (get occ m s ty k)
  (let* ([t (fresh!)] [s1 (fresh!)] [x (fresh!)])
    (case-of (mv-op occ m s)
             (id "t" t (utup2-t zero-rr lifted-rr state-t n-t) '(tuple zero lifted))
             ty
      (list (alt-con (types-name "(#,#)")
                     (list (id "s1" s1 state-t 'zero) (id "x" x n-t 'lifted))
              (k (loc "s1" s1) (loc "x" x)))))))

;; case scrut of t { (# s1, i #) -> k s1 i }, i :: Int#
(define (get-int scrut ty k)
  (let* ([t (fresh!)] [s1 (fresh!)] [i (fresh!)])
    (case-of scrut (id "t" t (utup2-t zero-rr int-rr state-t int-u) '(tuple zero int)) ty
      (list (alt-con (types-name "(#,#)")
                     (list (id "s1" s1 state-t 'zero) (id "i" i int-u 'int))
              (k (loc "s1" s1) (loc "i" i)))))))

;; case occ m s of t { (# s1, f, x #) -> k s1 f x }, occ a try that
;; gives (# s, Int#, N #)
(define (try-get occ m s ty k)
  (let* ([t (fresh!)] [s1 (fresh!)] [f (fresh!)] [x (fresh!)])
    (case-of (mv-op occ m s)
             (id "t" t (utup3-t zero-rr int-rr lifted-rr state-t int-u n-t)
                 '(tuple zero int lifted))
             ty
      (list (alt-con (types-name "(#,,#)")
                     (list (id "s1" s1 state-t 'zero) (id "f" f int-u 'int)
                           (id "x" x n-t 'lifted))
              (k (loc "s1" s1) (loc "f" f) (loc "x" x)))))))

;; case f of f1 { DEFAULT -> Ok x; 0# -> Dflt }
(define (ok-if f x)
  (let* ([f1 (fresh!)])
    (case-of f (id "f1" f1 int-u 'int) r-t
      (list (alt-default (ok x)) (alt-int 0 dflt)))))

(define (n-of i) (app (gvar (lib "N")) i))

;; (# s, v #)
(define (ret s v)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t) (tyarg r-t)
       s v))

;; \s -> (body s)
(define (io-lam body)
  (let* ([s (fresh!)])
    (lam (list (id "s" s state-t 'zero)) (body (loc "s" s)))))

;; \e s -> (# s, Dflt #)
(define (h-dflt)
  (let* ([e (fresh!)] [s (fresh!)])
    (lam (list (id "e" e n-t 'lifted) (id "s" s state-t 'zero))
         (ret (loc "s" s) dflt))))

;; case catch# @LiftedRep @Lifted @R @N io h realWorld# of (# _, r #) -> r
(define (catch-r io h)
  (let* ([io-e (io)]
         [h-e (h)]
         [t (fresh!)]
         [s (fresh!)]
         [r (fresh!)])
    (case-of (app (gvar (prim-name "catch#"))
                  (tyarg lifted-rr) (tyarg lifted-lev) (tyarg r-t) (tyarg n-t)
                  io-e h-e (rw))
             (id "t" t io-res '(tuple zero lifted)) r-t
      (list (alt-con (types-name "(#,#)")
                     (list (id "s" s state-t 'zero) (id "r" r r-t 'lifted))
              (loc "r" r))))))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("catch#" "realWorld#" "(#,#)" "(#,,#)" "newMVar#" "takeMVar#"
                    "readMVar#" "putMVar#" "tryTakeMVar#" "tryPutMVar#"
                    "tryReadMVar#" "isEmptyMVar#"))
      (list (worker-extid (lib "N") (arr int-u n-t))
            (worker-extid (lib "Ok") (arr n-t r-t))
            (worker-extid (lib "Caught") (arr n-t r-t))
            (worker-extid (lib "Dflt") r-t)
            (worker-extid (lib "P") (arrs r-t r-t p-t))
            (vanilla-extid
             (lib "newFull")
             (arrs n-t state-t (utup2-t zero-rr unlifted-rr state-t mv-t))))))
  ,@(sorted-extdecls
     (append
      ghc-extdecls
      (list
        `(extdecl ,(data (lib "N") '() (list (con (lib "N") 1 n-t `((,int-u int))))))
        `(extdecl ,(data (lib "R") '() (list (con (lib "Ok") 1 r-t `((,n-t lifted)))
                                             (con (lib "Caught") 2 r-t `((,n-t lifted)))
                                             (con (lib "Dflt") 3 r-t '()))))
        `(extdecl ,(data (lib "P") '()
                        (list (con (lib "P") 1 p-t `((,r-t lifted) (,r-t lifted)))))))))
  ;; putTake: newMVar#, putMVar# (N 5#), takeMVar#
  ,(top "putTake" r-t
     (lambda ()
       (new-mvar (rw) r-t
         (lambda (s m)
           (put m (nn 5) s r-t
             (lambda (s)
               (get "takeMVar#" m s r-t (lambda (s x) (ok x)))))))))
  ;; readKeeps: Lib.newFull (N 3#), readMVar#, then takeMVar# gives it too
  ,(top "readKeeps" p-t
     (lambda ()
       (new-full (nn 3) (rw) p-t
         (lambda (s m)
           (get "readMVar#" m s p-t
             (lambda (s x)
               (get "takeMVar#" m s p-t (lambda (s y) (pp (ok x) (ok y))))))))))
  ;; tryTakeEmpty: flag 0 on a new MVar#
  ,(top "tryTakeEmpty" r-t
     (lambda ()
       (new-mvar (rw) r-t
         (lambda (s m)
           (try-get "tryTakeMVar#" m s r-t (lambda (s f x) (ok-if f x)))))))
  ;; tryTakeFull: the value, then isEmptyMVar# gives 1
  ,(top "tryTakeFull" p-t
     (lambda ()
       (new-full (nn 4) (rw) p-t
         (lambda (s m)
           (try-get "tryTakeMVar#" m s p-t
             (lambda (s f x)
               (get-int (mv-op "isEmptyMVar#" m s) p-t
                 (lambda (s i) (pp (ok-if f x) (ok (n-of i)))))))))))
  ;; tryPutFull: flag 0, and the old value stays
  ,(top "tryPutFull" p-t
     (lambda ()
       (new-full (nn 1) (rw) p-t
         (lambda (s m)
           (get-int (mv-op "tryPutMVar#" m (nn 2) s) p-t
             (lambda (s i)
               (get "takeMVar#" m s p-t (lambda (s x) (pp (ok (n-of i)) (ok x))))))))))
  ;; tryPutEmpty: flag 1, and the value is stored
  ,(top "tryPutEmpty" p-t
     (lambda ()
       (new-mvar (rw) p-t
         (lambda (s m)
           (get-int (mv-op "tryPutMVar#" m (nn 2) s) p-t
             (lambda (s i)
               (get "takeMVar#" m s p-t (lambda (s x) (pp (ok (n-of i)) (ok x))))))))))
  ;; tryRead: empty gives flag 0, full gives the value
  ,(top "tryRead" p-t
     (lambda ()
       (new-mvar (rw) p-t
         (lambda (s m)
           (try-get "tryReadMVar#" m s p-t
             (lambda (s f x)
               (put m (nn 6) s p-t
                 (lambda (s)
                   (try-get "tryReadMVar#" m s p-t
                     (lambda (s g y)
                       (let* ([a (ok-if f x)] [b (ok-if g y)]) (pp a b))))))))))))
  ;; isEmpty: 1 when new, 0 after a put
  ,(top "isEmpty" p-t
     (lambda ()
       (new-mvar (rw) p-t
         (lambda (s m)
           (get-int (mv-op "isEmptyMVar#" m s) p-t
             (lambda (s i)
               (put m (nn 7) s p-t
                 (lambda (s)
                   (get-int (mv-op "isEmptyMVar#" m s) p-t
                     (lambda (s j) (pp (ok (n-of i)) (ok (n-of j)))))))))))))
  ;; takeEmptyCaught = catch (\s -> takeMVar# on a new MVar#) (\e s -> Dflt)
  ,(top "takeEmptyCaught" r-t
     (lambda ()
       (catch-r (lambda ()
                  (io-lam (lambda (s)
                            (new-mvar s io-res
                              (lambda (s m)
                                (get "takeMVar#" m s io-res
                                  (lambda (s x) (ret s (ok x)))))))))
                h-dflt)))
  ;; putFullCaught = catch (\s -> putMVar# on a full MVar#) (\e s -> Dflt)
  ,(top "putFullCaught" r-t
     (lambda ()
       (catch-r (lambda ()
                  (io-lam (lambda (s)
                            (new-full (nn 1) s io-res
                              (lambda (s m)
                                (put m (nn 2) s io-res
                                  (lambda (s) (ret s (ok (nn 0))))))))))
                h-dflt)))
  ;; takeEmpty: takeMVar# on a new MVar#, not caught
  ,(top "takeEmpty" r-t
     (lambda ()
       (new-mvar (rw) r-t
         (lambda (s m)
           (get "takeMVar#" m s r-t (lambda (s x) (ok x))))))))
