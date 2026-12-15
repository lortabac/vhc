;;; The source of tests/run/core/main/fork-raise/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main forks a child that writes "child" into
;;; stdout's buffer, then raises ErrorMsg with no catch#. The child
;;; dies, silently (with fork# there is no childHandler to print it).
;;; main yields, writes "main" and returns: exit 0.
(import (chezscheme) (tests core-src))

(main-module '("fork#" "yield#" "raiseIO#" "ErrorMsg")
  (list
   ;; main = \s -> case fork# @LiftedRep @() child s of (# s1, t #) ->
   ;;   case yield# s1 of s2 { DEFAULT -> putBuf "main\n"# s2 }
   ;; child = \s -> putBuf "child\n"#, then raiseIO# (ErrorMsg "boom"#)
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io (lambda ()
                    (prim "fork#" (tyarg lifted-rr) (tyarg unit-t)
                          (io-lam
                           (lambda (s)
                             (then-io (lambda () (put-buf "child\n" s)) io-unit
                               (lambda (s1) (raise-io unit-t (error-msg "boom") s1)))))
                          s))
                  thread-t 'unlifted unlifted-rr io-unit
           (lambda (s1 t)
             (then-st (lambda () (prim "yield#" s1)) io-unit
               (lambda (s2) (put-buf "main\n" s2)))))))))
   run-main-top))
