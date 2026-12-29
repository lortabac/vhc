;;; The source of tests/run/core/main/ffi-qsort/main.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. libc's qsort (a safe ccall) with a wrapper
;;; comparator, as GHC's fed001 and ffi013:
;;;   foreign import ccall "wrapper"
;;;     mkCmp :: (P -> P -> IO I32) -> IO (FunPtr ...)
;;;   foreign import ccall safe "qsort"
;;;     qsort :: Addr# -> Int# -> Int# -> FunPtr ... -> IO ()
;;; P and I32 are Main's own boxes (of Addr# and Int32#). main sorts a
;;; pinned array of the Ints 5 2 4 1 3, then writes them as digits
;;; from a byte buffer: "12345". The typestring is GHC's, "pp". Exit 0.
(import (chezscheme) (tests core-src))

(define (me occ) (main-name "Main" occ))
(define rw-t (prim-t "RealWorld"))
(define p-t `(tcon ,(me "P")))
(define i32-t `(tcon ,(me "I32")))
(define cmp-t (arrs p-t p-t (io-of i32-t)))
;; qsort :: Addr# -> Int# -> Int# -> Addr# -> IO (): size_t as Int#
(define qsort-t (arrs addr-t int-u int-u addr-t state-t solo-st-t))
(define values* '(5 2 4 1 3))

;; occ @RealWorld args
(define (rw-op occ . args) (apply prim occ (tyarg rw-t) args))

;; newPinnedByteArray# n s, then k s1 mba
(define (new-pinned n s ty k)
  (bind-io (lambda () (rw-op "newPinnedByteArray#" (int n) s)) mba-t 'unlifted unlifted-rr
           ty k))

;; case mutableByteArrayContents# mba of a { DEFAULT -> k a }
(define (contents mba ty k)
  (let* ([e (rw-op "mutableByteArrayContents#" mba)] [a (fresh!)])
    (case-of e (id "a" a addr-t 'addr) ty (list (alt-default (k (loc "a" a)))))))

;; writeIntArray# mba i v for each (i v) of ivs, then k s
(define (write-ints mba ivs s ty k)
  (if (null? ivs)
      (k s)
      (then-st (lambda ()
                 (rw-op "writeIntArray#" mba (int (caar ivs)) (int (cadar ivs)) s))
               ty
        (lambda (s1) (write-ints mba (cdr ivs) s1 ty k)))))

;; buf[i] = chr# (mba[i] +# 48#) for i from i to n-1, then k s
(define (write-digits mba buf i n s ty k)
  (if (= i n)
      (k s)
      (bind-io (lambda () (rw-op "readIntArray#" mba (int i) s)) int-u 'int int-rr ty
        (lambda (s1 x)
          (let* ([e (prim "chr#" (prim "+#" x (int 48)))] [c (fresh!)])
            (case-of e (id "c" c char-u 'word) ty
              (list (alt-default
                     (then-st (lambda ()
                                (rw-op "writeCharArray#" buf (int i) (loc "c" c) s1))
                              ty
                       (lambda (s2) (write-digits mba buf (+ i 1) n s2 ty k)))))))))))

;; writeCharArray# buf i c for each (i c) of ics, then k s
(define (write-chars buf ics s ty k)
  (if (null? ics)
      (k s)
      (then-st (lambda ()
                 (rw-op "writeCharArray#" buf (int (caar ics)) (lit-char (cadar ics)) s))
               ty
        (lambda (s1) (write-chars buf (cdr ics) s1 ty k)))))

;; readIntOffAddr# p 0# s, then k s1 x
(define (rd p s ty k)
  (bind-io (lambda () (rw-op "readIntOffAddr#" p (int 0) s)) int-u 'int int-rr ty k))

;; putBuf a s, a an Addr# atom
(define (put-buf-addr a s) (app (gvar (th-name "putBuf")) a s))

;; touch# @Unlifted @(MutableByteArray# RealWorld) @RealWorld x s, then k s1
(define (touch x s ty k)
  (then-st (lambda ()
             (prim "touch#" (tyarg (prom "Unlifted")) (tyarg mba-t) (tyarg rw-t) x s))
           ty k))

(define n (length values*))

(ffi-main-module '("newPinnedByteArray#" "writeIntArray#" "readIntArray#"
                   "mutableByteArrayContents#" "writeCharArray#" "chr#" "+#" "-#"
                   "readIntOffAddr#" "intToInt32#" "touch#" "makeStablePtr#")
  ;; data I32 = I32 Int32#; data P = P Addr#
  (list (data (me "I32") '() (list (con (me "I32") 1 i32-t `((,int32-u int32)))))
        (data (me "P") '() (list (con (me "P") 1 p-t `((,addr-t addr))))))
  (list
   ;; cmp = \a b s -> case a of P pa -> case b of P pb ->
   ;;   case readIntOffAddr# pa 0# s of (# s1, x #) ->
   ;;   case readIntOffAddr# pb 0# s1 of (# s2, y #) ->
   ;;   case intToInt32# (x -# y) of r { DEFAULT -> (# s2, I32 r #) }
   (io-top! (me "cmp") cmp-t
     (lambda ()
       (let* ([a (fresh!)] [b (fresh!)] [s (fresh!)]
              [a1 (fresh!)] [pa (fresh!)] [b1 (fresh!)] [pb (fresh!)]
              [res (io-res-of i32-t)])
         (lam (list (id "a" a p-t 'lifted) (id "b" b p-t 'lifted)
                    (id "s" s state-t 'zero))
              (case-of (loc "a" a) (id "a1" a1 p-t 'lifted) res
                (list (alt-con (me "P") (list (id "pa" pa addr-t 'addr))
                        (case-of (loc "b" b) (id "b1" b1 p-t 'lifted) res
                          (list (alt-con (me "P") (list (id "pb" pb addr-t 'addr))
                                  (rd (loc "pa" pa) (loc "s" s) res
                                    (lambda (s1 x)
                                      (rd (loc "pb" pb) s1 res
                                        (lambda (s2 y)
                                          (let* ([e (prim "intToInt32#" (prim "-#" x y))]
                                                 [r (fresh!)])
                                            (case-of e (id "r" r int32-u 'int32) res
                                              (list
                                               (alt-default
                                                (app (gvar (types-name "(#,#)"))
                                                     (tyarg zero-rr) (tyarg lifted-rr)
                                                     (tyarg state-t) (tyarg i32-t) s2
                                                     (app (gvar (me "I32"))
                                                          (loc "r" r)))))))))))))))))))))
   ;; main: the array, the wrapper, qsort, then the digits and "\n"
   ;; through putBuf
   (main-top
    (lambda ()
      (io-lam
       (lambda (s)
         (new-pinned (* 8 n) s io-unit
           (lambda (s1 mba)
             (write-ints mba (map list (iota n) values*) s1 io-unit
               (lambda (s2)
                 (contents mba io-unit
                   (lambda (arr)
                     (new-wrapper cmp-t (gvar (me "cmp")) "zdmainzdMainzdMainzumkCmp" "pp"
                                  s2 io-unit
                       (lambda (s3 fp)
                         (then-void
                          (lambda ()
                            (app (safe-ccall "qsort" qsort-t) arr (int n) (int 8) fp s3))
                          io-unit
                          (lambda (s4)
                            (new-pinned (+ n 2) s4 io-unit
                              (lambda (s5 buf)
                                (write-digits mba buf 0 n s5 io-unit
                                  (lambda (s6)
                                    (write-chars buf (list (list n #\newline)
                                                           (list (+ n 1) #\nul))
                                                 s6 io-unit
                                      (lambda (s7)
                                        (contents buf io-unit
                                          (lambda (b)
                                            (then-io (lambda () (put-buf-addr b s7))
                                                     io-unit
                                              (lambda (s8)
                                                (touch mba s8 io-unit
                                                  (lambda (s9)
                                                    (touch buf s9 io-unit
                                                      ret-unit)))))))))))))))))))))))))))
   run-main-top)
  (list `(fwrapper "zdmainzdMainzdMainzumkCmp" ,(arrs p-t p-t (io-tc-t i32-t)) ccall)))
