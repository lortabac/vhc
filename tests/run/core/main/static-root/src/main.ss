;;; The source of tests/run/core/main/static-root/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main writes the size of the static pointer table
;;; (hs_spt_key_count): 1 when Lib, which Main never names, was loaded
;;; for its static form.
(import (chezscheme) (tests core-src))

;; hs_spt_key_count :: IO Int32#, the store's type
(define count-t (arr state-t (utup2-t zero-rr int32-rr state-t int32-u)))

(main-module '("int32ToInt#")
  (list
   ;; main = \s -> case hs_spt_key_count s of { (# s1, c #) ->
   ;;   case int32ToInt# c of { DEFAULT -> putBuf "many\n"#; 0# -> "0\n"; 1# -> "1\n" } }
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io (lambda () (app (ccall "hs_spt_key_count" count-t) s))
                  int32-u 'int32 int32-rr io-unit
           (lambda (s1 c)
             (let ([b (fresh!)])
               (case-of (prim "int32ToInt#" c) (id "b" b int-u 'int) io-unit
                 (list (alt-default (put-buf "many\n" s1))
                       (alt-int 0 (put-buf "0\n" s1))
                       (alt-int 1 (put-buf "1\n" s1)))))))))))
   run-main-top))
