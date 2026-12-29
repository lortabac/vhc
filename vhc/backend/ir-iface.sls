;;; The backend interface of a module, from its IR (spec §9.2, D216).
;;; compile writes it as the .vbi. Schema: vhc/chr/iface.chr.
(library (vhc backend ir-iface)
  (export ir->iface)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc backend names) top-symbol root-main?)
          (only (vhc backend core-iface) exported-occs decls->tycons sort-binders e-occ)
          (only (vhc backend imports) prim-module?)
          (only (vhc backend statics) static-entries)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types iface) iface:)
          (prefix (ychr ground-types ir) ir:))

  #| Note [Interface from the IR]

  Each top of the IR module gives a binder:

  - fun ps: fun (length ps). The params are flattened, so this is
    the arity after flattening (D89).
  - con C: static_con C.
  - pap f as: static_pap N, N = f's params less the atoms (both
    flattened). f is an own fun top: lowering makes a top pap only
    for those (Note [Top kinds] in (vhc backend rep)).
  - thunk: caf. string: unlifted.

  The statics come from the occs of the tops: each $static:K top is
  one entry (static-entries, Note [Static forms] in (vhc backend
  statics)). The capi flag is #t when the module has a C stub: a capi
  entry or a foreign export (Notes [capi stubs] and [Export stubs] in
  (vhc backend capi)).

  The rep is the top var's, exported is the export list's
  (exported-occs). GHC's root main, :Main.main, gives no binder (Note
  [Own names are occs] in iface.chr), but its uses are refs (Note
  [Refs from the IR]). The tycons come from the decls, by
  the rule of (vhc backend core-iface), so codegen and the .vbi
  agree.

  The kinds are the ones top-kind gave lowering. top-kind uses no
  imported kinds (D216), so the Core-only iface (vcore->iface) gives
  the same binders. The tests check it.
  |#

  ;; The iface of the IR module m. core-hash: the hash of its .vcore
  ;; (Note [Core hash] in iface.chr). runtime: the runtime hash (Note
  ;; [Runtime hash] there). See Note [Interface from the IR].
  (define (ir->iface m core-hash runtime)
    (let* ([unit (ir:module-unit m)]
           [mname (ir:module-module m)]
           [exported (exported-occs unit mname (ir:module-exports m))]
           [all (ir:module-binds m)]
           [tops (filter (lambda (t)
                           (not (root-main? (ir:var-name (ir:top-bndr t)))))
                         all)]
           [funs (fun-params tops)])
      (iface:make-iface unit mname (ir:module-level m) core-hash runtime
                        (sort-binders (map (lambda (t) (top->binder funs exported t))
                                           tops))
                        (decls->tycons (ir:module-decls m))
                        (module-refs unit mname all)
                        (static-entries unit mname
                                        (map (lambda (t)
                                               (e-occ (ir:var-name (ir:top-bndr t))))
                                             tops))
                        (or (pair? (ir:module-capis m))
                            (pair? (ir:module-fexports m))))))

  ;;; Binders

  ;; The param count of each fun top of tops, by symbol.
  (define (fun-params tops)
    (let ([t (make-eq-hashtable)])
      (for-each (lambda (top)
                  (match (ir:top-rhs top)
                    [(ir:fun ps _ _)
                     (hashtable-set! t (top-symbol (ir:var-name (ir:top-bndr top)))
                                     (length ps))]
                    [(ir:thunk _) (void)]
                    [(ir:con _ _) (void)]
                    [(ir:pap _ _) (void)]
                    [(ir:string _) (void)]))
                tops)
      t))

  (define (top->binder funs exported t)
    (let* ([v (ir:top-bndr t)]
           [occ (e-occ (ir:var-name v))])
      (iface:make-binder occ (rhs-kind funs (ir:top-rhs t)) (ir:var-rep v)
                         (hashtable-contains? exported occ))))

  ;; The kind of a top whose rhs is rhs. funs: fun-params.
  (define (rhs-kind funs rhs)
    (match rhs
      [(ir:fun ps _ _) (iface:make-fun (length ps))]
      [(ir:thunk _) iface:caf]
      [(ir:con name _) (iface:make-static_con name)]
      [(ir:pap f as)
       (let ([n (hashtable-lookup funs (top-symbol (ir:var-name f)))])
         (if n
             (iface:make-static_pap (- n (length as)))
             (error 'rhs-kind "top pap of no own fun top" (ir:var-name f))))]
      [(ir:string _) iface:unlifted]))

  ;;; Refs

  #| Note [Refs from the IR]

  The refs are the modules of the e names the tops use, :Main.main
  included (its runMainIO is a ref of Main): in a use
  atom, as the fn of a call, apply or pap, and as the con of a con or
  an acon. The module itself and GHC.Internal.Prim are left out: Prim
  has no object (D99). Binders are not walked: an e binder is an own
  top, and the rest are l names.

  A ref is static when a field of a con top names a top of that
  module, lazy or strict: the object reads it at load (Note [Static
  refs] in iface.chr, D213 (9)). A con name is never a static ref,
  nor is anything in a fun, a thunk or a pap. One ref per module,
  sorted by unit, then module.
  |#

  ;; The refs of a module: one entry per (unit, module), keyed by
  ;; ref-key. unit, mname: the module's own, left out.
  (define-record-type refs
    (fields unit mname table)
    (sealed #t))

  ;; The key of unit:module in the table. The length makes it one to
  ;; one: a unit may hold any char.
  (define (ref-key unit module)
    (string-append (number->string (string-length unit)) " " unit module))

  ;; The refs of tops, sorted. See Note [Refs from the IR].
  (define (module-refs unit mname tops)
    (let ([rs (make-refs unit mname (make-hashtable string-hash string=?))])
      (for-each (lambda (t) (top-refs! rs t)) tops)
      (list-sort ref<? (vector->list (hashtable-values (refs-table rs))))))

  (define (ref<? a b)
    (let ([x (iface:ref-dep a)]
          [y (iface:ref-dep b)])
      (or (string<? (core:dep-unit x) (core:dep-unit y))
          (and (string=? (core:dep-unit x) (core:dep-unit y))
               (string<? (core:dep-module x) (core:dep-module y))))))

  ;; Adds the module of name, static or not. A module already there
  ;; becomes static when static? is #t.
  (define (add-ref! rs name static?)
    (match name
      [(core:e u m _)
       (unless (or (and (string=? u (refs-unit rs)) (string=? m (refs-mname rs)))
                   (prim-module? u m))
         (let* ([t (refs-table rs)]
                [k (ref-key u m)]
                [old (hashtable-lookup t k)])
           (if old
               (when (and static? (not (iface:ref-static old)))
                 (hashtable-set! t k (iface:make-ref (iface:ref-dep old) #t)))
               (hashtable-set! t k (iface:make-ref (core:make-dep u m) static?)))))]
      [(core:l _ _) (void)]))

  ;; A con top's field atoms are static refs, nothing else is.
  (define (top-refs! rs t)
    (match (ir:top-rhs t)
      [(ir:con name as)
       (add-ref! rs name #f)
       (for-each (lambda (a) (atom-refs! rs a #t)) as)]
      [(ir:fun _ _ _) (rhs-refs! rs (ir:top-rhs t))]
      [(ir:thunk _) (rhs-refs! rs (ir:top-rhs t))]
      [(ir:pap _ _) (rhs-refs! rs (ir:top-rhs t))]
      [(ir:string _) (void)]))

  (define (atom-refs! rs a static?)
    (match a
      [(ir:use v) (add-ref! rs (ir:var-name v) static?)]
      [(ir:lit _) (void)]
      [(ir:str _) (void)]
      [(ir:void) (void)]))

  (define (atoms-refs! rs as)
    (for-each (lambda (a) (atom-refs! rs a #f)) as))

  (define (rhs-refs! rs rhs)
    (match rhs
      [(ir:fun _ body _) (expr-refs! rs body)]
      [(ir:thunk body) (expr-refs! rs body)]
      [(ir:con name as)
       (add-ref! rs name #f)
       (atoms-refs! rs as)]
      [(ir:pap f as)
       (add-ref! rs (ir:var-name f) #f)
       (atoms-refs! rs as)]
      [(ir:string _) (void)]))

  (define (expr-refs! rs e)
    (match e
      [(ir:atom a) (atom-refs! rs a #f)]
      [(ir:call f as)
       (add-ref! rs (ir:var-name f) #f)
       (atoms-refs! rs as)]
      [(ir:apply f as)
       (add-ref! rs (ir:var-name f) #f)
       (atoms-refs! rs as)]
      [(ir:prim _ as _ _) (atoms-refs! rs as)]
      [(ir:let _ rhs body)
       (rhs-refs! rs rhs)
       (expr-refs! rs body)]
      [(ir:letrec bs body)
       (for-each (lambda (b) (rhs-refs! rs (ir:bind-rhs b))) bs)
       (expr-refs! rs body)]
      [(ir:eval _ rhs body)
       (expr-refs! rs rhs)
       (expr-refs! rs body)]
      [(ir:case a alts)
       (atom-refs! rs a #f)
       (for-each (lambda (alt) (alt-refs! rs alt)) alts)]
      [(ir:join _ _ rhs body)
       (expr-refs! rs rhs)
       (expr-refs! rs body)]
      [(ir:joinrec js body)
       (for-each (lambda (j) (expr-refs! rs (ir:jbind-rhs j))) js)
       (expr-refs! rs body)]
      [(ir:jump _ as) (atoms-refs! rs as)]
      [(ir:values as) (atoms-refs! rs as)]
      [(ir:let-values _ rhs body)
       (expr-refs! rs rhs)
       (expr-refs! rs body)]))

  (define (alt-refs! rs alt)
    (match (ir:alt-con alt)
      [(core:acon name) (add-ref! rs name #f)]
      [(core:alit _) (void)]
      [(core:default) (void)])
    (expr-refs! rs (ir:alt-rhs alt))))
