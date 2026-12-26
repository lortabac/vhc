;;; The source of tests/run/core/main/deadlock-mvar/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main takes a fresh MVar# with no catch#. Nothing
;;; else can run: the deadlock step finds main unreachable and throws
;;; it blockedIndefinitelyOnMVar (D297). The top handler prints
;;; "Uncaught exception thread blocked indefinitely in an MVar
;;; operation" and exits 1. Runs only with the native library (the
;;; native file).
(import (chezscheme) (tests core-src))

(define rw-t (prim-t "RealWorld"))
(define mv-t (mvar-t lifted-lev unit-t))

;; occ @Lifted @RealWorld @() args
(define (mv-op occ . args)
  (apply prim occ (tyarg lifted-lev) (tyarg rw-t) (tyarg unit-t) args))

(main-module '("newMVar#" "takeMVar#")
  (list
   ;; main = \s -> case newMVar# s of (# s1, m #) -> takeMVar# m s1
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io (lambda () (mv-op "newMVar#" s)) mv-t 'unlifted unlifted-rr io-unit
           (lambda (s1 m) (mv-op "takeMVar#" m s1)))))))
   run-main-top))
