;;; Rules on Core reps that the interface and the backend share.
;;; See Note [One rule for both sides].
(library (vhc backend rep)
  (export flat-reps rep-width box-rep? box-con? ex-co-count no-atom-var? rep=?)
  (import (chezscheme)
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
