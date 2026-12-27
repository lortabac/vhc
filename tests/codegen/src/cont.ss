;;; The source of tests/codegen/cont.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; The continuation primops (D301): tests/unit/codegen.ss compiles
;;; it, loads it and calls the tops.
;;;
;;; Serials go up in text order in each top: fresh! gives them, and
;;; the builders call it in that order (let*). Scheme evaluates args
;;; in any order, so a builder takes its parts as thunks.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Cont" occ))
(define tag-t (prompt-tag-t int-t))
;; IO Int
(define io-int (io-of int-t))
;; (# State# RealWorld, Int #)
(define res-t (io-res-of int-t))

;; (# s, e #), e :: Int
(define (ret s e)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t) (tyarg int-t) s e))
;; (# s, e #), e :: Int#
(define (ret-u s e)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg int-rr) (tyarg state-t) (tyarg int-u) s e))
(define (plus a b) (prim "+#" a b))
;; I# e, e an expression (core-src's boxed takes a literal)
(define (boxed-of e) (app (gvar (types-name "I#")) e))

;; newPromptTag# @Int s, then k s1 t
(define (new-tag s ty k)
  (bind-io (lambda () (prim "newPromptTag#" (tyarg int-t) s))
           tag-t 'unlifted unlifted-rr ty k))

;; prompt# @Int t (body) s
(define (prompt t body s)
  (let* ([b (body)]) (prim "prompt#" (tyarg int-t) t b s)))

;; control0# @rr @Int @bt t (f) s
(define (control0 rr bt t f s)
  (let* ([fe (f)]) (prim "control0#" (tyarg rr) (tyarg int-t) (tyarg bt) t fe s)))

;; \k s -> body k s, k :: (State# -> (# State#, b #)) -> IO Int
(define (k-lam rr bt body)
  (let* ([k (fresh!)] [s (fresh!)])
    (lam (list (id "k" k (arrs (arr state-t (utup2-t zero-rr rr state-t bt)) io-int)
                   'lifted)
               (id "s" s state-t 'zero))
         (body (loc "k" k) (loc "s" s)))))

;; case x of b { I# i -> k i }, of type ty
(define (unbox x ty k)
  (let* ([b (fresh!)] [i (fresh!)])
    (case-of x (id "b" b int-t 'lifted) ty
      (list (alt-con (types-name "I#") (list (id "i" i int-u 'int)) (k (loc "i" i)))))))

;; \s -> (# s, n# #), an action at Int#
(define (act-u n) (io-lam (lambda (s) (ret-u s (int n)))))

;; The tail of atInt and twice: newPromptTag#, then a prompt# around
;; case control0# @IntRep @Int @Int# t f s2 of (# s5, i #) ->
;; (# s5, I# (i +# 1#) #).
(define (resumed f)
  (lambda ()
    (io-lam
     (lambda (s)
       (new-tag s res-t
         (lambda (s1 t)
           (prompt t
                   (lambda ()
                     (io-lam
                      (lambda (s2)
                        (bind-io (lambda () (control0 int-rr int-u t f s2))
                                 int-u 'int int-rr res-t
                                 (lambda (s5 i) (ret s5 (boxed-of (plus i (int 1)))))))))
                   s1)))))))

`((vhc-core 2)
  (header "main" "Cont" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  ,@(ghc-extids '("newPromptTag#" "prompt#" "control0#" "+#" "I#" "(#,#)"))
  ,@ghc-extdecls
  ;; distinct = \s -> case newPromptTag# @Int s of (# s1, t1 #) ->
  ;;   case newPromptTag# @Int s of (# s2, t2 #) ->
  ;;   prompt# @Int t1 (\s3 -> case prompt# @Int t2 (\s4 ->
  ;;     control0# @LiftedRep @Int @Int t1 (\k s5 -> (# s5, I# 7# #)) s4)
  ;;     s3 of (# s6, x #) -> case x of I# i -> (# s6, I# (i +# 100#) #)) s2
  ;; Both newPromptTag# calls take s. Two tags: 7. One tag: 107.
  ,(io-top! (me "distinct") io-int
     (lambda ()
       (io-lam
        (lambda (s)
          (new-tag s res-t
            (lambda (s1 t1)
              (new-tag s res-t
                (lambda (s2 t2)
                  (prompt t1
                          (lambda ()
                            (io-lam
                             (lambda (s3)
                               (bind-io
                                (lambda ()
                                  (prompt t2
                                          (lambda ()
                                            (io-lam
                                             (lambda (s4)
                                               (control0 lifted-rr int-t t1
                                                         (lambda ()
                                                           (k-lam lifted-rr int-t
                                                                  (lambda (k s5)
                                                                    (ret s5 (boxed 7)))))
                                                         s4))))
                                          s3))
                                int-t 'lifted lifted-rr res-t
                                (lambda (s6 x)
                                  (unbox x res-t
                                         (lambda (i)
                                           (ret s6 (boxed-of (plus i (int 100)))))))))))
                          s2)))))))))
  ;; atInt: control0# at Int#, k resumed once with \s -> (# s, 41# #).
  ;; 42.
  ,(io-top! (me "atInt") io-int
     (resumed (lambda ()
                (k-lam int-rr int-u (lambda (k s3) (app k (act-u 41) s3))))))
  ;; twice: k resumed twice, with 1# then 2#: 2 + 3 = 5. The prompt is
  ;; gone after the capture, so each resume comes back here.
  ,(io-top! (me "twice") io-int
     (resumed
      (lambda ()
        (k-lam int-rr int-u
               (lambda (k s)
                 (bind-io (lambda () (app k (act-u 1) s)) int-t 'lifted lifted-rr res-t
                   (lambda (s1 a)
                     (bind-io (lambda () (app k (act-u 2) s1))
                              int-t 'lifted lifted-rr res-t
                       (lambda (s2 b)
                         (unbox a res-t
                           (lambda (x)
                             (unbox b res-t
                               (lambda (y) (ret s2 (boxed-of (plus x y)))))))))))))))))
