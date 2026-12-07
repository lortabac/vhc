;;; The Addr# primops: arithmetic, comparisons, index/read/write of
;;; each element type, and the atomic, cas and fetch ops (spec §8.3,
;;; docs/runtime.md). One procedure per primop, named by Note [Primop
;;; names] in (vhc backend names): plusAddr# is prim:plusAddr^.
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
;;;   fast path of plusAddr# (as in primops-int). These are hot. Also
;;;   fx= in the narrow cas ops (Note [Addr# atomics]).
;;;
;;; The copy and set ops call libc, and the cas, exchange and fetch ops
;;; are helpers: all stay cold calls.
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
    prim:writeStablePtrOffAddr^
    ;; index, unaligned
    prim:indexWord8OffAddrAsChar^ prim:indexWord8OffAddrAsWideChar^
    prim:indexWord8OffAddrAsInt^ prim:indexWord8OffAddrAsWord^
    prim:indexWord8OffAddrAsAddr^ prim:indexWord8OffAddrAsFloat^
    prim:indexWord8OffAddrAsDouble^ prim:indexWord8OffAddrAsStablePtr^
    prim:indexWord8OffAddrAsInt16^ prim:indexWord8OffAddrAsWord16^
    prim:indexWord8OffAddrAsInt32^ prim:indexWord8OffAddrAsWord32^
    prim:indexWord8OffAddrAsInt64^ prim:indexWord8OffAddrAsWord64^
    ;; read, unaligned
    prim:readWord8OffAddrAsChar^ prim:readWord8OffAddrAsWideChar^
    prim:readWord8OffAddrAsInt^ prim:readWord8OffAddrAsWord^
    prim:readWord8OffAddrAsAddr^ prim:readWord8OffAddrAsFloat^
    prim:readWord8OffAddrAsDouble^ prim:readWord8OffAddrAsStablePtr^
    prim:readWord8OffAddrAsInt16^ prim:readWord8OffAddrAsWord16^
    prim:readWord8OffAddrAsInt32^ prim:readWord8OffAddrAsWord32^
    prim:readWord8OffAddrAsInt64^ prim:readWord8OffAddrAsWord64^
    ;; write, unaligned
    prim:writeWord8OffAddrAsChar^ prim:writeWord8OffAddrAsWideChar^
    prim:writeWord8OffAddrAsInt^ prim:writeWord8OffAddrAsWord^
    prim:writeWord8OffAddrAsAddr^ prim:writeWord8OffAddrAsFloat^
    prim:writeWord8OffAddrAsDouble^ prim:writeWord8OffAddrAsStablePtr^
    prim:writeWord8OffAddrAsInt16^ prim:writeWord8OffAddrAsWord16^
    prim:writeWord8OffAddrAsInt32^ prim:writeWord8OffAddrAsWord32^
    prim:writeWord8OffAddrAsInt64^ prim:writeWord8OffAddrAsWord64^
    ;; copy, set
    prim:copyAddrToAddr^ prim:copyAddrToAddrNonOverlapping^ prim:setAddrRange^
    ;; atomic, cas, fetch
    prim:atomicReadWordAddr^ prim:atomicWriteWordAddr^
    prim:atomicExchangeAddrAddr^ prim:atomicExchangeWordAddr^
    prim:atomicCasAddrAddr^ prim:atomicCasWordAddr^ prim:atomicCasWord64Addr^
    prim:atomicCasWord8Addr^ prim:atomicCasWord16Addr^ prim:atomicCasWord32Addr^
    prim:fetchAddWordAddr^ prim:fetchSubWordAddr^ prim:fetchAndWordAddr^
    prim:fetchNandWordAddr^ prim:fetchOrWordAddr^ prim:fetchXorWordAddr^)
  (import (chezscheme)
          (vhc runtime exception)
          (only (vhc runtime ffi) foreign-call))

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

  indexWord8OffAddrAs<T># a i reads a T at the byte offset i: no
  scaling, no alignment rule (x86-64 and aarch64 allow unaligned
  loads), and a negative offset is fine if the access stays inside
  the memory. Char is the Char op, StablePtr is the Addr one.

  The arithmetic follows GHC's StgToCmm: plusAddr# wraps mod 2^64,
  minusAddr# wraps to an Int#, the comparisons are unsigned, remAddr#
  is the unsigned rem of the two words (by 0 raises divZero, as
  remWord# does), addr2Int# and int2Addr# keep all 64 bits.

  copyAddrToAddr# and its NonOverlapping twin are libc's memmove, so
  both are right when the ranges overlap. setAddrRange# is memset with
  the low 8 bits of c. The addresses are not checked. A negative n
  raises (GHC would crash): memmove takes a size_t, and Chez would
  pass -1 as a huge one.
  |#

  #| Note [Addr# atomics]

  See Note [Atomics] in (vhc runtime primops-bytearray): every
  read-modify-write op runs between disable-interrupts and
  enable-interrupts, the narrow cas ops too. Nothing in a window can
  raise: the args are canonical, and a bad address is undefined
  behaviour, as for every Addr# op. The address is the cell itself,
  aligned to the width. Every cas, exchange and fetch op gives the old
  value, zero-extended. A failed cas does not write. Add and sub wrap
  mod 2^64; nand stores ~(old & v) mod 2^64.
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
  (define prim:writeStablePtrOffAddr^ prim:writeAddrOffAddr^)

  ;;; index, unaligned (Note [Addr# access])

  (define prim:indexWord8OffAddrAsChar^ prim:indexCharOffAddr^)
  (define (prim:indexWord8OffAddrAsWideChar^ a i) (foreign-ref 'unsigned-32 a i))
  (define (prim:indexWord8OffAddrAsInt^ a i) (foreign-ref 'integer-64 a i))
  (define (prim:indexWord8OffAddrAsWord^ a i) (foreign-ref 'unsigned-64 a i))
  (define (prim:indexWord8OffAddrAsAddr^ a i) (foreign-ref 'uptr a i))
  (define (prim:indexWord8OffAddrAsFloat^ a i) (foreign-ref 'float a i))
  (define (prim:indexWord8OffAddrAsDouble^ a i) (foreign-ref 'double a i))
  (define prim:indexWord8OffAddrAsStablePtr^ prim:indexWord8OffAddrAsAddr^)
  (define (prim:indexWord8OffAddrAsInt16^ a i) (foreign-ref 'integer-16 a i))
  (define (prim:indexWord8OffAddrAsWord16^ a i) (foreign-ref 'unsigned-16 a i))
  (define (prim:indexWord8OffAddrAsInt32^ a i) (foreign-ref 'integer-32 a i))
  (define (prim:indexWord8OffAddrAsWord32^ a i) (foreign-ref 'unsigned-32 a i))
  (define (prim:indexWord8OffAddrAsInt64^ a i) (foreign-ref 'integer-64 a i))
  (define (prim:indexWord8OffAddrAsWord64^ a i) (foreign-ref 'unsigned-64 a i))

  ;;; read: the index ops, with State# erased

  (define prim:readWord8OffAddrAsChar^ prim:indexWord8OffAddrAsChar^)
  (define prim:readWord8OffAddrAsWideChar^ prim:indexWord8OffAddrAsWideChar^)
  (define prim:readWord8OffAddrAsInt^ prim:indexWord8OffAddrAsInt^)
  (define prim:readWord8OffAddrAsWord^ prim:indexWord8OffAddrAsWord^)
  (define prim:readWord8OffAddrAsAddr^ prim:indexWord8OffAddrAsAddr^)
  (define prim:readWord8OffAddrAsFloat^ prim:indexWord8OffAddrAsFloat^)
  (define prim:readWord8OffAddrAsDouble^ prim:indexWord8OffAddrAsDouble^)
  (define prim:readWord8OffAddrAsStablePtr^ prim:indexWord8OffAddrAsStablePtr^)
  (define prim:readWord8OffAddrAsInt16^ prim:indexWord8OffAddrAsInt16^)
  (define prim:readWord8OffAddrAsWord16^ prim:indexWord8OffAddrAsWord16^)
  (define prim:readWord8OffAddrAsInt32^ prim:indexWord8OffAddrAsInt32^)
  (define prim:readWord8OffAddrAsWord32^ prim:indexWord8OffAddrAsWord32^)
  (define prim:readWord8OffAddrAsInt64^ prim:indexWord8OffAddrAsInt64^)
  (define prim:readWord8OffAddrAsWord64^ prim:indexWord8OffAddrAsWord64^)

  ;;; write: Char and WideChar keep their low bits

  (define prim:writeWord8OffAddrAsChar^ prim:writeCharOffAddr^)
  (define (prim:writeWord8OffAddrAsWideChar^ a i v)
    (foreign-set! 'unsigned-32 a i (logand v #xFFFFFFFF)))
  (define (prim:writeWord8OffAddrAsInt^ a i v) (foreign-set! 'integer-64 a i v))
  (define (prim:writeWord8OffAddrAsWord^ a i v) (foreign-set! 'unsigned-64 a i v))
  (define (prim:writeWord8OffAddrAsAddr^ a i v) (foreign-set! 'uptr a i v))
  (define (prim:writeWord8OffAddrAsFloat^ a i v) (foreign-set! 'float a i v))
  (define (prim:writeWord8OffAddrAsDouble^ a i v) (foreign-set! 'double a i v))
  (define prim:writeWord8OffAddrAsStablePtr^ prim:writeWord8OffAddrAsAddr^)
  (define (prim:writeWord8OffAddrAsInt16^ a i v) (foreign-set! 'integer-16 a i v))
  (define (prim:writeWord8OffAddrAsWord16^ a i v) (foreign-set! 'unsigned-16 a i v))
  (define (prim:writeWord8OffAddrAsInt32^ a i v) (foreign-set! 'integer-32 a i v))
  (define (prim:writeWord8OffAddrAsWord32^ a i v) (foreign-set! 'unsigned-32 a i v))
  (define (prim:writeWord8OffAddrAsInt64^ a i v) (foreign-set! 'integer-64 a i v))
  (define (prim:writeWord8OffAddrAsWord64^ a i v) (foreign-set! 'unsigned-64 a i v))

  ;;; copy, set (Note [Addr# access])

  ;; The libc procedures, looked up at their first call (Note
  ;; [Foreign calls] in ffi.sls).
  (define c-memmove (foreign-call "memmove" '(addr addr word) 'void))
  (define c-memset (foreign-call "memset" '(addr int32 word) 'void))

  ;; Raises unless n is a size: a fixnum >= 0. who names the op.
  (define (check-size who n)
    (unless (and (fixnum? n) (fx>= n 0))
      (assertion-violation who "bad size" n)))

  (define (prim:copyAddrToAddr^ src dst n)
    (check-size 'prim:copyAddrToAddr^ n)
    (c-memmove dst src n))
  (define prim:copyAddrToAddrNonOverlapping^ prim:copyAddrToAddr^)

  (define (prim:setAddrRange^ a n c)
    (check-size 'prim:setAddrRange^ n)
    (c-memset a (logand c 255) n))

  ;;; atomic, cas, fetch (Note [Addr# atomics])

  ;; Sets the word at a to (f old) and gives old. Interrupts are off
  ;; from the read to the write.
  (define (fetch-op! a f)
    (disable-interrupts)
    (let ([old (foreign-ref 'unsigned-64 a 0)])
      (foreign-set! 'unsigned-64 a 0 (f old))
      (enable-interrupts)
      old))

  (define (prim:atomicReadWordAddr^ a) (foreign-ref 'unsigned-64 a 0))
  (define (prim:atomicWriteWordAddr^ a v) (foreign-set! 'unsigned-64 a 0 v))

  (define (prim:atomicExchangeWordAddr^ a v) (fetch-op! a (lambda (old) v)))
  (define prim:atomicExchangeAddrAddr^ prim:atomicExchangeWordAddr^)

  (define (prim:atomicCasWordAddr^ a old new)
    (disable-interrupts)
    (let ([cur (foreign-ref 'unsigned-64 a 0)])
      (when (= cur old) (foreign-set! 'unsigned-64 a 0 new))
      (enable-interrupts)
      cur))
  (define prim:atomicCasAddrAddr^ prim:atomicCasWordAddr^)
  (define prim:atomicCasWord64Addr^ prim:atomicCasWordAddr^)

  (define (prim:atomicCasWord8Addr^ a old new)
    (disable-interrupts)
    (let ([cur (foreign-ref 'unsigned-8 a 0)])
      (when (fx= cur old) (foreign-set! 'unsigned-8 a 0 new))
      (enable-interrupts)
      cur))

  (define (prim:atomicCasWord16Addr^ a old new)
    (disable-interrupts)
    (let ([cur (foreign-ref 'unsigned-16 a 0)])
      (when (fx= cur old) (foreign-set! 'unsigned-16 a 0 new))
      (enable-interrupts)
      cur))

  (define (prim:atomicCasWord32Addr^ a old new)
    (disable-interrupts)
    (let ([cur (foreign-ref 'unsigned-32 a 0)])
      (when (fx= cur old) (foreign-set! 'unsigned-32 a 0 new))
      (enable-interrupts)
      cur))

  (define (prim:fetchAddWordAddr^ a v)
    (fetch-op! a (lambda (old) (logand (+ old v) word-mask))))
  (define (prim:fetchSubWordAddr^ a v)
    (fetch-op! a (lambda (old) (logand (- old v) word-mask))))
  (define (prim:fetchAndWordAddr^ a v) (fetch-op! a (lambda (old) (logand old v))))
  (define (prim:fetchNandWordAddr^ a v)
    (fetch-op! a (lambda (old) (logxor (logand old v) word-mask))))
  (define (prim:fetchOrWordAddr^ a v) (fetch-op! a (lambda (old) (logor old v))))
  (define (prim:fetchXorWordAddr^ a v) (fetch-op! a (lambda (old) (logxor old v)))))
