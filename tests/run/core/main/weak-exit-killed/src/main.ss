;;; The source of tests/run/core/main/weak-exit-killed/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Like weak-exit (read it), but main is :Main.main
;;; with no runMainIO and ends with an exception: GHC's "main thread
;;; exited (uncaught exception)", exit 250 (as killed). The C
;;; finalizer still runs after the flush, so the C finalizers are not
;;; only for the normal end. Runs only with the native library (the
;;; native file).
(import (chezscheme) (tests core-src))

(define unit-weak-t (weak-t lifted-lev unit-t))
(define unit-v (gvar (tuple-name "()")))

(main-module '("mkWeak#" "addCFinalizerToWeak#" "nullAddr#" "raiseIO#" "ErrorMsg")
  (list
   ;; main = \s -> case mkWeak# () () (\s -> putBuf "haskell finalizer\n"# s) s of
   ;;   (# s1, w #) ->
   ;;     case addCFinalizerToWeak# weak_exit_fin nullAddr# 0# nullAddr# w s1 of
   ;;       (# s2, _ #) -> case putBuf "Haskell output\n"# s2 of
   ;;         (# s3, _ #) -> raiseIO# (ErrorMsg "boom"#) s3
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io
          (lambda ()
            (app (gvar (prim-name "mkWeak#"))
                 (tyarg lifted-lev) (tyarg lifted-lev) (tyarg unit-t) (tyarg unit-t)
                 (tyarg unit-t) unit-v unit-v
                 (io-lam (lambda (s) (put-buf "haskell finalizer\n" s)))
                 s))
          unit-weak-t 'unlifted unlifted-rr io-unit
          (lambda (s1 w)
            (bind-io
             (lambda ()
               (app (gvar (prim-name "addCFinalizerToWeak#"))
                    (tyarg lifted-lev) (tyarg unit-t)
                    '(lit (label "weak_exit_fin" isfunction))
                    (gvar (prim-name "nullAddr#")) (int 0) (gvar (prim-name "nullAddr#"))
                    w s1))
             int-u 'int int-rr io-unit
             (lambda (s2 r)
               (then-io (lambda () (put-buf "Haskell output\n" s2)) io-unit
                 (lambda (s3) (raise-io unit-t (error-msg "boom") s3)))))))))))
   ;; :Main.main = main
   (top-bind `(e "main" ":Main" "main") (io-of unit-t) (gvar (main-name "Main" "main")))))
