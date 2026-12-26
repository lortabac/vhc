;;; The source of tests/run/core/main/deadlock-caught/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Three deadlocks, each under catch#: a take on a
;;; fresh empty MVar#, a second put on a fresh full one, and
;;; atomically# retry#. Each time nothing else can run, and the
;;; deadlock step throws main its BlockedIndefinitely exception
;;; (D297). The handler writes a line. Then "done", exit 0.
(import (chezscheme) (tests core-src))

(define rw-t (prim-t "RealWorld"))
(define mv-t (mvar-t lifted-lev unit-t))
(define unit-v (gvar (tuple-name "()")))

;; occ @Lifted @RealWorld @() args
(define (mv-op occ . args)
  (apply prim occ (tyarg lifted-lev) (tyarg rw-t) (tyarg unit-t) args))

;; catch# (body) (\e s -> putBuf "label\n"# s) s, then k s1
(define (caught label body s k)
  (then-io (lambda ()
             ;; let*: the serials go in text order.
             (let* ([io (body)]
                    [e (fresh!)]
                    [s2 (fresh!)]
                    [h (lam (list (id "e" e exc-t 'lifted) (id "s" s2 state-t 'zero))
                            (put-buf (string-append label "\n") (loc "s" s2)))])
               (catch-io unit-t io h s)))
           io-unit k))

(main-module '("newMVar#" "takeMVar#" "putMVar#" "atomically#" "retry#" "catch#")
  (list
   ;; main = \s ->
   ;;   catch# (\s -> case newMVar# s of (# s1, m #) ->
   ;;            case takeMVar# m s1 of (# s2, x #) -> (# s2, () #))
   ;;          (\e s -> putBuf "take caught\n"# s) s, then
   ;;   catch# (\s -> case newMVar# s of (# s1, m #) ->
   ;;            case putMVar# m () s1 of s2 -> case putMVar# m () s2 of
   ;;            s3 -> (# s3, () #))
   ;;          (\e s -> putBuf "put caught\n"# s), then
   ;;   catch# (\s -> atomically# (\s -> retry# s) s)
   ;;          (\e s -> putBuf "retry caught\n"# s), then
   ;;   putBuf "done\n"#
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (caught "take caught"
           (lambda ()
             (io-lam
              (lambda (s)
                (bind-io (lambda () (mv-op "newMVar#" s)) mv-t 'unlifted unlifted-rr
                         io-unit
                  (lambda (s1 m)
                    (bind-io (lambda () (mv-op "takeMVar#" m s1)) unit-t 'lifted
                             lifted-rr io-unit
                      (lambda (s2 x) (ret-unit s2))))))))
           s
           (lambda (s1)
             (caught "put caught"
               (lambda ()
                 (io-lam
                  (lambda (s)
                    (bind-io (lambda () (mv-op "newMVar#" s)) mv-t 'unlifted unlifted-rr
                             io-unit
                      (lambda (s1 m)
                        (then-st (lambda () (mv-op "putMVar#" m unit-v s1)) io-unit
                          (lambda (s2)
                            (then-st (lambda () (mv-op "putMVar#" m unit-v s2)) io-unit
                              ret-unit))))))))
               s1
               (lambda (s2)
                 (caught "retry caught"
                   (lambda ()
                     (io-lam
                      (lambda (s)
                        (prim "atomically#" (tyarg lifted-lev) (tyarg unit-t)
                              (io-lam
                               (lambda (s)
                                 (prim "retry#" (tyarg lifted-lev) (tyarg unit-t) s)))
                              s))))
                   s2
                   (lambda (s3) (put-buf "done\n" s3)))))))))))
   run-main-top))
