;;; The source of tests/run/core/ghc-internal/weak-finalize.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. A small GHC.Internal.Weak.Finalize for
;;; tests/run/core/main: runFinalizerBatch is a runtime root, so it
;;; must be there. It is base's loop, runFinalizerBatch n arr: the
;;; finalizers of arr from n-1 down to 0, each under catch#. Base's
;;; also labels the thread and passes exceptions to
;;; getFinalizerExceptionHandler. Here exceptions are dropped.
(import (chezscheme) (tests core-src))

;; State# RealWorld -> State# RealWorld: a finalizer
(define fin-t (arr state-t state-t))
(define array-t (prim-t "Array#" lifted-lev fin-t))
;; (# fin #)
(define solo-fin-t `(tcon ,(types-name "Solo#") ,lifted-rr ,fin-t))

;; Array# @{l} (a :: TYPE (BoxedRep l)): GHC.Internal.Prim's, not in
;; ghc-extdecls (it would change every fixture).
(define array-decl
  `(extdecl
    (prim ,(prim-name "Array#")
          ((tcb (tybndr (l "l" 0) (tcon ,(types-name "Levity"))) (named inferred))
           (tcb (tybndr (l "a" 1) ,(prim-t "TYPE" (prom "BoxedRep" (tv "l" 0))))
                anon))
          ,(prim-t "TYPE" unlifted-rr))))

;; The body of go: i = 0 ends, else the finalizer i-1 runs under catch#.
(define (go-body arr go i s1)
  (let* ([f (fresh!)] [t (fresh!)] [io (fresh!)]
         [prev (lambda () (prim "-#" (loc "i" i) (int 1)))])
    (case-of (loc "i" i) (id "f" f int-u 'int) io-unit
      (list
       (alt-default
        (case-of (app (gvar (prim-name "indexArray#")) (tyarg lifted-lev) (tyarg fin-t)
                      (loc "arr" arr) (prev))
                 (id "t" t solo-fin-t '(tuple lifted)) io-unit
          (list (alt-con (types-name "MkSolo#") (list (id "io" io fin-t 'lifted))
                  (then-io
                   (lambda ()
                     ;; let*: the serials go up in text order
                     (let* ([run (let ([s2 (fresh!)])
                                   (lam (list (id "s2" s2 state-t 'zero))
                                     (then-st
                                      (lambda () (app (loc "io" io) (loc "s2" s2)))
                                      io-unit
                                       (lambda (s3) (ret-unit s3)))))]
                            [drop (let* ([e (fresh!)] [s4 (fresh!)])
                                    (lam (list (id "e" e exc-t 'lifted)
                                               (id "s4" s4 state-t 'zero))
                                      (ret-unit (loc "s4" s4))))])
                       (catch-io unit-t run drop (loc "s1" s1))))
                   io-unit
                   (lambda (s5) (app (loc "go" go) (prev) s5)))))))
       (alt-int 0 (ret-unit (loc "s1" s1)))))))

`((vhc-core 2)
  (header "ghc-internal" "GHC.Internal.Weak.Finalize" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Tuple")
           (dep "ghc-internal" "GHC.Internal.Types"))
          () #t)
  ,@(ghc-extids '("(#,#)" "()" "I#" "MkSolo#" "-#" "catch#" "indexArray#"))
  ,@(sorted-extdecls (cons array-decl main-extdecls))
  ;; runFinalizerBatch = \n arr s -> case n of I# n# ->
  ;;   letrec go = \i s1 -> case i of
  ;;     { DEFAULT -> case indexArray# arr (i -# 1#) of (# io #) ->
  ;;         case catch# (\s2 -> case io s2 of s3 -> (# s3, () #))
  ;;                     (\e s2 -> (# s2, () #)) s1 of
  ;;           (# s4, _ #) -> go (i -# 1#) s4
  ;;     ; 0# -> (# s1, () #) }
  ;;   in go n# s
  ,(io-top! `(e "ghc-internal" "GHC.Internal.Weak.Finalize" "runFinalizerBatch")
            (arrs int-t array-t (io-of unit-t))
     (lambda ()
       (let* ([n (fresh!)] [arr (fresh!)] [s (fresh!)]
              [nb (fresh!)] [nu (fresh!)] [go (fresh!)] [i (fresh!)] [s1 (fresh!)])
         (lam (list (id "n" n int-t 'lifted) (id "arr" arr array-t 'unlifted)
                    (id "s" s state-t 'zero))
           (case-of (loc "n" n) (id "nb" nb int-t 'lifted) io-unit
             (list
              (alt-con (types-name "I#") (list (id "nu" nu int-u 'int))
                (letrec-in
                 (list (list (id "go" go (arrs int-u (io-of unit-t)) 'lifted)
                             (lam (list (id "i" i int-u 'int) (id "s1" s1 state-t 'zero))
                               (go-body arr go i s1))))
                 (app (loc "go" go) (loc "nu" nu) (loc "s" s)))))))))))
