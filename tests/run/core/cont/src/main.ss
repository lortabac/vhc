;;; The source of tests/run/core/cont/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Module Main of the cont program: the two examples
;;; of GHC's testsuite/tests/rts/continuations (cont_simple_shift and
;;; cont_nondet_handler) and two tags from one token. Each CAF runs
;;; its IO on realWorld#.
;;;
;;; Serials go up in text order in each top: fresh! gives them, and
;;; the builders call it in that order (let*). Scheme evaluates args
;;; in any order, so a builder takes its parts as thunks.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define (lib occ) (main-name "Lib" occ))
(define (call occ . args) (apply app (gvar (lib occ)) args))
(define (rw) (gvar (prim-name "realWorld#")))
(define ints (list-t int-t))
(define pair-t (tup2-t int-t char-t))

;; Lib's types, at the type vars given (as in lib.ss).
(define (prompt-ty a) (arrs (prompt-tag-t a) (io-of a) (io-of a)))
(define (control0-ty a b)
  (arrs (prompt-tag-t a) (arr (arr (io-of b) (io-of a)) (io-of a)) (io-of b)))
(define (append-ty a) (arrs (list-t a) (list-t a) (list-t a)))
(define (amb-ty r x) (arrs (prompt-tag-t (list-t r)) x x (io-of x)))
(define (handle-ty a) (arr (arr (prompt-tag-t (list-t a)) (io-of a)) (io-of (list-t a))))
(define (forall-a ty) (forall "a" 0 type-lifted (ty (tv "a" 0))))
(define (forall-ab a b ty)
  (forall a 0 type-lifted (forall b 1 type-lifted (ty (tv a 0) (tv b 1)))))

;; (# s, v #), v :: ty lifted
(define (ret ty s v)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t) (tyarg ty) s v))

;; I# e, e an expression (core-src's boxed takes a literal)
(define (boxed-of e) (app (gvar (types-name "I#")) e))

;; \s -> (# s, v #)
(define (pure ty v) (io-lam (lambda (s) (ret ty s v))))

;; case (scrut) of (# s1, r #) -> r, r :: ty
(define (result ty scrut) (bind-io scrut ty 'lifted lifted-rr ty (lambda (s r) r)))

;; newPromptTag# @a s, then k s1 t
(define (new-tag a s ty k)
  (bind-io (lambda () (prim "newPromptTag#" (tyarg a) s))
           (prompt-tag-t a) 'unlifted unlifted-rr ty k))

;; \k s -> body k s, k :: kt
(define (k-lam kt body)
  (let* ([k (fresh!)] [s (fresh!)])
    (lam (list (id "k" k kt 'lifted) (id "s" s state-t 'zero))
         (body (loc "k" k) (loc "s" s)))))

;; \(occ :: ty) -> body occ
(define (lam1 occ ty rep body)
  (let* ([n (fresh!)]) (lam (list (id occ n ty rep)) (body (loc occ n)))))

;; case x of b { I# i -> k i }, of type ty
(define (unbox x ty k)
  (let* ([b (fresh!)] [i (fresh!)])
    (case-of x (id "b" b int-t 'lifted) ty
      (list (alt-con (types-name "I#") (list (id "i" i int-u 'int)) (k (loc "i" i)))))))

`((vhc-core 2)
  (header "main" "Main" (flags 1 () ()) ((dep "main" "Lib")) () #t)
  ,@(sorted-extids
     (append
      (ghc-extids '("newPromptTag#" "prompt#" "control0#" "realWorld#" "+#" "I#" "C#"
                    ":" "[]" "(,)" "(#,#)"))
      (list (vanilla-extid (lib "reset") (forall-a prompt-ty))
            (vanilla-extid (lib "shift") (forall-ab "a" "b" control0-ty))
            (vanilla-extid (lib "append") (forall-a append-ty))
            (vanilla-extid (lib "amb") (forall-ab "r" "x" amb-ty))
            (vanilla-extid (lib "handleNonDet") (forall-a handle-ty)))))
  ,@ghc-extdecls
  ;; shift = case newPromptTag# @[Int] realWorld# of (# s1, t #) ->
  ;;   case reset @[Int] t (\s2 -> case shift @[Int] @Int t (\k s3 ->
  ;;     case k (pure 2) s3 of (# s4, a #) ->
  ;;     case k (pure 3) s4 of (# s5, b #) -> (# s5, append a b #)) s2
  ;;   of (# s6, n #) -> (# s6, [n] #)) s1 of (# _, r #) -> r
  ;; cont_simple_shift: [2,3].
  ,(io-top! (me "shift") ints
     (lambda ()
       (new-tag ints (rw) ints
         (lambda (s1 t)
           (result ints
             (lambda ()
               (call "reset" (tyarg ints) t
                     (io-lam
                      (lambda (s2)
                        (bind-io
                         (lambda ()
                           (call "shift" (tyarg ints) (tyarg int-t) t
                                 (k-lam (arr (io-of int-t) (io-of ints))
                                   (lambda (k s3)
                                     (bind-io (lambda ()
                                                (app k (pure int-t (boxed 2)) s3))
                                              ints 'lifted lifted-rr (io-res-of ints)
                                       (lambda (s4 a)
                                         (bind-io (lambda ()
                                                    (app k (pure int-t (boxed 3)) s4))
                                                  ints 'lifted lifted-rr (io-res-of ints)
                                           (lambda (s5 b)
                                             (ret ints s5
                                                  (call "append" (tyarg int-t) a b))))))))
                                 s2))
                         int-t 'lifted lifted-rr (io-res-of ints)
                         (lambda (s6 n) (ret ints s6 (list-of int-t (list n)))))))
                     s1)))))))
  ;; nondet = case handleNonDet @[(Int,Char)] (\tag1 ->
  ;;   handleNonDet @(Int,Char) (\tag2 s ->
  ;;     case amb @(Int,Char) @Int tag2 1 2 s of (# s1, x #) ->
  ;;     case amb @[(Int,Char)] @Char tag1 'a' 'b' s1 of (# s2, y #) ->
  ;;     (# s2, (x, y) #))) realWorld# of (# _, r #) -> r
  ;; cont_nondet_handler. The capture to tag1 crosses tag2's prompt.
  ,(io-top! (me "nondet") (list-t (list-t pair-t))
     (lambda ()
       (let ([pairs (list-t pair-t)])
         (result (list-t pairs)
           (lambda ()
             (call "handleNonDet" (tyarg pairs)
                   (lam1 "tag1" (prompt-tag-t (list-t pairs)) 'unlifted
                     (lambda (tag1)
                       (call "handleNonDet" (tyarg pair-t)
                             (let* ([t2 (fresh!)] [s (fresh!)])
                               (lam (list (id "tag2" t2 (prompt-tag-t pairs) 'unlifted)
                                          (id "s" s state-t 'zero))
                                    (bind-io
                                     (lambda ()
                                       (call "amb" (tyarg pair-t) (tyarg int-t)
                                             (loc "tag2" t2)
                                             (boxed 1) (boxed 2) (loc "s" s)))
                                     int-t 'lifted lifted-rr (io-res-of pair-t)
                                     (lambda (s1 x)
                                       (bind-io
                                        (lambda ()
                                          (call "amb" (tyarg pairs) (tyarg char-t) tag1
                                                (chr #\a) (chr #\b) s1))
                                        char-t 'lifted lifted-rr (io-res-of pair-t)
                                        (lambda (s2 y)
                                          (ret pair-t s2 (tup2 int-t char-t x y)))))))))))
                   (rw)))))))
  ;; distinct = case newPromptTag# @Int realWorld# of (# s1, t1 #) ->
  ;;   case newPromptTag# @Int realWorld# of (# s2, t2 #) ->
  ;;   case prompt# @Int t1 (\s3 -> case prompt# @Int t2 (\s4 ->
  ;;     control0# @LiftedRep @Int @Int t1 (\k s5 -> (# s5, I# 7# #)) s4)
  ;;     s3 of (# s6, x #) -> case x of I# i -> (# s6, I# (i +# 100#) #)) s2
  ;;   of (# _, r #) -> r
  ;; Two tags from one token: 7. One tag would give 107.
  ,(io-top! (me "distinct") int-t
     (lambda ()
       (new-tag int-t (rw) int-t
         (lambda (s1 t1)
           (new-tag int-t (rw) int-t
             (lambda (s2 t2)
               (result int-t
                 (lambda ()
                   (prim "prompt#" (tyarg int-t) t1
                         (io-lam
                          (lambda (s3)
                            (bind-io
                             (lambda ()
                               (prim "prompt#" (tyarg int-t) t2
                                     (io-lam
                                      (lambda (s4)
                                        (prim "control0#" (tyarg lifted-rr) (tyarg int-t)
                                              (tyarg int-t) t1
                                              (k-lam (arr (io-of int-t) (io-of int-t))
                                                (lambda (k s5) (ret int-t s5 (boxed 7))))
                                              s4)))
                                     s3))
                             int-t 'lifted lifted-rr (io-res-of int-t)
                             (lambda (s6 x)
                               (unbox x (io-res-of int-t)
                                 (lambda (i)
                                   (ret int-t s6 (boxed-of (prim "+#" i (int 100))))))))))
                         s2))))))))))
