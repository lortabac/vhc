;;; The source of tests/run/core/main/chez-error/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main writes a line, then calls a C function that is
;;; nowhere: a Chez error at the call (D116). vhc-run flushes stdout,
;;; says "internal error: " and Chez's text, and exits 2.
(import (chezscheme) (tests core-src))

(define call-t (arr state-t (utup2-t zero-rr int-rr state-t int-u)))

(main-module '()
  (list
   ;; main = \s -> putBuf "flushed\n"#, then vhc_test_no_such_symbol s1
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (then-io (lambda () (put-buf "flushed\n" s)) io-unit
           (lambda (s1)
             (bind-io (lambda () (app (ccall "vhc_test_no_such_symbol" call-t) s1))
                      int-u 'int int-rr io-unit
               (lambda (s2 r) (ret-unit s2)))))))))
   run-main-top))
