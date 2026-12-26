;;; The source of tests/run/core/main/weak-exit-fast/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Like weak-exit (read it), but main ends with
;;; shutdownHaskellAndExit 0 1#: a fast exit. No flush, no C
;;; finalizer. So main writes "Haskell output" with write(1), not
;;; putBuf: putBuf's buffer would never be flushed. Runs only with
;;; the native library (the native file).
(import (chezscheme) (tests core-src))

(define unit-weak-t (weak-t lifted-lev unit-t))
(define unit-v (gvar (tuple-name "()")))
(define (int-io-res) (utup2-t zero-rr int-rr state-t int-u))
;; C's write(int, void *, size_t) and shutdownHaskellAndExit(int, int)
(define write-t (arrs int-u addr-t int-u state-t (int-io-res)))
(define exit-t (arrs int-u int-u state-t solo-st-t))

(main-module '("mkWeak#" "addCFinalizerToWeak#" "nullAddr#")
  (list
   ;; main = \s -> case mkWeak# () () (\s -> putBuf "haskell finalizer\n"# s) s of
   ;;   (# s1, w #) ->
   ;;     case addCFinalizerToWeak# weak_exit_fin nullAddr# 0# nullAddr# w s1 of
   ;;     (# s2, _ #) -> case write 1# "Haskell output\n"# 15# s2 of
   ;;       (# s3, _ #) ->
   ;;         case shutdownHaskellAndExit 0# 1# s3 of (# s4 #) -> (# s4, () #)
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
               (bind-io
                (lambda ()
                  (app (ccall "write" write-t) (int 1)
                       (str-lit "Haskell output\n") (int 15) s2))
                int-u 'int int-rr io-unit
                (lambda (s3 r2)
                  (then-void (lambda () (app (ccall "shutdownHaskellAndExit" exit-t)
                                             (int 0) (int 1) s3))
                             io-unit
                    (lambda (s4) (ret-unit s4)))))))))))))
   run-main-top))
