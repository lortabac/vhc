;;; The source of tests/run/core/main/preempt/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main forks a child that loops for ever and never
;;; allocates, then writes "main" into stdout's buffer and returns.
;;; The exit gives the child a turn; the timer takes the CPU back
;;; after one slice, and the flush writes "main". Exit 0. Without
;;; preemption it hangs.
;;;
;;; Checked with GHC 9.14.1 (-O0 and -O1), as:
;;;   spin :: State# RealWorld -> (# State# RealWorld, () #)
;;;   spin s = spin s
;;;   main = IO (\s -> case fork# spin s of (# s1, _ #) -> unIO (putStr "main\n") s1)
;;; GHC needs -fno-omit-yields for this: without it the loop has no
;;; yield point and the program hangs.
(import (chezscheme) (tests core-src))

(main-module '("fork#")
  (list
   ;; main = \s -> case fork# @LiftedRep @() spin s of (# s1, t #) ->
   ;;   putBuf "main\n"# s1
   ;; spin = \s -> letrec go = \s -> go s in go s
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io (lambda ()
                    (prim "fork#" (tyarg lifted-rr) (tyarg unit-t)
                          (io-lam
                           (lambda (s)
                             (let* ([go (fresh!)] [sg (fresh!)])
                               (letrec-in
                                (list (list (id "go" go (io-of unit-t) 'lifted)
                                            (lam (list (id "s" sg state-t 'zero))
                                                 (app (loc "go" go) (loc "s" sg)))))
                                (app (loc "go" go) s)))))
                          s))
                  thread-t 'unlifted unlifted-rr io-unit
           (lambda (s1 t) (put-buf "main\n" s1)))))))
   run-main-top))
