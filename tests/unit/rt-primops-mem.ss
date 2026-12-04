;;; Tests for string literals, Addr# and ByteArray# (docs/runtime.md):
;;; what the oracle can't check. An unpackCString#-style loop, the
;;; trailing NUL, literals that survive a collection, pinned arrays
;;; that don't move, Addr# wrap, Char writes that keep 8 bits, the
;;; State#-erased arities and results, ByteArray# bounds checks, the
;;; Word8As ops. An rt- test: it runs against both variants.
;;;
;;; Never test an Addr# out of range: a bad foreign-ref kills the
;;; whole test process. Every address here points into a live
;;; buffer.
(import (chezscheme) (tests harness)
        (vhc runtime prims)
        (vhc runtime exception)
        (vhc runtime ffi)
        (vhc runtime primops-int)
        (vhc runtime primops-addr)
        (vhc runtime primops-bytearray))

(define word-max (- (expt 2 64) 1))
(define int-min (- (expt 2 63)))

;;; String literals

;; The literal of the bytes of string s (UTF-8).
(define (literal s) (make-string-literal (string->utf8 s)))

;; The bytes at addr up to the first NUL, the way unpackCString#
;; walks them: indexCharOffAddr#, eqChar#, plusAddr#. It reads at most
;; limit bytes, so a literal without its NUL can't make it read past
;; the end.
(define (unpack addr limit)
  (let loop ([a addr] [k 0] [acc '()])
    (cond
      [(= k limit) (reverse acc)]
      [(= (prim:eqChar^ (prim:indexCharOffAddr^ a 0) 0) 1) (reverse acc)]
      [else
       (loop (prim:plusAddr^ a 1) (+ k 1) (cons (prim:indexCharOffAddr^ a 0) acc))])))

;; unpack on the address of literal lit, within its bytes.
(define (unpack-literal lit)
  (unpack (string-literal-address lit) (bytevector-length lit)))

(define hello (literal "hello"))
(check-equal! "a literal is n+1 bytes" 6 (bytevector-length hello))
(check-equal! "a literal ends with NUL" 0 (bytevector-u8-ref hello 5))
(check-equal! "unpack hello" (bytevector->u8-list (string->utf8 "hello"))
              (unpack-literal hello))
(check! "indexCharOffAddr# at n is the NUL"
        (and (= (bytevector-length hello) 6)
             (= 0 (prim:indexCharOffAddr^ (string-literal-address hello) 5))))

(define high (make-string-literal (bytevector 200 255 128 1)))
(check-equal! "bytes >= 128 read unsigned" '(200 255 128 1)
              (unpack-literal high))
(check-equal! "indexInt8OffAddr# reads signed" -56
              (prim:indexInt8OffAddr^ (string-literal-address high) 0))

(define empty (make-string-literal (bytevector)))
(check-equal! "the empty literal is one NUL" '(0)
              (bytevector->u8-list empty))
(check-equal! "unpack the empty literal" '() (unpack-literal empty))

(define embedded (make-string-literal (bytevector 97 0 98)))
(check-equal! "an embedded NUL is kept" '(97 0 98 0) (bytevector->u8-list embedded))
(check-equal! "unpack stops at the embedded NUL" '(97)
              (unpack-literal embedded))
(check-equal! "the byte after the embedded NUL" 98
              (prim:indexCharOffAddr^ (string-literal-address embedded) 2))

(check! "a literal is a fresh copy"
        (let ([bv (bytevector 1 2 3)])
          (not (eq? bv (make-string-literal bv)))))
(check-equal! "a literal's address is its data" (pinned-bytevector-address hello)
              (string-literal-address hello))

;; Only a weak pair and the address are kept here: the registry
;; keeps the bytevector alive (Note [Literal registry] in ffi.sls).
;; The control shows that a dropped bytevector does die. The address
;; is read only when the literal is alive.
(define survivor (weak-cons (literal "survives a collect") '()))
(define survivor-addr (string-literal-address (car survivor)))
(define control (weak-cons (make-pinned-bytevector 19 0) '()))
(collect (collect-maximum-generation))
(collect (collect-maximum-generation))
(check! "control: a dropped bytevector dies" (bwp-object? (car control)))
(check! "a literal survives a full collection" (not (bwp-object? (car survivor))))
(unless (bwp-object? (car survivor))
  (check-equal! "a literal reads right after a full collection"
                (bytevector->u8-list (string->utf8 "survives a collect"))
                (unpack survivor-addr 19)))

;; Negative offsets from an interior address are fine.
(let ([a (prim:plusAddr^ (string-literal-address hello) 4)])
  (check-equal! "indexCharOffAddr# at -1" (char->integer #\l)
                (prim:indexCharOffAddr^ a -1)))

;;; Pinned arrays

;; pinned is used through pinned-addr until the end of the file. The
;; address doesn't keep it alive: the keep-live at the end does.
(define pinned (prim:newPinnedByteArray^ 16))
(define pinned-addr (prim:mutableByteArrayContents^ pinned))
(prim:writeWord64OffAddr^ pinned-addr 0 #x0102030405060708)
(prim:writeWord64OffAddr^ pinned-addr 1 0)
(collect (collect-maximum-generation))
(check-equal! "a pinned array does not move" pinned-addr
              (prim:byteArrayContents^ pinned))
(check-equal! "a write through the address shows in the array" #x0102030405060708
              (prim:indexWord64Array^ pinned 0))
(prim:writeInt32Array^ pinned 2 -2)
(check-equal! "a write to the array shows through the address" -2
              (prim:indexInt32OffAddr^ pinned-addr 2))
(check-equal! "index is in elements, not bytes" 0
              (prim:indexWord32OffAddr^ pinned-addr 3))
(when (eq? (native-endianness) 'little)
  (check-equal! "native order: Word32 0" #x05060708
                (prim:indexWord32OffAddr^ pinned-addr 0))
  (check-equal! "native order: the low byte first" 8 (prim:indexWord8Array^ pinned 0))
  (check-equal! "Int32 -2 bytes" '(254 255 255 255)
                (map (lambda (i) (prim:indexWord8Array^ pinned i)) '(8 9 10 11))))

;;; Addr# arithmetic: wrap and canonical results

(check-equal! "plusAddr# wraps up" 0 (prim:plusAddr^ word-max 1))
(check-equal! "plusAddr# wraps down" word-max (prim:plusAddr^ 0 -1))
(check! "plusAddr# gives a fixnum" (fixnum? (prim:plusAddr^ 5 3)))
(check-equal! "minusAddr# is an Int#" -1 (prim:minusAddr^ 0 1))
(check-equal! "minusAddr# wraps" 1 (prim:minusAddr^ 0 word-max))
(check-equal! "minusAddr# max - 0" -1 (prim:minusAddr^ word-max 0))
(check-equal! "addr2Int# 2^63" int-min (prim:addr2Int^ (expt 2 63)))
(check-equal! "addr2Int# max" -1 (prim:addr2Int^ word-max))
(check-equal! "int2Addr# minBound" (expt 2 63) (prim:int2Addr^ int-min))
(check-equal! "int2Addr# -1" word-max (prim:int2Addr^ -1))
(check-equal! "remAddr# is unsigned" 1 (prim:remAddr^ word-max 2))
(check-equal! "remAddr# by a negative Int# (a big word)" 5 (prim:remAddr^ 5 -1))
(check-equal! "gtAddr# is unsigned" 1 (prim:gtAddr^ word-max 0))
(check-equal! "remAddr# by 0 raises divZero" 'divZero
              (guard (c [(haskell-exception? c) (haskell-exception-payload c)]
                        [else 'other])
                (prim:remAddr^ 7 0)
                'none))

;;; Char and WideChar writes keep their low bits

(define bv (make-bytevector 16 0))
(prim:writeCharArray^ bv 0 #x141)
(check-equal! "writeCharArray# keeps 8 bits" #x41 (prim:readCharArray^ bv 0))
(check-equal! "writeCharArray# writes one byte" 0 (bytevector-u8-ref bv 1))
(prim:writeWideCharArray^ bv 1 #x1000000041)
(check-equal! "writeWideCharArray# keeps 32 bits" #x41 (prim:readWideCharArray^ bv 1))
(prim:writeCharOffAddr^ pinned-addr 0 #x1ff)
(check-equal! "writeCharOffAddr# keeps 8 bits" #xff (prim:readCharOffAddr^ pinned-addr 0))
(prim:writeWideCharOffAddr^ pinned-addr 1 #x10010FFFF)
(check-equal! "writeWideCharOffAddr# keeps 32 bits" #x10FFFF
              (prim:readWideCharOffAddr^ pinned-addr 1))
(prim:writeCharArray^ bv 2 #xe9)
(check-equal! "Char reads are unsigned" #xe9 (prim:indexCharArray^ bv 2))
(check-equal! "Int8 reads are signed" -23 (prim:indexInt8Array^ bv 2))

;;; Float, Double, Addr elements

(prim:writeFloatArray^ bv 1 1.5)
(check-equal! "Float round trip" 1.5 (prim:readFloatArray^ bv 1))
(prim:writeFloatArray^ bv 1 (flsingle 0.1))
(check! "a Float read is binary32"
        (let ([x (prim:indexFloatArray^ bv 1)]) (fl= x (flsingle x))))
(prim:writeDoubleArray^ bv 1 0.1)
(check-equal! "Double round trip" 0.1 (prim:readDoubleArray^ bv 1))
(prim:writeAddrArray^ bv 0 word-max)
(check-equal! "Addr round trip" word-max (prim:readAddrArray^ bv 0))
(prim:writeIntArray^ bv 0 int-min)
(check-equal! "Int round trip" int-min (prim:readIntArray^ bv 0))

;;; ByteArray#: State# erased, sizes, freeze/thaw

(define (arity f) (- (bitwise-length (procedure-arity-mask f)) 1))

(check-equal! "newByteArray# takes n only" 1 (arity prim:newByteArray^))
(check-equal! "readCharArray# takes the array and the index" 2
              (arity prim:readCharArray^))
(check-equal! "writeCharArray# takes three args" 3 (arity prim:writeCharArray^))
(check-equal! "writeCharOffAddr# takes three args" 3 (arity prim:writeCharOffAddr^))

;; The values of (thunk), as a list.
(define (values-of thunk) (call-with-values thunk list))

(check-equal! "newByteArray# gives one value" 1
              (length (values-of (lambda () (prim:newByteArray^ 8)))))
(check! "newByteArray# gives a bytevector of n bytes"
        (let ([b (prim:newByteArray^ 8)])
          (and (bytevector? b) (= 8 (bytevector-length b)))))
(check-equal! "a write gives one value" 1
              (length (values-of (lambda () (prim:writeCharArray^ bv 0 65)))))
(check-equal! "an Addr# write gives one value" 1
              (length (values-of (lambda () (prim:writeIntOffAddr^ pinned-addr 1 7)))))
(check-equal! "a read gives one value" 1
              (length (values-of (lambda () (prim:readIntArray^ bv 0)))))

(check! "unsafeFreezeByteArray# is the identity"
        (eq? bv (prim:unsafeFreezeByteArray^ bv)))
(check! "unsafeThawByteArray# is the identity" (eq? bv (prim:unsafeThawByteArray^ bv)))
(check-equal! "sizeofByteArray#" 16 (prim:sizeofByteArray^ bv))
(check-equal! "sizeofMutableByteArray#" 16 (prim:sizeofMutableByteArray^ bv))
(check-equal! "getSizeofMutableByteArray#" 16 (prim:getSizeofMutableByteArray^ bv))
(check-equal! "the empty array" 0 (prim:sizeofByteArray^ (prim:newByteArray^ 0)))

;;; ByteArray# bounds are checked (level 2)

(check-error! "indexCharArray# past the end raises"
              (lambda () (prim:indexCharArray^ bv 16)))
(check-error! "indexCharArray# at -1 raises" (lambda () (prim:indexCharArray^ bv -1)))
(check-error! "indexInt64Array# past the end raises"
              (lambda () (prim:indexInt64Array^ bv 2)))
(check-error! "writeInt32Array# past the end raises"
              (lambda () (prim:writeInt32Array^ bv 4 0)))

;;; Word8As ops: byte offsets, no alignment rule

(check! "indexWord8ArrayAsWord# at the last offset"
        (integer? (prim:indexWord8ArrayAsWord^ bv 8)))
(check-error! "indexWord8ArrayAsWord# past the end raises"
              (lambda () (prim:indexWord8ArrayAsWord^ bv 9)))
(check-error! "indexWord8ArrayAsWord# at -1 raises"
              (lambda () (prim:indexWord8ArrayAsWord^ bv -1)))
(check-error! "writeWord8ArrayAsInt32# past the end raises"
              (lambda () (prim:writeWord8ArrayAsInt32^ bv 13 0)))
(check-error! "readWord8ArrayAsWideChar# past the end raises"
              (lambda () (prim:readWord8ArrayAsWideChar^ bv 13)))

(prim:writeWord8ArrayAsChar^ bv 3 #x141)
(check-equal! "writeWord8ArrayAsChar# keeps 8 bits" #x41 (prim:indexWord8Array^ bv 3))
(prim:writeWord8ArrayAsWideChar^ bv 5 #x1000000041)
(check-equal! "writeWord8ArrayAsWideChar# keeps 32 bits" #x41
              (prim:readWord8ArrayAsWideChar^ bv 5))

(define mixed (make-bytevector 32))
(define pinned2 (prim:newPinnedByteArray^ 32))
(define pinned2-addr (prim:mutableByteArrayContents^ pinned2))
(do ([i 0 (+ i 1)]) ((= i 32))
  (bytevector-u8-set! mixed i (+ 1 (* 7 i)))
  (prim:writeWord8Array^ pinned2 i (+ 1 (* 7 i))))

;; Each element op at k agrees with the Word8As op at k times the
;; size. A row is (size element-op word8as-op).
(define array-pairs
  (list (list 8 prim:indexIntArray^ prim:indexWord8ArrayAsInt^)
        (list 8 prim:indexInt64Array^ prim:indexWord8ArrayAsInt64^)
        (list 8 prim:indexWordArray^ prim:indexWord8ArrayAsWord^)
        (list 8 prim:indexWord64Array^ prim:indexWord8ArrayAsWord64^)
        (list 8 prim:indexAddrArray^ prim:indexWord8ArrayAsAddr^)
        (list 8 prim:indexStablePtrArray^ prim:indexWord8ArrayAsStablePtr^)
        (list 8 prim:indexDoubleArray^ prim:indexWord8ArrayAsDouble^)
        (list 4 prim:indexWideCharArray^ prim:indexWord8ArrayAsWideChar^)
        (list 4 prim:indexInt32Array^ prim:indexWord8ArrayAsInt32^)
        (list 4 prim:indexWord32Array^ prim:indexWord8ArrayAsWord32^)
        (list 4 prim:indexFloatArray^ prim:indexWord8ArrayAsFloat^)
        (list 2 prim:indexInt16Array^ prim:indexWord8ArrayAsInt16^)
        (list 2 prim:indexWord16Array^ prim:indexWord8ArrayAsWord16^)
        (list 1 prim:indexCharArray^ prim:indexWord8ArrayAsChar^)))
(define addr-pairs
  (list (list 8 prim:indexIntOffAddr^ prim:indexWord8OffAddrAsInt^)
        (list 8 prim:indexInt64OffAddr^ prim:indexWord8OffAddrAsInt64^)
        (list 8 prim:indexWordOffAddr^ prim:indexWord8OffAddrAsWord^)
        (list 8 prim:indexWord64OffAddr^ prim:indexWord8OffAddrAsWord64^)
        (list 8 prim:indexAddrOffAddr^ prim:indexWord8OffAddrAsAddr^)
        (list 8 prim:indexStablePtrOffAddr^ prim:indexWord8OffAddrAsStablePtr^)
        (list 8 prim:indexDoubleOffAddr^ prim:indexWord8OffAddrAsDouble^)
        (list 4 prim:indexWideCharOffAddr^ prim:indexWord8OffAddrAsWideChar^)
        (list 4 prim:indexInt32OffAddr^ prim:indexWord8OffAddrAsInt32^)
        (list 4 prim:indexWord32OffAddr^ prim:indexWord8OffAddrAsWord32^)
        (list 4 prim:indexFloatOffAddr^ prim:indexWord8OffAddrAsFloat^)
        (list 2 prim:indexInt16OffAddr^ prim:indexWord8OffAddrAsInt16^)
        (list 2 prim:indexWord16OffAddr^ prim:indexWord8OffAddrAsWord16^)
        (list 1 prim:indexCharOffAddr^ prim:indexWord8OffAddrAsChar^)))

(for-each
 (lambda (row)
   (let ([size (car row)] [elem (cadr row)] [word8as (caddr row)])
     (check! (format "Word8As agrees with the element op: ~a" word8as)
             (let loop ([k 0])
               (or (= k (div 32 size))
                   (and (equal? (elem mixed k) (word8as mixed (* k size)))
                        (loop (+ k 1))))))))
 array-pairs)

(for-each
 (lambda (row)
   (let ([size (car row)] [elem (cadr row)] [word8as (caddr row)])
     (check! (format "Word8As agrees with the element op on Addr#: ~a" word8as)
             (let loop ([k 0])
               (or (= k (div 32 size))
                   (and (equal? (elem pinned2-addr k)
                                (word8as pinned2-addr (* k size)))
                        (loop (+ k 1))))))))
 addr-pairs)

(prim:writeWord8OffAddrAsChar^ pinned2-addr 3 #x141)
(check-equal! "writeWord8OffAddrAsChar# keeps 8 bits" #x41
              (prim:indexWord8OffAddr^ pinned2-addr 3))
(prim:writeWord8OffAddrAsWord32^ pinned2-addr 5 #xdeadbeef)
(check-equal! "an unaligned Addr# write round trip" #xdeadbeef
              (prim:readWord8OffAddrAsWord32^ pinned2-addr 5))
(check-equal! "a negative offset reads inside the buffer"
              (prim:indexWord16OffAddr^ pinned2-addr 0)
              (prim:indexWord8OffAddrAsWord16^ (prim:plusAddr^ pinned2-addr 3) -3))
(check-equal! "a negative offset reads bytes 1 and 2"
              (+ (prim:indexWord8Array^ pinned2 1)
                 (* 256 (prim:indexWord8Array^ pinned2 2)))
              (prim:indexWord8OffAddrAsWord16^ (prim:plusAddr^ pinned2-addr 3) -2))

;; pinned-addr is used above: keep pinned alive until here.
(keep-live pinned)
(keep-live pinned2)
