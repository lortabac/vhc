;;; The schema of a generated library, and the names the library has.
(library (checker schema)
  (export
    ;; Reading
    schema-path read-schema
    ;; Names
    schema-value-names schema-ctor-names)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (checker read)
          (prefix (ychr ground-types syn) syn:)
          (prefix (ychr ground-types check_schema) cs:))

  #| Note [Generated names]

  `ychr scheme-types` names the definitions of a generated library
  from the schema (YCHR docs/reference/scheme-types.md). For each
  constructor C of a type T:

  - nullary: C and C?;
  - else make-C, C?, then C-L for each label L, or C-1, C-2, ... when
    the fields have no labels, then C-with-L for each label L.

  Then T-type? for every type that is not opaque, even one with no
  constructors in the schema (YCHR tests all the constructors of T, not
  just the ones it lists). An opaque type gives nothing.
  tests/unit/scope.ss checks these against library-exports of every
  generated library.

  A schema comes from our own build, so a bad one is a bug in the
  toolchain, not in the user's code: we raise. A name that is not a
  valid identifier is written as a string in a schema. We don't need
  those, so they are errors too.
  |#

  ;; The path of the schema of (ychr ground-types mod), under dir.
  (define (schema-path dir mod)
    (string-append dir "/ychr/ground-types/" (symbol->string mod) ".schema.scm"))

  ;; The schema of (ychr ground-types mod) under dir, or none when
  ;; there is no file. Raises on a bad schema: see Note [Generated
  ;; names].
  (define (read-schema dir mod)
    (let ([path (schema-path dir mod)])
      (cond
        [(not (file-exists? path)) none]
        [else
         (let-values ([(s diags) (read-library path (read-file->string path))])
           (cond
             [(and s (null? diags)) (some (parse-schema path mod s))]
             [else (error 'read-schema "schema does not read" path)]))])))

  ;; The names of the values that the library of sc exports, in schema
  ;; order. See Note [Generated names].
  (define (schema-value-names sc)
    (fold-right (lambda (t acc) (append (type-names t) acc))
                '()
                (cs:schema-types sc)))

  ;; The constructors of sc, in schema order.
  (define (schema-ctor-names sc)
    (fold-right (lambda (t acc)
                  (match t
                    [(cs:st_opaque _ _) acc]
                    [(cs:st_algebraic _ _ ctors)
                     (append (map cs:schema_ctor-name ctors) acc)]))
                '()
                (cs:schema-types sc)))

  ;;; Names

  ;; The names that type t gives.
  (define (type-names t)
    (match t
      [(cs:st_opaque _ _) '()]
      [(cs:st_algebraic name _ ctors)
       (append (fold-right (lambda (c acc) (append (ctor-names c) acc)) '() ctors)
               (list (symbol-join name "-type?")))]))

  ;; The names that constructor c gives.
  (define (ctor-names c)
    (let ([name (cs:schema_ctor-name c)]
          [fs (cs:schema_ctor-fields c)])
      (cond
        [(null? fs) (list name (symbol-join name "?"))]
        [else
         (append (list (symbol-join 'make- (symbol->string name))
                       (symbol-join name "?"))
                 (accessor-names name fs 1)
                 (update-names name fs))])))

  ;; C-L or C-i for each field of fs, i from n.
  (define (accessor-names name fs n)
    (match fs
      [() '()]
      [(cons f rest)
       (cons (symbol-join name (string-append "-" (field-part f n)))
             (accessor-names name rest (+ n 1)))]))

  ;; The label of f, or n as a string when it has none.
  (define (field-part f n)
    (match f
      [(cs:labelled label _) (symbol->string label)]
      [(cs:unlabelled _) (number->string n)]))

  ;; C-with-L for each labelled field of fs.
  (define (update-names name fs)
    (match fs
      [() '()]
      [(cons f rest)
       (match f
         [(cs:labelled label _)
          (cons (symbol-join name (string-append "-with-" (symbol->string label)))
                (update-names name rest))]
         [(cs:unlabelled _) (update-names name rest)])]))

  ;; The symbol of sym's name followed by str.
  (define (symbol-join sym str)
    (string->symbol (string-append (symbol->string sym) str)))

  ;;; Parsing

  ;; Raises: path is not a schema we can read. s is the bad part.
  (define (bad-schema path s)
    (error 'bad-schema "bad schema" path (syn:syn-datum s)))

  ;; The symbol of s, or none.
  (define (syn-symbol s)
    (match (syn:syn-form s)
      [(syn:s_symbol name) (some name)]
      [else none]))

  ;; The items of s when it is a proper list, or none.
  (define (syn-items s)
    (match (syn:syn-form s)
      [(syn:s_list items) (some items)]
      [else none]))

  ;; The items of s, a list headed by the symbol head, after the head.
  ;; Raises when s is something else.
  (define (args-of path head s)
    (let ([items (syn-items s)])
      (cond
        [(not items) (bad-schema path s)]
        [(null? items) (bad-schema path s)]
        [else
         (let ([sym (syn-symbol (car items))])
           (if (and sym (eq? sym head))
               (cdr items)
               (bad-schema path s)))])))

  ;; The symbol of s. Raises when s is something else.
  (define (symbol-of path s)
    (or (syn-symbol s) (bad-schema path s)))

  ;; (ychr-schema 1 (module M) (library (ychr ground-types M)) TYPE ...),
  ;; with M the module mod we asked for.
  (define (parse-schema path mod s)
    (match (args-of path 'ychr-schema s)
      [(cons version (cons module-s (cons library-s types)))
       (let ([m (match (args-of path 'module module-s)
                  [(cons m-s ()) (symbol-of path m-s)]
                  [else (bad-schema path module-s)])]
             [lib (map (lambda (x) (symbol-of path x))
                       (match (args-of path 'library library-s)
                         [(cons name-s ())
                          (or (syn-items name-s) (bad-schema path name-s))]
                         [else (bad-schema path library-s)]))])
         (cond
           [(not (version-1? version)) (bad-schema path version)]
           [(not (eq? m mod)) (bad-schema path module-s)]
           [(not (equal? lib (list 'ychr 'ground-types mod))) (bad-schema path library-s)]
           [else
            (cs:make-schema mod (map (lambda (t) (parse-type path t)) types))]))]
      [else (bad-schema path s)]))

  ;; Is s the number 1?
  (define (version-1? s)
    (match (syn:syn-form s)
      [(syn:s_number value) (= value 1)]
      [else #f]))

  ;; (type NAME (PARAM ...) opaque) or (type NAME (PARAM ...) CTOR ...).
  (define (parse-type path s)
    (match (args-of path 'type s)
      [(cons name-s (cons params-s rest))
       (let ([name (symbol-of path name-s)]
             [params (map (lambda (x) (symbol-of path x))
                          (or (syn-items params-s) (bad-schema path params-s)))])
         (match rest
           [(cons x ())
            (let ([sym (syn-symbol x)])
              (if (and sym (eq? sym 'opaque))
                  (cs:make-st_opaque name params)
                  (cs:make-st_algebraic name params (list (parse-ctor path x)))))]
           [else
            (cs:make-st_algebraic name params
                                  (map (lambda (c) (parse-ctor path c)) rest))]))]
      [else (bad-schema path s)]))

  ;; (constructor NAME FUNCTOR FIELD ...). The fields must be all
  ;; labelled or all unlabelled.
  (define (parse-ctor path s)
    (match (args-of path 'constructor s)
      [(cons name-s (cons functor-s fields-s))
       (let ([name (symbol-of path name-s)]
             [fs (map (lambda (f) (parse-field path f)) fields-s)])
         (cond
           [(not (syn-symbol functor-s)) (bad-schema path functor-s)]
           [(or (for-all labelled? fs) (not (exists labelled? fs)))
            (cs:make-schema_ctor name fs)]
           [else (bad-schema path s)]))]
      [else (bad-schema path s)]))

  (define (labelled? f)
    (match f
      [(cs:labelled _ _) #t]
      [(cs:unlabelled _) #f]))

  ;; (field LABEL TYPE), LABEL a symbol or #f.
  (define (parse-field path s)
    (match (args-of path 'field s)
      [(cons label-s (cons type-s ()))
       (let ([type (syn:syn-datum type-s)])
         (match (syn:syn-form label-s)
           [(syn:s_symbol label) (cs:make-labelled label type)]
           [(syn:s_bool b) (if b (bad-schema path label-s) (cs:make-unlabelled type))]
           [else (bad-schema path label-s)]))]
      [else (bad-schema path s)])))
