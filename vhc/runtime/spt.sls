;;; The static pointer table (spec §7.3, docs/runtime.md): spt-insert!,
;;; which codegen emits at module load, and the RTS entries base reads
;;; it with, hs_spt_lookup, hs_spt_keys and hs_spt_key_count (GHC's
;;; rts/StaticPtrTable.c). See Note [Static pointer table].
;;;
;;; Insert, reset and lookup touch the table in an interrupt window,
;;; where GHC takes spt_lock (Note [RTS state windows] in (vhc runtime
;;; rts)): equal-hash has interrupt checks, so an insert switched out
;;; there can be lost to another insert's resize, and a lookup can
;;; miss. hs_spt_keys reads `order` once and needs none. M12 needs a
;;; mutex: Chez hashtables are not thread-safe.
;;;
;;; Breaks of STYLE.md:
;;; - a top-level variable changed with set! (order), as stable.sls;
;;; - state made at load: the hashtable;
;;; - rts: names that are not kebab-case (Note [Primop names] in
;;;   (vhc backend names)).
;;;
;;; The source is the same in both variants.
(library (vhc runtime spt)
  (export spt-insert! rts:hs_spt_lookup rts:hs_spt_keys rts:hs_spt_key_count
          reset-spt-for-tests!)
  (import (chezscheme)
          (only (vhc runtime prims) make-pinned-bytevector pinned-bytevector-address)
          (only (vhc runtime stable) prim:makeStablePtr^ rts:hs_free_stable_ptr))

  #| Note [Static pointer table]

  The table maps a key (k1 . k2), two Word64s, to an entry: a pinned
  16-byte key block (k1 native-endian at 0, k2 at 8) and a
  stable-pointer index of the value.

  The value is the CAF thunk of a $static:K top, never forced here
  (D238 (7)). spt-insert! makes its stable pointer once, so
  hs_spt_lookup gives the same index every time, and addrToAny# (=
  deRefStablePtr#) turns it into the thunk (D236 (9)). Indices start
  at 1, so a found entry is never NULL; a missing key gives 0.

  hs_spt_keys writes the addresses of the key blocks. An entry keeps
  its block alive, and a pinned block never moves, so the addresses
  stay valid after the call (base reads them with peekArray 2).

  A key inserted again (a module loaded again) replaces the value:
  a new stable pointer is made and the old one freed, and the entry
  keeps its block and its place, so the count does not change. GHC
  keeps both and finds the newest. There a duplicate only comes from
  loading a module twice without unloading it: each module's C
  destructor calls hs_spt_remove when it is unloaded.

  hs_spt_keys gives the keys in insertion order. `order` is a list
  next to the table, newest first, so it reverses it. Hashtable order
  can change from run to run. GHC's order is unspecified.
  |#

  (define-record-type entry
    (fields block (mutable index))
    (nongenerative vhc:spt-entry)
    (sealed #t))

  (define table (make-hashtable equal-hash equal?))   ; (k1 . k2) -> entry
  (define order '())                                  ; entries, newest first

  (define two-64 (expt 2 64))

  (define (word64? k) (and (integer? k) (exact? k) (<= 0 k) (< k two-64)))

  ;; Puts value v in the table under the key (k1, k2), two exact
  ;; integers in [0, 2^64). v is not forced. A key already there gets
  ;; the new value (Note [Static pointer table]). One unspecified
  ;; value.
  ;;
  ;; The stable pointer is made before the window (the make has its
  ;; own), and so is the key block, when a first look finds no entry.
  ;; The window looks again. If the entry went away in between (only
  ;; reset-spt-for-tests! does that), the block is made inside: an
  ;; allocation can't raise. Make before free: the free list is LIFO,
  ;; so the other order would give the old index back. The free runs
  ;; after the window.
  (define (spt-insert! k1 k2 v)
    (unless (and (word64? k1) (word64? k2))
      (errorf 'spt-insert! "bad key ~s ~s" k1 k2))
    (let* ([key (cons k1 k2)]
           [sp (prim:makeStablePtr^ v)]
           [block (if (spt-entry key) #f (key-block k1 k2))])
      (disable-interrupts)
      (let ([e (hashtable-ref table key #f)])
        (if e
            (let ([old (entry-index e)])
              (entry-index-set! e sp)
              (enable-interrupts)
              (rts:hs_free_stable_ptr old))
            (let ([e (make-entry (or block (key-block k1 k2)) sp)])
              (hashtable-set! table key e)
              (set! order (cons e order))
              (enable-interrupts)))))
    (void))

  ;; A pinned 16-byte block with k1 and k2.
  (define (key-block k1 k2)
    (let ([block (make-pinned-bytevector 16)])
      (bytevector-u64-native-set! block 0 k1)
      (bytevector-u64-native-set! block 8 k2)
      block))

  ;; The entry of key, or #f. A window: the table is an equal table.
  (define (spt-entry key)
    (disable-interrupts)
    (let ([e (hashtable-ref table key #f)])
      (enable-interrupts)
      e))

  ;; The stable-pointer index of the value whose key is the 16 bytes
  ;; at addr, or 0.
  (define (rts:hs_spt_lookup addr)
    (let ([e (spt-entry (cons (foreign-ref 'unsigned-64 addr 0)
                              (foreign-ref 'unsigned-64 addr 8)))])
      (if e (entry-index e) 0)))

  ;; The size of a C pointer, in bytes.
  (define ptr-size (foreign-sizeof 'uptr))

  ;; Writes the addresses of the first n key blocks, in insertion
  ;; order, as pointers at keys, keys + ptr-size, ... Returns how
  ;; many: n or the count if smaller, 0 if n < 0. One read of order,
  ;; so a concurrent insert can't make the count and the list differ.
  (define (rts:hs_spt_keys keys n)
    (let* ([es (reverse order)]
           [m (max 0 (min n (length es)))])
      (let loop ([es es] [i 0])
        (when (< i m)
          (foreign-set! 'uptr keys (* ptr-size i)
                        (pinned-bytevector-address (entry-block (car es))))
          (loop (cdr es) (+ i 1))))
      m))

  ;; The number of keys.
  (define (rts:hs_spt_key_count) (hashtable-size table))

  ;; Empties the table and frees its stable pointers. For the tests.
  (define (reset-spt-for-tests!)
    (disable-interrupts)
    (let ([es order])
      (hashtable-clear! table)
      (set! order '())
      (enable-interrupts)
      (for-each (lambda (e) (rts:hs_free_stable_ptr (entry-index e))) es))))
