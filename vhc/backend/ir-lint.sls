;;; The IR lint (spec §7.3): checks that a lowered module keeps the
;;; rules of the Lower IR. Codegen may assume them. See Note [IR lint].
(library (vhc backend ir-lint)
  (export
    ;; Linting
    vcore->lint-env lint-ir
    ;; Problems
    lint-problem-message lint-problem->string)
  (import (chezscheme)
          (only (vhc backend core-iface) decl-name)
          (vhc std)
          (vhc match)
          (only (vhc core lint) literal-rep)
          (only (vhc core print) print-name print-literal print-fragment)
          (vhc backend ir-print)
          (only (vhc backend names) top-symbol root-main? capi-c-name)
          (only (vhc backend capi) capi-header-ok? c-identifier? reserved-c-name?
                same-capi? c-leaves)
          (only (vhc backend rep) flat-reps rep-width box-con? erased-decl? rep=?
                strict-leaves?)
          (only (vhc backend primops) lookup-primop prep-rep one-value-primop?)
          (only (vhc backend imports) imports-fun-arity imports-evaluated?)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types ir) ir:)
          (prefix (ychr ground-types ir_lint) il:)
          (prefix (ychr ground-types primops) p:))

  #| Note [IR lint]

  lint-ir walks every top of a module, pre-order, left to right, and
  gives every problem it finds. A problem is a broken rule, so a bug
  in lowering: the input is Lint-clean Core. vhc-backend compile runs
  it on every module after lowering and join points. A problem there
  is an internal error: exit 2, the first problem shown, no .vbi
  (lint-problem->string gives its text). The tests run it too
  (tests/unit/lower.ss, tests/unit/ir-lint.ss).

  The env is the lint's own, built from the vcore (vcore->lint-env),
  not lowering's: a lowering bug in a table would pass a lint that
  reads the same table. The rules it shares with lowering come from
  (vhc backend rep) only: flat-reps, rep-width, box-con?,
  erased-decl?, rep=?. The own tops come from the IR module. The
  kinds of imported values come from the imports, as lowering's do
  (imports-fun-arity, imports-evaluated? in (vhc backend imports)).
  The capi rules are (vhc backend capi)'s: the header and label
  checks (the C writer's input contract), same-capi? and c-leaves.

  The rules, by group, with their codes (IR-, not Core Lint's) and
  messages. Comments in the code cite the codes.

  Scope (ir.chr Notes [Var records at uses] and [Join scope]):
  - IR-S1 "not in scope": a use, or a call, apply or pap fn, names a
    binder on the path, an own top or an extid. Locals are keyed by
    serial, as in Core Lint's Note [Local scope].
  - IR-S2 "not the binding's record": name, rep and evaluated as
    bound. An extid's var is (var N REP E), E #t when REP is not
    lifted or its iface kind is a value (fun, static_con, static_pap,
    unlifted), #f for a caf or a name with no binder.
  - IR-S3 "worker or primop used as a value": an extid of those kinds.
  - IR-S4 "bound twice": a serial bound twice in one top (serials are
    unique in an entry, Note [Fresh names] in (vhc backend
    lower-env)). Join labels share the serial space with the binders:
    codegen keys labels by serial and names them like vars. "label
    with an e name". "top bound twice" for tops.
  - IR-S5 "local binder with an e name"; "top of another module": a
    top is an own e name, or GHC's root main::Main.main (in unit main
    whatever the own unit); "top with an l name".
  - IR-S6 labels: "jump to a label not in scope", "jump arg count",
    "label already in scope". See Note [Tails].

  Reps (ir.chr Note [Reps after flattening]):
  - IR-R1 "tuple or sum var": on every var record. A foreign op's reps
    are a signature, not vars.
  - IR-R2 "unlifted var not evaluated".
  - IR-R3 "binder rep": a fun, thunk, pap or letrec binder is lifted;
    a con binder lifted or unlifted. "non-lifted top", "string top not
    addr".
  - IR-R4 "arg rep": an atom has its param's rep, where the param is
    known: a call's, jump's or pap's own callee (an imported fun has
    no param reps), a con's REPARG leaves, a primop's mono args, a
    foreign op's args. void fills a zero, lifted or unlifted param
    (ir.chr Note [void]). Not checked: an eval of an atom (ir.chr Note
    [eval of an atom]), apply args.
  - IR-R5 "values rep": a values atom in a let-values rhs tail has its
    binder's rep. void fits only a zero binder: a pointer sum dummy is
    a cast of void (Note [Unboxed sums] in (vhc backend lower), D214).
    Not checked: a values in a fun body (no result reps). Its void is
    a zero leaf all the same.
  - IR-R6 "alt binder rep": an acon binder has its field leaf's rep.

  Evaluated flags (§7.3 known-evaluated, D123):
  - IR-E1 "wrong evaluated flag": a lifted binder is evaluated iff it
    is an eval binder, a let, letrec or top binder of a fun, con or
    pap, or an acon binder of a strict field. So thunk binders, fun and
    join params, let-values binders and lazy fields (tuple and sum
    REPARG leaves too) are not. No strictness analysis yet: W/W will
    relax this.

  Tails (ir.chr Note [Tail force]):
  - IR-T1 "tail atom may be a thunk": in a tail of a fun or thunk body.

  Calls (Note [known_calls] in ir.chr):
  - IR-C1 "call of no known fun": an own fun top, a let or letrec fun
    in scope, or an extid whose iface kind is fun N.
  - IR-C2 "call arg count": the params, or N atoms.
  - IR-C3 "call of a unary class op": an own selector of a UNARY class
    is never called (Note [Unary class magic] in (vhc backend lower)).
  - IR-C4 "apply of a fn not evaluated", "apply of a non-lifted fn",
    "apply with no args".
  - IR-C5 "pap of no known fun", "pap arg count" (1 <= args < arity;
    an imported fun N: 1 <= atoms < N).
  - IR-C6 "known_calls fun used as a value" (an atom, an apply or pap
    fn), "known_calls on a top".
  - IR-C7 "fun with no params": only joins may have none.

  prim (ir.chr Note [prim]):
  - IR-P1 "primop not in the table"; "tagToEnum# in a prim": lowering
    makes it an eval (Note [Primops] in (vhc backend lower)), and
    the runtime has no prim:tagToEnum^.
  - IR-P2 "prim arg count".
  - IR-P3 "prim attributes": effect and out_of_line are the table's; a
    foreign call's are read_write_effect and #t.
  - IR-P4 "foreign target": a ccall of a static function, a dynamic
    ccall, or a static primcall. "dynamic address": the first flat
    arg rep of a dynamic ccall is not addr (the C function's address).
    "foreign arg count": the rep-width sum of its args.
  - IR-P5 "let-values count": a prim in a tail of a let-values rhs
    returns as many values as there are binders. The width of a
    primop's result: a mono rep's rep-width, 1 for a levpoly part, the
    sum of the parts of a utup; unknown with a reppoly part.
  - IR-P6 "prim result width": in a tail of an eval rhs or a thunk
    body a prim returns one value at most (a zero is one).
  - IR-P7 "more than one value": a continuation-style primop (Note
    [One-value results] in (vhc backend primops)) whose width a
    reppoly part hides, in a tail of a let-values rhs: at most one
    binder is not zero. One value, as GHC.
  - IR-P8 capi stub calls (Note [capi calls] in (vhc backend lower)):
    a ccall whose label starts with vhc_capi_ calls a stub of this
    module. "capi stub not in the module": the label is no
    capi-c-name of this module's entries. "capi stub signature": the
    non-zero leaves of its flat arg reps and of its flat result rep
    are not the entry's args and res. A capi conv itself is IR-P4's
    "foreign target": lowering removes it.

  capi entries (ir.chr, MODULE), at module level (the problem's top
  is "capi K"):
  - IR-M1 "capi label": not a C identifier. "capi header": can't go
    in `#include "…"` (capi-header-ok?). "capi value with args".
    "capi rep": a lifted or zero arg, a lifted, zero or unlifted
    result, or a tuple or sum. "capi entry twice": the same as an
    earlier entry. An unused entry is fine (dead code), as a string.

  foreign exports (ir.chr, MODULE), at module level (the problem's
  top is "fexport K"):
  - IR-M2 "fexport name": the cname is not a C identifier, or it has
    a reserved prefix (reserved-c-name?). "fexport
    rep": a c_rep arg or result that is not int … word64, addr, float
    or double. "fexport binder": the bndr is not an own top of the
    module, or its var is not the top's record (Note [Var records at
    uses] in ir.chr), or it is not lifted. A cname used twice is not
    checked: cc rejects it, as with GHC.

  values (ir.chr Note [Multiple values]):
  - IR-V1 "values outside a fun or let-values tail".
  - IR-V2 "let-values count": a values in a tail of a let-values rhs
    has as many atoms as there are binders.
  - IR-V3 "let-values count": an atom there is one value, so it can't
    fill two binders or more. A call or an apply may return a tuple.

  case (§7.3, ir.chr Note [Empty case]):
  - IR-K1 "case of an atom that may be a thunk".
  - IR-K2 "zero-width scrutinee": allowed for a default-only case and
    an EmptyCase only. Codegen does not read the scrutinee then.
  - IR-K3 "default not first", "default with binders", "alit with
    binders", "altcon twice".
  - IR-K4 "acon of no constructor", "acon of a box con" (Note
    [Transparent boxes] in (vhc backend lower)), "acon of an erased
    con", "alt binder count" (flattened fields), "acons of two types".
  - IR-K5 "string alit", "label alit", "alit rep" (the scrutinee's
    rep: a sum tag is a word).
  - IR-K6 "acon scrutinee rep": the scrutinee of acons is lifted or
    unlifted, and the decl's when its kind says (BoxedRep Lifted or
    Unlifted).

  con (§7.4 item 1):
  - IR-N1 "con of no constructor" (unboxed workers have none), "con
    of an erased con". A box con is built with con too: codegen makes
    it the field itself.
  - IR-N2 "con arg count".
  - IR-N3 "strict field not a value": a strict field's atom is no
    lifted var that is not evaluated.
  - IR-N4 "strict field holds a group value": in a letrec, a strict
    field never holds a con or pap binder of the group bound at or
    after its own def (Note [Recursive lets] in (vhc backend lower)).
    Codegen builds the group in order, funs first, and reads strict
    fields; an earlier float is built by then.
  - IR-N5 "static cycle through strict fields": a cycle of con tops
    must have a lazy field or a pap on it (ir.chr, TOP). Each top on
    such a cycle is reported.

  Strings (ir.chr Note [Strings]):
  - IR-G1 "string index out of range" (unused entries are fine).
  - IR-G2 "string rhs not in a top".
  - IR-G3 "string lit". A label lit is fine: an addr atom.
  - IR-G4 "label lit in a top con or pap": a con top is built at
    load, and a label must not be read then; a pap is kept out too,
    for one simple rule (Note [Label atoms] in
    (vhc backend rep)).

  Not checked: fun result widths against callers (the IR has no
  result reps), the reps of a prim's result against let-values
  binders, call or apply results in a let-values rhs.
  |#

  #| Note [Tails]

  Every expr is a tail of one context (il:ctx): a fun body (a top's
  too), a thunk body, an eval rhs or a let-values rhs. The context
  goes down through the bodies of let, letrec, eval and let-values,
  alt rhss, and join and joinrec rhss and bodies (ir.chr Note [Join
  scope]). It says which tail rules hold: the tail force in fun and
  thunk bodies, values in fun bodies and let-values rhss.

  Labels are in scope through tails only, so a new context starts
  with none. A join's label is in scope in its body, a joinrec's in
  its rhss and body. So "a jump only in tail position" follows from
  scope.
  |#

  ;;; The env

  ;; One per module. exts: the extids by symbol. cons: the con of each
  ;; constructor name (conref). unary-sels: the own selectors of a
  ;; UNARY class, by symbol (a set). imports: the ifaces the module is
  ;; compiled against ((vhc backend imports)).
  (define-record-type env
    (fields unit module exts cons unary-sels imports)
    (sealed #t))

  ;; A constructor and its decl.
  (define-record-type conref
    (fields con decl)
    (sealed #t))

  ;; The env of the vcore v. imports: the ifaces v is compiled against
  ;; ((vhc backend imports)): the kinds of imported values (IR-S2,
  ;; IR-C1, IR-C2, IR-C5).
  (define (vcore->lint-env v imports)
    (let* ([h (cf:vcore-header v)]
           [env (make-env (core:header-unit h) (core:header-module h)
                          (make-eq-hashtable) (make-eq-hashtable) (make-eq-hashtable)
                          imports)]
           [decls (append (cf:vcore-decls v)
                          (map core:extdecl-decl (cf:vcore-extdecls v)))]
           [unary (make-eq-hashtable)])
      (for-each (lambda (x)
                  (hashtable-set! (env-exts env) (top-symbol (core:extid-name x)) x))
                (cf:vcore-extids v))
      (for-each (lambda (d)
                  (for-each (lambda (c)
                              (hashtable-set! (env-cons env)
                                              (top-symbol (core:con-name c))
                                              (make-conref c d)))
                            (decl-cons d))
                  (when (class-unary? d)
                    (hashtable-set! unary (top-symbol (decl-name d)) #t)))
                decls)
      (for-each (lambda (s)
                  (match s
                    [(core:dictsel name cls _)
                     (when (hashtable-contains? unary (top-symbol cls))
                       (hashtable-set! (env-unary-sels env) (top-symbol name) #t))]))
                (cf:vcore-dictsels v))
      env))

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

  ;; The UNARY of a class decl, #f for any other.
  (define (class-unary? d)
    (match d
      [(core:class _ _ _ _ _ unary?) unary?]
      [(core:data _ _ _ _) #f]
      [(core:newtype _ _ _ _ _) #f]
      [(core:prim _ _ _) #f]
      [(core:family _ _ _) #f]
      [(core:abstract _ _ _) #f]
      [(core:axiom _ _ _ _) #f]))

  ;; The rep of a value of the decl d, when its kind says: TYPE or
  ;; CONSTRAINT of BoxedRep Lifted or Unlifted (IR-K6).
  (define (decl-rep d)
    (match d
      [(core:data _ _ kind _) (kind-rep kind)]
      [(core:newtype _ _ kind _ _) (kind-rep kind)]
      [(core:class _ _ kind _ _ _) (kind-rep kind)]
      [(core:prim _ _ _) none]
      [(core:family _ _ _) none]
      [(core:abstract _ _ _) none]
      [(core:axiom _ _ _ _) none]))

  (define (kind-rep k)
    (match k
      [(core:tcon _ (cons (core:tprom br (cons (core:tprom lev ()) ())) ()))
       (cond
         [(not (occ=? br "BoxedRep")) none]
         [(occ=? lev "Lifted") (some core:lifted)]
         [(occ=? lev "Unlifted") (some core:unlifted)]
         [else none])]
      [else none]))

  (define (occ=? name occ)
    (match name
      [(core:e _ _ o) (string=? o occ)]
      [(core:l _ _) #f]))

  ;; The conref of the constructor name, or none.
  (define (lookup-con env name)
    (match name
      [(core:e _ _ _) (hashtable-lookup (env-cons env) (top-symbol name))]
      [(core:l _ _) none]))

  ;;; Problems

  ;; A broken rule: where it is (the top's name, "capi K" or "fexport K"), the
  ;; rule's message, and the term as text (cut to about 200
  ;; characters).
  (define-record-type lint-problem
    (fields where message text)
    (sealed #t))

  (define max-text 200)

  ;; IR lint: WHERE: MESSAGE: TERM. WHERE is the top's name, "capi K"
  ;; or "fexport K".
  (define (lint-problem->string p)
    (string-append "IR lint: " (lint-problem-where p) ": "
                   (lint-problem-message p) ": " (lint-problem-text p)))

  ;;; State

  ;; One per module. tops: the own tops by symbol (the first one, when
  ;; a name is bound twice). seen-tops: the tops walked so far.
  ;; n-strings: the strings table's length. unit, module, capis: the
  ;; module's (IR-P8).
  (define-record-type lint
    (fields env tops seen-tops n-strings unit module capis (mutable problems))
    (sealed #t))

  ;; One per top. scope: the l binders in scope, a vector by serial of
  ;; opt(local). seen: the serials bound so far in the top (a set).
  (define-record-type walk
    (fields lint top (mutable scope) seen)
    (sealed #t))

  ;; An l binder in scope. params: a fun's params, when it is bound to
  ;; a fun. known?: the fun's known_calls.
  (define-record-type local
    (fields var params known?)
    (sealed #t))

  ;; A join label in scope and its params.
  (define-record-type label
    (fields name params)
    (sealed #t))

  (define (cut s)
    (if (> (string-length s) max-text)
        (string-append (substring s 0 max-text) "...")
        s))

  (define (bad! w msg text)
    (add-problem! (walk-lint w) (print-fragment print-name (walk-top w)) msg text))

  (define (add-problem! l where msg text)
    (lint-problems-set! l (cons (make-lint-problem where msg (cut text))
                                (lint-problems l))))

  (define (bad-var! w msg x) (bad! w msg (print-fragment print-ir-var x)))
  (define (bad-atom! w msg a) (bad! w msg (print-fragment print-ir-atom a)))
  (define (bad-rhs! w msg r) (bad! w msg (print-fragment print-ir-rhs r)))
  (define (bad-expr! w msg e) (bad! w msg (print-fragment print-ir-expr e)))
  (define (bad-alt! w msg a) (bad! w msg (print-fragment print-ir-alt a)))
  (define (bad-top! w msg t) (bad! w msg (print-fragment print-ir-top t)))

  ;;; Modules

  ;; The problems of the IR module m, env its vcore's (make-lint-env),
  ;; in walk order (Note [IR lint]).
  (define (lint-ir env m)
    (let ([l (make-lint env (make-eq-hashtable) (make-eq-hashtable)
                        (length (ir:module-strings m)) (ir:module-unit m)
                        (ir:module-module m) (ir:module-capis m) '())])
      (capi-entries! l (ir:module-capis m))
      (for-each (lambda (t)
                  (let ([name (ir:var-name (ir:top-bndr t))])
                    (match name
                      [(core:e _ _ _)
                       (let ([s (top-symbol name)])
                         (unless (hashtable-contains? (lint-tops l) s)
                           (hashtable-set! (lint-tops l) s t)))]
                      [(core:l _ _) (void)])))
                (ir:module-binds m))
      (fexport-entries! l (ir:module-fexports m))
      (for-each (lambda (t) (top! l t)) (ir:module-binds m))
      (static-cycles! l (ir:module-binds m))
      (reverse (lint-problems l))))

  ;;; capi entries

  ;; IR-M1 on each entry of es.
  (define (capi-entries! l es)
    (let loop ([es es] [k 0] [seen '()])
      (unless (null? es)
        (let* ([x (car es)]
               [where (string-append "capi " (number->string k))]
               [text (call-with-string-output-port
                      (lambda (out) (print-ir-capi out x k)))]
               [bad (lambda (msg) (add-problem! l where msg text))]
               [h (ir:capi_entry-header x)]
               [r (ir:capi_entry-res x)])
          (unless (c-identifier? (ir:capi_entry-label x)) (bad "capi label"))
          (when (and h (not (capi-header-ok? h))) (bad "capi header"))
          (when (and (not (ir:capi_entry-isfun x)) (pair? (ir:capi_entry-args x)))
            (bad "capi value with args"))
          (unless (and (for-all capi-arg-rep? (ir:capi_entry-args x))
                       (or (not r) (capi-res-rep? r)))
            (bad "capi rep"))
          (when (exists (lambda (y) (same-capi? x y)) seen)
            (bad "capi entry twice"))
          (loop (cdr es) (+ k 1) (cons x seen))))))

  ;; Can r be a C arg of a stub: a non-zero leaf that is not lifted?
  (define (capi-arg-rep? r)
    (match r
      [(core:unlifted) #t]
      [(core:lifted) #f]
      [else (fexport-rep? r)]))

  ;; Can r be a stub's C result: an arg rep that is not unlifted?
  (define (capi-res-rep? r)
    (and (capi-arg-rep? r) (not (core:unlifted? r))))

  ;;; Foreign exports

  ;; IR-M2 on each entry of xs. The tops table is filled.
  (define (fexport-entries! l xs)
    (for-each
     (lambda (x k)
       (let* ([where (string-append "fexport " (number->string k))]
              [text (call-with-string-output-port
                     (lambda (out) (print-ir-fexport out x k)))]
              [bad (lambda (msg) (add-problem! l where msg text))]
              [r (ir:fexport_entry-res x)])
         (unless (and (c-identifier? (ir:fexport_entry-cname x))
                      (not (reserved-c-name? (ir:fexport_entry-cname x))))
           (bad "fexport name"))
         (unless (and (for-all fexport-ctype? (ir:fexport_entry-args x))
                      (or (not r) (fexport-ctype? r)))
           (bad "fexport rep"))
         (unless (fexport-binder? l (ir:fexport_entry-bndr x))
           (bad "fexport binder"))))
     xs
     (iota (length xs))))

  ;; Can t be a C arg or result of a foreign export: bool, or a leaf
  ;; rep int … word64, addr, float or double?
  (define (fexport-ctype? t)
    (match t
      [(ir:c_bool) #t]
      [(ir:c_rep r) (fexport-rep? r)]))

  ;; Is r int … word64, addr, float or double: a leaf with a C type
  ;; that is no heap object?
  (define (fexport-rep? r)
    (match r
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
      [(core:unlifted) #f]
      [(core:lifted) #f]
      [(core:zero) #f]
      [(core:tuple _) #f]
      [(core:sum _) #f]))

  ;; Is x a lifted own top of the module, as at its binding?
  (define (fexport-binder? l x)
    (match (ir:var-name x)
      [(core:e u m _)
       (and (string=? u (lint-unit l))
            (string=? m (lint-module l))
            (let ([t (hashtable-lookup (lint-tops l) (top-symbol (ir:var-name x)))])
              (and t (var=? x (ir:top-bndr t))))
            (lifted? x))]
      [(core:l _ _) #f]))

  ;; IR-P8: the ccall of label with reps args and res, when label is a
  ;; stub's.
  (define (capi-call! w e label args res)
    (let ([prefix "vhc_capi_"]
          [l (walk-lint w)])
      (when (and (>= (string-length label) (string-length prefix))
                 (string=? (substring label 0 (string-length prefix)) prefix))
        (let loop ([es (lint-capis l)] [k 0])
          (cond
            [(null? es) (bad-expr! w "capi stub not in the module" e)]
            [(string=? label (capi-c-name (lint-unit l) (lint-module l) k))
             (let ([x (car es)]
                   [cargs (c-leaves args)]
                   [cres (c-leaves (list res))])
               (unless (and (= (length cargs) (length (ir:capi_entry-args x)))
                            (for-all rep=? cargs (ir:capi_entry-args x))
                            (let ([r (ir:capi_entry-res x)])
                              (if r
                                  (and (= (length cres) 1) (rep=? (car cres) r))
                                  (null? cres))))
                 (bad-expr! w "capi stub signature" e)))]
            [else (loop (cdr es) (+ k 1))])))))

  ;;; Names and vars

  (define (name=? a b)
    (match a
      [(core:e u m o)
       (match b
         [(core:e u2 m2 o2) (and (string=? u u2) (string=? m m2) (string=? o o2))]
         [(core:l _ _) #f])]
      [(core:l o s)
       (match b
         [(core:l o2 s2) (and (string=? o o2) (= s s2))]
         [(core:e _ _ _) #f])]))

  (define (var=? x y)
    (and (name=? (ir:var-name x) (ir:var-name y))
         (rep=? (ir:var-rep x) (ir:var-rep y))
         (eq? (ir:var-evaluated x) (ir:var-evaluated y))))

  (define (lifted? x) (core:lifted? (ir:var-rep x)))

  ;;; Scope

  ;; The local bound at serial s, or none.
  (define (local-at w s)
    (let ([vec (walk-scope w)])
      (if (< s (vector-length vec)) (vector-ref vec s) none)))

  (define (set-local! w s x)
    (let ([vec (walk-scope w)])
      (when (>= s (vector-length vec))
        (let ([new (make-vector (max (+ s 1) (* 2 (vector-length vec))) none)])
          (let loop ([i 0])
            (when (< i (vector-length vec))
              (vector-set! new i (vector-ref vec i))
              (loop (+ i 1))))
          (walk-scope-set! w new)))
      (vector-set! (walk-scope w) s x)))

  ;; The checks of a var record, at a binder or a use: IR-R1, IR-R2.
  (define (var-reps! w x)
    (let ([rep (ir:var-rep x)])
      (when (or (core:tuple? rep) (core:sum? rep)) (bad-var! w "tuple or sum var" x))
      (unless (or (core:lifted? rep) (ir:var-evaluated x))
        (bad-var! w "unlifted var not evaluated" x))))

  ;; A local binder x, before it goes in scope: its record, and IR-S4.
  (define (declare! w x)
    (var-reps! w x)
    (match (ir:var-name x)
      [(core:l _ s)
       (if (hashtable-contains? (walk-seen w) s)
           (bad-var! w "bound twice" x)
           (hashtable-set! (walk-seen w) s #t))]
      [(core:e _ _ _) (bad-var! w "local binder with an e name" x)]))

  ;; IR-S4 for the join label l: its serial is in the binders' space.
  ;; Marks it seen. Gives the problem's message, or none.
  (define (declare-label! w l)
    (match l
      [(core:l _ s)
       (cond
         [(hashtable-contains? (walk-seen w) s) (some "bound twice")]
         [else (hashtable-set! (walk-seen w) s #t) none])]
      [(core:e _ _ _) (some "label with an e name")]))

  ;; Puts x in scope, bound to no fun.
  (define (enter! w x)
    (put-local! w x none #f))

  ;; Puts x in scope, bound to the rhs r: its params and known_calls
  ;; when r is a fun.
  (define (enter-rhs! w x r)
    (match r
      [(ir:fun ps _ known?) (put-local! w x (some ps) known?)]
      [(ir:thunk _) (enter! w x)]
      [(ir:con _ _) (enter! w x)]
      [(ir:pap _ _) (enter! w x)]
      [(ir:string _) (enter! w x)]))

  (define (put-local! w x params known?)
    (match (ir:var-name x)
      [(core:l _ s) (set-local! w s (some (make-local x params known?)))]
      [(core:e _ _ _) (void)]))

  (define (leave! w x)
    (match (ir:var-name x)
      [(core:l _ s) (when (< s (vector-length (walk-scope w))) (set-local! w s none))]
      [(core:e _ _ _) (void)]))

  ;; A plain binder: declared and in scope at once (params, alt
  ;; binders, let-values binders).
  (define (bind-plain! w x)
    (declare! w x)
    (enter! w x))

  ;; The checks of a use of x: IR-S1, IR-S2, IR-S3, IR-R1, IR-R2.
  (define (use! w x)
    (var-reps! w x)
    (let ([name (ir:var-name x)]
          [l (walk-lint w)])
      (match name
        [(core:l _ s)
         (let ([b (local-at w s)])
           (cond
             [(not b) (bad-var! w "not in scope" x)]
             [(not (var=? (local-var b) x)) (bad-var! w "not the binding's record" x)]
             [else (void)]))]
        [(core:e _ _ _)
         (let ([s (top-symbol name)])
           (cond
             [(hashtable-lookup (lint-tops l) s)
              => (lambda (t)
                   (unless (var=? (ir:top-bndr t) x)
                     (bad-var! w "not the binding's record" x)))]
             [(hashtable-lookup (env-exts (lint-env l)) s)
              => (lambda (e) (ext-use! w x e))]
             [else (bad-var! w "not in scope" x)]))])))

  (define (ext-use! w x e)
    (let ([rep (core:extid-rep e)])
      (match (core:extid-kind e)
        [(core:worker) (bad-var! w "worker or primop used as a value" x)]
        [(core:primop) (bad-var! w "worker or primop used as a value" x)]
        [(core:vanilla) (ext-record! w x rep)]
        [(core:classop) (ext-record! w x rep)])))

  ;; IR-S2 on a use x of a vanilla or classop extid of rep.
  (define (ext-record! w x rep)
    (let ([evaluated? (imports-evaluated? (env-imports (env-of w)) (ir:var-name x) rep)])
      (unless (var=? x (ir:make-var (ir:var-name x) rep evaluated?))
        (bad-var! w "not the binding's record" x))))

  ;; N when x is an extid of kind vanilla or classop whose iface kind is
  ;; fun N, else none.
  (define (imported-arity w x)
    (let* ([name (ir:var-name x)]
           [env (env-of w)]
           [e (match name
                [(core:e _ _ _) (hashtable-lookup (env-exts env) (top-symbol name))]
                [(core:l _ _) none])])
      (if (and e (value-extid? e))
          (imports-fun-arity (env-imports env) name)
          none)))

  ;; Is e an extid of kind vanilla or classop?
  (define (value-extid? e)
    (match (core:extid-kind e)
      [(core:vanilla) #t]
      [(core:classop) #t]
      [(core:worker) #f]
      [(core:primop) #f]))

  ;; The params of x when it is a known fun: an own fun top, or a local
  ;; bound to a fun.
  (define (fun-params w x)
    (let ([name (ir:var-name x)])
      (match name
        [(core:l _ s)
         (let ([b (local-at w s)])
           (if b (local-params b) none))]
        [(core:e _ _ _)
         (let ([t (hashtable-lookup (lint-tops (walk-lint w)) (top-symbol name))])
           (if t (rhs-params (ir:top-rhs t)) none))])))

  ;; Is x a local fun with known_calls?
  (define (known-fun? w x)
    (match (ir:var-name x)
      [(core:l _ s)
       (let ([b (local-at w s)])
         (and b (local-known? b)))]
      [(core:e _ _ _) #f]))

  ;; IR-C6: x used as a value.
  (define (value-use! w x)
    (when (known-fun? w x) (bad-var! w "known_calls fun used as a value" x)))

  ;;; Atoms

  (define (atom-rep a)
    (match a
      [(ir:use x) (ir:var-rep x)]
      [(ir:lit l) (literal-rep l)]
      [(ir:str _) core:addr]
      [(ir:void) core:zero]))

  (define (atom! w a)
    (match a
      [(ir:use x) (use! w x) (value-use! w x)]
      [(ir:lit l)
       (when (core:string? l) (bad-atom! w "string lit" a))]
      [(ir:str i) (index! w i (lambda () (bad-atom! w "string index out of range" a)))]
      [(ir:void) (void)]))

  (define (atoms! w as) (for-each (lambda (a) (atom! w a)) as))

  ;; Calls (report) unless i is an index of the strings table.
  (define (index! w i report)
    (unless (< -1 i (lint-n-strings (walk-lint w))) (report)))

  ;; Is a a lifted var that is not evaluated?
  (define (may-be-thunk? a)
    (match a
      [(ir:use x) (and (lifted? x) (not (ir:var-evaluated x)))]
      [(ir:lit _) #f]
      [(ir:str _) #f]
      [(ir:void) #f]))

  (define (zero-width? a)
    (match a
      [(ir:use x) (core:zero? (ir:var-rep x))]
      [(ir:lit _) #f]
      [(ir:str _) #f]
      [(ir:void) #t]))

  ;; Can a fill a param of rep (IR-R4)?
  (define (fits? a rep)
    (match a
      [(ir:void) (or (core:zero? rep) (core:lifted? rep) (core:unlifted? rep))]
      [(ir:use _) (rep=? (atom-rep a) rep)]
      [(ir:lit _) (rep=? (atom-rep a) rep)]
      [(ir:str _) (rep=? (atom-rep a) rep)]))

  ;; IR-R5: the values atom a fits a binder of rep rep. As fits?, but
  ;; void only for a zero rep.
  (define (value-fits? a rep)
    (match a
      [(ir:void) (core:zero? rep)]
      [else (fits? a rep)]))

  ;; IR-R4 on the atoms as against the reps of their params, an opt each
  ;; (none: not known). The counts are equal.
  (define (arg-reps! w reps as)
    (for-each (lambda (rep a)
                (when (and rep (not (fits? a rep))) (bad-atom! w "arg rep" a)))
              reps as))

  ;; The reps of the vars xs, each known.
  (define (known-reps xs) (map (lambda (x) (some (ir:var-rep x))) xs))

  ;;; Tops

  (define (top! l t)
    (let* ([x (ir:top-bndr t)]
           [name (ir:var-name x)]
           [w (make-walk l name (make-vector 16 none) (make-eqv-hashtable))]
           [env (lint-env l)])
      (match name
        [(core:e u m _)
         (unless (or (and (string=? u (env-unit env)) (string=? m (env-module env)))
                     (root-main? name))
           (bad-top! w "top of another module" t))
         (let ([s (top-symbol name)])
           (if (hashtable-contains? (lint-seen-tops l) s)
               (bad-top! w "top bound twice" t)
               (hashtable-set! (lint-seen-tops l) s #t)))]
        [(core:l _ _) (bad-top! w "top with an l name" t)])
      (var-reps! w x)
      (let ([r (ir:top-rhs t)])
        (match r
          [(ir:string i)
           (unless (core:addr? (ir:var-rep x)) (bad-top! w "string top not addr" t))
           (index! w i (lambda () (bad-top! w "string index out of range" t)))]
          [(ir:fun _ _ known?)
           (when known? (bad-top! w "known_calls on a top" t))
           (value-top! w t)]
          [(ir:thunk _) (value-top! w t)]
          [(ir:con _ as)
           (top-labels! w as)
           (value-top! w t)]
          [(ir:pap _ as)
           (top-labels! w as)
           (value-top! w t)]))))

  ;; IR-G4: no label lit in the atoms of a top con or pap.
  (define (top-labels! w as)
    (for-each (lambda (a)
                (match a
                  [(ir:lit l)
                   (when (core:label? l) (bad-atom! w "label lit in a top con or pap" a))]
                  [else (void)]))
              as))

  ;; IR-R3, IR-E1, then the rhs of a top that is no string.
  (define (value-top! w t)
    (let ([x (ir:top-bndr t)]
          [r (ir:top-rhs t)])
      (unless (lifted? x) (bad-top! w "non-lifted top" t))
      (flag! w x (value-rhs? r))
      (rhs! w r)))

  ;; IR-E1 on a lifted binder x: want is the right flag.
  (define (flag! w x want)
    (when (and (lifted? x) (not (eq? (ir:var-evaluated x) want)))
      (bad-var! w "wrong evaluated flag" x)))

  (define (lazy-binder! w x) (flag! w x #f))
  (define (evaluated-binder! w x) (flag! w x #t))

  ;; Is a binder of r evaluated (IR-E1)? A fun, con or pap. A string
  ;; binder is addr, so IR-E1 skips it: #t or #f is the same.
  (define (value-rhs? r)
    (match r
      [(ir:fun _ _ _) #t]
      [(ir:con _ _) #t]
      [(ir:pap _ _) #t]
      [(ir:thunk _) #f]
      [(ir:string _) #t]))

  ;;; Right-hand sides

  ;; IR-R3 on a local binder x of r.
  (define (binder-rep! w x r)
    (let ([rep (ir:var-rep x)])
      (unless (match r
                [(ir:con _ _) (or (core:lifted? rep) (core:unlifted? rep))]
                [(ir:string _) #t]
                [(ir:fun _ _ _) (core:lifted? rep)]
                [(ir:thunk _) (core:lifted? rep)]
                [(ir:pap _ _) (core:lifted? rep)])
        (bad-var! w "binder rep" x))))

  ;; The params of r when it is a fun.
  (define (rhs-params r)
    (match r
      [(ir:fun ps _ _) (some ps)]
      [(ir:thunk _) none]
      [(ir:con _ _) none]
      [(ir:pap _ _) none]
      [(ir:string _) none]))

  (define (rhs! w r)
    (match r
      [(ir:fun ps body _)
       (when (null? ps) (bad-rhs! w "fun with no params" r))
       (params! w ps)
       (expr! w il:in_fun '() body)
       (for-each (lambda (p) (leave! w p)) ps)]
      [(ir:thunk body) (expr! w il:in_thunk '() body)]
      [(ir:con name as) (con! w r name as) (atoms! w as)]
      [(ir:pap f as)
       (use! w f)
       (value-use! w f)
       (let ([ps (fun-params w f)]
             [n (imported-arity w f)])
         (cond
           [ps
            (if (< 0 (length as) (length ps))
                (arg-reps! w (known-reps (list-head ps (length as))) as)
                (bad-rhs! w "pap arg count" r))]
           [n (unless (< 0 (length as) n) (bad-rhs! w "pap arg count" r))]
           [else (bad-rhs! w "pap of no known fun" r)]))
       (atoms! w as)]
      [(ir:string _) (bad-rhs! w "string rhs not in a top" r)]))

  ;; Fun and join params: lazy (IR-E1), and bound.
  (define (params! w ps)
    (for-each (lambda (p)
                (lazy-binder! w p)
                (bind-plain! w p))
              ps))

  ;; IR-N1, IR-N2, IR-R4, IR-N3 on the con rhs r.
  (define (con! w r name as)
    (let ([cr (lookup-con (env-of w) name)])
      (cond
        [(not cr) (bad-rhs! w "con of no constructor" r)]
        [(erased-decl? (conref-decl cr)) (bad-rhs! w "con of an erased con" r)]
        [(not (= (length as) (fields-width cr))) (bad-rhs! w "con arg count" r)]
        [else
         (let ([args (core:con-repargs (conref-con cr))])
           (arg-reps! w (map some (concat (map flat-reps-of args))) as)
           (strict-fields! w args as))])))

  ;; How many atoms the fields of cr are, flattened.
  (define (fields-width cr)
    (fold-left + 0 (map reparg-width (core:con-repargs (conref-con cr)))))

  ;; The atoms of the con name as that fill strict fields, or none when
  ;; the con is unknown or as has the wrong count.
  (define (strict-atoms env name as)
    (let ([cr (lookup-con env name)])
      (cond
        [(not cr) '()]
        [(not (= (length as) (fields-width cr))) '()]
        [else
         (let loop ([ss (leaf-stricts (core:con-repargs (conref-con cr)))] [as as])
           (cond
             [(null? ss) '()]
             [(car ss) (cons (car as) (loop (cdr ss) (cdr as)))]
             [else (loop (cdr ss) (cdr as))]))])))

  ;; IR-N4: each strict field of a con of the letrec bs that names a
  ;; con or pap binder of bs bound at or after it. pos: the position
  ;; of each such binder in bs, by serial.
  (define (group-strict! w bs)
    (let ([pos (make-eqv-hashtable)])
      (for-each (lambda (b i)
                  (when (value-def? (ir:bind-rhs b))
                    (match (ir:var-name (ir:bind-bndr b))
                      [(core:l _ s) (hashtable-set! pos s i)]
                      [(core:e _ _ _) (void)])))
                bs (iota (length bs)))
      (for-each
       (lambda (b i)
         (match (ir:bind-rhs b)
           [(ir:con name as)
            (for-each (lambda (a)
                        (when (group-value-from? pos i a)
                          (bad-atom! w "strict field holds a group value" a)))
                      (strict-atoms (env-of w) name as))]
           [(ir:fun _ _ _) (void)]
           [(ir:thunk _) (void)]
           [(ir:pap _ _) (void)]
           [(ir:string _) (void)]))
       bs (iota (length bs)))))

  ;; Is r a con or a pap?
  (define (value-def? r)
    (match r
      [(ir:con _ _) #t]
      [(ir:pap _ _) #t]
      [(ir:fun _ _ _) #f]
      [(ir:thunk _) #f]
      [(ir:string _) #f]))

  ;; Does a name a group value at position i or later?
  (define (group-value-from? pos i a)
    (match a
      [(ir:use x)
       (match (ir:var-name x)
         [(core:l _ s)
          (let ([k (hashtable-lookup pos s)])
            (and k (>= k i)))]
         [(core:e _ _ _) #f])]
      [(ir:lit _) #f]
      [(ir:str _) #f]
      [(ir:void) #f]))

  ;; IR-N5. The edges: from a con top to each con top that one of its
  ;; strict fields names. A top on a cycle of edges is reported.
  (define (static-cycles! l ts)
    (let ([edges (make-eq-hashtable)]
          [env (lint-env l)])
      (for-each (lambda (t)
                  (let ([s (con-top-symbol l t)])
                    (when s
                      (match (ir:top-rhs t)
                        [(ir:con name as)
                         (hashtable-set! edges s
                                         (strict-targets l (strict-atoms env name as)))]
                        [(ir:fun _ _ _) (void)]
                        [(ir:thunk _) (void)]
                        [(ir:pap _ _) (void)]
                        [(ir:string _) (void)]))))
                ts)
      (for-each (lambda (t)
                  (let ([s (con-top-symbol l t)])
                    (when (and s (reaches? edges s s))
                      (bad-top! (top-walk l t) "static cycle through strict fields" t))))
                ts)))

  ;; A walk to report a problem of the top t outside its walk.
  (define (top-walk l t)
    (make-walk l (ir:var-name (ir:top-bndr t)) (make-vector 0 none) (make-eqv-hashtable)))

  ;; The symbol of the top t when it is the own top of its name and its
  ;; rhs is a con.
  (define (con-top-symbol l t)
    (match (ir:var-name (ir:top-bndr t))
      [(core:e _ _ _)
       (let* ([s (top-symbol (ir:var-name (ir:top-bndr t)))]
              [own (hashtable-lookup (lint-tops l) s)])
         (if (and own (eq? own t) (ir:con? (ir:top-rhs t))) (some s) none))]
      [(core:l _ _) none]))

  ;; The con tops the atoms as name.
  (define (strict-targets l as)
    (fold-right (lambda (a acc)
                  (match a
                    [(ir:use x)
                     (match (ir:var-name x)
                       [(core:e _ _ _)
                        (let* ([s (top-symbol (ir:var-name x))]
                               [t (hashtable-lookup (lint-tops l) s)])
                          (if (and t (ir:con? (ir:top-rhs t))) (cons s acc) acc))]
                       [(core:l _ _) acc])]
                    [(ir:lit _) acc]
                    [(ir:str _) acc]
                    [(ir:void) acc]))
                '()
                as))

  ;; Can the edges lead from from to to, in one step or more?
  (define (reaches? edges from to)
    (let ([seen (make-eq-hashtable)])
      (let loop ([todo (hashtable-ref edges from '())])
        (cond
          [(null? todo) #f]
          [(eq? (car todo) to) #t]
          [(hashtable-contains? seen (car todo)) (loop (cdr todo))]
          [else
           (hashtable-set! seen (car todo) #t)
           (loop (append (hashtable-ref edges (car todo) '()) (cdr todo)))]))))

  (define (env-of w) (lint-env (walk-lint w)))

  (define (reparg-width r) (rep-width (core:reparg-rep r)))
  (define (flat-reps-of r) (flat-reps (core:reparg-rep r)))

  ;; Is each atom of the REPARG r strict (strict-leaves? in (vhc
  ;; backend rep))?
  (define (strict-leaf? r)
    (strict-leaves? (core:reparg-strict r) (core:reparg-rep r)))

  ;; The strict mark of each atom of the REPARGs args.
  (define (leaf-stricts args)
    (concat (map (lambda (r) (make-list (reparg-width r) (strict-leaf? r))) args)))

  (define (concat xss) (fold-right append '() xss))

  ;; IR-N3.
  (define (strict-fields! w args as)
    (for-each (lambda (strict? a)
                (when (and strict? (may-be-thunk? a))
                  (bad-atom! w "strict field not a value" a)))
              (leaf-stricts args) as))

  ;;; Expressions

  (define (forcing? ctx)
    (match ctx
      [(il:in_fun) #t]
      [(il:in_thunk) #t]
      [(il:in_eval) #f]
      [(il:in_lv _) #f]))

  ;; IR-V3: an atom in a let-values rhs tail is one value.
  (define (one-value! w ctx e)
    (match ctx
      [(il:in_lv reps) (when (> (length reps) 1) (bad-expr! w "let-values count" e))]
      [(il:in_fun) (void)]
      [(il:in_thunk) (void)]
      [(il:in_eval) (void)]))

  ;; e in ctx, labels the labels in scope (Note [Tails]).
  (define (expr! w ctx labels e)
    (match e
      [(ir:atom a)
       (atom! w a)
       (when (and (forcing? ctx) (may-be-thunk? a))
         (bad-expr! w "tail atom may be a thunk" e))
       (one-value! w ctx e)]
      [(ir:call f as) (call! w e f as) (atoms! w as)]
      [(ir:apply f as)
       (use! w f)
       (value-use! w f)
       (cond
         [(not (lifted? f)) (bad-expr! w "apply of a non-lifted fn" e)]
         [(not (ir:var-evaluated f)) (bad-expr! w "apply of a fn not evaluated" e)]
         [else (void)])
       (when (null? as) (bad-expr! w "apply with no args" e))
       (atoms! w as)]
      [(ir:prim op as effect out-of-line?)
       (match op
         [(ir:primop name) (primop! w ctx e name as effect out-of-line?)]
         [(ir:foreign conv _ target args res)
          (foreign! w ctx e conv target args res as effect out-of-line?)])
       (atoms! w as)]
      [(ir:let x r body)
       (binder-rep! w x r)
       (flag! w x (value-rhs? r))
       (declare! w x)
       (rhs! w r)
       (enter-rhs! w x r)
       (expr! w ctx labels body)
       (leave! w x)]
      [(ir:letrec bs body)
       (for-each (lambda (b)
                   (let ([x (ir:bind-bndr b)]
                         [r (ir:bind-rhs b)])
                     (unless (lifted? x) (bad-var! w "binder rep" x))
                     (flag! w x (value-rhs? r))
                     (declare! w x)))
                 bs)
       (for-each (lambda (b) (enter-rhs! w (ir:bind-bndr b) (ir:bind-rhs b))) bs)
       (for-each (lambda (b) (rhs! w (ir:bind-rhs b))) bs)
       (group-strict! w bs)
       (expr! w ctx labels body)
       (for-each (lambda (b) (leave! w (ir:bind-bndr b))) bs)]
      [(ir:eval x r body)
       (evaluated-binder! w x)
       (declare! w x)
       (expr! w il:in_eval '() r)
       (enter! w x)
       (expr! w ctx labels body)
       (leave! w x)]
      [(ir:case a alts) (case! w ctx labels e a alts)]
      [(ir:join l ps r body)
       (if (label-in? l labels)
           (bad-expr! w "label already in scope" e)
           (let ([msg (declare-label! w l)])
             (when msg (bad-expr! w msg e))))
       (params! w ps)
       (expr! w ctx labels r)
       (for-each (lambda (p) (leave! w p)) ps)
       (expr! w ctx (cons (make-label l ps) labels) body)]
      [(ir:joinrec js body)
       (let ([ls (fold-left (lambda (ls j)
                              (let* ([l (ir:jbind-label j)]
                                     [msg (if (label-in? l ls)
                                              (some "label already in scope")
                                              (declare-label! w l))])
                                (when msg
                                  (bad! w msg (print-fragment print-ir-jbind j)))
                                (cons (make-label l (ir:jbind-params j)) ls)))
                            labels js)])
         (for-each (lambda (j)
                     (params! w (ir:jbind-params j))
                     (expr! w ctx ls (ir:jbind-rhs j))
                     (for-each (lambda (p) (leave! w p)) (ir:jbind-params j)))
                   js)
         (expr! w ctx ls body))]
      [(ir:jump l as)
       (let ([j (find (lambda (x) (name=? (label-name x) l)) labels)])
         (cond
           [(not j) (bad-expr! w "jump to a label not in scope" e)]
           [(not (= (length (label-params j)) (length as)))
            (bad-expr! w "jump arg count" e)]
           [else (arg-reps! w (known-reps (label-params j)) as)]))
       (atoms! w as)]
      [(ir:values as)
       (match ctx
         [(il:in_fun) (void)]
         [(il:in_thunk) (bad-expr! w "values outside a fun or let-values tail" e)]
         [(il:in_eval) (bad-expr! w "values outside a fun or let-values tail" e)]
         [(il:in_lv reps)
          (if (= (length reps) (length as))
              (for-each (lambda (rep a)
                          (unless (value-fits? a rep) (bad-atom! w "values rep" a)))
                        reps as)
              (bad-expr! w "let-values count" e))])
       (atoms! w as)]
      [(ir:let-values bs r body)
       (for-each (lambda (x)
                   (lazy-binder! w x)
                   (declare! w x))
                 bs)
       (expr! w (il:make-in_lv (map ir:var-rep bs)) '() r)
       (for-each (lambda (x) (enter! w x)) bs)
       (expr! w ctx labels body)
       (for-each (lambda (x) (leave! w x)) bs)]))

  (define (label-in? l labels)
    (exists (lambda (x) (name=? (label-name x) l)) labels))

  ;; IR-C1, IR-C2, IR-R4, IR-C3.
  (define (call! w e f as)
    (use! w f)
    (let ([ps (fun-params w f)]
          [n (imported-arity w f)])
      (cond
        [ps
         (if (= (length ps) (length as))
             (arg-reps! w (known-reps ps) as)
             (bad-expr! w "call arg count" e))]
        [n (unless (= n (length as)) (bad-expr! w "call arg count" e))]
        [else (bad-expr! w "call of no known fun" e)]))
    (match (ir:var-name f)
      [(core:e _ _ _)
       (when (hashtable-contains? (env-unary-sels (env-of w))
                                  (top-symbol (ir:var-name f)))
         (bad-expr! w "call of a unary class op" e))]
      [(core:l _ _) (void)]))

  ;; IR-P5, IR-P6 on a prim of width n in ctx.
  (define (prim-width! w ctx e n)
    (match ctx
      [(il:in_lv reps) (unless (= (length reps) n) (bad-expr! w "let-values count" e))]
      [(il:in_fun) (void)]
      [(il:in_thunk) (when (> n 1) (bad-expr! w "prim result width" e))]
      [(il:in_eval) (when (> n 1) (bad-expr! w "prim result width" e))]))

  ;; How many values a primop's result prep is, or none when a reppoly
  ;; part hides it (IR-P5).
  (define (prep-width x)
    (match x
      [(p:mono r) (some (rep-width r))]
      [(p:levpoly _) (some 1)]
      [(p:reppoly _) none]
      [(p:utup ps)
       (fold-left (lambda (acc q)
                    (let ([k (prep-width q)])
                      (if (and acc k) (some (+ acc k)) none)))
                  (some 0)
                  ps)]))

  ;; IR-P1, IR-P2, IR-P3, IR-R4, IR-P5, IR-P6, IR-P7.
  (define (primop! w ctx e name as effect out-of-line?)
    (let ([op (lookup-primop name)])
      (cond
        [(not op) (bad-expr! w "primop not in the table" e)]
        [(string=? name "tagToEnum#") (bad-expr! w "tagToEnum# in a prim" e)]
        [else
         (cond
           [(not (= (p:primop-arity op) (length as))) (bad-expr! w "prim arg count" e)]
           [else (arg-reps! w (map prep-rep (p:primop-args op)) as)])
         (unless (and (eq? effect (p:primop-effect op))
                      (eq? out-of-line? (p:primop-out_of_line op)))
           (bad-expr! w "prim attributes" e))
         (let ([n (prep-width (p:primop-res op))])
           (if n
               (prim-width! w ctx e n)
               (when (one-value-primop? op) (one-value-prim! w ctx e))))])))

  ;; IR-P7 on a prim of a one-value primop whose width is hidden.
  (define (one-value-prim! w ctx e)
    (match ctx
      [(il:in_lv reps)
       (when (> (length (filter (lambda (r) (not (core:zero? r))) reps)) 1)
         (bad-expr! w "more than one value" e))]
      [(il:in_fun) (void)]
      [(il:in_thunk) (void)]
      [(il:in_eval) (void)]))

  ;; IR-P4, IR-P8, IR-P3, IR-R4, IR-P5, IR-P6.
  (define (foreign! w ctx e conv target args res as effect out-of-line?)
    (unless (match target
              [(core:static _ fun?)
               (match conv
                 [(core:ccall) fun?]
                 [(core:primcall) #t]
                 [(core:capi) #f])]
              [(core:dynamic)
               (match conv
                 [(core:ccall) #t]
                 [(core:primcall) #f]
                 [(core:capi) #f])])
      (bad-expr! w "foreign target" e))
    (match target
      [(core:static label _)
       (match conv
         [(core:ccall) (capi-call! w e label args res)]
         [(core:primcall) (void)]
         [(core:capi) (void)])]
      [(core:dynamic)
       (match conv
         [(core:ccall)
          (let ([reps (concat (map flat-reps args))])
            (unless (and (pair? reps) (core:addr? (car reps)))
              (bad-expr! w "dynamic address" e)))]
         [(core:primcall) (void)]
         [(core:capi) (void)])])
    (unless (and (ir:read_write_effect? effect) out-of-line?)
      (bad-expr! w "prim attributes" e))
    (let ([reps (concat (map flat-reps args))])
      (if (= (length reps) (length as))
          (arg-reps! w (map some reps) as)
          (bad-expr! w "foreign arg count" e)))
    (prim-width! w ctx e (rep-width res)))

  ;;; case

  ;; Is alts a default alone, or none (EmptyCase)?
  (define (default-only? alts)
    (or (null? alts)
        (and (null? (cdr alts)) (core:default? (ir:alt-con (car alts))))))

  ;; IR-K1, IR-K2, IR-K3 (altcon twice), then each alt.
  (define (case! w ctx labels e a alts)
    (atom! w a)
    (when (may-be-thunk? a) (bad-expr! w "case of an atom that may be a thunk" e))
    (when (and (zero-width? a) (not (default-only? alts)))
      (bad-expr! w "zero-width scrutinee" e))
    (let ([seen (make-hashtable string-hash string=?)])
      (let loop ([alts alts] [i 0] [tycon none])
        (unless (null? alts)
          (let* ([alt (car alts)]
                 [key (altcon-key (ir:alt-con alt))])
            (when key
              (if (hashtable-contains? seen key)
                  (bad-alt! w "altcon twice" alt)
                  (hashtable-set! seen key #t)))
            (let ([tc (alt-checks! w a alt i tycon)])
              (alt-scope! w ctx labels alt)
              (loop (cdr alts) (+ i 1) tc)))))))

  ;; The text of an acon's name or an alit's literal, to find one
  ;; twice. None for a default: "default not first" covers it.
  (define (altcon-key c)
    (match c
      [(core:acon name) (some (print-fragment print-name name))]
      [(core:alit l) (some (print-fragment print-literal l))]
      [(core:default) none]))

  ;; IR-K3, IR-K4, IR-K5 on the alt at index i of a case of a. tycon: the decl
  ;; name of the earlier acons, if any. Returns the new one.
  (define (alt-checks! w a alt i tycon)
    (let ([bs (ir:alt-bndrs alt)])
      (match (ir:alt-con alt)
        [(core:default)
         (unless (= i 0) (bad-alt! w "default not first" alt))
         (unless (null? bs) (bad-alt! w "default with binders" alt))
         tycon]
        [(core:alit l)
         (cond
           [(core:string? l) (bad-alt! w "string alit" alt)]
           [(core:label? l) (bad-alt! w "label alit" alt)]
           [(not (rep=? (literal-rep l) (atom-rep a))) (bad-alt! w "alit rep" alt)]
           [else (void)])
         (unless (null? bs) (bad-alt! w "alit with binders" alt))
         tycon]
        [(core:acon name) (acon-checks! w a alt name bs tycon)])))

  ;; IR-K4, IR-E1, IR-R6, then IR-K6 at the first acon of a case of a.
  (define (acon-checks! w a alt name bs tycon)
    (let ([cr (lookup-con (env-of w) name)])
      (cond
        [(not cr) (bad-alt! w "acon of no constructor" alt) tycon]
        [else
         (let ([d (conref-decl cr)]
               [args (core:con-repargs (conref-con cr))])
           (cond
             [(box-con? d (conref-con cr)) (bad-alt! w "acon of a box con" alt)]
             [(erased-decl? d) (bad-alt! w "acon of an erased con" alt)]
             [(not (= (length bs) (fold-left + 0 (map reparg-width args))))
              (bad-alt! w "alt binder count" alt)]
             [else
              (for-each (lambda (b strict? rep)
                          (flag! w b strict?)
                          (unless (rep=? (ir:var-rep b) rep)
                            (bad-var! w "alt binder rep" b)))
                        bs (leaf-stricts args) (concat (map flat-reps-of args)))])
           (when (and tycon (not (name=? tycon (decl-name d))))
             (bad-alt! w "acons of two types" alt))
           (unless tycon (scrutinee-rep! w a alt d))
           (or tycon (some (decl-name d))))])))

  ;; IR-K6 on the scrutinee a of acons of the decl d.
  (define (scrutinee-rep! w a alt d)
    (let ([rep (atom-rep a)]
          [want (decl-rep d)])
      (unless (and (or (core:lifted? rep) (core:unlifted? rep))
                   (or (not want) (rep=? want rep)))
        (bad-alt! w "acon scrutinee rep" alt))))

  ;; The alt's binders in scope over its rhs.
  (define (alt-scope! w ctx labels alt)
    (let ([bs (ir:alt-bndrs alt)])
      (for-each (lambda (b) (bind-plain! w b)) bs)
      (expr! w ctx labels (ir:alt-rhs alt))
      (for-each (lambda (b) (leave! w b)) bs))))
