;;; The source of tests/run/core/main/delay/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. main forks three children that sleep 10, 20 and 30
;;; ms, then write their number and put into an MVar#. main yields so
;;; they block, then sleeps 100 ms in C (usleep: no round), so all
;;; three are due at its first takeMVar#. That round wakes them to the
;;; front of the run queue one by one: they run newest first, "30 20
;;; 10". Then delay# 0 and "done". Exit 0.
;;;
;;; Checked with GHC 9.14.1 (non-threaded RTS), as:
;;;   foreign import ccall unsafe "usleep" c_usleep :: CUInt -> IO CInt
;;;   main = do
;;;     done <- newEmptyMVar
;;;     forM_ [10,20,30] $ \k -> forkIO (threadDelay (k*1000)
;;;       >> putStrLn (show k) >> putMVar done ())
;;;     yield; _ <- c_usleep 100000
;;;     replicateM_ 3 (takeMVar done); threadDelay 0; putStrLn "done"
;;; It prints 30, 20, 10, done.
(import (chezscheme) (tests core-src))

(define rw-t (prim-t "RealWorld"))
(define mv-t (mvar-t lifted-lev unit-t))
;; usleep :: Int32# -> IO (), the result dropped
(define usleep-t (arrs int32-u state-t solo-st-t))

;; occ @Lifted @RealWorld @() args
(define (mv-op occ . args)
  (apply prim occ (tyarg lifted-lev) (tyarg rw-t) (tyarg unit-t) args))

;; case delay# @RealWorld us s of s1 { DEFAULT -> k s1 }
(define (delay-st us s ty k)
  (then-st (lambda () (prim "delay#" (tyarg rw-t) (int us) s)) ty k))

;; A child: \s -> delay# (k * 1000), putBuf "k\n"#, putMVar# m ()
(define (child k m)
  (io-lam
   (lambda (s)
     (delay-st (* k 1000) s io-unit
       (lambda (s1)
         (then-io (lambda () (put-buf (string-append (number->string k) "\n") s1))
                  io-unit
           (lambda (s2)
             (then-st (lambda () (mv-op "putMVar#" m (gvar (tuple-name "()")) s2))
                      io-unit
               ret-unit))))))))

;; fork# @LiftedRep @() (child k m) s, then next s1
(define (fork k m s ty next)
  (bind-io (lambda () (prim "fork#" (tyarg lifted-rr) (tyarg unit-t) (child k m) s))
           thread-t 'unlifted unlifted-rr ty
    (lambda (s1 t) (next s1))))

;; takeMVar# m s, then k s1
(define (take m s ty k)
  (bind-io (lambda () (mv-op "takeMVar#" m s)) unit-t 'lifted lifted-rr ty
    (lambda (s1 x) (k s1))))

;; fork (child k) for each k of ks, then next s1
(define (forks ks m s next)
  (if (null? ks)
      (next s)
      (fork (car ks) m s io-unit (lambda (s1) (forks (cdr ks) m s1 next)))))

;; takeMVar# m, n times, then next s1
(define (takes n m s next)
  (if (= n 0)
      (next s)
      (take m s io-unit (lambda (s1) (takes (- n 1) m s1 next)))))

;; yield#; usleep 100000; takeMVar# m three times; delay# 0#;
;; putBuf "done\n"#
(define (rest m s)
  (then-st (lambda () (prim "yield#" s)) io-unit
    (lambda (s1)
      (then-void
       (lambda ()
         (app (ccall "usleep" usleep-t) (prim "intToInt32#" (int 100000)) s1))
       io-unit
       (lambda (s2)
         (takes 3 m s2
           (lambda (s3)
             (delay-st 0 s3 io-unit (lambda (s4) (put-buf "done\n" s4))))))))))

(main-module '("newMVar#" "takeMVar#" "putMVar#" "fork#" "yield#" "delay#"
               "intToInt32#")
  (list
   ;; main = \s -> case newMVar# s of (# s1, m #) -> fork 10, 20, 30;
   ;;   then rest
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (bind-io (lambda () (mv-op "newMVar#" s)) mv-t 'unlifted unlifted-rr io-unit
           (lambda (s1 m)
             (forks '(10 20 30) m s1 (lambda (s2) (rest m s2)))))))))
   run-main-top))
