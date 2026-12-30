;;; The source of tests/run/core/main/ffi-conc040/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. GHC's conc040:
;;; - main makes a wrapper of raise (IO (): typestring "") and calls it
;;;   through a safe dynamic call;
;;; - raise forks a thread that does delay# 10000 and then killThread#
;;;   on raise's thread with ErrorMsg "timeout";
;;; - raise then does killThread# on main. That blocks: main is in its
;;;   safe call (status 10);
;;; - the kill from the fork reaches raise's thread in its blocked
;;;   killThread#. runIO's catch# hands it to topHandler, which prints
;;;   "Uncaught exception timeout" through the C errorBelch2 and exits
;;;   1. main writes nothing.
;;; GHC's own message names its ErrorCall type (conc040.stderr); the
;;; stub topHandler prints the text only. Runs only with the native
;;; library (the native file).
(import (chezscheme) (tests core-src))

(define rw-t (prim-t "RealWorld"))
(define io-unit-t (io-of unit-t))
;; Addr# -> IO (): the FunPtr, called by address
(define dyn-t (arrs addr-t state-t solo-st-t))

;; myThreadId# s, then k s1 t
(define (my-id s ty k)
  (bind-io (lambda () (prim "myThreadId#" s)) thread-t 'unlifted unlifted-rr ty k))

;; killThread# @SomeException t (ErrorMsg "text"#) s, then k s1
(define (kill t text s ty k)
  (then-st (lambda () (prim "killThread#" (tyarg exc-t) t (error-msg text) s)) ty k))

;; raise: \s -> case myThreadId# s of (# s1, c #) ->
;;   case fork# (\s -> delay# 10000#, killThread# c (ErrorMsg "timeout"#)) s1
;;   of (# s2, _ #) -> killThread# m (ErrorMsg "kapow!"#) s2, (# s3, () #)
(define (raise m)
  (io-lam
   (lambda (s)
     (my-id s io-unit
       (lambda (s1 c)
         (bind-io (lambda ()
                    (prim "fork#" (tyarg lifted-rr) (tyarg unit-t)
                          (io-lam
                           (lambda (s)
                             (then-st (lambda ()
                                        (prim "delay#" (tyarg rw-t) (int 10000) s))
                                      io-unit
                               (lambda (s1) (kill c "timeout" s1 io-unit ret-unit)))))
                          s1))
                  thread-t 'unlifted unlifted-rr io-unit
           (lambda (s2 t)
             (kill m "kapow!" s2 io-unit ret-unit))))))))

(ffi-main-module '("myThreadId#" "fork#" "delay#" "killThread#" "ErrorMsg"
                   "makeStablePtr#")
  '()
  (list
   ;; main = \s -> case myThreadId# s of (# s1, m #) -> the wrapper of
   ;;   (raise m), the safe dynamic call, then putBuf "returned\n"#
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (my-id s io-unit
           (lambda (s1 m)
             (new-wrapper io-unit-t (raise m) "zdmainzdMainzdMainzuwrap" "" s1 io-unit
               (lambda (s2 fp)
                 (then-void (lambda () (app (dyn-ccall 'safe dyn-t) fp s2)) io-unit
                   (lambda (s3) (put-buf "returned\n" s3)))))))))))
   run-main-top)
  (list `(fwrapper "zdmainzdMainzdMainzuwrap" ,(io-tc-t unit-t) ccall)))
