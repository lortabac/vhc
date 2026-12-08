;;; The source of tests/run/core/main/uncaught/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main writes a line, then throws an error: the top
;;; handler flushes, prints "Uncaught exception boom" through the C
;;; errorBelch2 (prefixed with the prog name by the seed's errorBelch)
;;; and exits 1. Runs only with the native library (the native file).
(import (chezscheme) (tests core-src))

(main-module '("raiseIO#" "ErrorMsg")
  (list
   ;; main = \s -> putBuf "flushed\n"#, then raiseIO# (ErrorMsg "boom"#)
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (then-io (lambda () (put-buf "flushed\n" s)) io-unit
           (lambda (s1) (raise-io unit-t (error-msg "boom") s1)))))))
   run-main-top))
