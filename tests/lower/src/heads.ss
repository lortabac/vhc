;;; The source of tests/lower/heads.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;;
;;; Args whose head is no var (M3/S07.T02, D255). Each top is
;;; \b … -> (case b of _ -> sink) ARG: the outer head is a case, so
;;; ARG has no slot rep and its own type gives the rep (expr-rep, as
;;; GHC's exprType). tests/unit/lower.ss checks the IR.
;;;
;;; Serials go up in text order in each top: fresh! gives them.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Heads" occ))
(define (top-var occ) (gvar (me occ)))
(define (types-t occ) `(tcon ,(types-name occ)))
(define (ibox x) (app (gvar (types-name "I#")) x))
(define two-t (utup2-t int-rr int-rr int-u int-u))
(define two-rep '(tuple int int))
(define (two a b)
  (app (gvar (types-name "(#,#)"))
       (tyarg int-rr) (tyarg int-rr) (tyarg int-u) (tyarg int-u)
       a b))
(define ii-t (arr int-t int-t))
(define iu-t (arr int-t int-u))
;; newtype NU = NU (Int -> Int#)
(define nu-t `(tcon ,(me "NU")))
(define (to-nu e) `(cast ,e (co representational ,iu-t ,nu-t)))
(define (from-nu e) `(cast ,e (co representational ,nu-t ,iu-t)))
;; forall (r :: RuntimeRep) (a :: TYPE r). Int -> a
(define (poly-t r a)
  (forall "r" r (types-t "RuntimeRep")
    (forall "a" a (prim-t "TYPE" (tv "r" r))
      (arr int-t (tv "a" a)))))

(define counter 0)
(define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
(define (top occ ty build) (set! counter 0) (top-bind (me occ) ty (build)))

;; case b of bb { DEFAULT -> e }, of type ty
(define (pick b ty e)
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

`((vhc-core 2)
  (header "main" "Heads" (flags 1 () ()) () () #t)
  (newtype ,(me "NU") () ,type-lifted
    ,(con (me "NU") 1 nu-t `((,iu-t lifted)))
    ,(me "N:NU"))
  (axiom ,(me "N:NU") representational ,(me "NU")
    ((branch () () () () ,iu-t ())))
  ,@(ghc-extids '("I#" "(#,#)"))
  ,@ghc-extdecls
  ;; Helpers: the sinks and the inner heads.
  ;; inc = \y -> y
  ,(top "inc" ii-t (lambda () (int-lam (lambda (y) y))))
  ;; unbox = \y -> case y of I# n -> n
  ,(top "unbox" iu-t
     (lambda ()
       (int-lam (lambda (y) (unbox-in y int-u (lambda (n) n))))))
  ;; pair2 = \y -> case y of I# n -> (# n, n #)
  ,(top "pair2" (arr int-t two-t)
     (lambda ()
       (int-lam (lambda (y) (unbox-in y two-t (lambda (n) (two n n)))))))
  ;; nUnbox = unbox |> co: an NU
  ,(top "nUnbox" nu-t (lambda () (to-nu (top-var "unbox"))))
  ;; sinkL = \y -> y
  ,(top "sinkL" ii-t (lambda () (int-lam (lambda (y) y))))
  ;; sinkU = \y -> I# y, y :: Int#
  ,(top "sinkU" (arr int-u int-t)
     (lambda ()
       (let ([y (fresh!)])
         (lam (list (id "y" y int-u 'int)) (ibox (loc "y" y))))))
  ;; sinkT = \t -> case t of (# p, q #) -> I# p
  ,(top "sinkT" (arr two-t int-t)
     (lambda ()
       (let* ([t (fresh!)] [t1 (fresh!)] [p (fresh!)] [q (fresh!)])
         (lam (list (id "t" t two-t two-rep))
              (case-of (loc "t" t) (id "t1" t1 two-t two-rep) int-t
                (list (alt-con (types-name "(#,#)")
                               (list (id "p" p int-u 'int) (id "q" q int-u 'int))
                               (ibox (loc "p" p)))))))))
  ;; sinkF = \f -> f
  ,(top "sinkF" (arr ii-t ii-t)
     (lambda ()
       (let ([f (fresh!)])
         (lam (list (id "f" f ii-t 'lifted)) (loc "f" f)))))
  ;; The tops.
  ;; caseCase = \b x -> (case b of _ -> sinkL) ((case b of _ -> inc) x):
  ;; veritas's shape. A lifted arg: a thunk.
  ,(top "caseCase" (arrs bool-t int-t int-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b ii-t (top-var "sinkL"))]
                        [g (pick b ii-t (top-var "inc"))])
                   (app h (app g x)))))))
  ;; caseUnl = \b x -> (case b of _ -> sinkU) ((case b of _ -> unbox) x):
  ;; an Int# arg, evaluated before the apply
  ,(top "caseUnl" (arrs bool-t int-t int-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b (arr int-u int-t) (top-var "sinkU"))]
                        [g (pick b iu-t (top-var "unbox"))])
                   (app h (app g x)))))))
  ;; caseTup = \b x -> (case b of _ -> sinkT) ((case b of _ -> pair2) x):
  ;; a tuple arg, two atoms
  ,(top "caseTup" (arrs bool-t int-t int-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b (arr two-t int-t) (top-var "sinkT"))]
                        [g (pick b (arr int-t two-t) (top-var "pair2"))])
                   (app h (app g x)))))))
  ;; caseForall = \b x (g :: forall r (a :: TYPE r). Int -> a) ->
  ;;   (case b of _ -> sinkU) ((case b of _ -> g) @IntRep @Int# x):
  ;; the rep comes from the type args
  ,(top "caseForall" (arrs bool-t int-t (poly-t 0 1) int-t)
     (lambda ()
       ;; Serials in text order: the top's TYPE has 0 and 1, g's
       ;; TYPE and the inner case's TYPE have their own.
       (let* ([ty-r (fresh!)] [ty-a (fresh!)] [b (fresh!)] [x (fresh!)] [g (fresh!)]
              [g-r (fresh!)] [g-a (fresh!)])
         (lam (list (id "b" b bool-t 'lifted) (id "x" x int-t 'lifted)
                    (id "g" g (poly-t g-r g-a) 'lifted))
              (let* ([h (pick b (arr int-u int-t) (top-var "sinkU"))]
                     [bb (fresh!)] [c-r (fresh!)] [c-a (fresh!)]
                     [f (case-of (loc "b" b) (id "bb" bb bool-t 'lifted) (poly-t c-r c-a)
                          (list (alt-default (loc "g" g))))])
                (app h (app f (tyarg int-rr) (tyarg int-u) (loc "x" x))))))))
  ;; letHead = \b x -> (case b of _ -> sinkU) ((let f = unbox in f) x):
  ;; f's TYPE from its binder
  ,(top "letHead" (arrs bool-t int-t int-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b (arr int-u int-t) (top-var "sinkU"))]
                        [f (fresh!)])
                   (app h (app (let-in (id "f" f iu-t 'lifted) (top-var "unbox")
                                       (loc "f" f))
                               x)))))))
  ;; letArg = \b x -> (case b of _ -> sinkL) (let y = inc x in inc y):
  ;; a let arg, a thunk
  ,(top "letArg" (arrs bool-t int-t int-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b ii-t (top-var "sinkL"))]
                        [y (fresh!)])
                   (app h (let-in (id "y" y int-t 'lifted) (app (top-var "inc") x)
                                  (app (top-var "inc") (loc "y" y)))))))))
  ;; castCase = \b x -> (case b of _ -> sinkU)
  ;;   (((case b of _ -> nUnbox) |> co) x): the co's right type, not NU
  ,(top "castCase" (arrs bool-t int-t int-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b (arr int-u int-t) (top-var "sinkU"))]
                        [g (pick b nu-t (top-var "nUnbox"))])
                   (app h (app (from-nu g) x)))))))
  ;; castVar = \b x (n :: NU) -> (case b of _ -> sinkU) ((n |> co) x)
  ,(top "castVar" (arrs bool-t int-t nu-t int-t)
     (lambda ()
       (let* ([b (fresh!)] [x (fresh!)] [n (fresh!)])
         (lam (list (id "b" b bool-t 'lifted) (id "x" x int-t 'lifted)
                    (id "n" n nu-t 'lifted))
              (let ([h (pick b (arr int-u int-t) (top-var "sinkU"))])
                (app h (app (from-nu (loc "n" n)) (loc "x" x))))))))
  ;; lamHead = \b x -> (case b of _ -> sinkU) ((\y -> case y of I# n -> n) x)
  ,(top "lamHead" (arrs bool-t int-t int-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b (arr int-u int-t) (top-var "sinkU"))]
                        [y (fresh!)]
                        [f (lam (list (id "y" y int-t 'lifted))
                                (unbox-in (loc "y" y) int-u (lambda (n) n)))])
                   (app h (app f x)))))))
  ;; lamPartial = \b x -> (case b of _ -> sinkF) ((\y z -> inc z) x):
  ;; a fun, lifted
  ,(top "lamPartial" (arrs bool-t int-t ii-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b (arr ii-t ii-t) (top-var "sinkF"))]
                        [y (fresh!)]
                        [z (fresh!)]
                        [f (lam (list (id "y" y int-t 'lifted) (id "z" z int-t 'lifted))
                                (app (top-var "inc") (loc "z" z)))])
                   (app h (app f x)))))))
  ;; tyLamHead = \b (u :: Int#) -> (case b of _ -> sinkU)
  ;;   ((\@(a :: TYPE IntRep) (y :: a) -> y) @Int# u): y's rep from a's
  ;; kind
  ,(top "tyLamHead" (arrs bool-t int-u int-t)
     (lambda ()
       (let* ([b (fresh!)] [u (fresh!)])
         (lam (list (id "b" b bool-t 'lifted) (id "u" u int-u 'int))
              (let* ([h (pick b (arr int-u int-t) (top-var "sinkU"))]
                     [a (fresh!)]
                     [y (fresh!)]
                     [f (lam (list (tybndr "a" a (prim-t "TYPE" int-rr))
                                   (id "y" y (tv "a" a) 'int))
                             (loc "y" y))])
                (app h (app f (tyarg int-u) (loc "u" u))))))))
  ;; letUnl = \b x -> (case b of _ -> sinkU) (let y = inc x in unbox y):
  ;; an Int# let arg, an eval, no thunk
  ,(top "letUnl" (arrs bool-t int-t int-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b (arr int-u int-t) (top-var "sinkU"))]
                        [y (fresh!)])
                   (app h (let-in (id "y" y int-t 'lifted) (app (top-var "inc") x)
                                  (app (top-var "unbox") (loc "y" y)))))))))
  ;; recHead = \b x -> (case b of _ -> sinkU) ((letrec f = unbox in f) x):
  ;; a rec let head
  ,(top "recHead" (arrs bool-t int-t int-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b (arr int-u int-t) (top-var "sinkU"))]
                        [f (fresh!)]
                        [g (letrec-in (list (list (id "f" f iu-t 'lifted)
                                                  (top-var "unbox")))
                                      (loc "f" f))])
                   (app h (app g x)))))))
  ;; shadowL = \b x -> (case b of _ -> sinkL)
  ;;   ((let f = unbox in let f = inc in f) x): the inner f, lifted
  ,(top "shadowL" (arrs bool-t int-t int-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b ii-t (top-var "sinkL"))]
                        [f1 (fresh!)]
                        [f2 (fresh!)]
                        [g (let-in (id "f" f1 iu-t 'lifted) (top-var "unbox")
                                   (let-in (id "f" f2 ii-t 'lifted) (top-var "inc")
                                           (loc "f" f2)))])
                   (app h (app g x)))))))
  ;; shadowU = \b x -> (case b of _ -> sinkU)
  ;;   ((let f = inc in let f = unbox in f) x): the inner f, an Int#
  ,(top "shadowU" (arrs bool-t int-t int-t)
     (lambda ()
       (bx-lam (lambda (b x)
                 (let* ([h (pick b (arr int-u int-t) (top-var "sinkU"))]
                        [f1 (fresh!)]
                        [f2 (fresh!)]
                        [g (let-in (id "f" f1 ii-t 'lifted) (top-var "inc")
                                   (let-in (id "f" f2 iu-t 'lifted) (top-var "unbox")
                                           (loc "f" f2)))])
                   (app h (app g x)))))))
  ;; repHead = \b (u :: Int#) -> (case b of _ -> sinkU)
  ;;   ((\@(r :: RuntimeRep) @(a :: TYPE r) (y :: a) -> y) @IntRep @Int# u):
  ;; a's kind doesn't give a rep, y's REP (int) does
  ,(top "repHead" (arrs bool-t int-u int-t)
     (lambda ()
       (let* ([b (fresh!)] [u (fresh!)])
         (lam (list (id "b" b bool-t 'lifted) (id "u" u int-u 'int))
              (let* ([h (pick b (arr int-u int-t) (top-var "sinkU"))]
                     [r (fresh!)]
                     [a (fresh!)]
                     [y (fresh!)]
                     [f (lam (list (tybndr "r" r (types-t "RuntimeRep"))
                                   (tybndr "a" a (prim-t "TYPE" (tv "r" r)))
                                   (id "y" y (tv "a" a) 'int))
                             (loc "y" y))])
                (app h (app f (tyarg int-rr) (tyarg int-u) (loc "u" u)))))))))
