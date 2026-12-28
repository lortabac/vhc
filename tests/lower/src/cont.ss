;;; The source of tests/lower/cont.vcore: make gen-vcore-fixtures
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; The continuation primops: newPromptTag# in a case, two calls from
;;; one token, prompt# and control0# in tail and bound. The last top
;;; gives the diag (#21868), so the test lowers the tops one at a
;;; time.
;;;
;;; Serials go up in text order in each top: fresh! gives them, and
;;; the builders call it in that order (let*).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Cont" occ))
(define (types-t occ) `(tcon ,(types-name occ)))
(define tag-t (prompt-tag-t int-t))
;; IO Int
(define io-int (io-of int-t))
;; (# State# RealWorld, Int# #)
(define io-u-t (utup2-t zero-rr int-rr state-t int-u))
;; (# Int#, Int# #) and its rep
(define two-t (utup2-t int-rr int-rr int-u int-u))
(define two-rr (utup2-rr int-rr int-rr))

(define counter 0)
(define (fresh!) (let ([k counter]) (set! counter (+ k 1)) k))
(define (top occ ty build) (set! counter 0) (top-bind (me occ) ty (build)))

;; (# s, v #), v of type vt and rep vr
(define (ret vr vt s v)
  (app (gvar (types-name "(#,#)"))
       (tyarg zero-rr) (tyarg vr) (tyarg state-t) (tyarg vt)
       s v))

;; newPromptTag# @Int s
(define (new-tag s) (app (gvar (prim-name "newPromptTag#")) (tyarg int-t) s))

;; case scrut of t { (# s1, x #) -> k s1 x }, x :: PromptTag# Int
(define (bind-tag scrut ty k)
  (let* ([t (fresh!)] [s1 (fresh!)] [x (fresh!)])
    (case-of scrut
             (id "t" t (utup2-t zero-rr unlifted-rr state-t tag-t) '(tuple zero unlifted))
             ty
      (list (alt-con (types-name "(#,#)")
                     (list (id "s1" s1 state-t 'zero) (id "x" x tag-t 'unlifted))
              (k (loc "s1" s1) (loc "x" x)))))))

;; \t (x :: xt) s -> body t x s, x named occ
(define (tag-lam occ xt body)
  (let* ([t (fresh!)] [x (fresh!)] [s (fresh!)])
    (lam (list (id "t" t tag-t 'unlifted) (id occ x xt 'lifted) (id "s" s state-t 'zero))
         (body (loc "t" t) (loc occ x) (loc "s" s)))))

;; control0# @vr @Int @vt t (\k s1 -> (# s1, d #)) s, k :: (State#
;; RealWorld -> (# State# RealWorld, vt #)) -> IO Int
(define (control-app vr vt t d s)
  (let* ([k (fresh!)] [s1 (fresh!)])
    (app (gvar (prim-name "control0#"))
         (tyarg vr) (tyarg int-t) (tyarg vt)
         t
         (lam (list (id "k" k (arr (arr state-t (utup2-t zero-rr vr state-t vt)) io-int)
                        'lifted)
                    (id "s1" s1 state-t 'zero))
              (ret lifted-rr int-t (loc "s1" s1) d))
         s)))

;; case scrut of (# s1, i #) -> (# s1, i +# 1# #)
(define (bump scrut)
  (let* ([t (fresh!)] [s1 (fresh!)] [i (fresh!)])
    (case-of scrut (id "t" t io-u-t '(tuple zero int)) io-u-t
      (list (alt-con (types-name "(#,#)")
                     (list (id "s1" s1 state-t 'zero) (id "i" i int-u 'int))
              (ret int-rr int-u (loc "s1" s1)
                   (app (gvar (prim-name "+#")) (loc "i" i) (int 1))))))))

(define tags-res-t (utup3-t zero-rr unlifted-rr unlifted-rr state-t tag-t tag-t))

`((vhc-core 2)
  (header "main" "Cont" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Base")) () #t)
  ,@(ghc-extids '("newPromptTag#" "prompt#" "control0#" "+#" "I#" "(#,#)" "(#,,#)"))
  ,@ghc-extdecls
  ;; tags = \s -> case newPromptTag# @Int s of (# s1, x #) ->
  ;;   case newPromptTag# @Int s of (# s1', x' #) -> (# s1', x, x' #)
  ;; Both calls take the same s: they must stay two.
  ,(top "tags" (arr state-t tags-res-t)
     (lambda ()
       (let* ([s (fresh!)])
         (lam (list (id "s" s state-t 'zero))
              (bind-tag (new-tag (loc "s" s)) tags-res-t
                (lambda (s1 a)
                  (bind-tag (new-tag (loc "s" s)) tags-res-t
                    (lambda (s2 b)
                      (app (gvar (types-name "(#,,#)"))
                           (tyarg zero-rr) (tyarg unlifted-rr) (tyarg unlifted-rr)
                           (tyarg state-t) (tyarg tag-t) (tyarg tag-t)
                           s2 a b)))))))))
  ;; pTail = \t m s -> prompt# @Int t m s: in tail, m not forced
  ,(top "pTail" (arrs tag-t io-int io-int)
     (lambda ()
       (tag-lam "m" io-int
         (lambda (t m s) (app (gvar (prim-name "prompt#")) (tyarg int-t) t m s)))))
  ;; pBound = \t m s -> case prompt# @Int t m s of (# s1, x #) ->
  ;;   case x of I# i -> (# s1, i +# 1# #)
  ,(top "pBound" (arrs tag-t io-int (arr state-t io-u-t))
     (lambda ()
       (tag-lam "m" io-int
         (lambda (t m s)
           (let* ([c (fresh!)] [s1 (fresh!)] [x (fresh!)] [b (fresh!)] [i (fresh!)])
             (case-of (app (gvar (prim-name "prompt#")) (tyarg int-t) t m s)
                      (id "c" c (io-res-of int-t) '(tuple zero lifted)) io-u-t
               (list (alt-con (types-name "(#,#)")
                              (list (id "s1" s1 state-t 'zero) (id "x" x int-t 'lifted))
                       (case-of (loc "x" x) (id "b" b int-t 'lifted) io-u-t
                         (list (alt-con (types-name "I#") (list (id "i" i int-u 'int))
                                 (ret int-rr int-u (loc "s1" s1)
                                      (app (gvar (prim-name "+#")) (loc "i" i)
                                           (int 1))))))))))))))
  ;; cTail = \t d s -> control0# @IntRep @Int @Int# t
  ;;   (\k s1 -> (# s1, d #)) s: one value, in tail
  ,(top "cTail" (arrs tag-t int-t (arr state-t io-u-t))
     (lambda ()
       (tag-lam "d" int-t (lambda (t d s) (control-app int-rr int-u t d s)))))
  ;; cBound = \t d s -> case control0# … s of (# s1, i #) ->
  ;;   (# s1, i +# 1# #): bound, a let-values of one value
  ,(top "cBound" (arrs tag-t int-t (arr state-t io-u-t))
     (lambda ()
       (tag-lam "d" int-t (lambda (t d s) (bump (control-app int-rr int-u t d s))))))
  ;; cTwo = \t d s -> control0# @(TupleRep '[IntRep, IntRep]) @Int
  ;;   @(# Int#, Int# #) t (\k s1 -> (# s1, d #)) s: two values, GHC
  ;; doesn't support it (#21868). The diag.
  ,(top "cTwo" (arrs tag-t int-t (arr state-t (utup2-t zero-rr two-rr state-t two-t)))
     (lambda ()
       (tag-lam "d" int-t (lambda (t d s) (control-app two-rr two-t t d s))))))
