;;; The source of tests/run/core/main/preempt-c0/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main/preempt run with +RTS -C0 -RTS (args): the
;;; child's slices are a few ticks long while main is runnable. Same
;;; output: "main", exit 0.
;;;
;;; GHC 9.14.1 hangs here, even with -fno-omit-yields: its -C0 turns
;;; the timer's switches off and switches only when a thread's
;;; nursery block is full (Schedule.c), and this loop never
;;; allocates. With -C0.001 it prints "main", exit 0 (-O0 and -O1,
;;; -fno-omit-yields, the program in main/preempt's source).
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
