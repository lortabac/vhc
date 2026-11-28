;;; Join points and the known_calls mark (spec §7.3, D91, D101): an
;;; IR pass run after lowering. See Note [Join points].
(library (vhc backend join-points)
  (export join-points)
  (import (chezscheme)
          (only (vhc std) some none some? hashtable-lookup)
          (vhc match)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types ir) ir:)
          (prefix (ychr ground-types lower) lower:))

  #| Note [Join points]

  Core has no join flag (D91): the plugin demotes GHC's joins to
  plain lets. This pass finds them again, on the IR, where tail
  position is plain to see after ANF. It is GHC's own split: the
  occurrence analyser decides (OccurAnal: okForJoinPoint,
  decideRecJoinPointHood, Note [TailCallInfo]), another pass rewrites
  (SimpleOpt's joinPointBinding_maybe).

  Tail positions of an expr E: E itself; the body of let, letrec,
  eval and let-values; every alt rhs; the rhs and the body of a join
  or a joinrec. Not tails: a fun or thunk body, an eval rhs, a
  let-values rhs, and every atom. Uses in those are demoted.

  Per top, two walks:
  1. Analysis, bottom-up. Each sub-expr gives a usage map: serial ->
     occ (lower.chr). call f in tail is tail_call; the tail force of
     a lifted x (eval y = (atom x) in (atom y), Note [Tail force] in
     ir.chr), or (atom x) of an unlifted x, is tail_return; any other
     atom use is escapes. Demote: tail_call -> known_call,
     tail_return -> escapes. Meet: two of the same give that one,
     tail_call and known_call give known_call, else escapes. A
     binder's entry is taken out at its binding, and the decision is
     final. Only let and letrec funs and the nullary candidates are
     in the maps. The analysis builds no exprs.
  2. Rewrite, top-down, from the joins and known sets.

  The joins:
  - let f = fun ps b in body, f tail_call in body: join f ps = b in
    body, and each call f a jump. b's uses are then not demoted.
  - letrec of funs only, each binder tail_call over the body and all
    rhss: a joinrec. All or none (GHC's Invariant 3), no SCC split.
  - let x = thunk e in body, x tail_return: join x () = e in body,
    each tail force a jump. Note [Nullary joins].
  - eval x = r in body, x not lifted, x tail_return, r ok for
    speculation: join x () = r in body. Note [Nullary joins].
  A label is the binder's name and the params are the fun's, so no
  fresh names are needed. Serials are unique in an entry (Note
  [Fresh names] in (vhc backend lower-env)), so the tables are keyed
  by serial. What the IR side must hold (label scope): Note [Join
  scope] in ir.chr.

  Not joins: nullary con, pap or fun values (nothing to save), tops,
  let-values. Calls always have the callee's arity (lowering
  saturates them), so a mismatch is an internal error. A join whose
  rhs has more lambdas than GHC's join arity shows up as a pap in
  tail position: no join, and no known_calls.

  Differences from GHC: the IR has more tails than Core (seq,
  erasure, box and tuple cases, aliases), so this finds a few more
  joins. Rec groups are not split.
  |#

  #| Note [Nullary joins]

  A thunk becomes a join only when every use is a tail force. So x is
  never captured, and each run of the let makes a new thunk that
  reaches at most one tail. It is forced at most once, right where
  the jump is: same order of effects, no work on paths that don't use
  it, and the result is in WHNF anyway (D123). The thunk, its update
  and its blackhole are saved.

  An unlifted eval binder is a join only when its rhs is ok for
  speculation, in IR terms: a primop prim with no_effect, not out of
  line, or an eval of an unlifted var whose rhs and body are both ok.
  Other evals must run on every path: let y = f x in if b then y
  else 0# (an unlifted let of a call, which Lint allows) must still
  call f, which may loop or have an effect. GHC's div rule
  (quotInt# y 3#: can_fail) and atom rhss (box, cast and alias
  evals) don't count.
  |#

  #| Note [Known calls]

  known_calls (D101) is #t on a let or letrec fun that is not a join
  and whose every use is a call, anywhere: inside thunks, funs and
  eval rhss too (occ tail_call or known_call), or that is dead. An
  atom, a pap or an apply of it clears it. It is a fact: it is set
  with or without zero-width params, and codegen decides what to drop.
  Tops keep #f (D192 (7)): another module may call one through an
  unfolding. A join has no flag: every jump is known.
  |#

  ;; The module m with its joins found and its local funs marked.
  (define (join-points m)
    (ir:module-with-binds m (map top-joins (ir:module-binds m))))

  ;;; State

  ;; One per top, keyed by serial. funs: the arity of each let or
  ;; letrec fun. nullary: the thunk and eval binders that may become
  ;; nullary joins. joins, known: the decisions.
  (define-record-type pass
    (fields funs nullary joins known)
    (sealed #t))

  (define (new-pass)
    (make-pass (make-eqv-hashtable) (make-eqv-hashtable) (make-eqv-hashtable)
               (make-eqv-hashtable)))

  (define (add! set s) (hashtable-set! set s #t))

  ;; The serial of x when it is a local.
  (define (local-serial x)
    (match (ir:var-name x)
      [(core:l _ s) (some s)]
      [(core:e _ _ _) none]))

  (define (serial-of x)
    (or (local-serial x) (error 'serial-of "a local binder with a top name" x)))

  ;; The serial of x when the analysis follows it.
  (define (tracked st x)
    (let ([s (local-serial x)])
      (cond
        [(not s) none]
        [(or (hashtable-contains? (pass-funs st) s)
             (hashtable-contains? (pass-nullary st) s))
         (some s)]
        [else none])))

  (define (in? set x)
    (let ([s (local-serial x)])
      (and s (hashtable-contains? set s))))

  ;;; Occs and usage maps

  (define (calls-only? o) (or (lower:tail_call? o) (lower:known_call? o)))

  ;; eq? on occs: they are enumerations, and anything not listed meets
  ;; to escapes.
  (define (meet a b)
    (cond
      [(eq? a b) a]
      [(and (calls-only? a) (calls-only? b)) lower:known_call]
      [else lower:escapes]))

  (define (demote o)
    (match o
      [(lower:tail_call) lower:known_call]
      [(lower:known_call) o]
      [(lower:tail_return) lower:escapes]
      [(lower:escapes) o]))

  (define (note! u s o)
    (let ([old (hashtable-lookup u s)])
      (hashtable-set! u s (if old (meet old o) o))))

  (define (note-var! st u x o)
    (let ([s (tracked st x)])
      (when s (note! u s o))))

  ;; a and b merged, the smaller into the larger. Both are used up.
  (define (combine! a b)
    (if (< (hashtable-size a) (hashtable-size b))
        (combine-into! b a)
        (combine-into! a b)))

  ;; hashtable-ref: every key is there, the default is never used.
  (define (combine-into! big small)
    (vector-for-each (lambda (s) (note! big s (hashtable-ref small s lower:escapes)))
                     (hashtable-keys small))
    big)

  (define (demote! u)
    (vector-for-each (lambda (s)
                       (hashtable-set! u s (demote (hashtable-ref u s lower:escapes))))
                     (hashtable-keys u))
    u)

  ;; The occ of s in u, taken out.
  (define (take! u s)
    (let ([o (hashtable-lookup u s)])
      (hashtable-delete! u s)
      o))

  ;; The meet of the occs of s in the maps us, none if it is in none.
  (define (occ-in s us)
    (fold-left (lambda (acc u)
                 (let ([o (hashtable-lookup u s)])
                   (cond
                     [(not o) acc]
                     [(not acc) (some o)]
                     [else (some (meet acc o))])))
               none
               us))

  ;;; Analysis

  (define (atom-var a)
    (match a
      [(ir:use x) (some x)]
      [(ir:lit _) none]
      [(ir:str _) none]
      [(ir:void) none]))

  ;; Every var of the atoms as escapes.
  (define (escapes st as)
    (let ([u (make-eqv-hashtable)])
      (for-each (lambda (a)
                  (let ([x (atom-var a)])
                    (when x (note-var! st u x lower:escapes))))
                as)
      u))

  ;; The usage map of e, its uses relative to e itself. It also fills
  ;; st. Its effects are inserts keyed by unique serials, so the order
  ;; of the calls does not matter.
  (define (usage! st e)
    (match e
      [(ir:atom a) (atom-usage st a)]
      [(ir:call f as) (call-usage st f as)]
      [(ir:apply f as) (escapes st (cons (ir:make-use f) as))]
      [(ir:prim _ as _ _) (escapes st as)]
      [(ir:let x rhs body) (let-usage! st x rhs body)]
      [(ir:letrec bs body) (letrec-usage! st bs body)]
      [(ir:eval x r body) (eval-usage! st x r body)]
      [(ir:case a alts)
       (fold-left (lambda (u alt) (combine! u (usage! st (ir:alt-rhs alt))))
                  (escapes st (list a))
                  alts)]
      [(ir:join _ _ r body) (combine! (usage! st r) (usage! st body))]
      [(ir:joinrec js body)
       (fold-left (lambda (u j) (combine! u (usage! st (ir:jbind-rhs j))))
                  (usage! st body)
                  js)]
      [(ir:jump _ as) (escapes st as)]
      [(ir:values as) (escapes st as)]
      [(ir:let-values _ r body) (combine! (demote! (usage! st r)) (usage! st body))]))

  ;; (atom a) in tail: a return of an unlifted var. A lifted one there
  ;; is evaluated (D123), so it is no tail force.
  (define (atom-usage st a)
    (let ([u (make-eqv-hashtable)]
          [x (atom-var a)])
      (when x
        (note-var! st u x
                   (if (core:lifted? (ir:var-rep x)) lower:escapes lower:tail_return)))
      u))

  (define (call-usage st f as)
    (let ([u (escapes st as)]
          [s (local-serial f)])
      (when s
        (let ([n (or (hashtable-lookup (pass-funs st) s)
                     (error 'call-usage "call of a local with no fun binding" f))])
          (unless (= n (length as)) (error 'call-usage "call arity mismatch" f))
          (note! u s lower:tail_call)))
      u))

  (define (let-usage! st x rhs body)
    (match rhs
      [(ir:fun ps b _)
       (let ([s (serial-of x)])
         (hashtable-set! (pass-funs st) s (length ps))
         (let* ([ub (usage! st body)]
                [o (take! ub s)])
           (cond
             [(and o (lower:tail_call? o))
              (add! (pass-joins st) s)
              (combine! ub (usage! st b))]
             [else
              (when (or (not o) (calls-only? o)) (add! (pass-known st) s))
              (combine! ub (demote! (usage! st b)))])))]
      [(ir:thunk b)
       (let ([s (serial-of x)])
         (add! (pass-nullary st) s)
         (nullary-usage! st s (usage! st body) (usage! st b)))]
      [(ir:con _ as) (combine! (usage! st body) (escapes st as))]
      [(ir:pap f as) (combine! (usage! st body) (escapes st (cons (ir:make-use f) as)))]
      [(ir:string _) (usage! st body)]))

  ;; A nullary join candidate s, ub its body's usage, ur its rhs's.
  (define (nullary-usage! st s ub ur)
    (let ([o (take! ub s)])
      (cond
        [(and o (lower:tail_return? o))
         (add! (pass-joins st) s)
         (combine! ub ur)]
        [else (combine! ub (demote! ur))])))

  (define (eval-usage! st x r body)
    (let ([y (forced-var x r body)])
      (cond
        [y
         (let ([u (make-eqv-hashtable)])
           (note-var! st u y lower:tail_return)
           u)]
        [(and (not (core:lifted? (ir:var-rep x))) (spec-ok? r))
         (let ([s (serial-of x)])
           (add! (pass-nullary st) s)
           (nullary-usage! st s (usage! st body) (usage! st r)))]
        [else (combine! (usage! st body) (demote! (usage! st r)))])))

  ;; The var that eval x = r in body forces in tail position, when it
  ;; is the tail force of Note [Tail force] in ir.chr.
  (define (forced-var x r body)
    (match r
      [(ir:atom (ir:use y))
       (if (and (core:lifted? (ir:var-rep y))
                (not (ir:var-evaluated y))
                (returns? x body))
           (some y)
           none)]
      [else none]))

  ;; Is e (atom x)?
  (define (returns? x e)
    (match e
      [(ir:atom (ir:use z))
       (let ([a (local-serial x)]
             [b (local-serial z)])
         (and a b (= a b)))]
      [else #f]))

  ;; Ok for speculation, in IR terms (Note [Nullary joins]).
  (define (spec-ok? e)
    (match e
      [(ir:prim (ir:primop _) _ effect out-of-line?)
       (and (ir:no_effect? effect) (not out-of-line?))]
      [(ir:eval v r body)
       (and (not (core:lifted? (ir:var-rep v))) (spec-ok? r) (spec-ok? body))]
      [else #f]))

  ;; The arity of r when it is a fun.
  (define (fun-arity r)
    (match r
      [(ir:fun ps _ _) (some (length ps))]
      [(ir:thunk _) none]
      [(ir:con _ _) none]
      [(ir:pap _ _) none]
      [(ir:string _) none]))

  (define (rhs-usage! st r)
    (match r
      [(ir:fun _ b _) (usage! st b)]
      [(ir:thunk b) (usage! st b)]
      [(ir:con _ as) (escapes st as)]
      [(ir:pap f as) (escapes st (cons (ir:make-use f) as))]
      [(ir:string _) (make-eqv-hashtable)]))

  ;; The usage maps of the rhss of bs, in bs's order. A loop, not map:
  ;; it has effects.
  (define (rhs-usages! st bs)
    (cond
      [(null? bs) '()]
      [else (cons (rhs-usage! st (ir:bind-rhs (car bs))) (rhs-usages! st (cdr bs)))]))

  (define (letrec-usage! st bs body)
    (let ([ns (map (lambda (b) (fun-arity (ir:bind-rhs b))) bs)]
          [ss (map (lambda (b) (serial-of (ir:bind-bndr b))) bs)])
      (for-each (lambda (n s) (when n (hashtable-set! (pass-funs st) s n))) ns ss)
      (letrec-decide! st ns ss (usage! st body) (rhs-usages! st bs))))

  ;; The joinrec or known_calls decisions of a letrec: ns the arity of
  ;; each binder when it is a fun, ss their serials, ub the body's
  ;; usage, urs the rhss'.
  (define (letrec-decide! st ns ss ub urs)
    (cond
      [(and (for-all some? ns)
            (for-all (lambda (s)
                       (let ([o (occ-in s (cons ub urs))])
                         (and o (lower:tail_call? o))))
                     ss))
       (let ([u (fold-left combine! ub urs)])
         (for-each (lambda (s) (add! (pass-joins st) s) (take! u s)) ss)
         u)]
      [else
       (let ([u (fold-left (lambda (acc ur) (combine! acc (demote! ur))) ub urs)])
         (for-each (lambda (n s)
                     (when n
                       (let ([o (take! u s)])
                         (when (or (not o) (calls-only? o)) (add! (pass-known st) s)))))
                   ns ss)
         u)]))

  ;;; Rewrite

  (define (top-joins t)
    (let ([st (new-pass)]
          [rhs (ir:top-rhs t)])
      (match rhs
        ;; usage! runs for its decisions (st); its map is not needed.
        [(ir:fun ps b k)
         (usage! st b)
         (ir:top-with-rhs t (ir:make-fun ps (rewrite st b) k))]
        [(ir:thunk b)
         (usage! st b)
         (ir:top-with-rhs t (ir:make-thunk (rewrite st b)))]
        [(ir:con _ _) t]
        [(ir:pap _ _) t]
        [(ir:string _) t])))

  (define (rewrite st e)
    (match e
      [(ir:atom a)
       (let ([x (atom-var a)])
         (if (and x (in? (pass-joins st) x)) (ir:make-jump (ir:var-name x) '()) e))]
      [(ir:call f as)
       (if (in? (pass-joins st) f) (ir:make-jump (ir:var-name f) as) e)]
      [(ir:apply _ _) e]
      [(ir:prim _ _ _ _) e]
      [(ir:let x rhs body)
       (if (in? (pass-joins st) x)
           (let-join st x rhs body)
           (ir:make-let x (rewrite-rhs st x rhs) (rewrite st body)))]
      [(ir:letrec bs body)
       (if (exists (lambda (b) (in? (pass-joins st) (ir:bind-bndr b))) bs)
           (ir:make-joinrec (map (lambda (b) (jbind-of st b)) bs) (rewrite st body))
           (ir:make-letrec (map (lambda (b) (rewrite-bind st b)) bs) (rewrite st body)))]
      [(ir:eval x r body)
       (let ([y (forced-var x r body)])
         (cond
           [(and y (in? (pass-joins st) y)) (ir:make-jump (ir:var-name y) '())]
           [(in? (pass-joins st) x)
            (ir:make-join (ir:var-name x) '() (rewrite st r) (rewrite st body))]
           [else (ir:make-eval x (rewrite st r) (rewrite st body))]))]
      [(ir:case a alts)
       (ir:make-case a (map (lambda (alt)
                              (ir:alt-with-rhs alt (rewrite st (ir:alt-rhs alt))))
                            alts))]
      [(ir:join l ps r body) (ir:make-join l ps (rewrite st r) (rewrite st body))]
      [(ir:joinrec js body)
       (ir:make-joinrec (map (lambda (j)
                               (ir:jbind-with-rhs j (rewrite st (ir:jbind-rhs j))))
                             js)
                        (rewrite st body))]
      [(ir:jump _ _) e]
      [(ir:values _) e]
      [(ir:let-values bs r body)
       (ir:make-let-values bs (rewrite st r) (rewrite st body))]))

  ;; The join made from let x = rhs in body.
  (define (let-join st x rhs body)
    (match rhs
      [(ir:fun ps b _) (ir:make-join (ir:var-name x) ps (rewrite st b) (rewrite st body))]
      [(ir:thunk b) (ir:make-join (ir:var-name x) '() (rewrite st b) (rewrite st body))]
      [(ir:con _ _) (error 'let-join "a join of a value" x)]
      [(ir:pap _ _) (error 'let-join "a join of a value" x)]
      [(ir:string _) (error 'let-join "a join of a value" x)]))

  ;; A bind of a joinrec: always a fun (letrec-usage! checks).
  (define (jbind-of st b)
    (match (ir:bind-rhs b)
      [(ir:fun ps body _)
       (ir:make-jbind (ir:var-name (ir:bind-bndr b)) ps (rewrite st body))]
      [(ir:thunk _) (error 'jbind-of "a joinrec of a non-fun" b)]
      [(ir:con _ _) (error 'jbind-of "a joinrec of a non-fun" b)]
      [(ir:pap _ _) (error 'jbind-of "a joinrec of a non-fun" b)]
      [(ir:string _) (error 'jbind-of "a joinrec of a non-fun" b)]))

  (define (rewrite-bind st b)
    (ir:bind-with-rhs b (rewrite-rhs st (ir:bind-bndr b) (ir:bind-rhs b))))

  (define (rewrite-rhs st x r)
    (match r
      [(ir:fun ps b _) (ir:make-fun ps (rewrite st b) (in? (pass-known st) x))]
      [(ir:thunk b) (ir:make-thunk (rewrite st b))]
      [(ir:con _ _) r]
      [(ir:pap _ _) r]
      [(ir:string _) r])))
