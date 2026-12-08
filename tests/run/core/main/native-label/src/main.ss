;;; The source of tests/run/core/main/native-label/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main writes the C string at the data label
;;; native_label_text, which only the --native library has (D242 (4):
;;; the label is first read after the natives are loaded). Exit 0.
;;; Runs only with the native library (the native file).
(import (chezscheme) (tests core-src))

(main-module '()
  (list
   ;; main = \s -> putBuf &native_label_text s
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (app (gvar (th-name "putBuf")) '(lit (label "native_label_text" isdata)) s)))))
   run-main-top))
