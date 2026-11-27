;;; The Core reader (spec §6.1, D163): the canonical text of a .vcore
;;; file to a core_file:vcore, or diags. Built on (vhc core text).
(library (vhc core read)
  (export
    ;; Files
    read-core-text read-core-file max-diags current-intern-names?
    ;; Fragments
    read-fragment
    ;; Test hooks: one reader per schema type
    read-format read-header read-flags read-dep read-export read-ns
    read-name read-rep read-bndr read-ty read-fun-flag read-mult read-vis
    read-co read-role read-extid read-idkind
    read-info read-pragma read-inline-spec read-activation read-rule-match
    read-unfolding read-unf-src read-guidance
    read-literal read-fod read-expr read-conv read-safety read-target
    read-bind read-def read-alt read-altcon
    read-decl read-tcb read-tcvis read-con read-reparg read-field read-srcbang
    read-unp read-str read-implbang read-branch read-extdecl read-dictsel
    read-rule read-spec read-fexport read-fwrapper)
  (import (chezscheme)
          (vhc std)
          (vhc core text)
          (vhc match)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:))

  #| Note [One reader per schema type]

  Each schema type T has a reader read-T (T's _ written as -). It takes
  an rd and gives a T, or fails the entry with fail!. See Note [Failing
  out of an entry] in (vhc core text).

  - A constructor's fields are read with let*, one field per binding,
    in field order. Chez doesn't evaluate arguments in order, so
    (core:make-arrow (read-x rd) (read-y rd)) could read the fields
    backwards. Never nest a read- call in a core:make- call.
  - Dispatch is a case on the head symbol. Its else arm is always
    "expected WHAT, found HEAD", at the column of the ( (or of the
    symbol, for a nullary constructor). So a head that is not a
    constructor of T, an all-digit one included, is rejected here.
    read-format (through read-format! in (vhc core text)) has its own
    message for a wrong head: the format line message.
  - The helpers that take a reader (field, list-field, opt-field,
    ascending-list-field, read-list, read-ascending, read-tail,
    read-opt) sit outside the readers' recursive
    group, so they stay polymorphic. A helper inside the group would
    get one type.
  - read-bndr-named, read-bind-with and read-def-with also take a
    reader, but each is used at one type only, so they can sit in the
    group.
  - The readers move the cursor, but their names have no !: read-T
    follows the schema type's name, and the schema test
    (tests/unit/core-conform.ss) finds the readers by that rule.
    read-format, the read-X-atom readers, the helpers above,
    read-e-name, e-field and read-head-name follow it too.
  - Shape checks (an empty tuple, a range, an app with no argument)
    fail at the ( of the form, after it is read. §6.1 lists them all:
    keep that list and this code in step.
  - Order checks (the header's sorted lists) fail at the first item
    that is not after the one before it.
  |#

  #| Note [Local serials]

  §6.1, Names: in one entry, the k-th l binder printed (0-based) has
  serial k. A top-level binder (of a nonrec or rec entry) is an e name
  and is not counted; every other binder is an l name.

  So there are two readers for a binder's NAME. read-binder-name wants
  an l name: it checks the serial against the rd's counter and moves
  it on. read-top-binder-name wants an e name. Every other NAME is read
  with read-name, which checks nothing: references are scoping, which
  is Lint 1's job. A few NAMEs that are not binders must still be e
  names, since they name top-level things: the HEAD of a rule or spec,
  the NAMEs of a DECL outside its BNDRs (the decl's own, a con's, its
  worker and wrapper, a newtype's axiom, an axiom's tycon), the NAME
  of an extid, a spec or an fexport, and an EXPORT's NAME. They are
  read with read-e-name.

  Every local binder position (lam, let, case and alt binders, forall,
  unfolding and dfun binders, rule and spec binders, TCB, con ex and
  branch binders) is a BNDR read with read-bndr. Only the entry's own
  nonrec or def binders are read with read-top-bndr (through
  read-top-bind), and they must be ids. Local let binders must be ids
  too (read-let-bndr); a case binder is an id or a cobndr
  (read-case-bndr). Lint reads their TYPE and REP.

  The count is in text order and never goes back inside an entry. A
  binder's NAME comes before its TYPE, so a forall in a binder's type
  counts after the binder itself. Each entry gets a fresh rd, so the
  count starts at 0 on every line.
  |#

  ;;; State

  ;; The reader of one entry: its cursor, the file's string table, and
  ;; the next local serial (Note [Local serials]).
  (define-record-type rd
    (fields cur strings (mutable serial))
    (sealed #t))

  ;; Whether UNIT and MODULE strings are shared through the file's
  ;; table. Strings are never compared with eq?: this only saves memory
  ;; and fasl size. On the 20 MB probe it saves 35 MB of 82 MB
  ;; retained and about 3% of read time (spikes/core-size/README.md).
  (define current-intern-names? (make-parameter #t))

  ;; The string in rd's table equal to s, adding s on a miss.
  (define (intern! rd s)
    (if (current-intern-names?)
        (let ([table (rd-strings rd)])
          (or (hashtable-lookup table s)
              (begin
                (hashtable-set! table s s)
                s)))
        s))

  ;; What a file has read so far. rank is the section of the last
  ;; entry (see entry-rank). The lists are in reverse file order.
  (define-record-type file-acc
    (fields (mutable rank) (mutable header)
            (mutable decls) (mutable extids) (mutable extdecls)
            (mutable dictsels) (mutable binds) (mutable rules) (mutable specs)
            (mutable fexports) (mutable fwrappers))
    (sealed #t))

  ;;; Helpers that take a reader

  ;; Outside the readers' group: see Note [One reader per schema type].

  ;; The next field of the form head, read with read-x.
  (define (field rd head read-x)
    (next-field! (rd-cur rd) head)
    (read-x rd))

  ;; The next field of the form head, a list (X …) read with read-x.
  (define (list-field rd head read-x)
    (next-field! (rd-cur rd) head)
    (read-list rd read-x))

  ;; The next field of the form head, #f for none or an X read with
  ;; read-x.
  (define (opt-field rd head read-x)
    (next-field! (rd-cur rd) head)
    (read-opt rd read-x))

  ;; The next field of the form head, a list (X …) read with
  ;; read-ascending.
  (define (ascending-list-field rd head read-x less? message)
    (next-field! (rd-cur rd) head)
    (read-ascending rd read-x less? message))

  ;; The ) of the form head.
  (define (end! rd head)
    (close-form! (rd-cur rd) head))

  ;; (X …), each X read with read-x.
  (define (read-list rd read-x)
    (let ([cur (rd-cur rd)])
      (expect-open! cur)
      (let loop ([acc '()])
        (cond
          [(at-close? cur)
           (expect-close! cur)
           (reverse acc)]
          [(at-end? cur) (fail-here! cur "expected )")]
          [(null? acc)
           (let ([x (read-x rd)])
             (loop (list x)))]
          [else
           (expect-space! cur)
           (let ([x (read-x rd)])
             (loop (cons x acc)))]))))

;; (X …) as read-list, but each X must be after the one before it:
  ;; (less? prev x). Else it fails with message at the X. The items are
  ;; read first, each with its column, then checked.
  (define (read-ascending rd read-x less? message)
    (let* ([cur (rd-cur rd)]
           [items (read-list rd (lambda (rd)
                                  (let* ([col (cursor-col (rd-cur rd))]
                                         [x (read-x rd)])
                                    (pair col x))))])
      (let loop ([xs items])
        (when (and (pair? xs) (pair? (cdr xs)))
          (let ([next (car (cdr xs))])
            (unless (less? (snd (car xs)) (snd next))
              (fail! cur (fst next) message)))
          (loop (cdr xs))))
      (map snd items)))

  ;; The spliced tail X … of a form, up to its ), each X read with
  ;; read-x. The ) is not read.
  (define (read-tail rd read-x)
    (let ([cur (rd-cur rd)])
      (let loop ([acc '()])
        (cond
          [(at-close? cur) (reverse acc)]
          [(at-end? cur) (fail-here! cur "expected )")]
          [else
           (expect-space! cur)
           (let ([x (read-x rd)])
             (loop (cons x acc)))]))))

  ;; #f for none, or an X read with read-x.
  (define (read-opt rd read-x)
    (if (take-false! (rd-cur rd))
        none
        (some (read-x rd))))

  ;; "expected WHAT, found HEAD".
  (define (bad-head what head)
    (format "expected ~a, found ~a" what head))

  ;; The head symbol of a form that must be one of WHAT's compound
  ;; constructors.
  (define (form-head! cur what)
    (if (at-open? cur)
        (open-head! cur)
        (fail-here! cur (format "expected ~a" what))))

  ;; The symbol of a nullary constructor of WHAT.
  (define (word! cur what)
    (if (at-symbol? cur)
        (read-symbol! cur)
        (fail-here! cur (format "expected ~a" what))))

  ;;; Atoms

  ;; The atom readers of (vhc core text), on an rd.
  (define (read-int-atom rd) (read-int! (rd-cur rd)))

  (define (read-string-atom rd) (read-string! (rd-cur rd)))

  (define (read-bool-atom rd) (read-bool! (rd-cur rd)))

  (define (read-number-atom rd) (read-number! (rd-cur rd)))

  (define (read-bytes-atom rd) (read-bytes! (rd-cur rd)))

  ;; A string that is a unit or module name: interned.
  (define (read-unit-atom rd) (intern! rd (read-string! (rd-cur rd))))

  ;;; Format line and header

  ;; The readers below: see Note [One reader per schema type].

  ;; The format line's form, as a core:format.
  (define (read-format rd) (read-format! (rd-cur rd)))

  (define (read-header rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a header")])
      (case head
        [(header)
         (let* ([unit (field rd head read-unit-atom)]
                [module (field rd head read-unit-atom)]
                [flags (field rd head read-flags)]
                [deps (ascending-list-field
                       rd head read-dep dep<?
                       "the DEPs must be strictly ascending by (unit, module)")]
                [exports
                 (ascending-list-field
                  rd head read-export export<?
                  "the EXPORTs must be strictly ascending by (unit, module, occ, ns)")]
                [externals? (field rd head read-bool-atom)])
           (end! rd head)
           (core:make-header unit module flags deps exports externals?))]
        [else (fail! cur col (bad-head "a header" head))])))

  (define (read-flags rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "FLAGS")])
      (case head
        [(flags)
         (let* ([level (field rd head read-int-atom)]
                [on (ascending-list-field rd head read-string-atom string<?
                                          "the ON flags must be strictly ascending")]
                [off (ascending-list-field rd head read-string-atom string<?
                                           "the OFF flags must be strictly ascending")])
           (end! rd head)
           (unless (<= 0 level 2) (fail! cur col "the level must be 0, 1 or 2"))
           ;; Quadratic, but the lists have 13 flags in all.
           (let ([both (find (lambda (f) (exists (lambda (g) (string=? f g)) on))
                             off)])
             (when both
               (fail! cur col (format "the flag ~a is both ON and OFF" both))))
           (core:make-flags level on off))]
        [else (fail! cur col (bad-head "FLAGS" head))])))

  (define (read-dep rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a DEP")])
      (case head
        [(dep)
         (let* ([unit (field rd head read-unit-atom)]
                [module (field rd head read-unit-atom)])
           (end! rd head)
           (core:make-dep unit module))]
        [else (fail! cur col (bad-head "a DEP" head))])))

  (define (read-export rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "an EXPORT")])
      (case head
        [(export)
         (let* ([ns (field rd head read-ns)]
                [name (e-field rd head "an EXPORT NAME must be an e name")])
           (end! rd head)
           (core:make-export ns name))]
        [else (fail! cur col (bad-head "an EXPORT" head))])))

  ;; Is DEP a before DEP b, by (unit, module)?
  (define (dep<? a b)
    (match a
      [(core:dep au am)
       (match b
         [(core:dep bu bm)
          (or (string<? au bu) (and (string=? au bu) (string<? am bm)))])]))

  ;; The rank of an NS in grammar order, for export<?.
  (define (ns-rank ns)
    (match ns
      [(core:nsvar) 0]
      [(core:nsdata) 1]
      [(core:nstc) 2]
      [(core:nsfield) 3]))

  ;; Is EXPORT a before EXPORT b, by (unit, module, occ, ns)? Both NAMEs
  ;; are e names (read-export checks).
  (define (export<? a b)
    (match a
      [(core:export ans (core:e au am ao))
       (match b
         [(core:export bns (core:e bu bm bo))
          (cond
            [(not (string=? au bu)) (string<? au bu)]
            [(not (string=? am bm)) (string<? am bm)]
            [(not (string=? ao bo)) (string<? ao bo)]
            [else (< (ns-rank ans) (ns-rank bns))])]
         [(core:export _ (core:l _ _))
          (error 'export<? "an EXPORT NAME is not an e name" b)])]
      [(core:export _ (core:l _ _))
       (error 'export<? "an EXPORT NAME is not an e name" a)]))

  (define (read-ns rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "an NS")])
      (case sym
        [(nsvar) core:nsvar]
        [(nsdata) core:nsdata]
        [(nstc) core:nstc]
        [(nsfield) core:nsfield]
        [else (fail! cur col (bad-head "an NS" sym))])))

  ;;; Names

  ;; The readers below: see Note [One reader per schema type].

  ;; The fields of (e UNIT MODULE OCC), after the head.
  (define (read-e-fields rd head)
    (let* ([unit (field rd head read-unit-atom)]
           [module (field rd head read-unit-atom)]
           [occ (field rd head read-string-atom)])
      (end! rd head)
      (core:make-e unit module occ)))

  ;; A NAME that is not a binder: nothing is checked.
  (define (read-name rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a NAME")])
      (case head
        [(e) (read-e-fields rd head)]
        [(l)
         (let* ([occ (field rd head read-string-atom)]
                [serial (field rd head read-int-atom)])
           (end! rd head)
           (core:make-l occ serial))]
        [else (fail! cur col (bad-head "a NAME" head))])))

  ;; The NAME of a local binder: an l name with the next serial. See
  ;; Note [Local serials].
  (define (read-binder-name rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a NAME")])
      (case head
        [(e) (fail! cur col "a local binder must be an l name")]
        [(l)
         (let ([occ (field rd head read-string-atom)])
           (next-field! cur head)
           (let* ([serial-col (cursor-col cur)]
                  [serial (read-int-atom rd)])
             (unless (= serial (rd-serial rd))
               (fail! cur serial-col
                      (format "serial ~a, expected ~a" serial (rd-serial rd))))
             (rd-serial-set! rd (+ serial 1))
             (end! rd head)
             (core:make-l occ serial)))]
        [else (fail! cur col (bad-head "a NAME" head))])))

  ;; The NAME of a top-level binder: an e name.
  (define (read-top-binder-name rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a NAME")])
      (case head
        [(e) (read-e-fields rd head)]
        [(l) (fail! cur col "a top-level binder must be an e name")]
        [else (fail! cur col (bad-head "a NAME" head))])))

  ;; A NAME that must be an e name, not a binder. message is the diag
  ;; for an l name.
  (define (read-e-name rd message)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [name (read-name rd)])
      (match name
        [(core:e _ _ _) name]
        [(core:l _ _) (fail! cur col message)])))

  ;; The next field of the form head, read with read-e-name.
  (define (e-field rd head message)
    (next-field! (rd-cur rd) head)
    (read-e-name rd message))

  ;; The next field of the form head, the HEAD NAME of a rule or spec:
  ;; an e name. what is rule or spec, for the message.
  (define (read-head-name rd head what)
    (e-field rd head (format "the HEAD of a ~a must be an e name" what)))

  ;;; Reps

  ;; The readers below: see Note [One reader per schema type].

  (define (read-rep rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)])
      (cond
        [(at-open? cur)
         (let ([head (open-head! cur)])
           (case head
             [(tuple)
              (let ([reps (read-tail rd read-rep)])
                (end! rd head)
                (when (null? reps) (fail! cur col "tuple needs at least one REP"))
                (core:make-tuple reps))]
             [(sum)
              (let ([reps (read-tail rd read-rep)])
                (end! rd head)
                (when (null? reps) (fail! cur col "sum needs at least one REP"))
                (core:make-sum reps))]
             [else (fail! cur col (bad-head "a REP" head))]))]
        [else
         (let ([sym (word! cur "a REP")])
           (case sym
             [(lifted) core:lifted]
             [(unlifted) core:unlifted]
             [(int) core:int]
             [(int8) core:int8]
             [(int16) core:int16]
             [(int32) core:int32]
             [(int64) core:int64]
             [(word) core:word]
             [(word8) core:word8]
             [(word16) core:word16]
             [(word32) core:word32]
             [(word64) core:word64]
             [(addr) core:addr]
             [(float) core:float]
             [(double) core:double]
             [(zero) core:zero]
             [else (fail! cur col (bad-head "a REP" sym))]))])))

  ;;; Binders

  ;; The readers below: see Note [One reader per schema type].

  (define (read-bndr rd) (read-bndr-named rd read-binder-name))

  ;; A top-level binder: an id, whose NAME is read with
  ;; read-top-binder-name.
  (define (read-top-bndr rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [b (read-bndr-named rd read-top-binder-name)])
      (match b
        [(core:id _ _ _ _) b]
        [(core:tybndr _ _) (fail! cur col "a top-level binder must be an id")]
        [(core:cobndr _ _) (fail! cur col "a top-level binder must be an id")])))

  ;; A case binder: an id, or a cobndr when the scrutinee is an
  ;; equality (coercible_sel, D171).
  (define (read-case-bndr rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [b (read-bndr rd)])
      (match b
        [(core:id _ _ _ _) b]
        [(core:tybndr _ _) (fail! cur col "a case binder must be an id or a cobndr")]
        [(core:cobndr _ _) b])))

  ;; A local let binder: an id (D171).
  (define (read-let-bndr rd) (read-local-id rd "a let binder must be an id"))

  ;; A local binder that must be an id, else it fails with message.
  (define (read-local-id rd message)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [b (read-bndr rd)])
      (match b
        [(core:id _ _ _ _) b]
        [(core:tybndr _ _) (fail! cur col message)]
        [(core:cobndr _ _) (fail! cur col message)])))

  ;; A BNDR whose id NAME is read with read-id-name. tybndr and cobndr
  ;; names are always local.
  (define (read-bndr-named rd read-id-name)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a BNDR")])
      (case head
        [(id)
         (let* ([name (field rd head read-id-name)]
                [type (field rd head read-ty)]
                [rep (field rd head read-rep)]
                [info (opt-field rd head read-info)])
           (end! rd head)
           (core:make-id name type rep info))]
        [(tybndr)
         (let* ([name (field rd head read-binder-name)]
                [kind (field rd head read-ty)])
           (end! rd head)
           (core:make-tybndr name kind))]
        [(cobndr)
         (let* ([name (field rd head read-binder-name)]
                [type (field rd head read-ty)])
           (end! rd head)
           (core:make-cobndr name type))]
        [else (fail! cur col (bad-head "a BNDR" head))])))

  ;;; Info

  ;; The readers below: see Note [One reader per schema type].

  (define (read-info rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "an INFO")])
      (case head
        [(info)
         (let* ([pragma (opt-field rd head read-pragma)]
                [unfolding (field rd head read-unfolding)])
           (end! rd head)
           (when (and (not pragma) (core:nounf? unfolding))
             (fail! cur col "(info #f nounf) is not canonical: write #f"))
           (core:make-info pragma unfolding))]
        [else (fail! cur col (bad-head "an INFO" head))])))

  (define (read-pragma rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a PRAGMA")])
      (case head
        [(pragma)
         (let* ([spec (field rd head read-inline-spec)]
                [act (field rd head read-activation)]
                [sat (opt-field rd head read-int-atom)]
                [rule-match (field rd head read-rule-match)])
           (end! rd head)
           (when (and sat (< sat 0)) (fail! cur col "pragma needs SAT >= 0"))
           (when (and (core:nopragma? spec) (core:always? act) (not sat)
                      (core:funlike? rule-match))
             (fail! cur col "the default pragma is not canonical: write #f"))
           (core:make-pragma spec act sat rule-match))]
        [else (fail! cur col (bad-head "a PRAGMA" head))])))

  (define (read-inline-spec rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "an inline SPEC")])
      (case sym
        [(inline) core:inline]
        [(inlinable) core:inlinable]
        [(noinline) core:noinline]
        [(opaque) core:opaque]
        [(nopragma) core:nopragma]
        [else (fail! cur col (bad-head "an inline SPEC" sym))])))

  (define (read-activation rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)])
      (cond
        [(at-open? cur)
         (let ([head (open-head! cur)])
           (case head
             [(before)
              (let ([phase (field rd head read-int-atom)])
                (end! rd head)
                (when (< phase 0) (fail! cur col "before needs N >= 0"))
                (core:make-before phase))]
             [(after)
              (let ([phase (field rd head read-int-atom)])
                (end! rd head)
                (when (< phase 0) (fail! cur col "after needs N >= 0"))
                (core:make-after phase))]
             [else (fail! cur col (bad-head "an ACT" head))]))]
        [else
         (let ([sym (word! cur "an ACT")])
           (case sym
             [(always) core:always]
             [(never) core:never]
             [(final) core:final]
             [else (fail! cur col (bad-head "an ACT" sym))]))])))

  (define (read-rule-match rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "a MATCH")])
      (case sym
        [(conlike) core:conlike]
        [(funlike) core:funlike]
        [else (fail! cur col (bad-head "a MATCH" sym))])))

  (define (read-unfolding rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)])
      (cond
        [(at-open? cur)
         (let ([head (open-head! cur)])
           (case head
             [(unfolding)
              (let* ([src (field rd head read-unf-src)]
                     [top? (field rd head read-bool-atom)]
                     [guidance (field rd head read-guidance)]
                     [expr (field rd head read-expr)])
                (end! rd head)
                (core:make-unfolding src top? guidance expr))]
             [(dfun)
              (let* ([bndrs (list-field rd head read-bndr)]
                     [con (field rd head read-name)]
                     [args (list-field rd head read-expr)])
                (end! rd head)
                (core:make-dfun bndrs con args))]
             [else (fail! cur col (bad-head "an UNFOLDING" head))]))]
        [else
         (let ([sym (word! cur "an UNFOLDING")])
           (case sym
             [(nounf) core:nounf]
             [else (fail! cur col (bad-head "an UNFOLDING" sym))]))])))

  (define (read-unf-src rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "a SRC")])
      (case sym
        [(srcuser) core:srcuser]
        [(srcsystem) core:srcsystem]
        [(srccompulsory) core:srccompulsory]
        [else (fail! cur col (bad-head "a SRC" sym))])))

  (define (read-guidance rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)])
      (cond
        [(at-open? cur)
         (let ([head (open-head! cur)])
           (case head
             [(unfwhen)
              (let* ([arity (field rd head read-int-atom)]
                     [unsat? (field rd head read-bool-atom)]
                     [boring? (field rd head read-bool-atom)])
                (end! rd head)
                (when (< arity 0) (fail! cur col "unfwhen needs ARITY >= 0"))
                (core:make-unfwhen arity unsat? boring?))]
             [(unfifargs)
              (let* ([discounts (list-field rd head read-int-atom)]
                     [size (field rd head read-int-atom)]
                     [res (field rd head read-int-atom)])
                (end! rd head)
                (core:make-unfifargs discounts size res))]
             [else (fail! cur col (bad-head "a GUIDANCE" head))]))]
        [else
         (let ([sym (word! cur "a GUIDANCE")])
           (case sym
             [(unfnever) core:unfnever]
             [else (fail! cur col (bad-head "a GUIDANCE" sym))]))])))

  ;;; Types

  ;; The readers below: see Note [One reader per schema type].

  (define (read-ty rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a TYPE")])
      (case head
        [(tv)
         (let ([name (field rd head read-name)])
           (end! rd head)
           (core:make-tv name))]
        [(tapp)
         (let* ([fn (field rd head read-ty)]
                [arg (field rd head read-ty)])
           (end! rd head)
           (core:make-tapp fn arg))]
        [(tcon)
         (let* ([con (field rd head read-name)]
                [args (read-tail rd read-ty)])
           (end! rd head)
           (core:make-tcon con args))]
        [(tprom)
         (let* ([con (field rd head read-name)]
                [args (read-tail rd read-ty)])
           (end! rd head)
           (core:make-tprom con args))]
        [(arrow)
         (let* ([flag (field rd head read-fun-flag)]
                [mult (field rd head read-mult)]
                [arg (field rd head read-ty)]
                [res (field rd head read-ty)])
           (end! rd head)
           (core:make-arrow flag mult arg res))]
        [(forall)
         (let* ([bndr (field rd head read-bndr)]
                [vis (field rd head read-vis)]
                [body (field rd head read-ty)])
           (end! rd head)
           (match bndr
             [(core:id _ _ _ _) (fail! cur col "forall needs a tybndr or cobndr")]
             [(core:tybndr _ _) (void)]
             [(core:cobndr _ _) (void)])
           (core:make-forall bndr vis body))]
        [(tnum)
         (let ([n (field rd head read-int-atom)])
           (end! rd head)
           (when (< n 0) (fail! cur col "tnum needs N >= 0"))
           (core:make-tnum n))]
        [(tstr)
         (let ([str (field rd head read-string-atom)])
           (end! rd head)
           (core:make-tstr str))]
        [(tchar)
         (let ([n (field rd head read-int-atom)])
           (end! rd head)
           (unless (<= 0 n #x10FFFF) (fail! cur col "tchar needs a code in 0..#x10ffff"))
           (core:make-tchar n))]
        [(tcast)
         (let* ([type (field rd head read-ty)]
                [co (field rd head read-co)])
           (end! rd head)
           (core:make-tcast type co))]
        [(tco)
         (let ([co (field rd head read-co)])
           (end! rd head)
           (core:make-tco co))]
        [else (fail! cur col (bad-head "a TYPE" head))])))

  (define (read-fun-flag rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "a FLAG")])
      (case sym
        [(tt) core:tt]
        [(tc) core:tc]
        [(ct) core:ct]
        [(cc) core:cc]
        [else (fail! cur col (bad-head "a FLAG" sym))])))

  (define (read-mult rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)])
      (cond
        [(at-open? cur)
         (let ([head (open-head! cur)])
           (case head
             [(mult)
              (let ([type (field rd head read-ty)])
                (end! rd head)
                (core:make-mult type))]
             [else (fail! cur col (bad-head "a MULT" head))]))]
        [else
         (let ([sym (word! cur "a MULT")])
           (case sym
             [(many) core:many]
             [(one) core:one]
             [else (fail! cur col (bad-head "a MULT" sym))]))])))

  (define (read-vis rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "a VIS")])
      (case sym
        [(required) core:required]
        [(specified) core:specified]
        [(inferred) core:inferred]
        [else (fail! cur col (bad-head "a VIS" sym))])))

  ;;; Coercions

  ;; The readers below: see Note [One reader per schema type].

  (define (read-co rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a CO")])
      (case head
        [(co)
         (let* ([role (field rd head read-role)]
                [left (field rd head read-ty)]
                [right (field rd head read-ty)])
           (end! rd head)
           (core:make-co role left right))]
        [else (fail! cur col (bad-head "a CO" head))])))

  (define (read-role rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "a ROLE")])
      (case sym
        [(nominal) core:nominal]
        [(representational) core:representational]
        [(phantom) core:phantom]
        [else (fail! cur col (bad-head "a ROLE" sym))])))

  ;;; Literals

  ;; What is wrong with (num REP VALUE), or none (§6.1, Literals): REP
  ;; must be a number rep, and VALUE an integer in its range, or any
  ;; rational for float and double.
  (define (num-problem rep value)
    ;; The problem if value is not an integer in lo..hi. name is the
    ;; REP, for the message.
    (define (in-range name lo hi)
      (cond
        [(not (integer? value))
         (some (format "num value for ~a must be an integer" name))]
        [(<= lo value hi) none]
        [else (some (format "num value out of range for ~a" name))]))
    (define (signed name bits)
      (in-range name (- (expt 2 (- bits 1))) (- (expt 2 (- bits 1)) 1)))
    (define (unsigned name bits)
      (in-range name 0 (- (expt 2 bits) 1)))
    (define bad-rep (some "num needs an int, word, float or double REP"))
    (match rep
      [(core:int) (signed "int" 64)]
      [(core:int8) (signed "int8" 8)]
      [(core:int16) (signed "int16" 16)]
      [(core:int32) (signed "int32" 32)]
      [(core:int64) (signed "int64" 64)]
      [(core:word) (unsigned "word" 64)]
      [(core:word8) (unsigned "word8" 8)]
      [(core:word16) (unsigned "word16" 16)]
      [(core:word32) (unsigned "word32" 32)]
      [(core:word64) (unsigned "word64" 64)]
      [(core:float) none]
      [(core:double) none]
      [(core:lifted) bad-rep]
      [(core:unlifted) bad-rep]
      [(core:addr) bad-rep]
      [(core:zero) bad-rep]
      [(core:tuple _) bad-rep]
      [(core:sum _) bad-rep]))

  ;; The readers below: see Note [One reader per schema type].

  (define (read-literal rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)])
      (cond
        [(at-open? cur)
         (let ([head (open-head! cur)])
           (case head
             [(num)
              (let* ([rep (field rd head read-rep)]
                     [value (field rd head read-number-atom)]
                     [problem (num-problem rep value)])
                (end! rd head)
                (when problem (fail! cur col problem))
                (core:make-num rep value))]
             [(bignat)
              (let ([n (field rd head read-int-atom)])
                (end! rd head)
                (when (< n 0) (fail! cur col "bignat needs N >= 0"))
                (core:make-bignat n))]
             [(char)
              (let ([n (field rd head read-int-atom)])
                (end! rd head)
                (unless (<= 0 n #x10FFFF)
                  (fail! cur col "char needs a code in 0..#x10ffff"))
                (core:make-char n))]
             [(string)
              (let ([bytes (field rd head read-bytes-atom)])
                (end! rd head)
                (core:make-string bytes))]
             [(label)
              (let* ([name (field rd head read-string-atom)]
                     [fod (field rd head read-fod)])
                (end! rd head)
                (core:make-label name fod))]
             [else (fail! cur col (bad-head "a LITERAL" head))]))]
        [else
         (let ([sym (word! cur "a LITERAL")])
           (case sym
             [(nulladdr) core:nulladdr]
             [else (fail! cur col (bad-head "a LITERAL" sym))]))])))

  (define (read-fod rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "a FOD")])
      (case sym
        [(isfunction) core:isfunction]
        [(isdata) core:isdata]
        [else (fail! cur col (bad-head "a FOD" sym))])))

  ;;; Expressions

  ;; The readers below: see Note [One reader per schema type].

  (define (read-expr rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "an EXPR")])
      (case head
        [(var)
         (let ([name (field rd head read-name)])
           (end! rd head)
           (core:make-var name))]
        [(lit)
         (let ([lit (field rd head read-literal)])
           (end! rd head)
           (core:make-lit lit))]
        [(app)
         (let* ([fn (field rd head read-expr)]
                [args (read-tail rd read-expr)])
           (end! rd head)
           (when (null? args) (fail! cur col "app needs at least one argument"))
           (when (core:app? fn) (fail! cur col "the head of an app must not be an app"))
           (core:make-app fn args))]
        [(lam)
         (let* ([bndrs (list-field rd head read-bndr)]
                [body (field rd head read-expr)])
           (end! rd head)
           (when (null? bndrs) (fail! cur col "lam needs at least one binder"))
           (when (core:lam? body) (fail! cur col "the body of a lam must not be a lam"))
           (core:make-lam bndrs body))]
        [(let)
         (let* ([bind (field rd head read-bind)]
                [body (field rd head read-expr)])
           (end! rd head)
           (core:make-let bind body))]
        [(case)
         (let* ([scrut (field rd head read-expr)]
                [bndr (field rd head read-case-bndr)]
                [type (field rd head read-ty)]
                [alts (list-field rd head read-alt)])
           (end! rd head)
           (core:make-case scrut bndr type alts))]
        [(cast)
         (let* ([expr (field rd head read-expr)]
                [co (field rd head read-co)])
           (end! rd head)
           (core:make-cast expr co))]
        [(tyarg)
         (let ([type (field rd head read-ty)])
           (end! rd head)
           (core:make-tyarg type))]
        [(coarg)
         (let ([co (field rd head read-co)])
           (end! rd head)
           (core:make-coarg co))]
        [(fcall)
         (let* ([conv (field rd head read-conv)]
                [safety (field rd head read-safety)]
                [target (field rd head read-target)]
                [header (opt-field rd head read-string-atom)]
                [type (field rd head read-ty)])
           (end! rd head)
           (core:make-fcall conv safety target header type))]
        [else (fail! cur col (bad-head "an EXPR" head))])))

  (define (read-conv rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "a CONV")])
      (case sym
        [(ccall) core:ccall]
        [(capi) core:capi]
        [(primcall) core:primcall]
        [else (fail! cur col (bad-head "a CONV" sym))])))

  (define (read-safety rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "a SAFETY")])
      (case sym
        [(safe) core:safe]
        [(unsafe) core:unsafe]
        [(interruptible) core:interruptible]
        [else (fail! cur col (bad-head "a SAFETY" sym))])))

  (define (read-target rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)])
      (cond
        [(at-open? cur)
         (let ([head (open-head! cur)])
           (case head
             [(static)
              (let* ([label (field rd head read-string-atom)]
                     [fun? (field rd head read-bool-atom)])
                (end! rd head)
                (core:make-static label fun?))]
             [else (fail! cur col (bad-head "a TARGET" head))]))]
        [else
         (let ([sym (word! cur "a TARGET")])
           (case sym
             [(dynamic) core:dynamic]
             [else (fail! cur col (bad-head "a TARGET" sym))]))])))

  ;;; Bindings and alternatives

  ;; The readers below: see Note [One reader per schema type].

  ;; A local let's BIND: its binders are ids.
  (define (read-bind rd) (read-bind-with rd read-let-bndr read-def))

  ;; A nonrec or rec entry: its binders are top-level.
  (define (read-top-bind rd) (read-bind-with rd read-top-bndr read-top-def))

  ;; A BIND whose binders are read with read-b, and rec defs with
  ;; read-d.
  (define (read-bind-with rd read-b read-d)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a BIND")])
      (case head
        [(nonrec)
         (let* ([bndr (field rd head read-b)]
                [rhs (field rd head read-expr)])
           (end! rd head)
           (core:make-nonrec bndr rhs))]
        [(rec)
         (let ([defs (read-tail rd read-d)])
           (end! rd head)
           (when (null? defs) (fail! cur col "rec needs at least one def"))
           (core:make-rec defs))]
        [else (fail! cur col (bad-head "a BIND" head))])))

  (define (read-def rd) (read-def-with rd read-let-bndr))

  ;; A def of a rec entry: its binder is top-level.
  (define (read-top-def rd) (read-def-with rd read-top-bndr))

  ;; A def whose binder is read with read-b.
  (define (read-def-with rd read-b)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a def")])
      (case head
        [(def)
         (let* ([bndr (field rd head read-b)]
                [rhs (field rd head read-expr)])
           (end! rd head)
           (core:make-def bndr rhs))]
        [else (fail! cur col (bad-head "a def" head))])))

  (define (read-alt rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "an ALT")])
      (case head
        [(alt)
         (let* ([con (field rd head read-altcon)]
                [bndrs (list-field rd head read-bndr)]
                [rhs (field rd head read-expr)])
           (end! rd head)
           (core:make-alt con bndrs rhs))]
        [else (fail! cur col (bad-head "an ALT" head))])))

  (define (read-altcon rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)])
      (cond
        [(at-open? cur)
         (let ([head (open-head! cur)])
           (case head
             [(acon)
              (let ([con (field rd head read-name)])
                (end! rd head)
                (core:make-acon con))]
             [(alit)
              (let ([lit (field rd head read-literal)])
                (end! rd head)
                (core:make-alit lit))]
             [else (fail! cur col (bad-head "an ALTCON" head))]))]
        [else
         (let ([sym (word! cur "an ALTCON")])
           (case sym
             [(default) core:default]
             [else (fail! cur col (bad-head "an ALTCON" sym))]))])))

  ;;; Type declarations

  ;; Fails the entry at col with message unless every binder in bndrs
  ;; passes ok?.
  (define (check-bndrs! cur col bndrs ok? message)
    (unless (for-all ok? bndrs) (fail! cur col message)))

  ;; Whether b is a tybndr or a cobndr.
  (define (tycobndr? b)
    (match b
      [(core:id _ _ _ _) #f]
      [(core:tybndr _ _) #t]
      [(core:cobndr _ _) #t]))

  ;; The readers below: see Note [One reader per schema type].

  (define (read-decl rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a DECL")]
           [name-message "a declaration NAME must be an e name"])
      (case head
        [(data)
         (let* ([name (e-field rd head name-message)]
                [tcbs (list-field rd head read-tcb)]
                [kind (field rd head read-ty)]
                [constructors (list-field rd head read-con)])
           (end! rd head)
           (core:make-data name tcbs kind constructors))]
        [(newtype)
         (let* ([name (e-field rd head name-message)]
                [tcbs (list-field rd head read-tcb)]
                [kind (field rd head read-ty)]
                [con (field rd head read-con)]
                [axiom (e-field rd head "the AXIOM of a newtype must be an e name")])
           (end! rd head)
           (core:make-newtype name tcbs kind con axiom))]
        [(class)
         (let* ([name (e-field rd head name-message)]
                [tcbs (list-field rd head read-tcb)]
                [kind (field rd head read-ty)]
                [nsc (field rd head read-int-atom)]
                [con (field rd head read-con)]
                [unary? (field rd head read-bool-atom)]
                [field-count (length (core:con-fields con))])
           (end! rd head)
           (unless (<= 0 nsc field-count)
             (fail! cur col "NSC must be in 0..N, N the number of the CON's fields"))
           (when (and unary?
                      (or (not (= field-count 1)) (some? (core:con-wrapper con))))
             (fail! cur col "a unary class needs a CON of one field and no wrapper"))
           (core:make-class name tcbs kind nsc con unary?))]
        [(family)
         (let* ([name (e-field rd head name-message)]
                [tcbs (list-field rd head read-tcb)]
                [kind (field rd head read-ty)])
           (end! rd head)
           (core:make-family name tcbs kind))]
        [(prim)
         (let* ([name (e-field rd head name-message)]
                [tcbs (list-field rd head read-tcb)]
                [kind (field rd head read-ty)])
           (end! rd head)
           (core:make-prim name tcbs kind))]
        [(abstract)
         (let* ([name (e-field rd head name-message)]
                [tcbs (list-field rd head read-tcb)]
                [kind (field rd head read-ty)])
           (end! rd head)
           (core:make-abstract name tcbs kind))]
        [(axiom)
         (let* ([name (e-field rd head name-message)]
                [role (field rd head read-role)]
                [tycon (e-field rd head "the tycon of an axiom must be an e name")]
                [branches (list-field rd head read-branch)])
           (end! rd head)
           (core:make-axiom name role tycon branches))]
        [else (fail! cur col (bad-head "a DECL" head))])))

  (define (read-tcb rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a TCB")])
      (case head
        [(tcb)
         (let* ([bndr (field rd head read-bndr)]
                [vis (field rd head read-tcvis)])
           (end! rd head)
           (unless (core:tybndr? bndr) (fail! cur col "a TCB needs a tybndr"))
           (core:make-tcb bndr vis))]
        [else (fail! cur col (bad-head "a TCB" head))])))

  (define (read-tcvis rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)])
      (cond
        [(at-open? cur)
         (let ([head (open-head! cur)])
           (case head
             [(named)
              (let ([vis (field rd head read-vis)])
                (end! rd head)
                (core:make-named vis))]
             [else (fail! cur col (bad-head "a TCVIS" head))]))]
        [else
         (let ([sym (word! cur "a TCVIS")])
           (case sym
             [(anon) core:anon]
             [else (fail! cur col (bad-head "a TCVIS" sym))]))])))

  ;; The WRAPPER of a con, when there is one.
  (define (read-wrapper-name rd)
    (read-e-name rd "a WRAPPER must be an e name"))

  (define (read-con rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a CON")])
      (case head
        [(con)
         (let* ([name (e-field rd head "a con NAME must be an e name")]
                [tag (field rd head read-int-atom)]
                [ex (list-field rd head read-bndr)]
                [theta (list-field rd head read-ty)]
                [con-fields (list-field rd head read-field)]
                [res (field rd head read-ty)]
                [worker (e-field rd head "a WORKER must be an e name")]
                [repargs (list-field rd head read-reparg)]
                [wrapper (opt-field rd head read-wrapper-name)])
           (end! rd head)
           (when (< tag 1) (fail! cur col "a con's TAG must be >= 1"))
           (check-bndrs! cur col ex tycobndr?
                         "a con's ex binders must be tybndrs or cobndrs")
           (core:make-con name tag ex theta con-fields res worker repargs wrapper))]
        [else (fail! cur col (bad-head "a CON" head))])))

  (define (read-reparg rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a REPARG")])
      (case head
        [(reparg)
         (let* ([type (field rd head read-ty)]
                [rep (field rd head read-rep)]
                [strict? (field rd head read-bool-atom)])
           (end! rd head)
           (core:make-reparg type rep strict?))]
        [else (fail! cur col (bad-head "a REPARG" head))])))

  (define (read-field rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a FIELD")])
      (case head
        [(field)
         (let* ([mult (field rd head read-mult)]
                [type (field rd head read-ty)]
                [rep (field rd head read-rep)]
                [srcbang (field rd head read-srcbang)]
                [implbang (field rd head read-implbang)]
                [label (opt-field rd head read-string-atom)])
           (end! rd head)
           (core:make-field mult type rep srcbang implbang label))]
        [else (fail! cur col (bad-head "a FIELD" head))])))

  (define (read-srcbang rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a SRCBANG")])
      (case head
        [(srcbang)
         (let* ([unp (field rd head read-unp)]
                [str (field rd head read-str)])
           (end! rd head)
           (core:make-srcbang unp str))]
        [else (fail! cur col (bad-head "a SRCBANG" head))])))

  (define (read-unp rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "an UNP")])
      (case sym
        [(unpnone) core:unpnone]
        [(unpack) core:unpack]
        [(nounpack) core:nounpack]
        [else (fail! cur col (bad-head "an UNP" sym))])))

  (define (read-str rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "a STR")])
      (case sym
        [(strnone) core:strnone]
        [(strlazy) core:strlazy]
        [(strstrict) core:strstrict]
        [else (fail! cur col (bad-head "a STR" sym))])))

  (define (read-implbang rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "an IMPLBANG")])
      (case sym
        [(lazy) core:lazy]
        [(strict) core:strict]
        [(unpacked) core:unpacked]
        [else (fail! cur col (bad-head "an IMPLBANG" sym))])))

  (define (read-branch rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a BRANCH")])
      (case head
        [(branch)
         (let* ([tvs (list-field rd head read-bndr)]
                [eta-tvs (list-field rd head read-bndr)]
                [cvs (list-field rd head read-bndr)]
                [lhs (list-field rd head read-ty)]
                [rhs (field rd head read-ty)]
                [incomps (list-field rd head read-int-atom)])
           (end! rd head)
           (check-bndrs! cur col tvs core:tybndr? "a branch's tvs must be tybndrs")
           (check-bndrs! cur col eta-tvs core:tybndr?
                         "a branch's eta tvs must be tybndrs")
           (check-bndrs! cur col cvs core:cobndr? "a branch's cvs must be cobndrs")
           (unless (for-all (lambda (n) (>= n 0)) incomps)
             (fail! cur col "a branch's incomps must be >= 0"))
           (core:make-branch tvs eta-tvs cvs lhs rhs incomps))]
        [else (fail! cur col (bad-head "a BRANCH" head))])))

  ;;; Externals

  ;; The readers below: see Note [One reader per schema type].

  (define (read-extdecl rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "an extdecl")])
      (case head
        [(extdecl)
         (let ([decl (field rd head read-decl)])
           (end! rd head)
           (core:make-extdecl decl))]
        [else (fail! cur col (bad-head "an extdecl" head))])))

  (define (read-extid rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "an extid")])
      (case head
        [(extid)
         (let* ([name (e-field rd head "an extid NAME must be an e name")]
                [type (field rd head read-ty)]
                [rep (field rd head read-rep)]
                [kind (field rd head read-idkind)])
           (end! rd head)
           (core:make-extid name type rep kind))]
        [else (fail! cur col (bad-head "an extid" head))])))

  (define (read-idkind rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [sym (word! cur "an IDKIND")])
      (case sym
        [(vanilla) core:vanilla]
        [(worker) core:worker]
        [(primop) core:primop]
        [(classop) core:classop]
        [else (fail! cur col (bad-head "an IDKIND" sym))])))

  ;;; Class-op marks

  ;; The reader below: see Note [One reader per schema type].

  (define (read-dictsel rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a dictsel")])
      (case head
        [(dictsel)
         (let* ([name (e-field rd head "a dictsel NAME must be an e name")]
                [cls (e-field rd head "a dictsel CLASS must be an e name")]
                [index (field rd head read-int-atom)])
           (end! rd head)
           (when (< index 0) (fail! cur col "a dictsel N must be >= 0"))
           (core:make-dictsel name cls index))]
        [else (fail! cur col (bad-head "a dictsel" head))])))

  ;;; Rules and spec requests

  ;; The readers below: see Note [One reader per schema type].

  (define (read-rule rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a rule")])
      (case head
        [(rule)
         (let* ([name (field rd head read-string-atom)]
                [act (field rd head read-activation)]
                [fn (read-head-name rd head "rule")]
                [bndrs (list-field rd head read-bndr)]
                [args (list-field rd head read-expr)]
                [rhs (field rd head read-expr)]
                [auto? (field rd head read-bool-atom)]
                [orphan? (field rd head read-bool-atom)])
           (end! rd head)
           (core:make-rule name act fn bndrs args rhs auto? orphan?))]
        [else (fail! cur col (bad-head "a rule" head))])))

  (define (read-spec rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a spec")])
      (case head
        [(spec)
         (let* ([fn (read-head-name rd head "spec")]
                [bndrs (list-field rd head read-bndr)]
                [call (field rd head read-expr)]
                [pragma (opt-field rd head read-pragma)]
                [name (e-field rd head "a spec NAME must be an e name")])
           (end! rd head)
           (core:make-spec fn bndrs call pragma name))]
        [else (fail! cur col (bad-head "a spec" head))])))

  ;;; Foreign exports

  ;; The readers below: see Note [One reader per schema type].

  (define (read-fexport rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "an fexport")])
      (case head
        [(fexport)
         (let* ([name (e-field rd head "an fexport NAME must be an e name")]
                [type (field rd head read-ty)]
                [cname (field rd head read-string-atom)]
                [conv (field rd head read-conv)])
           (end! rd head)
           (match conv
             [(core:ccall) (core:make-fexport name type cname conv)]
             [(core:capi) (core:make-fexport name type cname conv)]
             [(core:primcall) (fail! cur col "an fexport CONV must be ccall or capi")]))]
        [else (fail! cur col (bad-head "an fexport" head))])))

  (define (read-fwrapper rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "an fwrapper")])
      (case head
        [(fwrapper)
         (let* ([label (field rd head read-string-atom)]
                [type (field rd head read-ty)]
                [conv (field rd head read-conv)])
           (end! rd head)
           (core:make-fwrapper label type conv))]
        [else (fail! cur col (bad-head "an fwrapper" head))])))

  ;;; Entries

  ;; The section of an entry head, in §6.1's order, or none for a head
  ;; that is no entry (abstract too: only an extdecl holds one). 0
  ;; format line, 1 header, 2 tycon declarations, 3 axioms, 4 extid, 5
  ;; extdecl, 6 dictsel, 7 bindings, 8 rules, 9 spec, 10 fexport, 11
  ;; fwrapper.
  (define (entry-rank head)
    (case head
      [(vhc-core) (some 0)]
      [(header) (some 1)]
      [(data newtype class family prim) (some 2)]
      [(axiom) (some 3)]
      [(extid) (some 4)]
      [(extdecl) (some 5)]
      [(dictsel) (some 6)]
      [(nonrec rec) (some 7)]
      [(rule) (some 8)]
      [(spec) (some 9)]
      [(fexport) (some 10)]
      [(fwrapper) (some 11)]
      [else none]))

  ;; The section of rank, for messages.
  (define (rank-text rank)
    (case rank
      [(0) "the format line"]
      [(1) "the header"]
      [(2) "a declaration"]
      [(3) "an axiom"]
      [(4) "an extid"]
      [(5) "an extdecl"]
      [(6) "a dictsel"]
      [(7) "a binding"]
      [(8) "a rule"]
      [(9) "a spec entry"]
      [(10) "an fexport"]
      [(11) "an fwrapper"]
      [else (error 'rank-text "no such rank" rank)]))

  ;; Reads the entry on line number (2 or more) into acc.
  (define (read-entry! acc rd number)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (peek-head! cur)]
           [rank (entry-rank head)]
           [header (file-acc-header acc)])
      (cond
        [(and (= number 2) (not (eq? head 'header)))
         (fail! cur col (bad-head "the header" head))]
        [(eq? head 'abstract)
         (fail! cur col "an abstract declaration is allowed only in an extdecl")]
        [(not rank) (fail! cur col (bad-head "an entry" head))]
        [(= rank 0) (fail! cur col "the format line must be line 1")]
        [(and (= rank 1) (not (= number 2))) (fail! cur col "the header must be line 2")]
        [(< rank (file-acc-rank acc))
         (fail! cur col (format "~a entry after ~a (§6.1 order)" head
                                (rank-text (file-acc-rank acc))))]
        [(and header (or (= rank 4) (= rank 5)) (not (core:header-externals header)))
         (fail! cur col (format "~a entry, but the header's EXTERNALS is #f" head))]
        [else
         (file-acc-rank-set! acc rank)
         ;; Each entry is stored only once its whole line is read: a
         ;; header with text after it must not turn the EXTERNALS check
         ;; on. try-line's own expect-end! then has nothing to do.
         (case head
           [(header)
            (let ([h (read-header rd)])
              (expect-end! cur)
              (file-acc-header-set! acc (some h)))]
           [(data newtype class family prim axiom)
            (let ([x (read-decl rd)])
              (expect-end! cur)
              (file-acc-decls-set! acc (cons x (file-acc-decls acc))))]
           [(extid)
            (let ([x (read-extid rd)])
              (expect-end! cur)
              (file-acc-extids-set! acc (cons x (file-acc-extids acc))))]
           [(extdecl)
            (let ([x (read-extdecl rd)])
              (expect-end! cur)
              (file-acc-extdecls-set! acc (cons x (file-acc-extdecls acc))))]
           [(dictsel)
            (let ([x (read-dictsel rd)])
              (expect-end! cur)
              (file-acc-dictsels-set! acc (cons x (file-acc-dictsels acc))))]
           [(nonrec rec)
            (let ([x (read-top-bind rd)])
              (expect-end! cur)
              (file-acc-binds-set! acc (cons x (file-acc-binds acc))))]
           [(rule)
            (let ([x (read-rule rd)])
              (expect-end! cur)
              (file-acc-rules-set! acc (cons x (file-acc-rules acc))))]
           [(spec)
            (let ([x (read-spec rd)])
              (expect-end! cur)
              (file-acc-specs-set! acc (cons x (file-acc-specs acc))))]
           [(fexport)
            (let ([x (read-fexport rd)])
              (expect-end! cur)
              (file-acc-fexports-set! acc (cons x (file-acc-fexports acc))))]
           [(fwrapper)
            (let ([x (read-fwrapper rd)])
              (expect-end! cur)
              (file-acc-fwrappers-set! acc (cons x (file-acc-fwrappers acc))))]
           ;; vhc-core never gets here: it fails above.
           [else (error 'read-entry! "no reader for this entry head" head)])])))

  ;;; Files

  ;; The most diags of one file. Reading stops there.
  (define max-diags 20)

  ;; The file of the entries read so far.
  (define (acc->vcore acc header)
    (cf:make-vcore header
                   (reverse (file-acc-decls acc))
                   (reverse (file-acc-extids acc))
                   (reverse (file-acc-extdecls acc))
                   (reverse (file-acc-dictsels acc))
                   (reverse (file-acc-binds acc))
                   (reverse (file-acc-rules acc))
                   (reverse (file-acc-specs acc))
                   (reverse (file-acc-fexports acc))
                   (reverse (file-acc-fwrappers acc))))

  ;; Reads text, the contents of a .vcore file. path is only the file
  ;; name in the diags. Gives two values: the file, only if there is no
  ;; diag (else none), and the diags in line order (at most max-diags).
  (define (read-core-text path text)
    (let ([strings (make-hashtable string-hash string=?)]
          [acc (make-file-acc 0 none '() '() '() '() '() '() '() '() '())])
      ;; The diag of a line, or none.
      (define (line-diag line)
        (cond
          [(text-line-problem line) => some]
          [else
           (let* ([cur (line-cursor path text line)]
                  [rd (make-rd cur strings 0)]
                  [number (text-line-number line)])
             (if (= number 1)
                 (try-line cur (lambda (c) (read-format rd)))
                 (try-line cur (lambda (c) (read-entry! acc rd number)))))]))
      ;; The diags of lines, newest first, after the ones in found.
      (define (loop lines found count)
        (cond
          [(null? lines) found]
          [(>= count max-diags) found]
          [(line-diag (car lines))
           => (lambda (d)
                (if (= (text-line-number (car lines)) 1)
                    (list d)
                    (loop (cdr lines) (cons d found) (+ count 1))))]
          [else (loop (cdr lines) found count)]))
      (let ([lines (split-lines path text)])
        (if (null? lines)
            (values none (list (diag-at path 1 1 "empty file: expected the format line")))
            (let* ([diags (reverse (loop lines '() 0))]
                   [header (file-acc-header acc)])
              (cond
                [(pair? diags) (values none diags)]
                [header (values (some (acc->vcore acc header)) '())]
                [else (values none (list (diag-at path 2 1 "missing the header")))]))))))

  ;; read-core-text on the file at path. Raises on an i/o error and on
  ;; bad UTF-8 (D135).
  (define (read-core-file path)
    (read-core-text path (read-file->string path)))

  ;;; Fragments

  ;; Reads text, one line, with read-x (one of the read-T above, say
  ;; read-ty). Gives the value, or none and one diag. For tests.
  (define (read-fragment read-x text)
    (let* ([cur (string-cursor "<fragment>" text)]
           [rd (make-rd cur (make-hashtable string-hash string=?) 0)]
           [out (box none)]
           [d (try-line cur (lambda (c) (set-box! out (some (read-x rd)))))])
      (if d
          (values none (list d))
          (values (unbox out) '())))))
