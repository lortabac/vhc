;;; The source of tests/lower/static-scope.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore.
;;;
;;; Static forms and what is in scope at the site: closed local lets
;;; the form uses (a local recursive go, a local rec CAF xs, a chain of
;;; nonrec lets), a site inside the rec group it uses, a site under a
;;; type lambda and an alt that binds an existential (two type
;;; binders, outer first), a site in a top-level rec group, strict
;;; lets (case rhs of x { DEFAULT -> … }): alone, after a lazy let, of
;;; an unlifted x, with a static form as rhs.
;;;
;;; Serials go up in text order in each top: fresh! gives them, and
;;; the builders call it in that order (let*).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "StaticScope" occ))
(define (sp-name occ) `(e "ghc-internal" "GHC.Internal.StaticPtr" ,occ))
(define make-static `(e "ghc-internal" "GHC.Internal.StaticPtr.Internal" "makeStatic"))
(define (sp-t a) `(tcon ,(sp-name "StaticPtr") ,a))
(define info-t `(tcon ,(sp-name "StaticPtrInfo")))
(define word64-u (prim-t "Word64#"))
(define loc-t (tup2-t int-t int-t))

;; The decls makeStatic's TYPE names, as the plugin's externals give
;; them (GHC.Internal.StaticPtr), and the prims they need.
(define static-decls
  (list
   `(prim ,(prim-name "Addr#") () ,(prim-t "TYPE" addr-rr))
   `(prim ,(prim-name "Word64#") () ,(prim-t "TYPE" `(tprom ,(types-name "Word64Rep"))))
   (data (sp-name "StaticPtr") (list (tcb "a" 0))
         (list (con (sp-name "StaticPtr") 1 (sp-t (tv "a" 0))
                    `((,word64-u word64) (,word64-u word64) (,info-t lifted)
                      (,(tv "a" 0) lifted)))))
   (data (sp-name "StaticPtrInfo") '()
         (list (con (sp-name "StaticPtrInfo") 1 info-t
                    `((,(list-t char-t) lifted) (,(list-t char-t) lifted)
                      (,loc-t lifted)))))))

;; makeStatic :: forall a. (Int, Int) -> a -> StaticPtr a
(define make-static-extid
  (vanilla-extid make-static
                 (forall "a" 0 type-lifted (arrs loc-t (tv "a" 0) (sp-t (tv "a" 0))))))

(define counter 0)
(define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
(define (top! occ ty build) (set! counter 0) (top-bind (me occ) ty (build)))

;; (I# line, I# col)
(define (src-loc line col) (tup2 int-t int-t (boxed line) (boxed col)))

;; makeStatic @ty (line, col) e
(define (static ty line col e)
  (app (gvar make-static) (tyarg ty) (src-loc line col) e))

(define int-int (arr int-t int-t))

;; data Box = forall a. Box a
(define box-name (me "Box"))
(define box-t `(tcon ,box-name))
(define box-decl
  `(data ,box-name () ,type-lifted
         ((con ,box-name 1 ((tybndr (l "a" 0) ,type-lifted)) ()
               ((field one (tv (l "a" 0)) lifted (srcbang unpnone strnone) lazy #f))
               ,box-t ,box-name ((reparg (tv (l "a" 0)) lifted #f)) #f))))

;; case scrut of p { _ -> rhs }, p of type pt
(define (case-default scrut p pt ty rhs)
  (case-of scrut (id "p" p pt 'lifted) ty (list (alt-default rhs))))

;; case scrut of x { _ -> rhs }, x of type xt: let !x = scrut
(define (strict-let x xt scrut ty rhs)
  (case-of scrut (id "x" x xt 'lifted) ty (list (alt-default rhs))))

`((vhc-core 2)
  (header "main" "StaticScope" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Base"))
          ((export nsvar ,(me "localGo"))) #t)
  ,box-decl
  ,@(sorted-extids (cons make-static-extid (ghc-extids '("I#" "(,)" ":" "+#"))))
  ,@(sorted-extdecls (append ghc-extdecls (as-extdecls static-decls)))
  ;; localGo = \n -> let go = \k -> go k in makeStatic @(Int -> Int)
  ;; (1, 2) go: a local recursive function
  ,(top! "localGo" (arr int-t (sp-t int-int))
     (lambda ()
       (let* ([n (fresh!)] [go (fresh!)] [k (fresh!)])
         (lam (list (id "n" n int-t 'lifted))
              (letrec-in (list (list (id "go" go int-int 'lifted)
                                     (lam (list (id "k" k int-t 'lifted))
                                          (app (loc "go" go) (loc "k" k)))))
                         (static int-int 1 2 (loc "go" go)))))))
  ;; localXs = let xs = 1 : xs in makeStatic @[Int] (3, 4) xs: a local
  ;; rec CAF
  ,(top! "localXs" (sp-t (list-t int-t))
     (lambda ()
       (let* ([xs (fresh!)])
         (letrec-in (list (list (id "xs" xs (list-t int-t) 'lifted)
                                (cons-of int-t (boxed 1) (loc "xs" xs))))
                    (static (list-t int-t) 3 4 (loc "xs" xs))))))
  ;; chain = let c = I# 5 in let u = I# 6 in let d = (c, c) in
  ;; makeStatic @(Int, Int) (5, 6) d: d needs c, u is not taken
  ,(top! "chain" (sp-t loc-t)
     (lambda ()
       (let* ([c (fresh!)] [u (fresh!)] [d (fresh!)])
         (let-in (id "c" c int-t 'lifted) (boxed 5)
           (let-in (id "u" u int-t 'lifted) (boxed 6)
             (let-in (id "d" d loc-t 'lifted) (tup2 int-t int-t (loc "c" c) (loc "c" c))
               (static loc-t 5 6 (loc "d" d))))))))
  ;; selfGo = let go = \k -> case makeStatic @(Int -> Int) (7, 8) go
  ;; of p { _ -> k } in go: the site is in the rec group it uses
  ,(top! "selfGo" int-int
     (lambda ()
       (let* ([go (fresh!)] [k (fresh!)] [p (fresh!)])
         (letrec-in (list (list (id "go" go int-int 'lifted)
                                (lam (list (id "k" k int-t 'lifted))
                                     (case-default (static int-int 7 8 (loc "go" go))
                                                   p (sp-t int-int) int-t (loc "k" k)))))
                    (loc "go" go)))))
  ;; two = \@c (b :: Box) -> case b of Box @a x -> case makeStatic
  ;; @(c -> a -> a) (9, 10) (\u v -> v) of p { _ -> I# 0 }: c from a
  ;; lam, a from an alt; the site's type args are c then a
  ,(top! "two" (forall "c" 0 type-lifted (arr box-t int-t))
     (lambda ()
       ;; The TYPE's binder takes serial 0.
       (let* ([ty-c (fresh!)] [c (fresh!)] [b (fresh!)] [s (fresh!)] [a (fresh!)]
              [x (fresh!)] [u (fresh!)] [v (fresh!)] [p (fresh!)]
              [cv (tv "c" c)] [av (tv "a" a)]
              [ft (arrs cv av av)])
         (lam (list (tybndr "c" c type-lifted) (id "b" b box-t 'lifted))
              (case-of (loc "b" b) (id "s" s box-t 'lifted) int-t
                (list (alt-con box-name
                               (list (tybndr "a" a type-lifted) (id "x" x av 'lifted))
                               (case-default
                                (static ft 9 10
                                        (lam (list (id "u" u cv 'lifted)
                                                   (id "v" v av 'lifted))
                                             (loc "v" v)))
                                p (sp-t ft) int-t (boxed 0)))))))))
  ;; rf = \n -> case makeStatic @(Int -> Int) (11, 12) rf of p { _ -> n }:
  ;; a site in a top-level rec group
  ,(begin
     (set! counter 0)
     (top-rec (me "rf") int-int
              (let* ([n (fresh!)] [p (fresh!)])
                (lam (list (id "n" n int-t 'lifted))
                     (case-default (static int-int 11 12 (gvar (me "rf")))
                                   p (sp-t int-int) int-t (loc "n" n))))))
  ;; bangX = \n -> case I# 35 of x { _ -> (makeStatic @Int (13, 14) x,
  ;; makeStatic @Int (15, 16) x) }: let !x = …
  ,(top! "bangX" (arr int-t (tup2-t (sp-t int-t) (sp-t int-t)))
     (lambda ()
       (let* ([n (fresh!)] [x (fresh!)])
         (lam (list (id "n" n int-t 'lifted))
              (strict-let x int-t (boxed 35) (tup2-t (sp-t int-t) (sp-t int-t))
                          (tup2 (sp-t int-t) (sp-t int-t)
                                (static int-t 13 14 (loc "x" x))
                                (static int-t 15 16 (loc "x" x))))))))
  ;; bangChain = let c = I# 5 in case c of x { _ -> makeStatic @Int
  ;; (17, 18) x }: a strict let that needs a lazy one
  ,(top! "bangChain" (sp-t int-t)
     (lambda ()
       (let* ([c (fresh!)] [x (fresh!)])
         (let-in (id "c" c int-t 'lifted) (boxed 5)
           (strict-let x int-t (loc "c" c) (sp-t int-t)
                       (static int-t 17 18 (loc "x" x)))))))
  ;; bangUnl = case 1# +# 2# of y { _ -> makeStatic @Int (19, 20)
  ;; (I# y) }: a strict let of an unlifted y
  ,(top! "bangUnl" (sp-t int-t)
     (lambda ()
       (let* ([y (fresh!)])
         (case-of (app (gvar (prim-name "+#")) (int 1) (int 2))
                  (id "y" y int-u 'int) (sp-t int-t)
                  (list (alt-default
                         (static int-t 19 20
                                 (app (gvar (types-name "I#")) (loc "y" y)))))))))
  ;; bangNest = case makeStatic @Int (21, 22) (I# 1) of x { _ ->
  ;; makeStatic @(StaticPtr Int) (23, 24) x }: the strict let's rhs is
  ;; a static form; the copy must hold its top, not a second form
  ,(top! "bangNest" (sp-t (sp-t int-t))
     (lambda ()
       (let* ([x (fresh!)])
         (strict-let x (sp-t int-t) (static int-t 21 22 (boxed 1)) (sp-t (sp-t int-t))
                     (static (sp-t int-t) 23 24 (loc "x" x)))))))
