;;; The source of tests/run/core/main/deadlock-exit/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Run with +RTS --install-signal-handlers=no -RTS
;;; (the args file). main writes "before" into stdout's buffer, keeps
;;; an MVar# alive with makeStablePtr# and takes it. Nothing can run
;;; and there is no signal to wait for: the deadlock exit (D297). A
;;; new thread flushes ("before"), writes "main: no threads to run:
;;; infinite loop or deadlock?" and exits 1.
(import (chezscheme) (tests core-src))

(define rw-t (prim-t "RealWorld"))
(define mv-t (mvar-t lifted-lev unit-t))
(define unlifted-lev (prom "Unlifted"))
(define sp-mv-t (sptr-t unlifted-lev mv-t))

;; occ @Lifted @RealWorld @() args
(define (mv-op occ . args)
  (apply prim occ (tyarg lifted-lev) (tyarg rw-t) (tyarg unit-t) args))

(main-module '("newMVar#" "takeMVar#" "makeStablePtr#")
  (list
   ;; main = \s -> putBuf "before\n"#, then
   ;;   case newMVar# s1 of (# s2, m #) ->
   ;;   case makeStablePtr# m s2 of (# s3, p #) -> takeMVar# m s3
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (then-io (lambda () (put-buf "before\n" s)) io-unit
           (lambda (s1)
             (bind-io (lambda () (mv-op "newMVar#" s1)) mv-t 'unlifted unlifted-rr
                      io-unit
               (lambda (s2 m)
                 (bind-io (lambda ()
                            (prim "makeStablePtr#" (tyarg unlifted-lev) (tyarg mv-t) m s2))
                          sp-mv-t 'addr addr-rr io-unit
                   (lambda (s3 p) (mv-op "takeMVar#" m s3)))))))))))
   run-main-top))
