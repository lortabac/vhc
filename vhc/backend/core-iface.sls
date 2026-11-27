;;; The backend interface of a module, from its Core (spec §9.2,
;;; D195). vhc-backend compile writes it until lowering exists: see
;;; Note [Provisional interface].
(library (vhc backend core-iface)
  (export
    ;; The iface of a module
    vcore->iface
    ;; Its part, for tests. S04.T06 builds the final iface from it.
    decl->tycon)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc backend iface) con-uid)
          (only (vhc backend names) top-symbol)
          (vhc backend rep)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types iface) iface:))

  #| Note [Provisional interface]

  vcore->iface builds the .vbi from Core alone. Some parts are final,
  some are not:

  - level, core_hash and tycons are final: they need only Core.
  - binders are provisional. S04.T06 computes them again from the IR.
    Here the kind comes from the rhs, after peeling cast and lam (as
    GHC's manifestArity):
    - fun N: a lam with a value binder (an id or a cobndr). N is the
      arity after flattening: a tybndr counts 0, a cobndr 1, an id
      its rep-width (Note [One rule for both sides] in (vhc backend rep)).
    - unlifted: an addr binder bound to a string literal. Any other
      non-lifted top-level binder is a bug: GHC allows only these.
    - static_con C: (var C) or (app (var C) args), C a constructor
      of an own decl or of an extdecl, saturated (as many value args
      as REPARGs), each value arg an atom (var, lit, coarg, or a cast
      of one) but not a con or another var that is no IR atom
      (no-atom-var? in (vhc backend rep): a primop, …), nor a string,
      label or bignat literal:
      in the IR these are no atoms, lowering binds them, and a top
      has no place for that (Note [Static tops] in (vhc backend
      lower-env)). An arg in a strict field must also
      be a value: a lit, a coarg, a cast of a value, a non-lifted var,
      or an own binder that is a static_con, a fun, a static_pap or
      unlifted. A saturated worker evaluates its strict args (GHC's
      Note [Strict fields in Core]), so with a thunk there the binder
      is a caf. A binder on a strict cycle (itself included) is a caf.
      So a static con can need other own static binders: the final
      builder (S04) must build them in dependency order and never show
      a placeholder in a strict field. For an erased C the single arg
      is classified instead (Note [Binder kinds] in iface.chr).
    - exported: the module's export list names it (nsvar, nsfield,
      with this unit and module). See Note [Binder kinds] in
      iface.chr: it says nothing about who may use the binder.
    - caf: anything else, aliases included.
    static_pap is never made here: it needs the arity of imported
    functions.
  - refs are '(): S04.T06 computes them from the IR. Lowering drops
    some references (seq, coerce, the magic ids) and adds others, so
    refs found in Core would be wrong.

  GHC's root main, :Main.main, is not a binder: its occ main would
  clash with the module's own main (Note [Own names are occs] in
  iface.chr). No module imports :Main, and the runner finds it by its
  symbol, main::Main.main.
  |#

  ;; The iface of the module v. core-hash is the hash of its .vcore
  ;; (Note [Core hash] in iface.chr). See Note [Provisional interface].
  (define (vcore->iface v core-hash)
    (let* ([h (cf:vcore-header v)]
           [unit (core:header-unit h)]
           [mname (core:header-module h)]
           [env (make-env (con-table v) (make-eq-hashtable) (make-eq-hashtable)
                          (make-eq-hashtable) (make-eq-hashtable) (make-eq-hashtable))]
           [exported (exported-occs h)]
           [tycons (fold-right (lambda (d acc)
                                 (let ([t (decl->tycon d)])
                                   (if t (cons t acc) acc)))
                               '()
                               (cf:vcore-decls v))])
      (for-each (lambda (x)
                  (hashtable-set! (env-reps env) (top-symbol (core:extid-name x))
                                  (core:extid-rep x))
                  (hashtable-set! (env-idkinds env) (top-symbol (core:extid-name x))
                                  (core:extid-kind x)))
                (cf:vcore-extids v))
      (let ([tops (fold-right (lambda (b acc) (append (bind-tops unit mname b) acc))
                              '()
                              (cf:vcore-binds v))])
        (for-each (lambda (t)
                    (let ([sym (top-symbol (top-name t))])
                      (hashtable-set! (env-reps env) sym (top-rep t))
                      (hashtable-set! (env-tops env) sym t)))
                  tops)
        (iface:make-iface unit mname (core:flags-level (core:header-flags h)) core-hash
                          (list-sort (lambda (a b) (string<? (iface:binder-occ a)
                                                             (iface:binder-occ b)))
                                     (map (lambda (t) (top->binder env exported t)) tops))
                          (list-sort (lambda (a b) (string<? (iface:tycon-occ a)
                                                             (iface:tycon-occ b)))
                                     tycons)
                          '()))))

  ;;; Binders

  ;; What the binder kinds need. known: the cons by worker symbol
  ;; (con-table). reps: the rep of each own binder and extid, by
  ;; symbol. tops: the own binders, by symbol. kinds: the kinds found
  ;; so far. busy: the binders whose kind is being found (a set), so a
  ;; cycle stops. idkinds: the kind of each extid, by symbol.
  (define-record-type env
    (fields known reps tops kinds busy idkinds)
    (sealed #t))

  ;; An own top-level binder: its name (an e name), occ, rep and rhs.
  (define-record-type top
    (fields name occ rep rhs)
    (sealed #t))

  ;; The occs of this module that the header exports as values (nsvar,
  ;; nsfield). An export of another module's name (a re-export) is not
  ;; ours, even with the same occ.
  (define (exported-occs h)
    (let ([occs (make-hashtable string-hash string=?)])
      (for-each (lambda (x)
                  (match x
                    [(core:export ns name)
                     (when (value-ns? ns)
                       (match name
                         [(core:e u m occ)
                          (when (and (string=? u (core:header-unit h))
                                     (string=? m (core:header-module h)))
                            (hashtable-set! occs occ #t))]
                         [(core:l _ _) (void)]))]))
                (core:header-exports h))
      occs))

  (define (value-ns? ns)
    (match ns
      [(core:nsvar) #t]
      [(core:nsfield) #t]
      [(core:nsdata) #f]
      [(core:nstc) #f]))

  ;; The own binders of one top-level bind.
  (define (bind-tops unit mname b)
    (match b
      [(core:nonrec bndr rhs) (bndr->tops unit mname bndr rhs)]
      [(core:rec defs)
       (fold-right (lambda (d acc)
                     (match d
                       [(core:def bndr rhs)
                        (append (bndr->tops unit mname bndr rhs) acc)]))
                   '()
                   defs)]))

  ;; bndr = rhs as a list of one top, or none for :Main.main (Note
  ;; [Provisional interface]).
  (define (bndr->tops unit mname bndr rhs)
    (match bndr
      [(core:id name _ rep _)
       (match name
         [(core:e u m occ)
          (cond
            [(and (string=? m ":Main") (not (string=? mname ":Main"))) '()]
            [(not (and (string=? u unit) (string=? m mname)))
             (error 'bndr->tops "top-level binder of another module" name)]
            [else (list (make-top name occ rep rhs))])]
         [(core:l _ _) (error 'bndr->tops "top-level binder with an l name" name)])]
      [(core:tybndr name _) (error 'bndr->tops "top-level type binder" name)]
      [(core:cobndr name _) (error 'bndr->tops "top-level coercion binder" name)]))

  (define (top->binder env exported t)
    (iface:make-binder (top-occ t) (top-kind env t) (top-rep t)
                       (hashtable-contains? exported (top-occ t))))

  ;; The kind of t, found once.
  (define (top-kind env t)
    (let ([sym (top-symbol (top-name t))])
      (cond
        [(hashtable-lookup (env-kinds env) sym) => (lambda (k) k)]
        [else
         (hashtable-set! (env-busy env) sym #t)
         (let ([k (binder-kind env (top-name t) (top-rep t) (top-rhs t))])
           (hashtable-delete! (env-busy env) sym)
           (hashtable-set! (env-kinds env) sym k)
           k)])))

  ;; The kind of the top-level binder name, of rep, bound to rhs.
  (define (binder-kind env name rep rhs)
    (match rep
      [(core:lifted) (expr-kind env rhs)]
      [(core:addr)
       (if (string-lit? rhs)
           iface:unlifted
           (error 'binder-kind "addr top-level binder that is not a string" name))]
      [else (error 'binder-kind "non-lifted top-level binder that is not a string" name)]))

  (define (string-lit? e)
    (match e
      [(core:lit l) (core:string? l)]
      [else #f]))

  ;; The kind of a lifted rhs e.
  (define (expr-kind env e)
    (let-values ([(bndrs body) (peel e)])
      (if (exists value-bndr? bndrs)
          (iface:make-fun (fold-left (lambda (n b) (+ n (bndr-width b))) 0 bndrs))
          (body-kind env body))))

  ;; The binders of the lams at the top of e, through casts, and what
  ;; is left.
  (define (peel e)
    (match e
      [(core:lam bndrs body)
       (let-values ([(more rest) (peel body)])
         (values (append bndrs more) rest))]
      [(core:cast inner _) (peel inner)]
      [else (values '() e)]))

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

  ;; The kind of a body with no lam on top: a static con, or a caf.
  (define (body-kind env e)
    (match e
      [(core:var name) (con-kind env name '())]
      [(core:app (core:var name) args) (con-kind env name args)]
      [else iface:caf]))

  ;; static_con if name is a constructor and args a saturated list of
  ;; atoms, each one in a strict field a value (whnf-arg?), else caf.
  ;; An erased con is what its arg is. The coargs of the con's
  ;; existential cobndrs come first and are skipped (ex-co-count).
  (define (con-kind env name args)
    (let ([c (lookup-con (env-known env) name)]
          [all (filter (lambda (a) (not (core:tyarg? a))) args)])
      (cond
        [(not c) iface:caf]
        [(< (length all) (ex-co-count (fst c))) iface:caf]
        [else (con-vals-kind env name c (list-tail all (ex-co-count (fst c))))])))

  ;; con-kind of the con c (with its repr) applied to the value args
  ;; vals, its ex coargs gone.
  (define (con-vals-kind env name c vals)
    (cond
      [(not (= (length vals) (length (core:con-repargs (fst c))))) iface:caf]
      [(not (for-all atom-arg? vals)) iface:caf]
      [(iface:erased? (snd c)) (expr-kind env (car vals))]
      [(exists (lambda (a) (no-atom-arg? env a)) vals) iface:caf]
      [(not (strict-args-ok? env vals (core:con-repargs (fst c)))) iface:caf]
      [else (iface:make-static_con name)]))

  ;; Is each arg in a strict field (args and repargs side by side) a
  ;; value?
  (define (strict-args-ok? env args repargs)
    (cond
      [(or (null? args) (null? repargs)) #t]
      [(and (core:reparg-strict (car repargs)) (not (whnf-arg? env (car args)))) #f]
      [else (strict-args-ok? env (cdr args) (cdr repargs))]))

  ;; Is the atom e a value, so it can go in a strict field as it is? A
  ;; saturated worker evaluates its strict args (GHC's Note [Strict
  ;; fields in Core]), so a thunk there makes the binder a caf. A value
  ;; is a lit, a coarg, a cast of a value, a non-lifted var, or an own
  ;; binder that is a static_con, a fun, a static_pap or unlifted. An
  ;; imported lifted var is not known.
  (define (whnf-arg? env e)
    (match e
      [(core:lit _) #t]
      [(core:coarg _) #t]
      [(core:cast inner _) (whnf-arg? env inner)]
      [(core:var name) (whnf-var? env name)]
      [else #f]))

  (define (whnf-var? env name)
    (match name
      [(core:e _ _ _)
       (let* ([sym (top-symbol name)]
              [rep (hashtable-lookup (env-reps env) sym)]
              [t (hashtable-lookup (env-tops env) sym)])
         (cond
           [(and rep (not (core:lifted? rep))) #t]
           [(and t (not (hashtable-contains? (env-busy env) sym)))
            (value-kind? (top-kind env t))]
           [else #f]))]
      [(core:l _ _) #f]))

  (define (value-kind? k)
    (match k
      [(iface:fun _) #t]
      [(iface:static_con _) #t]
      [(iface:caf) #f]
      [(iface:static_pap _) #t]
      [(iface:unlifted) #t]))

  ;; A literal is an atom only when the IR has it as one (not a string,
  ;; a label or a bignat), as in lowering.
  (define (atom-arg? e)
    (match e
      [(core:var _) #t]
      [(core:lit l) (atom-lit? l)]
      [(core:coarg _) #t]
      [(core:cast inner _) (atom-arg? inner)]
      [else #f]))

  (define (atom-lit? l)
    (match l
      [(core:num _ _) #t]
      [(core:bignat _) #f]
      [(core:char _) #t]
      [(core:string _) #f]
      [(core:nulladdr) #t]
      [(core:label _ _) #f]))

  ;; The kind of the extid name, or none.
  (define (extid-kind env name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (env-idkinds env) (top-symbol name))]
      [(core:l _ _) none]))

  ;; Is the atom e a var that is no IR atom (a con, a primop, …: the
  ;; shared rule no-atom-var?), or a cast of one? Such an arg makes a
  ;; caf (Note [Provisional interface]).
  (define (no-atom-arg? env e)
    (match e
      [(core:var name)
       (no-atom-var? name (some? (lookup-con (env-known env) name)) (extid-kind env name))]
      [(core:cast inner _) (no-atom-arg? env inner)]
      [else #f]))

  ;;; Constructors

  ;; The constructors of v's decls and extdecls, by worker symbol: the
  ;; con and its repr.
  (define (con-table v)
    (let ([t (make-eq-hashtable)])
      (define (add! d)
        (for-each (lambda (c)
                    (match (core:con-worker c)
                      [(core:e _ _ _)
                       (hashtable-set! t (top-symbol (core:con-worker c))
                                       (pair c (con-repr d c)))]
                      [(core:l _ _) (void)]))
                  (decl-cons d)))
      (for-each add! (cf:vcore-decls v))
      (for-each (lambda (x) (add! (core:extdecl-decl x))) (cf:vcore-extdecls v))
      t))

  ;; The con and repr of the worker name, or none.
  (define (lookup-con known name)
    (match name
      [(core:e _ _ _) (hashtable-lookup known (top-symbol name))]
      [(core:l _ _) none]))

  ;;; Tycons

  ;; The tycon of a data, newtype, class or prim decl. none for the
  ;; others: they have no representation (Note [Representation facts]
  ;; in iface.chr).
  (define (decl->tycon d)
    (match d
      [(core:data name _ _ cs) (some (build-tycon d name iface:data cs))]
      [(core:newtype name _ _ con _) (some (build-tycon d name iface:newtype (list con)))]
      [(core:class name _ _ _ con _) (some (build-tycon d name iface:class (list con)))]
      [(core:prim name _ _) (some (build-tycon d name iface:prim '()))]
      [(core:family _ _ _) none]
      [(core:abstract _ _ _) none]
      [(core:axiom _ _ _ _) none]))

  (define (build-tycon d name dkind cs)
    (iface:make-tycon (e-occ name) dkind
                      (map (lambda (c) (con->dcon d c))
                           (list-sort (lambda (a b) (< (core:con-tag a) (core:con-tag b)))
                                      cs))))

  (define (con->dcon d c)
    (iface:make-dcon (e-occ (core:con-name c)) (core:con-tag c)
                     (map (lambda (a)
                            (iface:make-cfield (core:reparg-rep a) (core:reparg-strict a)))
                          (core:con-repargs c))
                     (con-repr d c)))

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

  ;; The repr class of c, a con of the decl d (Note [Representation
  ;; classes] in iface.chr).
  (define (con-repr d c)
    (match d
      [(core:newtype _ _ _ _ _) iface:erased]
      [(core:class _ _ _ _ _ unary?) (if unary? iface:erased (data-repr d c))]
      [else (data-repr d c)]))

  (define (data-repr d c)
    (let ([args (core:con-repargs c)])
      (cond
        [(list-con? d c ":") iface:pair]
        [(list-con? d c "[]") iface:nil]
        [(for-all (lambda (a) (core:zero? (core:reparg-rep a))) args) iface:tag]
        [(box-con? d c) iface:box]
        [else (iface:make-record (con-uid c))])))

  ;; Is c the con occ of GHC.Internal.Types.List?
  (define (list-con? d c occ)
    (match d
      [(core:data (core:e u m name) _ _ _)
       (and (string=? u "ghc-internal") (string=? m "GHC.Internal.Types")
            (string=? name "List") (string=? (e-occ (core:con-name c)) occ))]
      [else #f]))

  ;; The occ of an e name.
  (define (e-occ name)
    (match name
      [(core:e _ _ occ) occ]
      [(core:l _ _) (error 'e-occ "l name in a decl" name)])))
