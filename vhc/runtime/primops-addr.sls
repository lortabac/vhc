;;; The Addr# primops: arithmetic, comparisons, and index/read/write of
;;; each element type (spec §8.3, docs/runtime.md). One procedure per
;;; primop, named by Note [Primop names] in (vhc backend names):
;;; plusAddr# is prim:plusAddr^.
;;;
;;; Addr# is an exact integer in [0, 2^64), like Word# (a fixnum in
;;; practice). nullAddr# has no procedure: lowering makes it the
;;; literal 0. Arguments are never checked. A bad address is undefined
;;; behaviour: foreign-ref on it can kill the process.
;;;
;;; State# is erased (docs/runtime.md, The contract): a read takes the
;;; address and the index and gives one value; a write gives one
;;; unspecified value. A read is the index op (an alias).
;;;
;;; The bodies are small and use only Chez primitives and constants,
;;; so Chez inlines them (rt-primops.ss checks a hot set). Keep them
;;; so.
;;;
;;; Breaks of STYLE.md:
;;; - the procedures have no comment each, and the one-liners have no
;;;   blank line between them: the names are GHC's, and primops.txt
;;;   says what they do;
;;; - the names are not kebab-case and have `:` and `^` (Note [Primop
;;;   names] in (vhc backend names));
;;; - fx ops: fx* for the offsets and fxlogand in the Char write (a
;;;   valid index and a Char# are fixnums), fixnum? and fx>= on the
;;;   fast path of plusAddr# (as in primops-int). These are hot.
;;;
;;; The source is the same in both variants: it uses nothing from
;;; prims.
(library (vhc runtime primops-addr)
  (export
    ;; Arithmetic and comparisons
    prim:plusAddr^ prim:minusAddr^ prim:remAddr^ prim:addr2Int^ prim:int2Addr^
    prim:gtAddr^ prim:geAddr^ prim:eqAddr^ prim:neAddr^ prim:ltAddr^ prim:leAddr^
    ;; index
    prim:indexCharOffAddr^ prim:indexWideCharOffAddr^ prim:indexIntOffAddr^
    prim:indexWordOffAddr^ prim:indexAddrOffAddr^ prim:indexFloatOffAddr^
    prim:indexDoubleOffAddr^ prim:indexInt8OffAddr^ prim:indexWord8OffAddr^
    prim:indexInt16OffAddr^ prim:indexWord16OffAddr^ prim:indexInt32OffAddr^
    prim:indexWord32OffAddr^ prim:indexInt64OffAddr^ prim:indexWord64OffAddr^
    prim:indexStablePtrOffAddr^
    ;; read
    prim:readCharOffAddr^ prim:readWideCharOffAddr^ prim:readIntOffAddr^
    prim:readWordOffAddr^ prim:readAddrOffAddr^ prim:readFloatOffAddr^
    prim:readDoubleOffAddr^ prim:readInt8OffAddr^ prim:readWord8OffAddr^
    prim:readInt16OffAddr^ prim:readWord16OffAddr^ prim:readInt32OffAddr^
    prim:readWord32OffAddr^ prim:readInt64OffAddr^ prim:readWord64OffAddr^
    prim:readStablePtrOffAddr^
    ;; write
    prim:writeCharOffAddr^ prim:writeWideCharOffAddr^ prim:writeIntOffAddr^
    prim:writeWordOffAddr^ prim:writeAddrOffAddr^ prim:writeFloatOffAddr^
    prim:writeDoubleOffAddr^ prim:writeInt8OffAddr^ prim:writeWord8OffAddr^
    prim:writeInt16OffAddr^ prim:writeWord16OffAddr^ prim:writeInt32OffAddr^
    prim:writeWord32OffAddr^ prim:writeInt64OffAddr^ prim:writeWord64OffAddr^
    prim:writeStablePtrOffAddr^)
  (import (chezscheme)
          (vhc runtime exception))

  #| Note [Addr# access]

  index<T>OffAddr# a i reads the element i of type T at a: the
  offset is i times the size of T, in bytes (primops.txt). The Chez
  types:

    Char           unsigned-8    1     Int8   integer-8    1
    WideChar       unsigned-32   4     Word8  unsigned-8   1
    Int, Int64     integer-64    8     Int16  integer-16   2
    Word, Word64   unsigned-64   8     Word16 unsigned-16  2
    Addr           uptr          8     Int32  integer-32   4
    Float          float         4     Word32 unsigned-32  4
    Double         double        8

  Reads zero-extend Char and WideChar, as GHC does (mo_u_8ToWord).
  Writes keep the low 8 bits of a Char and the low 32 of a WideChar
  (GHC's MO_WordTo8, MO_WordTo32): a Char# above 255 is not an error.
  The other values are canonical (docs/runtime.md), so they fit.
  The StablePtr ops are the Addr ones: a StablePtr# has the addr rep.

  The arithmetic follows GHC's StgToCmm: plusAddr# wraps mod 2^64,
  minusAddr# wraps to an Int#, the comparisons are unsigned, remAddr#
  is the unsigned rem of the two words (by 0 raises divZero, as
  remWord# does), addr2Int# and int2Addr# keep all 64 bits.
  |#

  (define two64 18446744073709551616)      ; 2^64
  (define two63 9223372036854775808)       ; 2^63
  (define int-max 9223372036854775807)     ; 2^63 - 1
  (define word-mask 18446744073709551615)  ; 2^64 - 1

  ;;; Arithmetic and comparisons (Note [Addr# access])

  (define (prim:plusAddr^ a i)
    (let ([r (+ a i)])
      (if (and (fixnum? r) (fx>= r 0)) r (logand r word-mask))))

  (define (prim:minusAddr^ a b)
    (let ([r (- a b)])
      (if (fixnum? r) r (- (logand (+ r two63) word-mask) two63))))

  (define (prim:remAddr^ a i)
    (if (= i 0)
        (raise-div-zero)
        (let ([r (remainder a (logand i word-mask))])
          (if (> r int-max) (- r two64) r))))

  (define (prim:addr2Int^ a) (if (> a int-max) (- a two64) a))
  (define (prim:int2Addr^ i) (if (< i 0) (+ i two64) i))

  (define (prim:gtAddr^ a b) (if (> a b) 1 0))
  (define (prim:geAddr^ a b) (if (>= a b) 1 0))
  (define (prim:eqAddr^ a b) (if (= a b) 1 0))
  (define (prim:neAddr^ a b) (if (= a b) 0 1))
  (define (prim:ltAddr^ a b) (if (< a b) 1 0))
  (define (prim:leAddr^ a b) (if (<= a b) 1 0))

  ;;; index

  (define (prim:indexCharOffAddr^ a i) (foreign-ref 'unsigned-8 a i))
  (define (prim:indexWideCharOffAddr^ a i) (foreign-ref 'unsigned-32 a (fx* i 4)))
  (define (prim:indexIntOffAddr^ a i) (foreign-ref 'integer-64 a (fx* i 8)))
  (define (prim:indexWordOffAddr^ a i) (foreign-ref 'unsigned-64 a (fx* i 8)))
  (define (prim:indexAddrOffAddr^ a i) (foreign-ref 'uptr a (fx* i 8)))
  (define (prim:indexFloatOffAddr^ a i) (foreign-ref 'float a (fx* i 4)))
  (define (prim:indexDoubleOffAddr^ a i) (foreign-ref 'double a (fx* i 8)))
  (define (prim:indexInt8OffAddr^ a i) (foreign-ref 'integer-8 a i))
  (define (prim:indexWord8OffAddr^ a i) (foreign-ref 'unsigned-8 a i))
  (define (prim:indexInt16OffAddr^ a i) (foreign-ref 'integer-16 a (fx* i 2)))
  (define (prim:indexWord16OffAddr^ a i) (foreign-ref 'unsigned-16 a (fx* i 2)))
  (define (prim:indexInt32OffAddr^ a i) (foreign-ref 'integer-32 a (fx* i 4)))
  (define (prim:indexWord32OffAddr^ a i) (foreign-ref 'unsigned-32 a (fx* i 4)))
  (define (prim:indexInt64OffAddr^ a i) (foreign-ref 'integer-64 a (fx* i 8)))
  (define (prim:indexWord64OffAddr^ a i) (foreign-ref 'unsigned-64 a (fx* i 8)))

  ;;; read: the index ops, with State# erased

  (define prim:readCharOffAddr^ prim:indexCharOffAddr^)
  (define prim:readWideCharOffAddr^ prim:indexWideCharOffAddr^)
  (define prim:readIntOffAddr^ prim:indexIntOffAddr^)
  (define prim:readWordOffAddr^ prim:indexWordOffAddr^)
  (define prim:readAddrOffAddr^ prim:indexAddrOffAddr^)
  (define prim:readFloatOffAddr^ prim:indexFloatOffAddr^)
  (define prim:readDoubleOffAddr^ prim:indexDoubleOffAddr^)
  (define prim:readInt8OffAddr^ prim:indexInt8OffAddr^)
  (define prim:readWord8OffAddr^ prim:indexWord8OffAddr^)
  (define prim:readInt16OffAddr^ prim:indexInt16OffAddr^)
  (define prim:readWord16OffAddr^ prim:indexWord16OffAddr^)
  (define prim:readInt32OffAddr^ prim:indexInt32OffAddr^)
  (define prim:readWord32OffAddr^ prim:indexWord32OffAddr^)
  (define prim:readInt64OffAddr^ prim:indexInt64OffAddr^)
  (define prim:readWord64OffAddr^ prim:indexWord64OffAddr^)
  (define prim:indexStablePtrOffAddr^ prim:indexAddrOffAddr^)
  (define prim:readStablePtrOffAddr^ prim:indexAddrOffAddr^)

  ;;; write: Char and WideChar keep their low bits (Note [Addr# access])

  (define (prim:writeCharOffAddr^ a i c) (foreign-set! 'unsigned-8 a i (fxlogand c 255)))
  (define (prim:writeWideCharOffAddr^ a i c)
    (foreign-set! 'unsigned-32 a (fx* i 4) (logand c #xFFFFFFFF)))
  (define (prim:writeIntOffAddr^ a i v) (foreign-set! 'integer-64 a (fx* i 8) v))
  (define (prim:writeWordOffAddr^ a i v) (foreign-set! 'unsigned-64 a (fx* i 8) v))
  (define (prim:writeAddrOffAddr^ a i v) (foreign-set! 'uptr a (fx* i 8) v))
  (define (prim:writeFloatOffAddr^ a i v) (foreign-set! 'float a (fx* i 4) v))
  (define (prim:writeDoubleOffAddr^ a i v) (foreign-set! 'double a (fx* i 8) v))
  (define (prim:writeInt8OffAddr^ a i v) (foreign-set! 'integer-8 a i v))
  (define (prim:writeWord8OffAddr^ a i v) (foreign-set! 'unsigned-8 a i v))
  (define (prim:writeInt16OffAddr^ a i v) (foreign-set! 'integer-16 a (fx* i 2) v))
  (define (prim:writeWord16OffAddr^ a i v) (foreign-set! 'unsigned-16 a (fx* i 2) v))
  (define (prim:writeInt32OffAddr^ a i v) (foreign-set! 'integer-32 a (fx* i 4) v))
  (define (prim:writeWord32OffAddr^ a i v) (foreign-set! 'unsigned-32 a (fx* i 4) v))
  (define (prim:writeInt64OffAddr^ a i v) (foreign-set! 'integer-64 a (fx* i 8) v))
  (define (prim:writeWord64OffAddr^ a i v) (foreign-set! 'unsigned-64 a (fx* i 8) v))
  (define prim:writeStablePtrOffAddr^ prim:writeAddrOffAddr^))
