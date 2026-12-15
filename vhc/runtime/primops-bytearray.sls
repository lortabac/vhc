;;; The ByteArray# and MutableByteArray# primops: allocation, size,
;;; contents, freeze/thaw, and index/read/write of each element type
;;; (spec §8.3, docs/runtime.md). One procedure per primop, named by
;;; Note [Primop names] in (vhc backend names): readCharArray# is
;;; prim:readCharArray^.
;;;
;;; A ByteArray# and a MutableByteArray# are both a bytevector. A
;;; pinned one is immobile (make-pinned-bytevector). Arguments are
;;; never checked, but the bytevector ops check the index at level 2:
;;; out of range raises a Chez error (GHC would corrupt memory). The
;;; cas and fetch ops check it at every level (Note [Atomics]).
;;;
;;; State# is erased (docs/runtime.md, The contract): newByteArray# n
;;; gives one value, the bytevector; a read gives one value; a write
;;; gives one unspecified value. A read is the index op (an alias).
;;;
;;; The bodies are small and use only Chez primitives and constants,
;;; so Chez inlines them (rt-primops.ss checks a hot set). Keep them
;;; so. The copy, compare, set, size, pinned, cas and fetch ops are the
;;; exception: they call libc or helpers and stay cold calls.
;;;
;;; Breaks of STYLE.md:
;;; - the procedures have no comment each, and the one-liners have no
;;;   blank line between them: the names are GHC's, and primops.txt
;;;   says what they do;
;;; - the names are not kebab-case and have `:` and `^` (Note [Primop
;;;   names] in (vhc backend names));
;;; - fx ops: fx* for the offsets and fxlogand in the Char write (a
;;;   bytevector index and a Char# are fixnums). These are hot. Also
;;;   fx= in the narrow cas ops, and fx>=, fx< and fxquotient in
;;;   check-elem (Note [Atomics]);
;;; - top-level mutable variables: the cached libc procedures (Note
;;;   [Bulk ops]). M12 needs a lock on them.
;;;
;;; The source is the same in both variants: it uses only the pinned
;;; procedures of prims, whose interface is the same in both.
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
    prim:writeStablePtrArray^
    ;; index, unaligned
    prim:indexWord8ArrayAsChar^ prim:indexWord8ArrayAsWideChar^
    prim:indexWord8ArrayAsInt^ prim:indexWord8ArrayAsWord^
    prim:indexWord8ArrayAsAddr^ prim:indexWord8ArrayAsFloat^
    prim:indexWord8ArrayAsDouble^ prim:indexWord8ArrayAsStablePtr^
    prim:indexWord8ArrayAsInt16^ prim:indexWord8ArrayAsWord16^
    prim:indexWord8ArrayAsInt32^ prim:indexWord8ArrayAsWord32^
    prim:indexWord8ArrayAsInt64^ prim:indexWord8ArrayAsWord64^
    ;; read, unaligned
    prim:readWord8ArrayAsChar^ prim:readWord8ArrayAsWideChar^
    prim:readWord8ArrayAsInt^ prim:readWord8ArrayAsWord^
    prim:readWord8ArrayAsAddr^ prim:readWord8ArrayAsFloat^
    prim:readWord8ArrayAsDouble^ prim:readWord8ArrayAsStablePtr^
    prim:readWord8ArrayAsInt16^ prim:readWord8ArrayAsWord16^
    prim:readWord8ArrayAsInt32^ prim:readWord8ArrayAsWord32^
    prim:readWord8ArrayAsInt64^ prim:readWord8ArrayAsWord64^
    ;; write, unaligned
    prim:writeWord8ArrayAsChar^ prim:writeWord8ArrayAsWideChar^
    prim:writeWord8ArrayAsInt^ prim:writeWord8ArrayAsWord^
    prim:writeWord8ArrayAsAddr^ prim:writeWord8ArrayAsFloat^
    prim:writeWord8ArrayAsDouble^ prim:writeWord8ArrayAsStablePtr^
    prim:writeWord8ArrayAsInt16^ prim:writeWord8ArrayAsWord16^
    prim:writeWord8ArrayAsInt32^ prim:writeWord8ArrayAsWord32^
    prim:writeWord8ArrayAsInt64^ prim:writeWord8ArrayAsWord64^
    ;; copy, compare, set
    prim:copyByteArray^ prim:copyMutableByteArray^
    prim:copyMutableByteArrayNonOverlapping^
    prim:copyByteArrayToAddr^ prim:copyMutableByteArrayToAddr^
    prim:copyAddrToByteArray^
    prim:compareByteArrays^ prim:setByteArray^
    ;; size changes
    prim:shrinkMutableByteArray^ prim:resizeMutableByteArray^
    ;; pinned
    prim:newAlignedPinnedByteArray^
    prim:isByteArrayPinned^ prim:isMutableByteArrayPinned^
    prim:isByteArrayWeaklyPinned^ prim:isMutableByteArrayWeaklyPinned^
    ;; atomic, cas, fetch
    prim:atomicReadIntArray^ prim:atomicWriteIntArray^
    prim:casIntArray^ prim:casInt8Array^ prim:casInt16Array^
    prim:casInt32Array^ prim:casInt64Array^
    prim:fetchAddIntArray^ prim:fetchSubIntArray^ prim:fetchAndIntArray^
    prim:fetchNandIntArray^ prim:fetchOrIntArray^ prim:fetchXorIntArray^)
  (import (chezscheme)
          (vhc runtime prims)
          (only (vhc runtime ffi) foreign-procedure-for))

  #| Note [ByteArray# access]

  index<T>Array# b i reads the element i of type T: the byte offset
  is i times the size of T, as for Addr# (Note [Addr# access] in
  primops-addr.sls). So an element access is always aligned. Sizes 2, 4 and 8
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

  #| Note [Unaligned access]

  indexWord8ArrayAs<T># b i reads a T at the byte offset i: no
  scaling, no alignment rule, native byte order. The native-ref ops
  of Note [ByteArray# access] raise on a misaligned index, so these
  use the ops that take an endianness. Chez folds (native-endianness)
  into a constant and compiles them inline. The index is checked at
  level 2: [i, i + size) must be inside the array. Char is the Char
  op (size 1), StablePtr is the Addr one. A read is the index op.
  |#

  #| Note [Interrupt windows]

  Chez collects, and runs timer handlers, only from an interrupt
  check. A window is a stretch of code between disable-interrupts and
  enable-interrupts. This is the one rule for all of them (Addr#
  atomics, the delay# and waits in sched and header-ref in prims
  follow it):
  - A single Chez CAS (box-cas!, vector-cas!) is one operation and
    needs no window.
  - A read followed by a write, or taking the address of an unpinned
    object and using it, needs a window: the address is good only
    until the next collection, and a handler can run between the read
    and the write. Use disable-interrupts and enable-interrupts, never
    with-interrupts-disabled (that is a dynamic-wind).
  - Nothing in a window may raise, or interrupts would stay off for
    good. So every check runs before it: ranges, addresses, elements.
    Every lazy lookup too: the first call of a foreign-call procedure
    evals (Note [Foreign calls] in ffi.sls), so it is called once
    before the window.
  - The args are assumed canonical (a Word# in range, ...): the
    arithmetic in the window cannot raise.
  |#

  #| Note [Bulk ops]

  The copies between two arrays are bytevector-copy!. The copies that
  touch foreign memory, setByteArray# and compareByteArrays# call
  libc's memmove, memset and memcmp on the array's address. These are
  much faster than a foreign-ref loop, and correct when the ranges
  overlap: the NonOverlapping copies too.

  The address of an unpinned array is good only until the next
  collection: interrupts are off from the address to the end of the C
  call (Note [Interrupt windows]). The checks run before it: the
  ranges, the address, the byte to set. So does the fetch of the libc
  procedure.

  The range rule is GHC's (-fcheck-prim-bounds): when n is not 0,
  0 <= off, 0 <= n and off + n <= size. With n = 0 nothing is checked
  and nothing happens. check-range runs at every build level;
  bytevector-copy! checks its own at level 2.

  compareByteArrays# gives -1, 0 or 1: GHC gives memcmp's own int,
  but only its sign is promised. Bytes compare unsigned.
  |#

  #| Note [Size changes]

  shrinkMutableByteArray# is bytevector-shrink! from prims: in place,
  so the array keeps its address and its pinned answer. Length 0 works
  too (base's bignum code needs it).

  resizeMutableByteArray# shrinks in place when n <= size. Growing
  always makes a new unpinned array and copies the old bytes; the rest
  is garbage, as in GHC. GHC may grow in place within the slack of the
  last word: we never do. GHC's docs say the array may move.
  |#

  #| Note [Pinned]

  A pinned array is one from newPinnedByteArray# or
  newAlignedPinnedByteArray#: pinned-bytevector? in prims. The weakly
  pinned ops give the same answer. GHC's weakly pinned ops also say 1
  for a large array (which GHC never moves; its plain pinned ops say
  0 there since #22255). We say 0, since nothing promises Chez won't
  move it. So callers copy: the safe side.

  Immobile data in Chez is 8-byte aligned, never 16. So
  newAlignedPinnedByteArray# takes any alignment up to 8 (an 8-aligned
  address meets them all, even 0 or a non power of two) and raises a
  Chez error above 8. base's own Storable instances never ask for more
  than 8. newPinnedByteArray# is 8-aligned too, where GHC gives 16.
  |#

  #| Note [Atomics]

  There is one capability and nothing preempts a running procedure
  (D58), so a read followed by a write is atomic, with one catch: a
  timer interrupt. Chez checks for events at a call, and at optimize
  level 2 more things are calls than it seems. The 16 and 32-bit
  bytevector refs and foreign-ref/foreign-set! are library calls, and
  the event check of even an inlined body can come after its first
  read. So every read-modify-write op runs in a window (Note
  [Interrupt windows]): the cas ops (all widths) and the fetch ops,
  here and on Addr#.

  check-elem runs before the window, at every build level (GHC checks
  only with -fcheck-prim-bounds). The race test in rt-primops-mem.ss
  writes the cell from a timer interrupt and shows that no update is
  lost.

  The index counts elements. Every cas and fetch op gives the old
  value. A failed cas does not write. Add and sub wrap to 64 bits;
  nand stores ~(old & v). The narrow cas ops give the old element,
  sign-extended. There is no memory ordering: M12 adds real atomics.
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
  (define prim:writeStablePtrArray^ prim:writeAddrArray^)

  ;;; index, unaligned (Note [Unaligned access])

  (define prim:indexWord8ArrayAsChar^ prim:indexCharArray^)
  (define (prim:indexWord8ArrayAsWideChar^ b i)
    (bytevector-u32-ref b i (native-endianness)))
  (define (prim:indexWord8ArrayAsInt^ b i) (bytevector-s64-ref b i (native-endianness)))
  (define (prim:indexWord8ArrayAsWord^ b i) (bytevector-u64-ref b i (native-endianness)))
  (define (prim:indexWord8ArrayAsAddr^ b i) (bytevector-u64-ref b i (native-endianness)))
  (define (prim:indexWord8ArrayAsFloat^ b i)
    (bytevector-ieee-single-ref b i (native-endianness)))
  (define (prim:indexWord8ArrayAsDouble^ b i)
    (bytevector-ieee-double-ref b i (native-endianness)))
  (define prim:indexWord8ArrayAsStablePtr^ prim:indexWord8ArrayAsAddr^)
  (define (prim:indexWord8ArrayAsInt16^ b i) (bytevector-s16-ref b i (native-endianness)))
  (define (prim:indexWord8ArrayAsWord16^ b i)
    (bytevector-u16-ref b i (native-endianness)))
  (define (prim:indexWord8ArrayAsInt32^ b i) (bytevector-s32-ref b i (native-endianness)))
  (define (prim:indexWord8ArrayAsWord32^ b i)
    (bytevector-u32-ref b i (native-endianness)))
  (define (prim:indexWord8ArrayAsInt64^ b i) (bytevector-s64-ref b i (native-endianness)))
  (define (prim:indexWord8ArrayAsWord64^ b i)
    (bytevector-u64-ref b i (native-endianness)))

  ;;; read: the index ops, with State# erased

  (define prim:readWord8ArrayAsChar^ prim:indexWord8ArrayAsChar^)
  (define prim:readWord8ArrayAsWideChar^ prim:indexWord8ArrayAsWideChar^)
  (define prim:readWord8ArrayAsInt^ prim:indexWord8ArrayAsInt^)
  (define prim:readWord8ArrayAsWord^ prim:indexWord8ArrayAsWord^)
  (define prim:readWord8ArrayAsAddr^ prim:indexWord8ArrayAsAddr^)
  (define prim:readWord8ArrayAsFloat^ prim:indexWord8ArrayAsFloat^)
  (define prim:readWord8ArrayAsDouble^ prim:indexWord8ArrayAsDouble^)
  (define prim:readWord8ArrayAsStablePtr^ prim:indexWord8ArrayAsStablePtr^)
  (define prim:readWord8ArrayAsInt16^ prim:indexWord8ArrayAsInt16^)
  (define prim:readWord8ArrayAsWord16^ prim:indexWord8ArrayAsWord16^)
  (define prim:readWord8ArrayAsInt32^ prim:indexWord8ArrayAsInt32^)
  (define prim:readWord8ArrayAsWord32^ prim:indexWord8ArrayAsWord32^)
  (define prim:readWord8ArrayAsInt64^ prim:indexWord8ArrayAsInt64^)
  (define prim:readWord8ArrayAsWord64^ prim:indexWord8ArrayAsWord64^)

  ;;; write: Char and WideChar keep their low bits

  (define prim:writeWord8ArrayAsChar^ prim:writeCharArray^)
  (define (prim:writeWord8ArrayAsWideChar^ b i v)
    (bytevector-u32-set! b i (logand v #xFFFFFFFF) (native-endianness)))
  (define (prim:writeWord8ArrayAsInt^ b i v)
    (bytevector-s64-set! b i v (native-endianness)))
  (define (prim:writeWord8ArrayAsWord^ b i v)
    (bytevector-u64-set! b i v (native-endianness)))
  (define (prim:writeWord8ArrayAsAddr^ b i v)
    (bytevector-u64-set! b i v (native-endianness)))
  (define (prim:writeWord8ArrayAsFloat^ b i v)
    (bytevector-ieee-single-set! b i v (native-endianness)))
  (define (prim:writeWord8ArrayAsDouble^ b i v)
    (bytevector-ieee-double-set! b i v (native-endianness)))
  (define prim:writeWord8ArrayAsStablePtr^ prim:writeWord8ArrayAsAddr^)
  (define (prim:writeWord8ArrayAsInt16^ b i v)
    (bytevector-s16-set! b i v (native-endianness)))
  (define (prim:writeWord8ArrayAsWord16^ b i v)
    (bytevector-u16-set! b i v (native-endianness)))
  (define (prim:writeWord8ArrayAsInt32^ b i v)
    (bytevector-s32-set! b i v (native-endianness)))
  (define (prim:writeWord8ArrayAsWord32^ b i v)
    (bytevector-u32-set! b i v (native-endianness)))
  (define (prim:writeWord8ArrayAsInt64^ b i v)
    (bytevector-s64-set! b i v (native-endianness)))
  (define (prim:writeWord8ArrayAsWord64^ b i v)
    (bytevector-u64-set! b i v (native-endianness)))

  ;;; copy, compare, set (Note [Bulk ops])

  ;; Raises unless [off, off + n) is inside b. who names the op.
  (define (check-range who b off n)
    (unless (and (fixnum? off) (fixnum? n) (fx>= off 0) (fx>= n 0)
                 (fx<= off (fx- (bytevector-length b) n)))
      (assertion-violation who "range out of bounds" off n (bytevector-length b))))

  (define two64 18446744073709551616)      ; 2^64
  (define two63 9223372036854775808)       ; 2^63
  (define word-mask 18446744073709551615)  ; 2^64 - 1

  ;; Raises unless a is an Addr#: an exact integer in [0, 2^64).
  (define (check-addr who a)
    (unless (or (and (fixnum? a) (fx>= a 0))
                (and (bignum? a) (positive? a) (< a two64)))
      (assertion-violation who "not an address" a)))

  ;; The libc procedures, found at their first use.
  (define c-memmove #f)
  (define c-memset #f)
  (define c-memcmp #f)

  (define (memmove-proc)
    (or c-memmove
        (let ([p (foreign-procedure-for "memmove" '(addr addr word) 'void)])
          (set! c-memmove p)
          p)))

  (define (memset-proc)
    (or c-memset
        (let ([p (foreign-procedure-for "memset" '(addr int32 word) 'void)])
          (set! c-memset p)
          p)))

  (define (memcmp-proc)
    (or c-memcmp
        (let ([p (foreign-procedure-for "memcmp" '(addr addr word) 'int32)])
          (set! c-memcmp p)
          p)))

  (define (prim:copyByteArray^ src src-off dst dst-off n)
    (unless (= n 0) (bytevector-copy! src src-off dst dst-off n)))
  (define prim:copyMutableByteArray^ prim:copyByteArray^)
  (define prim:copyMutableByteArrayNonOverlapping^ prim:copyByteArray^)

  (define (prim:copyByteArrayToAddr^ b off a n)
    (unless (= n 0)
      (check-range 'prim:copyByteArrayToAddr^ b off n)
      (check-addr 'prim:copyByteArrayToAddr^ a)
      (let ([move (memmove-proc)])
        (disable-interrupts)
        (move a (+ (object->reference-address b) off) n)
        (enable-interrupts))))
  (define prim:copyMutableByteArrayToAddr^ prim:copyByteArrayToAddr^)

  (define (prim:copyAddrToByteArray^ a b off n)
    (unless (= n 0)
      (check-range 'prim:copyAddrToByteArray^ b off n)
      (check-addr 'prim:copyAddrToByteArray^ a)
      (let ([move (memmove-proc)])
        (disable-interrupts)
        (move (+ (object->reference-address b) off) a n)
        (enable-interrupts))))

  (define (prim:compareByteArrays^ a ao b bo n)
    (if (= n 0)
        0
        (begin
          (check-range 'prim:compareByteArrays^ a ao n)
          (check-range 'prim:compareByteArrays^ b bo n)
          (let ([cmp (memcmp-proc)])
            (disable-interrupts)
            (let ([r (cmp (+ (object->reference-address a) ao)
                          (+ (object->reference-address b) bo)
                          n)])
              (enable-interrupts)
              (cond [(< r 0) -1] [(> r 0) 1] [else 0]))))))

  (define (prim:setByteArray^ b off n c)
    (unless (= n 0)
      (check-range 'prim:setByteArray^ b off n)
      (let ([fill (memset-proc)] [byte (logand c 255)])
        (disable-interrupts)
        (fill (+ (object->reference-address b) off) byte n)
        (enable-interrupts))))

  ;;; size changes (Note [Size changes])

  (define (prim:shrinkMutableByteArray^ b n) (bytevector-shrink! b n))

  (define (prim:resizeMutableByteArray^ b n)
    (let ([size (bytevector-length b)])
      (if (<= n size)
          (begin (bytevector-shrink! b n) b)
          (let ([new (make-bytevector n)])
            (bytevector-copy! b 0 new 0 size)
            new))))

  ;;; pinned (Note [Pinned])

  (define (prim:newAlignedPinnedByteArray^ n al)
    (if (> al 8)
        (assertion-violation 'prim:newAlignedPinnedByteArray^
                             "alignment above 8 not supported" al)
        (make-pinned-bytevector n)))
  (define (prim:isByteArrayPinned^ b) (if (pinned-bytevector? b) 1 0))
  (define prim:isMutableByteArrayPinned^ prim:isByteArrayPinned^)
  (define prim:isByteArrayWeaklyPinned^ prim:isByteArrayPinned^)
  (define prim:isMutableByteArrayWeaklyPinned^ prim:isByteArrayPinned^)

  ;;; atomic, cas, fetch (Note [Atomics])

  ;; Raises unless element k, of size bytes, is inside b.
  (define (check-elem who b k size)
    (unless (and (fixnum? k) (fx>= k 0)
                 (fx< k (fxquotient (bytevector-length b) size)))
      (assertion-violation who "index out of bounds" k (bytevector-length b))))

  ;; An exact integer as an Int#.
  (define (wrap-int r)
    (if (fixnum? r) r (- (logand (+ r two63) word-mask) two63)))

  ;; Sets Int element k to (f old) and gives old. Interrupts are off
  ;; from the read to the write.
  (define (fetch-op! who b k f)
    (check-elem who b k 8)
    (let ([off (fx* k 8)])
      (disable-interrupts)
      (let ([old (bytevector-s64-native-ref b off)])
        (bytevector-s64-native-set! b off (f old))
        (enable-interrupts)
        old)))

  (define prim:atomicReadIntArray^ prim:readIntArray^)
  (define prim:atomicWriteIntArray^ prim:writeIntArray^)

  (define (prim:casIntArray^ b k old new)
    (check-elem 'prim:casIntArray^ b k 8)
    (let ([off (fx* k 8)])
      (disable-interrupts)
      (let ([cur (bytevector-s64-native-ref b off)])
        (when (= cur old) (bytevector-s64-native-set! b off new))
        (enable-interrupts)
        cur)))
  (define prim:casInt64Array^ prim:casIntArray^)

  (define (prim:casInt8Array^ b k old new)
    (check-elem 'prim:casInt8Array^ b k 1)
    (disable-interrupts)
    (let ([cur (bytevector-s8-ref b k)])
      (when (fx= cur old) (bytevector-s8-set! b k new))
      (enable-interrupts)
      cur))

  (define (prim:casInt16Array^ b k old new)
    (check-elem 'prim:casInt16Array^ b k 2)
    (let ([off (fx* k 2)])
      (disable-interrupts)
      (let ([cur (bytevector-s16-native-ref b off)])
        (when (fx= cur old) (bytevector-s16-native-set! b off new))
        (enable-interrupts)
        cur)))

  (define (prim:casInt32Array^ b k old new)
    (check-elem 'prim:casInt32Array^ b k 4)
    (let ([off (fx* k 4)])
      (disable-interrupts)
      (let ([cur (bytevector-s32-native-ref b off)])
        (when (fx= cur old) (bytevector-s32-native-set! b off new))
        (enable-interrupts)
        cur)))

  (define (prim:fetchAddIntArray^ b k v)
    (fetch-op! 'prim:fetchAddIntArray^ b k (lambda (old) (wrap-int (+ old v)))))
  (define (prim:fetchSubIntArray^ b k v)
    (fetch-op! 'prim:fetchSubIntArray^ b k (lambda (old) (wrap-int (- old v)))))
  (define (prim:fetchAndIntArray^ b k v)
    (fetch-op! 'prim:fetchAndIntArray^ b k (lambda (old) (logand old v))))
  (define (prim:fetchNandIntArray^ b k v)
    (fetch-op! 'prim:fetchNandIntArray^ b k (lambda (old) (lognot (logand old v)))))
  (define (prim:fetchOrIntArray^ b k v)
    (fetch-op! 'prim:fetchOrIntArray^ b k (lambda (old) (logor old v))))
  (define (prim:fetchXorIntArray^ b k v)
    (fetch-op! 'prim:fetchXorIntArray^ b k (lambda (old) (logxor old v)))))
