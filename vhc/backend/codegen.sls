;;; Codegen (spec §9.1): an IR module as the forms of a Chez top-level
;;; program. The IR lint (vhc backend ir-lint) is its input contract:
;;; codegen assumes the rules and checks none. See Note [Module
;;; forms].
(library (vhc backend codegen)
  (export module->forms)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (vhc backend names)
          (vhc backend literal)
          (only (vhc backend primops) lookup-primop prep-rep)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types ir) ir:)
          (prefix (ychr ground-types primops) p:))

  #| Note [Module forms]

  A module is a top-level program (D78), never a library. Its forms,
  in this order:

  1. (import (vhc runtime)): the umbrella of the runtime;
  2. [S04.T03: record types and tag tables];
  3. one (define U:M.%sK …) per strings entry K, in table order, used
     or not: the address of the literal (ir.chr Note [Strings]);
  4. [S04.T05: one define per foreign call site, suffix f];
  5. the tops, in module order: a fun is (define U:M.x (lambda …)), a
     pap is a lambda too, a string top is an alias of its U:M.%sK.
     [S04.T02: thunk codes and CAFs. S04.T03: static cons.]

  vhc-backend compiles the forms as one program (compile-to-port), so
  each define is a Chez top-level variable. A reference to another
  module's top is just its symbol: the variable is read when the code
  runs, so that module may be loaded later (§9.1). The modules a
  module refers to (D99) come from the IR's e names, not from here
  (S04.T06).

  What is not done yet raises "not yet: FORM (S04.T0N)": an internal
  error for the task that adds it, not a user diag.
  |#

  #| Note [Dummies]

  A zero-width param is a dummy (D29): the lambda keeps it and a call
  passes an arg for it (void is the fixnum 0). A fun with known_calls
  drops them (D53), but keeps the first param if all are zero, so it
  is never 0-ary. A call picks its args by the callee's param reps,
  never by the atoms': a sum's void may fill a non-zero param
  (S03.T05). So codegen keeps a small env (ir.chr Note [Var records
  at uses]): the param reps and the flag of each fun a call or a pap
  can name. That is an own fun top, or a local fun by serial: serials
  are unique in a top (IR-S4), so one table per top does, filled
  before the top's code is made.

  A zero-width var is never read: every use of one is the fixnum 0,
  as void is. So the body of a fun that dropped a param may still pass
  it on (\s -> f x s): it passes 0, and the dropped name is never
  free in the code. Joins (S04.T04) get this for free.

  apply passes every arg, dummies too: the callee is unknown and
  counts them (§8.5). A primop call drops the args whose table rep is
  zero: the runtime procedures have no State# param.
  |#

  ;; What a call needs to know of its callee: its params' reps and its
  ;; known_calls flag.
  (define-record-type callee
    (fields reps known?)
    (sealed #t))

  ;; The env of one module. funs: the callee of each own fun top, by
  ;; symbol. locals: the callee of each local fun of the current top,
  ;; by serial.
  (define-record-type cg
    (fields unit module funs locals)
    (sealed #t))

  ;;; Modules

  ;; The forms of the IR module m, a list of datums. See Note [Module
  ;; forms].
  (define (module->forms m)
    (let ([g (make-cg (ir:module-unit m) (ir:module-module m)
                      (make-eq-hashtable) (make-eqv-hashtable))])
      (for-each (lambda (t) (note-top-fun! g t)) (ir:module-binds m))
      (cons `(import (vhc runtime))
            (append (string-defines g m)
                    (top-defines! g (ir:module-binds m))))))

  ;; Puts the callee of the top t in the funs table, if it is a fun.
  (define (note-top-fun! g t)
    (match (ir:top-rhs t)
      [(ir:fun ps _ known?)
       (hashtable-set! (cg-funs g) (top-symbol (ir:var-name (ir:top-bndr t)))
                       (make-callee (map ir:var-rep ps) known?))]
      [(ir:thunk _) (void)]
      [(ir:con _ _) (void)]
      [(ir:pap _ _) (void)]
      [(ir:string _) (void)]))

  ;; The defines of the strings table of m, in order. It takes m, not
  ;; the table: an unquote of a param of no known type makes it a
  ;; datum (D149), and the table is bytevectors.
  (define (string-defines g m)
    (define bvs (ir:module-strings m))
    (map (lambda (bv k)
           `(define ,(string-sym g k)
              (string-literal-address
               (make-string-literal (quote ,bv)))))
         bvs
         (iota (length bvs))))

  ;; The variable of strings entry k.
  (define (string-sym g k) (string-symbol (cg-unit g) (cg-module g) k))

  ;; The defines of the tops, in order. Each top fills the locals
  ;; table again, so fold-left: one top after the other.
  (define (top-defines! g tops)
    (reverse
     (fold-left (lambda (acc t)
                  (hashtable-clear! (cg-locals g))
                  (note-top-locals! g t)
                  (cons (top->datum g t) acc))
                '()
                tops)))

  (define (top->datum g t)
    (let ([x (top-symbol (ir:var-name (ir:top-bndr t)))])
      (match (ir:top-rhs t)
        [(ir:fun ps body _)
         `(define ,x (lambda (,@(map binder-symbol ps)) ,(expr->datum g body)))]
        [(ir:pap f as) `(define ,x ,(pap->datum g f as))]
        [(ir:string k) `(define ,x ,(string-sym g k))]
        [(ir:thunk _) (not-yet 'top->datum "thunk top" "T02")]
        [(ir:con _ _) (not-yet 'top->datum "con top" "T03")])))

  ;; Raises the "not yet" error of a form that a later task adds.
  (define (not-yet who form task)
    (error who (string-append "not yet: " form " (S04." task ")")))

  ;;; The locals table
  ;;; Filled by a walk before the code of a top is made, so making the
  ;;; code changes nothing (it runs inside map).

  (define (note-top-locals! g t)
    (match (ir:top-rhs t)
      [(ir:fun _ body _) (note-locals! g body)]
      [(ir:thunk body) (note-locals! g body)]
      [(ir:con _ _) (void)]
      [(ir:pap _ _) (void)]
      [(ir:string _) (void)]))

  ;; Puts every local fun bound in e into the locals table.
  (define (note-locals! g e)
    (match e
      [(ir:atom _) (void)]
      [(ir:call _ _) (void)]
      [(ir:apply _ _) (void)]
      [(ir:prim _ _ _ _) (void)]
      [(ir:let x rhs body)
       (note-rhs-locals! g x rhs)
       (note-locals! g body)]
      [(ir:letrec bs body)
       (for-each (lambda (b) (note-rhs-locals! g (ir:bind-bndr b) (ir:bind-rhs b))) bs)
       (note-locals! g body)]
      [(ir:eval _ rhs body)
       (note-locals! g rhs)
       (note-locals! g body)]
      [(ir:case _ alts)
       (for-each (lambda (a) (note-locals! g (ir:alt-rhs a))) alts)]
      [(ir:join _ _ rhs body)
       (note-locals! g rhs)
       (note-locals! g body)]
      [(ir:joinrec jbs body)
       (for-each (lambda (j) (note-locals! g (ir:jbind-rhs j))) jbs)
       (note-locals! g body)]
      [(ir:jump _ _) (void)]
      [(ir:values _) (void)]
      [(ir:let-values _ rhs body)
       (note-locals! g rhs)
       (note-locals! g body)]))

  (define (note-rhs-locals! g x rhs)
    (match rhs
      [(ir:fun ps body known?)
       (match (ir:var-name x)
         [(core:l _ serial)
          (hashtable-set! (cg-locals g) serial (make-callee (map ir:var-rep ps) known?))]
         [(core:e _ _ _) (error 'note-rhs-locals! "local binder with an e name" x)])
       (note-locals! g body)]
      [(ir:thunk body) (note-locals! g body)]
      [(ir:con _ _) (void)]
      [(ir:pap _ _) (void)]
      [(ir:string _) (void)]))

  ;;; Names

  ;; The symbol of the var v.
  (define (var-symbol v)
    (let ([name (ir:var-name v)])
      (match name
        [(core:e _ _ _) (top-symbol name)]
        [(core:l _ _) (local-symbol name)])))

  ;; The symbol of a param or a local binder: always an l name.
  (define (binder-symbol v) (local-symbol (ir:var-name v)))

  ;;; Functions and calls

  ;; The elements of xs (params or args, one per param of c) that c
  ;; keeps. See Note [Dummies].
  (define (kept c xs)
    (fold-right (lambda (keep? x acc) (if keep? (cons x acc) acc)) '() (keep-flags c) xs))

  ;; One flag per param of c: is it kept?
  (define (keep-flags c)
    (let* ([reps (callee-reps c)]
           [nonzero (map (lambda (r) (not (core:zero? r))) reps)])
      (cond
        [(not (callee-known? c)) (map (lambda (r) #t) reps)]
        [(exists (lambda (k) k) nonzero) nonzero]
        [else (cons #t (map (lambda (r) #f) (cdr reps)))])))

  ;; The callee of the fun var f: a local by serial, else an own top.
  ;; An imported fun is never called or pap'd yet: lowering makes it
  ;; unknown until S04.T06 gives it an arity.
  (define (lookup-callee g f)
    (let* ([name (ir:var-name f)]
           [c (match name
                [(core:l _ serial) (hashtable-lookup (cg-locals g) serial)]
                [(core:e _ _ _) (hashtable-lookup (cg-funs g) (top-symbol name))])])
      (or c
          (match name
            [(core:e unit module _)
             (if (and (string=? unit (cg-unit g)) (string=? module (cg-module g)))
                 (error 'lookup-callee "no known fun" name)
                 (not-yet 'lookup-callee "call of an imported fun" "T06"))]
            [(core:l _ _) (error 'lookup-callee "no known fun" name)]))))

  (define (atoms->datums g as) (map (lambda (a) (atom->datum g a)) as))

  ;; (F A …): a call of a known fun with its kept args.
  (define (call->datum g f as)
    `(,(var-symbol f) ,@(atoms->datums g (kept (lookup-callee g f) as))))

  ;; (applyN F A …) for 1 to 4 args, else (apply-fn F A …) (§8.5).
  (define (apply->datum g f as)
    (let ([fn (var-symbol f)]
          [args (atoms->datums g as)])
      (case (length as)
        [(1) `(apply1 ,fn ,@args)]
        [(2) `(apply2 ,fn ,@args)]
        [(3) `(apply3 ,fn ,@args)]
        [(4) `(apply4 ,fn ,@args)]
        [else `(apply-fn ,fn ,@args)])))

  ;; A pap of the known fun f with the args as: a lambda that takes the
  ;; rest. f is never known_calls (IR-C6), so it keeps all its params.
  ;; The lambda's params are codegen temporaries %v1 … (Note [Mangled
  ;; names] in (vhc backend names)). The args are atoms of the outer
  ;; scope, so they never name one.
  (define (pap->datum g f as)
    (let* ([c (lookup-callee g f)]
           [n (- (length (callee-reps c)) (length as))]
           [vs (map temp-symbol (iota n))])
      `(lambda (,@vs) (,(var-symbol f) ,@(atoms->datums g as) ,@vs))))

  ;; The codegen temporary %vK, for i = K - 1.
  (define (temp-symbol i)
    (string->symbol (string-append "%v" (number->string (+ i 1)))))

  ;;; Atoms

  ;; The code of the atom a. A zero-width var is 0 (Note [Dummies]).
  (define (atom->datum g a)
    (match a
      [(ir:use v) (if (core:zero? (ir:var-rep v)) `0 `,(var-symbol v))]
      [(ir:lit l) (literal->datum l)]
      [(ir:str k) `,(string-sym g k)]
      [(ir:void) `0]))

  ;;; Expressions

  ;; The code of the expr e.
  (define (expr->datum g e)
    (match e
      [(ir:atom a) (atom->datum g a)]
      [(ir:call f as) (call->datum g f as)]
      [(ir:apply f as) (apply->datum g f as)]
      [(ir:prim op as _ _) (prim->datum g op as)]
      [(ir:let x rhs body)
       `(let ([,(binder-symbol x) ,(local-rhs->datum g x rhs)]) ,(expr->datum g body))]
      [(ir:letrec bs body) (letrec->datum g bs body)]
      [(ir:eval x rhs body) (eval->datum g x rhs body)]
      [(ir:case scrut alts) (case->datum g scrut alts)]
      [(ir:join _ _ _ _) (not-yet 'expr->datum "join" "T04")]
      [(ir:joinrec _ _) (not-yet 'expr->datum "joinrec" "T04")]
      [(ir:jump _ _) (not-yet 'expr->datum "jump" "T04")]
      [(ir:values _) (not-yet 'expr->datum "values" "T04")]
      [(ir:let-values _ _ _) (not-yet 'expr->datum "let-values" "T04")]))

  ;; A primop call: the runtime procedure, with the args whose table
  ;; rep is not zero (Note [Dummies]). [S04.T05: the rest of prim.]
  (define (prim->datum g op as)
    (match op
      [(ir:primop occ)
       (let* ([p (or (lookup-primop occ)
                     (error 'prim->datum "primop not in the table" occ))]
              [kept-as (fold-right (lambda (prep a acc)
                                     (if (zero-prep? prep) acc (cons a acc)))
                                   '()
                                   (p:primop-args p)
                                   as)])
         `(,(primop-symbol occ) ,@(atoms->datums g kept-as)))]
      [(ir:foreign _ _ _ _ _) (not-yet 'prim->datum "foreign call" "T05")]))

  ;; Is the prep a mono zero?
  (define (zero-prep? prep)
    (let ([r (prep-rep prep)])
      (and r (core:zero? r))))

  ;; The code of a local rhs bound to x. A local fun drops its dummies
  ;; when it has known_calls (Note [Dummies]).
  (define (local-rhs->datum g x rhs)
    (match rhs
      [(ir:fun ps body known?)
       (let ([c (make-callee (map ir:var-rep ps) known?)])
         `(lambda (,@(map binder-symbol (kept c ps))) ,(expr->datum g body)))]
      [(ir:pap f as) (pap->datum g f as)]
      [(ir:thunk _) (not-yet 'local-rhs->datum "thunk" "T02")]
      [(ir:con _ _) (not-yet 'local-rhs->datum "con" "T03")]
      [(ir:string _) (error 'local-rhs->datum "string rhs not in a top" x)]))

  ;; A letrec of funs and paps: Chez's letrec. [S04.T02 and T03:
  ;; thunks and cons, with back-patching.]
  (define (letrec->datum g bs body)
    `(letrec (,@(map (lambda (b)
                       `[,(binder-symbol (ir:bind-bndr b))
                         ,(local-rhs->datum g (ir:bind-bndr b) (ir:bind-rhs b))])
                     bs))
       ,(expr->datum g body)))

  ;; eval x = rhs in body: a plain let, unless rhs is an atom that may
  ;; be a thunk (ir.chr Note [eval of an atom]): that one forces
  ;; [S04.T02].
  (define (eval->datum g x rhs body)
    (if (forcing-atom? rhs)
        (not-yet 'eval->datum "eval that forces" "T02")
        `(let ([,(binder-symbol x) ,(expr->datum g rhs)]) ,(expr->datum g body))))

  ;; Is e an atom that names a lifted var not known to be evaluated?
  (define (forcing-atom? e)
    (match e
      [(ir:atom (ir:use v))
       (and (core:lifted? (ir:var-rep v)) (not (ir:var-evaluated v)))]
      [else #f]))

  ;;; case

  ;; A case on an atom in WHNF. No alts is unreachable (ir.chr Note
  ;; [Empty case]). A default alone needs no test: the scrutinee may
  ;; be zero-width (IR-K2). Integer and char alts are Chez's case: eqv?
  ;; is right for exact integers, bignums too. Float and double alts
  ;; compare with fl=, as GHC's == does: -0.0 matches 0.0 (eqv? would
  ;; not). The default is first in the IR and the else clause in Chez;
  ;; with no default the else is unreachable. [S04.T03: acon alts.]
  (define (case->datum g scrut alts)
    (match alts
      [() unreachable]
      [(cons (ir:alt (core:default) _ rhs) ()) (expr->datum g rhs)]
      [else
       (let-values ([(default-rhs lits) (split-default alts)])
         (let ([s (atom->datum g scrut)]
               [otherwise (if default-rhs (expr->datum g default-rhs) unreachable)])
           (if (exists float-alt? lits)
               `(cond ,@(map (lambda (a) (float-clause g s a)) lits) [else ,otherwise])
               `(case ,s
                  ,@(map (lambda (a) (lit-clause g a)) lits)
                  [else ,otherwise]))))]))

  ;; The code of a branch that can't be taken: an EmptyCase, or a case
  ;; with no default whose alts all failed.
  (define unreachable `(error 'vhc "unreachable"))

  ;; Is a an alt of a float or double literal?
  (define (float-alt? a)
    (match (ir:alt-con a)
      [(core:alit (core:num rep _)) (or (core:float? rep) (core:double? rep))]
      [else #f]))

  ;; The clause [(fl= S K) RHS] of a float alt, s the scrutinee's code.
  (define (float-clause g s a)
    (match a
      [(ir:alt (core:alit l) _ rhs) `[(fl= ,s ,(lit-key l)) ,(expr->datum g rhs)]]
      [(ir:alt (core:acon _) _ _) (error 'float-clause "acon among float alts" a)]
      [(ir:alt (core:default) _ _) (error 'float-clause "default not first" a)]))

  ;; The default alt's rhs (an opt) and the other alts.
  (define (split-default alts)
    (match alts
      [(cons (ir:alt (core:default) _ rhs) rest) (values (some rhs) rest)]
      [else (values none alts)]))

  ;; The clause ((K) RHS) of an alit alt.
  (define (lit-clause g a)
    (match a
      [(ir:alt (core:alit l) _ rhs) `[(,(lit-key l)) ,(expr->datum g rhs)]]
      [(ir:alt (core:acon _) _ _) (not-yet 'lit-clause "case on a constructor" "T03")]
      [(ir:alt (core:default) _ _) (error 'lit-clause "default not first" a)]))

  ;; The case key of an alit: a number.
  (define (lit-key l)
    (match l
      [(core:num _ _) (literal->datum l)]
      [(core:char _) (literal->datum l)]
      [(core:nulladdr) (literal->datum l)]
      [(core:bignat _) (error 'lit-key "bignat alit" l)]
      [(core:string _) (error 'lit-key "string alit" l)]
      [(core:label _ _) (error 'lit-key "label alit" l)])))
