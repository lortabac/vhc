;;; The source of tests/run/core/stm/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the stm program: TVar#s,
;;; atomically#, retry#, catchRetry# and catchSTM#, the log, a retry
;;; that waits until another thread's commit wakes it, and the raise
;;; for a nested atomically#.
;;;
;;; Serials go up in text order in each top: fresh! gives them, and
;;; the builders call it in that order (let*). Scheme evaluates args
;;; in any order, so a builder takes its parts as thunks.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define n-t `(tcon ,(lib "N")))
(define r-t `(tcon ,(lib "R")))
(define p-t `(tcon ,(lib "P")))
(define lifted-lev `(tprom ,(types-name "Lifted")))
(define rw-t (prim-t "RealWorld"))
(define tv-t (tvar-t lifted-lev n-t))
(define (res-of ty) (utup2-t zero-rr lifted-rr state-t ty))
(define (nn k) (app (gvar (lib "N")) (int k)))
(define (ok x) (app (gvar (lib "Ok")) x))
(define (caught x) (app (gvar (lib "Caught")) x))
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

;; case (scrut) of t { (# s1, x #) -> k s1 x }, x :: xt with rep xr
(define (bind2 scrut xt xr ty k)
  (let* ([e (scrut)] [t (fresh!)] [s1 (fresh!)] [x (fresh!)])
    (case-of e
             (id "t" t (utup2-t zero-rr (if (eq? xr 'unlifted) unlifted-rr lifted-rr)
                                state-t xt)
                 `(tuple zero ,xr))
             ty
      (list (alt-con (types-name "(#,#)")
                     (list (id "s1" s1 state-t 'zero) (id "x" x xt xr))
              (k (loc "s1" s1) (loc "x" x)))))))

;; Lib.newT v s, then k s1 tv
(define (new-t v s ty k)
  (bind2 (lambda () (app (gvar (lib "newT")) v s)) tv-t 'unlifted ty k))

;; case writeTVar# @Lifted @RealWorld @N tv v s of s1 { DEFAULT -> k s1 }
(define (write-tv tv v s ty k)
  (let* ([e (app (gvar (prim-name "writeTVar#"))
                 (tyarg lifted-lev) (tyarg rw-t) (tyarg n-t) tv v s)]
         [s1 (fresh!)])
    (case-of e (id "s1" s1 state-t 'zero) ty
      (list (alt-default (k (loc "s1" s1)))))))

;; occ (readTVar# or readTVarIO#) tv s, then k s1 x
(define (read-tv occ tv s ty k)
  (bind2 (lambda ()
           (app (gvar (prim-name occ)) (tyarg lifted-lev) (tyarg rw-t) (tyarg n-t) tv s))
         n-t 'lifted ty k))

;; atomically# @Lifted @res (stm) s
(define (atomically res stm s)
  (app (gvar (prim-name "atomically#")) (tyarg lifted-lev) (tyarg res) (stm) s))

;; retry# @Lifted @res s
(define (retry res s)
  (app (gvar (prim-name "retry#")) (tyarg lifted-lev) (tyarg res) s))

;; catchRetry# @Lifted @res (a) (b) s
(define (or-else res a b s)
  (let* ([a-e (a)] [b-e (b)])
    (app (gvar (prim-name "catchRetry#")) (tyarg lifted-lev) (tyarg res) a-e b-e s)))

;; catchSTM# @Lifted @res @N (a) (h) s
(define (catch-stm res a h s)
  (let* ([a-e (a)] [h-e (h)])
    (app (gvar (prim-name "catchSTM#"))
         (tyarg lifted-lev) (tyarg res) (tyarg n-t) a-e h-e s)))

;; catch# @LiftedRep @Lifted @res @N (io) (h) s
(define (catch res io h s)
  (let* ([io-e (io)] [h-e (h)])
    (app (gvar (prim-name "catch#"))
         (tyarg lifted-rr) (tyarg lifted-lev) (tyarg res) (tyarg n-t) io-e h-e s)))

;; raiseIO# @Lifted @LiftedRep @N @res payload s
(define (raise-io res payload s)
  (app (gvar (prim-name "raiseIO#"))
       (tyarg lifted-lev) (tyarg lifted-rr) (tyarg n-t) (tyarg res) payload s))

;; (# s, v #), v :: res
(define (ret res s v)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t) (tyarg res)
       s v))

;; A forked thread's action: \s -> body s k, where k s1 ends it with
;; (# s1, N 0# #).
(define (child body)
  (let* ([s (fresh!)])
    (lam (list (id "s" s state-t 'zero))
         (body (loc "s" s) (lambda (s1) (ret n-t s1 (nn 0)))))))

;; case fork# @LiftedRep @N (action) s of t { (# s1, th #) -> k s1 }.
;; action is a thunk: its serials come first.
(define (fork action s ty k)
  (let* ([a (action)] [t (fresh!)] [s1 (fresh!)] [th (fresh!)])
    (case-of (app (gvar (prim-name "fork#")) (tyarg lifted-rr) (tyarg n-t) a s)
             (id "t" t (utup2-t zero-rr unlifted-rr state-t thread-t)
                 '(tuple zero unlifted))
             ty
      (list (alt-con (types-name "(#,#)")
                     (list (id "s1" s1 state-t 'zero) (id "th" th thread-t 'unlifted))
              (k (loc "s1" s1)))))))

;; case x of x1 { N i -> case i of i1 { DEFAULT -> (# s, Ok x #);
;; 0# -> retry# s } }, inside a transaction
(define (ok-unless-zero x s)
  (let* ([x1 (fresh!)] [i (fresh!)] [i1 (fresh!)])
    (case-of x (id "x1" x1 n-t 'lifted) (res-of r-t)
      (list (alt-con (lib "N") (list (id "i" i int-u 'int))
              (case-of (loc "i" i) (id "i1" i1 int-u 'int) (res-of r-t)
                (list (alt-default (ret r-t s (ok x)))
                      (alt-int 0 (retry r-t s)))))))))

;; \s -> (body s)
(define (io-lam body)
  (let* ([s (fresh!)])
    (lam (list (id "s" s state-t 'zero)) (body (loc "s" s)))))

;; \e s -> (body e s), e :: N
(define (h-lam body)
  (let* ([e (fresh!)] [s (fresh!)])
    (lam (list (id "e" e n-t 'lifted) (id "s" s state-t 'zero))
         (body (loc "e" e) (loc "s" s)))))

;; \e s -> (# s, Dflt #)
(define (h-dflt) (h-lam (lambda (e s) (ret r-t s dflt))))

;; case (io-app) of t { (# s1, r #) -> r }, r :: ty
(define (result ty io-app)
  (bind2 io-app ty 'lifted ty (lambda (s r) r)))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("catch#" "raiseIO#" "realWorld#" "(#,#)" "atomically#" "retry#"
                    "catchRetry#" "catchSTM#" "readTVar#" "readTVarIO#" "writeTVar#"
                    "fork#"))
      (list (worker-extid (lib "N") (arr int-u n-t))
            (worker-extid (lib "Ok") (arr n-t r-t))
            (worker-extid (lib "Caught") (arr n-t r-t))
            (worker-extid (lib "Dflt") r-t)
            (worker-extid (lib "P") (arrs r-t r-t p-t))
            (vanilla-extid
             (lib "newT")
             (arrs n-t state-t (utup2-t zero-rr unlifted-rr state-t tv-t))))))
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
  ;; tvar: newT (N 1#); atomically (write (N 2#), read); then readTVarIO#
  ,(top "tvar" p-t
     (lambda ()
       (new-t (nn 1) (rw) p-t
         (lambda (s t)
           (bind2 (lambda ()
                    (atomically r-t
                      (lambda ()
                        (io-lam (lambda (s)
                                  (write-tv t (nn 2) s (res-of r-t)
                                    (lambda (s)
                                      (read-tv "readTVar#" t s (res-of r-t)
                                        (lambda (s x) (ret r-t s (ok x)))))))))
                      s))
                  r-t 'lifted p-t
             (lambda (s r)
               (read-tv "readTVarIO#" t s p-t (lambda (s y) (pp r (ok y))))))))))
  ;; orElseAlt: atomically (catchRetry# retry# (return (Ok (N 9#))))
  ,(top "orElseAlt" r-t
     (lambda ()
       (result r-t
         (lambda ()
           (atomically r-t
             (lambda ()
               (io-lam (lambda (s)
                         (or-else r-t
                           (lambda () (io-lam (lambda (s) (retry r-t s))))
                           (lambda () (io-lam (lambda (s) (ret r-t s (ok (nn 9))))))
                           s))))
             (rw))))))
  ;; orElseRollback: the first branch writes (N 1#) then retries; the
  ;; alternative reads the old value
  ,(top "orElseRollback" r-t
     (lambda ()
       (new-t (nn 0) (rw) r-t
         (lambda (s t)
           (result r-t
             (lambda ()
               (atomically r-t
                 (lambda ()
                   (io-lam
                    (lambda (s)
                      (or-else r-t
                        (lambda ()
                          (io-lam (lambda (s)
                                    (write-tv t (nn 1) s (res-of r-t)
                                      (lambda (s) (retry r-t s))))))
                        (lambda ()
                          (io-lam (lambda (s)
                                    (read-tv "readTVar#" t s (res-of r-t)
                                      (lambda (s x) (ret r-t s (ok x)))))))
                        s))))
                 s)))))))
  ;; catchSTMRollback: code writes (N 1#) then raises (N 5#); the
  ;; handler sees the payload and the old value
  ,(top "catchSTMRollback" p-t
     (lambda ()
       (new-t (nn 0) (rw) p-t
         (lambda (s t)
           (result p-t
             (lambda ()
               (atomically p-t
                 (lambda ()
                   (io-lam
                    (lambda (s)
                      (catch-stm p-t
                        (lambda ()
                          (io-lam (lambda (s)
                                    (write-tv t (nn 1) s (res-of p-t)
                                      (lambda (s) (raise-io p-t (nn 5) s))))))
                        (lambda ()
                          (h-lam (lambda (e s)
                                   (read-tv "readTVar#" t s (res-of p-t)
                                     (lambda (s x) (ret p-t s (pp (caught e) (ok x))))))))
                        s))))
                 s)))))))
  ;; escapeRollback: an exception out of atomically# undoes its write
  ,(top "escapeRollback" r-t
     (lambda ()
       (new-t (nn 0) (rw) r-t
         (lambda (s t)
           (result r-t
             (lambda ()
               (catch r-t
                 (lambda ()
                   (io-lam
                    (lambda (s)
                      (atomically r-t
                        (lambda ()
                          (io-lam (lambda (s)
                                    (write-tv t (nn 1) s (res-of r-t)
                                      (lambda (s) (raise-io r-t (nn 3) s))))))
                        s))))
                 (lambda ()
                   (h-lam (lambda (e s)
                            (read-tv "readTVarIO#" t s (res-of r-t)
                              (lambda (s x) (ret r-t s (ok x)))))))
                 s)))))))
  ;; retryWoken: newT (N 0#); fork# a child that commits N 1# to it;
  ;; then atomically (read it; retry# while N 0#). The retry waits
  ;; until the child's commit wakes it.
  ,(top "retryWoken" r-t
     (lambda ()
       (new-t (nn 0) (rw) r-t
         (lambda (s t)
           (fork (lambda ()
                   (child (lambda (s k)
                            (bind2 (lambda ()
                                     (atomically n-t
                                       (lambda ()
                                         (io-lam (lambda (s)
                                                   (write-tv t (nn 1) s (res-of n-t)
                                                     (lambda (s) (ret n-t s (nn 0)))))))
                                       s))
                                   n-t 'lifted (res-of n-t)
                                   (lambda (s x) (k s))))))
                 s r-t
             (lambda (s)
               (result r-t
                 (lambda ()
                   (atomically r-t
                     (lambda ()
                       (io-lam (lambda (s)
                                 (read-tv "readTVar#" t s (res-of r-t)
                                   (lambda (s x) (ok-unless-zero x s))))))
                     s)))))))))
  ;; nestedCaught = catch (atomically (atomically ...)) (\e s -> Dflt)
  ,(top "nestedCaught" r-t
     (lambda ()
       (result r-t
         (lambda ()
           (catch r-t
             (lambda ()
               (io-lam (lambda (s)
                         (atomically r-t
                           (lambda ()
                             (io-lam (lambda (s)
                                       (atomically r-t
                                         (lambda ()
                                           (io-lam (lambda (s) (ret r-t s (ok (nn 1))))))
                                         s))))
                           s))))
             h-dflt
             (rw))))))
  ;; nested: atomically (atomically ...), not caught
  ,(top "nested" r-t
     (lambda ()
       (result r-t
         (lambda ()
           (atomically r-t
             (lambda ()
               (io-lam (lambda (s)
                         (atomically r-t
                           (lambda () (io-lam (lambda (s) (ret r-t s (ok (nn 1))))))
                           s))))
             (rw)))))))
