;;; The environment of lowering (spec §7.3): what (vhc backend lower)
;;; looks up about names. Tables built once per module, the local
;;; scope and the fresh-name counter of the current entry. No lowering
;;; logic here.
(library (vhc backend lower-env)
  (export
    ;; The env
    make-lower-env make-type-env
    ;; Names
    lookup-con lookup-ext extinfo-kind lookup-top topinfo-var selector-class
    lookup-prim-head tycon-decl no-atom-name? unboxed-worker
    ;; Wrapper labels (Note [Wrapper signatures])
    fwrapper-label? wrapper-string-index wrapper-problem
    ;; Foreign types (Note [Foreign types])
    split-foreign-type foreign-type-io? foreign-type-args foreign-type-res
    c-arg-token c-res-token fexport-entry
    ;; Strings (Note [String table])
    string-index collected-strings
    ;; capi entries (Note [capi calls] in (vhc backend lower))
    capi-stub-name! collected-capis
    ;; Errors
    unsupported-m2 unsupported-m2?
    ;; Locals of the current entry
    begin-entry! bind-local! bind-id! bind-local-fun! unbind-local! var-of how-of
    param-reps-of fresh! bind-tyvars! unbind-tyvars! with-tyvars same-name?
    ;; Imported funs (Note [Imported functions])
    imported-fun-arity
    ;; The lazy-floats mode (Note [Recursive lets] in (vhc backend lower))
    lazy-floats? rec-value? lazy-floats-on! lazy-floats-off! restore-lazy-floats!
    ;; Reps from Core types
    type-of inst-reps type-rep arity-mismatch?
    ;; Core helpers
    bndr-name max-bndr-serial
    ;; Constructors and own tops
    conref-con conref-decl con-arity con-strict? con-arg-reps con-rep erased-con?
    con-box? con-ex-cos unary-op?
    topinfo-how topinfo-param-reps topinfo-kind
    ;; Alias tops (Note [Alias tops])
    top-alias)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc core print) print-fragment print-ty)
          (only (vhc backend names) top-symbol capi-c-name)
          (only (vhc backend capi) same-capi? c-identifier? reserved-c-name?)
          (only (vhc backend rep) box-con? ex-co-count no-atom-var? nospec-name?
                rep-token token-rep erased-decl? flat-reps rep-width
                sum-slot-reps make-top-facts value-kind? new-kind-memo memo-kind!
                memo-own-kind! param-reps alias-var)
          (only (vhc backend primops) lookup-primop lookup-pseudoop)
          (only (vhc backend imports) imports-fun-arity
                imports-evaluated?)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types ir) ir:)
          (prefix (ychr ground-types iface) iface:)
          (prefix (ychr ground-types lower) lower:))

  #| Note [Imported functions]

  The kind of an imported value comes from its module's .vbi (the
  imports, (vhc backend imports)). Its binder kind is GHC's
  LambdaFormInfo (iface.chr Note [Binder kinds]).

  - how-of says unknown for every imported name. known_fun counts
    Core params, and fun N counts params after flattening: a tuple
    param is one per leaf, a zero one (State#, (# #)) one. The TYPE
    can't turn N into Core params: it stops at a newtype (f :: Int ->
    IO () is fun 2). So imported calls are decided on atoms, as GHC
    does after unarise.
  - imported-fun-arity gives N for an extid of kind fun N. lower-var-app
    lowers the args to atoms (slots from the TYPE, as for an apply),
    then m atoms make a call when m = N, a pap when m < N, a call of
    the first N then an apply of the rest when m > N (lower-imported
    in (vhc backend lower)). This works because flattening is
    associative: the atoms of a call line up with the flat params of
    the definition. A zero arg passes void (D53: tops keep every
    param).
  - var-of: an extid's var is evaluated when it is not lifted, or its
    kind is a value: fun, static_con, static_pap, unlifted
    (imports-evaluated? in (vhc backend imports)). A caf is not, and
    neither is a name with no binder.
  - param-reps-of is never asked for an imported name.
  - A static_pap is left as an apply of an evaluated var.
  - value? (in (vhc backend lower)) takes an imported fun N applied
    to m < N atoms as a pap value, not a thunk. That covers a let
    rhs, a lazy arg, a strict field and a rec value def. Every slot
    must be a known scalar rep (so Core args are atoms), and the args
    must fit. A pap does no work: f runs only when it is saturated
    (GHC's isWorkFreeApp). Tops don't change: p = M.f x stays a caf
    (D216). top-kind reads no imported kinds.

  The IR lint and codegen read the same kinds. top-kind does not
  (D216): an imported pap head or lifted var in a strict field still
  makes a caf, so the Core-only iface gives the same kinds.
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
  ;; binders by symbol (topinfo). imports: the ifaces the module is
  ;; compiled against (Note [Imported functions]). scope: the l binders in scope,
  ;; a vector by serial of opt(local). serial: the next fresh serial
  ;; (Note [Fresh names]).
  ;; tycons: the tycon decls by symbol (tycon). tyvars: the type lam
  ;; binders in scope, by serial (Note [Reps from types]). dictsels:
  ;; the class of each own class-op selector, by symbol (its dictsel
  ;; mark). classes: the UNARY flag of each class decl, by symbol.
  ;; decls: the decl of each tycon, by symbol. wrappers: the signature
  ;; of each fwrapper entry, by label (Note [Wrapper signatures]).
  ;; strings: the index of each string literal, by its bytes;
  ;; string-list: the literals, last first (Note [String table]).
  ;; lazy: in the lazy-floats mode, the serials of the rec group's
  ;; value defs, else none (Note [Recursive lets] in (vhc backend
  ;; lower)). aliases: the target of each own alias top, by symbol
  ;; (Note [Alias tops]). capis: the module's capi entries, last first.
  (define-record-type env
    (fields unit module cons exts tops imports tycons
            (mutable scope) (mutable serial) (mutable tyvars) dictsels classes
            decls wrappers strings (mutable string-list) (mutable lazy) aliases
            (mutable capis))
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
  ;; TYPE, and its kind (Note [Top kinds] in (vhc backend rep)).
  (define-record-type topinfo
    (fields var how param-reps type kind)
    (sealed #t))

  ;; An l binder in scope. param-reps: as in topinfo. type: the id's
  ;; TYPE, when known.
  (define-record-type local
    (fields var how param-reps type)
    (sealed #t))

  ;; The env of the module v. imports: the ifaces v is compiled
  ;; against ((vhc backend imports)): the kinds of imported names come
  ;; from there (Note [Imported functions]).
  (define (make-lower-env v imports)
    (let ([env (new-env v imports)])
      (for-each (lambda (x) (add-ext! env x)) (cf:vcore-extids v))
      (for-each (lambda (x) (add-dictsel! env x)) (cf:vcore-dictsels v))
      (add-tops! env (cf:vcore-binds v))
      (for-each (lambda (b) (intern-bind! env b)) (cf:vcore-binds v))
      env))

  ;; An env with only the decls and extdecls of v: enough to read reps
  ;; off types (type-rep, arity-mismatch?). The cross-check uses it,
  ;; with the imports it already has: no kind is asked, so any will
  ;; do, and the built-in Prim iface is not built again.
  (define (make-type-env v imports)
    (new-env v imports))

  ;; An env with the decls and extdecls of v, and imports.
  (define (new-env v imports)
    (let* ([h (cf:vcore-header v)]
           [env (make-env (core:header-unit h) (core:header-module h)
                          (make-eq-hashtable) (make-eq-hashtable) (make-eq-hashtable)
                          imports (make-eq-hashtable) (make-vector 0 none) 0
                          (make-eqv-hashtable) (make-eq-hashtable) (make-eq-hashtable)
                          (make-eq-hashtable)
                          (make-hashtable string-hash string=?)
                          (make-hashtable equal-hash equal?) '() none
                          (make-eq-hashtable) '())])
      (for-each (lambda (d) (add-decl! env d)) (cf:vcore-decls v))
      (for-each (lambda (x) (add-decl! env (core:extdecl-decl x))) (cf:vcore-extdecls v))
      ;; After the decls: a signature reads them.
      (for-each (lambda (w) (add-wrapper! env w)) (cf:vcore-fwrappers v))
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
  ;; - unsafeCoerce#, and GHC.Internal.Magic.nospec (Note [Magic ids]
  ;;   in (vhc backend lower)).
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
           [(nospec-name? name) (some lower:nospec)]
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

  ;; Records the own tops of the entries bs, rec defs too, each with
  ;; its kind (Note [Top kinds] in (vhc backend rep)). The var of a
  ;; top whose kind is a value is evaluated (value-kind?): funs, static
  ;; cons and paps, Addr# strings. A lambda, after peel, is a known_fun
  ;; of its value binders: an id or a cobndr counts 1 (D29).
  (define (add-tops! env bs)
    (let ([defs (fold-right (lambda (b acc) (append (bind-defs b) acc)) '() bs)]
          [p (make-pending (make-eq-hashtable) (new-kind-memo))])
      (for-each (lambda (d)
                  (hashtable-set! (pending-defs p)
                                  (top-symbol (bndr-name (core:def-bndr d))) d))
                defs)
      (for-each (lambda (d) (add-top! env p d)) defs)
      (add-aliases! env p defs)))

  ;; The defs of the entry b: a nonrec is one.
  (define (bind-defs b)
    (match b
      [(core:nonrec bndr rhs) (list (core:make-def bndr rhs))]
      [(core:rec defs) defs]))

  ;; Finding the kinds of the own tops: each top's def by symbol, and
  ;; their kinds (new-kind-memo in (vhc backend rep)).
  (define-record-type pending
    (fields defs memo)
    (sealed #t))

  (define (add-top! env p d)
    (match (core:def-bndr d)
      [(core:id name ty rep _)
       (let* ([params (param-reps (core:def-rhs d))]
              [how (if (pair? params)
                       (lower:make-known_fun (length params))
                       lower:unknown)]
              [kind (def-kind env p d)])
         (hashtable-set! (env-tops env) (top-symbol name)
                         (make-topinfo (ir:make-var name rep (value-kind? kind)) how
                                       params ty kind)))]
      [(core:tybndr name _) (error 'add-top! "top-level type binder" name)]
      [(core:cobndr name _) (error 'add-top! "top-level coercion binder" name)]))

  ;; The kind of the top d, found once. core-iface's binder-kind does
  ;; the same for the iface.
  (define (def-kind env p d)
    (memo-kind! (pending-memo p) (bndr-name (core:def-bndr d)) (def-rep d)
                (core:def-rhs d) (lower-facts env p)))

  ;; The rep of the top d's binder.
  (define (def-rep d)
    (match (core:def-bndr d)
      [(core:id _ _ rep _) rep]
      [(core:tybndr name _) (error 'def-rep "top-level type binder" name)]
      [(core:cobndr name _) (error 'def-rep "top-level coercion binder" name)]))

  ;; What top-kind needs, from env and p.
  (define (lower-facts env p)
    (make-top-facts (lambda (name)
                      (let ([cr (lookup-con env name)])
                        (and cr (some (pair (conref-con cr) (conref-decl cr))))))
                    (lambda (name)
                      (let ([x (lookup-ext env name)]) (and x (some (extinfo-kind x)))))
                    (lambda (name)
                      (let ([x (lookup-ext env name)])
                        (and x (some (ir:var-rep (extinfo-var x))))))
                    (lambda (name) (own-kind env p name))
                    (lambda (name)
                      (param-reps
                       (core:def-rhs (or (pending-def p name)
                                         (error 'lower-facts "no own top" name)))))))

  ;; The kind of the own top name, or none when it is no own top or its
  ;; kind is being found.
  (define (own-kind env p name)
    (let ([d (pending-def p name)])
      (if d
          (memo-own-kind! (pending-memo p) name (def-rep d) (core:def-rhs d)
                          (lower-facts env p))
          none)))

  (define (pending-def p name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (pending-defs p) (top-symbol name))]
      [(core:l _ _) none]))

  ;;; Alias tops (Note [Alias tops])

  #| Note [Alias tops]

  An alias top is an own top whose rhs, under type lams, is a var, a
  type app or cast of one, or an erased worker of one (alias-var in
  (vhc backend rep)): inc = M.add1, $fC = C:UC @T $cop. Its kind is
  caf, so a call is a whnf then an apply. But the alias does no work: its value is its
  target's. So a call of it in the module calls the target (Note
  [Tops] in (vhc backend lower)). GHC inlines such trivial rhss at
  call sites too.
  - top-alias gives the target, through chains of aliases (a2 = a1;
    a1 = f gives f). A cycle (x = x, a = b; b = a) gives none: those
    loop, as in GHC.
  - A target is an own top or an imported vanilla or classop id that
    is an IR atom (not no-atom-name?). Not a con, a worker or a
    primop: lowering builds those itself, and how-of raises on a
    worker. So a = Just and p = (+#) stay CAFs (of eta funs).
  - A pap is no alias: plusOne = (+#) 1# and p = M.f x stay CAFs
    that every call forces (§14 item 34).
  - The chase stops at a top that is no alias: an own CAF that does
    work (k = mk 1) is a target, never skipped. It is still forced
    once, so sharing is kept.
  - The alias top itself stays a caf in both ifaces, and atom uses
    of it (map a xs) name its var. Callers in other modules force it
    (§14 item 34).
  - Applied shapes that reach the target too: a unary dict, op @T
    $fC x calls $cop (lower-ucm-apply); an alias of a unary op,
    myop @T d is d (ucm-strip).
  |#

  ;; Fills the aliases table from the defs of the module's tops, after
  ;; add-top!: first each def's own target, then the chase.
  (define (add-aliases! env p defs)
    (let ([raw (make-eq-hashtable)]
          [facts (lower-facts env p)])
      (for-each
       (lambda (d)
         (let ([name (bndr-name (core:def-bndr d))])
           (cond
             [(alias-var (core:def-rhs d) facts)
              => (lambda (x)
                   (when (alias-target-ok? env x)
                     (unless (iface:caf? (topinfo-kind (lookup-top-of env name)))
                       (error 'add-aliases! "alias top that is no caf" name))
                     (hashtable-set! raw (top-symbol name) x)))]
             [else (void)])))
       defs)
      (for-each
       (lambda (d)
         (let ([sym (top-symbol (bndr-name (core:def-bndr d)))])
           (when (hashtable-contains? raw sym)
             (let ([t (chase-alias raw sym '())])
               (when t
                 (hashtable-set! (env-aliases env) sym t))))))
       defs)))

  ;; Can an alias top stand for x: an own top, or an imported vanilla
  ;; or classop id that is an IR atom?
  (define (alias-target-ok? env x)
    (let ([t (lookup-top env x)]
          [e (lookup-ext env x)])
      (cond
        [t #t]
        [e (and (or (core:vanilla? (extinfo-kind e)) (core:classop? (extinfo-kind e)))
                (not (no-atom-name? env x)))]
        [else #f])))

  ;; The target of the alias top sym: follow raw until a name that is
  ;; no alias. seen: the aliases on the way. A cycle gives none.
  (define (chase-alias raw sym seen)
    (let ([x (hashtable-lookup raw sym)])
      (if x
          (let ([s (top-symbol x)]
                [seen2 (cons sym seen)])
            (cond
              [(memq s seen2) none]
              [(hashtable-contains? raw s) (chase-alias raw s seen2)]
              [else (some x)]))
          (error 'chase-alias "no alias" sym))))

  ;; The target of the own alias top name (Note [Alias tops]), or
  ;; none: for an l name, a name that is no alias, or a cycle.
  (define (top-alias env name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (env-aliases env) (top-symbol name))]
      [(core:l _ _) none]))

  (define (lookup-top-of env name)
    (or (lookup-top env name) (error 'lookup-top-of "no own top" name)))

  ;; The own top-level binder called name, or none.
  (define (lookup-top env name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (env-tops env) (top-symbol name))]
      [(core:l _ _) none]))

  ;;; Wrapper labels

  #| Note [Wrapper signatures]

  A foreign import wrapper's binding passes the label of GHC's C stub
  to createAdjustor (the fwrapper's STRING). We have no stubs: the
  runtime wants the signature string instead (spec §8.7, the callback
  section of docs/runtime.md). So the label lowers to a str atom of
  the signature, made from the fwrapper's TYPE (Note [Foreign types]):

    RUN ARG* > RES, tokens one space apart

  e.g. "io int32 > int32" for Int32 -> IO Int32. The rule does not
  care where the label sits. Each signature is made once, when the
  env is built, and interned at the label's place in Core order
  (Note [String table]). A TYPE with no C type for some part (only
  hand-written Core: GHC checks the types) keeps the diag text
  instead, and lowering raises it at the binding that uses the label.
  A label that no binding uses gives no diag. The plugin writes an
  fwrapper only for a binding that holds its label, so that never
  happens in real Core.
  |#

  ;; An fwrapper's signature: its bytes, or the diag when its TYPE has
  ;; no signature. Exactly one of the two is set.
  (define-record-type wsig
    (fields bytes problem)
    (sealed #t))

  (define (add-wrapper! env w)
    (match w
      [(core:fwrapper label type _)
       (hashtable-set! (env-wrappers env) label (wrapper-sig env label type))]))

  ;; The signature of the fwrapper of label and TYPE ty.
  (define (wrapper-sig env label ty)
    ;; The diag: t has no C type.
    (define (no-c t)
      (make-wsig none (some (string-append "foreign import wrapper " label
                                           ": no C type for "
                                           (print-fragment print-ty t)))))
    ;; RUN ARG* > RES, tokens one space apart.
    (define (sig-text io? toks res-tok)
      (call-with-string-output-port
       (lambda (out)
         (put-string out (if io? "io" "pure"))
         (for-each (lambda (tok) (put-string out " ") (put-string out tok)) toks)
         (put-string out " > ")
         (put-string out res-tok))))
    (let* ([ft (split-foreign-type ty)]
           [args (map (lambda (t) (pair t (c-arg-token env t))) (foreign-type-args ft))]
           [res (foreign-type-res ft)]
           [res-token (c-res-token env res)]
           [bad (find (lambda (a) (not (snd a))) args)])
      (cond
        [bad (no-c (fst bad))]
        [res-token
         ;; No arg token is missing here (bad is none): the "" is never
         ;; used.
         (make-wsig (some (string->utf8
                           (sig-text (foreign-type-io? ft)
                                     (map (lambda (a) (or (snd a) "")) args)
                                     res-token)))
                    none)]
        [else (no-c res)])))

  ;; Is label the label of an fwrapper entry (a foreign import
  ;; wrapper's stub)?
  (define (fwrapper-label? env label)
    (hashtable-contains? (env-wrappers env) label))

  ;; The bytes of the signature of the fwrapper label, or none (no
  ;; wrapper, or no signature).
  (define (wrapper-bytes env label)
    (let ([w (hashtable-lookup (env-wrappers env) label)])
      (and w (wsig-bytes w))))

  ;; The strings index of the signature of the fwrapper label, or none
  ;; when its TYPE has none (wrapper-problem has the diag).
  (define (wrapper-string-index env label)
    (let ([bv (wrapper-bytes env label)])
      (and bv (some (string-index env bv)))))

  ;; Why the fwrapper label has no signature: the diag text, after
  ;; "unsupported in M2: ".
  (define (wrapper-problem env label)
    (let* ([w (or (hashtable-lookup (env-wrappers env) label)
                  (error 'wrapper-problem "not an fwrapper label" label))]
           [p (wsig-problem w)])
      (or p (error 'wrapper-problem "the wrapper has a signature" label))))

  ;;; Foreign types

  #| Note [Foreign types]

  The C view of a foreign TYPE, as GHC's stub makes it
  (HsToCore/Foreign/C.hs mkFExportCBits, getPrimTyOf). The TYPE is
  already FFI-normalised by GHC: newtypes like CInt are gone, IO and
  FunPtr stay.

  - split-foreign-type drops the leading foralls and splits the
    arrows. A result IO t is io (runIO), with t as the result; else
    pure (runNonIO).
  - c-arg-token gives a type's token (spec §8.7): Bool is bool, Char
    is word32 (Char# is WordRep, so the box rule would say word), and
    a box (box-con? in (vhc backend rep)) is the token of its field's
    rep: int ... double, addr (Ptr, FunPtr and StablePtr too).
    Anything else has none: a type var, a two-con data, a prim.
  - c-res-token is the same, and () is void.

  The same rules give a foreign export's C signature (fexport-entry):
  bool is c_bool, void (a result) is none, any other token is the
  c_rep of the rep of the same name.
  |#

  ;; A foreign TYPE split: io? (the result was IO t), the arg types and
  ;; the result type (t for IO t).
  (define-record-type foreign-type
    (fields io? args res)
    (sealed #t))

  ;; The foreign TYPE ty split (Note [Foreign types]).
  (define (split-foreign-type ty)
    (match ty
      [(core:forall (core:tybndr _ _) _ body) (split-foreign-type body)]
      [else
       (let loop ([t ty] [args '()])
         (match t
           [(core:arrow _ _ arg res) (loop res (cons arg args))]
           [(core:tcon name (cons r ()))
            (if (ghc-name? name "GHC.Internal.Types" "IO")
                (make-foreign-type #t (reverse args) r)
                (make-foreign-type #f (reverse args) t))]
           [else (make-foreign-type #f (reverse args) t)]))]))

  ;; The signature token of the arg type ty, or none.
  (define (c-arg-token env ty)
    (match ty
      [(core:tcon name _)
       (cond
         [(ghc-name? name "GHC.Internal.Types" "Bool") (some "bool")]
         [(ghc-name? name "GHC.Internal.Types" "Char") (some "word32")]
         [else (let ([d (tycon-decl env name)]) (and d (box-token d)))])]
      [else none]))

  ;; The same for a result type: () is void.
  (define (c-res-token env ty)
    (match ty
      [(core:tcon name ())
       (if (ghc-name? name "GHC.Internal.Tuple" "Unit")
           (some "void")
           (c-arg-token env ty))]
      [else (c-arg-token env ty)]))

  ;; The IR entry of the fexport fx (Note [Foreign types]). Raises
  ;; unsupported-m2 on a C name that is no ASCII C identifier or has a
  ;; reserved prefix, or a type with no C type. GHC's isCLabelString also takes unicode
  ;; letters, `.` and `@`; we don't, as for capi labels.
  (define (fexport-entry env fx)
    (match fx
      [(core:fexport name ty cname _)
       (unless (c-identifier? cname)
         (unsupported-m2
          (string-append "foreign export C name not an ASCII C identifier: " cname)
          cname))
       (when (reserved-c-name? cname)
         (unsupported-m2 (string-append "foreign export C name with a reserved prefix: "
                                        cname)
                         cname))
       (let* ([ft (split-foreign-type ty)]
              ;; The diag when t has no C type.
              [no-c (lambda (t)
                      (string-append "foreign export " cname ": no C type for "
                                     (print-fragment print-ty t)))]
              ;; Left to right, so the first bad arg gives the diag.
              [args (let loop ([ts (foreign-type-args ft)])
                      (if (null? ts)
                          '()
                          (let ([tok (c-arg-token env (car ts))])
                            (if tok
                                (cons (token-ctype tok) (loop (cdr ts)))
                                (unsupported-m2 (no-c (car ts)) (car ts))))))]
              [res (let* ([rt (foreign-type-res ft)]
                          [tok (c-res-token env rt)])
                     (cond
                       [(not tok) (unsupported-m2 (no-c rt) rt)]
                       [(string=? tok "void") none]
                       [else (some (token-ctype tok))]))]
              [t (or (lookup-top env name)
                     (error 'fexport-entry "fexport of no own top" name))])
         (ir:make-fexport_entry cname args res (foreign-type-io? ft) (topinfo-var t)))]))

  ;; The C type of the signature token tok (not void).
  (define (token-ctype tok)
    (if (string=? tok "bool")
        ir:c_bool
        (ir:make-c_rep (token-rep tok))))


  ;; The token of a box decl d: its field's rep. none when d is no box.
  (define (box-token d)
    (match d
      [(core:data _ _ _ (cons c ()))
       (if (box-con? d c)
           (rep-token (core:reparg-rep (car (core:con-repargs c))))
           none)]
      [else none]))

  ;; The message prefix is the tag of an unsupported-m2 raise: the
  ;; checker has no condition types. Keep unsupported-m2 the only code
  ;; that makes a message with it: another raise with it would be a
  ;; diag, not an internal error.
  (define unsupported-prefix "unsupported in M2: ")

  ;; Raises "unsupported in M2: WHAT", x the irritant: what no M2 task
  ;; lowers (Note [Unsupported in M2] in (vhc backend lower)). The who
  ;; is 'lower, as for the other lowering raises.
  (define (unsupported-m2 what x)
    (error 'lower (string-append unsupported-prefix what) x))

  ;; Did unsupported-m2 raise c? Its message has the prefix.
  (define (unsupported-m2? c)
    (and (message-condition? c)
         (let ([msg (condition-message c)]
               [n (string-length unsupported-prefix)])
           (and (>= (string-length msg) n)
                (string=? (substring msg 0 n) unsupported-prefix)))))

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
    (erased-decl? (conref-decl cr)))

  ;;; Strings

  #| Note [String table]

  The module's strings (ir.chr Note [Strings]) are built here, once,
  before any entry is lowered. intern-bind! walks each entry in file
  order, each expr in pre-order, left to right, and gives each new
  bytevector the next index. Same bytes, same index. So the order is
  Core's and does not depend on the order lowering looks at things.
  Types, binder infos (unfoldings) and alits are not walked: they
  never reach the IR (a string alit is unsupported in M2). An fwrapper
  label counts as its signature string (Note [Wrapper signatures]):
  its bytes get an index at the label's place.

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
      [(core:string bv) (intern-bytes! env bv)]
      [(core:num _ _) (void)]
      [(core:bignat _) (void)]
      [(core:char _) (void)]
      [(core:nulladdr) (void)]
      [(core:label name _)
       (let ([bv (wrapper-bytes env name)])
         (when bv (intern-bytes! env bv)))]))

  ;; Gives bv the next index, unless it has one.
  (define (intern-bytes! env bv)
    (let ([t (env-strings env)])
      (unless (hashtable-contains? t bv)
        (hashtable-set! t bv (hashtable-size t))
        (env-string-list-set! env (cons bv (env-string-list env))))))

  ;; The index of the string literal bv in the module's strings.
  (define (string-index env bv)
    (or (hashtable-lookup (env-strings env) bv)
        (error 'string-index "string literal not in the table" bv)))

  ;; The module's strings, in index order.
  (define (collected-strings env)
    (reverse (env-string-list env)))

  ;;; capi entries

  ;; The C name of the capi entry x of the module (Note [capi names] in
  ;; (vhc backend names)). A new entry is added at the end.
  (define (capi-stub-name! env x)
    (capi-c-name (env-unit env) (env-module env) (capi-entry-index! env x)))

  ;; The K of the capi entry x in the module. A new entry is added at
  ;; the end. A linear search is fine: a module has a few entries.
  (define (capi-entry-index! env x)
    (let ([old (env-capis env)])
      (let loop ([es old] [k (- (length old) 1)])
        (cond
          [(null? es)
           (env-capis-set! env (cons x old))
           (length old)]
          [(same-capi? (car es) x) k]
          [else (loop (cdr es) (- k 1))]))))

  ;; The module's capi entries, in K order.
  (define (collected-capis env)
    (reverse (env-capis env)))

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
      (env-lazy-set! env none)
      (env-serial-set! env (+ top 1))))

  ;;; The lazy-floats mode

  ;; Is the mode on?
  (define (lazy-floats? env)
    (some? (env-lazy env)))

  ;; Is the var v a value def of the rec group, the mode on?
  (define (rec-value? env v)
    (let ([serials (env-lazy env)])
      (and serials
           (match (ir:var-name v)
             [(core:l _ serial) (some? (memv serial serials))]
             [(core:e _ _ _) #f]))))

  ;; Turns the mode on. vs: the l vars of the group's value defs.
  ;; Returns the old mode, for restore-lazy-floats!.
  (define (lazy-floats-on! env vs)
    (let ([old (env-lazy env)])
      (env-lazy-set! env (some (map (lambda (v) (local-serial (ir:var-name v))) vs)))
      old))

  ;; Turns the mode off. Returns the old mode.
  (define (lazy-floats-off! env)
    (let ([old (env-lazy env)])
      (env-lazy-set! env none)
      old))

  ;; Puts back the mode old, from lazy-floats-on! or lazy-floats-off!.
  (define (restore-lazy-floats! env old)
    (env-lazy-set! env old))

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
                 ;; Note [Imported functions].
                 [(imports-evaluated? (env-imports env) name
                                       (ir:var-rep (extinfo-var x)))
                  (ir:var-with-evaluated (extinfo-var x) #t)]
                 [else (extinfo-var x)]))))]))

  ;; How name is bound (a lower:how).
  (define (how-of env name)
    (match name
      [(core:l _ _) (local-how (local-of env name))]
      [(core:e _ _ _)
       (let ([t (lookup-top env name)])
         (cond
           [t (topinfo-how t)]
           ;; An imported fun too: Note [Imported functions].
           [(lookup-ext env name) lower:unknown]
           [else (error 'how-of "unknown external name" name)]))]))

  ;; N when name is an extid of kind vanilla or classop that its iface
  ;; gives as fun N, else none (Note [Imported functions]).
  (define (imported-fun-arity env name)
    (let ([x (lookup-ext env name)])
      (if x
          (match (extinfo-kind x)
            [(core:vanilla) (imports-fun-arity (env-imports env) name)]
            [(core:classop) (imports-fun-arity (env-imports env) name)]
            [(core:worker) none]
            [(core:primop) none])
          none)))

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

  ;; Calls thunk with the tyvars of bs bound, then puts back the old
  ;; entries.
  (define (with-tyvars env bs thunk)
    (let* ([tbl (env-tyvars env)]
           [olds (map (lambda (b) (hashtable-lookup tbl (name-serial (bndr-name b))))
                      bs)])
      (bind-tyvars! env bs)
      (let ([x (thunk)])
        (for-each (lambda (b old)
                    (match b
                      [(core:tybndr name _)
                       (if old
                           (hashtable-set! tbl (name-serial name) old)
                           (hashtable-delete! tbl (name-serial name)))]
                      [(core:id _ _ _ _) (void)]
                      [(core:cobndr _ _) (void)]))
                  bs olds)
        x)))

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

  ;; Is it certain that a function of TYPE ty can't have n params
  ;; after flattening? Walks the arrows, summing the rep-width of each
  ;; param (a coercion forall is one zero param). Certain when the sum
  ;; jumps over n (a tuple param across it), or when the walk ends at
  ;; a data or prim tycon (not FUN) below n. Else it fits or is not
  ;; known: a newtype result (IO a hides arrows), a type var, a family,
  ;; a param of unknown rep (Note [Arity from TYPE] in (vhc backend
  ;; cross-check)).
  (define (arity-mismatch? env ty n)
    (let loop ([ty ty] [scope '()] [sum 0])
      (if (>= sum n)
          (> sum n)
          (match ty
            [(core:forall b _ body)
             (match b
               [(core:tybndr _ _) (loop body (cons (make-tv-entry b none '()) scope) sum)]
               [(core:cobndr _ _) (loop body scope (+ sum 1))]
               [(core:id name _ _ _) (error 'arity-mismatch? "id in a forall" name)])]
            [(core:arrow _ _ arg res)
             (let ([r (type-rep env scope arg)])
               (if r (loop res scope (+ sum (rep-width r))) #f))]
            [(core:tv name)
             (let ([i (tv-inst scope name)])
               (if i (loop (fst i) (snd i) sum) #f))]
            [(core:tcon name _) (no-fun-tycon? env name)]
            ;; The rest is not known: a type app of a var, a cast.
            [(core:tapp _ _) #f]
            [(core:tprom _ _) #f]
            [(core:tnum _) #f]
            [(core:tstr _) #f]
            [(core:tchar _) #f]
            [(core:tcast _ _) #f]
            [(core:tco _) #f]))))

  ;; Is the tycon name a data or prim type, so never a function? FUN
  ;; is a function.
  (define (no-fun-tycon? env name)
    (let ([d (tycon-decl env name)])
      (if d
          (match d
            [(core:data _ _ _ _) #t]
            [(core:prim pname _ _)
             (match pname
               [(core:e _ _ occ) (not (string=? occ "FUN"))]
               [(core:l _ _) #f])]
            [(core:newtype _ _ _ _ _) #f]
            [(core:class _ _ _ _ _ _) #f]
            [(core:family _ _ _) #f]
            [(core:abstract _ _ _) #f]
            [(core:axiom _ _ _ _) #f])
          #f)))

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

  ;; Are the l names a and b the same local (occ and serial)? An e
  ;; name is never one.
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
  ;; a local lambda. Never an imported one: Note [Imported functions].
  (define (param-reps-of env name)
    (match name
      [(core:l _ _) (local-param-reps (local-of env name))]
      [(core:e _ _ _)
       (let ([t (lookup-top env name)])
         (if t
             (topinfo-param-reps t)
             (error 'param-reps-of "not a known fun" name)))]))

  ;; A new var occ%N of rep, N the next fresh serial (Note [Fresh
  ;; names]).
  (define (fresh! env occ rep evaluated?)
    (let ([serial (env-serial env)])
      (env-serial-set! env (+ serial 1))
      (ir:make-var (core:make-l occ serial) rep evaluated?)))

  ;;; Core helpers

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
