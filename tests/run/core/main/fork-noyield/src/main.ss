;;; The source of tests/run/core/main/fork-noyield/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main forks a child that writes "child" into
;;; stdout's buffer, then writes "main" and returns with no yield. The
;;; child still runs: the exit gives the other threads one turn before
;;; the flush, as GHC's hs_exit. Exit 0.
(import (chezscheme) (tests core-src))

(main-module '("fork#")
  (list
   ;; main = \s -> case fork# @LiftedRep @() child s of (# s1, t #) ->
   ;;   putBuf "main\n"# s1
   ;; child = \s -> putBuf "child\n"# s
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io (lambda ()
                    (prim "fork#" (tyarg lifted-rr) (tyarg unit-t)
                          (io-lam (lambda (s) (put-buf "child\n" s)))
                          s))
                  thread-t 'unlifted unlifted-rr io-unit
           (lambda (s1 t) (put-buf "main\n" s1)))))))
   run-main-top))
