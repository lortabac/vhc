;;; The source of tests/run/core/main/panic/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main writes a line, then panics (the stg_paniczh
;;; primcall): vhc-run flushes stdout, says "internal error: panic:
;;; boom" and exits 2.
(import (chezscheme) (tests core-src))

(main-module '()
  (list
   ;; main = \s -> putBuf "flushed\n"#, then
   ;;   case stg_paniczh "boom"# of i { DEFAULT -> (# s1, () #) }
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (then-io (lambda () (put-buf "flushed\n" s)) io-unit
           (lambda (s1)
             (let* ([i (fresh!)])
               (case-of (app `(fcall primcall safe (static "stg_paniczh" #t) #f
                                     ,(arr addr-t int-u))
                             (str-lit "boom"))
                        (id "i" i int-u 'int) io-unit
                 (list (alt-default (ret-unit s1)))))))))))
   run-main-top))
