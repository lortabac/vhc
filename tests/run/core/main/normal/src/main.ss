;;; The source of tests/run/core/main/normal/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main writes "hello" into stdout's buffer and
;;; returns: only the exit flush writes it. Exit 0.
(import (chezscheme) (tests core-src))

(main-module '()
  (list
   ;; main = \s -> putBuf "hello\n"# s
   (main-top (lambda () (io-lam (lambda (s) (put-buf "hello\n" s)))))
   run-main-top))
