;;; Rules on Core reps that the interface and the backend share.
;;; See Note [One rule for both sides].
(library (vhc backend rep)
  (export flat-reps rep-width leaf-slot sum-slot-reps sum-layout box-rep? box-con?
          ex-co-count no-atom-var? atom-lit? rep=?)
  (import (chezscheme)
          (only (vhc std) some none some?)
          (vhc match)
          (prefix (ychr ground-types core) core:))

  #| Note [One rule for both sides]

  The iface says a function's arity after flattening (fun N) and
  which constructors are boxes. Call sites and codegen must agree
  with it, or the cross-check of §14 item 25 fails. So the rules live
  here, once:

  - flat-reps, rep-width: the leaves of a rep after flattening
    (D89), and how many. The iface's fun arity uses rep-width.
    Lowering flattens binders and args by flat-reps.
  - leaf-slot, sum-slot-reps, sum-layout: the slots of an unboxed
    sum, and where each field goes (Note [Unboxed sum slots]). A sum
    REP computed from a TYPE must be the plugin's.
  - box-rep?: the field rep of a box constructor (D194 (4)).
  - box-con?: is a constructor a box. The iface's repr class uses
    it, and so does lowering's box case. Codegen's box test must too.
  - ex-co-count: how many value args of a worker fill the cobndrs
    among the con's existentials. They come first, and are no field.
    The iface's static_con test and lowering skip them.
  - no-atom-var?: a var that is no IR atom (a worker, a primop, …).
    Lowering builds something for it, so as a con arg it needs a
    binding: the iface's static_con test and lowering's static tops
    say caf for such a con (D195).
  - atom-lit?: a literal that is an IR atom. The iface's static_con
    test and lowering's static tops use it; lowering's lit-atom must
    agree.

  Don't copy them.
  |#

  ;; The reps of a value of rep after flattening (D89), in order: a
  ;; tuple's leaves (nested ones too), a sum's slots, else rep. A zero
  ;; leaf stays: it is a zero-width variable until codegen.
  (define (flat-reps rep)
    (match rep
      [(core:tuple reps)
       (fold-right (lambda (r acc) (append (flat-reps r) acc)) '() reps)]
      [(core:sum reps) reps]
      [else (list rep)]))

  ;; How many parameters a value of rep is after flattening: its
  ;; flat-reps. A zero is one dummy.
  (define (rep-width rep)
    (length (flat-reps rep)))

  #| Note [Unboxed sum slots]

  A port of GHC.Types.RepType (GHC 9.14.1): primRepSlot is leaf-slot,
  ubxSumRepType is sum-slot-reps, layoutUbxSum is sum-layout, fitsIn
  is fits-in. GHC's SlotTy is a rep here: lifted, unlifted, word,
  word64, float, double, in that order (slot<?). No vector slots.

  - A leaf's slot: int, int8-32, word, word8-32, addr take a word slot;
    int64 and word64 a word64 slot; float, double, lifted, unlifted
    their own. A zero leaf has no slot.
  - The sum's slots: the tag's word slot, then the alternatives'
    slots merged. Each alternative's slots are sorted, and merged into
    the slots so far: a slot that fits is reused (it becomes the
    bigger of the two), else it goes in at its place in the order.
    Two slots fit when they are equal, or both word ones (word fits
    in word64). Lifted and unlifted never share. Fewer than two
    alternatives give the tag alone.
  - A field's layout: each of its leaf slots, in order, takes the
    first unused sum slot (the tag not counted) it fits in exactly.
  So a sum REP is (sum word …), and lowering lays out a field by it.
  |#

  ;; GHC's primRepSlot: the sum slot a leaf of rep goes in. none for
  ;; zero (no slot). A tuple or sum is no leaf.
  (define (leaf-slot rep)
    (match rep
      [(core:lifted) (some core:lifted)]
      [(core:unlifted) (some core:unlifted)]
      [(core:int) (some core:word)]
      [(core:int8) (some core:word)]
      [(core:int16) (some core:word)]
      [(core:int32) (some core:word)]
      [(core:int64) (some core:word64)]
      [(core:word) (some core:word)]
      [(core:word8) (some core:word)]
      [(core:word16) (some core:word)]
      [(core:word32) (some core:word)]
      [(core:word64) (some core:word64)]
      [(core:addr) (some core:word)]
      [(core:float) (some core:float)]
      [(core:double) (some core:double)]
      [(core:zero) none]
      [(core:tuple _) (error 'leaf-slot "tuple rep" rep)]
      [(core:sum _) (error 'leaf-slot "sum rep" rep)]))

  ;; GHC's ubxSumRepType: the slots of a sum whose alternatives have
  ;; the flat reps alts (zero ones too), the tag's word first.
  (define (sum-slot-reps alts)
    (if (< (length alts) 2)
        (list core:word)
        (cons core:word (fold-left merge-slots '() (map alt-slots alts)))))

  ;; The slots of the leaf reps reps, sorted. Zero leaves have none.
  (define (alt-slots reps)
    (list-sort slot<?
               (fold-right (lambda (r acc)
                             (let ([s (leaf-slot r)]) (if s (cons s acc) acc)))
                           '() reps)))

  ;; GHC's merge: the sorted slots es with the sorted slots ss in.
  (define (merge-slots es ss)
    (cond
      [(null? ss) es]
      [(null? es) ss]
      [(fits-in (car ss) (car es))
       => (lambda (s) (cons s (merge-slots (cdr es) (cdr ss))))]
      [(slot<? (car ss) (car es)) (cons (car ss) (merge-slots es (cdr ss)))]
      [else (cons (car es) (merge-slots (cdr es) ss))]))

  ;; GHC's layoutUbxSum: the index in slots (the sum's, tag not
  ;; counted) of each of the field slots args.
  (define (sum-layout slots args)
    (let loop ([args args] [used '()])
      (if (null? args)
          '()
          (let ([i (find-slot (car args) slots 0 used)])
            (cons i (loop (cdr args) (cons i used)))))))

  ;; The index of the first slot of slots, from i, not in used, that
  ;; arg fits in exactly (fits-in gives that slot).
  (define (find-slot arg slots i used)
    (cond
      [(null? slots) (error 'sum-layout "no slot for a field" arg)]
      [(and (not (some? (memv i used)))
            (let ([f (fits-in arg (car slots))])
              (and f (rep=? f (car slots)))))
       i]
      [else (find-slot arg (cdr slots) (+ i 1) used)]))

  ;; GHC's fitsIn: the bigger of the slots a and b when one fits in the
  ;; other, else none.
  (define (fits-in a b)
    (cond
      [(rep=? a b) (some a)]
      [(and (word-slot? a) (word-slot? b)) (some (if (slot<? a b) b a))]
      [else none]))

  (define (word-slot? s)
    (or (core:word? s) (core:word64? s)))

  ;; GHC's Ord SlotTy.
  (define (slot<? a b)
    (< (slot-rank a) (slot-rank b)))

  (define (slot-rank s)
    (match s
      [(core:lifted) 0]
      [(core:unlifted) 1]
      [(core:word) 2]
      [(core:word64) 3]
      [(core:float) 4]
      [(core:double) 5]
      [(core:int) (error 'slot-rank "no slot" s)]
      [(core:int8) (error 'slot-rank "no slot" s)]
      [(core:int16) (error 'slot-rank "no slot" s)]
      [(core:int32) (error 'slot-rank "no slot" s)]
      [(core:int64) (error 'slot-rank "no slot" s)]
      [(core:word8) (error 'slot-rank "no slot" s)]
      [(core:word16) (error 'slot-rank "no slot" s)]
      [(core:word32) (error 'slot-rank "no slot" s)]
      [(core:addr) (error 'slot-rank "no slot" s)]
      [(core:zero) (error 'slot-rank "no slot" s)]
      [(core:tuple _) (error 'slot-rank "no slot" s)]
      [(core:sum _) (error 'slot-rank "no slot" s)]))

  ;; A scalar non-lifted rep: not lifted, zero, tuple or sum.
  (define (box-rep? rep)
    (match rep
      [(core:lifted) #f]
      [(core:unlifted) #t]
      [(core:int) #t]
      [(core:int8) #t]
      [(core:int16) #t]
      [(core:int32) #t]
      [(core:int64) #t]
      [(core:word) #t]
      [(core:word8) #t]
      [(core:word16) #t]
      [(core:word32) #t]
      [(core:word64) #t]
      [(core:addr) #t]
      [(core:float) #t]
      [(core:double) #t]
      [(core:zero) #f]
      [(core:tuple _) #f]
      [(core:sum _) #f]))

  ;; How many cobndrs c has among its existentials. A worker app
  ;; gives them as its first value args (coargs), before the REPARGs.
  (define (ex-co-count c)
    (length (filter core:cobndr? (core:con-ex c))))

  ;; Is c, a con of the decl d, a transparent box (§8.1, D194 (4)): d
  ;; is a data or a class that is not unary, c is its only con, and c
  ;; has one REPARG, of a box-rep? rep. A newtype or a unary class is
  ;; erased, not a box.
  (define (box-con? d c)
    (let ([args (core:con-repargs c)])
      (and (match d
             [(core:data _ _ _ cs) (= (length cs) 1)]
             [(core:class _ _ _ _ _ unary?) (not unary?)]
             [(core:newtype _ _ _ _ _) #f]
             [(core:prim _ _ _) #f]
             [(core:family _ _ _) #f]
             [(core:abstract _ _ _) #f]
             [(core:axiom _ _ _ _) #f])
           (= (length args) 1)
           (box-rep? (core:reparg-rep (car args))))))

  ;; Is a use of the var name no IR atom? Lowering builds a rhs or a
  ;; prim for it instead: a worker (con?: name is the worker of a known
  ;; con; or an extid of kind worker), a primop, a GHC.Internal.Prim id
  ;; other than the ones that are atoms (realWorld#, void#, proxy#,
  ;; nullAddr#), and unsafeCoerce#. kind: name's extid kind, or none.
  (define (no-atom-var? name con? kind)
    (or con?
        (and kind (or (core:worker? kind) (core:primop? kind)))
        (match name
          [(core:e u m occ)
           (and (string=? u "ghc-internal")
                (or (and (string=? m "GHC.Internal.Prim")
                         (not (exists (lambda (a) (string=? a occ))
                                      '("realWorld#" "void#" "proxy#" "nullAddr#"))))
                    (and (string=? m "GHC.Internal.Unsafe.Coerce")
                         (string=? occ "unsafeCoerce#"))))]
          [(core:l _ _) #f])))

  ;; Is the literal l an IR atom? A string is a str atom (an index in
  ;; the module's strings), a bignat stays a lit. A label is not: it
  ;; is unsupported in M2.
  (define (atom-lit? l)
    (match l
      [(core:num _ _) #t]
      [(core:bignat _) #t]
      [(core:char _) #t]
      [(core:string _) #t]
      [(core:nulladdr) #t]
      [(core:label _ _) #f]))

  ;; Are the reps a and b the same? (vhc core lint) has its own copy:
  ;; vhc/core can't import the backend.
  (define (rep=? a b)
    (match a
      [(core:tuple xs) (match b [(core:tuple ys) (reps=? xs ys)] [else #f])]
      [(core:sum xs) (match b [(core:sum ys) (reps=? xs ys)] [else #f])]
      [else (= (rep-code a) (rep-code b))]))

  (define (reps=? xs ys)
    (cond
      [(null? xs) (null? ys)]
      [(null? ys) #f]
      [else (and (rep=? (car xs) (car ys)) (reps=? (cdr xs) (cdr ys)))]))

  ;; A number per rep constructor, for rep=?.
  (define (rep-code rep)
    (match rep
      [(core:lifted) 0]
      [(core:unlifted) 1]
      [(core:int) 2]
      [(core:int8) 3]
      [(core:int16) 4]
      [(core:int32) 5]
      [(core:int64) 6]
      [(core:word) 7]
      [(core:word8) 8]
      [(core:word16) 9]
      [(core:word32) 10]
      [(core:word64) 11]
      [(core:addr) 12]
      [(core:float) 13]
      [(core:double) 14]
      [(core:zero) 15]
      [(core:tuple _) 16]
      [(core:sum _) 17])))
