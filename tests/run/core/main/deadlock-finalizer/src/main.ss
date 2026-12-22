;;; The source of tests/run/core/main/deadlock-finalizer/main.vcore:
;;; make gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit
;;; this, not the .vcore. Run with +RTS --install-signal-handlers=no
;;; -RTS (the args file). main makes an MVar#, keeps it alive with
;;; makeStablePtr#, and makes a weak on a fresh byte array whose
;;; Haskell finalizer puts () into it. Then main takes it. Nothing
;;; else can run: the deadlock step collects, finds the dead key and
;;; starts the finalizer, which wakes main (D297). main writes
;;; "woken", exit 0. With the flag off a broken step gives up at
;;; once (exit 1), it doesn't wait.
(import (chezscheme) (tests core-src))

(define rw-t (prim-t "RealWorld"))
(define mv-t (mvar-t lifted-lev unit-t))
(define unlifted-lev (prom "Unlifted"))
(define sp-mv-t (sptr-t unlifted-lev mv-t))
(define unit-weak-t (weak-t lifted-lev unit-t))
(define unit-v (gvar (tuple-name "()")))

;; occ @Lifted @RealWorld @() args
(define (mv-op occ . args)
  (apply prim occ (tyarg lifted-lev) (tyarg rw-t) (tyarg unit-t) args))

(main-module '("newMVar#" "takeMVar#" "putMVar#" "makeStablePtr#" "mkWeak#"
               "newByteArray#")
  (list
   ;; main = \s -> case newMVar# s of (# s1, m #) ->
   ;;   case makeStablePtr# m s1 of (# s2, p #) ->
   ;;   case newByteArray# 8# s2 of (# s3, mba #) ->
   ;;   case mkWeak# mba () (\s -> case putMVar# m () s of s' -> (# s', () #))
   ;;     s3 of (# s4, w #) ->
   ;;   case takeMVar# m s4 of (# s5, x #) -> putBuf "woken\n"# s5
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io (lambda () (mv-op "newMVar#" s)) mv-t 'unlifted unlifted-rr io-unit
           (lambda (s1 m)
             (bind-io (lambda ()
                        (prim "makeStablePtr#" (tyarg unlifted-lev) (tyarg mv-t) m s1))
                      sp-mv-t 'addr addr-rr io-unit
               (lambda (s2 p)
                 (bind-io (lambda ()
                            (prim "newByteArray#" (tyarg rw-t) (int 8) s2))
                          mba-t 'unlifted unlifted-rr io-unit
                   (lambda (s3 mba)
                     (bind-io
                      (lambda ()
                        (app (gvar (prim-name "mkWeak#"))
                             (tyarg unlifted-lev) (tyarg lifted-lev) (tyarg mba-t)
                             (tyarg unit-t) (tyarg unit-t) mba unit-v
                             (io-lam
                              (lambda (s)
                                (then-st (lambda () (mv-op "putMVar#" m unit-v s))
                                         io-unit ret-unit)))
                             s3))
                      unit-weak-t 'unlifted unlifted-rr io-unit
                      (lambda (s4 w)
                        (bind-io (lambda () (mv-op "takeMVar#" m s4)) unit-t 'lifted
                                 lifted-rr io-unit
                          (lambda (s5 x) (put-buf "woken\n" s5)))))))))))))))
   run-main-top))
