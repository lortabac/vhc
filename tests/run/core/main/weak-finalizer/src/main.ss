;;; The source of tests/run/core/main/weak-finalizer/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main makes a weak on a fresh byte array, with a
;;; Haskell finalizer that writes "finalizer ran". Then performGC finds
;;; the key dead, and yield# lets the batch thread run (it calls
;;; runFinalizerBatch of the ghc-internal fixture). main writes "main
;;; done" last. No C library needed.
(import (chezscheme) (tests core-src))

(define unlifted-lev (prom "Unlifted"))
(define unit-weak-t (weak-t lifted-lev unit-t))
(define perform-gc-t (arr state-t solo-st-t))

(main-module '("mkWeak#" "newByteArray#" "yield#")
  (list
   ;; main = \s -> case newByteArray# 8# s of
   ;;   (# s1, mba #) -> case mkWeak# mba () (\s -> putBuf "finalizer ran\n"# s) s1 of
   ;;     (# s2, w #) -> case performGC s2 of (# s3 #) ->
   ;;       case yield# s3 of s4 -> putBuf "main done\n"# s4
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io
          (lambda () (prim "newByteArray#" (tyarg (prim-t "RealWorld")) (int 8) s))
          mba-t 'unlifted unlifted-rr io-unit
          (lambda (s1 mba)
            (bind-io
             (lambda ()
               (app (gvar (prim-name "mkWeak#"))
                    (tyarg unlifted-lev) (tyarg lifted-lev) (tyarg mba-t) (tyarg unit-t)
                    (tyarg unit-t) mba (gvar (tuple-name "()"))
                    (io-lam (lambda (s) (put-buf "finalizer ran\n" s)))
                    s1))
             unit-weak-t 'unlifted unlifted-rr io-unit
             (lambda (s2 w)
               (then-void
                (lambda () (app (ccall "performGC" perform-gc-t) s2))
                io-unit
                (lambda (s3)
                  (then-st (lambda () (prim "yield#" s3)) io-unit
                    (lambda (s4) (put-buf "main done\n" s4)))))))))))))
   run-main-top))
