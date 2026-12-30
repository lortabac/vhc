;;; Rules on Core reps that the interface and the backend share.
;;; See Note [One rule for both sides].
(library (vhc backend rep)
  (export flat-reps rep-width strict-leaves? leaf-slots leaf-slot sum-slot-reps sum-layout
          box-rep? box-con?
          ex-co-count no-atom-var? nospec-name? erased-decl? rep=?
          ;; Top kinds (Note [Top kinds])
          make-top-facts value-kind? new-kind-memo memo-kind! memo-own-kind!
          alias-var peel value-bndr? param-reps bndr-rep
          ;; Signature tokens
          rep-token token-rep token-ctype ctype-token signature-string)
  (import (chezscheme)
          (only (vhc std) some none some? fst snd hashtable-lookup)
          (vhc match)
          (only (vhc backend names) top-symbol)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types iface) iface:)
          (prefix (ychr ground-types ir) ir:))

  #| Note [One rule for both sides]

  The iface says a function's arity after flattening (fun N) and
  which constructors are boxes. Call sites and codegen must agree
  with it, or the cross-check of §14 item 25 fails. So the rules live
  here, once:

  - flat-reps, rep-width: the leaves of a rep after flattening
    (D89), and how many. The iface's fun arity uses rep-width.
    Lowering flattens binders and args by flat-reps.
  - leaf-slots: the record field of each leaf of a con. Codegen
    builds the records by it, vhc-run's printer reads them by it.
  - leaf-slot, sum-slot-reps, sum-layout: the slots of an unboxed
    sum, and where each field goes (Note [Unboxed sum slots]). A sum
    REP computed from a TYPE must be the plugin's.
  - box-rep?: the field rep of a box constructor (D194 (4)).
  - box-con?: is a constructor a box. The iface's repr class uses
    it, and so does lowering's box case. Codegen's box test must too.
  - ex-co-count: how many value args of a worker fill the cobndrs
    among the con's existentials. They come first, and are no field.
    top-kind and lowering skip them.
  - no-atom-var?: a var that is no IR atom (a worker, a primop, …).
    Lowering builds something for it, so as a con arg it needs a
    binding: top-kind says caf for such a con (D195).
  - erased-decl?: is a decl's worker erased (newtype, unary class).
  - static-lit?: a literal that a static top may hold. top-kind uses
    it. Every literal is an IR atom (lowering's lit-atom), but a label
    is never a static one (Note [Label atoms]).
  - rep-token, token-rep: the signature token of a leaf rep (spec
    §8.7) and back. token-ctype, ctype-token: the same for an IR C
    type. signature-string: the one writer of a signature string.
    Lowering writes a wrapper's string and makes an export's C types
    by them; codegen writes an export's string. The IR lint's export
    rule uses rep-token too.
  - top-kind: the kind of a top (Note [Top kinds]). The iface's
    binder kinds come from it, and lowering builds each top by it.
    Callers reach it through the kind memo (memo-kind!, which calls
    it once per top). peel, value-bndr?, param-reps and bndr-rep (what
    a lambda's params are) are shared too.

  Don't copy them.
  |#

  ;;; Signature tokens

  ;; The signature token of the leaf rep r (spec §8.7), or none: an
  ;; unlifted value (a heap object) has no C type, nor has a lifted,
  ;; zero, tuple or sum rep.
  (define (rep-token r)
    (match r
      [(core:int) (some "int")]
      [(core:int8) (some "int8")]
      [(core:int16) (some "int16")]
      [(core:int32) (some "int32")]
      [(core:int64) (some "int64")]
      [(core:word) (some "word")]
      [(core:word8) (some "word8")]
      [(core:word16) (some "word16")]
      [(core:word32) (some "word32")]
      [(core:word64) (some "word64")]
      [(core:addr) (some "addr")]
      [(core:float) (some "float")]
      [(core:double) (some "double")]
      [(core:unlifted) none]
      [(core:lifted) none]
      [(core:zero) none]
      [(core:tuple _) none]
      [(core:sum _) none]))

  ;; The rep whose token is tok: rep-token's inverse. Raises on
  ;; another string.
  (define (token-rep tok)
    (or (find (lambda (r)
                (let ([t (rep-token r)])
                  (and t (string=? t tok))))
              token-reps)
        (error 'token-rep "not a rep token" tok)))

  ;; The reps that have a token.
  (define token-reps
    (list core:int core:int8 core:int16 core:int32 core:int64 core:word core:word8
          core:word16 core:word32 core:word64 core:addr core:float core:double))

  ;; The IR C type of the token tok (not void).
  (define (token-ctype tok)
    (if (string=? tok "bool")
        ir:c_bool
        (ir:make-c_rep (token-rep tok))))

  ;; The token of the IR C type t: token-ctype's inverse. A rep with no
  ;; token is an internal error (IR-M2 rejects it).
  (define (ctype-token t)
    (match t
      [(ir:c_bool) "bool"]
      [(ir:c_rep r)
       (or (rep-token r) (error 'ctype-token "export rep with no token" r))]))

  ;; The signature string RUN ARG* > RES (spec §8.7): io or pure, then
  ;; the arg tokens toks and the result token res, one space apart.
  (define (signature-string io? toks res)
    (call-with-string-output-port
     (lambda (out)
       (put-string out (if io? "io" "pure"))
       (for-each (lambda (tok) (put-string out " ") (put-string out tok)) toks)
       (put-string out " > ")
       (put-string out res))))

  ;; The reps of a value of rep after flattening (D89), in order: a
  ;; tuple's leaves (nested ones too), a sum's slots, else rep. A zero
  ;; leaf stays: it is a zero-width variable until codegen.
  (define (flat-reps rep)
    (match rep
      [(core:tuple reps)
       (fold-right (lambda (r acc) (append (flat-reps r) acc)) '() reps)]
      [(core:sum reps) reps]
      [else (list rep)]))

  ;; Are the leaves of a field of rep with strict mark strict? strict
  ;; marks a whole field: a tuple or sum field's leaves are lazy. One
  ;; rule for codegen and the IR lint.
  (define (strict-leaves? strict rep)
    (and strict (not (core:tuple? rep)) (not (core:sum? rep))))

  ;; How many parameters a value of rep is after flattening: its
  ;; flat-reps. A zero is one dummy.
  (define (rep-width rep)
    (length (flat-reps rep)))

  ;; The field index of each leaf of reps: none for a zero leaf, else
  ;; 0, 1, … in order. A con record has a field per leaf that is not
  ;; zero.
  (define (leaf-slots reps)
    (let loop ([reps reps] [i 0])
      (cond
        [(null? reps) '()]
        [(core:zero? (car reps)) (cons none (loop (cdr reps) i))]
        [else (cons (some i) (loop (cdr reps) (+ i 1)))])))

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
  ;; nullAddr#), unsafeCoerce# and nospec. kind: name's extid kind, or
  ;; none.
  (define (no-atom-var? name con? kind)
    (or con?
        (and kind (or (core:worker? kind) (core:primop? kind)))
        (nospec-name? name)
        (match name
          [(core:e u m occ)
           (and (string=? u "ghc-internal")
                (or (and (string=? m "GHC.Internal.Prim")
                         (not (exists (lambda (a) (string=? a occ))
                                      '("realWorld#" "void#" "proxy#" "nullAddr#"))))
                    (and (string=? m "GHC.Internal.Unsafe.Coerce")
                         (string=? occ "unsafeCoerce#"))))]
          [(core:l _ _) #f])))

  ;; Is name GHC.Internal.Magic.nospec? A wired-in id with no binder in
  ;; any module: lowering takes it as the identity, as GHC's CorePrep
  ;; (Note [Magic ids] in (vhc backend lower)).
  (define (nospec-name? name)
    (match name
      [(core:e u m occ)
       (and (string=? occ "nospec") (string=? m "GHC.Internal.Magic")
            (string=? u "ghc-internal"))]
      [(core:l _ _) #f]))

  #| Note [Label atoms]

  A label literal (&sym) is an IR atom, but not a static atom. Codegen
  makes its value by calling a resolver at first use (Note [Label
  literals] in (vhc runtime ffi)), and a con top is built at module
  load. Reading a label then would resolve it too early: a --native
  library may not be loaded yet (D242 (4)). A pap reads its args only
  when called, but it is kept out too, for one simple rule. So a top
  that holds a label (finalizerFree = FunPtr &free) is a caf. The IR
  lint checks it (IR-G4).
  |#

  ;; Is the literal l a static atom: one a static con or pap top may
  ;; hold? Every literal is an IR atom (a string is a str, an index in
  ;; the module's strings; a bignat stays a lit), but a label is not
  ;; static (Note [Label atoms]).
  (define (static-lit? l)
    (match l
      [(core:num _ _) #t]
      [(core:bignat _) #t]
      [(core:char _) #t]
      [(core:string _) #t]
      [(core:nulladdr) #t]
      [(core:label _ _) #f]))

  ;; Is the decl d's worker erased: a newtype's, or a unary class's?
  (define (erased-decl? d)
    (match d
      [(core:data _ _ _ _) #f]
      [(core:newtype _ _ _ _ _) #t]
      [(core:class _ _ _ _ _ unary) unary]
      [(core:prim _ _ _) #f]
      [(core:family _ _ _) #f]
      [(core:abstract _ _ _) #f]
      [(core:axiom _ _ _ _) #f]))

  ;;; Top kinds

  #| Note [Top kinds]

  top-kind gives the kind of a top bndr = rhs (Note [Binder kinds] in
  iface.chr). core-iface writes it in the iface, and lowering builds
  each top by it, so the two always agree. GHC's rule is
  mkTopStgRhsCon_maybe (GHC.Stg.Make): a saturated con is static
  data, a lambda a fun, the rest a CAF. A def of a rec is classified
  as a nonrec top is. After peel (lams and casts):
  1. A non-lifted top: rep addr and rhs exactly a string literal is
     unlifted (lowering: string INDEX). Anything else is a bug: GHC
     allows only these (Note [Core top-level string literals]).
  2. A value binder among the peeled ones: fun N, N the arity after
     flattening (a tybndr counts 0, a cobndr 1, an id its rep-width).
  3. (var C) or (app (var C) args), C a con, as many value args as
     REPARGs after the coargs of its existentials (ex-co-count), each
     a static atom, and each one in a strict field a value:
     static_con C. Lowering: con C atoms, var evaluated.
     - An erased C (newtype, unary class) has one arg. When it is a
       var x, or a cast of one, the top is what (var x) is: x = N A
       is static_con A. Else a caf.
     - A field may hold the top itself or another top of its group:
       ys = x : ys is static.
  4. (app (var f) args), f an own fun, 0 < k value args < its Core
     arity, each a static atom: static_pap N, N the rep-width sum of
     the params left. N = 0 (the params left are all of rep (tuple))
     is a caf: the pap would be saturated. Lowering: pap f atoms, var
     evaluated. GHC makes a CAF here. An arg may be a top of the group
     too. Own funs only, by design (D216): the rule takes no
     imported kinds, so p = M.g x is a caf.
  5. Anything else is a caf. Lowering: a thunk, var not evaluated.
     So are aliases ($fC = C:UC @T $cop, unsafeEqualityProof), x = x,
     CAFs of a rec, and a con with an arg that is no static atom.
     A call of an alias in the same module calls its target
     (alias-var; Note [Alias tops] in (vhc backend lower-env)). Its
     kind stays caf.
  Static cycles: every cycle of static tops has a lazy field or a pap
  arg on it, since a strict field needs a value and a top on a strict
  cycle is not one (below). A strict field may still be on a cycle:
  s1 = S 0# pz; pz = f3 s1 (S strict) is a static con and a pap.
  Codegen builds along strict fields first and patches only lazy
  fields at load. A pap needs no patch: it reads its args when called
  (D213 (8)).
  A static atom is a var that is an IR atom (not no-atom-var?: any own
  top, an imported id that is no worker or primop, …), a literal of
  static-lit? (not a label), a coarg, or a cast of one. Not an app (a
  nested con, a type app) nor (##) (a worker). In the IR such an arg needs a
  binding, and a top has no place for one: no hoisting to new tops
  (GHC's wantFloatTop is not ported). So n = TrNameS "x"# is static,
  but $trModule = Module (TrNameS "m"#) (TrNameS "M"#) is a CAF, and
  so is xs = 1 : xs (I# 1# is an app).
  A value, for a strict field, is a literal, a coarg, a cast of a
  value, an imported var that is not lifted, or an own top of kind
  fun, static_con, static_pap or unlifted (value-kind?). An own top
  whose kind is being found is on a strict cycle: not a value, so all
  of the cycle are cafs, whichever top is asked first. An imported
  lifted var is never a value here, by design (D216): with no
  imported kinds, the Core-only iface gives the same kinds.
  The caller gives the facts (top-facts): the cons, the extids, and
  the kinds of its own tops, from its kind memo (memo-own-kind!).
  |#

  ;; What top-kind needs from its caller, as procedures on Core names.
  ;; con: the con whose worker is the name, and its decl, or none.
  ;; ext-kind, ext-rep: an extid's kind and rep, or none. own-kind: an
  ;; own top's kind, or none when the name is no own top or its kind
  ;; is being found (a cycle). own-params: the reps of an own fun's
  ;; value params, in order.
  (define-record-type top-facts
    (fields con ext-kind ext-rep own-kind own-params)
    (sealed #t))

  ;; The iface kind of the own top name of rep, bound to rhs (Note [Top
  ;; kinds]).
  (define (top-kind name rep rhs facts)
    (match rep
      [(core:lifted) (lifted-kind rhs facts)]
      ;; Every other rep: only an addr string is allowed.
      [else
       (match rhs
         [(core:lit (core:string _))
          (if (core:addr? rep)
              iface:unlifted
              (error 'top-kind "string top that is not addr" name))]
         [else (error 'top-kind "non-lifted top that is not a string" name)])]))

  (define (lifted-kind rhs facts)
    (let-values ([(bndrs body) (peel rhs)])
      (if (exists value-bndr? bndrs)
          (iface:make-fun (fold-left (lambda (n b) (+ n (bndr-width b))) 0 bndrs))
          (match body
            [(core:var name) (head-kind name '() facts)]
            [(core:app (core:var name) args)
             (head-kind name (filter (lambda (a) (not (core:tyarg? a))) args) facts)]
            [else iface:caf]))))

  ;; The kind of name applied to the value args vals.
  (define (head-kind name vals facts)
    (let ([c ((top-facts-con facts) name)])
      (if c
          (con-kind name (fst c) (snd c) vals facts)
          (pap-kind name vals facts))))

  ;; The kind of the worker name of the con c (of the decl d) applied
  ;; to vals. The coargs of c's existential cobndrs come first.
  (define (con-kind name c d vals facts)
    (let ([k (ex-co-count c)]
          [repargs (core:con-repargs c)])
      (cond
        [(< (length vals) k) iface:caf]
        [(erased-decl? d) (erased-kind (list-tail vals k) facts)]
        [(not (= (length vals) (+ k (length repargs)))) iface:caf]
        [(not (for-all (lambda (a) (static-atom? a facts)) vals)) iface:caf]
        [(for-all (lambda (a r) (or (not (core:reparg-strict r)) (static-value? a facts)))
                  (list-tail vals k) repargs)
         (iface:make-static_con name)]
        [else iface:caf])))

  ;; An erased worker applied to vals is its one arg: what (var x) is
  ;; when that arg is a var x or a cast of one, else a caf.
  (define (erased-kind vals facts)
    (if (= (length vals) 1)
        (match (uncast (car vals))
          [(core:var x) (head-kind x '() facts)]
          [else iface:caf])
        iface:caf))

  ;; The name the alias top bound to rhs stands for, or none. Under
  ;; type lams and casts (peel, no value binder), an alias is a var, a
  ;; type app of one, or an erased worker applied to an alias (after
  ;; its ex coargs). A con is no target: a = Just is a CAF of an eta
  ;; fun. Every alias is a caf (rule 5 of Note [Top kinds]).
  (define (alias-var rhs facts)
    (let-values ([(bndrs body) (peel rhs)])
      (if (exists value-bndr? bndrs) none (alias-head body facts))))

  (define (alias-head e facts)
    (match (uncast e)
      [(core:var x) (alias-app x '() facts)]
      [(core:app (core:var x) args)
       (alias-app x (filter (lambda (a) (not (core:tyarg? a))) args) facts)]
      [else none]))

  ;; The target of x applied to the value args vals, or none.
  (define (alias-app x vals facts)
    (let ([c ((top-facts-con facts) x)])
      (cond
        [c (let ([k (ex-co-count (fst c))])
             (if (and (erased-decl? (snd c)) (= (length vals) (+ k 1)))
                 (alias-head (list-ref vals k) facts)
                 none))]
        [(null? vals) (some x)]
        [else none])))

  ;; The kind of name applied to vals when name is no con: a static
  ;; pap of an own fun, else a caf.
  (define (pap-kind name vals facts)
    (let ([k (if (null? vals) none ((top-facts-own-kind facts) name))])
      (if (and k (iface:fun? k) (for-all (lambda (a) (static-atom? a facts)) vals))
          (let ([ps ((top-facts-own-params facts) name)]
                [n (length vals)])
            (if (< n (length ps))
                (let ([w (fold-left (lambda (acc r) (+ acc (rep-width r))) 0
                                    (list-tail ps n))])
                  (if (> w 0) (iface:make-static_pap w) iface:caf))
                iface:caf))
          iface:caf)))

  (define (static-atom? e facts)
    (match e
      [(core:var name)
       (not (no-atom-var? name (some? ((top-facts-con facts) name))
                          ((top-facts-ext-kind facts) name)))]
      [(core:lit l) (static-lit? l)]
      [(core:coarg _) #t]
      [(core:cast inner _) (static-atom? inner facts)]
      [else #f]))

  ;; Is the atom e a value, so it may go in a strict field?
  (define (static-value? e facts)
    (match e
      [(core:lit _) #t]
      [(core:coarg _) #t]
      [(core:cast inner _) (static-value? inner facts)]
      [(core:var name)
       (let ([r ((top-facts-ext-rep facts) name)])
         (if r
             (not (core:lifted? r))
             (let ([k ((top-facts-own-kind facts) name)])
               (and k (value-kind? k)))))]
      [else #f]))

  ;; Is a top of kind k a value: is its var evaluated in the IR?
  (define (value-kind? k)
    (match k
      [(iface:fun _) #t]
      [(iface:static_con _) #t]
      [(iface:caf) #f]
      [(iface:static_pap _) #t]
      [(iface:unlifted) #t]))

  ;; The kinds of a caller's own tops, found once: the kinds found so
  ;; far by symbol, and the tops whose kind is being found (a set, so a
  ;; cycle stops). core-iface and lower-env keep one each.
  (define-record-type kind-memo
    (fields kinds busy)
    (sealed #t))

  (define (new-kind-memo)
    (make-kind-memo (make-eq-hashtable) (make-eq-hashtable)))

  ;; top-kind of the own top name, found once.
  (define (memo-kind! memo name rep rhs facts)
    (let ([sym (top-symbol name)])
      (cond
        [(hashtable-lookup (kind-memo-kinds memo) sym) => (lambda (k) k)]
        [else
         (hashtable-set! (kind-memo-busy memo) sym #t)
         (let ([k (top-kind name rep rhs facts)])
           (hashtable-delete! (kind-memo-busy memo) sym)
           (hashtable-set! (kind-memo-kinds memo) sym k)
           k)])))

  ;; memo-kind!, or none when the kind of name is being found: it is on
  ;; a cycle (Note [Top kinds]). What a caller's own-kind fact gives.
  (define (memo-own-kind! memo name rep rhs facts)
    (if (hashtable-contains? (kind-memo-busy memo) (top-symbol name))
        none
        (some (memo-kind! memo name rep rhs facts))))

  ;; The reps of the value params of rhs, a lambda after peel ('() if
  ;; it is none).
  (define (param-reps rhs)
    (let-values ([(bndrs body) (peel rhs)])
      (map bndr-rep (filter value-bndr? bndrs))))

  ;; The rep of a value binder. A cobndr is zero-width.
  (define (bndr-rep b)
    (match b
      [(core:id _ _ rep _) rep]
      [(core:cobndr _ _) core:zero]
      [(core:tybndr name _) (error 'bndr-rep "type binder" name)]))

  ;; The binders of the lams at the top of e, through casts, and what
  ;; is left (GHC's manifestArity looks through the same).
  (define (peel e)
    (match e
      [(core:lam bndrs body)
       (let-values ([(more rest) (peel body)])
         (values (append bndrs more) rest))]
      [(core:cast inner _) (peel inner)]
      [else (values '() e)]))

  ;; An id or a cobndr: a binder that is a parameter after erasure.
  (define (value-bndr? b)
    (match b
      [(core:id _ _ _ _) #t]
      [(core:cobndr _ _) #t]
      [(core:tybndr _ _) #f]))

  ;; How many parameters b is after flattening.
  (define (bndr-width b)
    (match b
      [(core:id _ _ rep _) (rep-width rep)]
      [(core:cobndr _ _) 1]
      [(core:tybndr _ _) 0]))

  ;; e without the casts around it.
  (define (uncast e)
    (match e
      [(core:cast inner _) (uncast inner)]
      [else e]))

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
