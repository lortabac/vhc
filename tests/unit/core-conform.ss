;;; Schema conformance of the Core reader and printer (spec §6.1). For
;;; every constructor of core.schema.scm the test makes a sample from
;;; the schema alone, reads it, checks each field through the schema's
;;; getter, prints it back, and checks the field count, the list
;;; spelling, the shape rules and the heads each reader takes. So two
;;; swapped fields of the same type fail here, unlike in a round trip.
(import (chezscheme) (tests harness)
        (only (tests unit-util) starts-with? contains?)
        (only (vhc core read) read-fragment)
        (only (vhc core print) print-fragment)
        (only (vhc core text) diag->line format-version)
        (only (tests core-util) term->datum))

;;; Small helpers

;; The strings xs, one after the other.
(define (concat . xs) (apply string-append xs))

;; The strings in xs, with one space between them.
(define (join xs)
  (if (null? xs)
      ""
      (fold-left (lambda (acc x) (concat acc " " x)) (car xs) (cdr xs))))

;; str with every from replaced by to.
(define (replace-all str from to)
  (let ([n (string-length from)])
    (let loop ([i 0] [acc ""])
      (cond
        [(> (+ i n) (string-length str))
         (concat acc (substring str i (string-length str)))]
        [(string=? (substring str i (+ i n)) from) (loop (+ i n) (concat acc to))]
        [else (loop (+ i 1) (concat acc (substring str i (+ i 1))))]))))

;; xs sorted by name.
(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b))) xs))

;; xs without its last item.
(define (but-last xs) (reverse (cdr (reverse xs))))

;; The diag lines of read-x on text, '() when it reads.
(define (diags-of read-x text)
  (let-values ([(v ds) (read-fragment read-x text)])
    (map diag->line ds)))

;; The diag lines of one error at col.
(define (at col message)
  (list (format "<fragment>:1:~a: error: ~a" col message)))

;;; The schema

;; The schema file, as one datum.
(define schema
  (call-with-input-file "build/gen/ychr/ground-types/core.schema.scm" read))

(check-equal! "schema head"
              '(ychr-schema 2 (module core) (library (ychr ground-types core)))
              (list (car schema) (cadr schema) (caddr schema) (cadddr schema)))

;; A type: its name, its T-type? and its constructors.
(define-record-type type-entry (fields name pred cons) (sealed #t))

;; A constructor: name, type name, make (the value itself for a
;; nullary one), predicate, and fields.
(define-record-type con-entry (fields name type make pred fields) (sealed #t))

;; A field: label, kind (as in the schema) and getter.
(define-record-type field-entry (fields label kind get) (sealed #t))

;; Whether kind k is (list K).
(define (list-kind? k) (and (pair? k) (eq? (car k) 'list)))

;; Whether kind k is (scheme:opt K).
(define (opt-kind? k) (and (pair? k) (eq? (car k) 'scheme:opt)))

;; The T of a kind core:T, or #f.
(define (core-type k)
  (and (symbol? k)
       (starts-with? (symbol->string k) "core:")
       (let ([s (symbol->string k)])
         (string->symbol (substring s 5 (string-length s))))))

;; Whether k is a field kind this test knows.
(define (valid-kind? k)
  (cond
    [(memq k '(int string bool scheme:number scheme:bytevector)) #t]
    [(or (list-kind? k) (opt-kind? k)) (valid-kind? (cadr k))]
    [else (and (core-type k) #t)]))

;; (constructor C core__C (scheme MAKE PRED) (field LABEL KIND (scheme GET SET))…)
(define (parse-con type k)
  (let ([fields (map (lambda (f)
                       (unless (valid-kind? (caddr f))
                         (error 'parse-con "unknown field kind" (cadr k) f))
                       (make-field-entry (cadr f) (caddr f) (cadr (cadddr f))))
                     (cddddr k))])
    (make-con-entry (cadr k) type (cadr (cadddr k)) (caddr (cadddr k)) fields)))

;; (type T () (scheme T-type?) CONSTRUCTOR…)
(define types
  (map (lambda (t)
         (make-type-entry (cadr t) (cadr (cadddr t))
                          (map (lambda (k) (parse-con (cadr t) k)) (cddddr t))))
       (filter (lambda (x) (and (pair? x) (eq? (car x) 'type))) (cddr schema))))

;; Every constructor, in schema order.
(define all-cons (apply append (map type-entry-cons types)))

;; Constructor name to its con-entry.
(define con-table (make-eq-hashtable))

(for-each (lambda (e) (hashtable-set! con-table (con-entry-name e) e)) all-cons)

(check-equal! "constructor names are unique" (length all-cons)
              (hashtable-size con-table))

;; Floors, so the loops below can't run on nothing. The count is
;; pinned: change it with vhc/chr/core.chr.
(check-equal! "every type has a constructor" '()
              (map type-entry-name
                   (filter (lambda (t) (null? (type-entry-cons t))) types)))

(check-equal! "constructor count" 148 (length all-cons))

;; The con-entry of c.
(define (con-named c)
  (or (hashtable-ref con-table c #f) (error 'con-named "no such constructor" c)))

;; The type-entry of t.
(define (type-named t)
  (or (find (lambda (x) (eq? (type-entry-name x) t)) types)
      (error 'type-named "no such type" t)))

;; Whether e has no fields.
(define (nullary? e) (null? (con-entry-fields e)))

;;; The generated names, through eval

;; The names of the generated library, the readers and the printers.
(define env
  (environment '(prefix (ychr ground-types core) core:)
               '(vhc core read) '(vhc core print)))

;; The value of sym in env.
(define (ref sym) (eval sym env))

;; core:sym.
(define (core-symbol sym) (string->symbol (concat "core:" (symbol->string sym))))

;; The value of core:sym in env.
(define (ref-core sym) (ref (core-symbol sym)))

;; read-T or print-T: see Note [One reader per schema type] in (vhc core read).
(define (hook prefix t)
  (string->symbol
   (concat prefix "-" (list->string (map (lambda (ch) (if (char=? ch #\_) #\- ch))
                                      (string->list (symbol->string t)))))))

;; The exports of lib that start with prefix, but the ones in api.
(define (exported-hooks lib prefix api)
  (sort-symbols
   (filter (lambda (s) (and (starts-with? (symbol->string s) prefix) (not (memq s api))))
           (environment-symbols (environment lib)))))

(check-equal! "one reader per schema type, and no other"
              (sort-symbols (map (lambda (t) (hook "read" (type-entry-name t))) types))
              (exported-hooks '(vhc core read) "read-"
                              '(read-core-text read-core-file read-fragment)))

(check-equal! "one printer per schema type, and no other"
              (sort-symbols (map (lambda (t) (hook "print" (type-entry-name t))) types))
              (exported-hooks '(vhc core print) "print-" '(print-vcore print-fragment)))

;;; The shape rules

#| Note [Shape-rule overrides]

The generator below makes a sample from the schema alone. Most of
§6.1's shape rules would reject the plain sample, so this table says
what to put there instead. A row is (C LABEL GOOD BAD …):

- GOOD is the rule used for field LABEL of C, at any depth, or
  default (no rule: the row is there for its BADs).
- Each BAD is (MESSAGE (LABEL RULE) …): a sample of C (the
  constructor under test) with these rules, which the reader must
  reject with one diag that contains MESSAGE. So each row is tied to
  a real check in the reader, and a BAD can't pass for some other
  reason.

Rules: (= DATUM); (some) and (none) for an opt; (at-least N) for a
list (N items when nested, 2 at the top); (count N), exactly N items;
(each C2), the items built with C2; (con C2 (LABEL RULE) …), a value
built with C2 and these rules; (binder), (l OCC k) with k the next
serial; (bad-serial), k + 1; (l-name), an l name with any serial.

Type defaults, for a value that is not the constructor under test:
a type with nullary constructors cycles through them; bndr uses
tybndr, which is fine in every binder spot but BRANCH cvs and case
and let binders (rows below); any other type uses its first
constructor (for name, e: fine where an e name is needed). Nested
lists are empty, nested opts #f, nested bools #f.

Each row's comment is its clause of §6.1. Not here, as they are
entry-level checks out of reach of read-T: the e name of a top-level
binder, section order, EXTERNALS. They are in core-read.ss. Review
must compare this table with §6.1's shape rule sentence by hand: the
test can't tell that a rule is missing.

A new constructor in vhc/chr/core.chr needs no edit here, unless it
has a shape rule (a row here) or a spliced tail (the spliced list
below). These two tables are the only hand-kept parts of the test.
|#

(define shape-rules
  `(;; The format line: (vhc-core 2).
    (vhc-core version (= ,format-version)
              ("unsupported format version" (version (= ,(+ format-version 1)))))
    ;; LEVEL is 0, 1 or 2.
    (flags level (= 2)
           ("the level must be 0, 1 or 2" (level (= 3)))
           ("the level must be 0, 1 or 2" (level (= -1))))
    ;; ON and OFF are strictly ascending, and no flag is in both.
    (flags on default ("the ON flags must be strictly ascending" (on (= ("b" "a")))))
    (flags off default
           ("the OFF flags must be strictly ascending" (off (= ("a" "a"))))
           ("the flag a is both ON and OFF" (on (= ("a"))) (off (= ("a")))))
    ;; The DEPs are strictly ascending by (unit, module).
    (header deps default
            ("the DEPs must be strictly ascending by (unit, module)"
             (deps (= ((dep "u" "b") (dep "u" "a"))))))
    ;; The EXPORTs are strictly ascending by (unit, module, occ, ns),
    ;; and an EXPORT's NAME is an e name. The plain sample's occs are
    ;; "s7" before "s10", which is out of order, so set them.
    (header exports
            (= ((export nsvar (e "u" "m" "a")) (export nsvar (e "u" "m" "b"))))
            ("the EXPORTs must be strictly ascending by (unit, module, occ, ns)"
             (exports (= ((export nsdata (e "u" "m" "a"))
                          (export nsvar (e "u" "m" "a")))))))
    (export name default ("an EXPORT NAME must be an e name" (name (l-name))))
    ;; A num's REP is int … word64, float or double; its value fits.
    (num rep (= int64)
         ("num needs an int, word, float or double REP" (rep (= lifted)))
         ("num value out of range for int8" (rep (= int8)) (value (= 128)))
         ("num value out of range for int8" (rep (= int8)) (value (= -129)))
         ("num value out of range for word8" (rep (= word8)) (value (= -1)))
         ("num value for int64 must be an integer" (value (= 1/2))))
    ;; An info is never (info #f nounf).
    (info pragma (some)
          ("(info #f nounf) is not canonical" (pragma (none)) (unfolding (= nounf))))
    ;; A pragma is never (pragma nopragma always #f funlike).
    (pragma spec (= inline)
            ("the default pragma is not canonical"
             (spec (= nopragma)) (act (= always)) (sat (none)) (match (= funlike))))
    ;; app has at least one argument and its head is not an app.
    (app args (at-least 1) ("app needs at least one argument" (args (count 0))))
    (app fn default
         ("the head of an app must not be an app" (fn (con app (args (count 1))))))
    ;; lam has at least one binder and its body is not a lam.
    (lam bndrs (at-least 1) ("lam needs at least one binder" (bndrs (count 0))))
    (lam body default
         ("the body of a lam must not be a lam" (body (con lam (bndrs (count 1))))))
    ;; tuple and sum are not empty; a rec has at least one def.
    (tuple reps (at-least 1) ("tuple needs at least one REP" (reps (count 0))))
    (sum reps (at-least 1) ("sum needs at least one REP" (reps (count 0))))
    (rec defs (at-least 1) ("rec needs at least one def" (defs (count 0))))
    ;; A forall binder is a tybndr or cobndr.
    (forall bndr default ("forall needs a tybndr or cobndr" (bndr (con id))))
    ;; tnum and bignat are >= 0; tchar and char are in 0..#x10FFFF.
    (tnum value default ("tnum needs N >= 0" (value (= -1))))
    (bignat value default ("bignat needs N >= 0" (value (= -1))))
    (tchar code default
           ("tchar needs a code in 0..#x10ffff" (code (= #x110000)))
           ("tchar needs a code in 0..#x10ffff" (code (= -1))))
    (char code default
          ("char needs a code in 0..#x10ffff" (code (= #x110000)))
          ("char needs a code in 0..#x10ffff" (code (= -1))))
    ;; A TCB binder is a tybndr.
    (tcb bndr default ("a TCB needs a tybndr" (bndr (con cobndr))))
    ;; A CON's existential binders are tybndrs or cobndrs; TAG >= 1.
    (con ex default ("a con's ex binders must be tybndrs or cobndrs" (ex (each id))))
    (con tag default ("a con's TAG must be >= 1" (tag (= 0))))
    ;; A BRANCH's first two binder lists are tybndrs, its third
    ;; cobndrs, its indices >= 0.
    (branch tvs default ("a branch's tvs must be tybndrs" (tvs (each cobndr))))
    (branch eta_tvs default
            ("a branch's eta tvs must be tybndrs" (eta_tvs (each cobndr))))
    (branch cvs (each cobndr) ("a branch's cvs must be cobndrs" (cvs (each tybndr))))
    (branch incomps default ("a branch's incomps must be >= 0" (incomps (= (-1)))))
    ;; A class's NSC is in 0..the CON's fields; a unary one's CON has
    ;; one field and no wrapper.
    (class nsc (= 1)
           ("NSC must be in 0..N" (nsc (= 2)))
           ("NSC must be in 0..N" (nsc (= -1))))
    (class con (con con (fields (at-least 1)) (wrapper (none)))
           ("a unary class needs a CON of one field and no wrapper"
            (unary (= #t)) (con (con con (fields (count 2)) (wrapper (none)))))
           ("a unary class needs a CON of one field and no wrapper"
            (unary (= #t)) (con (con con (fields (count 1)) (wrapper (some))))))
    ;; A case binder is an id or a cobndr, a local let binder an id.
    (case bndr (con id) ("a case binder must be an id or a cobndr" (bndr (con tybndr))))
    (nonrec bndr (con id) ("a let binder must be an id" (bndr (con cobndr))))
    (def bndr (con id) ("a let binder must be an id" (bndr (con tybndr))))
    ;; A dictsel's N is >= 0.
    (dictsel index default ("a dictsel N must be >= 0" (index (= -1))))
    ;; An fexport's CONV is ccall or capi.
    (fexport conv (= ccall) ("an fexport CONV must be ccall or capi" (conv (= primcall))))
    ;; Names: every local binder is an l name, the k-th has serial k.
    (id name (binder)
        ("a local binder must be an l name" (name (con e)))
        ("serial 1, expected 0" (name (bad-serial))))
    (tybndr name (binder)
            ("a local binder must be an l name" (name (con e)))
            ("serial 1, expected 0" (name (bad-serial))))
    (cobndr name (binder)
            ("a local binder must be an l name" (name (con e)))
            ("serial 1, expected 0" (name (bad-serial))))
    ;; Names: these are e names.
    (data name default ("a declaration NAME must be an e name" (name (l-name))))
    (newtype name default ("a declaration NAME must be an e name" (name (l-name))))
    (newtype axiom default
             ("the AXIOM of a newtype must be an e name" (axiom (l-name))))
    (class name default ("a declaration NAME must be an e name" (name (l-name))))
    (family name default ("a declaration NAME must be an e name" (name (l-name))))
    (prim name default ("a declaration NAME must be an e name" (name (l-name))))
    (abstract name default ("a declaration NAME must be an e name" (name (l-name))))
    (axiom name default ("a declaration NAME must be an e name" (name (l-name))))
    (axiom tycon default ("the tycon of an axiom must be an e name" (tycon (l-name))))
    (con name default ("a con NAME must be an e name" (name (l-name))))
    (con worker default ("a WORKER must be an e name" (worker (l-name))))
    (con wrapper default ("a WRAPPER must be an e name" (wrapper (l-name))))
    (rule head default ("the HEAD of a rule must be an e name" (head (l-name))))
    (spec head default ("the HEAD of a spec must be an e name" (head (l-name))))
    (spec name default ("a spec NAME must be an e name" (name (l-name))))
    (extid name default ("an extid NAME must be an e name" (name (l-name))))
    (dictsel name default ("a dictsel NAME must be an e name" (name (l-name))))
    (dictsel cls default ("a dictsel CLASS must be an e name" (cls (l-name))))
    (fexport name default ("an fexport NAME must be an e name" (name (l-name))))))

;; The rows and BAD rules whose LABEL is no field of their C. A renamed
;; field would make its rule silently do nothing.
(define (stray-labels)
  (let loop ([rows shape-rules] [acc '()])
    (if (null? rows)
        (reverse acc)
        (let* ([row (car rows)]
               [labels (map field-entry-label (con-entry-fields (con-named (car row))))]
               [used (cons (cadr row)
                           (apply append (map (lambda (bad) (map car (cdr bad)))
                                              (cdddr row))))])
          (loop (cdr rows)
                (append (reverse (map (lambda (l) (list (car row) l))
                                      (filter (lambda (l) (not (memq l labels))) used)))
                        acc))))))

(check-equal! "every table LABEL is a field of its C" '() (stray-labels))

;; More samples to read and print: (C (LABEL RULE) …).
(define extra-samples
  '(;; A rational num.
    (num (rep (= double)) (value (= -1/3)))))

;; Type defaults: see Note [Shape-rule overrides].
(define type-defaults '((bndr . tybndr)))

;; The constructors whose last field is spliced: see Note [Spliced
;; lists] in vhc/chr/core.chr. A copy of core-schema.ss's list, which is the
;; one pinned to §6.1's text.
(define spliced '(tuple sum tcon tprom app rec))

;; The GOOD rule of field label of c, or #f.
(define (table-rule c label)
  (let ([row (find (lambda (r) (and (eq? (car r) c) (eq? (cadr r) label)
                                    (not (eq? (caddr r) 'default))))
                   shape-rules)])
    (and row (caddr row))))

;;; The generator

;; The state of one sample: the next markers, the next serial, the
;; cycle count of each type, and whether the bools are flipped.
(define-record-type gen
  (fields flip? (mutable int) (mutable str) (mutable byte) (mutable serial) cycles)
  (sealed #t))

;; A fresh state: markers from 1, serials from 0.
(define (new-gen flip?) (make-gen flip? 1 1 1 0 (make-eq-hashtable)))

;; The int markers stay in 1..999, so they pass every range rule.
(define (next-int! g)
  (let ([n (gen-int g)])
    (assert (< n 1000))
    (gen-int-set! g (+ n 1))
    n))

;; "s1", "s2", …: plain ASCII, so no escapes.
(define (next-string! g)
  (let ([n (gen-str g)])
    (gen-str-set! g (+ n 1))
    (format "s~a" n)))

;; A bytevector of two new bytes.
(define (next-bytes! g)
  (let ([n (gen-byte g)])
    (gen-byte-set! g (+ n 2))
    (u8-list->bytevector (list n (+ n 1)))))

;; The constructor of a nested value of type t.
(define (default-con! g t)
  (let ([nullary (filter nullary? (type-entry-cons (type-named t)))])
    (cond
      [(assq t type-defaults) => cdr]
      [(pair? nullary)
       (let ([n (hashtable-ref (gen-cycles g) t 0)])
         (hashtable-set! (gen-cycles g) t (+ n 1))
         (con-entry-name (list-ref nullary (mod n (length nullary)))))]
      [else (con-entry-name (car (type-entry-cons (type-named t))))])))

;; The datum of a c, its fields at depth (0: c is under test), with
;; rules sub (LABEL RULE) on top of the table. Serials must follow the
;; text order, so the fields are made left to right, never with map
;; (whose order Chez doesn't fix).
(define (gen-con! g c depth sub)
  (let ([e (con-named c)])
    (if (nullary? e)
        c
        (let loop ([fs (con-entry-fields e)] [i 0] [acc '()])
          (if (null? fs)
              (cons c (reverse acc))
              (let* ([f (car fs)]
                     [label (field-entry-label f)]
                     [kind (field-entry-kind f)]
                     [rule (cond
                             [(assq label sub) => cadr]
                             [else (table-rule c label)])]
                     [d (if (and (eq? kind 'bool) (not rule) (= depth 0))
                            (not (eq? (even? i) (gen-flip? g)))
                            (gen-value! g kind depth rule))])
                (loop (cdr fs) (if (eq? kind 'bool) (+ i 1) i) (cons d acc))))))))

;; The datum of a field of kind at depth, with rule or #f.
(define (gen-value! g kind depth rule)
  (let ([top? (= depth 0)])
    (cond
      [rule (gen-rule! g kind depth rule)]
      [(memq kind '(int scheme:number)) (next-int! g)]
      [(eq? kind 'string) (next-string! g)]
      [(eq? kind 'bool) #f]
      [(eq? kind 'scheme:bytevector) (next-bytes! g)]
      [(list-kind? kind) (gen-items! g (cadr kind) depth (if top? 2 0) #f)]
      [(opt-kind? kind) (and top? (gen-value! g (cadr kind) depth #f))]
      [else (gen-con! g (default-con! g (core-type kind)) (+ depth 1) '())])))

;; The datum of a field of kind at depth, made by rule (see the Note).
(define (gen-rule! g kind depth rule)
  (let ([top? (= depth 0)])
    (case (car rule)
      [(=) (cadr rule)]
      [(some) (gen-value! g (cadr kind) depth #f)]
      [(none) #f]
      [(at-least)
       (gen-items! g (cadr kind) depth (if top? (max 2 (cadr rule)) (cadr rule)) #f)]
      [(count) (gen-items! g (cadr kind) depth (cadr rule) #f)]
      [(each) (gen-items! g (cadr kind) depth (if top? 2 0) (cadr rule))]
      [(con) (gen-con! g (cadr rule) (+ depth 1) (cddr rule))]
      [(binder)
       (let* ([occ (next-string! g)] [k (gen-serial g)])
         (gen-serial-set! g (+ k 1))
         (list 'l occ k))]
      [(bad-serial) (list 'l (next-string! g) (+ (gen-serial g) 1))]
      [(l-name) (let* ([occ (next-string! g)] [n (next-int! g)]) (list 'l occ n))]
      [else (error 'gen-rule! "unknown rule" rule)])))

;; n items of kind, in order, built with constructor c (or #f).
(define (gen-items! g kind depth n c)
  (let loop ([i 0] [acc '()])
    (if (= i n)
        (reverse acc)
        (loop (+ i 1)
              (cons (if c (gen-con! g c (+ depth 1) '()) (gen-value! g kind depth #f))
                    acc)))))

;;; Text and values, without the reader and the printer

;; The canonical text of datum d of kind.
(define (render kind d)
  (cond
    [(memq kind '(int scheme:number)) (number->string d)]
    [(eq? kind 'string)
     (assert (not (or (memv #\" (string->list d)) (memv #\\ (string->list d)))))
     (concat "\"" d "\"")]
    [(eq? kind 'bool) (if d "#t" "#f")]
    [(eq? kind 'scheme:bytevector)
     (concat "#vu8(" (join (map number->string (bytevector->u8-list d))) ")")]
    [(list-kind? kind)
     (concat "(" (join (map (lambda (x) (render (cadr kind) x)) d)) ")")]
    [(opt-kind? kind) (if d (render (cadr kind) d) "#f")]
    [(symbol? d) (symbol->string d)]
    [else (render-form (car d) (field-texts (car d) (cdr d) #f))]))

;; The texts of every field of c but the last, from ds.
(define (fixed-texts c ds)
  (map (lambda (f d) (render (field-entry-kind f) d))
       (but-last (con-entry-fields (con-named c))) (but-last ds)))

;; (C PART …).
(define (render-form c parts)
  (concat "(" (symbol->string c)
          (apply concat (map (lambda (p) (concat " " p)) parts))
          ")"))

;; The texts of c's fields ds, one per field, but a spliced tail gives
;; one per item. swap? spells the last list field the other way.
(define (field-texts c ds swap?)
  (let* ([fs (con-entry-fields (con-named c))]
         [last-f (car (last-pair fs))]
         [kind (field-entry-kind last-f)]
         [last-d (car (last-pair ds))]
         [fixed (fixed-texts c ds)])
    (append fixed
            (if (and (list-kind? kind) (not (eq? (and (memq c spliced) #t) swap?)))
                (map (lambda (x) (render (cadr kind) x)) last-d)
                (list (render kind last-d))))))

;; The value of datum d of kind, made with the schema's constructors.
(define (build kind d)
  (cond
    [(list-kind? kind) (map (lambda (x) (build (cadr kind) x)) d)]
    [(opt-kind? kind) (and d (build (cadr kind) d))]
    [(core-type kind)
     (let ([e (con-named (if (symbol? d) d (car d)))])
       (if (symbol? d)
           (ref-core (con-entry-make e))
           (apply (ref-core (con-entry-make e))
                  (map (lambda (f x) (build (field-entry-kind f) x))
                       (con-entry-fields e) (cdr d)))))]
    [else d]))

;;; Checks per constructor

;; The kind of a value of e: core:T.
(define (kind-of e) (core-symbol (con-entry-type e)))

;; read-T of e's type.
(define (reader-of e) (ref (hook "read" (con-entry-type e))))

;; print-T of e's type.
(define (printer-of e) (ref (hook "print" (con-entry-type e))))

;; (LABEL DATUM) for each field of e.
(define (labelled e ds)
  (map (lambda (f d) (list (field-entry-label f) d)) (con-entry-fields e) ds))

;; Reads datum d of constructor e: no diag, the predicates, each field
;; through its getter, and the print of what was read and of what
;; build makes.
(define (check-sample! name e d)
  (let ([text (render (kind-of e) d)]
        [t (type-named (con-entry-type e))])
    (let-values ([(v ds) (read-fragment (reader-of e) text)])
      (check-equal! (concat name ": read") '() (map diag->line ds))
      (when v
        (check! (concat name ": predicates")
                (and ((ref-core (type-entry-pred t)) v)
                     (if (nullary? e)
                         (eq? v (ref-core (con-entry-make e)))
                         ((ref-core (con-entry-pred e)) v))))
        (unless (nullary? e)
          (check-equal! (concat name ": fields") (labelled e (cdr d))
                        (map (lambda (f)
                               (list (field-entry-label f)
                                     (term->datum ((ref-core (field-entry-get f)) v))))
                             (con-entry-fields e))))
        (check-equal! (concat name ": print") text (print-fragment (printer-of e) v))))
    (check-equal! (concat name ": print built") text
                  (print-fragment (printer-of e) (build (kind-of e) d)))))

;; The pairs of same-kind fields of e with the same datum in ds. They
;; would hide a swap.
(define (collisions e ds)
  (let loop ([xs (map cons (con-entry-fields e) ds)] [acc '()])
    (if (null? xs)
        (reverse acc)
        (loop (cdr xs)
              (append (reverse
                       (map (lambda (y) (list (field-entry-label (caar xs))
                                              (field-entry-label (car y))))
                            (filter (lambda (y)
                                      (and (equal? (field-entry-kind (car y))
                                                   (field-entry-kind (caar xs)))
                                           (equal? (cdr y) (cdar xs))))
                                    (cdr xs))))
                      acc)))))

;; Checks dropping a field, adding one, and the other list spelling,
;; on d (a compound sample of e).
(define (check-counts! e d)
  (let* ([c (con-entry-name e)]
         [read-x (reader-of e)]
         [fs (con-entry-fields e)]
         [last-kind (field-entry-kind (car (last-pair fs)))]
         [parts (field-texts c (cdr d) #f)]
         [fixed (fixed-texts c (cdr d))]
         [name (symbol->string c)])
    (cond
      [(memq c spliced)
       ;; With a fixed field to drop, the diag is exact. tuple, sum and
       ;; rec have none: (tuple) gives their own non-empty message.
       (if (null? fixed)
           (check! (concat name ": drop the tail")
                   (pair? (diags-of read-x (render-form c '()))))
           (let ([drop (render-form c (but-last fixed))])
             (check-equal! (concat name ": drop the tail and a field")
                           (at (string-length drop) (format "too few fields in ~a" c))
                           (diags-of read-x drop))))
       ;; A tail takes any count, so one more item must read.
       (let ([label (field-entry-label (car (last-pair fs)))])
         (check-sample! (concat name " (3 items)") e
                        (gen-con! (new-gen #f) c 0 (list (list label '(count 3))))))]
      [else
       (let ([drop (render-form c fixed)]
             [text (render-form c parts)])
         (check-equal! (concat name ": drop a field")
                       (at (string-length drop) (format "too few fields in ~a" c))
                       (diags-of read-x drop))
         (check-equal! (concat name ": extra field")
                       (at (+ (string-length text) 1)
                           (format "too many fields in ~a" c))
                       (diags-of read-x
                                 (render-form c (append parts (last-pair parts))))))])
    (when (list-kind? last-kind)
      (check! (concat name ": other list spelling")
              (pair? (diags-of read-x (render-form c (field-texts c (cdr d) #t))))))))

;; All the checks of constructor e, on its samples.
(define (check-constructor! e)
  (let* ([c (con-entry-name e)]
         [name (symbol->string c)]
         [bools? (exists (lambda (f) (eq? (field-entry-kind f) 'bool))
                         (con-entry-fields e))]
         [d (gen-con! (new-gen #f) c 0 '())])
    (check-sample! name e d)
    (when bools?
      (check-sample! (concat name " B") e (gen-con! (new-gen #t) c 0 '())))
    (unless (nullary? e)
      (check-equal! (concat name ": same-kind fields differ") '() (collisions e (cdr d)))
      (check-counts! e d))))

;; Runs thunk; a crash is one FAIL named name, so the rest still runs.
(define (guarded! name thunk)
  (guard (x [else (check! (concat name ": crashed")
                          (if (condition? x)
                              (call-with-string-output-port
                               (lambda (p) (display-condition x p)))
                              x))])
    (thunk)))

(for-each (lambda (e)
            (guarded! (symbol->string (con-entry-name e))
                      (lambda () (check-constructor! e))))
          all-cons)

(for-each (lambda (s)
            (guarded! "extra sample"
                      (lambda ()
                        (check-sample! (format "~a ~s" (car s) (cdr s))
                                       (con-named (car s))
                                       (gen-con! (new-gen #f) (car s) 0 (cdr s))))))
          extra-samples)

;;; The BAD rows

(for-each
 (lambda (row)
   (let ([e (con-named (car row))])
     (for-each
      (lambda (bad)
        (let ([name (format "~a ~a: rejects ~s" (car row) (cadr row) (cdr bad))])
          (guarded! name
                    (lambda ()
                      (let* ([text (render (kind-of e)
                                           (gen-con! (new-gen #f) (car row) 0 (cdr bad)))]
                             [ds (diags-of (reader-of e) text)])
                        ;; On a FAIL, the diags show.
                        (check! name (if (and (= (length ds) 1)
                                              (contains? (car ds) (car bad)))
                                         #t
                                         ds)))))))
      (cdddr row))))
 shape-rules)

;;; Heads: each reader takes its type's constructors and no other

;; Every constructor name.
(define heads (map con-entry-name all-cons))

(check! "nohead is no constructor" (not (memq 'nohead heads)))

;; The heads that read-T gets wrong, with the diags it gives. nohead
;; is no constructor. A head h is right when (h) gives the diag of
;; (nohead) with h in it, unless h is a compound constructor of the
;; type; and the bare h gives the diag of nohead with h in it, unless
;; h is a nullary constructor, which must read.
(define (wrong-heads t)
  (let* ([read-x (ref (hook "read" (type-entry-name t)))]
         [form-diag (diags-of read-x "(nohead)")]
         [bare-diag (diags-of read-x "nohead")]
         [own (map con-entry-name (type-entry-cons t))])
    (define (like diag h)
      (map (lambda (s) (replace-all s "nohead" (symbol->string h))) diag))
    (filter (lambda (x) x)
            (map (lambda (h)
                   (let* ([e (con-named h)]
                          [own-compound? (and (memq h own) (not (nullary? e)))]
                          [own-nullary? (and (memq h own) (nullary? e))]
                          [form (diags-of read-x (concat "(" (symbol->string h) ")"))]
                          [bare (diags-of read-x (symbol->string h))])
                     (cond
                       [(not (eq? own-compound? (not (equal? form (like form-diag h)))))
                        (list 'form h form)]
                       [(if own-nullary?
                            (pair? bare)
                            (not (equal? bare (like bare-diag h))))
                        (list 'bare h bare)]
                       [else #f])))
                 heads))))

;; What is wrong with the diag of read-T on (nohead) (form? #t) or on
;; nohead, the templates of wrong-heads, or #f. A template is one
;; error at column 1, "expected WHAT, found nohead" when T has a
;; constructor of that shape, else "expected WHAT". Without this, a
;; reader that takes any head would give '() for every head and pass.
;; read-format! gives the format line message for any wrong head.
(define (template-problem t form?)
  (let* ([read-x (ref (hook "read" (type-entry-name t)))]
         [ds (diags-of read-x (if form? "(nohead)" "nohead"))]
         [has? (exists (lambda (e) (eq? form? (not (nullary? e)))) (type-entry-cons t))])
    (cond
      [(not (= (length ds) 1)) (list form? ds)]
      [(and form? (eq? (type-entry-name t) 'format))
       (if (contains? (car ds) "error: expected the format line") #f (list form? ds))]
      [(and (starts-with? (car ds) "<fragment>:1:1: error: expected ")
            (eq? has? (contains? (car ds) ", found nohead")))
       #f]
      [else (list form? ds)])))

(for-each (lambda (t)
            (check-equal! (format "~a: the head templates" (type-entry-name t)) '()
                          (filter (lambda (x) x)
                                  (list (template-problem t #t)
                                        (template-problem t #f)))))
          types)

(for-each (lambda (t)
            (check-equal! (format "~a: the heads read-~a takes" (type-entry-name t)
                                  (type-entry-name t))
                          '() (wrong-heads t)))
          types)
