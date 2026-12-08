;;; The source of tests/run/core/main/killed/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. :Main.main is main itself, with no runMainIO, so an
;;; exception escapes the main thread: GHC's "main thread exited
;;; (uncaught exception)", exit 250. The prog name is argv[0]'s
;;; basename, main. Its message comes before stdout, as GHC's
;;; (errorBelch, then the exit's flush): see the stderr-first file.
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
   ;; :Main.main = main
   (top-bind `(e "main" ":Main" "main") (io-of unit-t) (gvar (main-name "Main" "main")))))
