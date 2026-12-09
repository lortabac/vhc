;;; The source of tests/run/core/main/loop/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main forces a CAF that needs itself, under
;;; catch#. The runtime raises nonTermination, found by name: the
;;; handler writes its message. Then ExitFailure 4. Only the roots load
;;; Control.Exception.Base: without them the payload is a placeholder
;;; and the handler's case fails.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))

(main-module '("raiseIO#" "catch#" "ExitFail" "ErrorMsg" "I#" "+#")
  (list
   ;; loopCaf = case loopCaf of x { I# n -> I# (n +# 1#) }
   (io-top-rec! (me "loopCaf") int-t
     (lambda ()
       (let* ([x (fresh!)] [n (fresh!)])
         (case-of (gvar (me "loopCaf")) (id "x" x int-t 'lifted) int-t
           (list (alt-con (types-name "I#") (list (id "n" n int-u 'int))
                   (app (gvar (types-name "I#"))
                        (app (gvar (prim-name "+#")) (loc "n" n) (int 1)))))))))
   ;; main = \s -> catch# (\s -> case loopCaf of x { DEFAULT -> (# s, () #) })
   ;;   (\e s -> case e of { DEFAULT -> (# s, () #); ErrorMsg m -> putBuf m s }) s,
   ;;   then putBuf "\n"#, then raiseIO# (ExitFail 4#)
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (then-io
          (lambda ()
            (let* ([io (io-lam
                        (lambda (s1)
                          (let* ([x (fresh!)])
                            (case-of (gvar (me "loopCaf")) (id "x" x int-t 'lifted) io-unit
                              (list (alt-default (ret-unit s1)))))))]
                   [e (fresh!)]
                   [s2 (fresh!)]
                   [e1 (fresh!)]
                   [other (ret-unit (loc "s2" s2))]
                   [m (fresh!)]
                   [h (lam (list (id "e" e exc-t 'lifted) (id "s2" s2 state-t 'zero))
                        (case-of (loc "e" e) (id "e1" e1 exc-t 'lifted) io-unit
                          (list (alt-default other)
                                (alt-con (exc-name "ErrorMsg") (list (id "m" m addr-t 'addr))
                                  (app (gvar (th-name "putBuf")) (loc "m" m)
                                       (loc "s2" s2))))))])
              (catch-io unit-t io h s)))
          io-unit
          (lambda (s3)
            (then-io (lambda () (put-buf "\n" s3)) io-unit
              (lambda (s4) (raise-io unit-t (exit-fail 4) s4)))))))))
   run-main-top))
