;;; The source of tests/run/core/main/bad-c/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. args has +RTS -Cx: "bad value for -C", then the
;;; usage, exit 1. main never runs. GHC 9.14.1 gives the same first
;;; line and exit code (its usage lists all its options).
(import (chezscheme) (tests core-src))

(main-module '()
  (list
   ;; main = \s -> putBuf "not run\n"# s
   (main-top (lambda () (io-lam (lambda (s) (put-buf "not run\n" s)))))
   run-main-top))
