;;; The source of tests/run/core/main/rts-args/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. As main/args, but main writes the entries of
;;; getProgArgv, a `--` line, then those of getFullProgArgv. args has
;;; +RTS blocks: the first list has none, the second all of them.
(import (chezscheme) (tests core-src))

(define rw-t (prim-t "RealWorld"))
;; getProgArgv :: Ptr CInt -> Ptr (Ptr CString) -> IO ()
(define argv-t (arrs addr-t addr-t state-t solo-st-t))

;; Writes each entry of the C call name (getProgArgv or
;; getFullProgArgv) on its own line, from state s, then (k s'):
;;   a pinned 16-byte block, argc at 0 (zeroed first: C writes an
;;   int), argv at 8; name; then
;;   letrec go = \i s -> case i >=# argc of
;;     { DEFAULT -> putBuf argv[i], putBuf "\n"#, go (i +# 1#); 1# -> k s }
(define (print-argv name s k)
  (bind-io (lambda () (prim "newPinnedByteArray#" (tyarg rw-t) (int 16) s))
           mba-t 'unlifted unlifted-rr io-unit
    (lambda (s1 mba)
      (then-st (lambda () (prim "writeIntArray#" (tyarg rw-t) mba (int 0) (int 0) s1))
               io-unit
        (lambda (s2)
          (then-void
           (lambda ()
             (let ([p (prim "mutableByteArrayContents#" (tyarg rw-t) mba)])
               (app (ccall name argv-t) p (prim "plusAddr#" p (int 8)) s2)))
           io-unit
           (lambda (s3)
             (bind-io (lambda () (prim "readIntArray#" (tyarg rw-t) mba (int 0) s3))
                      int-u 'int int-rr io-unit
               (lambda (s4 argc)
                 (bind-io (lambda () (prim "readAddrArray#" (tyarg rw-t) mba (int 1) s4))
                          addr-t 'addr addr-rr io-unit
                   (lambda (s5 argv)
                     (let* ([go (fresh!)] [i (fresh!)] [sg (fresh!)] [b (fresh!)]
                            [more
                             (then-io
                              (lambda ()
                                (app (gvar (th-name "putBuf"))
                                     (prim "indexAddrOffAddr#" argv (loc "i" i))
                                     (loc "s" sg)))
                              io-unit
                              (lambda (s6)
                                (then-io (lambda () (put-buf "\n" s6)) io-unit
                                  (lambda (s7)
                                    (app (loc "go" go)
                                         (prim "+#" (loc "i" i) (int 1)) s7)))))]
                            [done (k (loc "s" sg))])
                       (letrec-in
                        (list (list (id "go" go (arr int-u (io-of unit-t)) 'lifted)
                                    (lam (list (id "i" i int-u 'int)
                                               (id "s" sg state-t 'zero))
                                      (case-of (prim ">=#" (loc "i" i) argc)
                                               (id "b" b int-u 'int) io-unit
                                        (list (alt-default more)
                                              (alt-int 1 done))))))
                        (app (loc "go" go) (int 0) s5))))))))))))))

(main-module '("newPinnedByteArray#" "writeIntArray#" "readIntArray#" "readAddrArray#"
               "mutableByteArrayContents#" "plusAddr#" "indexAddrOffAddr#" ">=#" "+#")
  (list
   ;; main = \s -> print getProgArgv, putBuf "--\n"#, print getFullProgArgv
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (print-argv "getProgArgv" s
           (lambda (s1)
             (then-io (lambda () (put-buf "--\n" s1)) io-unit
               (lambda (s2)
                 (print-argv "getFullProgArgv" s2 ret-unit)))))))))
   run-main-top))
