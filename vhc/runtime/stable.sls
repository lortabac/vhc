;;; StablePtr# and StableName# primops, and the RTS entry
;;; hs_free_stable_ptr (spec §8.3, docs/runtime.md). One procedure per
;;; primop, named by Note [Primop names] in (vhc backend names):
;;; makeStablePtr# is prim:makeStablePtr^.
;;;
;;; A StablePtr# is a fixnum index into a table, from 1 (0 is NULL).
;;; A StableName# is a record with a number. See Note [Stable pointers]
;;; and Note [Stable names].
;;;
;;; anyToAddr# and addrToAny# are aliases of makeStablePtr# and
;;; deRefStablePtr#: the Addr# is a stable-pointer index. See Note
;;; [Addr# of any value].
;;;
;;; The six element ops (index, read, write on arrays and Addr#) are
;;; in primops-bytearray and primops-addr, as aliases of the Addr ones.
;;;
;;; Make (with growth), free and the lookup-then-insert of names run
;;; in an interrupt window, where GHC takes stable_ptr_mutex and
;;; stable_name_mutex (Note [RTS state windows] in (vhc runtime rts)).
;;; Without them a thread switched in during a grow! loses its slot,
;;; and an object can get two names. Deref needs no window, as in GHC:
;;; grow! copies into the new vector before the set!, and an old
;;; vector stays valid. M12 needs a mutex on the free list and on the
;;; names table: Chez hashtables are not thread-safe.
;;;
;;; Breaks of STYLE.md:
;;; - top-level variables changed with set! (slots, free-head,
;;;   next-number), as thunk.sls;
;;; - state made at load: the vector and the hashtable;
;;; - a slot holds a value or a free-slot;
;;; - the primops have no comment each: the names are GHC's, and
;;;   primops.txt says what they do;
;;; - names with `:` and `^`, and rts: names that are not kebab-case
;;;   (Note [Primop names] in (vhc backend names)).
;;;
;;; The source is the same in both variants.
(library (vhc runtime stable)
  (export prim:makeStablePtr^ prim:deRefStablePtr^ prim:eqStablePtr^
          prim:makeStableName^ prim:stableNameToInt^
          prim:anyToAddr^ prim:addrToAny^
          rts:hs_free_stable_ptr)
  (import (chezscheme)
          (only (vhc runtime thunk) thunk? thunk-code thunk-s1))

  #| Note [Stable pointers]

  The table is a vector of slots. A slot holds the object, or a
  free-slot that gives the next free index (0 ends the list). Slot 0
  is never used, so a StablePtr# is never 0 (NULL), as in GHC
  (rts/StablePtr.c). Free slots form a LIFO list: free then make
  gives the same number back. When the list is empty the vector
  doubles, and the new slots are chained in ascending order.

  The vector is a top-level variable, so the objects in it are roots
  until freed. A weak pointer on such an object never dies.

  The object is stored as it is: never forced, and unlifted ones too
  (newStablePtrPrimMVar stores an MVar#).

  A StablePtr# has the addr rep (§8.3), and so is an exact integer
  like an Addr#. castStablePtrToPtr is the identity. A value that
  went through raw memory comes back the same.

  Misuse is a Chez error, not a Haskell exception: catch# does not
  catch it. That is deref or free of 0, of an index out of range, or
  of a freed slot (free of 0 is a no-op, as in GHC). GHC leaves it
  undefined. It is only detected until the slot is reused: after
  free p, make q gives q = p, and deref p gives q's object.
  |#

  #| Note [Addr# of any value]

  anyToAddr# x is makeStablePtr# x, and addrToAny# is deRefStablePtr#.
  So the Addr# is an index, not an address. Differences from GHC:
  - each anyToAddr# takes a slot that nobody frees: the object is
    never given back. It stays alive for good. Only ghc-compact calls
    it;
  - the same object gives a new Addr# each time (GHC gives the same
    one until a GC moves it);
  - addrToAny# of anything but a live index (0, a freed slot, a real
    address) is the Chez error of deRefStablePtr#.

  rts:hs_spt_lookup in (vhc runtime spt) returns such an index, or 0
  for a missing key (base checks for NULL before addrToAny#). Indices
  start at 1, so a real entry is never NULL. spt-insert! calls
  makeStablePtr# once per entry and keeps the index: a call per
  lookup would leak a slot each time.
  |#

  #| Note [Stable names]

  A StableName# is a sealed record with a number. A weak eq hashtable
  maps each object to its record, so one object has one name. A name
  does not keep its object alive: the key is weak, and the record
  holds only a number. Numbers come from a counter from 1 and are
  never reused (GHC reuses them; hashStableName promises only a hash).

  eqStableName# is not a primop here: ghc-internal defines it as
  unsafePtrEquality#, which is eq?. So two names of one object must be
  the same record, and they are.

  A thunk that is already evaluated is named as its value (GHC's
  removeIndirections). Any other thunk is named as itself. So naming
  a thunk before and after it is forced gives two names, and a thunk
  and its value may have two names. GHC does the same, and
  System.Mem.StableName allows it.

  Fixnums (Int, Char, nullary constructors) are equal when the
  numbers are, so two separately built equal Ints or Chars share a
  name. GHC shares nullary constructors too (static closures), and
  small Ints and Chars after a GC. Only separately built equal
  values differ. A fixnum never dies, so each one named stays in the
  table forever (§11).

  Numbers come from a counter. GHC reuses table indices: no visible
  effect.
  |#

  ;; A free slot: next is the next free index, or 0 (end of the list).
  (define-record-type free-slot
    (fields next)
    (nongenerative vhc:free-slot)
    (sealed #t))

  ;; Slot 0 is never used. Slots 1 .. n-1 are free, in ascending order.
  (define (build-slots n)
    (let ([v (make-vector n (make-free-slot 0))])
      (let loop ([i 1])
        (when (< i (- n 1))
          (vector-set! v i (make-free-slot (+ i 1)))
          (loop (+ i 1))))
      v))

  (define slots (build-slots 64))
  (define free-head 1)   ; 0: the list is empty

  ;; Doubles the vector. The new slots n .. 2n-1 are free.
  (define (grow!)
    (let* ([n (vector-length slots)]
           [v (make-vector (* 2 n) (make-free-slot 0))])
      (let copy ([i 0])
        (when (< i n)
          (vector-set! v i (vector-ref slots i))
          (copy (+ i 1))))
      (let chain ([i n])
        (when (< i (- (* 2 n) 1))
          (vector-set! v i (make-free-slot (+ i 1)))
          (chain (+ i 1))))
      (set! slots v)
      (set! free-head n)))

  ;; A window: grow!'s loops have interrupt checks.
  (define (prim:makeStablePtr^ x)
    (disable-interrupts)
    (when (= free-head 0) (grow!))
    (let ([i free-head])
      (set! free-head (free-slot-next (vector-ref slots i)))
      (vector-set! slots i x)
      (enable-interrupts)
      i))

  ;; Is sp the index of a used slot?
  (define (used? sp)
    (and (fixnum? sp)
         (< 0 sp (vector-length slots))
         (not (free-slot? (vector-ref slots sp)))))

  (define (prim:deRefStablePtr^ sp)
    (unless (used? sp)
      (errorf 'deRefStablePtr "invalid or freed stable pointer ~s" sp))
    (vector-ref slots sp))

  ;; = and not fx=: castPtrToStablePtr of any Ptr can be a bignum.
  (define (prim:eqStablePtr^ a b) (if (= a b) 1 0))

  ;; Frees slot sp. 0 is a no-op (NULL). eqv?: sp may be any Ptr value.
  ;; The check and the free are one window, so two frees of one slot
  ;; can't both pass. The error comes after it.
  (define (rts:hs_free_stable_ptr sp)
    (unless (eqv? sp 0)
      (disable-interrupts)
      (let ([ok? (used? sp)])
        (when ok?
          (vector-set! slots sp (make-free-slot free-head))
          (set! free-head sp))
        (enable-interrupts)
        (unless ok?
          (errorf 'hs_free_stable_ptr "invalid or freed stable pointer ~s"
                  sp))))
    (void))

  ;;; Addr# of any value (Note [Addr# of any value])

  (define prim:anyToAddr^ prim:makeStablePtr^)
  (define prim:addrToAny^ prim:deRefStablePtr^)

  ;;; Stable names (Note [Stable names])

  (define-record-type stable-name
    (fields number)
    (nongenerative vhc:stable-name)
    (sealed #t))

  (define names (make-weak-eq-hashtable))   ; object -> stable-name
  (define next-number 1)

  ;; The lookup, the counter and the insert are one window.
  (define (prim:makeStableName^ x)
    (let ([o (if (and (thunk? x) (not (thunk-code x))) (thunk-s1 x) x)])
      (disable-interrupts)
      (let ([sn (or (hashtable-ref names o #f)
                    (let ([new (make-stable-name next-number)])
                      (set! next-number (+ next-number 1))
                      (hashtable-set! names o new)
                      new))])
        (enable-interrupts)
        sn)))

  (define (prim:stableNameToInt^ sn) (stable-name-number sn)))
