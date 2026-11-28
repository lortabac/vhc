;;; Core Lint level 1 (spec §6.1, D159, D171): checks that a Core
;;; module with its externals is well formed, and gives its diags.
(library (vhc core lint)
  (export
    ;; Linting
    lint-vcore vcore-externals?
    ;; Shared with the IR lint (vhc backend ir-lint)
    literal-rep
    ;; Places, for vhc-backend's diags
    binds-first-line
    ;; Test hooks (tests/unit/core-lint.ss only)
    for-each-place place-line place-text-thunk lint-for-each-name worker-type
    worker-rep)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc core text) diag-at path-column put-string-atom!)
          (vhc core print)
          (only (vhc core read) max-diags)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types diag) diag:))

  #| Note [Two passes]

  Pass 1 (declare-*) looks at the heads of the entries only. It fills
  three tables, one per namespace (§6.1, Lint 1, "One name, one
  thing"), and reports what is declared twice:

  - values: top-level binders, the WORKERs of the module's own data
    and class CONs, and extids. spec NAMEs are in their own table: they
    are value names, but a var of one is unbound;
  - tycons: the NAMEs of decls and extdecls, axioms included;
  - cons: the CON NAMEs of decls and extdecls.

  It also checks that the names the module declares are its own (D161):
  top-level binders, spec NAMEs, and the decls' NAMEs, CON NAMEs and
  WORKERs.

  Extdecls go before extids, so the tycons are all there when an
  extid of the module is checked.

  Pass 2 (walk-*) goes over every entry in file order, down to every
  NAME. Each walk-X function follows print-X of (vhc core print) and
  carries the path of child indices to its datum, for the column of a
  diag (see path-column in (vhc core text)). The path is kept
  reversed, leaf first: one pair per child.

  A diag is reported at most max-diags times per file: the first ones
  found, in the order of checking. They are sorted by line and column
  at the end. Pass 2 skips the entries left once the cap is reached.

  Names: the functions that fill or change the ctx (pass 1's declare-*,
  report!, bind!, unbind!, add-label!, the check-*! helpers and their
  helpers) end in !. The walk-* functions don't: they reach the ctx
  only through these and the on-name hook.
  |#

  #| Note [Local scope]

  Pass 2 keeps the l binders in scope in a vector, ctx-scope: slot N
  holds the binder with serial N while it is in scope, else none. The
  reader makes serials unique in an entry (D161, D163), so there is no
  shadowing and no hashing: a lookup is a vector-ref and a string=? on
  the OCC. The binder must have the right kind too: an id for a var, a
  tybndr for a tv.

  bind! puts a binder in its slot where its scope starts, and unbind!
  takes it out where it ends, in the walk-* function that owns the
  binder list. So every slot is none again at the end of an entry.
  ctx-live counts the binders in scope: walk-entries checks it is 0
  after each entry.

  Top-level binders (e names) are not in the vector: they are in the
  values table, in scope everywhere. bind! skips them.

  The vector is kept for the whole file and doubles when a serial
  does not fit.
  |#

  #| Note [Arity and positions]

  The rules of §6.1, Lint 1, item 2 on apps:
  - A1: each arg is in a place its head's type allows;
  - A2: a counted head gets the right number of type and value args;
  - A3: tyarg and coarg occur only as args of an app, rule or dfun; a
    coarg also as a lam body, a let body or an alt's rhs (D172). The
    rule is local: a let body inside a scrutinee is still a let body.
    The message stays "coarg outside an argument position": it also
    covers a coarg in any other wrong place.

  A1 and A2 look at an app's head when its type is known:
  - a var of a local id: the id's TYPE;
  - a var of an e name in the values table: its type. Workers (own
    data and class workers, worker extids) and primops are counted
    (A2); vanilla ids and classops are not;
  - an fcall: its TYPE, counted;
  - a dfun: its CON's worker type, counted, built from the CON.
  Any other head is not checked. An unbound var is S1's.

  The args go down the type's spine, with no substitution: a forall
  over a tybndr wants a tyarg, one over a cobndr a coarg, an arrow a
  value or a coarg (a GADT worker's equalities are arrows from a ~#
  type). At any other type form the type runs out and the check stops.
  The first arg in a wrong place is reported (A1).

  For a counted head, A2 first counts its type args: one tyarg or
  coarg per leading forall, then any tyargs after them. More than the
  number of foralls is an error. So are fewer, but only when a value
  arg follows: GHC's eta reduction can leave a worker applied to only
  some of its type args (\@b -> MkT @a @b becomes MkT @a), D171. A
  wrong count is the only diag for the app. A coarg after the foralls
  is at a ~# arrow, so it is a value arg. If the type runs out with
  args left, they are too many, unless it ran out at a bare tv: raise#
  and friends may return a function (D171).
  |#

  #| Note [Alternatives]

  check-alts! looks at a case's alts once, before the walk goes into
  them. The rules of §6.1, Lint 1, item 2 on alts:
  - A4: the shape and order. A default comes first, with no binders.
    An alit has no binders, and a case with an alit has a default.
    The alts after the default are strictly increasing: data and
    class acons by TAG, alits by GHC's cmpLit order, prim acons only
    "not twice" (they have no TAG);
  - A5: an acon fits the case binder's type: a data, class or prim
    tycon, and one of its constructors;
  - A6: an acon binds the right binders;
  - A7: an alit's case binder has a rep a literal can have.
  An alt that fails A5 or A7 has no key, and the one before it stays
  the one to compare with.

  Two rep rules (Note [Reps]) are checked here too:
  - R1: an alit's literal has the case binder's rep. It runs after A7,
    and an alit that fails it has no key. When R3 did not check the
    binder (the scrutinee is not a var or lit), a wrong binder rep
    would fail R1 at every alit: then R1 is reported once per case;
  - R2: the id binders of a data or class acon have their REPARGs'
    reps. It runs only when A6 passed.

  One mistake, one diag. An acon that names nothing is S3's: A5 and
  A6 skip it. A bad case binder (a type that is no data type, an
  abstract tycon, a rep no literal has) is the binder's mistake, not
  the alt's: it is reported once per case, at the first acon or alit.
  A case binder whose rep is not the scrutinee's (R3) is reported
  already: A7 and R1 skip the alits.
  |#

  #| Note [Reps]

  The rules of §6.1, Lint 1, item 3:
  - R1, R2: in the alt checks (Note [Alternatives]);
  - R3: the case binder's rep is the scrutinee's, when the scrutinee
    is a var or a lit. A var's rep is its id's REP, or the values
    table's rep for an e name. An own worker's rep may be unknown
    (worker-rep, gap 10): then R3 is skipped;
  - R4: a rec binder, top-level or local, is lifted. GHC also allows
    an unlifted rec join point and a top-level rec bound to an Addr#
    string. Neither occurs in desugared Core, which is what the
    plugin exports;
  - R5: a local nonrec binder that is not lifted is not bound to a lam
    with an id binder.
  zero binders (D29) are fine in R4 and R5 (gap 11). Reps are
  compared with rep=?, by constructor.
  |#

  ;;; Tables

  ;; What a value name stands for. type: its TYPE; rep: opt REP (none
  ;; when unknown); kind: an idkind; line: the line of its entry.
  (define-record-type value
    (fields type rep kind line)
    (sealed #t))

  ;; A type-level name: its decl (the inner DECL of an extdecl) and line.
  (define-record-type tycon
    (fields decl line)
    (sealed #t))

  ;; A constructor name: its CON, the decl that holds it, and the line.
  (define-record-type ctor
    (fields con decl line)
    (sealed #t))

  ;; An entry's place: its line, and a thunk that prints it again (its
  ;; text in the file, since the file is canonical). Only diags call it.
  (define-record-type place
    (fields line text-thunk)
    (sealed #t))

  ;; The line of the first entry of each section.
  (define-record-type starts
    (fields decls extids extdecls dictsels binds rules specs fexports fwrappers)
    (sealed #t))

  ;; What check-alts! knows of the alts so far (Note [Alternatives]).
  ;; prev-tag and prev-lit: the key of the last data acon or alit, or
  ;; none; prims: the names of the prim acons; acon-done?: the case
  ;; binder was reported for an acon; rep-done?: its rep was reported
  ;; (R3, A7, or R1 once per case); r1-once?: R1 is once per case, as
  ;; R3 did not check the binder.
  (define-record-type alt-state
    (fields (mutable prev-tag)
            (mutable prev-lit)
            (mutable prims)
            (mutable acon-done?)
            (mutable rep-done?)
            r1-once?)
    (sealed #t))

  ;; The state of one lint run. file: the path in the diags; unit and
  ;; module: the header's; specs: spec NAME to its line; on-name: called
  ;; on every NAME the walk meets (a test hook, else a no-op); diags:
  ;; newest first; count: how many; scope and live: the l binders in
  ;; scope and how many (Note [Local scope]); labels: the set of the
  ;; isfunction label strings met so far; marks: dictsel NAME to its
  ;; line; slots: dictsel CLASS to a table of N (field index) to its
  ;; line (S7e).
  (define-record-type ctx
    (fields file unit module values tycons cons specs on-name (mutable diags)
            (mutable count) (mutable scope) (mutable live) labels marks slots)
    (sealed #t))

  ;; A hash of a name. Only e names go in the tables: an l name just
  ;; misses.
  (define (name-hash n)
    (match n
      [(core:e _ module occ) (bitwise-xor (string-hash occ) (string-hash module))]
      [(core:l occ _) (string-hash occ)]))

  (define (name=? a b)
    (match a
      [(core:e unit module occ)
       (match b
         [(core:e unit2 module2 occ2)
          (and (string=? occ occ2) (string=? module module2) (string=? unit unit2))]
         [(core:l _ _) #f])]
      [(core:l occ serial)
       (match b
         [(core:e _ _ _) #f]
         [(core:l occ2 serial2) (and (string=? occ occ2) (= serial serial2))])]))

  (define (make-name-table) (make-hashtable name-hash name=?))

  ;; Is name of this module (its UNIT and MODULE the header's)?
  (define (own-name? ctx name)
    (match name
      [(core:e unit module _)
       (and (string=? unit (ctx-unit ctx)) (string=? module (ctx-module ctx)))]
      [(core:l _ _) #f]))

  ;; Reports name unless it is of this module (D161).
  (define (check-own-name! ctx place rpath name)
    (unless (own-name? ctx name)
      (report! ctx place rpath
               (format "~a is not a name of this module" (name-text name)))))

  ;;; Linting

  ;; Is the header's EXTERNALS #t? Lint needs it (X1): the caller checks.
  (define (vcore-externals? v)
    (core:header-externals (cf:vcore-header v)))

  ;; The diags of v, a core_file:vcore read from path: sorted by line,
  ;; then column, at most max-diags. v must have its externals.
  (define (lint-vcore path v)
    (unless (vcore-externals? v)
      (error 'lint-vcore "no externals section" path))
    (let ([ctx (new-ctx path v (lambda (place rpath name) (void)))]
          [st (section-starts v)])
      (declare-all! ctx v st)
      (walk-all ctx v st)
      (list-sort diag<? (reverse (ctx-diags ctx)))))

  ;; A fresh ctx for v, read from path.
  (define (new-ctx path v on-name)
    (let ([header (cf:vcore-header v)])
      (make-ctx path (core:header-unit header) (core:header-module header)
                (make-name-table) (make-name-table) (make-name-table) (make-name-table)
                on-name '() 0 (make-vector 256 none) 0
                (make-hashtable string-hash string=?) (make-name-table)
                (make-name-table))))

  ;; Is diag a before b, by line then column?
  (define (diag<? a b)
    (let ([la (diag:diag-loc a)]
          [lb (diag:diag-loc b)])
      (or (< (diag:loc-line la) (diag:loc-line lb))
          (and (= (diag:loc-line la) (diag:loc-line lb))
               (< (diag:loc-col la) (diag:loc-col lb))))))

  ;; Adds a diag at the datum of rpath in place's entry, unless there
  ;; are max-diags already.
  (define (report! ctx place rpath message)
    (when (< (ctx-count ctx) max-diags)
      (let* ([col (path-column ((place-text-thunk place)) (reverse rpath))]
             [d (diag-at (ctx-file ctx) (place-line place) col message)])
        (ctx-diags-set! ctx (cons d (ctx-diags ctx)))
        (ctx-count-set! ctx (+ (ctx-count ctx) 1)))))

  ;; name as it is printed, for messages.
  (define (name-text name)
    (call-with-string-output-port (lambda (out) (print-name out name))))

  ;; A string as it is printed, quotes included.
  (define (string-atom-text s)
    (call-with-string-output-port (lambda (out) (put-string-atom! out s))))

  (define (rep-text rep)
    (call-with-string-output-port (lambda (out) (print-rep out rep))))

  ;;; Places

  ;; The first line of each section of v. Line 1 is the format line,
  ;; line 2 the header, then the sections one entry per line, in the
  ;; order of §6.1 Files (print-file in (vhc core print) prints them).
  (define (section-starts v)
    (match v
      [(cf:vcore _ decls extids extdecls dictsels binds rules specs fexports _)
       (let* ([d 3]
              [i (+ d (length decls))]
              [x (+ i (length extids))]
              [m (+ x (length extdecls))]
              [b (+ m (length dictsels))]
              [r (+ b (length binds))]
              [s (+ r (length rules))]
              [fe (+ s (length specs))]
              [fw (+ fe (length fexports))])
         (make-starts d i x m b r s fe fw))]))

  ;; The line of v's first binds entry. Entry k of the binds is on
  ;; line (+ (binds-first-line v) k).
  (define (binds-first-line v)
    (starts-binds (section-starts v)))

  ;; Calls (f place x) on each x of xs in order, the first on line
  ;; first. print-x prints an x. Gives the line after the last.
  (define (for-each-entry print-x first xs f)
    (fold-left (lambda (line x)
                 (f (make-place line (lambda () (entry-text print-x x))) x)
                 (+ line 1))
               first
               xs))

  ;; The text of x, printed with print-x.
  (define (entry-text print-x x)
    (call-with-string-output-port (lambda (out) (print-x out x))))

  ;; Calls (f place) on the place of each entry of v, in file order.
  ;; A test hook: it checks the lines that both passes use.
  (define (for-each-place f v)
    (let ([st (section-starts v)])
      (match v
        [(cf:vcore _ decls extids extdecls dictsels binds rules specs fexports
                   fwrappers)
         (places f print-decl (starts-decls st) decls)
         (places f print-extid (starts-extids st) extids)
         (places f print-extdecl (starts-extdecls st) extdecls)
         (places f print-dictsel (starts-dictsels st) dictsels)
         (places f print-bind (starts-binds st) binds)
         (places f print-rule (starts-rules st) rules)
         (places f print-spec (starts-specs st) specs)
         (places f print-fexport (starts-fexports st) fexports)
         (places f print-fwrapper (starts-fwrappers st) fwrappers)
         (void)])))

  ;; Calls (f place) on the place of each x of xs.
  (define (places f print-x first xs)
    (for-each-entry print-x first xs (lambda (place x) (f place))))

  ;;; Pass 1: names

  ;; See Note [Two passes].
  (define (declare-all! ctx v st)
    (match v
      [(cf:vcore _ decls extids extdecls _ binds _ specs _ _)
       (for-each-entry print-decl (starts-decls st) decls
                       (lambda (place d) (declare-own-decl! ctx place d)))
       (for-each-entry print-extdecl (starts-extdecls st) extdecls
                       (lambda (place x) (declare-extdecl! ctx place x)))
       (for-each-entry print-extid (starts-extids st) extids
                       (lambda (place x) (declare-extid! ctx place x)))
       (for-each-entry print-bind (starts-binds st) binds
                       (lambda (place b) (declare-bind! ctx place b)))
       (for-each-entry print-spec (starts-specs st) specs
                       (lambda (place s) (declare-spec! ctx place s)))
       (void)]))

  ;; The line where name is first a value name (values or specs), or
  ;; none.
  (define (value-name-line ctx name)
    (cond
      [(hashtable-lookup (ctx-values ctx) name) => (lambda (x) (some (value-line x)))]
      [else (hashtable-lookup (ctx-specs ctx) name)]))

  ;; Adds name to the values, or reports it bound twice.
  (define (declare-value! ctx place rpath name x)
    (cond
      [(value-name-line ctx name)
       => (lambda (line)
            (report! ctx place rpath (twice-text name "is bound twice" line)))]
      [else (hashtable-set! (ctx-values ctx) name x)]))

  ;; Adds a spec NAME, or reports it bound twice.
  (define (declare-spec-name! ctx place rpath name)
    (cond
      [(value-name-line ctx name)
       => (lambda (line)
            (report! ctx place rpath (twice-text name "is bound twice" line)))]
      [else (hashtable-set! (ctx-specs ctx) name (place-line place))]))

  ;; Adds a type-level name, or reports it declared twice.
  (define (declare-tycon! ctx place rpath name decl)
    (cond
      [(hashtable-lookup (ctx-tycons ctx) name)
       => (lambda (x)
            (let ([text (twice-text name "is declared twice" (tycon-line x))])
              (report! ctx place rpath (string-append "type constructor " text))))]
      [else
       (hashtable-set! (ctx-tycons ctx) name (make-tycon decl (place-line place)))]))

  ;; Adds a constructor name, or reports it declared twice.
  (define (declare-ctor! ctx place rpath con decl)
    (let ([name (core:con-name con)])
      (cond
        [(hashtable-lookup (ctx-cons ctx) name)
         => (lambda (x)
              (let ([text (twice-text name "is declared twice" (ctor-line x))])
                (report! ctx place rpath (string-append "constructor " text))))]
        [else
         (hashtable-set! (ctx-cons ctx) name (make-ctor con decl (place-line place)))])))

  ;; "NAME what (first on line L)".
  (define (twice-text name what line)
    (format "~a ~a (first on line ~a)" (name-text name) what line))

  ;; A decl entry of the module: its names are its own, and its data
  ;; and class workers are values.
  (define (declare-own-decl! ctx place decl)
    (declare-decl! ctx place '() decl #t))

  ;; The DECL of an extdecl, at (1).
  (define (declare-ext-decl! ctx place decl)
    (declare-decl! ctx place '(1) decl #f))

  ;; A decl at rpath. own? is #t for an entry of the module. Called
  ;; only through the two wrappers above.
  (define (declare-decl! ctx place rpath decl own?)
    (define (own! rname name)
      (when own? (check-own-name! ctx place rname name)))
    (define (con! con rcon)
      (own! (cons 1 rcon) (core:con-name con))
      (own! (cons 7 rcon) (core:con-worker con))
      (declare-ctor! ctx place (cons 1 rcon) con decl))
    (define (worker! con rcon name tcbs kind)
      (when own?
        (declare-value! ctx place (cons 7 rcon) (core:con-worker con)
                        (make-value (worker-type name tcbs con) (worker-rep kind con)
                                    core:worker (place-line place)))))
    (own! (cons 1 rpath) (decl-name decl))
    (declare-tycon! ctx place (cons 1 rpath) (decl-name decl) decl)
    (match decl
      [(core:data name tcbs kind datacons)
       (fold-left (lambda (i con)
                    (let ([rcon (cons i (cons 4 rpath))])
                      (con! con rcon)
                      (worker! con rcon name tcbs kind)
                      (+ i 1)))
                  0
                  datacons)
       (void)]
      [(core:newtype _ _ _ con _) (con! con (cons 4 rpath))]
      [(core:class name tcbs kind _ con _)
       (con! con (cons 5 rpath))
       (worker! con (cons 5 rpath) name tcbs kind)]
      [(core:family _ _ _) (void)]
      [(core:prim _ _ _) (void)]
      [(core:abstract _ _ _) (void)]
      [(core:axiom _ _ _ _) (void)]))

  (define (decl-name decl)
    (match decl
      [(core:data name _ _ _) name]
      [(core:newtype name _ _ _ _) name]
      [(core:class name _ _ _ _ _) name]
      [(core:family name _ _) name]
      [(core:prim name _ _) name]
      [(core:abstract name _ _) name]
      [(core:axiom name _ _ _) name]))

  ;; The CONs of a decl.
  (define (decl-cons decl)
    (match decl
      [(core:data _ _ _ datacons) datacons]
      [(core:newtype _ _ _ con _) (list con)]
      [(core:class _ _ _ _ con _) (list con)]
      [(core:family _ _ _) '()]
      [(core:prim _ _ _) '()]
      [(core:abstract _ _ _) '()]
      [(core:axiom _ _ _ _) '()]))

  ;; An extdecl: its DECL is at (1). One of this module is an error;
  ;; it and its CONs still go in the tables (with no check for a
  ;; twin), so one mistake gives one diag.
  (define (declare-extdecl! ctx place x)
    (let ([decl (core:extdecl-decl x)])
      (cond
        [(own-name? ctx (decl-name decl))
         (report! ctx place '(1 1)
                  (format "extdecl ~a of this module" (name-text (decl-name decl))))
         (unless (hashtable-contains? (ctx-tycons ctx) (decl-name decl))
           (hashtable-set! (ctx-tycons ctx) (decl-name decl)
                           (make-tycon decl (place-line place))))
         (for-each (lambda (con)
                     (unless (hashtable-contains? (ctx-cons ctx) (core:con-name con))
                       (hashtable-set! (ctx-cons ctx) (core:con-name con)
                                       (make-ctor con decl (place-line place)))))
                   (decl-cons decl))]
        [else (declare-ext-decl! ctx place decl)])))

  ;; An extid: a value. One of this module must be an unboxed worker
  ;; (D165, D167); a wrong one goes in the table like an own extdecl.
  (define (declare-extid! ctx place x)
    (match x
      [(core:extid name type rep kind)
       (let ([val (make-value type (some rep) kind (place-line place))])
         (cond
           [(and (own-name? ctx name) (not (unboxed-worker? ctx type kind)))
            (report! ctx place '(1)
                     (format "extid ~a of this module is not an unboxed worker"
                             (name-text name)))
            (unless (hashtable-contains? (ctx-values ctx) name)
              (hashtable-set! (ctx-values ctx) name val))]
           [else (declare-value! ctx place '(1) name val)]))]))

  ;; Is an extid of this type and kind an unboxed worker: a worker
  ;; whose type's result is a tcon of a prim?
  (define (unboxed-worker? ctx type kind)
    (and (core:worker? kind)
         (cond
           [(result-tycon type)
            => (lambda (name)
                 (cond
                   [(hashtable-lookup (ctx-tycons ctx) name)
                    => (lambda (x)
                         (match (tycon-decl x)
                           [(core:data _ _ _ _) #f]
                           [(core:newtype _ _ _ _ _) #f]
                           [(core:class _ _ _ _ _ _) #f]
                           [(core:family _ _ _) #f]
                           [(core:prim _ _ _) #t]
                           [(core:abstract _ _ _) #f]
                           [(core:axiom _ _ _ _) #f]))]
                   [else #f]))]
           [else #f])))

  ;; The tycon of the result of type, after its foralls and arrows, if
  ;; it is a tcon.
  (define (result-tycon type)
    (match type
      [(core:forall _ _ body) (result-tycon body)]
      [(core:arrow _ _ _ res) (result-tycon res)]
      [(core:tcon con _) (some con)]
      [else none]))

  ;; A nonrec or rec entry: its binders are values. The reader makes
  ;; them ids (D171).
  (define (declare-bind! ctx place b)
    (match b
      [(core:nonrec bndr _) (declare-bndr! ctx place '(1 1) bndr)]
      [(core:rec defs)
       (fold-left (lambda (j def)
                    (declare-bndr! ctx place (list 1 1 (+ j 1)) (core:def-bndr def))
                    (+ j 1))
                  0
                  defs)
       (void)]))

  ;; A top-level binder whose NAME is at rname. It is of this module,
  ;; or GHC's :Main.main (D161).
  (define (declare-bndr! ctx place rname bndr)
    (match bndr
      [(core:id name type rep _)
       (unless (main-main? name)
         (check-own-name! ctx place rname name))
       (declare-value! ctx place rname name
                       (make-value type (some rep) core:vanilla (place-line place)))]
      [(core:tybndr _ _) (not-an-id)]
      [(core:cobndr _ _) (not-an-id)]))

  ;; The reader makes every top-level binder an id.
  (define (not-an-id)
    (error 'declare-bndr! "a top-level binder that is not an id"))

  ;; Is name (e "main" ":Main" "main")?
  (define (main-main? name)
    (match name
      [(core:e unit module occ)
       (and (string=? occ "main") (string=? module ":Main") (string=? unit "main"))]
      [(core:l _ _) #f]))

  ;; A spec: its NAME, at (5), is a value name of this module.
  (define (declare-spec! ctx place s)
    (check-own-name! ctx place '(5) (core:spec-name s))
    (declare-spec-name! ctx place '(5) (core:spec-name s)))

  ;;; Workers

  ;; The type of an own data or class CON's worker (§6.1): forall the
  ;; TCB binders, forall the existentials, an arrow per REPARG, to
  ;; (tcon NAME (tv U) …). VIS, flags and multiplicities are not given
  ;; there: specified, tt and many.
  (define (worker-type name tcbs con)
    (match con
      [(core:con _ _ ex _ _ _ _ repargs _)
       (let* ([tvs (map (lambda (tcb) (core:make-tv (bndr-name (core:tcb-bndr tcb))))
                        tcbs)]
              [body (fold-right (lambda (r acc)
                                  (core:make-arrow core:tt core:many (core:reparg-type r)
                                                   acc))
                                (core:make-tcon name tvs)
                                repargs)]
              [inner (fold-right (lambda (b acc) (core:make-forall b core:specified acc))
                                 body
                                 ex)])
         (fold-right (lambda (tcb acc)
                       (core:make-forall (core:tcb-bndr tcb) core:specified acc))
                     inner
                     tcbs))]))

  (define (bndr-name b)
    (match b
      [(core:id name _ _ _) name]
      [(core:tybndr name _) name]
      [(core:cobndr name _) name]))

  ;; The rep of an own data or class CON's worker, or none when unknown
  ;; (D171, gap 10): lifted if the CON has a REPARG; else from the
  ;; decl's KIND, TYPE or CONSTRAINT of BoxedRep Lifted or Unlifted.
  (define (worker-rep kind con)
    (cond
      [(pair? (core:con-repargs con)) (some core:lifted)]
      [else (kind-rep kind)]))

  (define (kind-rep kind)
    (match kind
      [(core:tcon k (cons (core:tprom b (cons (core:tprom l ()) ())) ()))
       (cond
         [(not (and (or (prim-name? k "TYPE") (prim-name? k "CONSTRAINT"))
                    (types-name? b "BoxedRep")))
          none]
         [(types-name? l "Lifted") (some core:lifted)]
         [(types-name? l "Unlifted") (some core:unlifted)]
         [else none])]
      [else none]))

  ;; Is name (e "ghc-internal" MODULE occ)?
  (define (ghc-name? name module occ)
    (match name
      [(core:e u m o)
       (and (string=? o occ) (string=? m module) (string=? u "ghc-internal"))]
      [(core:l _ _) #f]))

  (define (prim-name? name occ) (ghc-name? name "GHC.Internal.Prim" occ))

  (define (types-name? name occ) (ghc-name? name "GHC.Internal.Types" occ))

  ;;; Scope

  ;; See Note [Local scope].

  ;; Puts b in scope. An e binder is global: nothing to do.
  (define (bind! ctx b)
    (match (bndr-name b)
      [(core:l _ serial)
       (ensure-room! ctx serial)
       (vector-set! (ctx-scope ctx) serial (some b))
       (ctx-live-set! ctx (+ (ctx-live ctx) 1))]
      [(core:e _ _ _) (void)]))

  ;; Takes b out of scope.
  (define (unbind! ctx b)
    (match (bndr-name b)
      [(core:l _ serial)
       (vector-set! (ctx-scope ctx) serial none)
       (ctx-live-set! ctx (- (ctx-live ctx) 1))]
      [(core:e _ _ _) (void)]))

  (define (unbind-all! ctx bs)
    (for-each (lambda (b) (unbind! ctx b)) bs))

  (define (unbind-tcbs! ctx tcbs)
    (for-each (lambda (tcb) (unbind! ctx (core:tcb-bndr tcb))) tcbs))

  ;; Grows the scope vector so that slot serial fits.
  (define (ensure-room! ctx serial)
    (let* ([v (ctx-scope ctx)]
           [len (vector-length v)])
      (when (>= serial len)
        (let ([w (make-vector (max (* 2 len) (+ serial 1)) none)])
          (let loop ([i 0])
            (when (< i len)
              (vector-set! w i (vector-ref v i))
              (loop (+ i 1))))
          (ctx-scope-set! ctx w)))))

  ;; The binder in scope that the l name refers to: the one in its
  ;; slot, with the same OCC. None for an e name. References are not
  ;; checked by the reader, so the serial can be anything.
  (define (local-binder ctx name)
    (match name
      [(core:l occ serial)
       (let ([v (ctx-scope ctx)])
         (cond
           [(and (<= 0 serial) (< serial (vector-length v)))
            (let ([b (vector-ref v serial)])
              (cond
                [(and b (occ=? occ (bndr-name b))) (some b)]
                [else none]))]
           [else none]))]
      [(core:e _ _ _) none]))

  ;; Is name an l name with this OCC?
  (define (occ=? occ name)
    (match name
      [(core:l occ2 _) (string=? occ occ2)]
      [(core:e _ _ _) #f]))

  ;;; Scope checks (S1 to S7)

  ;; S1: a var of an id in scope, or of a value: a top-level binder, an
  ;; extid or an own data or class worker. spec NAMEs are in their own
  ;; table, and newtype workers in none.
  (define (check-var! ctx place rpath name)
    (unless (match name
              [(core:l _ _)
               (let ([b (local-binder ctx name)])
                 (and b (id-bndr? b)))]
              [(core:e _ _ _) (hashtable-contains? (ctx-values ctx) name)])
      (report! ctx place rpath (format "unbound variable ~a" (name-text name)))))

  ;; S2: a tv of a tybndr in scope.
  (define (check-tv! ctx place rpath name)
    (unless (let ([b (local-binder ctx name)])
              (and b (ty-bndr? b)))
      (report! ctx place rpath (format "unbound type variable ~a" (name-text name)))))

  (define (id-bndr? b)
    (match b
      [(core:id _ _ _ _) #t]
      [(core:tybndr _ _) #f]
      [(core:cobndr _ _) #f]))

  (define (ty-bndr? b)
    (match b
      [(core:id _ _ _ _) #f]
      [(core:tybndr _ _) #t]
      [(core:cobndr _ _) #f]))

  ;; S3: a tcon names a decl or extdecl that is not an axiom.
  (define (check-tcon! ctx place rpath name)
    (cond
      [(hashtable-lookup (ctx-tycons ctx) name)
       => (lambda (x)
            (when (axiom-decl? (tycon-decl x))
              (report! ctx place rpath
                       (format "~a is an axiom, not a type constructor"
                               (name-text name)))))]
      [else (no-tycon! ctx place rpath name)]))

  (define (no-tycon! ctx place rpath name)
    (report! ctx place rpath
             (format "no declaration for type constructor ~a" (name-text name))))

  ;; S3: a tprom or dfun NAME names a CON.
  (define (check-con! ctx place rpath name)
    (unless (hashtable-contains? (ctx-cons ctx) name)
      (report! ctx place rpath
               (format "no declaration for constructor ~a" (name-text name)))))

  ;; S3: an acon names a CON, or an unboxed worker extid (D165).
  (define (check-acon! ctx place rpath name)
    (unless (cond
              [(hashtable-lookup (ctx-values ctx) name)
               => (lambda (x) (unboxed-worker? ctx (value-type x) (value-kind x)))]
              [else #f])
      (check-con! ctx place rpath name)))

  ;; S3: a newtype's AXIOM names an axiom.
  (define (check-axiom-ref! ctx place rpath name)
    (unless (cond
              [(hashtable-lookup (ctx-tycons ctx) name)
               => (lambda (x) (axiom-decl? (tycon-decl x)))]
              [else #f])
      (report! ctx place rpath (format "~a is not an axiom" (name-text name)))))

  ;; S3: an axiom's tycon names a family or a newtype.
  (define (check-axiom-tycon! ctx place rpath name)
    (cond
      [(hashtable-lookup (ctx-tycons ctx) name)
       => (lambda (x)
            (unless (match (tycon-decl x)
                      [(core:data _ _ _ _) #f]
                      [(core:newtype _ _ _ _ _) #t]
                      [(core:class _ _ _ _ _ _) #f]
                      [(core:family _ _ _) #t]
                      [(core:prim _ _ _) #f]
                      [(core:abstract _ _ _) #f]
                      [(core:axiom _ _ _ _) #f])
              (report! ctx place rpath
                       (format "axiom of ~a, which is not a family or a newtype"
                               (name-text name)))))]
      [else (no-tycon! ctx place rpath name)]))

  (define (axiom-decl? decl)
    (match decl
      [(core:data _ _ _ _) #f]
      [(core:newtype _ _ _ _ _) #f]
      [(core:class _ _ _ _ _ _) #f]
      [(core:family _ _ _) #f]
      [(core:prim _ _ _) #f]
      [(core:abstract _ _ _) #f]
      [(core:axiom _ _ _ _) #t]))

  ;; S5: a worker extid names a CON, or is an unboxed worker. One
  ;; mistake, one diag, so it is skipped when another rule reports the
  ;; extid already: an own extid that is not an unboxed worker (U1),
  ;; or a result tcon with no declaration or of an axiom (S3).
  (define (check-worker-extid! ctx place rpath name type kind)
    (when (and (core:worker? kind)
               (not (own-name? ctx name))
               (not (hashtable-contains? (ctx-cons ctx) name))
               (not (unboxed-worker? ctx type kind))
               (not (bad-result? ctx type)))
      (report! ctx place rpath
               (format "worker extid ~a has no constructor" (name-text name)))))

  ;; Is the result of type a tcon that S3 reports: one with no
  ;; declaration, or an axiom?
  (define (bad-result? ctx type)
    (cond
      [(result-tycon type)
       => (lambda (name)
            (cond
              [(hashtable-lookup (ctx-tycons ctx) name)
               => (lambda (x) (axiom-decl? (tycon-decl x)))]
              [else #t]))]
      [else #f]))

  ;; S6: an fexport NAME is a top-level binder of the module. Those are
  ;; the own vanilla values: extids are other modules' (or workers),
  ;; and own data and class workers are workers.
  (define (check-fexport! ctx place rpath name)
    (unless (and (own-name? ctx name)
                 (cond
                   [(hashtable-lookup (ctx-values ctx) name)
                    => (lambda (x) (core:vanilla? (value-kind x)))]
                   [else #f]))
      (report! ctx place rpath
               (format "fexport ~a is not a top-level binder" (name-text name)))))

  ;; S7: a dictsel mark at rpath. a: NAME is a top-level binder of the
  ;; module (as S6). b: CLASS is a class decl of the module. c: N
  ;; (field index) is below its CON's field count. d: NAME's TYPE,
  ;; after its foralls, is a ct or cc arrow from (tcon CLASS …):
  ;; mkDictSelId's sel_ty. d checks the class only, not that the
  ;; result is field N's type: hand-written Core can get that wrong,
  ;; the plugin can't (it makes both from one list). e: one mark per
  ;; NAME and one per (CLASS, N). c is skipped when b failed, d when
  ;; a or b failed, and the (CLASS, N) check when NAME is marked
  ;; twice: one mistake, one diag.
  (define (check-dictsel! ctx place rpath name cls index)
    (let ([rname (cons 1 rpath)]
          [rcls (cons 2 rpath)]
          [rindex (cons 3 rpath)]
          [value (dictsel-value ctx name)]
          [con (dictsel-con ctx cls)])
      (unless value
        (report! ctx place rname
                 (format "dictsel ~a is not a top-level binder" (name-text name))))
      (cond
        [con
         => (lambda (c)
              (let ([k (length (core:con-fields c))])
                (unless (< index k)
                  (report! ctx place rindex
                           (format "dictsel index ~a is out of range for ~a (~a fields)"
                                   index (name-text cls) k))))
              (when value
                (unless (selector-type? (value-type value) cls)
                  (report! ctx place rname
                           (format "dictsel ~a does not have a selector type of ~a"
                                   (name-text name) (name-text cls))))))]
        [else
         (report! ctx place rcls
                  (format "dictsel class ~a is not a class of this module"
                          (name-text cls)))])
      (cond
        [(hashtable-lookup (ctx-marks ctx) name)
         => (lambda (line)
              (report! ctx place rname
                       (string-append "dictsel "
                                      (twice-text name "is marked twice" line))))]
        [else
         (hashtable-set! (ctx-marks ctx) name (place-line place))
         (check-dictsel-slot! ctx place rindex cls index)])))

  ;; S7e: one mark per (CLASS, N).
  (define (check-dictsel-slot! ctx place rpath cls index)
    (let ([seen (or (hashtable-lookup (ctx-slots ctx) cls)
                    (let ([h (make-eqv-hashtable)])
                      (hashtable-set! (ctx-slots ctx) cls h)
                      h))])
      (cond
        [(hashtable-lookup seen index)
         => (lambda (line)
              (report! ctx place rpath
                       (format "dictsel index ~a of ~a is marked twice (first on line ~a)"
                               index (name-text cls) line)))]
        [else (hashtable-set! seen index (place-line place))])))

  ;; S7a: the value of an own vanilla binder name, or none.
  (define (dictsel-value ctx name)
    (cond
      [(and (own-name? ctx name) (hashtable-lookup (ctx-values ctx) name))
       => (lambda (x) (if (core:vanilla? (value-kind x)) (some x) none))]
      [else none]))

  ;; S7b: the CON of the own class decl cls, or none.
  (define (dictsel-con ctx cls)
    (cond
      [(and (own-name? ctx cls) (hashtable-lookup (ctx-tycons ctx) cls))
       => (lambda (x) (class-con (tycon-decl x)))]
      [else none]))

  ;; The CON of a class decl, or none.
  (define (class-con decl)
    (match decl
      [(core:data _ _ _ _) none]
      [(core:newtype _ _ _ _ _) none]
      [(core:class _ _ _ _ con _) (some con)]
      [(core:family _ _ _) none]
      [(core:prim _ _ _) none]
      [(core:abstract _ _ _) none]
      [(core:axiom _ _ _ _) none]))

  ;; Is type, after its leading foralls, a ct or cc arrow from
  ;; (tcon cls …)? (S7d)
  (define (selector-type? type cls)
    (match type
      [(core:forall _ _ body) (selector-type? body cls)]
      [(core:arrow flag _ arg _)
       (and (match flag
              [(core:tt) #f]
              [(core:tc) #f]
              [(core:ct) #t]
              [(core:cc) #t])
            (match arg
              [(core:tcon name _) (name=? name cls)]
              [else #f]))]
      [else #f]))

  ;; S6: remembers the label of a (lit (label S isfunction)).
  (define (add-label! ctx s)
    (hashtable-set! (ctx-labels ctx) s #t))

  ;; S6: an fwrapper's STRING is an isfunction label of some entry.
  ;; fwrappers are the last entries, so all the labels are in.
  (define (check-fwrapper! ctx place rpath s)
    (unless (hashtable-contains? (ctx-labels ctx) s)
      (report! ctx place rpath
               (format "fwrapper label ~a is not a label in any binding"
                       (string-atom-text s)))))

  ;;; Arity and positions (A1 to A3)

  ;; See Note [Arity and positions].

  ;; A1, A2: the args of (app fn args) at rpath.
  (define (check-app! ctx place rpath fn args)
    (match fn
      [(core:var name)
       (match name
         [(core:l _ _)
          (let ([b (local-binder ctx name)])
            (when b
              (match b
                [(core:id _ type _ _) (check-args! ctx place rpath 2 fn type args)]
                [(core:tybndr _ _) (void)]
                [(core:cobndr _ _) (void)])))]
         [(core:e _ _ _)
          (let ([x (hashtable-lookup (ctx-values ctx) name)])
            (when x
              (match (value-kind x)
                [(core:vanilla) (check-args! ctx place rpath 2 fn (value-type x) args)]
                [(core:classop) (check-args! ctx place rpath 2 fn (value-type x) args)]
                [(core:worker)
                 (check-counted-args! ctx place (cons 1 rpath) rpath 2 fn (value-type x)
                                      args)]
                [(core:primop)
                 (check-counted-args! ctx place (cons 1 rpath) rpath 2 fn (value-type x)
                                      args)])))])]
      [(core:fcall _ _ _ _ type)
       (check-counted-args! ctx place (cons 1 rpath) rpath 2 fn type args)]
      ;; Heads of no known type (the reader rejects an app head).
      [(core:lit _) (void)]
      [(core:app _ _) (void)]
      [(core:lam _ _) (void)]
      [(core:let _ _) (void)]
      [(core:case _ _ _ _) (void)]
      [(core:cast _ _) (void)]
      [(core:tyarg _) (void)]
      [(core:coarg _) (void)]))

  ;; A2: a dfun's args, at rpath's child 3, as an app of its CON's
  ;; worker. A CON with no declaration is S3's.
  (define (check-dfun-args! ctx place rpath con args)
    (let ([x (hashtable-lookup (ctx-cons ctx) con)])
      (when x
        (let ([d (ctor-decl x)])
          (check-counted-args! ctx place (cons 2 rpath) (cons 3 rpath) 0
                               (core:make-var con)
                               (worker-type (decl-name d) (decl-tcbs d) (ctor-con x))
                               args)))))

  ;; A1 for a head that is not counted. Arg k (from 1) is at child
  ;; (+ first k -1) of rargs. It drops check-positions!'s count: only
  ;; counted heads have too many args.
  (define (check-args! ctx place rargs first head type args)
    (check-positions! ctx place rargs first head type args)
    (void))

  ;; A2, then A1, for a counted head at rhead. Fewer type args than
  ;; foralls are fine when no value arg follows (Note [Arity and
  ;; positions]).
  (define (check-counted-args! ctx place rhead rargs first head type args)
    (let* ([foralls (count-foralls type)]
           [k (type-arg-count foralls args)])
      (cond
        [(or (> k foralls) (and (< k foralls) (< k (length args))))
         (report! ctx place rhead
                  (format "~a gets ~a type arguments, its type has ~a foralls"
                          (head-text head) k foralls))]
        [else
         (let ([left (check-positions! ctx place rargs first head type args)])
           (when (> left 0)
             (report! ctx place rhead
                      (format "~a gets ~a value arguments, its type takes at most ~a"
                              (head-text head) (- (length args) k)
                              (count-arrows (drop-foralls type))))))])))

  ;; A1: goes down type with args, and reports the first arg in a wrong
  ;; place. Gives how many args are left when the type runs out at a
  ;; form that is not a tv, else 0.
  (define (check-positions! ctx place rargs first head type args)
    (define (wrong! k arg wants)
      (report! ctx place (cons (+ first k -1) rargs)
               (format "argument ~a of ~a is ~a, its type wants ~a"
                       k (head-text head) (arg-word arg) wants))
      0)
    (let loop ([type type] [args args] [k 1])
      (match args
        [() 0]
        [(cons arg rest)
         (match type
           [(core:forall b _ body)
            (match b
              [(core:tybndr _ _)
               (if (core:tyarg? arg)
                   (loop body rest (+ k 1))
                   (wrong! k arg "a type argument"))]
              [(core:cobndr _ _)
               (if (core:coarg? arg)
                   (loop body rest (+ k 1))
                   (wrong! k arg "a coercion"))]
              [(core:id _ _ _ _)
               (error 'check-positions! "a forall over an id (the reader rejects it)")])]
           [(core:arrow _ _ _ res)
            (if (core:tyarg? arg) (wrong! k arg "a value") (loop res rest (+ k 1)))]
           [(core:tv _) 0]
           [(core:tapp _ _) (length args)]
           [(core:tcon _ _) (length args)]
           [(core:tprom _ _) (length args)]
           [(core:tnum _) (length args)]
           [(core:tstr _) (length args)]
           [(core:tchar _) (length args)]
           [(core:tcast _ _) (length args)]
           [(core:tco _) (length args)])])))

  ;; "a type argument", "a coercion" or "a value".
  (define (arg-word arg)
    (match arg
      [(core:tyarg _) "a type argument"]
      [(core:coarg _) "a coercion"]
      [else "a value"]))

  ;; An app's head in messages: a var's NAME, or fcall "LABEL" or
  ;; fcall dynamic.
  (define (head-text head)
    (match head
      [(core:var name) (name-text name)]
      [(core:fcall _ _ target _ _)
       (match target
         [(core:static label _) (string-append "fcall " (string-atom-text label))]
         [(core:dynamic) "fcall dynamic"])]
      [else (error 'head-text "not an app head we check" head)]))

  (define (count-foralls type)
    (match type
      [(core:forall _ _ body) (+ 1 (count-foralls body))]
      [else 0]))

  (define (drop-foralls type)
    (match type
      [(core:forall _ _ body) (drop-foralls body)]
      [else type]))

  ;; How many arrows type starts with.
  (define (count-arrows type)
    (match type
      [(core:arrow _ _ _ res) (+ 1 (count-arrows res))]
      [else 0]))

  ;; A2: how many of args, from the first, are type args: a tyarg or a
  ;; coarg at each of the leading foralls, then any tyargs.
  (define (type-arg-count foralls args)
    (let loop ([args args] [i 0])
      (cond
        [(null? args) i]
        [(< i foralls)
         (if (or (core:tyarg? (car args)) (core:coarg? (car args)))
             (loop (cdr args) (+ i 1))
             i)]
        [(core:tyarg? (car args)) (loop (cdr args) (+ i 1))]
        [else i])))

  (define (decl-tcbs decl)
    (match decl
      [(core:data _ tcbs _ _) tcbs]
      [(core:newtype _ tcbs _ _ _) tcbs]
      [(core:class _ tcbs _ _ _ _) tcbs]
      [(core:family _ tcbs _) tcbs]
      [(core:prim _ tcbs _) tcbs]
      [(core:abstract _ tcbs _) tcbs]
      [(core:axiom _ _ _ _) '()]))

  ;;; Alternatives (A4 to A7)

  ;; See Note [Alternatives].

  ;; The alts of the case at rpath, whose binder is bndr. want: the
  ;; scrutinee's rep when R3 checks it, else none. If R3 reported, A7
  ;; and R1 skip the alits.
  (define (check-alts! ctx place rpath bndr want alts)
    (let* ([type (case-bndr-type bndr)]
           [rep (case-bndr-rep bndr)]
           [r3-failed? (and want (not (rep=? rep want)))]
           [st (make-alt-state none none '() #f r3-failed? (not want))]
           [ralts (cons 4 rpath)])
      (fold-left (lambda (j x)
                   (check-alt! ctx place (cons j ralts) st type rep j x)
                   (+ j 1))
                 0
                 alts)
      (when (and (exists alit-alt? alts) (not (exists default-alt? alts)))
        (report! ctx place ralts "literal case with no default"))))

  (define (alit-alt? x)
    (match (core:alt-con x)
      [(core:acon _) #f]
      [(core:alit _) #t]
      [(core:default) #f]))

  (define (default-alt? x)
    (match (core:alt-con x)
      [(core:acon _) #f]
      [(core:alit _) #f]
      [(core:default) #t]))

  ;; Alt j, at rpath. type and rep: the case binder's.
  (define (check-alt! ctx place rpath st type rep j x)
    (match x
      [(core:alt con bndrs _)
       (let ([rcon (cons 1 rpath)]
             [rbndrs (cons 2 rpath)])
         (match con
           [(core:default)
            (cond
              [(> j 0) (report! ctx place rcon "default alternative is not first")]
              [(pair? bndrs)
               (report! ctx place rbndrs "default alternative with binders")]
              [else (void)])]
           [(core:alit lit)
            (when (pair? bndrs)
              (report! ctx place rbndrs "literal alternative with binders"))
            (check-alit! ctx place rcon st rep lit)]
           [(core:acon name) (check-acon-alt! ctx place rpath st type name bndrs)]))]))

  (define (not-after! ctx place rcon)
    (report! ctx place rcon "alternative is not after the one before it"))

  ;; A7, R1 and the order of an alit at rcon. rep: the case binder's.
  ;; Once the binder's rep is reported, A7 and R1 are skipped
  ;; (Note [Alternatives]).
  (define (check-alit! ctx place rcon st rep lit)
    (cond
      [(not (alit-rep? rep))
       (unless (alt-state-rep-done? st)
         (report! ctx place rcon
                  (format "alit on a case binder of rep ~a" (rep-text rep)))
         (alt-state-rep-done?-set! st #t))]
      [(or (alt-state-rep-done? st) (rep=? (literal-rep lit) rep))
       (let ([prev (alt-state-prev-lit st)])
         (when (and prev (not (literal<? prev lit)))
           (not-after! ctx place rcon))
         (alt-state-prev-lit-set! st (some lit)))]
      [else
       (report! ctx place (cons 1 rcon)
                (format "literal of rep ~a, case binder of rep ~a"
                        (rep-text (literal-rep lit)) (rep-text rep)))
       (when (alt-state-r1-once? st)
         (alt-state-rep-done?-set! st #t))]))

  ;; A literal's rep (R1).
  (define (literal-rep lit)
    (match lit
      [(core:num rep _) rep]
      [(core:bignat _) core:unlifted]
      [(core:char _) core:word]
      [(core:string _) core:addr]
      [(core:nulladdr) core:addr]
      [(core:label _ _) core:addr]))

  ;; Can a literal have rep (A7)?
  (define (alit-rep? rep)
    (match rep
      [(core:lifted) #f]
      [(core:unlifted) #f]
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
      [(core:zero) #f]
      [(core:tuple _) #f]
      [(core:sum _) #f]))

  ;;; Reps (R1 to R5)

  ;; See Note [Reps].

  ;; (vhc backend rep) has a copy: vhc/core can't import the backend.
  (define (rep=? a b)
    (match a
      [(core:tuple xs) (match b [(core:tuple ys) (reps=? xs ys)] [else #f])]
      [(core:sum xs) (match b [(core:sum ys) (reps=? xs ys)] [else #f])]
      [else (= (rep-code a) (rep-code b))]))

  (define (reps=? xs ys)
    (cond
      [(null? xs) (null? ys)]
      [(null? ys) #f]
      [else (and (rep=? (car xs) (car ys)) (reps=? (cdr xs) (cdr ys)))]))

  ;; A number per rep constructor, for rep=?.
  (define (rep-code rep)
    (match rep
      [(core:lifted) 0]
      [(core:unlifted) 1]
      [(core:int) 2]
      [(core:int8) 3]
      [(core:int16) 4]
      [(core:int32) 5]
      [(core:int64) 6]
      [(core:word) 7]
      [(core:word8) 8]
      [(core:word16) 9]
      [(core:word32) 10]
      [(core:word64) 11]
      [(core:addr) 12]
      [(core:float) 13]
      [(core:double) 14]
      [(core:zero) 15]
      [(core:tuple _) 16]
      [(core:sum _) 17]))

  ;; Is rep lifted or zero (R4, R5; gap 11)?
  (define (lifted-or-zero? rep)
    (match rep
      [(core:lifted) #t]
      [(core:unlifted) #f]
      [(core:int) #f]
      [(core:int8) #f]
      [(core:int16) #f]
      [(core:int32) #f]
      [(core:int64) #f]
      [(core:word) #f]
      [(core:word8) #f]
      [(core:word16) #f]
      [(core:word32) #f]
      [(core:word64) #f]
      [(core:addr) #f]
      [(core:float) #f]
      [(core:double) #f]
      [(core:zero) #t]
      [(core:tuple _) #f]
      [(core:sum _) #f]))

  ;; The rep of a case binder: an id's REP, zero for a cobndr (D171).
  (define (case-bndr-rep b)
    (match b
      [(core:id _ _ rep _) rep]
      [(core:tybndr _ _) (error 'case-bndr-rep "a tybndr case binder")]
      [(core:cobndr _ _) core:zero]))

  (define (case-bndr-type b)
    (match b
      [(core:id _ type _ _) type]
      [(core:tybndr _ _) (error 'case-bndr-type "a tybndr case binder")]
      [(core:cobndr _ type) type]))

  ;; The rep of a var or lit scrutinee, or none: another form, an
  ;; unbound var (S1's), or an own worker of unknown rep (gap 10).
  (define (scrut-rep ctx scrut)
    (match scrut
      [(core:var name)
       (match name
         [(core:l _ _)
          (cond
            [(local-binder ctx name)
             => (lambda (b)
                  (match b
                    [(core:id _ _ rep _) (some rep)]
                    [(core:tybndr _ _) none]
                    [(core:cobndr _ _) none]))]
            [else none])]
         [(core:e _ _ _)
          (cond
            [(hashtable-lookup (ctx-values ctx) name) => value-rep]
            [else none])])]
      [(core:lit lit) (some (literal-rep lit))]
      [(core:app _ _) none]
      [(core:lam _ _) none]
      [(core:let _ _) none]
      [(core:case _ _ _ _) none]
      [(core:cast _ _) none]
      [(core:tyarg _) none]
      [(core:coarg _) none]
      [(core:fcall _ _ _ _ _) none]))

  ;; R3 for the case at rpath. want: the scrutinee's rep, or none. The
  ;; diag is at the binder's REP; a cobndr has none, so at the binder.
  (define (check-case-rep! ctx place rpath want bndr)
    (when want
      (let ([rep (case-bndr-rep bndr)]
            [rbndr (cons 2 rpath)])
        (unless (rep=? rep want)
          (report! ctx place (if (id-bndr? bndr) (cons 3 rbndr) rbndr)
                   (format "case binder of rep ~a, scrutinee of rep ~a"
                           (rep-text rep) (rep-text want)))))))

  ;; R4: a rec binder, at rbndr, is lifted or zero.
  (define (check-rec-bndr! ctx place rbndr bndr)
    (match bndr
      [(core:id name _ rep _)
       (unless (lifted-or-zero? rep)
         (report! ctx place (cons 3 rbndr)
                  (format "rec binder ~a has rep ~a, wants lifted" (name-text name)
                          (rep-text rep))))]
      [(core:tybndr _ _) (error 'check-rec-bndr! "a rec binder that is not an id")]
      [(core:cobndr _ _) (error 'check-rec-bndr! "a rec binder that is not an id")]))

  ;; R5: a local nonrec binder, at rbndr, that is not lifted or zero is
  ;; not bound to a lam with an id binder.
  (define (check-let-lam! ctx place rbndr bndr rhs)
    (match bndr
      [(core:id name _ rep _)
       (when (and (not (lifted-or-zero? rep))
                  (match rhs
                    [(core:lam bndrs _) (exists id-bndr? bndrs)]
                    [else #f]))
         (report! ctx place (cons 3 rbndr)
                  (format "let binder ~a of rep ~a is bound to a lambda" (name-text name)
                          (rep-text rep))))]
      [(core:tybndr _ _) (error 'check-let-lam! "a let binder that is not an id")]
      [(core:cobndr _ _) (error 'check-let-lam! "a let binder that is not an id")]))

  ;; Is a before b in GHC's cmpLit order?
  (define (literal<? a b)
    (let ([ra (literal-rank a)]
          [rb (literal-rank b)])
      (cond
        [(< ra rb) #t]
        [(> ra rb) #f]
        [else (same-rank<? a b)])))

  ;; The order of GHC's Literal constructors: char, the numbers
  ;; (bignat, then the int and word reps in LitNumType's order),
  ;; string, nulladdr, float, double, label. num-rank shares these
  ;; numbers: a float or double is a num, but ranks after nulladdr.
  (define (literal-rank lit)
    (match lit
      [(core:char _) 0]
      [(core:bignat _) 10]
      [(core:num rep _) (num-rank rep)]
      [(core:string _) 30]
      [(core:nulladdr) 40]
      [(core:label _ _) 80]))

  ;; The reader allows no other REP in a num.
  (define (num-rank rep)
    (match rep
      [(core:int) 11]
      [(core:int8) 12]
      [(core:int16) 13]
      [(core:int32) 14]
      [(core:int64) 15]
      [(core:word) 16]
      [(core:word8) 17]
      [(core:word16) 18]
      [(core:word32) 19]
      [(core:word64) 20]
      [(core:float) 60]
      [(core:double) 70]
      [else (error 'num-rank "a num of this REP" rep)]))

  ;; a before b, two literals of one rank.
  (define (same-rank<? a b)
    (define (other) (error 'same-rank<? "literals of two ranks" a b))
    (match a
      [(core:char x) (match b [(core:char y) (< x y)] [else (other)])]
      [(core:bignat x) (match b [(core:bignat y) (< x y)] [else (other)])]
      [(core:num _ x) (match b [(core:num _ y) (< x y)] [else (other)])]
      [(core:string x) (match b [(core:string y) (bytes<? x y)] [else (other)])]
      [(core:nulladdr) #f]
      [(core:label x _) (match b [(core:label y _) (string<? x y)] [else (other)])]))

  ;; Lexicographic, a prefix first.
  (define (bytes<? a b)
    (let ([n (bytevector-length a)]
          [m (bytevector-length b)])
      (let loop ([i 0])
        (cond
          [(= i n) (< n m)]
          [(= i m) #f]
          [(< (bytevector-u8-ref a i) (bytevector-u8-ref b i)) #t]
          [(> (bytevector-u8-ref a i) (bytevector-u8-ref b i)) #f]
          [else (loop (+ i 1))]))))

  ;; A5, the order and A6 for the acon name of the alt at rpath. type:
  ;; the case binder's. name is looked up as a CON, then as an unboxed
  ;; worker extid. If it is neither, that is S3's mistake.
  (define (check-acon-alt! ctx place rpath st type name bndrs)
    (let* ([rcon (cons 1 rpath)]
           [x (hashtable-lookup (ctx-cons ctx) name)]
           [w (if x none (unboxed-worker-value ctx name))])
      (cond
        [(and (not x) (not w)) (void)]
        [(and x (newtype-decl? (ctor-decl x)))
         (report! ctx place rcon (format "acon ~a of a newtype" (name-text name)))]
        [else
         (match type
           [(core:tcon t _)
            ;; A tcon with no declaration, or of an axiom, is S3's.
            (let ([tc (hashtable-lookup (ctx-tycons ctx) t)])
              (when tc
                (match (tycon-decl tc)
                  [(core:data _ _ _ _)
                   (check-data-acon! ctx place rpath st name t x bndrs)]
                  [(core:class _ _ _ _ _ _)
                   (check-data-acon! ctx place rpath st name t x bndrs)]
                  [(core:prim _ _ _) (check-prim-acon! ctx place rpath st name t w bndrs)]
                  [(core:abstract _ _ _)
                   (bad-binder! ctx place rcon st name
                                (string-append "on the abstract type " (name-text t)))]
                  [(core:newtype _ _ _ _ _) (no-data-type! ctx place rcon st name)]
                  [(core:family _ _ _) (no-data-type! ctx place rcon st name)]
                  [(core:axiom _ _ _ _) (void)])))]
           [(core:tv _) (no-data-type! ctx place rcon st name)]
           [(core:tapp _ _) (no-data-type! ctx place rcon st name)]
           [(core:tprom _ _) (no-data-type! ctx place rcon st name)]
           [(core:arrow _ _ _ _) (no-data-type! ctx place rcon st name)]
           [(core:forall _ _ _) (no-data-type! ctx place rcon st name)]
           [(core:tnum _) (no-data-type! ctx place rcon st name)]
           [(core:tstr _) (no-data-type! ctx place rcon st name)]
           [(core:tchar _) (no-data-type! ctx place rcon st name)]
           [(core:tcast _ _) (no-data-type! ctx place rcon st name)]
           [(core:tco _) (no-data-type! ctx place rcon st name)])])))

  ;; The value of name if it is an unboxed worker extid.
  (define (unboxed-worker-value ctx name)
    (let ([x (hashtable-lookup (ctx-values ctx) name)])
      (cond
        [(and x (unboxed-worker? ctx (value-type x) (value-kind x))) (some x)]
        [else none])))

  (define (newtype-decl? decl)
    (match decl
      [(core:data _ _ _ _) #f]
      [(core:newtype _ _ _ _ _) #t]
      [(core:class _ _ _ _ _ _) #f]
      [(core:family _ _ _) #f]
      [(core:prim _ _ _) #f]
      [(core:abstract _ _ _) #f]
      [(core:axiom _ _ _ _) #f]))

  ;; A5: the case binder can't take an acon. Once per case.
  (define (bad-binder! ctx place rcon st name what)
    (unless (alt-state-acon-done? st)
      (report! ctx place rcon (format "acon ~a ~a" (name-text name) what))
      (alt-state-acon-done?-set! st #t)))

  (define (no-data-type! ctx place rcon st name)
    (bad-binder! ctx place rcon st name "on a case binder whose type is no data type"))

  (define (not-con! ctx place rcon name t)
    (report! ctx place rcon
             (format "acon ~a is not a constructor of ~a" (name-text name)
                     (name-text t))))

  ;; An acon on a data or class tycon t: x must be a CON of t.
  (define (check-data-acon! ctx place rpath st name t x bndrs)
    (cond
      [(and x (name=? (decl-name (ctor-decl x)) t))
       (let ([con (ctor-con x)]
             [prev (alt-state-prev-tag st)])
         (when (and prev (not (< prev (core:con-tag con))))
           (not-after! ctx place (cons 1 rpath)))
         (alt-state-prev-tag-set! st (some (core:con-tag con)))
         (check-con-binders! ctx place (cons 2 rpath) name con bndrs))]
      [else (not-con! ctx place (cons 1 rpath) name t)]))

  ;; An acon on a prim tycon t: w must be an unboxed worker extid whose
  ;; result is t.
  (define (check-prim-acon! ctx place rpath st name t w bndrs)
    (let ([res (and w (result-tycon (value-type w)))])
      (cond
        [(and w res (name=? res t))
         (when (exists (lambda (p) (name=? p name)) (alt-state-prims st))
           (not-after! ctx place (cons 1 rpath)))
         (alt-state-prims-set! st (cons name (alt-state-prims st)))
         (check-prim-binders! ctx place (cons 2 rpath) name
                              (count-arrows (drop-foralls (value-type w))) bndrs)]
        [else (not-con! ctx place (cons 1 rpath) name t)])))

  ;; A6: "acon NAME binds K binders, wants N", at rbndrs.
  (define (binder-count! ctx place rbndrs name got want)
    (report! ctx place rbndrs
             (format "acon ~a binds ~a binders, wants ~a" (name-text name) got want)))

  ;; A6: binder k (from 1) at rbndrs is b, but want is wanted.
  (define (wrong-binder! ctx place rbndrs name k b want)
    (report! ctx place (cons (- k 1) rbndrs)
             (format "binder ~a of acon ~a is ~a, wants ~a" k (name-text name)
                     (bndr-word b) want)))

  (define (bndr-word b)
    (match b
      [(core:id _ _ _ _) "an id"]
      [(core:tybndr _ _) "a tybndr"]
      [(core:cobndr _ _) "a cobndr"]))

  ;; A6 for a data or class CON: its existentials, of the same kinds,
  ;; then a cobndr per REPARG of a ~# or ~R# type, an id per other one.
  ;; If A6 passes, R2 for the REPARG binders.
  (define (check-con-binders! ctx place rbndrs name con bndrs)
    (let ([ex (core:con-ex con)]
          [repargs (core:con-repargs con)])
      (let ([want (+ (length ex) (length repargs))]
            [got (length bndrs)])
        (cond
          [(not (= got want)) (binder-count! ctx place rbndrs name got want)]
          [else
           (let loop ([ex ex] [bndrs bndrs] [k 1])
             (cond
               [(null? ex)
                (when (check-reparg-binders! ctx place rbndrs name repargs bndrs k)
                  (check-reparg-reps! ctx place rbndrs name repargs bndrs k))]
               [(same-bndr-kind? (car ex) (car bndrs))
                (loop (cdr ex) (cdr bndrs) (+ k 1))]
               [else
                (wrong-binder! ctx place rbndrs name k (car bndrs)
                               (bndr-word (car ex)))]))]))))

  ;; The binders for repargs, from binder k on: as many as repargs.
  ;; Gives #f when it reported one.
  (define (check-reparg-binders! ctx place rbndrs name repargs bndrs k)
    (define (next)
      (check-reparg-binders! ctx place rbndrs name (cdr repargs) (cdr bndrs) (+ k 1)))
    (define (wrong! want)
      (wrong-binder! ctx place rbndrs name k (car bndrs) want)
      #f)
    (cond
      [(null? repargs) #t]
      [(equality-type? (core:reparg-type (car repargs)))
       (if (co-bndr? (car bndrs)) (next) (wrong! "a cobndr"))]
      [(id-bndr? (car bndrs)) (next)]
      [else (wrong! "an id")]))

  ;; R2: each id binder, from binder k on, has its REPARG's rep. A
  ;; cobndr has no REP. Each wrong binder is reported, at its REP.
  (define (check-reparg-reps! ctx place rbndrs name repargs bndrs k)
    (unless (null? repargs)
      (match (car bndrs)
        [(core:id _ _ rep _)
         (let ([want (core:reparg-rep (car repargs))])
           (unless (rep=? rep want)
             (report! ctx place (cons 3 (cons (- k 1) rbndrs))
                      (format "binder ~a of acon ~a has rep ~a, its REPARG has rep ~a" k
                              (name-text name) (rep-text rep) (rep-text want)))))]
        [(core:tybndr _ _) (void)]
        [(core:cobndr _ _) (void)])
      (check-reparg-reps! ctx place rbndrs name (cdr repargs) (cdr bndrs) (+ k 1))))

  ;; A6 for a prim acon: want ids (D171).
  (define (check-prim-binders! ctx place rbndrs name want bndrs)
    (let ([got (length bndrs)])
      (cond
        [(not (= got want)) (binder-count! ctx place rbndrs name got want)]
        [else
         (let loop ([bndrs bndrs] [k 1])
           (cond
             [(null? bndrs) (void)]
             [(id-bndr? (car bndrs)) (loop (cdr bndrs) (+ k 1))]
             [else (wrong-binder! ctx place rbndrs name k (car bndrs) "an id")]))])))

  (define (same-bndr-kind? a b)
    (match a
      [(core:id _ _ _ _) (id-bndr? b)]
      [(core:tybndr _ _) (ty-bndr? b)]
      [(core:cobndr _ _) (co-bndr? b)]))

  (define (co-bndr? b)
    (match b
      [(core:id _ _ _ _) #f]
      [(core:tybndr _ _) #f]
      [(core:cobndr _ _) #t]))

  ;; Is type an equality, (tcon ~# …) or (tcon ~R# …)?
  (define (equality-type? type)
    (match type
      [(core:tcon con _) (or (prim-name? con "~#") (prim-name? con "~R#"))]
      [else #f]))

  ;;; Pass 2: the walk

  ;; See Note [Two passes]. Every walk-X takes the ctx, the entry's
  ;; place, the reversed path to x, and x. Lint's checks go in the
  ;; walk-X functions.

  (define (walk-all ctx v st)
    (match v
      [(cf:vcore _ decls extids extdecls dictsels binds rules specs fexports
                 fwrappers)
       (walk-entries ctx print-decl (starts-decls st) decls walk-decl)
       (walk-entries ctx print-extid (starts-extids st) extids walk-extid)
       (walk-entries ctx print-extdecl (starts-extdecls st) extdecls walk-extdecl)
       (walk-entries ctx print-dictsel (starts-dictsels st) dictsels walk-dictsel)
       (walk-entries ctx print-bind (starts-binds st) binds walk-bind)
       (walk-entries ctx print-rule (starts-rules st) rules walk-rule)
       (walk-entries ctx print-spec (starts-specs st) specs walk-spec)
       (walk-entries ctx print-fexport (starts-fexports st) fexports walk-fexport)
       (walk-entries ctx print-fwrapper (starts-fwrappers st) fwrappers walk-fwrapper)
       (void)]))

  ;; Walks each entry of xs with walk-x, until the diags are full.
  ;; Each entry leaves no binder in scope (Note [Local scope]).
  (define (walk-entries ctx print-x first xs walk-x)
    (for-each-entry print-x first xs
                    (lambda (place x)
                      (when (< (ctx-count ctx) max-diags)
                        (walk-x ctx place '() x)
                        (unless (= (ctx-live ctx) 0)
                          (error 'walk-entries "binders left in scope"
                                 (place-line place) (ctx-live ctx)))))))

  ;;; Helpers that take a walker

  ;; Outside the walkers' group, so they stay polymorphic.

  ;; The list (X …) at rpath: item j is child j.
  (define (walk-list walk-x ctx place rpath xs)
    (walk-from walk-x ctx place rpath 0 xs))

  ;; Children k, k+1, … of rpath: a spliced tail from field k, or a
  ;; list's items from 0.
  (define (walk-from walk-x ctx place rpath k xs)
    (fold-left (lambda (j x)
                 (walk-x ctx place (cons j rpath) x)
                 (+ j 1))
               k
               xs)
    (void))

  ;; An opt field at rpath.
  (define (walk-opt walk-x ctx place rpath x)
    (cond
      [x => (lambda (y) (walk-x ctx place rpath y))]
      [else (void)]))

  ;; Every NAME of an entry comes here.
  (define (walk-name ctx place rpath name)
    ((ctx-on-name ctx) place rpath name))

  (define (walk-decl ctx place rpath x)
    (match x
      [(core:data name tcbs kind datacons)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-bound-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)
       (walk-list walk-con ctx place (cons 4 rpath) datacons)
       (unbind-tcbs! ctx tcbs)]
      [(core:newtype name tcbs kind con axiom)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-bound-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)
       (walk-con ctx place (cons 4 rpath) con)
       (walk-name ctx place (cons 5 rpath) axiom)
       (check-axiom-ref! ctx place (cons 5 rpath) axiom)
       (unbind-tcbs! ctx tcbs)]
      [(core:class name tcbs kind _ con _)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-bound-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)
       (walk-con ctx place (cons 5 rpath) con)
       (unbind-tcbs! ctx tcbs)]
      [(core:family name tcbs kind)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-bound-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)
       (unbind-tcbs! ctx tcbs)]
      [(core:prim name tcbs kind)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-bound-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)
       (unbind-tcbs! ctx tcbs)]
      [(core:abstract name tcbs kind)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-bound-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)
       (unbind-tcbs! ctx tcbs)]
      [(core:axiom name _ tycon branches)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-name ctx place (cons 3 rpath) tycon)
       (check-axiom-tycon! ctx place (cons 3 rpath) tycon)
       (walk-list walk-branch ctx place (cons 4 rpath) branches)]))

  ;; A TCB's binder scopes over the later TCBs, the KIND and the CONs.
  (define (walk-bound-tcb ctx place rpath x)
    (match x
      [(core:tcb bndr _)
       (walk-bndr ctx place (cons 1 rpath) bndr)
       (bind! ctx bndr)]))

  ;; A binder bound left to right: its TYPE or KIND and INFO are walked
  ;; first, out of its own scope.
  (define (walk-bound-bndr ctx place rpath x)
    (walk-bndr ctx place rpath x)
    (bind! ctx x))

  (define (walk-con ctx place rpath x)
    (match x
      [(core:con name _ ex theta con-fields res worker repargs wrapper)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-bound-bndr ctx place (cons 3 rpath) ex)
       (walk-list walk-ty ctx place (cons 4 rpath) theta)
       (walk-list walk-field ctx place (cons 5 rpath) con-fields)
       (walk-ty ctx place (cons 6 rpath) res)
       (walk-name ctx place (cons 7 rpath) worker)
       (walk-list walk-reparg ctx place (cons 8 rpath) repargs)
       (walk-opt walk-name ctx place (cons 9 rpath) wrapper)
       (unbind-all! ctx ex)]))

  (define (walk-field ctx place rpath x)
    (match x
      [(core:field mult type _ _ _ _)
       (walk-mult ctx place (cons 1 rpath) mult)
       (walk-ty ctx place (cons 2 rpath) type)]))

  (define (walk-reparg ctx place rpath x)
    (match x
      [(core:reparg type _ _) (walk-ty ctx place (cons 1 rpath) type)]))

  (define (walk-branch ctx place rpath x)
    (match x
      [(core:branch tvs eta-tvs cvs lhs rhs _)
       (walk-list walk-bound-bndr ctx place (cons 1 rpath) tvs)
       (walk-list walk-bound-bndr ctx place (cons 2 rpath) eta-tvs)
       (walk-list walk-bound-bndr ctx place (cons 3 rpath) cvs)
       (walk-list walk-ty ctx place (cons 4 rpath) lhs)
       (walk-ty ctx place (cons 5 rpath) rhs)
       (unbind-all! ctx tvs)
       (unbind-all! ctx eta-tvs)
       (unbind-all! ctx cvs)]))

  (define (walk-extid ctx place rpath x)
    (match x
      [(core:extid name type _ kind)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-ty ctx place (cons 2 rpath) type)
       (check-worker-extid! ctx place (cons 1 rpath) name type kind)]))

  (define (walk-extdecl ctx place rpath x)
    (match x
      [(core:extdecl decl) (walk-decl ctx place (cons 1 rpath) decl)]))

  ;; A top-level nonrec or rec entry. Its binders are e names, in
  ;; scope everywhere through the values table.
  (define (walk-bind ctx place rpath x)
    (match x
      [(core:nonrec bndr rhs)
       (walk-bndr ctx place (cons 1 rpath) bndr)
       (walk-expr ctx place (cons 2 rpath) rhs)]
      [(core:rec defs) (walk-from walk-def ctx place rpath 1 defs)]))

  ;; A def of a rec, top-level or local.
  (define (walk-def ctx place rpath x)
    (match x
      [(core:def bndr rhs)
       (walk-bndr ctx place (cons 1 rpath) bndr)
       (check-rec-bndr! ctx place (cons 1 rpath) bndr)
       (walk-expr ctx place (cons 2 rpath) rhs)]))

  (define (walk-bndr ctx place rpath x)
    (match x
      [(core:id name type _ info)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-ty ctx place (cons 2 rpath) type)
       (walk-opt walk-info ctx place (cons 4 rpath) info)]
      [(core:tybndr name kind)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-ty ctx place (cons 2 rpath) kind)]
      [(core:cobndr name type)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-ty ctx place (cons 2 rpath) type)]))

  (define (walk-info ctx place rpath x)
    (match x
      [(core:info _ unfolding) (walk-unfolding ctx place (cons 2 rpath) unfolding)]))

  (define (walk-unfolding ctx place rpath x)
    (match x
      [(core:nounf) (void)]
      [(core:unfolding _ _ _ expr) (walk-expr ctx place (cons 4 rpath) expr)]
      [(core:dfun bndrs con args)
       (walk-list walk-bound-bndr ctx place (cons 1 rpath) bndrs)
       (walk-name ctx place (cons 2 rpath) con)
       (check-con! ctx place (cons 2 rpath) con)
       (check-dfun-args! ctx place rpath con args)
       (walk-list walk-arg ctx place (cons 3 rpath) args)
       (unbind-all! ctx bndrs)]))

  (define (walk-expr ctx place rpath x)
    (match x
      [(core:var name)
       (walk-name ctx place (cons 1 rpath) name)
       (check-var! ctx place rpath name)]
      [(core:lit lit) (walk-literal ctx place (cons 1 rpath) lit)]
      [(core:app fn args)
       (check-app! ctx place rpath fn args)
       (walk-expr ctx place (cons 1 rpath) fn)
       (walk-from walk-arg ctx place rpath 2 args)]
      [(core:lam bndrs body)
       (walk-list walk-bound-bndr ctx place (cons 1 rpath) bndrs)
       (walk-body ctx place (cons 2 rpath) body)
       (unbind-all! ctx bndrs)]
      [(core:let bind body) (walk-let ctx place rpath bind body)]
      [(core:case scrut bndr type alts)
       (walk-expr ctx place (cons 1 rpath) scrut)
       (let ([want (scrut-rep ctx scrut)])
         (check-case-rep! ctx place rpath want bndr)
         (walk-bndr ctx place (cons 2 rpath) bndr)
         (bind! ctx bndr)
         (walk-ty ctx place (cons 3 rpath) type)
         (check-alts! ctx place rpath bndr want alts))
       (walk-list walk-alt ctx place (cons 4 rpath) alts)
       (unbind! ctx bndr)]
      [(core:cast expr co)
       (walk-expr ctx place (cons 1 rpath) expr)
       (walk-co ctx place (cons 2 rpath) co)]
      [(core:tyarg type)
       (report! ctx place rpath "tyarg outside an argument position")
       (walk-ty ctx place (cons 1 rpath) type)]
      [(core:coarg co)
       (report! ctx place rpath "coarg outside an argument position")
       (walk-co ctx place (cons 1 rpath) co)]
      [(core:fcall _ _ _ _ type) (walk-ty ctx place (cons 5 rpath) type)]))

  ;; A local let at rpath. A nonrec binder scopes over the body only;
  ;; its TYPE and INFO are outside. A rec's binders scope over the whole
  ;; group: TYPEs, INFOs, right-hand sides and the body.
  (define (walk-let ctx place rpath bind body)
    (let ([rbind (cons 1 rpath)])
      (match bind
        [(core:nonrec bndr rhs)
         (walk-bndr ctx place (cons 1 rbind) bndr)
         (check-let-lam! ctx place (cons 1 rbind) bndr rhs)
         (walk-expr ctx place (cons 2 rbind) rhs)
         (bind! ctx bndr)
         (walk-body ctx place (cons 2 rpath) body)
         (unbind! ctx bndr)]
        [(core:rec defs)
         (for-each (lambda (d) (bind! ctx (core:def-bndr d))) defs)
         (walk-from walk-def ctx place rbind 1 defs)
         (walk-body ctx place (cons 2 rpath) body)
         (for-each (lambda (d) (unbind! ctx (core:def-bndr d))) defs)])))

  ;; An argument of an app, rule or dfun: tyarg and coarg are fine
  ;; here (A3), anything else is an expr.
  (define (walk-arg ctx place rpath x)
    (match x
      [(core:tyarg type) (walk-ty ctx place (cons 1 rpath) type)]
      [(core:coarg co) (walk-co ctx place (cons 1 rpath) co)]
      [else (walk-expr ctx place rpath x)]))

  ;; A lam body, a let body or an alt's rhs: a coarg is fine here too
  ;; (A3, D172), anything else is an expr.
  (define (walk-body ctx place rpath x)
    (match x
      [(core:coarg co) (walk-co ctx place (cons 1 rpath) co)]
      [else (walk-expr ctx place rpath x)]))

  (define (walk-alt ctx place rpath x)
    (match x
      [(core:alt con bndrs rhs)
       (walk-altcon ctx place (cons 1 rpath) con)
       (walk-list walk-bound-bndr ctx place (cons 2 rpath) bndrs)
       (walk-body ctx place (cons 3 rpath) rhs)
       (unbind-all! ctx bndrs)]))

  (define (walk-altcon ctx place rpath x)
    (match x
      [(core:acon con)
       (walk-name ctx place (cons 1 rpath) con)
       (check-acon! ctx place rpath con)]
      [(core:alit lit) (walk-literal ctx place (cons 1 rpath) lit)]
      [(core:default) (void)]))

  ;; Literals hold no NAME. An isfunction label is kept for S6.
  (define (walk-literal ctx place rpath x)
    (match x
      [(core:num _ _) (void)]
      [(core:bignat _) (void)]
      [(core:char _) (void)]
      [(core:string _) (void)]
      [(core:nulladdr) (void)]
      [(core:label s (core:isfunction)) (add-label! ctx s)]
      [(core:label _ (core:isdata)) (void)]))

  (define (walk-ty ctx place rpath x)
    (match x
      [(core:tv name)
       (walk-name ctx place (cons 1 rpath) name)
       (check-tv! ctx place rpath name)]
      [(core:tapp fn arg)
       (walk-ty ctx place (cons 1 rpath) fn)
       (walk-ty ctx place (cons 2 rpath) arg)]
      [(core:tcon con args)
       (walk-name ctx place (cons 1 rpath) con)
       (check-tcon! ctx place rpath con)
       (walk-from walk-ty ctx place rpath 2 args)]
      [(core:tprom con args)
       (walk-name ctx place (cons 1 rpath) con)
       (check-con! ctx place rpath con)
       (walk-from walk-ty ctx place rpath 2 args)]
      [(core:arrow _ mult arg res)
       (walk-mult ctx place (cons 2 rpath) mult)
       (walk-ty ctx place (cons 3 rpath) arg)
       (walk-ty ctx place (cons 4 rpath) res)]
      [(core:forall bndr _ body)
       (walk-bndr ctx place (cons 1 rpath) bndr)
       (bind! ctx bndr)
       (walk-ty ctx place (cons 3 rpath) body)
       (unbind! ctx bndr)]
      [(core:tnum _) (void)]
      [(core:tstr _) (void)]
      [(core:tchar _) (void)]
      [(core:tcast type co)
       (walk-ty ctx place (cons 1 rpath) type)
       (walk-co ctx place (cons 2 rpath) co)]
      [(core:tco co) (walk-co ctx place (cons 1 rpath) co)]))

  (define (walk-mult ctx place rpath x)
    (match x
      [(core:many) (void)]
      [(core:one) (void)]
      [(core:mult type) (walk-ty ctx place (cons 1 rpath) type)]))

  (define (walk-co ctx place rpath x)
    (match x
      [(core:co _ left right)
       (walk-ty ctx place (cons 2 rpath) left)
       (walk-ty ctx place (cons 3 rpath) right)]))

  (define (walk-rule ctx place rpath x)
    (match x
      [(core:rule _ _ fn bndrs args rhs _ _)
       (walk-name ctx place (cons 3 rpath) fn)
       (walk-list walk-bound-bndr ctx place (cons 4 rpath) bndrs)
       (walk-list walk-arg ctx place (cons 5 rpath) args)
       (walk-expr ctx place (cons 6 rpath) rhs)
       (unbind-all! ctx bndrs)]))

  (define (walk-spec ctx place rpath x)
    (match x
      [(core:spec fn bndrs call _ name)
       (walk-name ctx place (cons 1 rpath) fn)
       (walk-list walk-bound-bndr ctx place (cons 2 rpath) bndrs)
       (walk-expr ctx place (cons 3 rpath) call)
       (unbind-all! ctx bndrs)
       (walk-name ctx place (cons 5 rpath) name)]))

  (define (walk-fexport ctx place rpath x)
    (match x
      [(core:fexport name type _ _)
       (walk-name ctx place (cons 1 rpath) name)
       (check-fexport! ctx place (cons 1 rpath) name)
       (walk-ty ctx place (cons 2 rpath) type)]))

  (define (walk-dictsel ctx place rpath x)
    (match x
      [(core:dictsel name cls index)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-name ctx place (cons 2 rpath) cls)
       (check-dictsel! ctx place rpath name cls index)]))

  (define (walk-fwrapper ctx place rpath x)
    (match x
      [(core:fwrapper label type _)
       (check-fwrapper! ctx place (cons 1 rpath) label)
       (walk-ty ctx place (cons 2 rpath) type)]))

  ;;; Test hooks

  ;; Lints v and calls (f line path name) on every NAME that pass 2
  ;; meets: the entry's line and the path to the NAME, root first. Pass
  ;; 1 runs too, or the scope checks would fill the diags and stop the
  ;; walk.
  (define (lint-for-each-name f v)
    (let* ([on-name (lambda (place rpath name)
                      (f (place-line place) (reverse rpath) name))]
           [ctx (new-ctx "<test>" v on-name)]
           [st (section-starts v)])
      (declare-all! ctx v st)
      (walk-all ctx v st))))
