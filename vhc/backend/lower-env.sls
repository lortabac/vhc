;;; The environment of lowering (spec §7.3): what (vhc backend lower)
;;; looks up about names. Tables built once per module, the local
;;; scope and the fresh-name counter of the current entry. No lowering
;;; logic here.
(library (vhc backend lower-env)
  (export
    ;; The env
    make-lower-env
    ;; Names
    lookup-con lookup-ext extinfo-kind lookup-top topinfo-var
    ;; Locals of the current entry
    begin-entry! bind-local! bind-id! bind-local-fun! unbind-local! var-of how-of
    param-reps-of fresh! bind-tyvars! unbind-tyvars!
    ;; Reps from Core types
    type-of type-reps type-rep
    ;; Core helpers
    peel value-bndr? bndr-name max-bndr-serial
    ;; Constructors and own tops (bind-local-fun! is for T01c)
    conref-con conref-decl con-arity con-strict? con-arg-reps con-rep
    topinfo-how topinfo-param-reps)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc backend names) top-symbol)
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
  |#

  #| Note [Reps from types]

  Erased Core has no rep on an arg, only on binders. When the callee
  is not a known fun, the reps of its params come from its TYPE: a
  local id's, an own top's or an extid's. type-reps walks the spine
  (foralls, arrows) and type-rep takes the rep of each param type
  from its kind (TYPE or CONSTRAINT of a RuntimeRep, as kind-rep in
  (vhc core lint)):
  - an arrow is lifted; a forall over a type binder has its body's
    rep, a forall over a coercion binder is lifted (a function of a
    zero-width arg: GHC's Note [Weird typing rule for ForAllTy]);
  - a tcon has its decl's kind (tycons, by name);
  - a tv has its binder's kind: a forall on the way, or a type lam
    around the code (bind-tyvars!);
  - a tapp has the result of its fn's kind.
  No substitution: a rep that depends on a type arg (a levity var, a
  type family of kind TYPE r, an unboxed tuple) is none, unknown.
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
  ;; binders in scope, by serial (Note [Reps from types]).
  (define-record-type env
    (fields unit module cons exts tops imported-arity tycons
            (mutable scope) (mutable serial) (mutable tyvars))
    (sealed #t))

  ;; A tycon: how many binders it has, and its kind after them.
  (define-record-type tycon
    (fields arity kind)
    (sealed #t))

  ;; A constructor: the con and its decl.
  (define-record-type conref
    (fields con decl)
    (sealed #t))

  ;; An extid: the var of a use, its kind and its TYPE.
  (define-record-type extinfo
    (fields var kind type)
    (sealed #t))

  ;; An own top-level binder: the var of a use, how it is bound, and
  ;; the reps of its value parameters when it is a lambda ('() if not),
  ;; and its TYPE.
  (define-record-type topinfo
    (fields var how param-reps type)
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
                          (make-eqv-hashtable))])
      (for-each (lambda (d) (add-decl! env d)) (cf:vcore-decls v))
      (for-each (lambda (x) (add-decl! env (core:extdecl-decl x))) (cf:vcore-extdecls v))
      (for-each (lambda (x) (add-ext! env x)) (cf:vcore-extids v))
      (for-each (lambda (b) (add-tops! env b)) (cf:vcore-binds v))
      env))

  ;;; Constructors and tycons

  (define (add-decl! env d)
    (add-cons! env d)
    (let ([t (decl-tycon d)])
      (when t
        (hashtable-set! (env-tycons env) (top-symbol (fst t)) (snd t)))))

  ;; The name and tycon of a decl that has a kind.
  (define (decl-tycon d)
    (let ([mk (lambda (name tcbs kind)
                (some (pair name (make-tycon (length tcbs) kind))))])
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
      [(core:data _ _ kind _) (kind-rep kind)]
      [(core:newtype _ _ kind _ _) (kind-rep kind)]
      [(core:class _ _ kind _ _ _) (kind-rep kind)]
      [(core:prim _ _ _) none]
      [(core:family _ _ _) none]
      [(core:abstract _ _ _) none]
      [(core:axiom _ _ _ _) none]))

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

  (define (add-tops! env b)
    (match b
      [(core:nonrec bndr rhs) (add-top! env bndr rhs)]
      [(core:rec defs)
       (for-each (lambda (d)
                   (match d
                     [(core:def bndr rhs) (add-top! env bndr rhs)]))
                 defs)]))

  ;; Records bndr = rhs. A lambda, after peel, is a known_fun of its
  ;; value binders: an id or a cobndr counts 1 (D29). Its var is
  ;; evaluated. Anything else is unknown, evaluated only when not
  ;; lifted.
  (define (add-top! env bndr rhs)
    (match bndr
      [(core:id name ty rep _)
       (let-values ([(bndrs body) (peel rhs)])
         (let* ([params (filter value-bndr? bndrs)]
                [fun? (pair? params)]
                [how (if fun? (lower:make-known_fun (length params)) lower:unknown)]
                [v (ir:make-var name rep (or fun? (not (core:lifted? rep))))])
           (hashtable-set! (env-tops env) (top-symbol name)
                           (make-topinfo v how (map bndr-rep params) ty))))]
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
    (let ([ty (match b
                [(core:id _ ty _ _) (some ty)]
                [(core:cobndr _ _) none]
                [(core:tybndr name _) (error 'bind-id! "type binder" name)])])
      (put-local! env (make-local v how '() ty))))

  ;; Puts the l var v in scope, a local lambda whose value params have
  ;; the reps reps.
  (define (bind-local-fun! env v reps)
    (put-local! env (make-local v (lower:make-known_fun (length reps)) reps none)))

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

  ;; The reps of the first n value params of a callee of TYPE ty, then
  ;; the rep of what is left: n+1 opt reps, none where unknown.
  (define (type-reps env ty n)
    (let loop ([ty ty] [tvs '()] [n n])
      (cond
        [(= n 0) (list (type-rep env tvs ty))]
        [else
         (match ty
           [(core:forall b _ body)
            (match b
              [(core:tybndr _ _) (loop body (cons b tvs) n)]
              [(core:cobndr _ _) (cons (some core:zero) (loop body tvs (- n 1)))]
              [(core:id name _ _ _) (error 'type-reps "id in a forall" name)])]
           [(core:arrow _ _ arg res) (cons (type-rep env tvs arg) (loop res tvs (- n 1)))]
           ;; Else the spine ends (a tv, a tcon, …): the rest is unknown.
           [else (make-list (+ n 1) none)])])))

  ;; The rep of a value of type ty, or none. tvs: the forall binders
  ;; around ty.
  (define (type-rep env tvs ty)
    (match ty
      [(core:arrow _ _ _ _) (some core:lifted)]
      [(core:forall b _ body)
       (match b
         [(core:tybndr _ _) (type-rep env (cons b tvs) body)]
         [(core:cobndr _ _) (some core:lifted)]
         [(core:id name _ _ _) (error 'type-rep "id in a forall" name)])]
      [else (let ([k (kind-of env tvs ty)]) (and k (kind-rep k)))]))

  ;; The kind of ty, for a tv, tcon or tapp. Else none.
  (define (kind-of env tvs ty)
    (match ty
      [(core:tv name) (tyvar-kind env tvs name)]
      [(core:tapp fn _) (let ([k (kind-of env tvs fn)]) (and k (kind-result k)))]
      [(core:tcon name args)
       (let ([t (hashtable-lookup (env-tycons env) (top-symbol name))]
             [n (length args)])
         (and t (<= (tycon-arity t) n)
              (kind-apply (tycon-kind t) (- n (tycon-arity t)))))]
      [else none]))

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

  ;; The kind of the type var name: a binder in tvs, or a type lam
  ;; binder in scope.
  (define (tyvar-kind env tvs name)
    (let ([b (or (find (lambda (b) (same-name? (bndr-name b) name)) tvs)
                 (hashtable-lookup (env-tyvars env) (name-serial name)))])
      (cond
        [(not b) none]
        [(not (same-name? (bndr-name b) name)) none]
        [else
         (match b
           [(core:tybndr _ kind) (some kind)]
           [(core:id _ _ _ _) none]
           [(core:cobndr _ _) none])])))

  (define (same-name? a b)
    (match a
      [(core:l occ serial)
       (match b
         [(core:l occ2 serial2) (and (= serial serial2) (string=? occ occ2))]
         [(core:e _ _ _) #f])]
      [(core:e _ _ _) #f]))

  ;; The rep of a value whose kind is k: TYPE or CONSTRAINT of a
  ;; RuntimeRep. Else none.
  (define (kind-rep k)
    (match k
      [(core:tcon name (cons rr ()))
       (if (or (ghc-name? name "GHC.Internal.Prim" "TYPE")
               (ghc-name? name "GHC.Internal.Prim" "CONSTRAINT"))
           (runtime-rep rr)
           none)]
      [else none]))

  ;; The rep a RuntimeRep type stands for, or none.
  (define (runtime-rep rr)
    (match rr
      [(core:tprom name args)
       (cond
         [(types-name? name "BoxedRep")
          (match args
            [(cons (core:tprom l ()) ())
             (cond
               [(types-name? l "Lifted") (some core:lifted)]
               [(types-name? l "Unlifted") (some core:unlifted)]
               [else none])]
            [else none])]
         [(types-name? name "TupleRep")
          (match args
            [(cons (core:tprom nil _) ())
             (if (types-name? nil "[]") (some core:zero) none)]
            [else none])]
         [(null? args) (scalar-rep name)]
         [else none])]
      ;; Synonyms (LiftedRep, …) are expanded in Core (spec §6.1).
      [else none]))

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
