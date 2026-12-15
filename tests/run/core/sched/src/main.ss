;;; The source of tests/run/core/sched/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the sched program: fork# and
;;; forkOn# children that put into an MVar#, which main waits for by
;;; spinning on yield# (Lib.wait); threadStatus# of a finished child;
;;; cmp_thread of two thread ids.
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
;; (# State# RealWorld, ty #), ty lifted
(define (res-of ty) (utup2-t zero-rr lifted-rr state-t ty))
(define (nn k) (app (gvar (lib "N")) (int k)))
(define (n-of i) (app (gvar (lib "N")) i))
(define (ok x) (app (gvar (lib "Ok")) x))
(define (pp a b) (app (gvar (lib "P")) a b))
;; P (Ok x) (Ok (N r)), r an Int#
(define (ok-pair x r) (pp (ok x) (ok (n-of r))))
(define (rw) (gvar (prim-name "realWorld#")))
;; cmp_thread :: ThreadId# -> ThreadId# -> CInt, as base's ccall
(define cmp-t (arrs thread-t thread-t state-t (utup2-t zero-rr int32-rr state-t int32-u)))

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
    [(int32) int32-rr]))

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
  (let ([s (fresh!)])
    (lam (list (id "s" s state-t 'zero)) (body (loc "s" s)))))

;; newMVar# s, then k s1 m
(define (new-mvar s ty k)
  (bind (lambda ()
          (app (gvar (prim-name "newMVar#")) (tyarg lifted-lev) (tyarg rw-t) (tyarg n-t)
               s))
        `((,mv-t unlifted)) ty k))

;; case putMVar# m v s of s1 { DEFAULT -> k s1 }
(define (put m v s ty k)
  (let ([s1 (fresh!)])
    (case-of (app (gvar (prim-name "putMVar#")) (tyarg lifted-lev) (tyarg rw-t)
                  (tyarg n-t) m v s)
             (id "s1" s1 state-t 'zero) ty
      (list (alt-default (k (loc "s1" s1)))))))

;; A child's action: \s -> (body s k), where k s1 ends it with
;; (# s1, N 0# #).
(define (child body)
  (io-lam (lambda (s) (body s (lambda (s1) (ret n-t s1 (nn 0)))))))

;; fork# @LiftedRep @N (action) s, then k s1 t
(define (fork action s ty k)
  (bind (lambda ()
          (app (gvar (prim-name "fork#")) (tyarg lifted-rr) (tyarg n-t) (action) s))
        `((,thread-t unlifted)) ty k))

;; forkOn# @LiftedRep @N cap (action) s, then k s1 t
(define (fork-on cap action s ty k)
  (bind (lambda ()
          (app (gvar (prim-name "forkOn#")) (tyarg lifted-rr) (tyarg n-t) (int cap)
               (action) s))
        `((,thread-t unlifted)) ty k))

;; Lib.wait m s, then k s1 x
(define (wait m s ty k)
  (bind (lambda () (app (gvar (lib "wait")) m s)) `((,n-t lifted)) ty k))

;; myThreadId# s, then k s1 t
(define (my-id s ty k)
  (bind (lambda () (app (gvar (prim-name "myThreadId#")) s))
        `((,thread-t unlifted)) ty k))

;; cmp_thread a b s, then k s1 (int32ToInt# c)
(define (cmp a b s ty k)
  (bind (lambda ()
          (app `(fcall ccall unsafe (static "cmp_thread" #t) #f ,cmp-t) a b s))
        `((,int32-u int32)) ty
    (lambda (s1 c) (k s1 (app (gvar (prim-name "int32ToInt#")) c)))))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("realWorld#" "(#,#)" "(#,,,#)" ":" "[]" "newMVar#" "putMVar#"
                    "fork#" "forkOn#" "myThreadId#" "threadStatus#" "int32ToInt#"))
      (list (worker-extid (lib "N") (arr int-u n-t))
            (worker-extid (lib "Ok") (arr n-t r-t))
            (worker-extid (lib "Dflt") r-t)
            (worker-extid (lib "P") (arrs r-t r-t p-t))
            (vanilla-extid (lib "wait") (arrs mv-t state-t (res-of n-t))))))
  ,@(sorted-extdecls
     (append
      ghc-extdecls
      ;; Int32#, for cmp_thread's result
      (as-extdecls static-prim-decls)
      (list
        `(extdecl ,(data (lib "N") '() (list (con (lib "N") 1 n-t `((,int-u int))))))
        `(extdecl ,(data (lib "R") '() (list (con (lib "Ok") 1 r-t `((,n-t lifted)))
                                             (con (lib "Dflt") 2 r-t '()))))
        `(extdecl ,(data (lib "P") '()
                        (list (con (lib "P") 1 p-t `((,r-t lifted) (,r-t lifted)))))))))
  ;; forked: a child puts N 5# into m; main waits for it
  ,(top "forked" r-t
     (lambda ()
       (result r-t
         (lambda ()
           (new-mvar (rw) (res-of r-t)
             (lambda (s m)
               (fork (lambda ()
                       (child (lambda (s k) (put m (nn 5) s (res-of n-t) k))))
                     s (res-of r-t)
                 (lambda (s t)
                   (wait m s (res-of r-t)
                     (lambda (s x) (ret r-t s (ok x))))))))))))
  ;; finished: threadStatus# of a child that put into m and returned:
  ;; its three Int#s
  ,(top "finished" rs-t
     (lambda ()
       (result rs-t
         (lambda ()
           (new-mvar (rw) (res-of rs-t)
             (lambda (s m)
               (fork (lambda ()
                       (child (lambda (s k) (put m (nn 1) s (res-of n-t) k))))
                     s (res-of rs-t)
                 (lambda (s t)
                   (wait m s (res-of rs-t)
                     (lambda (s x)
                       (bind (lambda () (app (gvar (prim-name "threadStatus#")) t s))
                             `((,int-u int) (,int-u int) (,int-u int)) (res-of rs-t)
                         (lambda (s a b c)
                           (ret rs-t s (list-of r-t (list (ok (n-of a)) (ok (n-of b))
                                                          (ok (n-of c)))))))))))))))))
  ;; ids: the child puts cmp_thread main child (main's id is lower);
  ;; then main's cmp_thread main main
  ,(top "ids" p-t
     (lambda ()
       (result p-t
         (lambda ()
           (my-id (rw) (res-of p-t)
             (lambda (s main)
               (new-mvar s (res-of p-t)
                 (lambda (s m)
                   (fork (lambda ()
                           (child
                            (lambda (s k)
                              (my-id s (res-of n-t)
                                (lambda (s c)
                                  (cmp main c s (res-of n-t)
                                    (lambda (s r) (put m (n-of r) s (res-of n-t) k))))))))
                         s (res-of p-t)
                     (lambda (s t)
                       (wait m s (res-of p-t)
                         (lambda (s x)
                           (cmp main main s (res-of p-t)
                             (lambda (s r) (ret p-t s (ok-pair x r))))))))))))))))
  ;; onCap: forkOn# 3#: a child puts N 7# into m
  ,(top "onCap" r-t
     (lambda ()
       (result r-t
         (lambda ()
           (new-mvar (rw) (res-of r-t)
             (lambda (s m)
               (fork-on 3 (lambda ()
                            (child (lambda (s k) (put m (nn 7) s (res-of n-t) k))))
                        s (res-of r-t)
                 (lambda (s t)
                   (wait m s (res-of r-t)
                     (lambda (s x) (ret r-t s (ok x)))))))))))))
