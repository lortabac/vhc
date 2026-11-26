;;; Lowering: Core (spec §6.1) to the Lower IR (spec §7.3). The env and
;;; its tables are in (vhc backend lower-env).
(library (vhc backend lower)
  (export lower-vcore)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (vhc backend lower-env)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types ir) ir:)
          (prefix (ychr ground-types lower) lower:))

  #| Note [Lowering overview]

  lower-vcore walks each top-level entry once, in file order. Per
  entry begin-entry! resets the scope and the fresh serials.

  - Erasure: type args, casts and type binders go. A coarg is the
    zero-width void, as an arg and as a body (D172); a cobndr is a
    zero-width parameter, so arities agree with the iface (D29). A
    lam with only type binders is its body; an app with only type
    args is its head.
  - Atoms (trivial): a var, a literal (not a string, a label or a
    bignat), a coarg, and a cast, a type app or a type lam of one
    (as GHC's exprIsTrivial).
  - lower-tail: an expr in tail position is in WHNF (D123). See Note
    [Tail force] in ir.chr. lower-tail only looks at the node it
    gets, so every tail position is lowered with lower-tail: fun and
    thunk bodies, let, letrec and eval bodies, alt rhss.
  - lower-expr: an expr anywhere. A lam with value binders there is
    let f = fun … in f.
  - lower-top: a lambda (after peel) is a fun top.
  |#

  #| Note [Unsupported until]

  Lowering is built in steps. A construct that a later task handles
  raises (error 'lower "unsupported until S03.T0N: …" x), N the task.
  These are internal errors, not diags: Lint-clean Core is the
  input, and nothing here is the user's fault. vhc-backend compile
  does not call lowering yet (T07 wires it), so no check trips on
  them.
  |#

  ;;; Modules

  ;; The IR module of the vcore v. Raises on a construct lowering does
  ;; not do yet (Note [Unsupported until]).
  (define (lower-vcore v)
    (let* ([env (make-lower-env v)]
           [h (cf:vcore-header v)]
           [tops (lower-binds env (cf:vcore-binds v))])
      (ir:make-module (core:header-unit h) (core:header-module h)
                      (core:flags-level (core:header-flags h))
                      (core:header-exports h)
                      (cf:vcore-decls v)
                      tops
                      '())))

  ;; The tops of the entries bs, in order. let* keeps the effects
  ;; (fresh serials, errors) in entry order.
  (define (lower-binds env bs)
    (cond
      [(null? bs) '()]
      [else
       (let* ([ts (lower-bind env (car bs))]
              [rest (lower-binds env (cdr bs))])
         (append ts rest))]))

  ;; The tops of one entry, in order.
  (define (lower-bind env b)
    (begin-entry! env b)
    (match b
      [(core:nonrec bndr rhs)
       (list (lower-top env bndr rhs "T01c" "top-level binding that is not a lambda"))]
      [(core:rec defs) (lower-defs env defs)]))

  (define (lower-defs env defs)
    (cond
      [(null? defs) '()]
      [else
       (let* ([d (car defs)]
              [t (lower-top env (core:def-bndr d) (core:def-rhs d)
                            "T06" "top-level rec with a non-lambda")]
              [rest (lower-defs env (cdr defs))])
         (cons t rest))]))

  ;; The top bndr = rhs. Only lambdas so far: anything else is task's
  ;; (Note [Unsupported until]), what says what it is.
  (define (lower-top env bndr rhs task what)
    (let ([t (or (lookup-top env (bndr-name bndr))
                 (error 'lower-top "top-level binder not in the env" bndr))])
      (let-values ([(bndrs body) (peel rhs)])
        (if (exists value-bndr? bndrs)
            (ir:make-top (topinfo-var t) (lower-fun env bndrs body))
            (unsupported task what bndr)))))

  ;;; Errors

  ;; Raises the error of a construct that task (say "T01b") lowers.
  ;; See Note [Unsupported until].
  (define (unsupported task what x)
    (error 'lower (string-append "unsupported until S03." task ": " what) x))

  ;;; Binders

  ;; The fun of the lam binders bndrs over body (after peel). Type
  ;; binders go; the params are in scope in the body only.
  (define (lower-fun env bndrs body)
    (let ([params (map bndr->var (filter value-bndr? bndrs))])
      (for-each (lambda (p) (bind-local! env p lower:unknown)) params)
      (let ([body2 (lower-tail env body)])
        (for-each (lambda (p) (unbind-local! env p)) params)
        (ir:make-fun params body2 #f))))

  ;; The var of a value binder: evaluated when not lifted. A cobndr is
  ;; zero-width (D29).
  (define (bndr->var b)
    (match b
      [(core:id name _ rep _)
       (let ([scalar (lambda () (ir:make-var name rep #t))])
         (match rep
           [(core:lifted) (ir:make-var name rep #f)]
           [(core:unlifted) (scalar)]
           [(core:int) (scalar)]
           [(core:int8) (scalar)]
           [(core:int16) (scalar)]
           [(core:int32) (scalar)]
           [(core:int64) (scalar)]
           [(core:word) (scalar)]
           [(core:word8) (scalar)]
           [(core:word16) (scalar)]
           [(core:word32) (scalar)]
           [(core:word64) (scalar)]
           [(core:addr) (scalar)]
           [(core:float) (scalar)]
           [(core:double) (scalar)]
           [(core:zero) (scalar)]
           [(core:tuple _) (unsupported "T04" "binder of tuple rep" b)]
           [(core:sum _) (unsupported "T04" "binder of sum rep" b)]))]
      [(core:cobndr name _) (ir:make-var name core:zero #t)]
      [(core:tybndr name _) (error 'bndr->var "type binder" name)]))

  ;;; Expressions

  ;; e in tail position: its value is in WHNF (D123). A lifted var
  ;; that is not known-evaluated is forced: Note [Tail force] in
  ;; ir.chr. Only the node e lowers to is looked at, so callers lower
  ;; every tail position with lower-tail, never lower-expr: fun and
  ;; thunk bodies, let, letrec and eval bodies, alt rhss.
  (define (lower-tail env e)
    (let ([x (lower-expr env e)])
      (match x
        [(ir:atom (ir:use v))
         (if (and (core:lifted? (ir:var-rep v)) (not (ir:var-evaluated v)))
             (let ([y (fresh! env "y" core:lifted #t)])
               (ir:make-eval y x (ir:make-atom (ir:make-use y))))
             x)]
        [else x])))

  ;; e anywhere. Its value may be a thunk.
  (define (lower-expr env e)
    (let ([a (trivial env e)])
      (if a
          (ir:make-atom a)
          (match e
            [(core:var name) (lower-worker-var env name)]
            [(core:lit l) (lower-lit l)]
            [(core:app fn args) (lower-app env fn args)]
            [(core:lam _ _) (lower-lam env e)]
            [(core:let _ _) (unsupported "T01c" "let" e)]
            [(core:case _ _ _ _) (unsupported "T01c" "case" e)]
            [(core:cast inner _) (lower-expr env inner)]
            [(core:tyarg _) (error 'lower-expr "tyarg outside an argument position" e)]
            [(core:coarg _) (error 'lower-expr "coarg that is not an atom" e)]
            [(core:fcall _ _ _ _ _) (unsupported "T03" "foreign call" e)]))))

  ;; A var that is not an atom: a constructor worker.
  (define (lower-worker-var env name)
    (if (lookup-con env name)
        (unsupported "T01b" "constructor worker" name)
        (unsupported "T04" "worker with no constructor" name)))

  ;; A literal that is not an atom.
  (define (lower-lit l)
    (match l
      [(core:num _ _) (error 'lower-lit "literal that should be an atom" l)]
      [(core:bignat _) (unsupported "T06" "bignat literal" l)]
      [(core:char _) (error 'lower-lit "literal that should be an atom" l)]
      [(core:string _) (unsupported "T06" "string literal" l)]
      [(core:nulladdr) (error 'lower-lit "literal that should be an atom" l)]
      [(core:label _ _) (unsupported "T03" "label literal" l)]))

  ;; fn applied to args. With only type args it is fn. Else the head
  ;; says who lowers it (Note [Unsupported until]).
  (define (lower-app env fn args)
    (let ([e (core:make-app fn args)])
      (cond
        [(for-all core:tyarg? args) (lower-expr env fn)]
        [else
         (match (app-head fn)
           [(core:fcall _ _ _ _ _) (unsupported "T03" "foreign call" e)]
           [(core:var name)
            (let ([x (lookup-ext env name)])
              (cond
                [(prim-module? name) (unsupported "T03" "GHC.Internal.Prim id" e)]
                [(and x (core:primop? (extinfo-kind x))) (unsupported "T03" "primop" e)]
                [(lookup-con env name) (unsupported "T01b" "constructor worker" e)]
                [(and x (core:worker? (extinfo-kind x)))
                 (unsupported "T04" "worker with no constructor" e)]
                [else (unsupported "T01b" "application" e)]))]
           [else (unsupported "T01b" "application" e)])])))

  ;; The head of an application, through casts and nested apps.
  (define (app-head e)
    (match e
      [(core:var _) e]
      [(core:lit _) e]
      [(core:app fn _) (app-head fn)]
      [(core:lam _ _) e]
      [(core:let _ _) e]
      [(core:case _ _ _ _) e]
      [(core:cast inner _) (app-head inner)]
      [(core:tyarg _) e]
      [(core:coarg _) e]
      [(core:fcall _ _ _ _ _) e]))

  ;; A lam not at the top of a let or top-level rhs. With value
  ;; binders: let f = fun … in f. With type binders only: its body.
  (define (lower-lam env e)
    (let-values ([(bndrs body) (peel e)])
      (if (exists value-bndr? bndrs)
          (let ([f (fresh! env "f" core:lifted #t)])
            (ir:make-let f (lower-fun env bndrs body) (ir:make-atom (ir:make-use f))))
          (lower-expr env body))))

  ;;; Atoms

  ;; The atom of e when e is trivial: a var (not a worker), a literal
  ;; (not a string, a label or a bignat), a coarg, a cast, a type app
  ;; or a type lam of one. Else none.
  (define (trivial env e)
    (match e
      [(core:var name) (var-atom env name)]
      [(core:lit l) (lit-atom l)]
      [(core:app fn args) (if (for-all core:tyarg? args) (trivial env fn) none)]
      [(core:lam bndrs body) (if (exists value-bndr? bndrs) none (trivial env body))]
      [(core:let _ _) none]
      [(core:case _ _ _ _) none]
      [(core:cast inner _) (trivial env inner)]
      [(core:tyarg _) none]
      [(core:coarg _) (some ir:void)]
      [(core:fcall _ _ _ _ _) none]))

  ;; The atom of a use of name, or none for a worker. A local alias is
  ;; its atom.
  (define (var-atom env name)
    (cond
      [(lookup-con env name) none]
      [(prim-module? name) (unsupported "T03" "GHC.Internal.Prim id" name)]
      [else
       (let ([x (lookup-ext env name)])
         (cond
           [(and x (core:worker? (extinfo-kind x))) none]
           [(and x (core:primop? (extinfo-kind x))) (unsupported "T03" "primop" name)]
           [else
            (match (how-of env name)
              [(lower:alias a) (some a)]
              [(lower:known_fun _) (some (ir:make-use (var-of env name)))]
              [(lower:unknown) (some (ir:make-use (var-of env name)))])]))]))

  ;; Is name in ghc-internal's GHC.Internal.Prim? Its ids (seq,
  ;; coerce, realWorld#, …) are T03's.
  (define (prim-module? name)
    (match name
      [(core:e u m _) (and (string=? u "ghc-internal") (string=? m "GHC.Internal.Prim"))]
      [(core:l _ _) #f]))

  (define (lit-atom l)
    (match l
      [(core:num _ _) (some (ir:make-lit l))]
      [(core:bignat _) none]
      [(core:char _) (some (ir:make-lit l))]
      [(core:string _) none]
      [(core:nulladdr) (some (ir:make-lit l))]
      [(core:label _ _) none])))
