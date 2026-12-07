;;; The Array# and SmallArray# primops (spec §8.3, docs/runtime.md):
;;; new, read, write, index, size, freeze, thaw, copy, clone and cas.
;;; One procedure per primop, named by Note [Primop names] in (vhc
;;; backend names): readArray# is prim:readArray^.
;;;
;;; An Array#, a MutableArray# and the two Small types are all a
;;; Chez vector, so each Small op is an alias of the Array one. The
;;; elements are stored as they are: never forced, unlifted ones too.
;;;
;;; State# is erased (docs/runtime.md, The contract): newArray# n x
;;; gives one value, the vector; a read gives one value; a write gives
;;; one unspecified value; casArray# gives two.
;;;
;;; The small bodies (read, write, index, size, cas) use only Chez
;;; primitives, so Chez inlines them. Keep them so. Freeze, thaw and
;;; clone call the slice helper.
;;;
;;; shrinkSmallMutableArray# is not here: Chez cannot shorten a
;;; vector, and base never calls it.
;;;
;;; Breaks of STYLE.md:
;;; - the procedures have no comment each, and the aliases have no
;;;   blank line between them: the names are GHC's, and primops.txt
;;;   says what they do;
;;; - the names are not kebab-case and have `:` and `^` (Note [Primop
;;;   names] in (vhc backend names)).
;;;
;;; The source is the same in both variants.
(library (vhc runtime primops-array)
  (export
    ;; Array#
    prim:newArray^ prim:readArray^ prim:writeArray^ prim:sizeofArray^
    prim:sizeofMutableArray^ prim:indexArray^ prim:unsafeFreezeArray^
    prim:unsafeThawArray^ prim:copyArray^ prim:copyMutableArray^
    prim:cloneArray^ prim:cloneMutableArray^ prim:freezeArray^
    prim:thawArray^ prim:casArray^
    ;; SmallArray#
    prim:newSmallArray^ prim:readSmallArray^ prim:writeSmallArray^
    prim:sizeofSmallArray^ prim:sizeofSmallMutableArray^
    prim:getSizeofSmallMutableArray^ prim:indexSmallArray^
    prim:unsafeFreezeSmallArray^ prim:unsafeThawSmallArray^
    prim:copySmallArray^ prim:copySmallMutableArray^ prim:cloneSmallArray^
    prim:cloneSmallMutableArray^ prim:freezeSmallArray^ prim:thawSmallArray^
    prim:casSmallArray^)
  (import (chezscheme))

  #| Note [Array access]

  Elements are never forced. Index gives one value: the (# a #) rule.
  The bounds are checked at level 2: read, write, index, cas and a
  copy with n > 0 raise a Chez error. GHC checks nothing, except with
  -fcheck-prim-bounds.

  unsafeFreeze and unsafeThaw are the identity. Freeze, thaw and the
  clones copy a slice: vector-copy takes a start and a COUNT (not an
  end, as R7RS does). With a count of 0 nothing is checked, as in
  GHC.

  Copy is vector-copy!, right on overlap in both directions. With a
  count of 0 it still checks the offsets, so n = 0 is skipped.

  Chez shares the empty vector #(). So a fresh empty array is not
  fresh: two of them are eq?. GHC's are distinct. Pointer equality
  can tell (reallyUnsafePtrEquality#, sameMutableArray#, so == on two
  empty STArrays is True), and so can stable names (one name for
  both). A weak key on one may never fire: #() is a static object.
  Nothing can write into one.
  |#

  (define (prim:newArray^ n x) (make-vector n x))

  (define (prim:readArray^ v i) (vector-ref v i))

  (define (prim:writeArray^ v i x) (vector-set! v i x))

  (define (prim:sizeofArray^ v) (vector-length v))

  (define (prim:indexArray^ v i) (vector-ref v i))

  (define (prim:unsafeFreezeArray^ v) v)

  ;; A slice of v: n elements from off. No check when n = 0.
  (define (slice v off n)
    (if (= n 0) (vector) (vector-copy v off n)))

  (define (prim:copyArray^ src src-off dst dst-off n)
    (unless (= n 0) (vector-copy! src src-off dst dst-off n)))

  (define (prim:cloneArray^ v off n) (slice v off n))

  (define (prim:freezeArray^ v off n) (slice v off n))

  #| Note [Array cas]

  GHC: (# 0#, new #) on success, (# 1#, current #) on failure. The
  test is eq?, so equal fixnums succeed, and equal bignums that are
  distinct objects fail. A failure while the slot still holds old is
  spurious: retry.

  vector-cas! is one operation, so no interrupt window is needed (see
  Note [Atomics] in (vhc runtime primops-bytearray)): the retry only
  reads, and calls vector-cas! again.
  |#

  (define (prim:casArray^ v i old new)
    (let loop ()
      (if (vector-cas! v i old new)
          (values 0 new)
          (let ([cur (vector-ref v i)])
            (if (eq? cur old) (loop) (values 1 cur))))))

  ;;; The aliases

  (define prim:sizeofMutableArray^ prim:sizeofArray^)
  (define prim:unsafeThawArray^ prim:unsafeFreezeArray^)
  (define prim:copyMutableArray^ prim:copyArray^)
  (define prim:cloneMutableArray^ prim:cloneArray^)
  (define prim:thawArray^ prim:freezeArray^)

  (define prim:newSmallArray^ prim:newArray^)
  (define prim:readSmallArray^ prim:readArray^)
  (define prim:writeSmallArray^ prim:writeArray^)
  (define prim:sizeofSmallArray^ prim:sizeofArray^)
  (define prim:sizeofSmallMutableArray^ prim:sizeofArray^)
  (define prim:getSizeofSmallMutableArray^ prim:sizeofArray^)
  (define prim:indexSmallArray^ prim:indexArray^)
  (define prim:unsafeFreezeSmallArray^ prim:unsafeFreezeArray^)
  (define prim:unsafeThawSmallArray^ prim:unsafeFreezeArray^)
  (define prim:copySmallArray^ prim:copyArray^)
  (define prim:copySmallMutableArray^ prim:copyArray^)
  (define prim:cloneSmallArray^ prim:cloneArray^)
  (define prim:cloneSmallMutableArray^ prim:cloneArray^)
  (define prim:freezeSmallArray^ prim:freezeArray^)
  (define prim:thawSmallArray^ prim:freezeArray^)
  (define prim:casSmallArray^ prim:casArray^))
