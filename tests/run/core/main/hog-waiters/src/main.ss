;;; The source of tests/run/core/main/hog-waiters/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. Every kind of wait at once, under a hog. main
;;; makes four MVar#s and a pipe, then forks:
;;; - a hog that loops for ever and never allocates;
;;; - a sleeper: delay# 20 ms, then puts 1;
;;; - a late sleeper: delay# 10 s, then writes "late" (never runs);
;;; - a reader: waitRead# on the pipe, read 1 byte, puts the count;
;;; - a writer: delay# 30 ms, then writes 1 byte to the pipe;
;;; - two forcers of the CAF caf, which writes "caf" and counts down
;;;   from 10^8 to give 42 (several slices): one evaluates it, the
;;;   other most likely blocks on it. Each puts the value.
;;; main takes the four MVar#s in a fixed order, then writes one line
;;; each and "done", and returns with the hog and the late sleeper
;;; alive. The output has no timing in it. Exit 0.
;;;
;;; Checked with GHC 9.14.1 (-O0 and -O1, -fno-omit-yields), as:
;;;   foreign import ccall unsafe "pipe" c_pipe :: Ptr CInt -> IO CInt
;;;   foreign import ccall unsafe "write" c_write
;;;     :: CInt -> Ptr CChar -> CSize -> IO CLong
;;;   foreign import ccall unsafe "read" c_read
;;;     :: CInt -> Ptr CChar -> CSize -> IO CLong
;;;   spin s = spin s
;;;   go 0# = 42#; go n = go (n -# 1#)
;;;   {-# NOINLINE caf #-}
;;;   caf = unsafePerformIO (putStr "caf\n" >> return (I# (go 100000000#)))
;;;   line l want got =
;;;     putStr (l ++ (if got == want then " " ++ show got else " ?") ++ "\n")
;;;   main = do
;;;     [ms, mr, ma, mb] <- replicateM 4 newEmptyMVar
;;;     (rfd, wfd) <- allocaArray 2 $ \p -> c_pipe p
;;;       >> (,) <$> peekElemOff p 0 <*> peekElemOff p 1
;;;     IO (\s -> case fork# spin s of (# s1, _ #) -> (# s1, () #))
;;;     forkIO (threadDelay 20000 >> putMVar ms 1)
;;;     forkIO (threadDelay 10000000 >> putStr "late\n")
;;;     forkIO (threadWaitRead (fromIntegral rfd)
;;;       >> allocaBytes 1 (\b -> c_read rfd b 1) >>= putMVar mr . fromIntegral)
;;;     forkIO (threadDelay 30000
;;;       >> withCString "x" (\p -> c_write wfd p 1) >> return ())
;;;     forkIO (caf `seq` putMVar ma caf)
;;;     forkIO (caf `seq` putMVar mb caf)
;;;     s <- takeMVar ms; r <- takeMVar mr; a <- takeMVar ma; b <- takeMVar mb
;;;     line "sleeper" 1 s; line "read" 1 r; line "a" 42 a; line "b" 42 b
;;;     putStr "done\n"
;;; It prints caf, sleeper 1, read 1, a 42, b 42, done, in about 0.1 s.
(import (chezscheme) (tests core-src))

(define rw-t (prim-t "RealWorld"))
(define mv-t (mvar-t lifted-lev int-t))
(define caf-name (main-name "Main" "caf"))
;; pipe :: Addr# -> IO Int32#
(define pipe-t (arrs addr-t state-t (utup2-t zero-rr int32-rr state-t int32-u)))
;; read and write :: Int32# -> Addr# -> Int# -> IO Int#
(define rw-call-t (arrs int32-u addr-t int-u state-t (utup2-t zero-rr int-rr state-t int-u)))

;; occ @Lifted @RealWorld @Int args
(define (mv-op occ . args)
  (apply prim occ (tyarg lifted-lev) (tyarg rw-t) (tyarg int-t) args))

;; case delay# @RealWorld us s of s1 { DEFAULT -> k s1 }
(define (delay-st us s ty k)
  (then-st (lambda () (prim "delay#" (tyarg rw-t) (int us) s)) ty k))

;; putMVar# m v s, then (# s1, () #)
(define (put-ret m v s)
  (then-st (lambda () (mv-op "putMVar#" m v s)) io-unit ret-unit))

;; A C call of label, of type rw-call-t, its Int# result dropped
(define (c-call-drop label fd p n s ty k)
  (bind-io (lambda () (app (ccall label rw-call-t) fd p (int n) s)) int-u 'int int-rr ty
    (lambda (s1 r) (k s1))))

;; fork# @LiftedRep @() for each of the actions (built by thunks, in
;; order), then next s1
(define (forks builds s next)
  (if (null? builds)
      (next s)
      (bind-io (lambda ()
                 (prim "fork#" (tyarg lifted-rr) (tyarg unit-t) ((car builds)) s))
               thread-t 'unlifted unlifted-rr io-unit
        (lambda (s1 t) (forks (cdr builds) s1 next)))))

;; takeMVar# m, for each m of ms, then (next s1 xs)
(define (takes ms s next)
  (let loop ([ms ms] [s s] [xs '()])
    (if (null? ms)
        (next s (reverse xs))
        (bind-io (lambda () (mv-op "takeMVar#" (car ms) s)) int-t 'lifted lifted-rr io-unit
          (lambda (s1 x) (loop (cdr ms) s1 (cons x xs)))))))

;; case x of y { I# n -> case n of b { DEFAULT -> putBuf "label ?\n"#;
;;   want# -> putBuf "label want\n"# } }
(define (check-line label want x s)
  (let* ([y (fresh!)] [n (fresh!)] [b (fresh!)])
    (case-of x (id "y" y int-t 'lifted) io-unit
      (list (alt-con (types-name "I#") (list (id "n" n int-u 'int))
              (case-of (loc "n" n) (id "b" b int-u 'int) io-unit
                (list (alt-default (put-buf (string-append label " ?\n") s))
                      (alt-int want (put-buf (string-append label " "
                                                            (number->string want)
                                                            "\n")
                                             s)))))))))

;; The lines, then putBuf "done\n"#
(define (check-lines checks s)
  (if (null? checks)
      (put-buf "done\n" s)
      (then-io (lambda () (apply check-line (append (car checks) (list s)))) io-unit
        (lambda (s1) (check-lines (cdr checks) s1)))))

;; \s -> letrec go = \s -> go s in go s
(define (hog)
  (io-lam
   (lambda (s)
     (let* ([go (fresh!)] [sg (fresh!)])
       (letrec-in
        (list (list (id "go" go (io-of unit-t) 'lifted)
                    (lam (list (id "s" sg state-t 'zero))
                         (app (loc "go" go) (loc "s" sg)))))
        (app (loc "go" go) s))))))

;; \s -> case waitRead# @RealWorld (int32ToInt# rfd) s of s1 ->
;;   case read rfd (plusAddr# (mutableByteArrayContents# mba) 8#) 1# s1
;;   of (# s2, n #) -> case touch# mba s2 of s3 -> putMVar# mr (I# n) s3
(define (reader rfd mba mr)
  (io-lam
   (lambda (s)
     (then-st (lambda ()
                (prim "waitRead#" (tyarg rw-t) (prim "int32ToInt#" rfd) s))
              io-unit
       (lambda (s1)
         (bind-io (lambda ()
                    (app (ccall "read" rw-call-t) rfd
                         (prim "plusAddr#"
                               (prim "mutableByteArrayContents#" (tyarg rw-t) mba)
                               (int 8))
                         (int 1) s1))
                  int-u 'int int-rr io-unit
           (lambda (s2 n)
             (then-st (lambda ()
                        (prim "touch#" (tyarg (prom "Unlifted")) (tyarg mba-t)
                              (tyarg rw-t) mba s2))
                      io-unit
               (lambda (s3)
                 (put-ret mr (app (gvar (types-name "I#")) n) s3))))))))))

;; \s -> case caf of v { DEFAULT -> putMVar# m v s }
(define (forcer m)
  (io-lam
   (lambda (s)
     (let* ([v (fresh!)])
       (case-of (gvar caf-name) (id "v" v int-t 'lifted) io-unit
         (list (alt-default (put-ret m (loc "v" v) s))))))))

;; main, from the four MVar#s on
(define (main-body ms mr ma mb s)
  (bind-io (lambda () (prim "newPinnedByteArray#" (tyarg rw-t) (int 16) s))
           mba-t 'unlifted unlifted-rr io-unit
    (lambda (s1 mba)
      (bind-io (lambda ()
                 (app (ccall "pipe" pipe-t)
                      (prim "mutableByteArrayContents#" (tyarg rw-t) mba) s1))
               int32-u 'int32 int32-rr io-unit
        (lambda (s2 r)
          (bind-io (lambda () (prim "readInt32Array#" (tyarg rw-t) mba (int 0) s2))
                   int32-u 'int32 int32-rr io-unit
            (lambda (s3 rfd)
              (bind-io (lambda () (prim "readInt32Array#" (tyarg rw-t) mba (int 1) s3))
                       int32-u 'int32 int32-rr io-unit
                (lambda (s4 wfd)
                  (forks
                   (list hog
                         (lambda ()
                           (io-lam
                            (lambda (s)
                              (delay-st 20000 s io-unit
                                (lambda (s1) (put-ret ms (boxed 1) s1))))))
                         (lambda ()
                           (io-lam
                            (lambda (s)
                              (delay-st 10000000 s io-unit
                                (lambda (s1) (put-buf "late\n" s1))))))
                         (lambda () (reader rfd mba mr))
                         (lambda ()
                           (io-lam
                            (lambda (s)
                              (delay-st 30000 s io-unit
                                (lambda (s1)
                                  (c-call-drop "write" wfd (str-lit "x") 1 s1 io-unit
                                               ret-unit))))))
                         (lambda () (forcer ma))
                         (lambda () (forcer mb)))
                   s4
                   (lambda (s5)
                     (takes (list ms mr ma mb) s5
                       (lambda (s6 xs)
                         (check-lines
                          (map (lambda (label want x) (list label want x))
                               '("sleeper" "read" "a" "b") '(1 1 42 42) xs)
                          s6))))))))))))))

;; newMVar# @Lifted @RealWorld @Int s, then k s1 m
(define (new-mv s k)
  (bind-io (lambda () (mv-op "newMVar#" s)) mv-t 'unlifted unlifted-rr io-unit k))

(main-module '("newMVar#" "takeMVar#" "putMVar#" "fork#" "delay#" "waitRead#"
               "newPinnedByteArray#" "mutableByteArrayContents#" "readInt32Array#"
               "plusAddr#" "touch#" "int32ToInt#" "-#" "realWorld#" "I#")
  (list
   ;; caf = case putBuf "caf\n"# realWorld# of (# s1, x #) ->
   ;;   letrec go = \n -> case n of b { DEFAULT -> go (n -# 1#); 0# -> 42# }
   ;;   in case go 100000000# of r { DEFAULT -> I# r }
   (io-top! caf-name int-t
     (lambda ()
       (bind-io (lambda () (put-buf "caf\n" (gvar (prim-name "realWorld#"))))
                unit-t 'lifted lifted-rr int-t
         (lambda (s1 x)
           (let* ([go (fresh!)] [n (fresh!)] [b (fresh!)])
             (letrec-in
              (list (list (id "go" go (arr int-u int-u) 'lifted)
                          (lam (list (id "n" n int-u 'int))
                               (case-of (loc "n" n) (id "b" b int-u 'int) int-u
                                 (list (alt-default
                                        (app (loc "go" go) (prim "-#" (loc "n" n) (int 1))))
                                       (alt-int 0 (int 42)))))))
              (let* ([r (fresh!)])
                (case-of (app (loc "go" go) (int 100000000)) (id "r" r int-u 'int) int-t
                  (list (alt-default (app (gvar (types-name "I#")) (loc "r" r))))))))))))
   ;; main = \s -> four newMVar#s, then main-body
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (new-mv s
           (lambda (s1 ms)
             (new-mv s1
               (lambda (s2 mr)
                 (new-mv s2
                   (lambda (s3 ma)
                     (new-mv s3
                       (lambda (s4 mb) (main-body ms mr ma mb s4)))))))))))))
   run-main-top))
