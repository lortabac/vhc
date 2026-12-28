;;; The source of tests/run/core/cont/lib.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Lib of the cont program: GHC's ContIO
;;; (testsuite/tests/rts/continuations) with no PromptTag box: the
;;; functions take PromptTag# a. IO a is the plain function type.
;;; Then append, and the nondeterminism handler of cont_nondet_handler
;;; with its Choice effect inlined (choose, amb, handleNonDet).
;;;
;;; Serials go up in text order in each top, the TYPE's binders first:
;;; fresh! gives them, and the builders call it in that order (let*).
;;; Scheme evaluates args in any order, so a builder takes its parts
;;; as thunks.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Lib" occ))
(define (call occ . args) (apply app (gvar (me occ)) args))

;; The types, at the type vars given.
(define (prompt-ty a) (arrs (prompt-tag-t a) (io-of a) (io-of a)))
(define (control0-ty a b)
  (arrs (prompt-tag-t a) (arr (arr (io-of b) (io-of a)) (io-of a)) (io-of b)))
(define (append-ty a) (arrs (list-t a) (list-t a) (list-t a)))
(define (choose-ty r) (arr (prompt-tag-t (list-t r)) (io-of bool-t)))
(define (amb-ty r x) (arrs (prompt-tag-t (list-t r)) x x (io-of x)))
(define (handle-ty a) (arr (arr (prompt-tag-t (list-t a)) (io-of a)) (io-of (list-t a))))

;; forall a. (ty a), its binder serial 0; forall a b. (ty a b), 0 and 1
(define (forall-a ty) (forall "a" 0 type-lifted (ty (tv "a" 0))))
(define (forall-ab a b ty)
  (forall a 0 type-lifted (forall b 1 type-lifted (ty (tv a 0) (tv b 1)))))

;; (# s, v #), v :: ty lifted
(define (ret ty s v)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t) (tyarg ty) s v))

;; \s -> (# s, v #)
(define (pure ty v) (io-lam (lambda (s) (ret ty s v))))

;; A type binder with a fresh serial, and its tv.
(define (ty-bndr occ)
  (let ([n (fresh!)]) (values (tybndr occ n type-lifted) (tv occ n))))

;; A lifted, unlifted or zero binder with a fresh serial, and its var.
(define (bndr occ ty rep)
  (let ([n (fresh!)]) (values (id occ n ty rep) (loc occ n))))

`((vhc-core 2)
  (header "main" "Lib" (flags 1 () ()) () () #t)
  ,@(ghc-extids '("newPromptTag#" "prompt#" "control0#" ":" "[]" "(#,#)" "True" "False"))
  ,@ghc-extdecls
  ;; prompt = \@a t m s -> prompt# @a t m s
  ,(io-top! (me "prompt") (forall-a prompt-ty)
     (lambda ()
       (fresh!)
       (let*-values ([(ab a) (ty-bndr "a")]
                     [(tb t) (bndr "t" (prompt-tag-t a) 'unlifted)]
                     [(mb m) (bndr "m" (io-of a) 'lifted)]
                     [(sb s) (bndr "s" state-t 'zero)])
         (lam (list ab tb mb sb) (prim "prompt#" (tyarg a) t m s)))))
  ;; control0 = \@a @b t f s -> control0# @LiftedRep @a @b t
  ;;   (\k s1 -> f (\m s2 -> k m s2) s1) s
  ,(io-top! (me "control0") (forall-ab "a" "b" control0-ty)
     (lambda ()
       (fresh!) (fresh!)
       (let*-values ([(ab a) (ty-bndr "a")]
                     [(bb b) (ty-bndr "b")]
                     [(tb t) (bndr "t" (prompt-tag-t a) 'unlifted)]
                     [(fb f) (bndr "f" (arr (arr (io-of b) (io-of a)) (io-of a)) 'lifted)]
                     [(sb s) (bndr "s" state-t 'zero)]
                     [(kb k) (bndr "k" (arr (io-of b) (io-of a)) 'lifted)]
                     [(s1b s1) (bndr "s1" state-t 'zero)]
                     [(mb m) (bndr "m" (io-of b) 'lifted)]
                     [(s2b s2) (bndr "s2" state-t 'zero)])
         (lam (list ab bb tb fb sb)
              (prim "control0#" (tyarg lifted-rr) (tyarg a) (tyarg b) t
                    (lam (list kb s1b) (app f (lam (list mb s2b) (app k m s2)) s1))
                    s)))))
  ;; reset = prompt: an alias top, as in ContIO
  ,(top-bind (me "reset") (forall-a prompt-ty) (gvar (me "prompt")))
  ;; shift = \@a @b t f s -> control0 @a @b t
  ;;   (\k s1 -> reset @a t (f (\m s2 -> reset @a t (k m) s2)) s1) s
  ,(io-top! (me "shift") (forall-ab "a" "b" control0-ty)
     (lambda ()
       (fresh!) (fresh!)
       (let*-values ([(ab a) (ty-bndr "a")]
                     [(bb b) (ty-bndr "b")]
                     [(tb t) (bndr "t" (prompt-tag-t a) 'unlifted)]
                     [(fb f) (bndr "f" (arr (arr (io-of b) (io-of a)) (io-of a)) 'lifted)]
                     [(sb s) (bndr "s" state-t 'zero)]
                     [(kb k) (bndr "k" (arr (io-of b) (io-of a)) 'lifted)]
                     [(s1b s1) (bndr "s1" state-t 'zero)]
                     [(mb m) (bndr "m" (io-of b) 'lifted)]
                     [(s2b s2) (bndr "s2" state-t 'zero)])
         (lam (list ab bb tb fb sb)
              (call "control0" (tyarg a) (tyarg b) t
                    (lam (list kb s1b)
                         (call "reset" (tyarg a) t
                               (app f (lam (list mb s2b)
                                           (call "reset" (tyarg a) t (app k m) s2)))
                               s1))
                    s)))))
  ;; append = \@a xs ys -> case xs of { [] -> ys; z : zs -> z : append @a zs ys }
  ,(io-top-rec! (me "append") (forall-a append-ty)
     (lambda ()
       (fresh!)
       (let*-values ([(ab a) (ty-bndr "a")]
                     [(xsb xs) (bndr "xs" (list-t a) 'lifted)]
                     [(ysb ys) (bndr "ys" (list-t a) 'lifted)]
                     [(cb c) (bndr "xs1" (list-t a) 'lifted)]
                     [(zb z) (bndr "z" a 'lifted)]
                     [(zsb zs) (bndr "zs" (list-t a) 'lifted)])
         (lam (list ab xsb ysb)
              (case-of xs cb (list-t a)
                (list (alt-con (types-name "[]") '() ys)
                      (alt-con (types-name ":") (list zb zsb)
                        (cons-of a z (call "append" (tyarg a) zs ys)))))))))
  ;; choose = \@r t s0 -> control0 @[r] @Bool t (\k s ->
  ;;   case prompt @[r] t (k (\s -> (# s, True #))) s of (# s1, xs #) ->
  ;;   case prompt @[r] t (k (\s -> (# s, False #))) s1 of (# s2, ys #) ->
  ;;   (# s2, append @r xs ys #)) s0
  ;; That is `send tag Choice`, with handleNonDet's handler inlined:
  ;; liftA2 (++) (k' True) (k' False), k' = prompt tag . k . pure.
  ,(io-top! (me "choose") (forall "r" 0 type-lifted (choose-ty (tv "r" 0)))
     (lambda ()
       (fresh!)
       (let*-values ([(rb r) (ty-bndr "r")]
                     [(tb t) (bndr "t" (prompt-tag-t (list-t r)) 'unlifted)]
                     [(s0b s0) (bndr "s0" state-t 'zero)]
                     [(kb k) (bndr "k" (arr (io-of bool-t) (io-of (list-t r))) 'lifted)]
                     [(sb s) (bndr "s" state-t 'zero)])
         (let ([res-t (io-res-of (list-t r))]
               [resume (lambda (b s) (call "prompt" (tyarg (list-t r)) t
                                           (app k (pure bool-t b)) s))])
           (lam (list rb tb s0b)
                (call "control0" (tyarg (list-t r)) (tyarg bool-t) t
                      (lam (list kb sb)
                           (bind-io (lambda () (resume true s))
                                    (list-t r) 'lifted lifted-rr res-t
                             (lambda (s1 xs)
                               (bind-io (lambda () (resume false s1)) (list-t r) 'lifted
                                        lifted-rr res-t
                                 (lambda (s2 ys)
                                   (ret (list-t r) s2
                                        (call "append" (tyarg r) xs ys)))))))
                      s0))))))
  ;; amb = \@r @x t a b s -> case choose @r t s of (# s1, c #) ->
  ;;   case c of { False -> (# s1, b #); True -> (# s1, a #) }
  ,(io-top! (me "amb") (forall-ab "r" "x" amb-ty)
     (lambda ()
       (fresh!) (fresh!)
       (let*-values ([(rb r) (ty-bndr "r")]
                     [(xb x) (ty-bndr "x")]
                     [(tb t) (bndr "t" (prompt-tag-t (list-t r)) 'unlifted)]
                     [(ab a) (bndr "a" x 'lifted)]
                     [(bb b) (bndr "b" x 'lifted)]
                     [(sb s) (bndr "s" state-t 'zero)])
         (lam (list rb xb tb ab bb sb)
              (bind-io (lambda () (call "choose" (tyarg r) t s)) bool-t 'lifted lifted-rr
                       (io-res-of x)
                (lambda (s1 c)
                  (let-values ([(cb c1) (bndr "c1" bool-t 'lifted)])
                    (case-of c cb (io-res-of x)
                      (list (alt-con (types-name "False") '() (ret x s1 b))
                            (alt-con (types-name "True") '() (ret x s1 a)))))))))))
  ;; handleNonDet = \@a f s -> case newPromptTag# @[a] s of (# s1, t #) ->
  ;;   prompt# @[a] t (\s2 -> case f t s2 of (# s3, x #) -> (# s3, [x] #)) s1
  ,(io-top! (me "handleNonDet") (forall-a handle-ty)
     (lambda ()
       (fresh!)
       (let*-values ([(ab a) (ty-bndr "a")]
                     [(fb f) (bndr "f" (arr (prompt-tag-t (list-t a)) (io-of a)) 'lifted)]
                     [(sb s) (bndr "s" state-t 'zero)])
         (let ([res-t (io-res-of (list-t a))])
           (lam (list ab fb sb)
                (bind-io (lambda () (prim "newPromptTag#" (tyarg (list-t a)) s))
                         (prompt-tag-t (list-t a)) 'unlifted unlifted-rr res-t
                  (lambda (s1 t)
                    (prim "prompt#" (tyarg (list-t a)) t
                          (io-lam
                           (lambda (s2)
                             (bind-io (lambda () (app f t s2)) a 'lifted lifted-rr res-t
                               (lambda (s3 x)
                                 (ret (list-t a) s3 (cons-of a x (nil-of a)))))))
                          s1)))))))))
