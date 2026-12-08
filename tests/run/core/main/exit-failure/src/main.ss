;;; The source of tests/run/core/main/exit-failure/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main writes a line, then throws ExitFailure 3: the
;;; top handler flushes and exits 3.
(import (chezscheme) (tests core-src))

(main-module '("raiseIO#" "ExitFail")
  (list
   ;; main = \s -> putBuf "written\n"#, then raiseIO# (ExitFail 3#)
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (then-io (lambda () (put-buf "written\n" s)) io-unit
           (lambda (s1) (raise-io unit-t (exit-fail 3) s1)))))))
   run-main-top))
