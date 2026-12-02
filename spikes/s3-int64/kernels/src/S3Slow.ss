;;; The source of kernels/S3Slow.vcore (spike S3, S06.T02). regen.sh
;;; builds it with tools/vcore-build.ss. Edit this, not the .vcore.
;;; Module S3Slow: slow-path loops, on Word64# values that span 64
;;; bits, in the Core GHC gives for Word64 code. Three copies A, B, C
;;; of each loop, as in S3Fast.
;;;
;;;   mixCtr    bench/b/b-vector/gen/src/VGen.hs: acc + rnd s i, for
;;;             i = i0 ...: independent steps
;;;   mixChain  z <- mix64 z: a latency chain
;;;   fnv       VGen's fnvI: h <- (h xor fromIntegral x) * prime, x
;;;             the Int element i & mask of arr
;;;   swar      text-2.1.3 cbits/measure_off.c, measure_off_naive
;;;             l.67-90, translated by hand: the leading bytes of the
;;;             64-bit word i & mask of arr, added to acc (an Int#)
(import (chezscheme) (tests core-src) (s3 decls))

;; set-module! returns nothing: the define is only there because a
;; body can't have an expression before its defines.
(define module-set (set-module! "S3Slow"))

(define copies '("A" "B" "C"))

(define (w64 n) `(lit word64 ,n))

(define (count-down done step)
  `(case* n int (default ,step) (int 0 ,done)))

;; mix64 z0 = z2 `xor` (z2 `shiftR` 31), where
;;   z1 = (z0 `xor` (z0 `shiftR` 30)) * 0xbf58476d1ce4e5b9
;;   z2 = (z1 `xor` (z1 `shiftR` 27)) * 0x94d049bb133111eb
;; z0 is a local (it is used twice).
(define (mix64 z0)
  `(let ((z1 w64 (prim "timesWord64#"
                       (prim "xor64#" ,z0 (prim "uncheckedShiftRL64#" ,z0 30))
                       ,(w64 #xbf58476d1ce4e5b9)))
         (z2 w64 (prim "timesWord64#"
                       (prim "xor64#" z1 (prim "uncheckedShiftRL64#" z1 27))
                       ,(w64 #x94d049bb133111eb))))
     (prim "xor64#" z2 (prim "uncheckedShiftRL64#" z2 31))))

;; rnd s i = mix64 (s + fromIntegral (i + 1) * 0x9e3779b97f4a7c15)
(define (mix-ctr copy)
  (let ([self (string-append "mixCtr" copy)])
    (deftop! self '((n int) (i int) (s w64) (acc w64)) 'w64
      (count-down 'acc
        `(let ((z0 w64 (prim "plusWord64#" s
                             (prim "timesWord64#"
                                   (prim "int64ToWord64#"
                                         (prim "intToInt64#" (prim "+#" i 1)))
                                   ,(w64 #x9e3779b97f4a7c15))))
               (r w64 ,(mix64 'z0)))
           (call ,self (prim "-#" n 1) (prim "+#" i 1) s (prim "plusWord64#" acc r)))))))

(define (mix-chain copy)
  (let ([self (string-append "mixChain" copy)])
    (deftop! self '((n int) (z w64)) 'w64
      (count-down 'z
        `(let ((r w64 ,(mix64 'z)))
           (call ,self (prim "-#" n 1) r))))))

;; fnvI h x = (h `xor` fromIntegral x) * 0x100000001b3
(define (fnv copy)
  (let ([self (string-append "fnv" copy)])
    (deftop! self '((n int) (i int) (arr ba) (mask int) (h w64)) 'w64
      (count-down 'h
        `(let ((x int (prim "indexIntArray#" arr (prim "andI#" i mask)))
               (h2 w64 (prim "timesWord64#"
                             (prim "xor64#" h
                                   (prim "int64ToWord64#" (prim "intToInt64#" x)))
                             ,(w64 #x100000001b3))))
           (call ,self (prim "-#" n 1) (prim "+#" i 1) arr mask h2))))))

;; w64 = ((w64 << 1) | ~w64) & 0x8080808080808080
;; leads = ((w64 >> 7) * 0x0101010101010101) >> 56
(define (swar copy)
  (let ([self (string-append "swar" copy)])
    (deftop! self '((n int) (i int) (arr ba) (mask int) (acc int)) 'int
      (count-down 'acc
        `(let ((w w64 (prim "indexWord64Array#" arr (prim "andI#" i mask)))
               (v w64 (prim "and64#"
                            (prim "or64#" (prim "uncheckedShiftL64#" w 1)
                                  (prim "not64#" w))
                            ,(w64 #x8080808080808080)))
               (leads w64 (prim "uncheckedShiftRL64#"
                                (prim "timesWord64#" (prim "uncheckedShiftRL64#" v 7)
                                      ,(w64 #x0101010101010101))
                                56)))
           (call ,self (prim "-#" n 1) (prim "+#" i 1) arr mask
                 (prim "+#" acc (prim "word2Int#" (prim "word64ToWord#" leads)))))))))

`((vhc-core 2)
  (header "main" "S3Slow" (flags 1 () ()) () () #t)
  ,@(op-extids '("+#" "-#" "andI#" "plusWord64#" "timesWord64#" "xor64#" "and64#" "or64#"
                 "not64#" "uncheckedShiftL64#" "uncheckedShiftRL64#" "intToInt64#"
                 "int64ToWord64#" "word64ToWord#" "word2Int#" "indexIntArray#"
                 "indexWord64Array#"))
  ,@(sorted-extdecls (append ghc-extdecls (map (lambda (d) `(extdecl ,d)) s3-prim-decls)))
  ,@(map mix-ctr copies)
  ,@(map mix-chain copies)
  ,@(map fnv copies)
  ,@(map swar copies))
