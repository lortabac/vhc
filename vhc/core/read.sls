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
    read-co read-role read-extid read-idkind)
  (import (chezscheme)
          (vhc std)
          (vhc core text)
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
  - The helpers that take a reader (field, list-field, read-list,
    read-tail, read-opt) sit outside the readers' recursive group, so
    they stay polymorphic. A helper inside the group would get one type.
  - The readers move the cursor, but their names have no !: read-T
    follows the schema type's name, and the schema test (T06) finds the
    readers by that rule. read-format, the read-X-atom readers and the
    helpers above follow it too.
  - Shape checks (an empty tuple, a range) fail at the ( of the form,
    after it is read.
  |#

  #| Note [Local serials]

  §6.1, Names: in one entry, the k-th l binder printed (0-based) has
  serial k. The NAME of an id, tybndr or cobndr is read with
  read-binder-name, which checks an l serial against the rd's counter
  and moves it on. e binders are not counted. Every other NAME is read
  with read-name, which checks nothing: references are scoping, which
  is Lint 1's job.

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
  ;; and fasl size. To measure in T08.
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
            (mutable binds) (mutable rules) (mutable specs)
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
                [deps (list-field rd head read-dep)]
                [exports (list-field rd head read-export)]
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
                [on (list-field rd head read-string-atom)]
                [off (list-field rd head read-string-atom)])
           (end! rd head)
           (unless (<= 0 level 2) (fail! cur col "the level must be 0, 1 or 2"))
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
                [name (field rd head read-name)])
           (end! rd head)
           (core:make-export ns name))]
        [else (fail! cur col (bad-head "an EXPORT" head))])))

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

  ;; The NAME of a binder: an l serial must be the next one. See Note
  ;; [Local serials].
  (define (read-binder-name rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a NAME")])
      (case head
        [(e) (read-e-fields rd head)]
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

  ;; INFO. Only #f for now: the info forms come with expressions (T03).
  (define (read-info rd)
    (if (take-false! (rd-cur rd))
        none
        (fail-here! (rd-cur rd) "INFO other than #f is not supported yet")))

  (define (read-bndr rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "a BNDR")])
      (case head
        [(id)
         (let* ([name (field rd head read-binder-name)]
                [type (field rd head read-ty)]
                [rep (field rd head read-rep)]
                [info (field rd head read-info)])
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
           (when (core:id? bndr) (fail! cur col "forall needs a tybndr or cobndr"))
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

  ;;; Externals

  ;; The readers below: see Note [One reader per schema type].

  (define (read-extid rd)
    (let* ([cur (rd-cur rd)]
           [col (cursor-col cur)]
           [head (form-head! cur "an extid")])
      (case head
        [(extid)
         (let* ([name (field rd head read-name)]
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

  ;;; Entries

  ;; The section of an entry head, in §6.1's order, or none for a head
  ;; that is no entry. 0 format line, 1 header, 2 declarations, 3
  ;; extid, 4 extdecl, 5 bindings, 6 rules, 7 spec, 8 fexport, 9
  ;; fwrapper.
  (define (entry-rank head)
    (case head
      [(vhc_core) (some 0)]
      [(header) (some 1)]
      [(data newtype class family prim axiom) (some 2)]
      [(extid) (some 3)]
      [(extdecl) (some 4)]
      [(nonrec rec) (some 5)]
      [(rule) (some 6)]
      [(spec) (some 7)]
      [(fexport) (some 8)]
      [(fwrapper) (some 9)]
      [else none]))

  ;; The section of rank, for messages.
  (define (rank-text rank)
    (case rank
      [(0) "the format line"]
      [(1) "the header"]
      [(2) "a declaration"]
      [(3) "an extid"]
      [(4) "an extdecl"]
      [(5) "a binding"]
      [(6) "a rule"]
      [(7) "a spec entry"]
      [(8) "an fexport"]
      [(9) "an fwrapper"]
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
        [(not rank) (fail! cur col (bad-head "an entry" head))]
        [(= rank 0) (fail! cur col "the format line must be line 1")]
        [(and (= rank 1) (not (= number 2))) (fail! cur col "the header must be line 2")]
        [(< rank (file-acc-rank acc))
         (fail! cur col (format "~a entry after ~a (§6.1 order)" head
                                (rank-text (file-acc-rank acc))))]
        [(and header (or (= rank 3) (= rank 4)) (not (core:header-externals header)))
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
           [(extid)
            (let ([x (read-extid rd)])
              (expect-end! cur)
              (file-acc-extids-set! acc (cons x (file-acc-extids acc))))]
           [else (fail! cur col (format "~a entries are not supported yet" head))])])))

  ;;; Files

  ;; The most diags of one file. Reading stops there.
  (define max-diags 20)

  ;; The file of the entries read so far.
  (define (acc->vcore acc header)
    (cf:make-vcore header
                   (reverse (file-acc-decls acc))
                   (reverse (file-acc-extids acc))
                   (reverse (file-acc-extdecls acc))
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
          [acc (make-file-acc 0 none '() '() '() '() '() '() '() '())])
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
