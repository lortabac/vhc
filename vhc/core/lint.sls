;;; Core Lint level 1 (spec §6.1, D159, D171): checks that a Core
;;; module with its externals is well formed, and gives its diags.
(library (vhc core lint)
  (export
    ;; Linting
    lint-vcore vcore-externals?
    ;; Test hooks (tests/unit/core-lint.ss only)
    for-each-place place-line place-text-thunk lint-for-each-name worker-type
    worker-rep)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (only (vhc core text) diag-at path-column)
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

  Names: the functions that fill or change the ctx (pass 1's declare-*
  and report!) end in !. The walk-* functions don't: they reach the
  ctx only through report! and the on-name hook.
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
    (fields decls extids extdecls binds rules specs fexports fwrappers)
    (sealed #t))

  ;; The state of one lint run. file: the path in the diags; unit and
  ;; module: the header's; specs: spec NAME to its line; on-name: called
  ;; on every NAME the walk meets (a test hook, else a no-op); diags:
  ;; newest first; count: how many.
  (define-record-type ctx
    (fields file unit module values tycons cons specs on-name (mutable diags)
            (mutable count))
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
                on-name '() 0)))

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

  ;;; Places

  ;; The first line of each section of v. Line 1 is the format line,
  ;; line 2 the header, then the sections one entry per line, in the
  ;; order of §6.1 Files (print-file in (vhc core print) prints them).
  (define (section-starts v)
    (match v
      [(cf:vcore _ decls extids extdecls binds rules specs fexports _)
       (let* ([d 3]
              [i (+ d (length decls))]
              [x (+ i (length extids))]
              [b (+ x (length extdecls))]
              [r (+ b (length binds))]
              [s (+ r (length rules))]
              [fe (+ s (length specs))]
              [fw (+ fe (length fexports))])
         (make-starts d i x b r s fe fw))]))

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
        [(cf:vcore _ decls extids extdecls binds rules specs fexports fwrappers)
         (places f print-decl (starts-decls st) decls)
         (places f print-extid (starts-extids st) extids)
         (places f print-extdecl (starts-extdecls st) extdecls)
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
      [(cf:vcore _ decls extids extdecls binds _ specs _ _)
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

  ;; An extdecl: its DECL is at (1). One of this module is an error;
  ;; it still goes in the tables (with no check for a twin), so one
  ;; mistake gives one diag.
  (define (declare-extdecl! ctx place x)
    (let ([decl (core:extdecl-decl x)])
      (cond
        [(own-name? ctx (decl-name decl))
         (report! ctx place '(1 1)
                  (format "extdecl ~a of this module" (name-text (decl-name decl))))
         (unless (hashtable-contains? (ctx-tycons ctx) (decl-name decl))
           (hashtable-set! (ctx-tycons ctx) (decl-name decl)
                           (make-tycon decl (place-line place))))]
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

  ;;; Pass 2: the walk

  ;; See Note [Two passes]. Every walk-X takes the ctx, the entry's
  ;; place, the reversed path to x, and x. Lint's checks go in the
  ;; walk-X functions.

  (define (walk-all ctx v st)
    (match v
      [(cf:vcore _ decls extids extdecls binds rules specs fexports fwrappers)
       (walk-entries ctx print-decl (starts-decls st) decls walk-decl)
       (walk-entries ctx print-extid (starts-extids st) extids walk-extid)
       (walk-entries ctx print-extdecl (starts-extdecls st) extdecls walk-extdecl)
       (walk-entries ctx print-bind (starts-binds st) binds walk-bind)
       (walk-entries ctx print-rule (starts-rules st) rules walk-rule)
       (walk-entries ctx print-spec (starts-specs st) specs walk-spec)
       (walk-entries ctx print-fexport (starts-fexports st) fexports walk-fexport)
       (walk-entries ctx print-fwrapper (starts-fwrappers st) fwrappers walk-fwrapper)
       (void)]))

  ;; Walks each entry of xs with walk-x, until the diags are full.
  (define (walk-entries ctx print-x first xs walk-x)
    (for-each-entry print-x first xs
                    (lambda (place x)
                      (when (< (ctx-count ctx) max-diags)
                        (walk-x ctx place '() x)))))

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
       (walk-list walk-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)
       (walk-list walk-con ctx place (cons 4 rpath) datacons)]
      [(core:newtype name tcbs kind con axiom)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)
       (walk-con ctx place (cons 4 rpath) con)
       (walk-name ctx place (cons 5 rpath) axiom)]
      [(core:class name tcbs kind _ con _)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)
       (walk-con ctx place (cons 5 rpath) con)]
      [(core:family name tcbs kind)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)]
      [(core:prim name tcbs kind)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)]
      [(core:abstract name tcbs kind)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-tcb ctx place (cons 2 rpath) tcbs)
       (walk-ty ctx place (cons 3 rpath) kind)]
      [(core:axiom name _ tycon branches)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-name ctx place (cons 3 rpath) tycon)
       (walk-list walk-branch ctx place (cons 4 rpath) branches)]))

  (define (walk-tcb ctx place rpath x)
    (match x
      [(core:tcb bndr _) (walk-bndr ctx place (cons 1 rpath) bndr)]))

  (define (walk-con ctx place rpath x)
    (match x
      [(core:con name _ ex theta con-fields res worker repargs wrapper)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-list walk-bndr ctx place (cons 3 rpath) ex)
       (walk-list walk-ty ctx place (cons 4 rpath) theta)
       (walk-list walk-field ctx place (cons 5 rpath) con-fields)
       (walk-ty ctx place (cons 6 rpath) res)
       (walk-name ctx place (cons 7 rpath) worker)
       (walk-list walk-reparg ctx place (cons 8 rpath) repargs)
       (walk-opt walk-name ctx place (cons 9 rpath) wrapper)]))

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
       (walk-list walk-bndr ctx place (cons 1 rpath) tvs)
       (walk-list walk-bndr ctx place (cons 2 rpath) eta-tvs)
       (walk-list walk-bndr ctx place (cons 3 rpath) cvs)
       (walk-list walk-ty ctx place (cons 4 rpath) lhs)
       (walk-ty ctx place (cons 5 rpath) rhs)]))

  (define (walk-extid ctx place rpath x)
    (match x
      [(core:extid name type _ _)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-ty ctx place (cons 2 rpath) type)]))

  (define (walk-extdecl ctx place rpath x)
    (match x
      [(core:extdecl decl) (walk-decl ctx place (cons 1 rpath) decl)]))

  (define (walk-bind ctx place rpath x)
    (match x
      [(core:nonrec bndr rhs)
       (walk-bndr ctx place (cons 1 rpath) bndr)
       (walk-expr ctx place (cons 2 rpath) rhs)]
      [(core:rec defs) (walk-from walk-def ctx place rpath 1 defs)]))

  (define (walk-def ctx place rpath x)
    (match x
      [(core:def bndr rhs)
       (walk-bndr ctx place (cons 1 rpath) bndr)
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
       (walk-list walk-bndr ctx place (cons 1 rpath) bndrs)
       (walk-name ctx place (cons 2 rpath) con)
       (walk-list walk-arg ctx place (cons 3 rpath) args)]))

  (define (walk-expr ctx place rpath x)
    (match x
      [(core:var name) (walk-name ctx place (cons 1 rpath) name)]
      [(core:lit lit) (walk-literal ctx place (cons 1 rpath) lit)]
      [(core:app fn args)
       (walk-expr ctx place (cons 1 rpath) fn)
       (walk-from walk-arg ctx place rpath 2 args)]
      [(core:lam bndrs body)
       (walk-list walk-bndr ctx place (cons 1 rpath) bndrs)
       (walk-expr ctx place (cons 2 rpath) body)]
      [(core:let bind body)
       (walk-bind ctx place (cons 1 rpath) bind)
       (walk-expr ctx place (cons 2 rpath) body)]
      [(core:case scrut bndr type alts)
       (walk-expr ctx place (cons 1 rpath) scrut)
       (walk-bndr ctx place (cons 2 rpath) bndr)
       (walk-ty ctx place (cons 3 rpath) type)
       (walk-list walk-alt ctx place (cons 4 rpath) alts)]
      [(core:cast expr co)
       (walk-expr ctx place (cons 1 rpath) expr)
       (walk-co ctx place (cons 2 rpath) co)]
      [(core:tyarg type) (walk-ty ctx place (cons 1 rpath) type)]
      [(core:coarg co) (walk-co ctx place (cons 1 rpath) co)]
      [(core:fcall _ _ _ _ type) (walk-ty ctx place (cons 5 rpath) type)]))

  ;; An argument of an app, rule or dfun: tyarg and coarg are fine
  ;; here, anything else is an expr.
  (define (walk-arg ctx place rpath x)
    (match x
      [(core:tyarg type) (walk-ty ctx place (cons 1 rpath) type)]
      [(core:coarg co) (walk-co ctx place (cons 1 rpath) co)]
      [else (walk-expr ctx place rpath x)]))

  (define (walk-alt ctx place rpath x)
    (match x
      [(core:alt con bndrs rhs)
       (walk-altcon ctx place (cons 1 rpath) con)
       (walk-list walk-bndr ctx place (cons 2 rpath) bndrs)
       (walk-expr ctx place (cons 3 rpath) rhs)]))

  (define (walk-altcon ctx place rpath x)
    (match x
      [(core:acon con) (walk-name ctx place (cons 1 rpath) con)]
      [(core:alit lit) (walk-literal ctx place (cons 1 rpath) lit)]
      [(core:default) (void)]))

  ;; Literals hold no NAME.
  (define (walk-literal ctx place rpath x)
    (match x
      [(core:num _ _) (void)]
      [(core:bignat _) (void)]
      [(core:char _) (void)]
      [(core:string _) (void)]
      [(core:nulladdr) (void)]
      [(core:label _ _) (void)]))

  (define (walk-ty ctx place rpath x)
    (match x
      [(core:tv name) (walk-name ctx place (cons 1 rpath) name)]
      [(core:tapp fn arg)
       (walk-ty ctx place (cons 1 rpath) fn)
       (walk-ty ctx place (cons 2 rpath) arg)]
      [(core:tcon con args)
       (walk-name ctx place (cons 1 rpath) con)
       (walk-from walk-ty ctx place rpath 2 args)]
      [(core:tprom con args)
       (walk-name ctx place (cons 1 rpath) con)
       (walk-from walk-ty ctx place rpath 2 args)]
      [(core:arrow _ mult arg res)
       (walk-mult ctx place (cons 2 rpath) mult)
       (walk-ty ctx place (cons 3 rpath) arg)
       (walk-ty ctx place (cons 4 rpath) res)]
      [(core:forall bndr _ body)
       (walk-bndr ctx place (cons 1 rpath) bndr)
       (walk-ty ctx place (cons 3 rpath) body)]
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
       (walk-list walk-bndr ctx place (cons 4 rpath) bndrs)
       (walk-list walk-arg ctx place (cons 5 rpath) args)
       (walk-expr ctx place (cons 6 rpath) rhs)]))

  (define (walk-spec ctx place rpath x)
    (match x
      [(core:spec fn bndrs call _ name)
       (walk-name ctx place (cons 1 rpath) fn)
       (walk-list walk-bndr ctx place (cons 2 rpath) bndrs)
       (walk-expr ctx place (cons 3 rpath) call)
       (walk-name ctx place (cons 5 rpath) name)]))

  (define (walk-fexport ctx place rpath x)
    (match x
      [(core:fexport name type _ _)
       (walk-name ctx place (cons 1 rpath) name)
       (walk-ty ctx place (cons 2 rpath) type)]))

  (define (walk-fwrapper ctx place rpath x)
    (match x
      [(core:fwrapper _ type _) (walk-ty ctx place (cons 2 rpath) type)]))

  ;;; Test hooks

  ;; Runs pass 2 on v and calls (f line path name) on every NAME it
  ;; meets: the entry's line and the path to the NAME, root first.
  (define (lint-for-each-name f v)
    (let ([on-name (lambda (place rpath name)
                     (f (place-line place) (reverse rpath) name))])
      (walk-all (new-ctx "<test>" v on-name) v (section-starts v)))))
