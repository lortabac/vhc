;;; The source of tests/run/core/blackhole/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the blackhole program: threads that
;;; force one shared thunk while another thread evaluates it. Each top
;;; gives a log, newest first: what each thread did, in order.
;;;
;;; - order: A owns sh and blocks on gate; B, C, D block on sh. They
;;;   wake newest first (GHC).
;;; - promote: A yields inside sh; B blocks on sh, which moves A to
;;;   the front of the run queue (GHC); C only logs.
;;;
;;; The GHC mirror of both is in the comment at the end.
;;;
;;; Serials go up in text order in each top: fresh! gives them, and
;;; the builders call it in that order (let*). Scheme evaluates args
;;; in any order, so a builder takes its parts as thunks.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define n-t `(tcon ,(lib "N")))
(define ls-t (list-t n-t))
(define rw-t (prim-t "RealWorld"))
;; (# State# RealWorld, ty #), ty lifted
(define (res-of ty) (utup2-t zero-rr lifted-rr state-t ty))
(define n-res (res-of n-t))
(define (nn k) (app (gvar (lib "N")) (int k)))
(define (rw) (gvar (prim-name "realWorld#")))

;;; Serials

;; A counter: the builders nest, and the numbers must go up in text
;; order. A mutable global is fine in a fixture source.
(define counter 0)
(define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
(define (top occ ty build) (set! counter 0) (top-bind (me occ) ty (build)))

;;; Builders. ty is the type of the case they build; k builds the body.

;; case (scrut) of t { (# s1, x #) -> k s1 x }, x :: xty with rep
(define (bind scrut xty rep ty k)
  (let* ([e (scrut)]
         [t (fresh!)]
         [s1 (fresh!)]
         [x (fresh!)]
         [rr (if (eq? rep 'lifted) lifted-rr unlifted-rr)])
    (case-of e (id "t" t (utup2-t zero-rr rr state-t xty) `(tuple zero ,rep)) ty
      (list (alt-con (types-name "(#,#)")
                     (list (id "s1" s1 state-t 'zero) (id "x" x xty rep))
              (k (loc "s1" s1) (loc "x" x)))))))

;; case (scrut) of t { (# s1, r #) -> r }, r :: ty
(define (result ty scrut)
  (bind scrut ty 'lifted ty (lambda (s r) r)))

;; (# s, v #), v :: ty
(define (ret ty s v)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t) (tyarg ty)
       s v))

;; case (scrut) of s1 { DEFAULT -> k s1 }, scrut a State#
(define (then scrut ty k)
  (let* ([e (scrut)]
         [s1 (fresh!)])
    (case-of e (id "s1" s1 state-t 'zero) ty
      (list (alt-default (k (loc "s1" s1)))))))

;; occ @Lifted @RealWorld @elt args, an MVar# primop
(define (mv-op occ elt . args)
  (apply app (gvar (prim-name occ)) (tyarg lifted-lev) (tyarg rw-t) (tyarg elt) args))

;; newMVar# s, then k s1 m. m holds elt.
(define (new-mvar elt s ty k)
  (bind (lambda () (mv-op "newMVar#" elt s)) (mvar-t lifted-lev elt) 'unlifted ty k))

;; putMVar# m v s, then k s1
(define (put elt m v s ty k)
  (then (lambda () (mv-op "putMVar#" elt m v s)) ty k))

;; takeMVar# m s, then k s1 x
(define (take elt m s ty k)
  (bind (lambda () (mv-op "takeMVar#" elt m s)) elt 'lifted ty k))

;; yield# s, then k s1
(define (yield s ty k)
  (then (lambda () (app (gvar (prim-name "yield#")) s)) ty k))

;; say: takeMVar# logv, put back x : the log, then k s1
(define (say logv x s ty k)
  (take ls-t logv s ty
    (lambda (s l) (put ls-t logv (cons-of n-t x l) s ty k))))

;; case v of x { DEFAULT -> k x }: forces v
(define (force-value v ty k)
  (let* ([x (fresh!)])
    (case-of v (id "x" x n-t 'lifted) ty
      (list (alt-default (k (loc "x" x)))))))

;; let occ = (rhs) in (body occ), occ :: ty: a thunk
(define (let-thunk occ ty rhs body)
  (let* ([n (fresh!)]
         [r (rhs)])
    (let-in (id occ n ty 'lifted) r (body (loc occ n)))))

;; \s -> (body s)
(define (io-lam body)
  (let ([s (fresh!)])
    (lam (list (id "s" s state-t 'zero)) (body (loc "s" s)))))

;; A child: \s -> (body s), ending with putMVar# done (N 0#), then
;; (# s, N 0# #).
(define (child done body)
  (io-lam (lambda (s)
            (body s (lambda (s)
                      (put n-t done (nn 0) s n-res
                        (lambda (s) (ret n-t s (nn 0)))))))))

;; fork# @LiftedRep @N (action) s, then k s1
(define (fork action s ty k)
  (bind (lambda ()
          (app (gvar (prim-name "fork#")) (tyarg lifted-rr) (tyarg n-t) (action) s))
        thread-t 'unlifted ty (lambda (s t) (k s))))

;; Forks each child of actions (thunks) in order, then k s1
(define (fork-all actions s ty k)
  (if (null? actions)
      (k s)
      (fork (car actions) s ty
        (lambda (s) (fork-all (cdr actions) s ty k)))))

;; Takes done n times, then k s1
(define (take-n n done s ty k)
  (if (= n 0)
      (k s)
      (take n-t done s ty
        (lambda (s x) (take-n (- n 1) done s ty k)))))

;; New logv (holding []) and done, then (k s logv done)
(define (setup s ty k)
  (new-mvar ls-t s ty
    (lambda (s logv)
      (put ls-t logv (nil-of n-t) s ty
        (lambda (s)
          (new-mvar n-t s ty
            (lambda (s done) (k s logv done))))))))

;; Takes done n times, then the log: (# s, log #)
(define (finish n done logv s ty)
  (take-n n done s ty
    (lambda (s) (take ls-t logv s ty (lambda (s l) (ret ls-t s l))))))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("realWorld#" "(#,#)" ":" "[]" "newMVar#" "putMVar#" "takeMVar#"
                    "fork#" "yield#"))
      (list (worker-extid (lib "N") (arr int-u n-t)))))
  ,@(sorted-extdecls
     (append
      ghc-extdecls
      (list
        `(extdecl ,(data (lib "N") '() (list (con (lib "N") 1 n-t `((,int-u int)))))))))
  ;; order: sh takes gate. Children 1-4 force sh, then log their
  ;; number. Main yields (1 claims sh, 2-4 block on it), then fills
  ;; gate.
  ,(top "order" ls-t
     (lambda ()
       (result ls-t
         (lambda ()
           (new-mvar n-t (rw) (res-of ls-t)
             (lambda (s gate)
               (setup s (res-of ls-t)
                 (lambda (s logv done)
                   (let-thunk "sh" n-t
                     (lambda ()
                       (result n-t (lambda () (mv-op "takeMVar#" n-t gate (rw)))))
                     (lambda (sh)
                       (fork-all
                        (map (lambda (k)
                               (lambda ()
                                 (child done
                                   (lambda (s next)
                                     (force-value sh n-res
                                       (lambda (x) (say logv (nn k) s n-res next)))))))
                             '(1 2 3 4))
                        s (res-of ls-t)
                        (lambda (s)
                          (yield s (res-of ls-t)
                            (lambda (s)
                              (put n-t gate (nn 42) s (res-of ls-t)
                                (lambda (s)
                                  (finish 4 done logv s (res-of ls-t))))))))))))))))))
  ;; promote: sh logs 1, yields, logs 2, gives N 42#. Child A forces
  ;; sh, then logs 3; B forces sh and logs its value; C logs 5.
  ,(top "promote" ls-t
     (lambda ()
       (result ls-t
         (lambda ()
           (setup (rw) (res-of ls-t)
             (lambda (s logv done)
               (let-thunk "sh" n-t
                 (lambda ()
                   (say logv (nn 1) (rw) n-t
                     (lambda (s)
                       (yield s n-t
                         (lambda (s)
                           (say logv (nn 2) s n-t (lambda (s) (nn 42))))))))
                 (lambda (sh)
                   (fork-all
                    (list
                     (lambda ()
                       (child done
                         (lambda (s next)
                           (force-value sh n-res
                             (lambda (x) (say logv (nn 3) s n-res next))))))
                     (lambda ()
                       (child done
                         (lambda (s next)
                           (force-value sh n-res
                             (lambda (x) (say logv x s n-res next))))))
                     (lambda ()
                       (child done (lambda (s next) (say logv (nn 5) s n-res next)))))
                    s (res-of ls-t)
                    (lambda (s) (finish 3 done logv s (res-of ls-t)))))))))))))

;;; The GHC mirror (expected checked with GHC 9.14.1, -O0 and -O1:
;;; [2,3,4,1] and [42,5,3,2,1]):
;;;
;;;   say logv k = takeMVar logv >>= \l -> putMVar logv (k : l)
;;;   order = do
;;;     gate <- newEmptyMVar; logv <- newMVar []; done <- newEmptyMVar
;;;     let sh = unsafePerformIO (takeMVar gate) :: Int
;;;     forM_ [1, 2, 3, 4] $ \k ->
;;;       forkIO (evaluate sh >> say logv k >> putMVar done ())
;;;     yield
;;;     putMVar gate 42
;;;     replicateM_ 4 (takeMVar done)
;;;     takeMVar logv
;;;   promote = do
;;;     logv <- newMVar []; done <- newEmptyMVar
;;;     let sh = unsafePerformIO (say logv 1 >> yield >> say logv 2 >> return 42) :: Int
;;;     _ <- forkIO (evaluate sh >> say logv 3 >> putMVar done ())
;;;     _ <- forkIO (evaluate sh >>= say logv >> putMVar done ())
;;;     _ <- forkIO (say logv 5 >> putMVar done ())
;;;     replicateM_ 3 (takeMVar done)
;;;     takeMVar logv
