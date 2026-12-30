;;; The source of tests/run/core/ghc-internal/tophandler.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. A small GHC.Internal.TopHandler for
;;; tests/run/core/main, shaped like base's:
;;; - stdout is block buffered: putBuf copies a C string into a pinned
;;;   buffer, and only flushStdHandles writes it (write(2) on fd 1);
;;; - runMainIO installs the SIGINT reset (base's ccall) and runs main
;;;   under catch# with topHandler;
;;; - realHandler flushes, then exits by the exception: 0 for ExitOk,
;;;   n for ExitFail n, else "Uncaught exception MSG" through the C
;;;   errorBelch2 and exit 1. Exits go through the rts: entry
;;;   shutdownHaskellAndExit, which flushes again.
;;;
;;; - runIO and runNonIO run a callback under catch# with topHandler,
;;;   as base's: roots of the runtime (D307), so every program needs
;;;   them. The main/ffi-* cases run them.
;;;
;;; Beyond them it only covers the exit paths. runMainIO skips base's myThreadId,
;;; mkWeakThreadId, rts_setMainThread and the SIGINT setHandler.
;;; exitHelper passes the code through with no clamp: base's sends
;;; codes outside 0..255 to 255 or shutdownHaskellAndSignal, and
;;; tests/unit/rt-rts.ss covers those entries.
;;;
;;; Serials go up in text order in each top: fresh! gives them, and the
;;; builders call it in that order (let*). A polymorphic top's type
;;; takes serial 0 (its forall), so its rhs starts at 1.
(import (chezscheme) (tests core-src))

(define rw-t (prim-t "RealWorld"))
;; occ args..., occ a TopHandler name
(define (th-call occ . args) (apply app (gvar (th-name occ)) args))
(define (i+ a b) (prim "+#" a b))
(define (int-io-res) (utup2-t zero-rr int-rr state-t int-u))

;; The C calls, with Int# for C's int and size_t (x86_64).
(define sig-install-t (arrs int-u int-u addr-t state-t (int-io-res)))
(define write-t (arrs int-u addr-t int-u state-t (int-io-res)))
(define belch-t (arrs addr-t addr-t state-t solo-st-t))
(define exit-t (arrs int-u int-u state-t solo-st-t))

;; forall a. ty-of a, a the forall's serial 0
(define (poly ty-of) (forall "a" 0 type-lifted (ty-of (tv "a" 0))))

;; \@a xs -> e, from (body a) = \xs -> e: a lam's body can't be a
;; lam. The type binder takes serial 1 (fresh! skips the forall's 0
;; first).
(define (ty-lam body)
  (let* ([skip (fresh!)]
         [a (fresh!)]
         [inner (body (tv "a" a))])
    ;; inner is (lam params body)
    (lam (cons (tybndr "a" a type-lifted) (cadr inner)) (caddr inner))))

;; case stdoutBuf of b { Buf mba -> k mba }
(define (with-buf ty k)
  (let* ([b (fresh!)] [mba (fresh!)])
    (case-of (gvar (th-name "stdoutBuf")) (id "b" b buf-t 'lifted) ty
      (list (alt-con (th-name "Buf") (list (id "mba" mba mba-t 'unlifted))
              (k (loc "mba" mba)))))))

;; readIntArray# @RealWorld mba 0# s: the count
(define (read-count mba s) (prim "readIntArray#" (tyarg rw-t) mba (int 0) s))
;; writeIntArray# @RealWorld mba 0# n s
(define (write-count mba n s) (prim "writeIntArray#" (tyarg rw-t) mba (int 0) n s))

(define (bind-int scrut ty k) (bind-io scrut int-u 'int int-rr ty k))

;; (# s, x #), x of type a
(define (ret-of a s x)
  (app (gvar (types-name "(#,#)")) (tyarg zero-rr) (tyarg lifted-rr) (tyarg state-t)
       (tyarg a) s x))

`((vhc-core 2)
  (header "ghc-internal" "GHC.Internal.TopHandler" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Exception.Type")
           (dep "ghc-internal" "GHC.Internal.Tuple")
           (dep "ghc-internal" "GHC.Internal.Types"))
          () #t)
  ,@tophandler-decls
  ,@(ghc-extids '("newPinnedByteArray#" "readIntArray#" "writeIntArray#" "writeCharArray#"
                  "mutableByteArrayContents#" "plusAddr#" "indexCharOffAddr#" "+#" ">=#"
                  "catch#" "raiseIO#" "realWorld#" "nullAddr#" "(#,#)" "MkSolo#" "()"
                  "ErrorMsg"))
  ,@(as-extdecls (append prim-decls static-prim-decls types-decls tuple-decls
                         exception-decls))
  ;; stdoutBuf = case newPinnedByteArray# 4104# realWorld# of (# s, mba #) ->
  ;;   case writeIntArray# mba 0# 0# s of s1 -> Buf mba
  ;; The count at offset 0, then 4096 bytes of data.
  ,(io-top! (th-name "stdoutBuf") buf-t
     (lambda ()
       (bind-io (lambda () (prim "newPinnedByteArray#" (tyarg rw-t) (int 4104)
                                 (gvar (prim-name "realWorld#"))))
                mba-t 'unlifted unlifted-rr buf-t
         (lambda (s mba)
           (then-st (lambda () (write-count mba (int 0) s)) buf-t
             (lambda (s1) (th-call "Buf" mba)))))))
  ;; flushBuf = \s -> case stdoutBuf of Buf mba -> case count of
  ;;   { DEFAULT -> write 1 (data) n, count = 0; 0# -> (# s, () #) }
  ,(io-top! (th-name "flushBuf") (io-of unit-t)
     (lambda ()
       (io-lam
        (lambda (s0)
          (with-buf io-unit
            (lambda (mba)
              (bind-int (lambda () (read-count mba s0)) io-unit
                (lambda (s1 n)
                  (let* ([n1 (fresh!)]
                         [more
                          (bind-int
                           (lambda ()
                             (app (ccall "write" write-t)
                                  (int 1)
                                  (prim "plusAddr#"
                                        (prim "mutableByteArrayContents#" (tyarg rw-t)
                                              mba)
                                        (int 8))
                                  n s1))
                           io-unit
                           (lambda (s2 r)
                             (then-st (lambda () (write-count mba (int 0) s2)) io-unit
                               (lambda (s3) (ret-unit s3)))))]
                         [none (ret-unit s1)])
                    (case-of n (id "n1" n1 int-u 'int) io-unit
                      (list (alt-default more) (alt-int 0 none))))))))))))
  ;; flushStdHandles = \s -> catch# flushBuf (\e s -> (# s, () #)) s:
  ;; an exception is dropped, as base's
  ,(io-top! (th-name "flushStdHandles") (io-of unit-t)
     (lambda ()
       (io-lam
        (lambda (s)
          (let* ([e (fresh!)] [s1 (fresh!)])
            (catch-io unit-t (gvar (th-name "flushBuf"))
                      (lam (list (id "e" e exc-t 'lifted) (id "s1" s1 state-t 'zero))
                           (ret-unit (loc "s1" s1)))
                      s))))))
  ;; putByte = \c s -> stdout's next byte is c; flushes first when the
  ;; buffer is full
  ,(io-top! (th-name "putByte") (arr char-u (io-of unit-t))
     (lambda ()
       (let* ([c (fresh!)] [s0 (fresh!)])
         (lam (list (id "c" c char-u 'word) (id "s0" s0 state-t 'zero))
           (with-buf io-unit
             (lambda (mba)
               (bind-int (lambda () (read-count mba (loc "s0" s0))) io-unit
                 (lambda (s1 n)
                   (then-io
                    (lambda ()
                      (let* ([f (fresh!)]
                             [room (ret-unit s1)]
                             [full (th-call "flushStdHandles" s1)])
                        (case-of (prim ">=#" n (int 4096)) (id "f" f int-u 'int) io-unit
                          (list (alt-default room) (alt-int 1 full)))))
                    io-unit
                    (lambda (s2)
                      (bind-int (lambda () (read-count mba s2)) io-unit
                        (lambda (s3 k)
                          (then-st
                           (lambda ()
                             (prim "writeCharArray#" (tyarg rw-t) mba (i+ k (int 8))
                                   (loc "c" c) s3))
                           io-unit
                           (lambda (s4)
                             (then-st (lambda () (write-count mba (i+ k (int 1)) s4))
                                      io-unit
                               (lambda (s5) (ret-unit s5)))))))))))))))))
  ;; putBuf = \m s -> each byte of the C string m, putByte
  ,(io-top! (th-name "putBuf") (arr addr-t (io-of unit-t))
     (lambda ()
       (let* ([m (fresh!)] [s0 (fresh!)] [go (fresh!)] [i (fresh!)] [s (fresh!)]
              [ch (fresh!)])
         (lam (list (id "m" m addr-t 'addr) (id "s0" s0 state-t 'zero))
           (letrec-in
            (list (list (id "go" go (arrs int-u (io-of unit-t)) 'lifted)
                        (lam (list (id "i" i int-u 'int) (id "s" s state-t 'zero))
                          (let* ([more (then-io
                                        (lambda ()
                                          (th-call "putByte" (loc "ch" ch)
                                               (loc "s" s)))
                                        io-unit
                                        (lambda (s1)
                                          (app (loc "go" go) (i+ (loc "i" i) (int 1))
                                               s1)))]
                                 [done (ret-unit (loc "s" s))])
                            (case-of (prim "indexCharOffAddr#" (loc "m" m) (loc "i" i))
                                     (id "ch" ch char-u 'word) io-unit
                              (list (alt-default more)
                                    `(alt (alit (char 0)) () ,done)))))))
            (app (loc "go" go) (int 0) (loc "s0" s0)))))))
  ;; exitHelper = \@a r s -> case shutdownHaskellAndExit r 0# s of
  ;;   (# s1 #) -> raiseIO# (ErrorMsg "If you can read this, ...") s1
  ,(io-top! (th-name "exitHelper") (poly (lambda (a) (arr int-u (io-of a))))
     (lambda ()
       (ty-lam
        (lambda (a)
          (let* ([r (fresh!)] [s (fresh!)])
            (lam (list (id "r" r int-u 'int) (id "s" s state-t 'zero))
              (then-void (lambda () (app (ccall "shutdownHaskellAndExit" exit-t)
                                         (loc "r" r) (int 0) (loc "s" s)))
                         (io-res-of a)
                (lambda (s1)
                  (raise-io a (error-msg (string-append "If you can read this,"
                                                        " shutdownHaskellAndExit did"
                                                        " not exit."))
                            s1)))))))))
  ;; reportError = \m s -> flushStdHandles, then
  ;; errorBelch2 "Uncaught exception %s"# m. base passes "%s" and
  ;; builds the text in Haskell: the output is the same.
  ,(io-top! (th-name "reportError") (arr addr-t (io-of unit-t))
     (lambda ()
       (let* ([m (fresh!)] [s0 (fresh!)])
         (lam (list (id "m" m addr-t 'addr) (id "s0" s0 state-t 'zero))
           (then-io (lambda () (th-call "flushStdHandles" (loc "s0" s0))) io-unit
             (lambda (s1)
               (then-void (lambda () (app (ccall "errorBelch2" belch-t)
                                          (str-lit "Uncaught exception %s") (loc "m" m)
                                          s1))
                          io-unit
                 (lambda (s2) (ret-unit s2)))))))))
  ;; realHandler = \@a e s -> flushStdHandles, then case e of
  ;;   { ErrorMsg m -> reportError m, exitHelper 1#; ExitOk -> exitHelper 0#;
  ;;     ExitFail n -> exitHelper n }
  ,(io-top! (th-name "realHandler") (poly (lambda (a) (arr exc-t (io-of a))))
     (lambda ()
       (ty-lam
        (lambda (a)
          (let* ([e (fresh!)] [s0 (fresh!)])
            (lam (list (id "e" e exc-t 'lifted) (id "s0" s0 state-t 'zero))
              (then-io (lambda () (th-call "flushStdHandles" (loc "s0" s0)))
                       (io-res-of a)
                (lambda (s1)
                  (let* ([exit-with (lambda (code s)
                                      (th-call "exitHelper" (tyarg a) code s))]
                         [e1 (fresh!)]
                         [m (fresh!)]
                         [msg (then-io (lambda () (th-call "reportError" (loc "m" m) s1))
                                       (io-res-of a)
                                (lambda (s2) (exit-with (int 1) s2)))]
                         [n (fresh!)])
                    (case-of (loc "e" e) (id "e1" e1 exc-t 'lifted) (io-res-of a)
                      (list (alt-con (exc-name "ErrorMsg") (list (id "m" m addr-t 'addr))
                              msg)
                            (alt-con (exc-name "ExitOk") '() (exit-with (int 0) s1))
                            (alt-con (exc-name "ExitFail") (list (id "n" n int-u 'int))
                              (exit-with (loc "n" n) s1)))))))))))))
  ;; topHandler = \@a e s -> catch# (realHandler @a e) (topHandler @a) s
  ,(io-top-rec! (th-name "topHandler") (poly (lambda (a) (arr exc-t (io-of a))))
     (lambda ()
       (ty-lam
        (lambda (a)
          (let* ([e (fresh!)] [s (fresh!)])
            (lam (list (id "e" e exc-t 'lifted) (id "s" s state-t 'zero))
              (catch-io a (th-call "realHandler" (tyarg a) (loc "e" e))
                        (th-call "topHandler" (tyarg a))
                        (loc "s" s))))))))
  ;; runMainIO = \@a main s -> case stg_sig_install 2# STG_SIG_RST
  ;;   nullAddr# s of (# s1, _ #) -> catch# main (topHandler @a) s1
  ;; STG_SIG_RST is -5 (rts/Signals.h), 2 is SIGINT.
  ,(io-top! (th-name "runMainIO") (poly (lambda (a) (arr (io-of a) (io-of a))))
     (lambda ()
       (ty-lam
        (lambda (a)
          (let* ([main (fresh!)] [s (fresh!)])
            (lam (list (id "main" main (io-of a) 'lifted) (id "s" s state-t 'zero))
              (bind-int (lambda () (app (ccall "stg_sig_install" sig-install-t)
                                        (int 2) (int -5) (gvar (prim-name "nullAddr#"))
                                        (loc "s" s)))
                        (io-res-of a)
                (lambda (s1 r)
                  (catch-io a (loc "main" main)
                            (th-call "topHandler" (tyarg a))
                            s1)))))))))
  ;; runIO = \@a m s -> catch# m (topHandler @a) s
  ,(io-top! (th-name "runIO") (poly (lambda (a) (arr (io-of a) (io-of a))))
     (lambda ()
       (ty-lam
        (lambda (a)
          (let* ([m (fresh!)] [s (fresh!)])
            (lam (list (id "m" m (io-of a) 'lifted) (id "s" s state-t 'zero))
              (catch-io a (loc "m" m) (th-call "topHandler" (tyarg a)) (loc "s" s))))))))
  ;; runNonIO = \@a x s -> catch# (\s1 -> case x of x1 { DEFAULT ->
  ;;   (# s1, x1 #) }) (topHandler @a) s: x forced under the catch#
  ,(io-top! (th-name "runNonIO") (poly (lambda (a) (arr a (io-of a))))
     (lambda ()
       (ty-lam
        (lambda (a)
          (let* ([x (fresh!)] [s (fresh!)] [s1 (fresh!)] [x1 (fresh!)])
            (lam (list (id "x" x a 'lifted) (id "s" s state-t 'zero))
              (catch-io a
                        (lam (list (id "s1" s1 state-t 'zero))
                          (case-of (loc "x" x) (id "x1" x1 a 'lifted) (io-res-of a)
                            (list (alt-default
                                   (ret-of a (loc "s1" s1) (loc "x1" x1))))))
                        (th-call "topHandler" (tyarg a))
                        (loc "s" s)))))))))
