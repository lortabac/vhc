;;; The source of tests/run/core/control/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the control program: a mask around
;;; an MVar# take that raises, a retry under a mask, and one line each
;;; for the thread, weak, keepAlive# and stable pointer primops.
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
(define rs-t (list-t r-t))
(define lifted-lev `(tprom ,(types-name "Lifted")))
(define rw-t (prim-t "RealWorld"))
(define mv-t (mvar-t lifted-lev n-t))
(define tv-t (tvar-t lifted-lev n-t))
(define weak-n-t (weak-t lifted-lev n-t))
(define sptr-n-t (sptr-t lifted-lev n-t))
;; (# State# RealWorld, ty #), ty lifted
(define (res-of ty) (utup2-t zero-rr lifted-rr state-t ty))
;; State# RealWorld -> (# State# RealWorld, ty #)
(define (io-of ty) (arr state-t (res-of ty)))
(define (nn k) (app (gvar (lib "N")) (int k)))
(define (n-of i) (app (gvar (lib "N")) i))
(define (ok x) (app (gvar (lib "Ok")) x))
(define (caught x) (app (gvar (lib "Caught")) x))
(define (pp a b) (app (gvar (lib "P")) a b))
(define (rw) (gvar (prim-name "realWorld#")))

;;; Serials

;; A counter: the builders nest, and the numbers must go up in text
;; order. A mutable global is fine in a fixture source.
(define counter 0)
(define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
(define (top occ ty build) (set! counter 0) (top-bind (me occ) ty (build)))

;;; Builders. ty is the type of the case they build; k builds the body.

(define (rep->rr rep)
  (case rep
    [(lifted) lifted-rr]
    [(unlifted) unlifted-rr]
    [(int) int-rr]
    [(addr) addr-rr]))

;; case (scrut) of t { (# s1, x1, .. #) -> k s1 x1 .. }. parts is a
;; list of (type rep), one per x: one to three of them.
(define (bind scrut parts ty k)
  (let* ([e (scrut)]
         [t (fresh!)]
         [s1 (fresh!)]
         [xs (let loop ([ps parts] [acc '()])
               (if (null? ps) (reverse acc) (loop (cdr ps) (cons (fresh!) acc))))]
         [tys (map car parts)]
         [rrs (map (lambda (p) (rep->rr (cadr p))) parts)]
         [t-ty (case (length parts)
                 [(1) (apply utup2-t zero-rr (append rrs (list state-t) tys))]
                 [(2) (apply utup3-t zero-rr (append rrs (list state-t) tys))]
                 [(3) (apply utup4-t zero-rr (append rrs (list state-t) tys))])]
         [con (case (length parts) [(1) "(#,#)"] [(2) "(#,,#)"] [(3) "(#,,,#)"])]
         [x-ids (map (lambda (p n) (id "x" n (car p) (cadr p))) parts xs)])
    (case-of e (id "t" t t-ty `(tuple zero ,@(map cadr parts))) ty
      (list (alt-con (types-name con)
                     (cons (id "s1" s1 state-t 'zero) x-ids)
              (apply k (loc "s1" s1) (map (lambda (n) (loc "x" n)) xs)))))))

;; case (scrut) of t { (# s1, r #) -> r }, r :: ty
(define (result ty scrut)
  (bind scrut `((,ty lifted)) ty (lambda (s r) r)))

;; (# s, v #), v :: ty
(define (ret ty s v)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t) (tyarg ty)
       s v))

;; \s -> (body s)
(define (io-lam body)
  (let* ([s (fresh!)])
    (lam (list (id "s" s state-t 'zero)) (body (loc "s" s)))))

;; \e s -> (body e s), e :: N
(define (h-lam body)
  (let* ([e (fresh!)] [s (fresh!)])
    (lam (list (id "e" e n-t 'lifted) (id "s" s state-t 'zero))
         (body (loc "e" e) (loc "s" s)))))

;; occ @Lifted @RealWorld @N args, occ an MVar# primop
(define (mv-op occ . args)
  (apply app (gvar (prim-name occ)) (tyarg lifted-lev) (tyarg rw-t) (tyarg n-t) args))

;; case putMVar# m v s of s1 { DEFAULT -> k s1 }
(define (put m v s ty k)
  (let* ([s1 (fresh!)])
    (case-of (mv-op "putMVar#" m v s) (id "s1" s1 state-t 'zero) ty
      (list (alt-default (k (loc "s1" s1)))))))

;; takeMVar# m s, then k s1 x
(define (take m s ty k)
  (bind (lambda () (mv-op "takeMVar#" m s)) `((,n-t lifted)) ty k))

;; catch# @LiftedRep @Lifted @res @N (io) (h) s
(define (catch res io h s)
  (let* ([io-e (io)] [h-e (h)])
    (app (gvar (prim-name "catch#"))
         (tyarg lifted-rr) (tyarg lifted-lev) (tyarg res) (tyarg n-t) io-e h-e s)))

;; raiseIO# @Lifted @LiftedRep @N @res payload s
(define (raise-io res payload s)
  (app (gvar (prim-name "raiseIO#"))
       (tyarg lifted-lev) (tyarg lifted-rr) (tyarg n-t) (tyarg res) payload s))

;; maskAsyncExceptions# @LiftedRep @res (io) s
(define (mask res io s)
  (let* ([io-e (io)])
    (app (gvar (prim-name "maskAsyncExceptions#")) (tyarg lifted-rr) (tyarg res) io-e s)))

;; getMaskingState# s, then k s1 i
(define (get-mask s ty k)
  (bind (lambda () (app (gvar (prim-name "getMaskingState#")) s)) `((,int-u int)) ty k))

;; occ @Lifted @N args, occ an STM primop
(define (stm-op occ . args)
  (apply app (gvar (prim-name occ)) (tyarg lifted-lev) (tyarg n-t) args))

;; occ @Lifted @N args, occ a weak or stable pointer primop
(define (lev-op occ . args)
  (apply app (gvar (prim-name occ)) (tyarg lifted-lev) (tyarg n-t) args))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("catch#" "raiseIO#" "realWorld#" "(#,#)" "(#,,#)" "(#,,,#)" ":" "[]"
                    "maskAsyncExceptions#" "getMaskingState#" "newMVar#" "takeMVar#"
                    "putMVar#" "atomically#" "retry#" "catchRetry#" "readTVar#"
                    "myThreadId#" "threadStatus#" "mkWeak#" "deRefWeak#"
                    "finalizeWeak#" "keepAlive#" "makeStablePtr#" "deRefStablePtr#"))
      (list (worker-extid (lib "N") (arr int-u n-t))
            (worker-extid (lib "Ok") (arr n-t r-t))
            (worker-extid (lib "Caught") (arr n-t r-t))
            (worker-extid (lib "Dflt") r-t)
            (worker-extid (lib "P") (arrs r-t r-t p-t))
            (vanilla-extid
             (lib "newFull")
             (arrs n-t state-t (utup2-t zero-rr unlifted-rr state-t mv-t)))
            (vanilla-extid
             (lib "newT")
             (arrs n-t state-t (utup2-t zero-rr unlifted-rr state-t tv-t)))
            (vanilla-extid (lib "key") n-t))))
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
  ;; maskTake: m holds (N 4#). catch (mask (take m; catch (take an
  ;; empty MVar#) (\e -> put m back; raiseIO# e))) (\e -> take m),
  ;; then the mask state after the catch
  ,(top "maskTake" p-t
     (lambda ()
       (result p-t
         (lambda ()
           (bind (lambda () (app (gvar (lib "newFull")) (nn 4) (rw)))
                 `((,mv-t unlifted)) (res-of p-t)
             (lambda (s m)
               (bind (lambda () (mv-op "newMVar#" s)) `((,mv-t unlifted)) (res-of p-t)
                 (lambda (s em)
                   (bind
                    (lambda ()
                      (catch r-t
                        (lambda ()
                          (io-lam
                           (lambda (s)
                             (mask r-t
                               (lambda ()
                                 (io-lam
                                  (lambda (s)
                                    (take m s (res-of r-t)
                                      (lambda (s h)
                                        (catch r-t
                                          (lambda ()
                                            (io-lam
                                             (lambda (s)
                                               (take em s (res-of r-t)
                                                 (lambda (s y) (ret r-t s (ok y)))))))
                                          (lambda ()
                                            (h-lam
                                             (lambda (e s)
                                               (put m h s (res-of r-t)
                                                 (lambda (s) (raise-io r-t e s))))))
                                          s))))))
                               s))))
                        (lambda ()
                          (h-lam (lambda (e s)
                                   (take m s (res-of r-t)
                                     (lambda (s v) (ret r-t s (caught v)))))))
                        s))
                    `((,r-t lifted)) (res-of p-t)
                    (lambda (s r)
                      (get-mask s (res-of p-t)
                        (lambda (s i) (ret p-t s (pp r (ok (n-of i))))))))))))))))
  ;; maskRetry: t holds (N 8#). mask (atomically (catchRetry# retry#
  ;; (readTVar# t)), then the mask state inside the mask)
  ,(top "maskRetry" p-t
     (lambda ()
       (result p-t
         (lambda ()
           (bind (lambda () (app (gvar (lib "newT")) (nn 8) (rw)))
                 `((,tv-t unlifted)) (res-of p-t)
             (lambda (s t)
               (mask p-t
                 (lambda ()
                   (io-lam
                    (lambda (s)
                      (bind
                       (lambda ()
                         (stm-op "atomically#"
                                 (io-lam
                                  (lambda (s)
                                    (let* ([a (io-lam (lambda (s) (stm-op "retry#" s)))]
                                           [b (io-lam
                                               (lambda (s)
                                                 (app (gvar (prim-name "readTVar#"))
                                                      (tyarg lifted-lev) (tyarg rw-t)
                                                      (tyarg n-t) t s)))])
                                      (stm-op "catchRetry#" a b s))))
                                 s))
                       `((,n-t lifted)) (res-of p-t)
                       (lambda (s x)
                         (get-mask s (res-of p-t)
                           (lambda (s i) (ret p-t s (pp (ok x) (ok (n-of i)))))))))))
                 s)))))))
  ;; thread: threadStatus# of myThreadId#, its three Int#s
  ,(top "thread" rs-t
     (lambda ()
       (result rs-t
         (lambda ()
           (bind (lambda () (app (gvar (prim-name "myThreadId#")) (rw)))
                 `((,thread-t unlifted)) (res-of rs-t)
             (lambda (s t)
               (bind (lambda () (app (gvar (prim-name "threadStatus#")) t s))
                     `((,int-u int) (,int-u int) (,int-u int)) (res-of rs-t)
                 (lambda (s a b c)
                   (ret rs-t s (list-of r-t (list (ok (n-of a)) (ok (n-of b))
                                                  (ok (n-of c)))))))))))))
  ;; weak: w = mkWeak# key (N 2#) (\s -> (# s, Caught (N 3#) #)).
  ;; deRefWeak# w, finalizeWeak# w, run the finalizer, deRefWeak# w
  ,(top "weak" rs-t
     (lambda ()
       (result rs-t
         (lambda ()
           (bind (lambda ()
                   (app (gvar (prim-name "mkWeak#"))
                        (tyarg lifted-lev) (tyarg lifted-lev) (tyarg n-t) (tyarg n-t)
                        (tyarg r-t) (gvar (lib "key")) (nn 2)
                        (io-lam (lambda (s) (ret r-t s (caught (nn 3)))))
                        (rw)))
                 `((,weak-n-t unlifted)) (res-of rs-t)
             (lambda (s w)
               (bind (lambda () (lev-op "deRefWeak#" w s))
                     `((,int-u int) (,n-t lifted)) (res-of rs-t)
                 (lambda (s f1 v)
                   (bind (lambda ()
                           (app (gvar (prim-name "finalizeWeak#"))
                                (tyarg lifted-lev) (tyarg n-t) (tyarg r-t) w s))
                         `((,int-u int) (,(io-of r-t) lifted)) (res-of rs-t)
                     (lambda (s f2 fin)
                       (bind (lambda () (app fin s)) `((,r-t lifted)) (res-of rs-t)
                         (lambda (s r)
                           (bind (lambda () (lev-op "deRefWeak#" w s))
                                 `((,int-u int) (,n-t lifted)) (res-of rs-t)
                             (lambda (s f3 v3)
                               (ret rs-t s
                                    (list-of r-t
                                             (list (ok (n-of f1)) (ok v) (ok (n-of f2)) r
                                                   (ok (n-of f3)))))))))))))))))))
  ;; keepAlive = keepAlive# key realWorld# (\s -> (# s, Ok (N 7#) #)),
  ;; at an unboxed tuple
  ,(top "keepAlive" r-t
     (lambda ()
       (result r-t
         (lambda ()
           (app (gvar (prim-name "keepAlive#"))
                (tyarg lifted-lev) (tyarg (utup2-rr zero-rr lifted-rr)) (tyarg n-t)
                (tyarg rw-t) (tyarg (res-of r-t))
                (gvar (lib "key")) (rw)
                (io-lam (lambda (s) (ret r-t s (ok (nn 7))))))))))
  ;; stable: deRefStablePtr# of makeStablePtr# (N 6#)
  ,(top "stable" r-t
     (lambda ()
       (result r-t
         (lambda ()
           (bind (lambda () (lev-op "makeStablePtr#" (nn 6) (rw)))
                 `((,sptr-n-t addr)) (res-of r-t)
             (lambda (s p)
               (bind (lambda () (lev-op "deRefStablePtr#" p s))
                     `((,n-t lifted)) (res-of r-t)
                 (lambda (s x) (ret r-t s (ok x)))))))))))
