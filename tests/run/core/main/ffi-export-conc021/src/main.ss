;;; The source of tests/run/core/main/ffi-export-conc021/main.vcore:
;;; make gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit
;;; this, not the .vcore. GHC's conc021:
;;; - foo :: Int -> IO Int is \n -> raise# (ErrorMsg "wurble"), as
;;;   GHC's foo n = error "wurble": the IO action itself is bottom, so
;;;   it raises when runIO forces it, not when it runs;
;;; - it is exported as "foo", through the binder $fstable = foo (a
;;;   CAF that only names foo, as GHC's);
;;; - main calls it back through a safe ccall of "foo" (the C stub of
;;;   Main's .capi.c, filled at start);
;;; - runIO's catch# hands the exception to topHandler, which prints
;;;   "Uncaught exception wurble" through the C errorBelch2 and exits
;;;   1. main writes nothing.
;;; GHC's own message names its ErrorCall type and has a backtrace
;;; (conc021.stderr); the stub topHandler prints the text only. Runs
;;; only with the native library (the native file).
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define int-io-t (arr int-t (io-of int-t)))
;; Int# -> IO Int#: the import of foo
(define foo-c-t (arrs int-u state-t (utup2-t zero-rr int-rr state-t int-u)))
(define stable-name (me "$fstableZC0ZCmainZCMainZCfoo"))

(ffi-main-module '("raise#" "ErrorMsg")
  '()
  (list
   ;; foo = \n -> raise# @Lifted @LiftedRep @SomeException @(IO Int)
   ;;   (ErrorMsg "wurble"#)
   (io-top! (me "foo") int-io-t
     (lambda ()
       (let* ([n (fresh!)])
         (lam (list (id "n" n int-t 'lifted))
              (app (gvar (prim-name "raise#")) (tyarg lifted-lev) (tyarg lifted-rr)
                   (tyarg exc-t) (tyarg (io-of int-t)) (error-msg "wurble"))))))
   ;; $fstable = foo
   (top-bind stable-name int-io-t (gvar (me "foo")))
   ;; main = \s -> case foo_imported 3# s of (# s1, r #) -> (# s1, () #)
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io (lambda () (app (safe-ccall "foo" foo-c-t) (int 3) s))
                  int-u 'int int-rr io-unit
           (lambda (s1 r) (ret-unit s1)))))))
   run-main-top)
  (list `(fexport ,stable-name ,(arr int-t (io-tc-t int-t)) "foo" ccall)))
