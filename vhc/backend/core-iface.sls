;;; The backend interface of a module, from its Core alone (spec
;;; §9.2, D195, D216). compile writes the .vbi from the IR (vhc
;;; backend ir-iface); this one is kept: see Note [Core-only
;;; interface].
(library (vhc backend core-iface)
  (export
    ;; The iface of a module
    vcore->iface
    ;; Its parts, for tests and other libraries
    decl->tycon decl-name e-occ
    ;; Shared with (vhc backend ir-iface)
    exported-occs decls->tycons sort-binders
    ;; The tycons of decls, for codegen (S04.T03)
    named-tycons extdecl-tycons)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc backend iface) con-uid)
          (only (vhc backend names) top-symbol)
          (only (vhc backend statics) static-entries)
          (vhc backend rep)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types iface) iface:))

  #| Note [Core-only interface]

  vcore->iface builds an iface from Core alone, with no lowering and
  no imported facts. compile writes the one ir->iface builds from the
  IR (D216). This one stays for two reasons:

  - T07's "interfaces first" pass for hs-boot cycles needs the
    binder kinds before anything is lowered. Binder kinds need no
    imported facts (top-kind takes none: D216), so Core is enough.
  - The tests check that both agree, binder by binder and tycon by
    tycon (tests/unit/lower.ss).

  What it holds:

  - level, core_hash, runtime and tycons: as ir->iface.
  - binders: the kind is top-kind's in (vhc backend rep) (Note [Top
    kinds] there). Lowering builds each top by the same rule, so the
    IR and this iface agree.
    - exported: the module's export list names it (nsvar, nsfield,
      with this unit and module). See Note [Binder kinds] in
      iface.chr: it says nothing about who may use the binder.
  - statics: static-entries over the occs of the tops (Note [Static
    forms] in (vhc backend statics)), as ir->iface.
  - refs are '(). Lowering drops some references (seq, coerce, the
    magic ids) and adds others, so refs found in Core would be wrong.
    Only ir->iface has them.

  GHC's root main, :Main.main, is not a binder: its occ main would
  clash with the module's own main (Note [Own names are occs] in
  iface.chr). No module imports :Main, and the runner finds it by its
  symbol, main::Main.main.
  |#

  ;; The iface of the module v. core-hash is the hash of its .vcore
  ;; (Note [Core hash] in iface.chr), runtime the runtime's (Note
  ;; [Runtime hash] there). See Note [Core-only interface].
  (define (vcore->iface v core-hash runtime)
    (let* ([h (cf:vcore-header v)]
           [unit (core:header-unit h)]
           [mname (core:header-module h)]
           [env (make-env (con-table v) (make-eq-hashtable) (make-eq-hashtable)
                          (new-kind-memo) (make-eq-hashtable))]
           [exported (exported-occs unit mname (core:header-exports h))])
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
                    (hashtable-set! (env-tops env) (top-symbol (top-name t)) t))
                  tops)
        (iface:make-iface unit mname (core:flags-level (core:header-flags h)) core-hash
                          runtime
                          (sort-binders
                           (map (lambda (t) (top->binder env exported t)) tops))
                          (decls->tycons (cf:vcore-decls v))
                          '() (static-entries unit mname (map top-occ tops)) #f))))

  ;; bs sorted by occ (Note [Own names are occs] in iface.chr).
  (define (sort-binders bs)
    (list-sort (lambda (a b) (string<? (iface:binder-occ a) (iface:binder-occ b))) bs))

  ;; The tycons of the decls ds that have one, sorted by occ.
  (define (decls->tycons ds)
    (list-sort (lambda (a b) (string<? (iface:tycon-occ a) (iface:tycon-occ b)))
               (fold-right (lambda (d acc)
                             (let ([t (decl->tycon d)])
                               (if t (cons t acc) acc)))
                           '()
                           ds)))

  ;;; Binders

  ;; What the binder kinds need. known: the cons by worker symbol
  ;; (con-table). reps: the rep of each extid, by symbol. tops: the
  ;; own binders, by symbol. memo: their kinds (new-kind-memo in (vhc
  ;; backend rep)). idkinds: the kind of each extid, by symbol.
  (define-record-type env
    (fields known reps tops memo idkinds)
    (sealed #t))

  ;; An own top-level binder: its name (an e name), occ, rep and rhs.
  (define-record-type top
    (fields name occ rep rhs)
    (sealed #t))

  ;; The occs that module unit:mname exports as values (nsvar,
  ;; nsfield): a set. An export of another module's name (a
  ;; re-export) is not ours, even with the same occ.
  (define (exported-occs unit mname exports)
    (let ([occs (make-hashtable string-hash string=?)])
      (for-each (lambda (x)
                  (match x
                    [(core:export ns name)
                     (when (value-ns? ns)
                       (match name
                         [(core:e u m occ)
                          (when (and (string=? u unit) (string=? m mname))
                            (hashtable-set! occs occ #t))]
                         [(core:l _ _) (void)]))]))
                exports)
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
  ;; [Core-only interface]).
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
    (iface:make-binder (top-occ t) (binder-kind env t) (top-rep t)
                       (hashtable-contains? exported (top-occ t))))

  ;; The kind of t, found once (top-kind in (vhc backend rep)).
  ;; lower-env's add-top! does the same for lowering.
  (define (binder-kind env t)
    (memo-kind! (env-memo env) (top-name t) (top-rep t) (top-rhs t) (iface-facts env)))

  ;; What top-kind needs, from env.
  (define (iface-facts env)
    (make-top-facts (lambda (name) (lookup-con (env-known env) name))
                    (lambda (name) (extid-fact (env-idkinds env) name))
                    (lambda (name) (extid-fact (env-reps env) name))
                    (lambda (name) (own-kind env name))
                    (lambda (name) (param-reps (top-rhs (known-top env name))))))

  ;; The kind of the own top name, or none when it is no own top or its
  ;; kind is being found.
  (define (own-kind env name)
    (let ([t (own-top env name)])
      (if t
          (memo-own-kind! (env-memo env) name (top-rep t) (top-rhs t) (iface-facts env))
          none)))

  (define (own-top env name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (env-tops env) (top-symbol name))]
      [(core:l _ _) none]))

  ;; The own top name, which must be one.
  (define (known-top env name)
    (or (own-top env name) (error 'known-top "no own top" name)))

  ;; The entry of the extid name in table (its kind or rep), or none.
  (define (extid-fact table name)
    (match name
      [(core:e _ _ _) (hashtable-lookup table (top-symbol name))]
      [(core:l _ _) none]))

  ;;; Constructors

  ;; The constructors of v's decls and extdecls, by worker symbol: the
  ;; con and its decl.
  (define (con-table v)
    (let ([t (make-eq-hashtable)])
      (define (add! d)
        (for-each (lambda (c)
                    (match (core:con-worker c)
                      [(core:e _ _ _)
                       (hashtable-set! t (top-symbol (core:con-worker c))
                                       (pair c d))]
                      [(core:l _ _) (void)]))
                  (decl-cons d)))
      (for-each add! (cf:vcore-decls v))
      (for-each (lambda (x) (add! (core:extdecl-decl x))) (cf:vcore-extdecls v))
      t))

  ;; The con and decl of the worker name, or none.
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

  ;; The tycons of the decls ds that have one, each with the decl's
  ;; name: codegen's facts of the cons (S04.T03). The rule is the
  ;; iface's, so codegen and the .vbi agree.
  (define (named-tycons ds)
    (fold-right (lambda (d acc)
                  (let ([t (decl->tycon d)])
                    (if t (cons (pair (decl-name d) t) acc) acc)))
                '()
                ds))

  ;; The tycons of v's extdecls, as named-tycons gives them: the
  ;; importer's view. compile reads them from the imports' .vbi
  ;; (imports-tycons in (vhc backend imports)); this one is for tests.
  (define (extdecl-tycons v)
    (named-tycons (map core:extdecl-decl (cf:vcore-extdecls v))))

  ;; The name of a decl.
  (define (decl-name d)
    (match d
      [(core:data name _ _ _) name]
      [(core:newtype name _ _ _ _) name]
      [(core:class name _ _ _ _ _) name]
      [(core:prim name _ _) name]
      [(core:family name _ _) name]
      [(core:abstract name _ _) name]
      [(core:axiom name _ _ _) name]))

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
      [(core:l _ _) (error 'e-occ "l name" name)])))
