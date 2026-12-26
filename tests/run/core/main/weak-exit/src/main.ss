;;; The source of tests/run/core/main/weak-exit/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main makes a weak on (), with a Haskell finalizer
;;; that writes "haskell finalizer" and a C finalizer. The C function
;;; is weak_exit_fin of the native library: write(1, "C finalizer\n").
;;; Then main writes "Haskell output" and returns. The exit flushes
;;; it, then runs the C finalizer. The Haskell finalizer never runs.
;;; Runs only with the native library (the native file).
(import (chezscheme) (tests core-src))

(define unit-weak-t (weak-t lifted-lev unit-t))
(define unit-v (gvar (tuple-name "()")))

(main-module '("mkWeak#" "addCFinalizerToWeak#" "nullAddr#")
  (list
   ;; main = \s -> case mkWeak# () () (\s -> putBuf "haskell finalizer\n"# s) s of
   ;;   (# s1, w #) ->
   ;;     case addCFinalizerToWeak# weak_exit_fin nullAddr# 0# nullAddr# w s1 of
   ;;     (# s2, _ #) -> putBuf "Haskell output\n"# s2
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
             (lambda (s2 r) (put-buf "Haskell output\n" s2)))))))))
   run-main-top))
