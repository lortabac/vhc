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
  5. the tops, in module order. Each top first gets the code
     procedures of its thunks, in K order (Note [Thunks]), then its
     own define: a fun is (define U:M.x (lambda …)), a pap is a
     lambda too, a CAF is a thunk, a string top is an alias of its
     U:M.%sK. [S04.T03: static cons.]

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

  #| Note [Thunks]

  The protocol is the runtime's (docs/runtime.md, "The code
  procedure"; spec §8.2). Each thunk site gets one static code
  procedure, a top-level (define U:M.OCC%tK (lambda …)), where OCC is
  the enclosing top. K counts from 0 per top, in pre-order, in IR
  field order: let rhs before body, letrec binds in order, eval rhs
  before body, alts in order. A CAF's own thunk is %t0.

  The slots are the thunk's free vars: the vars with an l name and a
  non-zero rep that the body uses and does not bind. Tops, imports,
  str atoms and literals are global; a zero-width var is 0 (Note
  [Dummies]); a label is not a var. A thunk inside a thunk has its
  own set, and the outer set holds the inner one's. Slot order is by
  serial, so fv1 has the smallest.

  With N free vars:

    N = 0   (make-thunk1 CODE 0)            (lambda (%t %n) BODY)
    N = 1   (make-thunk1 CODE fv1)          (lambda (%t fv1) BODY)
    N ≤ 8   (make-thunkN CODE fv1 … fvN)    (lambda (%t fv1)
                                              (let ([fv2 (thunkN-s2 %t)] …)
                                                (thunkN-s2-set! %t 0) …
                                                BODY))
    N > 8   (make-thunkv CODE fv1 (vector fv2 … fvN))
            (lambda (%t fv1)
              (let ([%s (thunkv-fvs %t)])
                (thunkv-fvs-set! %t 0)
                (let ([fv2 (vector-ref %s 0)] …) BODY)))

  %t, %n and %s are codegen temporaries. A free var keeps its local
  symbol, so the body is the same code as anywhere else. All slots are
  read, then all cleared with 0 (no write barrier), with no call in
  between and before BODY: this is §8.2's clearing. BODY has a plain
  tail: its tail is WHNF (IR-T1).

  A CAF top is (define U:M.x (make-thunk1 U:M.x%t0 0)), after its code
  procedures. Its body has no free vars. Nothing is forced at load,
  so a CAF may name a later top.

  eval x = rhs in b is a let of rhs, compiled with a forcing tail: a
  tail atom that is lifted and not evaluated is forced, by
  force-datum, as (whnf x). So eval x = (atom y) is a force when y may
  be a thunk, and a plain bind otherwise (ir.chr Note [eval of an
  atom]). A call, an apply or a prim gives WHNF (D123): a plain let.
  Lowering never puts a lazy atom in the tail of a bigger eval rhs,
  but the lint allows it, and §7.3 says the rhs is evaluated. Fun and
  thunk bodies have a plain tail [S04.T04: a let-values rhs too; joins
  take the tail they are in]. Codegen reads only the evaluated flag at
  the use: it adds no facts of its own.

  force-datum is the one place a force is made. [S04.T03: write-back
  there, D212 (6).]
  |#

  #| Note [Recursive groups]

  A letrec of funs and paps only is Chez's letrec. Any other group is

    (let* ([ALLOCATIONS, in group order])     ; thunks; cons in S04.T03
      (letrec ([FUNS AND PAPS, in group order])  ; left out if none
        PATCHES …                             ; group order, slot order
        BODY))

  An allocation fills a slot that names a group binder only when the
  let* already bound it (an earlier thunk or con). Any other group
  binder (itself, a later one, a fun or a pap) gets 0 and a patch:
  (thunk-s1-set! t v), (thunkN-sJ-set! t v), or for a thunkv
  (vector-set! (thunkv-fvs t) (- J 2) v). The patches run before the
  body, so before any force. A pap reads its args only when called.

  Not letrec*: Chez boxes a thunk binder there (set!) and checks it in
  the lambdas. This shape gives plain records and stores.

  [S04.T03: cons go in the let* under the same rule, D212 (5).]
  |#

  ;; What a call needs to know of its callee: its params' reps and its
  ;; known_calls flag.
  (define-record-type callee
    (fields reps known?)
    (sealed #t))

  ;; A thunk site: index is the K of its code procedure U:M.OCC%tK,
  ;; fvs its free vars in slot order, body its body.
  (define-record-type site
    (fields index fvs body)
    (sealed #t))

  ;; The env of one top. unit and module: the module's. funs: the
  ;; callee of each own fun top, by symbol. top: the top's e name.
  ;; locals: the callee of each local fun, by serial. sites: the site
  ;; of each local thunk, by its binder's serial. next-index: the K of
  ;; the next site. Serials are unique in a top (IR-S4).
  (define-record-type cg
    (fields unit module funs top locals sites (mutable next-index))
    (sealed #t))

  ;; What the tail of an expr does with a lazy atom: return it, or
  ;; force it (an eval rhs). See Note [Thunks]. A record with two
  ;; constants, not a chr_type enum: it is local to codegen, so a
  ;; schema type isn't worth it.
  (define-record-type tail-mode
    (fields forcing?)
    (sealed #t))

  (define plain-tail (make-tail-mode #f))
  (define forcing-tail (make-tail-mode #t))

  ;;; Modules

  ;; The forms of the IR module m, a list of datums. See Note [Module
  ;; forms].
  (define (module->forms m)
    (let ([funs (make-eq-hashtable)])
      (for-each (lambda (t) (note-top-fun! funs t)) (ir:module-binds m))
      (cons `(import (vhc runtime))
            (append (string-defines m)
                    (top-defines m funs)))))

  ;; Puts the callee of the top t in funs, if it is a fun.
  (define (note-top-fun! funs t)
    (match (ir:top-rhs t)
      [(ir:fun ps _ known?)
       (hashtable-set! funs (top-symbol (ir:var-name (ir:top-bndr t)))
                       (make-callee (map ir:var-rep ps) known?))]
      [(ir:thunk _) (void)]
      [(ir:con _ _) (void)]
      [(ir:pap _ _) (void)]
      [(ir:string _) (void)]))

  ;; The defines of the strings table of m, in order. It takes m, not
  ;; the table: an unquote of a param of no known type makes it a
  ;; datum (D149), and the table is bytevectors.
  (define (string-defines m)
    (define bvs (ir:module-strings m))
    (map (lambda (bv k)
           `(define ,(string-symbol (ir:module-unit m) (ir:module-module m) k)
              (string-literal-address
               (make-string-literal (quote ,bv)))))
         bvs
         (iota (length bvs))))

  ;; The variable of strings entry k.
  (define (string-sym g k) (string-symbol (cg-unit g) (cg-module g) k))

  ;; The defines of the tops of m, in order: per top, its code
  ;; procedures, then its define. Each top has its own env, filled
  ;; before its code is made.
  (define (top-defines m funs)
    (fold-right (lambda (t acc)
                  (let ([g (make-cg (ir:module-unit m) (ir:module-module m) funs
                                    (ir:var-name (ir:top-bndr t))
                                    (make-eqv-hashtable) (make-eqv-hashtable) 0)])
                    (note-top-locals! g t)
                    (append (map (lambda (s) (code-define g s)) (top-sites g t))
                            (cons (top->datum g t) acc))))
                '()
                (ir:module-binds m)))

  (define (top->datum g t)
    (let ([x (top-symbol (cg-top g))])
      (match (ir:top-rhs t)
        [(ir:fun ps body _)
         `(define ,x (lambda (,@(map binder-symbol ps))
                       ,(expr->datum g plain-tail body)))]
        [(ir:pap f as) `(define ,x ,(pap->datum g f as))]
        [(ir:string k) `(define ,x ,(string-sym g k))]
        [(ir:thunk _) `(define ,x (make-thunk1 ,(thunk-code-symbol (cg-top g) 0) 0))]
        [(ir:con _ _) (not-yet 'top->datum "con top" "T03")])))

  ;; Raises the "not yet" error of a form that a later task adds.
  (define (not-yet who form task)
    (error who (string-append "not yet: " form " (S04." task ")")))

  ;;; The tables of a top
  ;;; Filled by a walk before the code of a top is made, so making the
  ;;; code changes nothing (it runs inside map). The walk goes in IR
  ;;; field order, so the sites get their K in pre-order (Note
  ;;; [Thunks]).

  (define (note-top-locals! g t)
    (match (ir:top-rhs t)
      [(ir:fun _ body _) (note-locals! g body)]
      [(ir:thunk body)
       (next-index! g)                  ; %t0 is the CAF's own code
       (note-locals! g body)]
      [(ir:con _ _) (void)]
      [(ir:pap _ _) (void)]
      [(ir:string _) (void)]))

  ;; Puts every local fun and thunk bound in e into the tables.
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
       (hashtable-set! (cg-locals g) (binder-serial x)
                       (make-callee (map ir:var-rep ps) known?))
       (note-locals! g body)]
      [(ir:thunk body)
       (let ([k (next-index! g)])
         (hashtable-set! (cg-sites g) (binder-serial x)
                         (make-site k (free-vars body) body)))
       (note-locals! g body)]
      [(ir:con _ _) (void)]
      [(ir:pap _ _) (void)]
      [(ir:string _) (void)]))

  ;; The K of the next site of g's top; counts up.
  (define (next-index! g)
    (let ([k (cg-next-index g)])
      (cg-next-index-set! g (+ k 1))
      k))

  ;; The sites of the top t, in K order. A CAF's own site comes first.
  (define (top-sites g t)
    (let ([locals (list-sort (lambda (a b) (< (site-index a) (site-index b)))
                             (vector->list (hashtable-values (cg-sites g))))])
      (match (ir:top-rhs t)
        [(ir:thunk body) (cons (caf-site g body) locals)]
        [(ir:fun _ _ _) locals]
        [(ir:con _ _) locals]
        [(ir:pap _ _) locals]
        [(ir:string _) locals])))

  ;; The site of a CAF with this body: %t0, no free vars.
  (define (caf-site g body)
    (let ([fvs (free-vars body)])
      (unless (null? fvs)
        (error 'caf-site "a CAF with free vars" (cg-top g) (map ir:var-name fvs)))
      (make-site 0 fvs body)))

  ;; The site of the local thunk bound to x.
  (define (thunk-site g x)
    (or (hashtable-lookup (cg-sites g) (binder-serial x))
        (error 'thunk-site "no site for a thunk" (ir:var-name x))))

  ;;; Free vars
  ;;; See Note [Thunks]. Serials are unique in a top (IR-S4), so the
  ;;; free vars of e are the ones it uses minus the ones it binds.

  ;; The free vars of e, by serial.
  (define (free-vars e)
    (let ([used (make-eqv-hashtable)]
          [bound (make-eqv-hashtable)])
      (note-expr-vars! used bound e)
      (list-sort (lambda (a b) (< (binder-serial a) (binder-serial b)))
                 (filter (lambda (v) (not (hashtable-contains? bound (binder-serial v))))
                         (vector->list (hashtable-values used))))))

  ;; Puts the slot vars that e uses in used, and the vars it binds in
  ;; bound.
  (define (note-expr-vars! used bound e)
    (define (atoms! as) (for-each (lambda (a) (note-atom-var! used a)) as))
    (define (binders! vs) (for-each (lambda (v) (note-bound! bound v)) vs))
    (define (expr! e) (note-expr-vars! used bound e))
    (match e
      [(ir:atom a) (note-atom-var! used a)]
      [(ir:call f as) (note-use! used f) (atoms! as)]
      [(ir:apply f as) (note-use! used f) (atoms! as)]
      [(ir:prim _ as _ _) (atoms! as)]
      [(ir:let x rhs body)
       (note-bound! bound x)
       (note-rhs-vars! used bound rhs)
       (expr! body)]
      [(ir:letrec bs body)
       (binders! (map ir:bind-bndr bs))
       (for-each (lambda (b) (note-rhs-vars! used bound (ir:bind-rhs b))) bs)
       (expr! body)]
      [(ir:eval x rhs body)
       (note-bound! bound x)
       (expr! rhs)
       (expr! body)]
      [(ir:case scrut alts)
       (note-atom-var! used scrut)
       (for-each (lambda (a)
                   (binders! (ir:alt-bndrs a))
                   (expr! (ir:alt-rhs a)))
                 alts)]
      [(ir:join _ ps rhs body)
       (binders! ps)
       (expr! rhs)
       (expr! body)]
      [(ir:joinrec jbs body)
       (for-each (lambda (j)
                   (binders! (ir:jbind-params j))
                   (expr! (ir:jbind-rhs j)))
                 jbs)
       (expr! body)]
      [(ir:jump _ as) (atoms! as)]
      [(ir:values as) (atoms! as)]
      [(ir:let-values xs rhs body)
       (binders! xs)
       (expr! rhs)
       (expr! body)]))

  (define (note-rhs-vars! used bound rhs)
    (match rhs
      [(ir:fun ps body _)
       (for-each (lambda (v) (note-bound! bound v)) ps)
       (note-expr-vars! used bound body)]
      [(ir:thunk body) (note-expr-vars! used bound body)]
      [(ir:con _ as) (for-each (lambda (a) (note-atom-var! used a)) as)]
      [(ir:pap f as)
       (note-use! used f)
       (for-each (lambda (a) (note-atom-var! used a)) as)]
      [(ir:string _) (void)]))

  (define (note-atom-var! used a)
    (match a
      [(ir:use v) (note-use! used v)]
      [(ir:lit _) (void)]
      [(ir:str _) (void)]
      [(ir:void) (void)]))

  ;; Notes a use of v, if v can be a slot: a local of non-zero rep.
  (define (note-use! used v)
    (match (ir:var-name v)
      [(core:l _ serial)
       (unless (core:zero? (ir:var-rep v))
         (hashtable-set! used serial v))]
      [(core:e _ _ _) (void)]))

  (define (note-bound! bound v)
    (hashtable-set! bound (binder-serial v) #t))

  ;;; Names

  ;; The symbol of the var v.
  (define (var-symbol v)
    (let ([name (ir:var-name v)])
      (match name
        [(core:e _ _ _) (top-symbol name)]
        [(core:l _ _) (local-symbol name)])))

  ;; The symbol of a param or a local binder: always an l name.
  (define (binder-symbol v) (local-symbol (ir:var-name v)))

  ;; The serial of a param or a local binder.
  (define (binder-serial v)
    (match (ir:var-name v)
      [(core:l _ serial) serial]
      [(core:e _ _ _) (error 'binder-serial "local binder with an e name" v)]))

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

  ;;; Thunks
  ;;; See Note [Thunks] and Note [Recursive groups].

  ;; The allocation of the thunk of site s. A slot whose var's serial
  ;; is late? gets 0, for a patch.
  (define (thunk-alloc g s late?)
    (let* ([code (thunk-code-symbol (cg-top g) (site-index s))]
           [fvs (site-fvs s)]
           [args (map (lambda (v) (if (late? (binder-serial v)) `0 `,(binder-symbol v)))
                      fvs)])
      (cond
        [(null? fvs) `(make-thunk1 ,code 0)]
        [(<= (length fvs) 8) `(,(thunk-name "make-thunk" (length fvs) "") ,code ,@args)]
        [else `(make-thunkv ,code ,(car args) (vector ,@(cdr args)))])))

  ;; The runtime name PREFIX N SUFFIX, e.g. thunk3-s2-set!.
  (define (thunk-name prefix n suffix)
    (string->symbol (string-append prefix (number->string n) suffix)))

  ;; The accessor of slot j (2 to n) of a thunkN.
  (define (slot-ref n j) (thunk-name "thunk" n (string-append "-s" (number->string j))))

  ;; The mutator of slot j (2 to n) of a thunkN.
  (define (slot-set n j)
    (thunk-name "thunk" n (string-append "-s" (number->string j) "-set!")))

  ;; The code of storing v in slot j (from 1) of the thunk t, which has
  ;; n slots.
  (define (slot-store n j t v)
    (cond
      [(= j 1) `(thunk-s1-set! ,t ,v)]
      [(<= n 8) `(,(slot-set n j) ,t ,v)]
      [else `(vector-set! (thunkv-fvs ,t) ,(- j 2) ,v)]))

  ;; The define of the code procedure of site s.
  (define (code-define g s)
    (let* ([fvs (site-fvs s)]
           [n (length fvs)]
           [body (expr->datum g plain-tail (site-body s))]
           [rest (if (null? fvs) '() (cdr fvs))]
           [js (map (lambda (i) (+ i 2)) (iota (length rest)))])
      `(define ,(thunk-code-symbol (cg-top g) (site-index s))
         ,(cond
            [(= n 0) `(lambda (%t %n) ,body)]
            [(= n 1) `(lambda (%t ,(binder-symbol (car fvs))) ,body)]
            [(<= n 8)
             `(lambda (%t ,(binder-symbol (car fvs)))
                (let (,@(map (lambda (v j) `[,(binder-symbol v) (,(slot-ref n j) %t)])
                             rest js))
                  ,@(map (lambda (j) `(,(slot-set n j) %t 0)) js)
                  ,body))]
            [else
             `(lambda (%t ,(binder-symbol (car fvs)))
                (let ([%s (thunkv-fvs %t)])
                  (thunkv-fvs-set! %t 0)
                  (let (,@(map (lambda (v j)
                                 `[,(binder-symbol v) (vector-ref %s ,(- j 2))])
                               rest js))
                    ,body)))]))))

  ;; The patches of the thunk t of site s: a store per late? slot, in
  ;; slot order.
  (define (thunk-patches s t late?)
    (let ([n (length (site-fvs s))])
      (fold-right (lambda (v j acc)
                    (if (late? (binder-serial v))
                        (cons (slot-store n j t `,(binder-symbol v)) acc)
                        acc))
                  '()
                  (site-fvs s)
                  (map (lambda (i) (+ i 1)) (iota n)))))

  ;; No slot is late: the thunk of a let.
  (define (never-late? serial) #f)

  ;; The forced value of the lifted var v (Note [Thunks]). The one
  ;; place a force is made. g is unused for now: S04.T03's write-back
  ;; of a field binder needs it.
  (define (force-datum g v) `(whnf ,(var-symbol v)))

  ;;; Atoms

  ;; The code of the atom a. A zero-width var is 0 (Note [Dummies]).
  (define (atom->datum g a)
    (match a
      [(ir:use v) (if (core:zero? (ir:var-rep v)) `0 `,(var-symbol v))]
      [(ir:lit l) (literal->datum l)]
      [(ir:str k) `,(string-sym g k)]
      [(ir:void) `0]))

  ;; Does the var v name a value that may be a thunk?
  (define (lazy-var? v)
    (and (core:lifted? (ir:var-rep v)) (not (ir:var-evaluated v))))

  ;; The code of the atom a in tail position.
  (define (tail-atom->datum g tail a)
    (match a
      [(ir:use v)
       (if (and (tail-mode-forcing? tail) (lazy-var? v))
           (force-datum g v)
           (atom->datum g a))]
      [(ir:lit _) (atom->datum g a)]
      [(ir:str _) (atom->datum g a)]
      [(ir:void) (atom->datum g a)]))

  ;;; Expressions

  ;; The code of the expr e, with tail what its tail does.
  (define (expr->datum g tail e)
    (match e
      [(ir:atom a) (tail-atom->datum g tail a)]
      [(ir:call f as) (call->datum g f as)]
      [(ir:apply f as) (apply->datum g f as)]
      [(ir:prim op as _ _) (prim->datum g op as)]
      [(ir:let x rhs body)
       `(let ([,(binder-symbol x) ,(local-rhs->datum g x rhs)])
          ,(expr->datum g tail body))]
      [(ir:letrec bs body) (letrec->datum g tail bs body)]
      [(ir:eval x rhs body) (eval->datum g tail x rhs body)]
      [(ir:case scrut alts) (case->datum g tail scrut alts)]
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

  ;; The code of a local rhs bound to x by a let or a letrec. A local
  ;; fun drops its dummies when it has known_calls (Note [Dummies]).
  ;; late?: the slots a thunk leaves for a patch (Note [Recursive
  ;; groups]).
  (define (local-rhs->datum-late g x rhs late?)
    (match rhs
      [(ir:fun ps body known?)
       (let ([c (make-callee (map ir:var-rep ps) known?)])
         `(lambda (,@(map binder-symbol (kept c ps))) ,(expr->datum g plain-tail body)))]
      [(ir:pap f as) (pap->datum g f as)]
      [(ir:thunk _) (thunk-alloc g (thunk-site g x) late?)]
      [(ir:con _ _) (not-yet 'local-rhs->datum "con" "T03")]
      [(ir:string _) (error 'local-rhs->datum "string rhs not in a top" x)]))

  ;; The code of the rhs of a let: no slot is late.
  (define (local-rhs->datum g x rhs) (local-rhs->datum-late g x rhs never-late?))

  ;; Is b a bind of a fun or a pap? Those go in Chez's letrec.
  (define (lambda-bind? b)
    (match (ir:bind-rhs b)
      [(ir:fun _ _ _) #t]
      [(ir:pap _ _) #t]
      [(ir:thunk _) #f]
      [(ir:con _ _) #f]
      [(ir:string _) #f]))

  ;; The [x rhs] clause of the bind b.
  (define (bind-clause g b late?)
    (let ([x (ir:bind-bndr b)])
      `[,(binder-symbol x) ,(local-rhs->datum-late g x (ir:bind-rhs b) late?)]))

  ;; A letrec. See Note [Recursive groups].
  (define (letrec->datum g tail bs body)
    (let* ([lambdas (filter lambda-bind? bs)]
           [allocs (filter (lambda (b) (not (lambda-bind? b))) bs)]
           [lambda-clauses (map (lambda (b) (bind-clause g b never-late?)) lambdas)]
           [body-code (expr->datum g tail body)])
      (cond
        [(null? allocs) `(letrec (,@lambda-clauses) ,body-code)]
        [else
         (let* ([order (group-order allocs lambdas)]
                [lates (map (lambda (i) (late-in order i)) (iota (length allocs)))]
                [clauses (map (lambda (b late?) (bind-clause g b late?)) allocs lates)]
                [patches (fold-right (lambda (b late? acc)
                                       (append (alloc-patches g b late?) acc))
                                     '()
                                     allocs
                                     lates)]
                [inner (append patches (list body-code))])
           (if (null? lambdas)
               `(let* (,@clauses) ,@inner)
               `(let* (,@clauses) (letrec (,@lambda-clauses) ,@inner))))])))

  ;; The binders of a group, by serial: the index of each allocation,
  ;; and the number of allocations for a fun or a pap (never earlier).
  (define (group-order allocs lambdas)
    (let ([order (make-eqv-hashtable)]
          [n (length allocs)])
      (for-each (lambda (b i) (hashtable-set! order (binder-serial (ir:bind-bndr b)) i))
                allocs
                (iota n))
      (for-each (lambda (b) (hashtable-set! order (binder-serial (ir:bind-bndr b)) n))
                lambdas)
      order))

  ;; The late? of allocation i: a serial of the group that no earlier
  ;; allocation bound. order is group-order's.
  (define (late-in order i)
    (lambda (serial)
      (let ([j (hashtable-lookup order serial)])
        (and j (>= j i)))))

  ;; The patches of the allocation bind b.
  (define (alloc-patches g b late?)
    (let ([x (ir:bind-bndr b)])
      (match (ir:bind-rhs b)
        [(ir:thunk _) (thunk-patches (thunk-site g x) `,(binder-symbol x) late?)]
        [(ir:con _ _) (not-yet 'alloc-patches "con" "T03")]
        [(ir:fun _ _ _) (error 'alloc-patches "fun among the allocations" x)]
        [(ir:pap _ _) (error 'alloc-patches "pap among the allocations" x)]
        [(ir:string _) (error 'alloc-patches "string rhs not in a top" x)])))

  ;; eval x = rhs in body: a let of rhs with a forcing tail (Note
  ;; [Thunks]). So an atom rhs that may be a thunk is forced, and any
  ;; other atom is a plain bind (ir.chr Note [eval of an atom]).
  (define (eval->datum g tail x rhs body)
    `(let ([,(binder-symbol x) ,(expr->datum g forcing-tail rhs)])
       ,(expr->datum g tail body)))

  ;;; case

  ;; A case on an atom in WHNF. No alts is unreachable (ir.chr Note
  ;; [Empty case]). A default alone needs no test: the scrutinee may
  ;; be zero-width (IR-K2). Integer and char alts are Chez's case: eqv?
  ;; is right for exact integers, bignums too. Float and double alts
  ;; compare with fl=, as GHC's == does: -0.0 matches 0.0 (eqv? would
  ;; not). The default is first in the IR and the else clause in Chez;
  ;; with no default the else is unreachable. [S04.T03: acon alts.]
  (define (case->datum g tail scrut alts)
    (match alts
      [() unreachable]
      [(cons (ir:alt (core:default) _ rhs) ()) (expr->datum g tail rhs)]
      [else
       (let-values ([(default-rhs lits) (split-default alts)])
         (let ([s (atom->datum g scrut)]
               [otherwise (if default-rhs (expr->datum g tail default-rhs) unreachable)])
           (if (exists float-alt? lits)
               `(cond ,@(map (lambda (a) (float-clause g tail s a)) lits)
                      [else ,otherwise])
               `(case ,s
                  ,@(map (lambda (a) (lit-clause g tail a)) lits)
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
  (define (float-clause g tail s a)
    (match a
      [(ir:alt (core:alit l) _ rhs) `[(fl= ,s ,(lit-key l)) ,(expr->datum g tail rhs)]]
      [(ir:alt (core:acon _) _ _) (error 'float-clause "acon among float alts" a)]
      [(ir:alt (core:default) _ _) (error 'float-clause "default not first" a)]))

  ;; The default alt's rhs (an opt) and the other alts.
  (define (split-default alts)
    (match alts
      [(cons (ir:alt (core:default) _ rhs) rest) (values (some rhs) rest)]
      [else (values none alts)]))

  ;; The clause ((K) RHS) of an alit alt.
  (define (lit-clause g tail a)
    (match a
      [(ir:alt (core:alit l) _ rhs) `[(,(lit-key l)) ,(expr->datum g tail rhs)]]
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
