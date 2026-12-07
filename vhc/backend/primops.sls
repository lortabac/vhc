;;; The primop table: lookups by name, reps, and GHC's effect
;;; predicates. The data is in (vhc backend primop-table), made by
;;; tools/gen-primops.ss. The types are in vhc/chr/primops.chr. See
;;; spec §7.3 "Primop table".
(library (vhc backend primops)
  (export
    ;; Entries, in primops.txt order
    all-primops all-pseudoops all-primtypes
    ;; Lookups by name
    lookup-primop lookup-pseudoop lookup-primtype
    ;; Reps
    prep-rep one-value-primop?
    ;; Effects
    primop-ok-to-discard? primop-ok-for-speculation?)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (prefix (ychr ground-types ir) ir:)
          (prefix (ychr ground-types primops) p:)
          (vhc backend primop-table))

  #| Note [Sorted vectors]

  Lookups use a vector sorted by name and a binary search: 10 string
  compares for 735 primops. A top-level hash table would do as well,
  but STYLE.md forbids one ("no top-level hash table or box"). The
  sort is a pure define, run once when the library loads: under 1 ms.
  |#

  ;; The primops, the pseudoops and the primtypes, in file order. The
  ;; SIMD primops are not there (Note [No vector primops] in
  ;; vhc/chr/primops.chr).
  (define all-primops primop-entries)
  (define all-pseudoops pseudoop-entries)
  (define all-primtypes primtype-entries)

  ;; xs as a vector sorted by (key x).
  (define (sort-by key xs)
    (list->vector (list-sort (lambda (a b) (string<? (key a) (key b))) xs)))

  ;; The element of vec (sorted by key) whose key is name, or none.
  (define (search vec key name)
    (let loop ([lo 0] [hi (vector-length vec)])
      (if (>= lo hi)
          none
          (let* ([mid (quotient (+ lo hi) 2)]
                 [x (vector-ref vec mid)]
                 [k (key x)])
            (cond
              [(string=? name k) (some x)]
              [(string<? name k) (loop lo mid)]
              [else (loop (+ mid 1) hi)])))))

  ;; See Note [Sorted vectors].
  (define primop-index (sort-by p:primop-occ primop-entries))
  (define pseudoop-index (sort-by p:pseudoop-occ pseudoop-entries))
  (define primtype-index (sort-by p:primtype-name primtype-entries))

  ;; The primop with occ name name ("+#"), or none.
  (define (lookup-primop name) (search primop-index p:primop-occ name))

  ;; The pseudoop with occ name name ("seq"), or none.
  (define (lookup-pseudoop name) (search pseudoop-index p:pseudoop-occ name))

  ;; The primtype named name ("Int#"), or none.
  (define (lookup-primtype name) (search primtype-index p:primtype-name name))

  ;; The rep of a prep, or none if it has a poly part: then the rep
  ;; comes from the Core at the use (Note [Poly variables] in
  ;; vhc/chr/primops.chr).
  (define (prep-rep x)
    (match x
      [(p:mono r) (some r)]
      [(p:levpoly _) none]
      [(p:reppoly _) none]
      [(p:utup _) none]))

  #| Note [One-value results]

  GHC's continuation-style primops have a result whose rep is a
  variable, but it must fit one machine word (primops.txt.pp,
  "RuntimeRep polymorphism in continuation-style primops", #21868):
  their return frames give back one value. So here too: one value, as
  GHC. Zero-width leaves (State#) don't count. The ops are in
  one-value-occs below. raise#, raiseIO#, raiseDivZero# and friends
  are not: they never return, so their result can be any shape. Lowering rejects a wider
  result (Note [Primops] in (vhc backend lower)), and the IR lint
  checks it again (IR-P7 in (vhc backend ir-lint)).
  |#

  (define one-value-occs
    '("catch#" "maskAsyncExceptions#" "maskUninterruptible#" "unmaskAsyncExceptions#"
      "atomically#" "catchRetry#" "catchSTM#" "keepAlive#" "annotateStack#" "control0#"))

  ;; Is op one of the primops whose result must be one value (Note
  ;; [One-value results])?
  (define (one-value-primop? op)
    (let ([occ (p:primop-occ op)])
      (some? (memp (lambda (o) (string=? o occ)) one-value-occs))))

  ;; GHC's primOpOkToDiscard: the op can be dropped if its result is
  ;; not used. Effect below ThrowsException.
  (define (primop-ok-to-discard? op)
    (match (p:primop-effect op)
      [(ir:no_effect) #t]
      [(ir:can_fail) #t]
      [(ir:throws_exception) #f]
      [(ir:read_write_effect) #f]))

  ;; GHC's primOpOkForSpeculation: the op can run early, even if its
  ;; result may not be needed. NoEffect and not out of line.
  (define (primop-ok-for-speculation? op)
    (and (ir:no_effect? (p:primop-effect op))
         (not (p:primop-out_of_line op)))))
