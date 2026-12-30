;;; The source of tests/run/core/main/ffi-export-conc039/main.vcore:
;;; make gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit
;;; this, not the .vcore. GHC's conc039, plus two writes and a sleep:
;;; - m is a CAF: an empty MVar# made with realWorld# (GHC's
;;;   unsafePerformIO newEmptyMVar), in Main's own box MV;
;;; - performGC' = putMVar m (), yield#, the performGC ccall, delay#
;;;   20 ms, then putBuf "after gc\n"#. It is exported as
;;;   "performGC_", through the binder $fstable = performGC';
;;; - main forks a thread that calls "performGC_" by a safe ccall,
;;;   takes m and writes "main done\n".
;;; The callback yields to main, so main returns while the callback's
;;; level is still on. main waits for it (GHC: a finished main is not
;;; the top of the incall stack), so "after gc" is in the output too,
;;; after "main done". The sleep keeps the callback off the run queue
;;; when main returns: without the wait, the exit's turn for the other
;;; threads would not run it, and "after gc" would be lost. GHC's
;;; conc039 writes nothing. Exit 0. Runs only with the native library
;;; (the native file): the stub's library needs cc too.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define rw-t (prim-t "RealWorld"))
(define mv-u (mvar-t lifted-lev unit-t))
(define mv-t `(tcon ,(me "MV")))
(define io-unit-t (io-of unit-t))
;; IO (), a void C call
(define void-c-t (arr state-t solo-st-t))
(define stable-name (me "$fstableZC0ZCmainZCMainZCperformGCzq"))

;; occ @Lifted @RealWorld @() args
(define (mv-op occ . args)
  (apply prim occ (tyarg lifted-lev) (tyarg rw-t) (tyarg unit-t) args))

;; case m of MV mv -> k mv, of type ty
(define (with-m ty k)
  (let* ([b (fresh!)] [mv (fresh!)])
    (case-of (gvar (me "m")) (id "b" b mv-t 'lifted) ty
      (list (alt-con (me "MV") (list (id "mv" mv mv-u 'unlifted)) (k (loc "mv" mv)))))))

(ffi-main-module '("newMVar#" "putMVar#" "takeMVar#" "yield#" "fork#" "delay#"
                   "realWorld#")
  ;; data MV = MV (MVar# RealWorld ())
  (list (data (me "MV") '() (list (con (me "MV") 1 mv-t `((,mv-u unlifted))))))
  (list
   ;; m = case newMVar# realWorld# of (# s, mv #) -> MV mv
   (io-top! (me "m") mv-t
     (lambda ()
       (bind-io (lambda () (mv-op "newMVar#" (gvar (prim-name "realWorld#"))))
                mv-u 'unlifted unlifted-rr mv-t
         (lambda (s mv) (app (gvar (me "MV")) mv)))))
   ;; performGC' = \s -> case m of MV mv -> case putMVar# mv () s of s1
   ;;   -> case yield# s1 of s2 -> case performGC s2 of (# s3 #) ->
   ;;   case delay# 20000# s3 of s4 -> putBuf "after gc\n"# s4
   (io-top! (me "performGC'") io-unit-t
     (lambda ()
       (io-lam
        (lambda (s)
          (with-m io-unit
            (lambda (mv)
              (then-st (lambda () (mv-op "putMVar#" mv (gvar (tuple-name "()")) s))
                       io-unit
                (lambda (s1)
                  (then-st (lambda () (prim "yield#" s1)) io-unit
                    (lambda (s2)
                      (then-void (lambda () (app (ccall "performGC" void-c-t) s2)) io-unit
                        (lambda (s3)
                          (then-st (lambda () (prim "delay#" (tyarg rw-t) (int 20000) s3))
                                   io-unit
                            (lambda (s4) (put-buf "after gc\n" s4)))))))))))))))
   ;; $fstable = performGC'
   (top-bind stable-name io-unit-t (gvar (me "performGC'")))
   ;; main = \s -> case fork# (\s -> case performGC_ s of (# s1 #) ->
   ;;   (# s1, () #)) s of (# s1, t #) -> case m of MV mv ->
   ;;   case takeMVar# mv s1 of (# s2, x #) -> putBuf "main done\n"# s2
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io (lambda ()
                    (prim "fork#" (tyarg lifted-rr) (tyarg unit-t)
                          (io-lam
                           (lambda (s)
                             (then-void
                              (lambda () (app (safe-ccall "performGC_" void-c-t) s))
                              io-unit ret-unit)))
                          s))
                  thread-t 'unlifted unlifted-rr io-unit
           (lambda (s1 t)
             (with-m io-unit
               (lambda (mv)
                 (bind-io (lambda () (mv-op "takeMVar#" mv s1)) unit-t 'lifted lifted-rr
                          io-unit
                   (lambda (s2 x) (put-buf "main done\n" s2)))))))))))
   run-main-top)
  (list `(fexport ,stable-name ,(io-tc-t unit-t) "performGC_" ccall)))
