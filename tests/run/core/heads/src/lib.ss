;;; The source of tests/run/core/heads/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the heads program (M3/S07.T02, D255).
;;; Each shape is \b x -> (case b of …) ARG. ARG is a let, or an app
;;; whose head is a case, a cast, a let or a lam. The outer head is a
;;; case, so ARG's rep comes from its own type. Main calls the shapes.
;;;
;;; Serials go up in text order in each top: fresh! gives them.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define (top-var occ) (gvar (me occ)))
(define (prim op . args) (apply app (gvar (prim-name op)) args))
(define (ibox x) (app (gvar (types-name "I#")) x))
(define two-t (utup2-t int-rr int-rr int-u int-u))
(define two-rep '(tuple int int))
(define (two a b)
  (app (gvar (types-name "(#,#)"))
       (tyarg int-rr) (tyarg int-rr) (tyarg int-u) (tyarg int-u)
       a b))
(define ii-t (arr int-t int-t))
(define iu-t (arr int-t int-u))
(define shape-t (arrs bool-t int-t int-t))
;; newtype NU = NU (Int -> Int#)
(define nu-t `(tcon ,(me "NU")))
(define (to-nu e) `(cast ,e (co representational ,iu-t ,nu-t)))
(define (from-nu e) `(cast ,e (co representational ,nu-t ,iu-t)))

(define counter 0)
(define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
(define (top occ ty build) (set! counter 0) (top-bind (me occ) ty (build)))

;; case b of bb { False -> f; True -> t }, of type ty
(define (pick b ty f t)
  (let ([bb (fresh!)])
    (case-of (loc "b" b) (id "bb" bb bool-t 'lifted) ty
      (list (alt-con (types-name "False") '() f)
            (alt-con (types-name "True") '() t)))))

;; case b of bb { DEFAULT -> e }, of type ty
(define (pick1 b ty e)
  (let ([bb (fresh!)])
    (case-of (loc "b" b) (id "bb" bb bool-t 'lifted) ty (list (alt-default e)))))

;; \b x -> body b x, b :: Bool, x :: Int
(define (bx-lam body)
  (let* ([b (fresh!)] [x (fresh!)])
    (lam (list (id "b" b bool-t 'lifted) (id "x" x int-t 'lifted))
         (body b (loc "x" x)))))

;; \y -> k y, y :: Int
(define (int-lam k)
  (let ([y (fresh!)]) (lam (list (id "y" y int-t 'lifted)) (k (loc "y" y)))))

;; case y of yb { I# n -> k n }, of type ty
(define (unbox-in y ty k)
  (let* ([yb (fresh!)] [n (fresh!)])
    (case-of y (id "yb" yb int-t 'lifted) ty
      (list (alt-con (types-name "I#") (list (id "n" n int-u 'int)) (k (loc "n" n)))))))

;; \y -> case y of I# n -> I# (k n)
(define (int-op k)
  (int-lam (lambda (y) (unbox-in y int-t (lambda (n) (ibox (k n)))))))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  (newtype ,(me "NU") () ,type-lifted
    ,(con (me "NU") 1 nu-t `((,iu-t lifted)))
    ,(me "N:NU"))
  (axiom ,(me "N:NU") representational ,(me "NU")
    ((branch () () () () ,iu-t ())))
  ,@(ghc-extids '("+#" "*#" "quotInt#" "I#" "False" "True" "(#,#)"))
  ,@ghc-extdecls
  ;; Helpers.
  ;; inc = \y -> case y of I# n -> I# (n +# 1#)
  ,(top "inc" ii-t
     (lambda () (int-op (lambda (n) (prim "+#" n (int 1))))))
  ;; dbl = \y -> case y of I# n -> I# (n *# 2#)
  ,(top "dbl" ii-t
     (lambda () (int-op (lambda (n) (prim "*#" n (int 2))))))
  ;; unbox = \y -> case y of I# n -> n
  ,(top "unbox" iu-t
     (lambda () (int-lam (lambda (y) (unbox-in y int-u (lambda (n) n))))))
  ;; pair2 = \y -> case y of I# n -> (# n, n *# 10# #)
  ,(top "pair2" (arr int-t two-t)
     (lambda ()
       (int-lam (lambda (y)
                  (unbox-in y two-t (lambda (n) (two n (prim "*#" n (int 10)))))))))
  ;; divZ = \y -> case y of I# n -> I# (quotInt# n 0#): fails if run
  ,(top "divZ" ii-t
     (lambda ()
       (int-op (lambda (n) (prim "quotInt#" n (int 0))))))
  ;; nUnbox = unbox |> co: an NU
  ,(top "nUnbox" nu-t (lambda () (to-nu (top-var "unbox"))))
  ;; sinkL = \y -> y
  ,(top "sinkL" ii-t (lambda () (int-lam (lambda (y) y))))
  ;; sinkU = \y -> I# y, y :: Int#
  ,(top "sinkU" (arr int-u int-t)
     (lambda ()
       (let ([y (fresh!)])
         (lam (list (id "y" y int-u 'int)) (ibox (loc "y" y))))))
  ;; sinkT = \t -> case t of (# p, q #) -> I# (p +# q)
  ,(top "sinkT" (arr two-t int-t)
     (lambda ()
       (let* ([t (fresh!)] [t1 (fresh!)] [p (fresh!)] [q (fresh!)])
         (lam (list (id "t" t two-t two-rep))
              (case-of (loc "t" t) (id "t1" t1 two-t two-rep) int-t
                (list (alt-con (types-name "(#,#)")
                               (list (id "p" p int-u 'int) (id "q" q int-u 'int))
                               (ibox (prim "+#" (loc "p" p) (loc "q" q))))))))))
  ;; kZero = \y -> I# 0#: never looks at y
  ,(top "kZero" ii-t (lambda () (int-lam (lambda (y) (ibox (int 0))))))
  ;; The shapes.
  ;; caseCase = \b x -> (case b of {False -> sinkL; True -> inc})
  ;;   ((case b of {False -> inc; True -> dbl}) x): veritas's shape
  ,(top "caseCase" shape-t
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b ii-t (top-var "sinkL") (top-var "inc"))]
                        [g (pick b ii-t (top-var "inc") (top-var "dbl"))])
                   (app h (app g x)))))))
  ;; caseUnl = \b x -> (case b of _ -> sinkU) ((case b of _ -> unbox) x)
  ,(top "caseUnl" shape-t
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick1 b (arr int-u int-t) (top-var "sinkU"))]
                        [g (pick1 b iu-t (top-var "unbox"))])
                   (app h (app g x)))))))
  ;; caseTup = \b x -> (case b of _ -> sinkT) ((case b of _ -> pair2) x)
  ,(top "caseTup" shape-t
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick1 b (arr two-t int-t) (top-var "sinkT"))]
                        [g (pick1 b (arr int-t two-t) (top-var "pair2"))])
                   (app h (app g x)))))))
  ;; caseLazy = \b x -> (case b of _ -> kZero) ((case b of _ -> divZ) x):
  ;; the arg is a thunk nobody forces
  ,(top "caseLazy" shape-t
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick1 b ii-t (top-var "kZero"))]
                        [g (pick1 b ii-t (top-var "divZ"))])
                   (app h (app g x)))))))
  ;; castCase = \b x -> (case b of _ -> sinkU) (((case b of _ -> nUnbox) |> co) x)
  ,(top "castCase" shape-t
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick1 b (arr int-u int-t) (top-var "sinkU"))]
                        [g (pick1 b nu-t (top-var "nUnbox"))])
                   (app h (app (from-nu g) x)))))))
  ;; letHead = \b x -> (case b of _ -> sinkU)
  ;;   ((let f = \y -> unbox (inc y) in f) x)
  ,(top "letHead" shape-t
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick1 b (arr int-u int-t) (top-var "sinkU"))]
                        [f (fresh!)]
                        [rhs (int-lam
                              (lambda (y)
                                (app (top-var "unbox") (app (top-var "inc") y))))])
                   (app h (app (let-in (id "f" f iu-t 'lifted) rhs (loc "f" f)) x)))))))
  ;; letArg = \b x -> (case b of _ -> sinkL) (let y = inc x in dbl y)
  ,(top "letArg" shape-t
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick1 b ii-t (top-var "sinkL"))]
                        [y (fresh!)])
                   (app h (let-in (id "y" y int-t 'lifted) (app (top-var "inc") x)
                                  (app (top-var "dbl") (loc "y" y)))))))))
  ;; lamHead = \b x -> (case b of _ -> sinkU)
  ;;   ((\y -> case y of I# n -> n *# 3#) x)
  ,(top "lamHead" shape-t
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick1 b (arr int-u int-t) (top-var "sinkU"))]
                        [f (int-lam
                            (lambda (y)
                              (unbox-in y int-u (lambda (n) (prim "*#" n (int 3))))))])
                   (app h (app f x)))))))
  ;; letUnl = \b x -> (case b of _ -> sinkU) (let y = inc x in unbox y):
  ;; an Int# let arg
  ,(top "letUnl" shape-t
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick1 b (arr int-u int-t) (top-var "sinkU"))]
                        [y (fresh!)])
                   (app h (let-in (id "y" y int-t 'lifted) (app (top-var "inc") x)
                                  (app (top-var "unbox") (loc "y" y))))))))))
