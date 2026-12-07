;;; Static forms (spec §7.3, D124): the float of each makeStatic call
;;; to a top of its own, and the keys of the static pointer table. A
;;; Core-to-Core pass that compile runs before anything else reads the
;;; module. See Note [Static forms].
(library (vhc backend statics)
  (export
    ;; The pass
    float-statics makestatic-id?
    ;; Keys and entries
    static-key static-occ static-occ-index static-entries)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc backend iface) fnv1a-128)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types iface) iface:))

  #| Note [Static forms]

  GHC's plan for `static e`: the desugarer makes it
  `makeStatic @a loc e`, FloatOut floats the whole call to a top, and
  tidy turns that top into `StaticPtr k1 k2 info e` and puts it in the
  static pointer table under its key. The table maps the key to the
  StaticPtr itself: deRefStaticPtr takes e out of it.

  We do the same, in one pass on Core (float-statics). Each saturated
  app of the extid ghc-internal:GHC.Internal.StaticPtr.Internal.makeStatic,
  `makeStatic @a loc e`, at any depth, becomes the new top

    $static:K = /\tvs. let LETS in
                  StaticPtr @a K1 K2
                    (StaticPtrInfo (unpackCString# "UNIT")
                                   (unpackCString# "MODULE")
                                   loc)
                    e

  and the site becomes `$static:K @tvs`.

  - tvs: all the type binders in scope at the site (lams and alts),
    outer first. GHC takes only the free ones; after erasure it is the
    same.
  - LETS: the local lets and strict lets that loc and e use (Note
    [Closed local lets]). Usually none.
  - K counts the forms of the module from 0: the entries in module
    order, left to right, then the new tops in K order, so a form
    inside e gets a later K. GHC counts after FloatOut.
  - The key is the FNV-1a 128 of "UNIT:MODULE:K" (static-key), not
    GHC's MD5: K1 the high 64 bits, K2 the low ones. It only depends on
    the module and K, so a recompile keeps it.
  - The occ $static:K can't clash with a user name: `:` is not allowed
    in a varid, as with GHC's $sel:. The binder is not exported.
  - The top's rhs is a con app with non-atom args, so it is a caf
    (Note [Top kinds] in (vhc backend rep)): a thunk in the table,
    forced by whoever looks it up. GHC's is a static con.
  - The pass adds the extids it uses: unpackCString# and the two
    workers. The makeStatic extid stays. So the module now needs
    GHC.Internal.CString and GHC.Internal.StaticPtr (Note [Interface
    search] in (vhc backend imports)). The compile order comes from
    the header deps, which may not name CString. If CString is given
    in the same run and not compiled yet, its Core-only iface serves
    (Note [Given modules] there), as for any need the headers don't
    show. It adds no extdecl: Addr# in
    unpackCString#'s TYPE may have none, and lowering doesn't need it.
  - The new top keeps the binders of loc and e, serials and all. They
    are unique in the entry, as lowering needs (Note [Fresh names] in
    (vhc backend lower-env)), but not 0, 1, … in print order: the
    floated module is not canonical text. Nothing prints it.

  Why on Core and not in lowering: the own tops are known before
  anything is lowered, and the Core-only iface, the IR iface and the
  IR lint env all read the binds. A top made while lowering would be
  missing from the Core-only iface. So compile floats once, first, and
  every later pass sees an ordinary module.

  Internal errors:
  - a free local variable of loc or e that is bound by a lam, an alt
    or a case that is no strict let, or by a let that needs one (Note
    [Closed local lets]);
  - an under- or over-applied makeStatic, or a bare one;
  - no extdecl of StaticPtr or StaticPtrInfo (the plugin's externals
    name both: makeStatic's TYPE names StaticPtr).
  A coercion here is a summary of types, so it names no variable.

  GHC.Internal.StaticPtr.Internal itself defines makeStatic as a top,
  not an extid, so the pass leaves it alone.

  Nothing may drop a $static:K top or inline it away: its entry in
  the table refers to it (Note [Static entries] in iface.chr).
  |#

  #| Note [Closed local lets]

  GHC accepts a free variable in a static form when it is let-bound to
  something closed (GHC-88431), and the exported Core may still have
  that let:

    f n = let go 0 = 0; go k = go (k - 1) in static go

  FloatOut floats the let out with the form. Here the new top takes a
  copy of each let group the form needs, transitively, in its original
  group (nonrec or rec) and order, outer first. The let stays where it
  was. Core is pure, so the copy is safe; the cost is that the
  binding may be evaluated twice. A copy is also a second object, so
  code that relies on sharing (unsafePerformIO, pointer equality,
  StableName) can tell.

  A strict let, `let !x = rhs` (and every variable binding under
  {-# LANGUAGE Strict #-}), is a case in Core:
  `case rhs of x { DEFAULT -> body }`. A case with one DEFAULT alt
  and no alt binders counts as a strict let of its binder. Its copy is
  the case itself, around the StaticPtr value, not `let x = rhs`:
  forcing the new top evaluates rhs first, as the original does before
  it reaches the site. So the strictness the user asked for stays: a
  diverging rhs diverges here too, never later inside e. (A lookup by
  key forces the top too, without passing the site: then rhs runs
  where the program never ran it.) The case also takes an unlifted x,
  and a let can't bind every unlifted rhs. Strict pattern bindings
  are a lazy let of the tuple plus a case, so they need no more.

  The walk keeps the binders in scope (local): a let group, a strict
  let, or the binders of a lam, another case or an alt. needed-locals
  looks up each free variable of loc and e: a let group or a strict
  let is needed, and so is what its own free variables need; anything
  else is an internal error that names the form's free variable. The
  copy is the group as walked, so its own sites are already refs to
  their tops. A rec group is in scope in its own rhss before its walk
  is done, so the new top is built only after the walk
  (walk-floats!). Its type variables are among the site's tvs, which
  the top abstracts.
  |#

  ;;; Names

  (define (ghc-name mname occ) (core:make-e "ghc-internal" mname occ))

  (define makestatic-id (ghc-name "GHC.Internal.StaticPtr.Internal" "makeStatic"))
  (define unpack-name (ghc-name "GHC.Internal.CString" "unpackCString#"))
  (define static-ptr-name (ghc-name "GHC.Internal.StaticPtr" "StaticPtr"))
  (define static-info-name (ghc-name "GHC.Internal.StaticPtr" "StaticPtrInfo"))

  (define (same-name? a b)
    (match a
      [(core:e u m o)
       (match b
         [(core:e u2 m2 o2) (and (string=? u u2) (string=? m m2) (string=? o o2))]
         [(core:l _ _) #f])]
      [(core:l o n)
       (match b
         [(core:e _ _ _) #f]
         [(core:l o2 n2) (and (string=? o o2) (= n n2))])]))

  ;; Is name ghc-internal:GHC.Internal.StaticPtr.Internal.makeStatic?
  (define (makestatic-id? name) (same-name? name makestatic-id))

  ;; Does a in (unit, module, occ) order come before b? Both e names.
  (define (name<? a b)
    (match a
      [(core:e u m o)
       (match b
         [(core:e u2 m2 o2)
          (cond
            [(not (string=? u u2)) (string<? u u2)]
            [(not (string=? m m2)) (string<? m m2)]
            [else (string<? o o2)])]
         [(core:l _ _) #f])]
      [(core:l _ _) #f]))

  ;; The occ of the K-th static top.
  (define (static-occ k) (string-append "$static:" (number->string k)))

  ;; K when occ is (static-occ K), else none.
  (define (static-occ-index occ)
    (let ([prefix "$static:"])
      (if (and (> (string-length occ) (string-length prefix))
               (string=? (substring occ 0 (string-length prefix)) prefix))
          (let* ([digits (substring occ (string-length prefix) (string-length occ))]
                 [n (string->number digits 10)])
            (if (and n (exact? n) (integer? n) (>= n 0)
                     (string=? (number->string n) digits))
                (some n)
                none))
          none)))

  ;;; Keys

  (define two-64 (expt 2 64))

  ;; The key of the K-th static form of unit:mname, as two halves in
  ;; [0, 2^64): the high and the low 64 bits of the FNV-1a 128 of
  ;; "UNIT:MODULE:K".
  (define (static-key unit mname k)
    (let ([h (fnv1a-128 (string->utf8 (string-append unit ":" mname ":"
                                                     (number->string k))))])
      (values (quotient h two-64) (remainder h two-64))))

  ;; The static entries of unit:mname, in K order, from the occs of its
  ;; tops (Note [Static entries] in iface.chr). Occs that are no
  ;; static-occ are skipped.
  (define (static-entries unit mname occs)
    (let ([ks (list-sort < (fold-left (lambda (acc occ)
                                        (let ([k (static-occ-index occ)])
                                          (if k (cons k acc) acc)))
                                      '()
                                      occs))])
      (map (lambda (k)
             (let-values ([(k1 k2) (static-key unit mname k)])
               (assert (and (<= 0 k1) (< k1 two-64) (<= 0 k2) (< k2 two-64)))
               (iface:make-static k1 k2 (static-occ k))))
           ks)))

;;; The pass

  ;; A new top, before its rhs is walked: the index of the entry it
  ;; comes from (through other new tops), its binder, the type binders
  ;; it abstracts (outer first), the locals it takes along (outer
  ;; first), its StaticPtr value and that value's type. See Note
  ;; [Closed local lets].
  (define-record-type float
    (fields src bndr scope needs value type)
    (sealed #t))

  ;; The state of one run. unit and mname: the module's. ptr and info:
  ;; the datacons of StaticPtr and StaticPtrInfo. next: the next K.
  ;; floats: the new tops by K.
  (define-record-type floater
    (fields unit mname ptr info (mutable next) floats)
    (sealed #t))

  ;; What binds a local: a let (lazy-let), a strict let
  ;; (strict-case: `case scrut of x { DEFAULT -> … }`), or a lam, an
  ;; alt or another case (lam-like). Three constants of a record, not a
  ;; chr_type enum: it is local to this library, so a schema type isn't
  ;; worth it (as tail-mode in (vhc backend codegen)). Compare with eq?.
  (define-record-type binding
    (fields name)
    (sealed #t))

  (define lazy-let (make-binding "lazy let"))
  (define strict-case (make-binding "strict case"))
  (define lam-like (make-binding "lam-like"))

  ;; A group of local binders in scope at a site, for the walk. names:
  ;; the binders. how: what binds them. orig: the bind, as in the input:
  ;; the let's, or nonrec x = scrut for a strict case; none when lam-like.
  ;; walked: orig with its own sites floated, once the walk is past it
  ;; (a rec group is in scope in its own rhss before that).
  (define-record-type local
    (fields names how orig (mutable walked))
    (sealed #t))

  ;; v with each makeStatic site floated (Note [Static forms]), and the
  ;; origin of each of its binds: a vector, the index in v's binds of
  ;; the entry it comes from. The new tops go at the end, in K order.
  ;; A v with no makeStatic extid comes back as it is.
  (define (float-statics v)
    (let ([n (length (cf:vcore-binds v))])
      (if (exists (lambda (x) (makestatic-id? (core:extid-name x)))
                  (cf:vcore-extids v))
          (float-module v n)
          (values v (list->vector (iota n))))))

  (define (float-module v n)
    (let* ([h (cf:vcore-header v)]
           [st (make-floater (core:header-unit h) (core:header-module h)
                             (data-con v static-ptr-name) (data-con v static-info-name)
                             0 (make-eqv-hashtable))]
           [binds (let loop ([bs (cf:vcore-binds v)] [i 0] [acc '()])
                    (if (null? bs)
                        (reverse acc)
                        (loop (cdr bs) (+ i 1)
                              (cons (walk-bind! st i '() '() (car bs)) acc))))]
           [news (walk-floats! st)])
      (values (cf:vcore-with-binds
               (cf:vcore-with-extids v (add-extids (cf:vcore-extids v)
                                                   (floater-ptr st) (floater-info st)))
               (append binds (map snd news)))
              (list->vector (append (iota n) (map fst news))))))

  ;; The new tops, in K order, each built and walked in turn (so a form
  ;; inside one gets the next K), with its src. A top is built only
  ;; now: by then every let it takes along has been walked.
  (define (walk-floats! st)
    (let loop ([k 0] [acc '()])
      (if (= k (floater-next st))
          (reverse acc)
          (let* ([f (or (hashtable-lookup (floater-floats st) k)
                        (error 'walk-floats! "no new top" k))]
                 [rhs (float-rhs f)])
            (loop (+ k 1)
                  (cons (pair (float-src f)
                              (core:make-nonrec (float-bndr f)
                                                (walk! st (float-src f) '() '() rhs)))
                        acc))))))

  ;; /\scope. needs in value: a let, or a strict case, per local.
  (define (float-rhs f)
    (let ([body (fold-right (lambda (l acc)
                              (let ([b (local-walked l)])
                                (if b
                                    (wrap-local l b (float-type f) acc)
                                    (error 'float-rhs "a local not walked yet"
                                           (name-text (car (local-names l)))))))
                            (float-value f)
                            (float-needs f))])
      (if (null? (float-scope f)) body (core:make-lam (float-scope f) body))))

  ;; body under the copy of local l, b its walked bind: `let b in body`,
  ;; or for a strict case, `case scrut of x { DEFAULT -> body }` of type
  ;; ty.
  (define (wrap-local l b ty body)
    (cond
      [(eq? (local-how l) lazy-let) (core:make-let b body)]
      [(eq? (local-how l) strict-case)
       (match b
         [(core:nonrec x scrut)
          (core:make-case scrut x ty (list (core:make-alt core:default '() body)))]
         [(core:rec _) (error 'wrap-local "a strict case as a rec")])]
      [else (error 'wrap-local "a lam-like local" (name-text (car (local-names l))))]))

  ;; A data type with one con: its name, its binders and the con.
  (define-record-type datacon
    (fields name tcbs con)
    (sealed #t))

  ;; The data extdecl named name, with its one con. It must be there.
  (define (data-con v name)
    (let ([d (or (find (lambda (x)
                         (match (core:extdecl-decl x)
                           [(core:data n _ _ _) (same-name? n name)]
                           [else #f]))
                       (cf:vcore-extdecls v))
                 (error 'data-con "no extdecl: the plugin's externals should name it"
                        (name-text name)))])
      (match (core:extdecl-decl d)
        [(core:data _ tcbs _ cons)
         (if (= (length cons) 1)
             (make-datacon name tcbs (car cons))
             (error 'data-con "not one constructor" (name-text name)))]
        [else (error 'data-con "not a data extdecl" (name-text name))])))

  (define (name-text name)
    (match name
      [(core:e u m o) (string-append u ":" m "." o)]
      [(core:l o _) o]))

  ;;; Walking

  ;; b with its sites floated. src: its index. tvs: the type binders in
  ;; scope, inner first. env: the locals in scope, inner first.
  (define (walk-bind! st src tvs env b)
    (match b
      [(core:nonrec bndr rhs) (core:make-nonrec bndr (walk! st src tvs env rhs))]
      [(core:rec defs)
       (core:make-rec (reverse (fold-left (lambda (acc d)
                                            (cons (core:make-def (core:def-bndr d)
                                                                 (walk! st src tvs env
                                                                        (core:def-rhs d)))
                                                  acc))
                                          '()
                                          defs)))]))

  ;; e with its sites floated, left to right.
  (define (walk! st src tvs env e)
    (match e
      [(core:var name)
       (if (makestatic-id? name)
           (error 'walk! "makeStatic that is not saturated")
           e)]
      [(core:lit _) e]
      [(core:app fn args)
       (let-values ([(head all) (app-spine e)])
         (if (static-head? head)
             (float-site! st src tvs env all)
             (let* ([fn2 (walk! st src tvs env fn)]
                    [args2 (walk-exprs! st src tvs env args)])
               (core:make-app fn2 args2))))]
      [(core:lam bndrs body)
       (core:make-lam bndrs
                      (walk! st src (add-tvs bndrs tvs) (add-bound bndrs env) body))]
      [(core:let b body)
       (match b
         [(core:nonrec bndr _)
          (let* ([b2 (walk-bind! st src tvs env b)]
                 [l (make-local (list (bndr-name bndr)) lazy-let (some b) (some b2))]
                 [inner (cons l env)]
                 [body2 (walk! st src tvs inner body)])
            (core:make-let b2 body2))]
         [(core:rec defs)
          (let* ([l (make-local (map (lambda (d) (bndr-name (core:def-bndr d))) defs)
                                lazy-let (some b) none)]
                 [inner (cons l env)]
                 [b2 (walk-bind! st src tvs inner b)])
            (local-walked-set! l (some b2))
            (core:make-let b2 (walk! st src tvs inner body)))])]
      [(core:case scrut bndr ty alts)
       (let* ([scrut2 (walk! st src tvs env scrut)]
              ;; The case binder: a strict let, or lam-like.
              [inner (if (strict-case? bndr alts)
                         (cons (make-local (list (bndr-name bndr)) strict-case
                                           (some (core:make-nonrec bndr scrut))
                                           (some (core:make-nonrec bndr scrut2)))
                               env)
                         (add-bound (list bndr) env))]
              [alts2 (reverse
                      (fold-left (lambda (acc a)
                                   (match a
                                     [(core:alt con bs rhs)
                                      (cons (core:make-alt
                                             con bs
                                             (walk! st src (add-tvs bs tvs)
                                                    (add-bound bs inner) rhs))
                                            acc)]))
                                 '()
                                 alts))])
         (core:make-case scrut2 bndr ty alts2))]
      [(core:cast inner co) (core:make-cast (walk! st src tvs env inner) co)]
      [(core:tyarg _) e]
      [(core:coarg _) e]
      [(core:fcall _ _ _ _ _) e]))

  (define (walk-exprs! st src tvs env es)
    (reverse (fold-left (lambda (acc x) (cons (walk! st src tvs env x) acc)) '() es)))

  ;; The type binders of bs on top of tvs.
  (define (add-tvs bs tvs)
    (fold-left (lambda (acc b) (if (core:tybndr? b) (cons b acc) acc)) tvs bs))

  ;; Is case … of bndr alts a strict let: one DEFAULT alt with no
  ;; binders, and bndr an id? Then bndr is a local like a nonrec let's
  ;; (Note [Closed local lets]). The binders of any other case stay
  ;; lam-like.
  (define (strict-case? bndr alts)
    (and (core:id? bndr)
         (= (length alts) 1)
         (match (car alts)
           [(core:alt con bs _) (and (core:default? con) (null? bs))])))

  ;; env with the lam, case or alt binders bs: not lets.
  (define (add-bound bs env)
    (cons (make-local (map bndr-name bs) lam-like none none) env))

  ;; The head of the app e and all its args, type args too. Nested apps
  ;; are one; casts on the way go.
  (define (app-spine e)
    (match e
      [(core:app fn args)
       (let-values ([(head more) (app-spine fn)])
         (values head (append more args)))]
      [(core:cast inner _) (app-spine inner)]
      [else (values e '())]))

  (define (static-head? e)
    (match e
      [(core:var name) (makestatic-id? name)]
      [else #f]))

  (define (value-arg? e)
    (not (or (core:tyarg? e) (core:coarg? e))))

  ;; The site makeStatic args: a ref to a new top K. args must be
  ;; @a loc e.
  (define (float-site! st src tvs env args)
    (unless (and (= (length args) 3) (value-arg? (cadr args)) (value-arg? (caddr args)))
      (error 'float-site! "makeStatic that is not saturated"))
    (let* ([ty (match (car args)
                 [(core:tyarg t) t]
                 [else (error 'float-site! "makeStatic that is not saturated")])]
           [loc (cadr args)]
           [body (caddr args)]
           [needs (needed-locals env (free-locals body '() (free-locals loc '() '())))]
           [k (floater-next st)]
           [name (core:make-e (floater-unit st) (floater-mname st) (static-occ k))]
           [scope (reverse tvs)]
           [ptr-type (core:make-tcon static-ptr-name (list ty))]
           [type (fold-right (lambda (b acc) (core:make-forall b core:specified acc))
                             ptr-type
                             scope)])
      (floater-next-set! st (+ k 1))
      (hashtable-set! (floater-floats st) k
                      (make-float src (core:make-id name type core:lifted none)
                                  scope needs
                                  (static-value st k ty loc body)
                                  ptr-type))
      (if (null? scope)
          (core:make-var name)
          (core:make-app (core:make-var name)
                         (map (lambda (b) (core:make-tyarg (core:make-tv (bndr-name b))))
                              scope)))))

  ;; StaticPtr @ty K1 K2 (StaticPtrInfo "UNIT" "MODULE" loc) body.
  (define (static-value st k ty loc body)
    (let-values ([(k1 k2) (static-key (floater-unit st) (floater-mname st) k)])
      (define (word64 n) (core:make-lit (core:make-num core:word64 n)))
      (define (unpack str)
        (core:make-app (core:make-var unpack-name)
                       (list (core:make-lit (core:make-string (string->utf8 str))))))
      (define (worker d) (core:make-var (core:con-worker (datacon-con d))))
      (core:make-app (worker (floater-ptr st))
                     (list (core:make-tyarg ty)
                           (word64 k1)
                           (word64 k2)
                           (core:make-app (worker (floater-info st))
                                          (list (unpack (floater-unit st))
                                                (unpack (floater-mname st))
                                                loc))
                           body))))

  (define (bndr-name b)
    (match b
      [(core:id name _ _ _) name]
      [(core:tybndr name _) name]
      [(core:cobndr name _) name]))

  ;;; Free variables
  ;;; See Note [Closed local lets].

  ;; The lets and strict lets of env that the free variables frees
  ;; need, transitively, outer first. A free variable bound by a lam, a case or an alt, or
  ;; let-bound to something that needs one, is an internal error that
  ;; names it.
  (define (needed-locals env frees)
    (let ([found '()])
      (define (not-closed root)
        (error 'needed-locals "static form with a free local variable" (name-text root)))
      (define (need! root x)
        (let ([l (find (lambda (l) (exists (lambda (n) (same-name? n x)) (local-names l)))
                       env)])
          (cond
            [(not l) (not-closed root)]
            [(local-orig l)
             => (lambda (b)
                  (unless (some? (memq l found))
                    (set! found (cons l found))
                    (for-each (lambda (y) (need! root y)) (bind-frees b))))]
            [else (not-closed root)])))
      (for-each (lambda (x) (need! x x)) frees)
      (reverse (filter (lambda (l) (some? (memq l found))) env))))

  ;; The free local term variables of the let bind b.
  (define (bind-frees b)
    (match b
      [(core:nonrec _ rhs) (free-locals rhs '() '())]
      [(core:rec defs)
       (let ([bound (map (lambda (d) (bndr-name (core:def-bndr d))) defs)])
         (fold-left (lambda (acc d) (free-locals (core:def-rhs d) bound acc))
                    '()
                    defs))]))

  ;; acc with the local term variables free in e that are not in bound,
  ;; and not in acc yet. Type and coercion args name no term variable.
  (define (free-locals e bound acc)
    (match e
      [(core:var name)
       (match name
         [(core:l _ _)
          (if (exists (lambda (b) (same-name? b name)) (append bound acc))
              acc
              (cons name acc))]
         [(core:e _ _ _) acc])]
      [(core:lit _) acc]
      [(core:app fn args)
       (fold-left (lambda (a x) (free-locals x bound a)) (free-locals fn bound acc) args)]
      [(core:lam bndrs body) (free-locals body (append (map bndr-name bndrs) bound) acc)]
      [(core:let b body)
       (match b
         [(core:nonrec bndr rhs)
          (free-locals body (cons (bndr-name bndr) bound) (free-locals rhs bound acc))]
         [(core:rec defs)
          (let ([inner (append (map (lambda (d) (bndr-name (core:def-bndr d))) defs)
                               bound)])
            (free-locals body inner
                         (fold-left (lambda (a d) (free-locals (core:def-rhs d) inner a))
                                    acc
                                    defs)))])]
      [(core:case scrut bndr _ alts)
       (let ([inner (cons (bndr-name bndr) bound)])
         (fold-left (lambda (a alt)
                      (match alt
                        [(core:alt _ bs rhs)
                         (free-locals rhs (append (map bndr-name bs) inner) a)]))
                    (free-locals scrut bound acc)
                    alts))]
      [(core:cast inner _) (free-locals inner bound acc)]
      [(core:tyarg _) acc]
      [(core:coarg _) acc]
      [(core:fcall _ _ _ _ _) acc]))

  ;;; Extids

  ;; xs with the extids of unpackCString# and of the workers of ptr
  ;; and info (datacons) added when missing, in name order.
  (define (add-extids xs ptr info)
    (fold-left (lambda (acc x)
                 (if (exists (lambda (y)
                               (same-name? (core:extid-name y) (core:extid-name x)))
                             acc)
                     acc
                     (insert-extid x acc)))
               xs
               (list (core:make-extid unpack-name unpack-type core:lifted core:vanilla)
                     (worker-extid ptr)
                     (worker-extid info))))

  ;; x before the first extid of xs that comes after it.
  (define (insert-extid x xs)
    (cond
      [(null? xs) (list x)]
      [(name<? (core:extid-name x) (core:extid-name (car xs))) (cons x xs)]
      [else (cons (car xs) (insert-extid x (cdr xs)))]))

  ;; Addr# -> [Char].
  (define unpack-type
    (let ([char (core:make-tcon (ghc-name "GHC.Internal.Types" "Char") '())])
      (core:make-arrow core:tt core:many
                       (core:make-tcon (ghc-name "GHC.Internal.Prim" "Addr#") '())
                       (core:make-tcon (ghc-name "GHC.Internal.Types" "List")
                                       (list char)))))

  ;; The worker extid of the con of d, with the worker's type (§6.1):
  ;; forall the type's binders, an arrow per reparg, to the type. These
  ;; cons have no existentials.
  (define (worker-extid d)
    (let* ([c (datacon-con d)]
           [body (fold-right (lambda (r acc)
                               (core:make-arrow core:tt core:one (core:reparg-type r)
                                                acc))
                             (core:make-tcon (datacon-name d)
                                             (map (lambda (tcb)
                                                    (core:make-tv
                                                     (bndr-name (core:tcb-bndr tcb))))
                                                  (datacon-tcbs d)))
                             (core:con-repargs c))]
           [type (fold-right (lambda (tcb acc)
                               (core:make-forall (core:tcb-bndr tcb) core:specified acc))
                             body
                             (datacon-tcbs d))])
      (core:make-extid (core:con-worker c) type core:lifted core:worker))))
