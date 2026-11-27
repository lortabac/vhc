;;; The environment of lowering (spec §7.3): what (vhc backend lower)
;;; looks up about names. Tables built once per module, the local
;;; scope and the fresh-name counter of the current entry. No lowering
;;; logic here.
(library (vhc backend lower-env)
  (export
    ;; The env
    make-lower-env
    ;; Names
    lookup-con lookup-ext extinfo-kind lookup-top topinfo-var selector-class
    lookup-prim-head tycon-decl no-atom-name? fwrapper-label? unboxed-worker
    ;; Strings (Note [String table])
    string-index collected-strings
    ;; Errors
    unsupported-m2
    ;; Locals of the current entry
    begin-entry! bind-local! bind-id! bind-local-fun! unbind-local! var-of how-of
    param-reps-of fresh! bind-tyvars! unbind-tyvars!
    ;; Reps from Core types
    type-of inst-reps type-rep
    ;; Core helpers
    peel value-bndr? bndr-name bndr-rep max-bndr-serial
    ;; Constructors and own tops
    conref-con conref-decl con-arity con-strict? con-arg-reps con-rep erased-con?
    con-box? con-ex-cos unary-op?
    topinfo-how topinfo-param-reps topinfo-static?)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc backend names) top-symbol)
          (only (vhc backend rep) box-con? ex-co-count no-atom-var? atom-lit? flat-reps
                sum-slot-reps)
          (only (vhc backend primops) lookup-primop lookup-pseudoop)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types ir) ir:)
          (prefix (ychr ground-types lower) lower:))

  #| Note [Imported functions are unknown until S04]

  Lowering knows the arity of its own top-level lambdas, not of
  imported ones: that needs the .vbi of the other module (its fun N
  binders), and S04.T06 reads them. Until then an imported id is
  unknown: a call of it is an apply, and its var is not evaluated
  when lifted. So dumps look pessimistic for now.

  imported-arity is the hook: S04.T06 fills it, and how-of and var-of
  then answer known_fun and evaluated for those names. It must give
  their param reps too: param-reps-of raises on them until then. An
  imported CAF stays unknown and not evaluated.

  known_fun counts Core params, one rep each (a tuple param is one),
  as own tops and local lambdas do. The iface's fun N counts flattened
  params (rep-width). So the hook turns N into Core params: walk the
  TYPE's arrows, summing the rep-width of each, until the sum is N.
  core-param-reps in (vhc backend lower) does this walk for let-bound
  eta funs.
  |#

  #| Note [Reps from types]

  Erased Core has no rep on an arg, only on binders. When the callee
  is not a known fun, the reps of its params come from its TYPE: a
  local id's, an own top's or an extid's. inst-reps walks the spine
  (foralls, arrows) and type-rep takes the rep of each param type
  from its kind (TYPE or CONSTRAINT of a RuntimeRep, as kind-rep in
  (vhc core lint)):
  - an arrow is lifted; a forall over a type binder has its body's
    rep, a forall over a coercion binder is lifted (a function of a
    zero-width arg: GHC's Note [Weird typing rule for ForAllTy]);
  - a tcon has its decl's kind (tycons, by name);
  - a tv has its binder's kind: a forall on the way, or a type lam
    around the code (bind-tyvars!);
  - a tapp has the result of its fn's kind. A tcon with fewer args
    than TCBs has an arrow kind: one arrow per missing anon TCB, over
    the decl's kind (Maybe is Type -> Type). A missing named TCB gives
    none: the kind may depend on it.

  Substitution: the app's type args instantiate the TYPE's foralls,
  and a tcon's args its TCB binders. So raise# @l @IntRep @a @Int#
  has an int result, and Tuple2# of (TupleRep '[]) and BoxedRep
  Lifted is (tuple zero lifted). No type is rewritten. A scope is a
  list of entries (tv-entry), innermost first: a binder, maybe with the
  type it stands for and the scope that type was written in. A tv is
  looked up there, and its type read in its own scope. Extid TYPEs
  reuse small serials, so rewriting could capture a type var of the
  code; lookup can't. '() is the code's scope: there a tv is a type
  lam binder (env-tyvars).

  con-rep does not use it: it reads the decl's kind alone, so a con
  of a levity-polymorphic data type stays unsupported in M2.

  TupleRep of a list is a tuple, '[] is zero (spec §6.1). SumRep of a
  list is a sum: its slots from the alternatives' flat reps
  (sum-slot-reps in (vhc backend rep), GHC's ubxSumRepType). Still
  none: a type family of kind TYPE r, a type var of no known kind.
  |#

  #| Note [Fresh names]

  Lowering makes binders that Core does not have (ANF temporaries,
  tail-force binders, eta parameters). They are l names. The reader
  gives the entry's own binders the serials 0 … k-1 (Note [Local
  serials] in (vhc core read)), so begin-entry! finds the largest
  serial of the entry's expression binders (lam, let, case and alt
  binders) and fresh! counts on from there. So serials stay unique in
  the entry and local-symbol stays injective. Binders inside types
  and unfoldings are not looked at: erasure drops them, so they
  can't reach the IR, and a fresh name with the same serial is fine.
  |#

  ;;; The env

  ;; One per module. cons: the constructors by worker symbol (conref).
  ;; exts: the extids by symbol (extinfo). tops: the own top-level
  ;; binders by symbol (topinfo). imported-arity: see Note [Imported
  ;; functions are unknown until S04]. scope: the l binders in scope,
  ;; a vector by serial of opt(local). serial: the next fresh serial
  ;; (Note [Fresh names]).
  ;; tycons: the tycon decls by symbol (tycon). tyvars: the type lam
  ;; binders in scope, by serial (Note [Reps from types]). dictsels:
  ;; the class of each own class-op selector, by symbol (its dictsel
  ;; mark). classes: the UNARY flag of each class decl, by symbol.
  ;; decls: the decl of each tycon, by symbol. wrappers: the labels of
  ;; the fwrapper entries. strings: the index of each string literal, by
  ;; its bytes; string-list: the literals, last first (Note [String
  ;; table]).
  (define-record-type env
    (fields unit module cons exts tops imported-arity tycons
            (mutable scope) (mutable serial) (mutable tyvars) dictsels classes
            decls wrappers strings (mutable string-list))
    (sealed #t))

  ;; A tycon: its TCBs, and its kind after them.
  (define-record-type tycon
    (fields tcbs kind)
    (sealed #t))

  ;; A constructor: the con and its decl.
  (define-record-type conref
    (fields con decl)
    (sealed #t))

  ;; An extid: the var of a use, its kind and its TYPE.
  (define-record-type extinfo
    (fields var kind type)
    (sealed #t))

  ;; An own top-level binder: the var of a use, how it is bound, the
  ;; reps of its value parameters when it is a lambda ('() if not), its
  ;; TYPE, and static?: a static con (Note [Static tops]).
  (define-record-type topinfo
    (fields var how param-reps type static?)
    (sealed #t))

  ;; An l binder in scope. param-reps: as in topinfo. type: the id's
  ;; TYPE, when known.
  (define-record-type local
    (fields var how param-reps type)
    (sealed #t))

  ;; The env of the module v.
  (define (make-lower-env v)
    (let* ([h (cf:vcore-header v)]
           [env (make-env (core:header-unit h) (core:header-module h)
                          (make-eq-hashtable) (make-eq-hashtable) (make-eq-hashtable)
                          (make-eq-hashtable) (make-eq-hashtable) (make-vector 0 none) 0
                          (make-eqv-hashtable) (make-eq-hashtable) (make-eq-hashtable)
                          (make-eq-hashtable)
                          (map core:fwrapper-label (cf:vcore-fwrappers v))
                          (make-hashtable equal-hash equal?) '())])
      (for-each (lambda (d) (add-decl! env d)) (cf:vcore-decls v))
      (for-each (lambda (x) (add-decl! env (core:extdecl-decl x))) (cf:vcore-extdecls v))
      (for-each (lambda (x) (add-ext! env x)) (cf:vcore-extids v))
      (for-each (lambda (x) (add-dictsel! env x)) (cf:vcore-dictsels v))
      (let ([rhss (make-eq-hashtable)])
        (for-each (lambda (b) (add-tops! env rhss b)) (cf:vcore-binds v))
        (mark-static-tops! env rhss))
      (for-each (lambda (b) (intern-bind! env b)) (cf:vcore-binds v))
      env))

  ;;; Constructors and tycons

  (define (add-decl! env d)
    (add-cons! env d)
    (match d
      [(core:class name _ _ _ _ unary)
       (hashtable-set! (env-classes env) (top-symbol name) unary)]
      [else (void)])
    (let ([t (decl-tycon d)])
      (when t
        (hashtable-set! (env-tycons env) (top-symbol (fst t)) (snd t))
        (hashtable-set! (env-decls env) (top-symbol (fst t)) d))))

  ;; The name and tycon of a decl that has a kind.
  (define (decl-tycon d)
    (let ([mk (lambda (name tcbs kind)
                (some (pair name (make-tycon tcbs kind))))])
      (match d
        [(core:data name tcbs kind _) (mk name tcbs kind)]
        [(core:newtype name tcbs kind _ _) (mk name tcbs kind)]
        [(core:class name tcbs kind _ _ _) (mk name tcbs kind)]
        [(core:prim name tcbs kind) (mk name tcbs kind)]
        [(core:family name tcbs kind) (mk name tcbs kind)]
        [(core:abstract name tcbs kind) (mk name tcbs kind)]
        [(core:axiom _ _ _ _) none])))

  (define (add-cons! env d)
    (for-each (lambda (c)
                (let ([w (core:con-worker c)])
                  (match w
                    [(core:e _ _ _)
                     (hashtable-set! (env-cons env) (top-symbol w) (make-conref c d))]
                    [(core:l _ _) (error 'add-cons! "worker with an l name" c)])))
              (decl-cons d)))

  ;; The constructors of a decl.
  (define (decl-cons d)
    (match d
      [(core:data _ _ _ cs) cs]
      [(core:newtype _ _ _ con _) (list con)]
      [(core:class _ _ _ _ con _) (list con)]
      [(core:prim _ _ _) '()]
      [(core:family _ _ _) '()]
      [(core:abstract _ _ _) '()]
      [(core:axiom _ _ _ _) '()]))

  ;; The rep of a saturated con of cr: from its decl's kind (lifted,
  ;; or unlifted for an UnliftedDatatypes type), none when unknown.
  (define (con-rep cr)
    (match (conref-decl cr)
      [(core:data _ _ kind _) (kind-rep '() kind)]
      [(core:newtype _ _ kind _ _) (kind-rep '() kind)]
      [(core:class _ _ kind _ _ _) (kind-rep '() kind)]
      [(core:prim _ _ _) none]
      [(core:family _ _ _) none]
      [(core:abstract _ _ _) none]
      [(core:axiom _ _ _ _) none]))

  ;; The decl of the tycon name, or none.
  (define (tycon-decl env name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (env-decls env) (top-symbol name))]
      [(core:l _ _) none]))

  ;; The constructor whose worker is name, or none.
  (define (lookup-con env name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (env-cons env) (top-symbol name))]
      [(core:l _ _) none]))

  ;; How many value args the worker of cr takes: its REPARGs.
  (define (con-arity cr)
    (length (core:con-repargs (conref-con cr))))

  ;; Is the k-th REPARG (from 0) of cr strict?
  (define (con-strict? cr k)
    (core:reparg-strict (list-ref (core:con-repargs (conref-con cr)) k)))

  ;; The reps of cr's REPARGs, in order.
  (define (con-arg-reps cr)
    (map core:reparg-rep (core:con-repargs (conref-con cr))))

  ;;; Externals and own tops

  (define (add-ext! env x)
    (let ([rep (core:extid-rep x)])
      (hashtable-set! (env-exts env) (top-symbol (core:extid-name x))
                      (make-extinfo (ir:make-var (core:extid-name x) rep
                                                 (not (core:lifted? rep)))
                                    (core:extid-kind x)
                                    (core:extid-type x)))))

  ;; The extid called name, or none.
  (define (lookup-ext env name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (env-exts env) (top-symbol name))]
      [(core:l _ _) none]))

  (define (add-dictsel! env x)
    (match x
      [(core:dictsel name cls _)
       (hashtable-set! (env-dictsels env) (top-symbol name) cls)]))

  ;; The lower:head of name, or none. A head is what lowering builds
  ;; itself instead of a call:
  ;; - an extid of kind primop: its table entry. One with no entry is
  ;;   a SIMD op, unsupported in M2 (D162);
  ;; - another id of ghc-internal's GHC.Internal.Prim: its pseudoop
  ;;   entry. One with none is a bug (leftSection, rightSection: GHC
  ;;   inlines them);
  ;; - unsafeCoerce#.
  (define (lookup-prim-head env name)
    (let ([x (lookup-ext env name)])
      (match name
        [(core:e u m occ)
         (cond
           [(and x (core:primop? (extinfo-kind x)))
            (let ([op (lookup-primop occ)])
              (if op
                  (some (lower:make-primop op))
                  (unsupported-m2 (string-append "vector primop " occ) name)))]
           [(not (string=? u "ghc-internal")) none]
           [(string=? m "GHC.Internal.Prim")
            (let ([op (lookup-pseudoop occ)])
              (if op
                  (some (lower:make-pseudo op))
                  (error 'lookup-prim-head "GHC.Internal.Prim id with no pseudoop"
                         name)))]
           [(and (string=? m "GHC.Internal.Unsafe.Coerce") (string=? occ "unsafeCoerce#"))
            (some lower:unsafe_coerce)]
           [else none])]
        [(core:l _ _) none])))

  ;; The class of the own class-op selector name (its dictsel mark), or
  ;; none for any other name.
  (define (selector-class env name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (env-dictsels env) (top-symbol name))]
      [(core:l _ _) none]))

  ;; The ubx of name when it is an unboxed worker: an extid of kind
  ;; worker with no con, whose TYPE's result (after the foralls and
  ;; arrows) is a tcon with a prim decl. Its kind tells a tuple
  ;; (TupleRep) from a sum (SumRep). Else none. (##) is a tuple of
  ;; arity 0.
  (define (unboxed-worker env name)
    (let ([x (lookup-ext env name)])
      (if (and x (core:worker? (extinfo-kind x)) (not (lookup-con env name)))
          (let-values ([(n res) (spine (extinfo-type x))])
            (match res
              [(core:tcon tc args)
               (cond
                 [(tycon-decl env tc)
                  => (lambda (d) (prim-ubx d n (extinfo-type x) args))]
                 [else none])]
              [else none]))
          none)))

  ;; The ubx of a worker of arity n and TYPE ty whose result is the
  ;; tycon of the decl d applied to args.
  (define (prim-ubx d n ty args)
    (match d
      [(core:prim _ tcbs kind)
       (cond
         [(kind-rep-name kind)
          => (lambda (rr)
               (cond
                 [(string=? rr "TupleRep") (some (lower:make-utuple n))]
                 [(string=? rr "SumRep") (some (lower:make-usum (sum-tag ty tcbs args)))]
                 [else none]))]
         [else none])]
      [else none]))

  ;; The tag of a sum worker of TYPE ty (GHC's dataConTag, from 1). Its
  ;; result tycon, of TCBs tcbs, has args: the reps, then one type per
  ;; alternative (an anon TCB). The tag is where its arg's type is
  ;; among those.
  (define (sum-tag ty tcbs args)
    (let* ([k (length (filter (lambda (t) (core:anon? (core:tcb-vis t))) tcbs))]
           [alts (list-tail args (- (length args) k))]
           [a (first-arg ty)])
      (let loop ([ts alts] [i 1])
        (cond
          [(null? ts) (error 'sum-tag "sum worker whose arg is no alternative" ty)]
          [(same-tv? a (car ts)) i]
          [else (loop (cdr ts) (+ i 1))]))))

  ;; The type of the first arrow's arg of ty, after the foralls.
  (define (first-arg ty)
    (match ty
      [(core:forall _ _ body) (first-arg body)]
      [(core:arrow _ _ arg _) arg]
      [(core:tv _) (error 'first-arg "sum worker of no arrow" ty)]
      [(core:tapp _ _) (error 'first-arg "sum worker of no arrow" ty)]
      [(core:tcon _ _) (error 'first-arg "sum worker of no arrow" ty)]
      [(core:tprom _ _) (error 'first-arg "sum worker of no arrow" ty)]
      [(core:tnum _) (error 'first-arg "sum worker of no arrow" ty)]
      [(core:tstr _) (error 'first-arg "sum worker of no arrow" ty)]
      [(core:tchar _) (error 'first-arg "sum worker of no arrow" ty)]
      [(core:tcast _ _) (error 'first-arg "sum worker of no arrow" ty)]
      [(core:tco _) (error 'first-arg "sum worker of no arrow" ty)]))

  ;; Are a and b the same type var?
  (define (same-tv? a b)
    (match a
      [(core:tv n)
       (match b
         [(core:tv m) (same-name? n m)]
         [else #f])]
      [else #f]))

  ;; How many arrows ty has after its foralls, and the type they give.
  (define (spine ty)
    (match ty
      [(core:forall _ _ body) (spine body)]
      [(core:arrow _ _ _ res)
       (let-values ([(n r) (spine res)])
         (values (+ n 1) r))]
      [else (values 0 ty)]))

  ;; The occ of the RuntimeRep con of a kind TYPE (tprom C …), or none.
  (define (kind-rep-name kind)
    (match kind
      [(core:tcon k (cons (core:tprom c _) ()))
       (if (ghc-name? k "GHC.Internal.Prim" "TYPE")
           (match c
             [(core:e _ _ occ) (some occ)]
             [(core:l _ _) none])
           none)]
      [else none]))

  ;;; Unary class ops (Note [Unary class ops])

  #| Note [Unary class ops]

  A class op of a unary class (UNARY #t) is erased with the class's
  worker (GHC's UCM1): applied to a dictionary it is the dictionary.
  So lowering must know these ops:
  - an own op has a dictsel mark (selector-class), and its class is
    an own class decl;
  - an imported op is an extid of kind classop. Its class is the tcon
    of the first arrow's arg in its TYPE, after the foralls (a ct
    arrow for a method, cc for a superclass). Its decl is an extdecl.
  An imported op whose class has no decl raises, but only when it is
  asked about (an applied op): a reader fixture may list such an
  extid and never use it.
  |#

  ;; Is name a class op of a unary class? Raises for a class op whose
  ;; class is not known.
  (define (unary-op? env name)
    (let ([own (selector-class env name)]
          [x (lookup-ext env name)])
      (cond
        [own (class-unary? env own name)]
        [(not x) #f]
        [(not (core:classop? (extinfo-kind x))) #f]
        [else
         (let ([c (op-class (extinfo-type x))])
           (if c
               (class-unary? env c name)
               (error 'unary-op? "class op with no class in its TYPE" name)))])))

  ;; The UNARY flag of the class cls, op one of its ops.
  (define (class-unary? env cls op)
    (let ([t (env-classes env)]
          [sym (top-symbol cls)])
      ;; hashtable-ref, not hashtable-lookup: the values are bools.
      (if (hashtable-contains? t sym)
          (hashtable-ref t sym #f)
          (error 'class-unary? "class op of a class with no decl" op))))

  ;; The class of a class op of TYPE ty: the tcon its first arrow
  ;; takes, after the foralls. Else none.
  (define (op-class ty)
    (match ty
      [(core:forall b _ body)
       (match b
         [(core:tybndr _ _) (op-class body)]
         [(core:cobndr _ _) none]
         [(core:id _ _ _ _) none])]
      [(core:arrow _ _ (core:tcon c _) _) (some c)]
      [else none]))

  ;; rhss: the rhs of each own top, by symbol, for mark-static-tops!.
  ;; Only nonrec tops go there: a top rec of non-lambdas is S03.T06b's.
  (define (add-tops! env rhss b)
    (match b
      [(core:nonrec bndr rhs)
       (add-top! env bndr rhs)
       (hashtable-set! rhss (top-symbol (bndr-name bndr)) rhs)]
      [(core:rec defs)
       (for-each (lambda (d)
                   (match d
                     [(core:def bndr rhs) (add-top! env bndr rhs)]))
                 defs)]))

  ;; Records bndr = rhs. A lambda, after peel, is a known_fun of its
  ;; value binders: an id or a cobndr counts 1 (D29). Its var is
  ;; evaluated. Anything else is unknown, evaluated only when not
  ;; lifted (mark-static-tops! may set it later).
  (define (add-top! env bndr rhs)
    (match bndr
      [(core:id name ty rep _)
       (let-values ([(bndrs body) (peel rhs)])
         (let* ([params (filter value-bndr? bndrs)]
                [fun? (pair? params)]
                [how (if fun? (lower:make-known_fun (length params)) lower:unknown)]
                [v (ir:make-var name rep (or fun? (not (core:lifted? rep))))])
           (hashtable-set! (env-tops env) (top-symbol name)
                           (make-topinfo v how (map bndr-rep params) ty #f))))]
      [(core:tybndr name _) (error 'add-top! "top-level type binder" name)]
      [(core:cobndr name _) (error 'add-top! "top-level coercion binder" name)]))

  ;; The rep of a value binder. A cobndr is zero-width.
  (define (bndr-rep b)
    (match b
      [(core:id _ _ rep _) rep]
      [(core:cobndr _ _) core:zero]
      [(core:tybndr name _) (error 'bndr-rep "type binder" name)]))

  ;; The own top-level binder called name, or none.
  (define (lookup-top env name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (env-tops env) (top-symbol name))]
      [(core:l _ _) none]))

  ;;; Static tops (Note [Static tops])

  #| Note [Static tops]

  A top that is a saturated con of atoms is static data: a con top,
  and its var is evaluated. The rule is D195's, as (vhc backend
  core-iface) has it, so the IR and the provisional iface agree. The
  rhs after peel is (var C) or (app (var C) args):
  - C is a con. An erased one (newtype, unary class) has one arg, a
    var or a cast of one, and the top is what that var is: a static
    con of no args, as in core-iface's con-kind. So x = N A is con A.
  - else as many value args as REPARGs, each an atom: a var that is
    an IR atom (not no-atom-var? of (vhc backend rep): no worker,
    primop, …), a literal that is an IR atom (atom-lit? there; only
    a label is not), a coarg, a cast of one;
  - an atom in a strict field is a value: a literal, a coarg, a
    non-lifted var, an own fun or static top. A top on a strict cycle
    (itself included) is not static.
  A nullary con is no atom in the IR (no use names a worker), nor is
  a primop (an eta fun), so as an arg it needs a binding, and a top
  has no place for one. So a con with such an arg is a thunk, and
  core-iface says caf too. No hoisting of such args to tops of their
  own (GHC's wantFloatTop is not ported). So n = TrNameS "x"# is a
  con, but $trModule = Module (TrNameS "m"#) (TrNameS "M"#) is a CAF.
  (##) is a worker too, so it is no atom here, though lowering makes
  it the atom void elsewhere. So x = K (##) is a caf on both sides.
  |#

  ;; Finding the static tops: the rhss by symbol, the answers so far,
  ;; and the tops being looked at (so a cycle stops).
  (define-record-type statics
    (fields rhss done busy)
    (sealed #t))

  ;; Marks the own tops that are static cons: static? and evaluated.
  ;; The answer does not depend on the order the tops are looked at.
  (define (mark-static-tops! env rhss)
    (let ([st (make-statics rhss (make-eq-hashtable) (make-eq-hashtable))])
      (vector-for-each (lambda (sym)
                         (when (static-top? env st sym)
                           (set-static-top! env sym)))
                       (hashtable-keys rhss))))

  ;; Marks the top sym static. static-top? said yes, so it is a top.
  (define (set-static-top! env sym)
    (let ([t (hashtable-lookup (env-tops env) sym)])
      (assert t)
      (hashtable-set! (env-tops env) sym
                      (make-topinfo (ir:var-with-evaluated (topinfo-var t) #t)
                                    (topinfo-how t) (topinfo-param-reps t)
                                    (topinfo-type t) #t))))

  ;; Is the top sym a static con? Found once. A busy top is on a cycle.
  (define (static-top? env st sym)
    (cond
      ;; hashtable-ref, not hashtable-lookup: the values are bools, and
      ;; the test above says sym is there.
      [(hashtable-contains? (statics-done st) sym)
       (hashtable-ref (statics-done st) sym #f)]
      [(hashtable-contains? (statics-busy st) sym) #f]
      [else
       (hashtable-set! (statics-busy st) sym #t)
       (let ([s? (static-rhs? env st sym)])
         (hashtable-delete! (statics-busy st) sym)
         (hashtable-set! (statics-done st) sym s?)
         s?)]))

  (define (static-rhs? env st sym)
    (let ([rhs (hashtable-lookup (statics-rhss st) sym)]
          [t (hashtable-lookup (env-tops env) sym)])
      (cond
        [(not rhs) #f]
        [(not t) #f]
        [(not (core:lifted? (ir:var-rep (topinfo-var t)))) #f]
        [else
         (let-values ([(bndrs body) (peel rhs)])
           (and (not (exists value-bndr? bndrs))
                (match body
                  [(core:var name) (static-con-app? env st name '())]
                  [(core:app (core:var name) args) (static-con-app? env st name args)]
                  [else #f])))])))

  ;; Is name applied to args a static con? The coargs of the con's
  ;; existential cobndrs come first and are skipped (con-ex-cos).
  (define (static-con-app? env st name args)
    (let ([cr (lookup-con env name)]
          [all (filter (lambda (a) (not (core:tyarg? a))) args)])
      (cond
        [(not cr) #f]
        [(erased-con? cr)
         (and (= (length all) 1)
              (match (uncast (car all))
                [(core:var n) (static-con-app? env st n '())]
                [else #f]))]
        [else
         (and (>= (length all) (con-ex-cos cr))
              (static-con-vals? env st cr (list-tail all (con-ex-cos cr))))])))

  ;; e without the casts around it.
  (define (uncast e)
    (match e
      [(core:cast inner _) (uncast inner)]
      [else e]))

  ;; static-con-app? of cr applied to the value args vals, its ex
  ;; coargs gone.
  (define (static-con-vals? env st cr vals)
    (and (= (length vals) (con-arity cr))
         (for-all (lambda (a) (static-atom? env a)) vals)
         (strict-values? env st vals (core:con-repargs (conref-con cr)))))

  (define (static-atom? env e)
    (match e
      [(core:var name) (not (no-atom-name? env name))]
      [(core:lit l) (atom-lit? l)]
      [(core:coarg _) #t]
      [(core:cast inner _) (static-atom? env inner)]
      [else #f]))

  ;; Is each arg in a strict field (args and repargs side by side) a
  ;; value?
  (define (strict-values? env st args repargs)
    (cond
      [(or (null? args) (null? repargs)) #t]
      [(and (core:reparg-strict (car repargs))
            (not (static-value? env st (car args))))
       #f]
      [else (strict-values? env st (cdr args) (cdr repargs))]))

  (define (static-value? env st e)
    (match e
      [(core:lit _) #t]
      [(core:coarg _) #t]
      [(core:cast inner _) (static-value? env st inner)]
      [(core:var name)
       (let ([t (lookup-top env name)]
             [x (lookup-ext env name)])
         (cond
           [t (or (not (core:lifted? (ir:var-rep (topinfo-var t))))
                  (lower:known_fun? (topinfo-how t))
                  (static-top? env st (top-symbol name)))]
           [x (not (core:lifted? (ir:var-rep (extinfo-var x))))]
           [else #f]))]
      [else #f]))

  ;; Is label the label of an fwrapper entry (a foreign import
  ;; wrapper's stub)?
  (define (fwrapper-label? env label)
    (some? (memp (lambda (w) (string=? w label)) (env-wrappers env))))

  ;; Raises "unsupported in M2: WHAT", x the irritant: what no M2 task
  ;; lowers (Note [Unsupported until] in (vhc backend lower)). The who
  ;; is 'lower, as for the other lowering raises.
  (define (unsupported-m2 what x)
    (error 'lower (string-append "unsupported in M2: " what) x))

  ;; Is a use of name no IR atom (no-atom-var? in (vhc backend rep):
  ;; a worker, a primop, …)?
  (define (no-atom-name? env name)
    (let ([x (lookup-ext env name)])
      (no-atom-var? name (some? (lookup-con env name)) (and x (some (extinfo-kind x))))))

  ;; How many value args of cr's worker fill the cobndrs among its
  ;; existentials (ex-co-count in (vhc backend rep)).
  (define (con-ex-cos cr)
    (ex-co-count (conref-con cr)))

  ;; Is cr a transparent box (box-con? in (vhc backend rep))?
  (define (con-box? cr)
    (box-con? (conref-decl cr) (conref-con cr)))

  ;; Is cr's worker erased: a newtype's, or a unary class's?
  (define (erased-con? cr)
    (match (conref-decl cr)
      [(core:data _ _ _ _) #f]
      [(core:newtype _ _ _ _ _) #t]
      [(core:class _ _ _ _ _ unary) unary]
      [(core:prim _ _ _) #f]
      [(core:family _ _ _) #f]
      [(core:abstract _ _ _) #f]
      [(core:axiom _ _ _ _) #f]))

  ;;; Strings

  #| Note [String table]

  The module's strings (ir.chr Note [Strings]) are built here, once,
  before any entry is lowered. intern-bind! walks each entry in file
  order, each expr in pre-order, left to right, and gives each new
  bytevector the next index. Same bytes, same index. So the order is
  Core's and does not depend on the order lowering looks at things.
  Types, binder infos (unfoldings) and alits are not walked: they
  never reach the IR (a string alit is unsupported in M2).

  Lowering may drop dead code (a default next to a box acon), so an
  entry may be unused. That is fine.
  |#

  (define (intern-bind! env b)
    (match b
      [(core:nonrec _ rhs) (intern-expr! env rhs)]
      [(core:rec defs) (for-each (lambda (d) (intern-expr! env (core:def-rhs d))) defs)]))

  (define (intern-expr! env e)
    (match e
      [(core:var _) (void)]
      [(core:lit l) (intern-lit! env l)]
      [(core:app fn args)
       (intern-expr! env fn)
       (for-each (lambda (a) (intern-expr! env a)) args)]
      [(core:lam _ body) (intern-expr! env body)]
      [(core:let b body)
       (intern-bind! env b)
       (intern-expr! env body)]
      [(core:case scrut _ _ alts)
       (intern-expr! env scrut)
       (for-each (lambda (a) (intern-expr! env (core:alt-rhs a))) alts)]
      [(core:cast inner _) (intern-expr! env inner)]
      [(core:tyarg _) (void)]
      [(core:coarg _) (void)]
      [(core:fcall _ _ _ _ _) (void)]))

  (define (intern-lit! env l)
    (match l
      [(core:string bv)
       (let ([t (env-strings env)])
         (unless (hashtable-contains? t bv)
           (hashtable-set! t bv (hashtable-size t))
           (env-string-list-set! env (cons bv (env-string-list env)))))]
      [(core:num _ _) (void)]
      [(core:bignat _) (void)]
      [(core:char _) (void)]
      [(core:nulladdr) (void)]
      [(core:label _ _) (void)]))

  ;; The index of the string literal bv in the module's strings.
  (define (string-index env bv)
    (or (hashtable-lookup (env-strings env) bv)
        (error 'string-index "string literal not in the table" bv)))

  ;; The module's strings, in index order.
  (define (collected-strings env)
    (reverse (env-string-list env)))

  ;;; Locals of the current entry

  ;; Starts lowering the entry b: no local in scope, fresh serials
  ;; above the entry's own (Note [Fresh names]).
  (define (begin-entry! env b)
    (let ([top (match b
                 [(core:nonrec _ rhs) (max-bndr-serial rhs)]
                 [(core:rec defs)
                  (fold-left (lambda (n d) (max n (max-bndr-serial (core:def-rhs d))))
                             -1
                             defs)])])
      (env-scope-set! env (make-vector (+ top 1) none))
      (env-tyvars-set! env (make-eqv-hashtable))
      (env-serial-set! env (+ top 1))))

  ;; Puts the l var v in scope, bound as how.
  (define (bind-local! env v how)
    (put-local! env (make-local v how '() none)))

  ;; Puts v, the var of the value binder b, in scope as how. An id
  ;; keeps its TYPE (Note [Reps from types]).
  (define (bind-id! env b v how)
    (put-local! env (make-local v how '() (bndr-type b))))

  ;; The TYPE of a value binder: an id's, none for a cobndr.
  (define (bndr-type b)
    (match b
      [(core:id _ ty _ _) (some ty)]
      [(core:cobndr _ _) none]
      [(core:tybndr name _) (error 'bndr-type "type binder" name)]))

  ;; Puts v, the var of the binder b of a local lambda, in scope. reps:
  ;; the reps of its value params. b keeps its TYPE, for the extra args
  ;; of an over-application.
  (define (bind-local-fun! env b v reps)
    (put-local! env (make-local v (lower:make-known_fun (length reps)) reps
                                (bndr-type b))))

  (define (put-local! env x)
    (let* ([v (local-var x)]
           [serial (local-serial (ir:var-name v))])
      (ensure-room! env serial)
      (when (some? (vector-ref (env-scope env) serial))
        (error 'put-local! "serial already bound" v))
      (vector-set! (env-scope env) serial (some x))))

  ;; Takes the l var v out of scope.
  (define (unbind-local! env v)
    (vector-set! (env-scope env) (local-serial (ir:var-name v)) none))

  (define (local-serial name)
    (match name
      [(core:l _ serial) serial]
      [(core:e _ _ _) (error 'local-serial "not an l name" name)]))

  ;; Grows the scope vector so that slot serial fits.
  (define (ensure-room! env serial)
    (let* ([vec (env-scope env)]
           [len (vector-length vec)])
      (when (>= serial len)
        (let ([w (make-vector (max (* 2 len) (+ serial 1)) none)])
          (let loop ([i 0])
            (when (< i len)
              (vector-set! w i (vector-ref vec i))
              (loop (+ i 1))))
          (env-scope-set! env w)))))

  ;; The local in scope called name (an l name). Core is Lint-clean,
  ;; so a miss is a bug.
  (define (local-of env name)
    (match name
      [(core:l occ serial)
       (let ([vec (env-scope env)])
         (unless (< -1 serial (vector-length vec))
           (error 'local-of "unbound local" name))
         (let ([x (or (vector-ref vec serial) (error 'local-of "unbound local" name))])
           (unless (local-occ? x occ)
             (error 'local-of "unbound local" name))
           x))]
      [(core:e _ _ _) (error 'local-of "not an l name" name)]))

  (define (local-occ? x occ)
    (match (ir:var-name (local-var x))
      [(core:l occ2 _) (string=? occ occ2)]
      [(core:e _ _ _) #f]))

  ;; The var of a use of name: a local, an own top or an extid. Never
  ;; asked for a worker: callers try lookup-con first. Callers test
  ;; how-of first too: an alias stores a dummy var, its atom is in
  ;; the how.
  (define (var-of env name)
    (match name
      [(core:l _ _) (local-var (local-of env name))]
      [(core:e _ _ _)
       (let ([t (lookup-top env name)])
         (if t
             (topinfo-var t)
             (let ([x (lookup-ext env name)])
               (cond
                 [(not x) (error 'var-of "unknown external name" name)]
                 [(hashtable-contains? (env-imported-arity env) (top-symbol name))
                  (ir:var-with-evaluated (extinfo-var x) #t)]
                 [else (extinfo-var x)]))))]))

  ;; How name is bound (a lower:how).
  (define (how-of env name)
    (match name
      [(core:l _ _) (local-how (local-of env name))]
      [(core:e _ _ _)
       (let ([t (lookup-top env name)])
         (if t
             (topinfo-how t)
             (let ([n (hashtable-lookup (env-imported-arity env) (top-symbol name))])
               (cond
                 [n (lower:make-known_fun n)]
                 [(lookup-ext env name) lower:unknown]
                 [else (error 'how-of "unknown external name" name)]))))]))

  ;; The TYPE of the value name, when known.
  (define (type-of env name)
    (match name
      [(core:l _ _) (local-type (local-of env name))]
      [(core:e _ _ _)
       (let ([t (lookup-top env name)])
         (if t
             (some (topinfo-type t))
             (let ([x (lookup-ext env name)])
               (if x
                   (some (extinfo-type x))
                   (error 'type-of "unknown external name" name)))))]))

  ;;; Type binders and reps from types (Note [Reps from types])

  ;; Puts the type binders among bs in scope, or takes them out.
  (define (bind-tyvars! env bs)
    (for-each-tybndr (lambda (b serial) (hashtable-set! (env-tyvars env) serial b)) bs))

  (define (unbind-tyvars! env bs)
    (for-each-tybndr (lambda (b serial) (hashtable-delete! (env-tyvars env) serial)) bs))

  ;; Calls f on each type binder of bs and its serial.
  (define (for-each-tybndr f bs)
    (for-each (lambda (b)
                (match b
                  [(core:tybndr name _) (f b (name-serial name))]
                  [(core:id _ _ _ _) (void)]
                  [(core:cobndr _ _) (void)]))
              bs))

  (define (name-serial name)
    (match name
      [(core:l _ serial) serial]
      [(core:e _ _ _) -1]))

  ;; A type var in scope while reps are read off a type (Note [Reps
  ;; from types]). bndr: its tybndr. inst: the type it stands for, or
  ;; none. scope: the entries inst was written in. '() is the scope of
  ;; the code: there the type lam binders (env-tyvars) are looked at.
  (define-record-type tv-entry
    (fields bndr inst scope)
    (sealed #t))

  ;; The reps of the first n value params of a callee of TYPE ty
  ;; applied to args (Core args, type args kept, in order), then the
  ;; rep of what is left: n+1 opt reps, none where unknown. A type arg
  ;; instantiates the forall it meets. Past the args, foralls stay
  ;; uninstantiated.
  (define (inst-reps env ty args n)
    (let loop ([ty ty] [scope '()] [args args] [n n])
      (match ty
        [(core:forall b _ body)
         (match b
           [(core:tybndr _ _)
            (match args
              [(cons (core:tyarg t) rest)
               (loop body (cons (make-tv-entry b (some t) '()) scope) rest n)]
              [else (loop body (cons (make-tv-entry b none '()) scope) args n)])]
           [(core:cobndr _ _)
            (if (= n 0)
                (list (some core:lifted))
                (cons (some core:zero) (loop body scope (drop-arg args) (- n 1))))]
           [(core:id name _ _ _) (error 'inst-reps "id in a forall" name)])]
        [(core:arrow _ _ arg res)
         (if (= n 0)
             (list (some core:lifted))
             (cons (type-rep env scope arg) (loop res scope (drop-arg args) (- n 1))))]
        [(core:tv name)
         (let ([i (tv-inst scope name)])
           (cond
             [i (loop (fst i) (snd i) args n)]
             [(= n 0) (list (type-rep env scope ty))]
             [else (make-list (+ n 1) none)]))]
        ;; Else the spine ends (a tcon, …): the rest is unknown.
        [else
         (if (= n 0)
             (list (type-rep env scope ty))
             (make-list (+ n 1) none))])))

  ;; args without their first value arg (and the type args before it).
  (define (drop-arg args)
    (match args
      [() '()]
      [(cons (core:tyarg _) rest) (drop-arg rest)]
      [(cons _ rest) rest]))

  ;; The type the type var name stands for in scope, and the scope it
  ;; was written in. none when name is not instantiated there.
  (define (tv-inst scope name)
    (let ([at (find-tv scope name)])
      (if at
          (let ([i (tv-entry-inst (car at))])
            (if i (some (pair i (tv-entry-scope (car at)))) none))
          none)))

  ;; scope from the entry of the type var name on: it, then the
  ;; entries outside it. none when name has no entry.
  (define (find-tv scope name)
    (cond
      [(null? scope) none]
      [(same-name? (bndr-name (tv-entry-bndr (car scope))) name) (some scope)]
      [else (find-tv (cdr scope) name)]))

  ;; ty and its scope, through the instances of type vars.
  (define (resolve scope ty)
    (match ty
      [(core:tv name)
       (let ([i (tv-inst scope name)])
         (if i (resolve (snd i) (fst i)) (pair ty scope)))]
      [else (pair ty scope)]))

  ;; The rep of a value of type ty, written in scope, or none.
  (define (type-rep env scope ty)
    (let* ([r (resolve scope ty)]
           [t (fst r)]
           [s (snd r)])
      (match t
        [(core:arrow _ _ _ _) (some core:lifted)]
        [(core:forall b _ body)
         (match b
           [(core:tybndr _ _) (type-rep env (cons (make-tv-entry b none '()) s) body)]
           [(core:cobndr _ _) (some core:lifted)]
           [(core:id name _ _ _) (error 'type-rep "id in a forall" name)])]
        [else (let ([k (kind-of env s t)]) (and k (kind-rep (snd k) (fst k))))])))

  ;; The kind of ty (a tv, tcon or tapp) and the scope it is written
  ;; in. Else none.
  (define (kind-of env scope ty)
    (let* ([r (resolve scope ty)]
           [t (fst r)]
           [s (snd r)])
      (match t
        [(core:tv name) (tyvar-kind env s name)]
        [(core:tapp fn _)
         (let ([k (kind-of env s fn)])
           (and k
                (let ([res (kind-result (fst k))])
                  (and res (some (pair res (snd k)))))))]
        [(core:tcon name args)
         (let ([tc (hashtable-lookup (env-tycons env) (top-symbol name))])
           (and tc (tcon-kind tc args s)))]
        [else none])))

  ;; The kind of the tycon tc applied to args (written in scope), and
  ;; its scope: the TCBs bound to the args. Fewer args than TCBs: an
  ;; arrow per missing TCB over the decl's kind, the missing ones
  ;; uninstantiated. A missing named TCB gives none (Note [Reps from
  ;; types]).
  (define (tcon-kind tc args scope)
    (let* ([tcbs (tycon-tcbs tc)]
           [n (length tcbs)]
           [k (length args)])
      (cond
        [(<= n k)
         (let ([kd (kind-apply (tycon-kind tc) (- k n))])
           (and kd (some (pair kd (tcb-scope (map core:tcb-bndr tcbs) args scope)))))]
        [else
         (let* ([missing (list-tail tcbs k)]
                [given (tcb-scope (map core:tcb-bndr (list-head tcbs k)) args scope)])
           (if (for-all (lambda (t) (core:anon? (core:tcb-vis t))) missing)
               (some (pair (fold-right missing-arrow (tycon-kind tc) missing)
                           (fold-left missing-entry given missing)))
               none))])))

  ;; The kind k behind an arrow from the kind of the TCB t.
  (define (missing-arrow t k)
    (core:make-arrow core:tt core:many (tcb-kind t) k))

  ;; scope with the TCB t's binder in it, not instantiated.
  (define (missing-entry scope t)
    (cons (make-tv-entry (core:tcb-bndr t) none '()) scope))

  ;; The kind of the binder of the TCB t.
  (define (tcb-kind t)
    (match (core:tcb-bndr t)
      [(core:tybndr _ kind) kind]
      [(core:id name _ _ _) (error 'tcb-kind "id in a TCB" name)]
      [(core:cobndr name _) (error 'tcb-kind "cobndr in a TCB" name)]))

  ;; The entries of the TCB binders bs bound to the first args, which
  ;; are written in scope. Innermost (the last binder) first.
  (define (tcb-scope bs args scope)
    (let loop ([bs bs] [args args] [acc '()])
      (if (null? bs)
          acc
          (loop (cdr bs) (cdr args)
                (cons (make-tv-entry (car bs) (some (car args)) scope) acc)))))

  ;; The kind k after n more args.
  (define (kind-apply k n)
    (cond
      [(= n 0) (some k)]
      [else (let ([r (kind-result k)]) (and r (kind-apply r (- n 1))))]))

  ;; What the arrow kind k gives, or none (a forall kind too).
  (define (kind-result k)
    (match k
      [(core:arrow _ _ _ res) (some res)]
      [else none]))

  ;; The kind of the type var name and its scope: an uninstantiated
  ;; entry of scope, or a type lam binder in scope (env-tyvars).
  (define (tyvar-kind env scope name)
    (let ([at (find-tv scope name)])
      (if at
          (bndr-kind (tv-entry-bndr (car at)) (cdr at))
          (let ([b (hashtable-lookup (env-tyvars env) (name-serial name))])
            (if (and b (same-name? (bndr-name b) name)) (bndr-kind b '()) none)))))

  ;; The kind of the type binder b, with scope.
  (define (bndr-kind b scope)
    (match b
      [(core:tybndr _ kind) (some (pair kind scope))]
      [(core:id _ _ _ _) none]
      [(core:cobndr _ _) none]))

  (define (same-name? a b)
    (match a
      [(core:l occ serial)
       (match b
         [(core:l occ2 serial2) (and (= serial serial2) (string=? occ occ2))]
         [(core:e _ _ _) #f])]
      [(core:e _ _ _) #f]))

  ;; The rep of a value whose kind is k (written in scope): TYPE or
  ;; CONSTRAINT of a RuntimeRep. Else none.
  (define (kind-rep scope k)
    (let ([r (resolve scope k)])
      (match (fst r)
        [(core:tcon name (cons rr ()))
         (if (or (ghc-name? name "GHC.Internal.Prim" "TYPE")
                 (ghc-name? name "GHC.Internal.Prim" "CONSTRAINT"))
             (runtime-rep (snd r) rr)
             none)]
        [else none])))

  ;; The rep a RuntimeRep type (written in scope) stands for, or none.
  ;; TupleRep of a promoted list is a tuple, zero parts kept, '[] is
  ;; zero (spec §6.1). SumRep of a list is a sum of the slots of its
  ;; alternatives (sum-slot-reps).
  (define (runtime-rep scope rr)
    (let* ([r (resolve scope rr)]
           [s (snd r)])
      (match (fst r)
        [(core:tprom name args)
         (cond
           [(types-name? name "BoxedRep")
            (match args
              [(cons l ()) (levity-rep s l)]
              [else none])]
           [(types-name? name "TupleRep")
            (match args
              [(cons l ())
               (let ([reps (rep-list s l)])
                 (cond
                   [(not reps) none]
                   [(null? reps) (some core:zero)]
                   [else (some (core:make-tuple reps))]))]
              [else none])]
           [(types-name? name "SumRep")
            (match args
              [(cons l ())
               (let ([reps (rep-list s l)])
                 (and reps (some (core:make-sum (sum-slot-reps (map flat-reps reps))))))]
              [else none])]
           [(null? args) (scalar-rep name)]
           [else none])]
        ;; Synonyms (LiftedRep, …) are expanded in Core (spec §6.1).
        [else none])))

  ;; The rep of a Levity type: Lifted or Unlifted.
  (define (levity-rep scope l)
    (match (fst (resolve scope l))
      [(core:tprom name ())
       (cond
         [(types-name? name "Lifted") (some core:lifted)]
         [(types-name? name "Unlifted") (some core:unlifted)]
         [else none])]
      [else none]))

  ;; The reps of a promoted list of RuntimeReps: '[] or (': k r rest).
  ;; none when one is unknown.
  (define (rep-list scope l)
    (let* ([r (resolve scope l)]
           [s (snd r)])
      (match (fst r)
        [(core:tprom name args)
         (cond
           [(types-name? name "[]") (some '())]
           [(types-name? name ":")
            (match args
              [(cons _ (cons hd (cons tl ())))
               (let ([h (runtime-rep s hd)]
                     [rest (rep-list s tl)])
                 (and h rest (some (cons h rest))))]
              [else none])]
           [else none])]
        [else none])))

  ;; The rep of a nullary RuntimeRep con: IntRep and friends.
  (define (scalar-rep name)
    (match name
      [(core:e u m occ)
       (let ([r (and (string=? u "ghc-internal") (string=? m "GHC.Internal.Types")
                     (assoc occ (scalar-reps)))])
         (if r (some (snd r)) none))]
      [(core:l _ _) none]))

  (define (scalar-reps)
    (list (pair "IntRep" core:int) (pair "Int8Rep" core:int8) (pair "Int16Rep" core:int16)
          (pair "Int32Rep" core:int32) (pair "Int64Rep" core:int64)
          (pair "WordRep" core:word) (pair "Word8Rep" core:word8)
          (pair "Word16Rep" core:word16) (pair "Word32Rep" core:word32)
          (pair "Word64Rep" core:word64) (pair "AddrRep" core:addr)
          (pair "FloatRep" core:float) (pair "DoubleRep" core:double)))

  (define (types-name? name occ) (ghc-name? name "GHC.Internal.Types" occ))

  ;; Is name (e "ghc-internal" module occ)?
  (define (ghc-name? name module occ)
    (match name
      [(core:e u m o)
       (and (string=? o occ) (string=? m module) (string=? u "ghc-internal"))]
      [(core:l _ _) #f]))

  ;; The reps of the value params of name, a known_fun: an own top or
  ;; a local lambda. An imported one raises: Note [Imported functions
  ;; are unknown until S04].
  (define (param-reps-of env name)
    (match name
      [(core:l _ _) (local-param-reps (local-of env name))]
      [(core:e _ _ _)
       (let ([t (lookup-top env name)])
         (if t
             (topinfo-param-reps t)
             (error 'param-reps-of "imported fun: S04.T06 gives its param reps" name)))]))

  ;; A new var occ%N of rep, N the next fresh serial (Note [Fresh
  ;; names]).
  (define (fresh! env occ rep evaluated?)
    (let ([serial (env-serial env)])
      (env-serial-set! env (+ serial 1))
      (ir:make-var (core:make-l occ serial) rep evaluated?)))

  ;;; Core helpers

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

  ;; The largest serial of an l binder of the expression e (lam, let,
  ;; case and alt binders), or -1. See Note [Fresh names]. -1 is safe
  ;; as "none": it is below every real serial (they start at 0), so
  ;; max ignores it and max+1 is 0.
  (define (max-bndr-serial e)
    (match e
      [(core:var _) -1]
      [(core:lit _) -1]
      [(core:app fn args)
       (fold-left (lambda (n a) (max n (max-bndr-serial a))) (max-bndr-serial fn) args)]
      [(core:lam bndrs body) (max (bndrs-max-serial bndrs) (max-bndr-serial body))]
      [(core:let b body) (max (bind-max-serial b) (max-bndr-serial body))]
      [(core:case scrut bndr _ alts)
       (fold-left (lambda (n a)
                    (match a
                      [(core:alt _ bs rhs)
                       (max n (bndrs-max-serial bs) (max-bndr-serial rhs))]))
                  (max (max-bndr-serial scrut) (bndr-serial bndr))
                  alts)]
      [(core:cast inner _) (max-bndr-serial inner)]
      [(core:tyarg _) -1]
      [(core:coarg _) -1]
      [(core:fcall _ _ _ _ _) -1]))

  (define (bind-max-serial b)
    (match b
      [(core:nonrec bndr rhs) (max (bndr-serial bndr) (max-bndr-serial rhs))]
      [(core:rec defs)
       (fold-left (lambda (n d)
                    (match d
                      [(core:def bndr rhs)
                       (max n (bndr-serial bndr) (max-bndr-serial rhs))]))
                  -1
                  defs)]))

  (define (bndrs-max-serial bs)
    (fold-left (lambda (n b) (max n (bndr-serial b))) -1 bs))

  ;; The serial of b's name, -1 for an e name (below every serial, as
  ;; in max-bndr-serial).
  (define (bndr-serial b)
    (match (bndr-name b)
      [(core:l _ serial) serial]
      [(core:e _ _ _) -1]))

  ;; The name of a binder.
  (define (bndr-name b)
    (match b
      [(core:id name _ _ _) name]
      [(core:tybndr name _) name]
      [(core:cobndr name _) name])))
