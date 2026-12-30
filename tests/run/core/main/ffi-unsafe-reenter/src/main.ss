;;; The source of tests/run/core/main/ffi-unsafe-reenter/main.vcore:
;;; make gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit
;;; this, not the .vcore. main writes "before" into stdout's buffer,
;;; makes a wrapper of hello (IO ()) and calls it through an unsafe
;;; dynamic call. The callback is from an unsafe call: GHC's
;;; non-threaded RTS prints "schedule: re-entered unsafely." and its
;;; hint and exits 1 with no flush (GHC's UnsafeReenter test), so
;;; "before" is lost. The stderr shows the entry check fired; hello's
;;; output would be lost too, so stdout can't show that hello never
;;; ran.
(import (chezscheme) (tests core-src))

(define io-unit-t (io-of unit-t))
;; Addr# -> IO (): the FunPtr, called by address
(define dyn-t (arrs addr-t state-t solo-st-t))

(ffi-main-module '("makeStablePtr#")
  '()
  (list
   ;; main = \s -> putBuf "before\n"#, the wrapper of (\s -> putBuf
   ;;   "hello\n"# s), the unsafe dynamic call, then putBuf "after\n"#
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (then-io (lambda () (put-buf "before\n" s)) io-unit
           (lambda (s1)
             (new-wrapper io-unit-t (io-lam (lambda (s) (put-buf "hello\n" s)))
                          "zdmainzdMainzdMainzuwrap" "" s1 io-unit
               (lambda (s2 fp)
                 (then-void (lambda () (app (dyn-ccall 'unsafe dyn-t) fp s2)) io-unit
                   (lambda (s3) (put-buf "after\n" s3)))))))))))
   run-main-top)
  (list `(fwrapper "zdmainzdMainzdMainzuwrap" ,(io-tc-t unit-t) ccall)))
