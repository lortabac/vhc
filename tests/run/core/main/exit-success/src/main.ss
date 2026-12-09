;;; The source of tests/run/core/main/exit-success/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main writes a line, then throws ExitSuccess inside a
;;; catch# whose handler writes "cleanup" and throws it again (a
;;; finally). Both lines come out, exit 0.
(import (chezscheme) (tests core-src))

(main-module '("raiseIO#" "catch#" "ExitOk")
  (list
   ;; main = \s -> putBuf "start\n"#, then
   ;;   catch# (\s -> raiseIO# ExitOk s) (\e s -> putBuf "cleanup\n"#, raiseIO# e) s
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (then-io (lambda () (put-buf "start\n" s)) io-unit
           (lambda (s1)
             (let* ([io (io-lam (lambda (s2)
                                  (raise-io unit-t (gvar (exc-name "ExitOk")) s2)))]
                    [e (fresh!)]
                    [s3 (fresh!)]
                    [h (lam (list (id "e" e exc-t 'lifted) (id "s3" s3 state-t 'zero))
                         (then-io (lambda () (put-buf "cleanup\n" (loc "s3" s3))) io-unit
                           (lambda (s4) (raise-io unit-t (loc "e" e) s4))))])
               (catch-io unit-t io h s1))))))))
   run-main-top))
