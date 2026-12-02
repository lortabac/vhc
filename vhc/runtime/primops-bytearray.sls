;;; The ByteArray# and MutableByteArray# primops: allocation, size,
;;; contents, freeze/thaw, and index/read/write of each element type
;;; (spec §8.3, docs/runtime.md). One procedure per primop, named by
;;; Note [Primop names] in (vhc backend names): readCharArray# is
;;; prim:readCharArray^.
;;;
;;; A ByteArray# and a MutableByteArray# are both a bytevector. A
;;; pinned one is immobile (make-pinned-bytevector). Arguments are
;;; never checked, but the bytevector ops check the index at level 2:
;;; out of range raises a Chez error (GHC would corrupt memory).
;;;
;;; State# is erased (docs/runtime.md, The contract): newByteArray# n
;;; gives one value, the bytevector; a read gives one value; a write
;;; gives one unspecified value. A read is the index op (an alias).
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
;;;   bytevector index and a Char# are fixnums). These are hot.
;;;
;;; The source is the same in both variants: it uses only the pinned
;;; procedures of prims, which are the same in both.
(library (vhc runtime primops-bytearray)
  (export
    ;; Arrays
    prim:newByteArray^ prim:newPinnedByteArray^
    prim:byteArrayContents^ prim:mutableByteArrayContents^
    prim:unsafeFreezeByteArray^ prim:unsafeThawByteArray^
    prim:sizeofByteArray^ prim:sizeofMutableByteArray^ prim:getSizeofMutableByteArray^
    ;; index
    prim:indexCharArray^ prim:indexWideCharArray^ prim:indexIntArray^
    prim:indexWordArray^ prim:indexAddrArray^ prim:indexFloatArray^
    prim:indexDoubleArray^ prim:indexInt8Array^ prim:indexWord8Array^
    prim:indexInt16Array^ prim:indexWord16Array^ prim:indexInt32Array^
    prim:indexWord32Array^ prim:indexInt64Array^ prim:indexWord64Array^
    prim:indexStablePtrArray^
    ;; read
    prim:readCharArray^ prim:readWideCharArray^ prim:readIntArray^
    prim:readWordArray^ prim:readAddrArray^ prim:readFloatArray^
    prim:readDoubleArray^ prim:readInt8Array^ prim:readWord8Array^
    prim:readInt16Array^ prim:readWord16Array^ prim:readInt32Array^
    prim:readWord32Array^ prim:readInt64Array^ prim:readWord64Array^
    prim:readStablePtrArray^
    ;; write
    prim:writeCharArray^ prim:writeWideCharArray^ prim:writeIntArray^
    prim:writeWordArray^ prim:writeAddrArray^ prim:writeFloatArray^
    prim:writeDoubleArray^ prim:writeInt8Array^ prim:writeWord8Array^
    prim:writeInt16Array^ prim:writeWord16Array^ prim:writeInt32Array^
    prim:writeWord32Array^ prim:writeInt64Array^ prim:writeWord64Array^
    prim:writeStablePtrArray^)
  (import (chezscheme)
          (vhc runtime prims))

  #| Note [ByteArray# access]

  index<T>Array# b i reads the element i of type T: the byte offset
  is i times the size of T, as for Addr# (Note [Addr# access] in
  primops-addr.sls). So an access is always aligned. Sizes 2, 4 and 8
  use the native-endian bytevector ops; Float and Double the
  ieee-single/double native ones. Char and WideChar are read
  zero-extended, and a write keeps their low 8 or 32 bits. The
  StablePtr ops are the Addr ones: a StablePtr# has the addr rep.

  newByteArray# leaves the contents unset, as GHC does: Chez gives
  garbage. unsafeFreeze and unsafeThaw are the identity.
  byteArrayContents# is the address of the data: valid while the
  array lives if it is pinned, until the next collection if not (as
  in GHC).
  |#

  ;;; Arrays (Note [ByteArray# access])

  (define (prim:newByteArray^ n) (make-bytevector n))
  (define (prim:newPinnedByteArray^ n) (make-pinned-bytevector n))
  (define (prim:byteArrayContents^ b) (pinned-bytevector-address b))
  (define (prim:mutableByteArrayContents^ b) (pinned-bytevector-address b))
  (define (prim:unsafeFreezeByteArray^ b) b)
  (define (prim:unsafeThawByteArray^ b) b)
  (define (prim:sizeofByteArray^ b) (bytevector-length b))
  (define prim:sizeofMutableByteArray^ prim:sizeofByteArray^)
  (define prim:getSizeofMutableByteArray^ prim:sizeofByteArray^)

  ;;; index

  (define (prim:indexCharArray^ b i) (bytevector-u8-ref b i))
  (define (prim:indexWideCharArray^ b i) (bytevector-u32-native-ref b (fx* i 4)))
  (define (prim:indexIntArray^ b i) (bytevector-s64-native-ref b (fx* i 8)))
  (define (prim:indexWordArray^ b i) (bytevector-u64-native-ref b (fx* i 8)))
  (define (prim:indexAddrArray^ b i) (bytevector-u64-native-ref b (fx* i 8)))
  (define (prim:indexFloatArray^ b i) (bytevector-ieee-single-native-ref b (fx* i 4)))
  (define (prim:indexDoubleArray^ b i) (bytevector-ieee-double-native-ref b (fx* i 8)))
  (define (prim:indexInt8Array^ b i) (bytevector-s8-ref b i))
  (define (prim:indexWord8Array^ b i) (bytevector-u8-ref b i))
  (define (prim:indexInt16Array^ b i) (bytevector-s16-native-ref b (fx* i 2)))
  (define (prim:indexWord16Array^ b i) (bytevector-u16-native-ref b (fx* i 2)))
  (define (prim:indexInt32Array^ b i) (bytevector-s32-native-ref b (fx* i 4)))
  (define (prim:indexWord32Array^ b i) (bytevector-u32-native-ref b (fx* i 4)))
  (define (prim:indexInt64Array^ b i) (bytevector-s64-native-ref b (fx* i 8)))
  (define (prim:indexWord64Array^ b i) (bytevector-u64-native-ref b (fx* i 8)))

  ;;; read: the index ops, with State# erased

  (define prim:readCharArray^ prim:indexCharArray^)
  (define prim:readWideCharArray^ prim:indexWideCharArray^)
  (define prim:readIntArray^ prim:indexIntArray^)
  (define prim:readWordArray^ prim:indexWordArray^)
  (define prim:readAddrArray^ prim:indexAddrArray^)
  (define prim:readFloatArray^ prim:indexFloatArray^)
  (define prim:readDoubleArray^ prim:indexDoubleArray^)
  (define prim:readInt8Array^ prim:indexInt8Array^)
  (define prim:readWord8Array^ prim:indexWord8Array^)
  (define prim:readInt16Array^ prim:indexInt16Array^)
  (define prim:readWord16Array^ prim:indexWord16Array^)
  (define prim:readInt32Array^ prim:indexInt32Array^)
  (define prim:readWord32Array^ prim:indexWord32Array^)
  (define prim:readInt64Array^ prim:indexInt64Array^)
  (define prim:readWord64Array^ prim:indexWord64Array^)
  (define prim:indexStablePtrArray^ prim:indexAddrArray^)
  (define prim:readStablePtrArray^ prim:indexAddrArray^)

  ;;; write: Char and WideChar keep their low bits

  (define (prim:writeCharArray^ b i c) (bytevector-u8-set! b i (fxlogand c 255)))
  (define (prim:writeWideCharArray^ b i c)
    (bytevector-u32-native-set! b (fx* i 4) (logand c #xFFFFFFFF)))
  (define (prim:writeIntArray^ b i v) (bytevector-s64-native-set! b (fx* i 8) v))
  (define (prim:writeWordArray^ b i v) (bytevector-u64-native-set! b (fx* i 8) v))
  (define (prim:writeAddrArray^ b i v) (bytevector-u64-native-set! b (fx* i 8) v))
  (define (prim:writeFloatArray^ b i v)
    (bytevector-ieee-single-native-set! b (fx* i 4) v))
  (define (prim:writeDoubleArray^ b i v)
    (bytevector-ieee-double-native-set! b (fx* i 8) v))
  (define (prim:writeInt8Array^ b i v) (bytevector-s8-set! b i v))
  (define (prim:writeWord8Array^ b i v) (bytevector-u8-set! b i v))
  (define (prim:writeInt16Array^ b i v) (bytevector-s16-native-set! b (fx* i 2) v))
  (define (prim:writeWord16Array^ b i v) (bytevector-u16-native-set! b (fx* i 2) v))
  (define (prim:writeInt32Array^ b i v) (bytevector-s32-native-set! b (fx* i 4) v))
  (define (prim:writeWord32Array^ b i v) (bytevector-u32-native-set! b (fx* i 4) v))
  (define (prim:writeInt64Array^ b i v) (bytevector-s64-native-set! b (fx* i 8) v))
  (define (prim:writeWord64Array^ b i v) (bytevector-u64-native-set! b (fx* i 8) v))
  (define prim:writeStablePtrArray^ prim:writeAddrArray^))
