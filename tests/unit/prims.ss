;;; Tests for checker/prims/chez.scm: names are Chez exports,
;;; left-out names have no type, counts match Chez, some chosen types,
;;; and every trusted name in the checked code has a type.
(import (chezscheme) (tests harness) (tests unit-util) (tests front-end)
        (vhc std) (vhc match)
        (checker sigs)
        (checker dump)
        (prefix (checker driver) driver:)
        (prefix (ychr ground-types ty) ty:)
        (prefix (ychr ground-types sx) sx:)
        (only (ychr runtime) make-var deep-deref)
        (only (ychr generated checker) checker checker:ty_text_of/2))

;;; Helpers

(define session (checker))

;; t printed as in messages.
(define (text t)
  (let ([out (make-var session)])
    (checker:ty_text_of/2 session t out)
    (deep-deref out)))

(define tables (load-sig-tables "checker/prims"))   ; raises on a name twice
(define chez (sigs-for-library tables '(chezscheme)))

(define chez-names (sig-table-names chez))
(define chez-specials (sig-table-specials chez))
(define exports (library-exports '(chezscheme)))

(define (in-table? n)
  (or (some? (memq n chez-names)) (some? (memq n chez-specials))))

;; The texts of the types of name, or 'missing when it has no entry.
(define (texts name)
  (let ([sigs (sig-table-ref chez name)])
    (if sigs (map text sigs) 'missing)))

;;; Names

(check! "chez: the table is there" (some? chez))

(check-equal! "chez: names not exported" '()
              (filter (lambda (n) (not (some? (memq n exports))))
                      (append chez-names chez-specials)))

(define excluded
  '(set-car! set-cdr! append! reverse! sort! merge! remq! remv! remove!
    subst! substq! substv! call/cc call-with-current-continuation call/1cc
    dynamic-wind r6rs:dynamic-wind eval r6rs:eval interpret compile
    with-exception-handler raise-continuable letrec* get-line get-char
    lookahead-char read read-char peek-char get-string-all get-u8 get-datum
    cons* list* assertion-violation errorf warning warningf
    syntax-violation fprintf make-record-type-descriptor record-constructor
    record? r6rs:record? list? string? symbol? number? char? boolean?
    procedure? vector? box? hashtable?))

(check-equal! "excluded: not Chez exports" '()
              (filter (lambda (n) (not (some? (memq n exports)))) excluded))
(check-equal! "excluded names have no type" '() (filter in-table? excluded))

;; Every signature of make-vector and make-list has a fill.
(for-each
 (lambda (name)
   (check-equal! (format "~a: always with a fill" name) '(2)
                 (let ([sigs (sig-table-ref chez name)])
                   (if sigs
                       (map (lambda (t) (match t [(ty:t_fun args _ _) (length args)]))
                            sigs)
                       'missing))))
 '(make-vector make-list))

;;; Counts against Chez

;; Strings "name/count" for the counts of name that Chez refuses, as
;; "name/param" for a bad parameter.
(define (bad-counts name)
  (let ([p (eval name (environment '(chezscheme)))]
        [sigs (sig-table-ref chez name)])
    (define mask (procedure-arity-mask p))
    (define (takes? n) (bitwise-bit-set? mask n))
    (define (bad-of t)
      (match t
        [(ty:t_fun args rest _)
         (let ([n (length args)])
           (match rest
             [(ty:t_no_rest) (if (takes? n) '() (list (format "~a/~a" name n)))]
             [(ty:t_rest _)
              (map (lambda (m) (format "~a/~a" name m))
                   (filter (lambda (m) (not (takes? m)))
                           (list n (+ n 1) (+ n 2))))]))]
        [(ty:t_parameter _)
         (if (and (procedure? p) (takes? 0) (takes? 1)) '() (list (format "~a/param" name)))]
        [else (list (format "~a/?" name))]))
    (apply append (map bad-of sigs))))

(check-equal! "chez: counts Chez refuses" '()
              (apply append (map bad-counts chez-names)))

;; Every r6rs:X that Chez exports with X in the table is in the table.
(define (r6rs-twin n)
  (let ([s (symbol->string n)])
    (and (> (string-length s) 5)
         (string=? (substring s 0 5) "r6rs:")
         (string->symbol (substring s 5 (string-length s))))))

(check-equal! "r6rs: twins missing from the table" '()
              (filter (lambda (n)
                        (let ([x (r6rs-twin n)])
                          (and x (in-table? x) (not (in-table? n)))))
                      exports))

;;; Types that are a choice

(check-equal! "hashtable-ref" '("hashtable(α, β) α β → β") (texts 'hashtable-ref))
(check-equal! "assq" '("α list(pair(α, β)) → opt(pair(α, β))") (texts 'assq))
(check-equal! "sort" '("(α α → bool) list(α) → list(α)") (texts 'sort))
(check-equal! "string->number"
              '("string → opt(number)" "string number → opt(number)")
              (texts 'string->number))
(check-equal! "exit" '("() → α" "number → α") (texts 'exit))
(check-equal! "current-output-port" '("parameter(textual_port)")
              (texts 'current-output-port))
(check-equal! "command-line" '("parameter(list(string))") (texts 'command-line))
(check-equal! "make-parameter" '("α → parameter(α)") (texts 'make-parameter))
(check-equal! "make-vector" '("number α → vector(α)") (texts 'make-vector))
(check-equal! "fold-left"
              '("(α β → α) α list(β) → α" "(α β γ → α) α list(β) list(γ) → α")
              (texts 'fold-left))
(check-equal! "fold-right"
              '("(α β → β) β list(α) → β" "(α β γ → γ) γ list(α) list(β) → γ")
              (texts 'fold-right))
(check-equal! "=" '("number number number* → bool") (texts '=))
(check-equal! "condition-irritants" '("condition → list(any)")
              (texts 'condition-irritants))
(check-equal! "hashtable-entries" '("hashtable(α, β) → values(vector(α), vector(β))")
              (texts 'hashtable-entries))
(check-equal! "u8-list->bytevector" '("list(number) → bytevector")
              (texts 'u8-list->bytevector))
(check-equal! "denominator" '("number → number") (texts 'denominator))
(check-equal! "open-string-output-port"
              '("() → values(textual_port, (() → string))")
              (texts 'open-string-output-port))

;;; Coverage: every trusted name of the checked set has a type

(define roots (map car (library-directories)))
;; All of vhc: the typed part and the runtime (checked --no-types,
;; below).
(define dirs '("checker" "tests/sample" "vhc" "tests/checker/pass"))

(define files (apply append (map driver:sls-files-under dirs)))

;; The runtime is checked --no-types, as make check does: it may use
;; parent (Note [Record clauses] in (checker ast)).
(define (runtime-file? path) (starts-with? path "vhc/runtime/"))

(define-values (typed-units typed-diags)
  (driver:front-end roots "build/gen"
                    (filter (lambda (p) (not (runtime-file? p))) files)))

(define-values (runtime-units runtime-diags)
  (driver:front-end/stats roots "build/gen" (filter runtime-file? files)
                          #t none))   ; untyped?, no stats

(define units (append typed-units runtime-units))
(define diags (append typed-diags runtime-diags))

(check-equal! "coverage: no error diags" '()
              (diag-lines (filter driver:error-diag? diags)))
(check! "coverage: every unit has an AST"
        (for-all (lambda (u) (some? (driver:unit-lib u))) units))
(check! "coverage: enough units" (>= (length units) 20))

;; The origin term of the datum o, or #f if it is not a trusted one.
(define (datum->origin o)
  (cond
    [(eq? o 'o_primitive) sx:o_primitive]
    [(eq? o 'o_std) sx:o_std]
    [(and (list? o) (= (length o) 2) (eq? (car o) 'o_library)
          (list? (cadr o)) (pair? (cadr o))
          (or (eq? (car (cadr o)) 'ychr)
              (equal? (cadr o) '(vhc runtime prims))
              (equal? (cadr o) '(vhc runtime exception))))
     (sx:make-o_library (cadr o))]
    [else #f]))

(check! "datum->origin: runtime prims"
        (sx:o_library? (datum->origin '(o_library (vhc runtime prims)))))
(check! "datum->origin: runtime exception"
        (sx:o_library? (datum->origin '(o_library (vhc runtime exception)))))
(check-equal! "datum->origin: a project library" #f
              (datum->origin '(o_library (vhc runtime thunk))))

;; The (origin . name) of every trusted ref_global in the datum d.
(define (refs d)
  (cond
    [(and (list? d) (= (length d) 3) (eq? (car d) 'ref_global)
          (symbol? (caddr d)) (datum->origin (cadr d)))
     (list (cons (cadr d) (caddr d)))]
    [(list? d) (apply append (map refs d))]
    [(pair? d) (append (refs (car d)) (refs (cdr d)))]
    [else '()]))

;; The sorted list xs without repeats.
(define (dedupe xs)
  (cond
    [(null? xs) '()]
    [(and (pair? (cdr xs)) (string=? (car xs) (cadr xs))) (dedupe (cdr xs))]
    [else (cons (car xs) (dedupe (cdr xs)))]))

;; "file: origin name" for each trusted ref in lib with no type.
(define (missing-in lib)
  (let ([d (library->datum lib)])
    (filter
     (lambda (s) s)
     (map (lambda (r)
            (let ([o (datum->origin (car r))] [n (cdr r)])
              (and (not (or (origin-sigs tables o n) (origin-special? tables o n)))
                   (format "~a: ~s ~a" (cadr d) (car r) n))))
          (refs d)))))

(check! "coverage: the walk finds names"
        (> (apply + (map (lambda (u) (length (refs (library->datum (driver:unit-lib u)))))
                         units))
           100))
;; Typed units only: --no-types does not look up types, so the runtime
;; may use names with none (procedure?).
(check-equal! "coverage: every trusted name has a type" '()
              (dedupe (list-sort string<?
                                 (apply append
                                        (map (lambda (u) (missing-in (driver:unit-lib u)))
                                             typed-units)))))

;;; The umbrella's table (checker/prims/vhc-runtime.scm)

;; It has only a few names, and each is an export of (vhc runtime).
(define umbrella (sigs-for-library tables '(vhc runtime)))

(check! "umbrella: the table is there" (some? umbrella))
(check-equal! "umbrella: names not exported" '()
              (let ([exports (begin (environment '(vhc runtime))
                                    (library-exports '(vhc runtime)))])
                (filter (lambda (n) (not (memq n exports)))
                        (sig-table-names umbrella))))
