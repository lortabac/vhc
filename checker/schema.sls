;;; The schema of a generated library, and the names the library has.
(library (checker schema)
  (export
    ;; Reading
    schema-path read-schema
    ;; Names
    schema-value-names schema-ctor-names schema-ctor-heads schema-ctor-head
    schema-ctor-make schema-ctor-family schema-ctor-arity
    ;; Types
    schema->sigs builtin-type builtin-type-name? split-qualified)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (checker read)
          (checker util)
          (prefix (ychr ground-types syn) syn:)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types ty) ty:)
          (prefix (ychr ground-types sigs) sg:)
          (prefix (ychr ground-types check_schema) cs:))

  #| Note [Generated names]

  `ychr scheme-types` writes a schema next to each generated library
  (YCHR docs/reference/scheme-types.md). Version 2 lists every name the
  library exports, in (scheme ...) entries:

  - per type: T-type?. None for an opaque type, or for a type with no
    constructors at all. A type that lists no constructors may still
    have it: YCHR tests all the constructors of T, not just the ones it
    lists;
  - per constructor C: make-C (C itself when nullary) and C?;
  - per field: its accessor C-L (or C-i when unlabelled), and C-with-L
    when labelled.

  We take these names as they are and never compute them.
  tests/unit/scope.ss checks them against library-exports of every
  generated library.

  (vhc match) tests (C p ...) with C?, so the pattern head of C is its
  C? without the ?. That is the source name, unless YCHR escaped it.

  A source name that is not an identifier is a string in the schema.
  We raise on it: our types refer to each other by source name (M:T).

  A module name that YCHR escapes raises: we find the schema of
  (ychr ground-types mod) as mod.schema.scm, and its module must be
  mod.

  A schema comes from our own build, so a bad one is a bug in the
  toolchain, not in the user's code: we raise. We read version 2 only.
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
    (append-lists (map type-names (cs:schema-types sc))))

  ;; The constructors of sc, in schema order. For tests.
  (define (schema-ctor-names sc)
    (map cs:schema_ctor-name (schema-ctors sc)))

  ;; Each constructor of sc as (head . name): its pattern head and its
  ;; source name, in schema order. See Note [Generated names].
  (define (schema-ctor-heads sc)
    (map (lambda (c) (pair (ctor-head c) (cs:schema_ctor-name c)))
         (schema-ctors sc)))

  ;; C? without the ?. parse-ctor checks that the ? is there.
  (define (ctor-head c)
    (let ([str (symbol->string (cs:schema_ctor-pred c))])
      (string->symbol (substring str 0 (- (string-length str) 1)))))

  (define (schema-ctors sc)
    (fold-right (lambda (t acc)
                  (match t
                    [(cs:st_opaque _ _) acc]
                    [(cs:st_algebraic _ _ _ ctors) (append ctors acc)]))
                '()
                (cs:schema-types sc)))

  ;; The constructors of the type that constructor c is in, in schema
  ;; order. Callers only ask for a constructor that sc has (scope found
  ;; it there), so a missing one is a bug and we raise, like for a bad
  ;; schema (Note [Generated names]).
  (define (schema-ctor-family sc c)
    (let loop ([ts (cs:schema-types sc)])
      (match ts
        [() (error 'schema-ctor-family "no such constructor" c)]
        [(cons t rest)
         (match t
           [(cs:st_opaque _ _) (loop rest)]
           [(cs:st_algebraic _ _ _ ctors)
            (if (exists (lambda (x) (eq? (cs:schema_ctor-name x) c)) ctors)
                ctors
                (loop rest))])])))

  ;; The number of fields of constructor c in sc. Raises when sc has no
  ;; c (see schema-ctor-family).
  (define (schema-ctor-arity sc c)
    (length (cs:schema_ctor-fields (ctor-of sc c))))

  ;; The pattern head of constructor c in sc (Note [Generated names]).
  ;; Raises when sc has no c.
  (define (schema-ctor-head sc c)
    (ctor-head (ctor-of sc c)))

  ;; make-C of constructor c in sc, or C when it is nullary. Raises when
  ;; sc has no c.
  (define (schema-ctor-make sc c)
    (cs:schema_ctor-make (ctor-of sc c)))

  ;; The constructor named c in sc. Raises when there is none.
  (define (ctor-of sc c)
    (let ([x (find (lambda (x) (eq? (cs:schema_ctor-name x) c))
                   (schema-ctor-family sc c))])
      (if x x (error 'ctor-of "no such constructor" c))))

  ;;; Names

  ;; The names that type t gives.
  (define (type-names t)
    (match t
      [(cs:st_opaque _ _) '()]
      [(cs:st_algebraic _ _ pred ctors)
       (append (append-lists (map ctor-names ctors))
               (if pred (list pred) '()))]))

  ;; The names that constructor c gives: make-C (or C), C?, then the
  ;; accessors, then the updates.
  (define (ctor-names c)
    (let ([fs (cs:schema_ctor-fields c)])
      (append (list (cs:schema_ctor-make c) (cs:schema_ctor-pred c))
              (map field-get fs)
              (fold-right (lambda (f acc)
                            (let ([u (field-set f)])
                              (if u (cons u acc) acc)))
                          '()
                          fs))))

  ;; The accessor of f.
  (define (field-get f)
    (match f
      [(cs:labelled _ _ get _) get]
      [(cs:unlabelled _ get) get]))

  ;; The update of f, or none when f has no label.
  (define (field-set f)
    (match f
      [(cs:labelled _ _ _ set) (some set)]
      [(cs:unlabelled _ _) none]))

  ;; The label of f, or n as a string when it has none.
  (define (field-part f n)
    (match f
      [(cs:labelled label _ _ _) (symbol->string label)]
      [(cs:unlabelled _ _) (number->string n)]))

  ;;; Types

  #| Note [Schema types]

  schema->sigs gives a type to each name of Note [Generated names],
  and one con_sig per constructor. A field type of the schema becomes
  a ty (params P of the type):

  - a member of P: t_gen, numbered again by first appearance at the end;
  - int, float: number. string, bool, any, (list X): the same built-in;
  - scheme:X, (scheme:X ...): the built-in X (builtin-type);
  - any other M:T, (M:T ...): t_con(M, T, args). Also when T is an
    opaque type of M: we'd need M's schema to know, and t_opaque has no
    args. Only scheme's opaque types (and the opaque names of the
    signature tables) are t_opaque;
  - ("->" (fun A ...) R), or ("->" fun R) with no args: A ... → R. YCHR
    writes -> as a string;
  - type_name: no type. The names that need the field (make-C, its
    accessor and update) get no signature and C gets no con_sig.
    schema->sigs returns a message for each such field; the import
    reports it;
  - anything else: we raise, as for a bad schema.

  With T's type R = M:T(P ...), and the names from the schema:

  - C : R when C is nullary, else make-C : F1 ... Fn → R;
  - C? : R → bool, T-type? : α → bool when T has it;
  - C-L (or C-i) : R → Fi and C-with-L : R Fi → R, only when C is the
    one constructor of T: the generated accessors don't check the
    constructor (D128 m);
  - con_sig: () → R or F1 ... Fn → R, keyed by module and constructor.
  |#

  ;; The sig facts of the library of sc, in schema order, and a message
  ;; for each field with no type. Two values. See Note [Schema types].
  (define (schema->sigs sc)
    (let ([m (cs:schema-module sc)])
      (let loop ([types (cs:schema-types sc)] [facts '()] [msgs '()])
        (match types
          [() (values (append-lists (reverse facts)) (append-lists (reverse msgs)))]
          [(cons t rest)
           (let-values ([(fs ms) (type-sigs m t)])
             (loop rest (cons fs facts) (cons ms msgs)))]))))

  ;; The facts and messages of type t of module m. Two values.
  (define (type-sigs m t)
    (match t
      [(cs:st_opaque _ _) (values '() '())]
      [(cs:st_algebraic name params pred ctors)
       (let* ([res (ty:make-t_con m name (gens params 0))]
              [one? (= (length ctors) 1)]
              [pred-ty (fun-ty (list (ty:make-t_gen 0)) ty:t_bool)]
              [type-pred (if pred (list (value-fact m pred pred-ty)) '())])
         (let loop ([cs ctors] [facts '()] [msgs '()])
           (match cs
             [()
              (values (append-lists (reverse (cons type-pred facts)))
                      (append-lists (reverse msgs)))]
             [(cons c rest)
              (let-values ([(fs ms) (ctor-sigs m params res one? c)])
                (loop rest (cons fs facts) (cons ms msgs)))])))]))

  ;; t_gen(n), t_gen(n + 1), ..., one per param.
  (define (gens params n)
    (match params
      [() '()]
      [(cons _ rest) (cons (ty:make-t_gen n) (gens rest (+ n 1)))]))

  ;; The facts and messages of constructor c. res is the type of the
  ;; constructor's type, one? says if c is its only constructor.
  (define (ctor-sigs m params res one? c)
    (let* ([name (cs:schema_ctor-name c)]
           [fs (cs:schema_ctor-fields c)]
           [make (cs:schema_ctor-make c)]
           [tys (map-in-order (lambda (f) (field-ty m params (field-type f))) fs)]
           [field-tys (all-some tys)]
           [pred (value-fact m (cs:schema_ctor-pred c) (fun-ty (list res) ty:t_bool))]
           [msgs (bad-field-messages m make name one? fs tys 1)])
      (cond
        [(null? fs)
         (values (list (value-fact m make res) pred (con-fact m name '() res)) msgs)]
        [else
         (values (append (if field-tys
                             (list (value-fact m make (fun-ty field-tys res)))
                             '())
                         (list pred)
                         (if one? (accessor-sigs m res fs tys) '())
                         (if one? (update-sigs m res fs tys) '())
                         (if field-tys (list (con-fact m name field-tys res)) '()))
                 msgs)])))

  (define (field-type f)
    (match f
      [(cs:labelled _ type _ _) type]
      [(cs:unlabelled type _) type]))

  ;; C-L : R → F for each field with a type.
  (define (accessor-sigs m res fs tys)
    (match fs
      [() '()]
      [(cons f rest)
       (let ([t (car tys)]
             [more (accessor-sigs m res rest (cdr tys))])
         (if t
             (cons (value-fact m (field-get f) (fun-ty (list res) t)) more)
             more))]))

  ;; C-with-L : R F → R for each labelled field with a type.
  (define (update-sigs m res fs tys)
    (match fs
      [() '()]
      [(cons f rest)
       (let ([t (car tys)]
             [u (field-set f)]
             [more (update-sigs m res rest (cdr tys))])
         (if (and t u)
             (cons (value-fact m u (fun-ty (list res t) res)) more)
             more))]))

  ;; A message for each field of constructor name with no type. make is
  ;; make-C, one? as in ctor-sigs. It says which names get no type.
  (define (bad-field-messages m make name one? fs tys n)
    (match fs
      [() '()]
      [(cons f rest)
       (let ([more (bad-field-messages m make name one? rest (cdr tys) (+ n 1))])
         (if (some? (car tys))
             more
             (let* ([u (field-set f)]
                    [lost (cond
                            [(not one?) (list make)]
                            [u (list make (field-get f) u)]
                            [else (list make (field-get f))])])
               (cons (format "~a: field ~a of ~a uses type_name: ~a get~a no type"
                             m (field-part f n) name (names-text lost)
                             (if (null? (cdr lost)) "s" ""))
                     more))))]))

  ;; "a", "a and b", "a, b and c".
  (define (names-text names)
    (match names
      [() ""]
      [(cons x ()) (symbol->string x)]
      [(cons x (cons y ())) (format "~a and ~a" x y)]
      [(cons x rest) (format "~a, ~a" x (names-text rest))]))

  ;; The elements of xs when none is #f, else none.
  (define (all-some xs)
    (match xs
      [() (some '())]
      [(cons x rest)
       (let ([ys (all-some rest)])
         (cond
           [(not ys) none]
           [x => (lambda (v) (some (cons v ys)))]
           [else none]))]))

  ;; The sig fact of name of module m, with one type.
  (define (value-fact m name t)
    (sg:make-sf_value (sx:make-o_schema m) name (list (renumber-gens t))))

  ;; The con_sig fact of constructor name.
  (define (con-fact m name args res)
    (sg:make-sf_con m name (renumber-gens (fun-ty args res))))

  ;; args → res, no rest, one result.
  (define (fun-ty args res)
    (ty:make-t_fun args ty:t_no_rest (ty:make-one res)))

  ;;; Field types

  ;; Raises: d is not a field type we know.
  (define (bad-field m d)
    (error 'schema->sigs "bad field type" m d))

  ;; The ty of field type d, or none for a type_name. See Note [Schema
  ;; types].
  (define (field-ty m params d)
    (let ([sym (datum-symbol d)]
          [items (datum-items d)])
      (cond
        [sym (named-field-ty m params sym '() d)]
        [(and items (pair? items)) (applied-field-ty m params (car items) (cdr items) d)]
        [else (bad-field m d)])))

  ;; The ty of (head arg ...).
  (define (applied-field-ty m params head args d)
    (let ([sym (datum-symbol head)]
          [str (datum-string head)])
      (cond
        [(and str (string=? str "->")) (fun-field-ty m params args d)]
        [sym
         (let ([tys (all-some (map-in-order (lambda (a) (field-ty m params a)) args))])
           (if tys (named-field-ty m params sym tys d) none))]
        [else (bad-field m d)])))

  ;; The ty of a name with its args.
  (define (named-field-ty m params sym args d)
    (let ([q (split-qualified sym)]
          [i (index-of sym params 0)])
      (cond
        [q (if (eq? (fst q) 'scheme)
               (let ([t (builtin-type (snd q) args)])
                 (if t (some t) (bad-field m d)))
               (some (ty:make-t_con (fst q) (snd q) args)))]
        [(and i (null? args)) (some (ty:make-t_gen i))]
        [(and (some? (memq sym '(int float))) (null? args)) (some ty:t_number)]
        [(and (eq? sym 'type_name) (null? args)) none]
        [(some? (memq sym '(string bool any list)))
         (let ([t (builtin-type sym args)])
           (if t (some t) (bad-field m d)))]
        [else (bad-field m d)])))

  ;; The ty of ("->" FUN R): FUN is fun, or (fun A ...).
  (define (fun-field-ty m params args d)
    (match args
      [(cons fn (cons r ()))
       (let* ([ps (all-some (map-in-order (lambda (a) (field-ty m params a))
                                          (fun-params m fn d)))]
              [rt (field-ty m params r)])
         (if (and ps rt) (some (fun-ty ps rt)) none))]
      [else (bad-field m d)]))

  ;; The A ... of fun or (fun A ...).
  (define (fun-params m fn d)
    (let ([sym (datum-symbol fn)]
          [items (datum-items fn)])
      (cond
        [(and sym (eq? sym 'fun)) '()]
        [(and items (pair? items) (fun-head? (car items))) (cdr items)]
        [else (bad-field m d)])))

  (define (fun-head? d)
    (let ([sym (datum-symbol d)])
      (and sym (eq? sym 'fun))))

  ;; Where sym is in syms, counting from n.
  (define (index-of sym syms n)
    (match syms
      [() none]
      [(cons s rest) (if (eq? s sym) (some n) (index-of sym rest (+ n 1)))]))

  ;; The items of d when it is a proper list, or none.
  (define (datum-items d)
    (if (datum-null? d)
        (some '())
        (let ([p (datum-pair d)])
          (if p
              (let ([rest (datum-items (snd p))])
                (if rest (some (cons (fst p) rest)) none))
              none))))

  ;; M and T of the symbol M:T, at the first colon, or none. M and T
  ;; are not empty.
  (define (split-qualified sym)
    (let* ([str (symbol->string sym)]
           [len (string-length str)])
      (let loop ([i 1])
        (cond
          [(>= (+ i 1) len) none]
          [(char=? (string-ref str i) #\:)
           (some (pair (string->symbol (substring str 0 i))
                       (string->symbol (substring str (+ i 1) len))))]
          [else (loop (+ i 1))]))))

  ;; The built-in type name with args, or none when name is not one or
  ;; the number of args is wrong. The names are the types of
  ;; chr/scheme.chr and string, bool, list, any. The six opaque ones
  ;; are t_opaque with module scheme.
  (define (builtin-type name args)
    (match args
      [()
       (case name
         [(number) (some ty:t_number)]
         [(string) (some ty:t_string)]
         [(bool) (some ty:t_bool)]
         [(symbol) (some ty:t_symbol)]
         [(char) (some ty:t_char)]
         [(void) (some ty:t_void)]
         [(datum) (some ty:t_datum)]
         [(any) (some ty:t_any)]
         [(condition) (some ty:t_condition)]
         [(textual_port binary_port annotation source_object sfd bytevector)
          (some (ty:make-t_opaque 'scheme name))]
         [else none])]
      [(cons a ())
       (case name
         [(list) (some (ty:make-t_list a))]
         [(opt) (some (ty:make-t_opt a))]
         [(box) (some (ty:make-t_box a))]
         [(vector) (some (ty:make-t_vector a))]
         [(parameter) (some (ty:make-t_parameter a))]
         [else none])]
      [(cons a (cons b ()))
       (case name
         [(pair) (some (ty:make-t_pair a b))]
         [(hashtable) (some (ty:make-t_hashtable a b))]
         [else none])]
      [else none]))

  ;; Is name a built-in type of builtin-type, with any number of args?
  (define (builtin-type-name? name)
    (some? (memq name '(number string bool symbol char void datum any condition
                        textual_port binary_port annotation source_object sfd
                        bytevector list opt box vector parameter pair hashtable))))

  ;; t with its t_gen markers numbered again, 0, 1, ... by first
  ;; appearance (args, rest, result; built-ins in field order).
  (define (renumber-gens t)
    (let ([olds (reverse (gen-order t '()))])
      (subst-gens t (map pair olds (iota (length olds))))))

  ;; The indexes of the t_gen markers of t, latest first, consed on acc.
  (define (gen-order t acc)
    (match t
      [(ty:t_number) acc]
      [(ty:t_string) acc]
      [(ty:t_bool) acc]
      [(ty:t_symbol) acc]
      [(ty:t_char) acc]
      [(ty:t_void) acc]
      [(ty:t_datum) acc]
      [(ty:t_any) acc]
      [(ty:t_condition) acc]
      [(ty:t_list e) (gen-order e acc)]
      [(ty:t_opt e) (gen-order e acc)]
      [(ty:t_pair a b) (gen-order b (gen-order a acc))]
      [(ty:t_box e) (gen-order e acc)]
      [(ty:t_vector e) (gen-order e acc)]
      [(ty:t_hashtable k v) (gen-order v (gen-order k acc))]
      [(ty:t_parameter e) (gen-order e acc)]
      [(ty:t_fun args rest res)
       (res-gen-order res (rest-gen-order rest (gens-order args acc)))]
      [(ty:t_con _ _ args) (gens-order args acc)]
      [(ty:t_opaque _ _) acc]
      [(ty:t_rec _ _) acc]
      [(ty:t_gen n) (if (some? (memv n acc)) acc (cons n acc))]))

  (define (gens-order ts acc)
    (fold-left (lambda (acc t) (gen-order t acc)) acc ts))

  (define (rest-gen-order r acc)
    (match r
      [(ty:t_no_rest) acc]
      [(ty:t_rest t) (gen-order t acc)]))

  (define (res-gen-order r acc)
    (match r
      [(ty:one t) (gen-order t acc)]
      [(ty:many ts) (gens-order ts acc)]))

  ;; t with each t_gen(old) swapped for t_gen(new), from the alist.
  (define (subst-gens t alist)
    (define (sub x) (subst-gens x alist))
    (match t
      [(ty:t_number) t]
      [(ty:t_string) t]
      [(ty:t_bool) t]
      [(ty:t_symbol) t]
      [(ty:t_char) t]
      [(ty:t_void) t]
      [(ty:t_datum) t]
      [(ty:t_any) t]
      [(ty:t_condition) t]
      [(ty:t_list e) (ty:make-t_list (sub e))]
      [(ty:t_opt e) (ty:make-t_opt (sub e))]
      [(ty:t_pair a b) (ty:make-t_pair (sub a) (sub b))]
      [(ty:t_box e) (ty:make-t_box (sub e))]
      [(ty:t_vector e) (ty:make-t_vector (sub e))]
      [(ty:t_hashtable k v) (ty:make-t_hashtable (sub k) (sub v))]
      [(ty:t_parameter e) (ty:make-t_parameter (sub e))]
      [(ty:t_fun args rest res)
       (ty:make-t_fun (map sub args)
                      (match rest
                        [(ty:t_no_rest) rest]
                        [(ty:t_rest r) (ty:make-t_rest (sub r))])
                      (match res
                        [(ty:one r) (ty:make-one (sub r))]
                        [(ty:many rs) (ty:make-many (map sub rs))]))]
      [(ty:t_con m name args) (ty:make-t_con m name (map sub args))]
      [(ty:t_opaque _ _) t]
      [(ty:t_rec _ _) t]
      [(ty:t_gen n)
       (let ([p (assv n alist)])
         (if p (ty:make-t_gen (snd p)) t))]))

  ;;; Parsing

  ;; Raises: path is not a schema we can read. s is the bad part.
  (define (bad-schema path s)
    (error 'bad-schema "bad schema" path (syn:syn-datum s)))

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

  ;; The names of (scheme NAME ...). Raises when s is something else.
  (define (scheme-names path s)
    (map (lambda (x) (symbol-of path x)) (args-of path 'scheme s)))

  ;; Is s a list headed by the symbol head?
  (define (headed? head s)
    (let ([items (syn-items s)])
      (and items
           (pair? items)
           (let ([sym (syn-symbol (car items))])
             (and sym (eq? sym head))))))

  ;; (ychr-schema 2 (module M) (library (ychr ground-types M)) TYPE ...),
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
           [(not (version-2? version)) (bad-schema path version)]
           [(not (eq? m mod)) (bad-schema path module-s)]
           [(not (equal? lib (list 'ychr 'ground-types mod))) (bad-schema path library-s)]
           [else
            (cs:make-schema mod (map (lambda (t) (parse-type path t)) types))]))]
      [else (bad-schema path s)]))

  ;; Is s the number 2?
  (define (version-2? s)
    (match (syn:syn-form s)
      [(syn:s_number value) (= value 2)]
      [else #f]))

  ;; (type NAME (PARAM ...) opaque), or
  ;; (type NAME (PARAM ...) [(scheme T-type?)] CTOR ...).
  (define (parse-type path s)
    (match (args-of path 'type s)
      [(cons name-s (cons params-s rest))
       (let ([name (symbol-of path name-s)]
             [params (map (lambda (x) (symbol-of path x))
                          (or (syn-items params-s) (bad-schema path params-s)))])
         (cond
           [(opaque-rest? rest) (cs:make-st_opaque name params)]
           [else
            (match (type-pred-of path rest)
              [(pair pred ctors)
               (cs:make-st_algebraic name params pred (parse-ctors path ctors))])]))]
      [else (bad-schema path s)]))

  ;; The items of a type after its params, as T-type? (none when there
  ;; is no (scheme T-type?)) and the items left, in a pair.
  (define (type-pred-of path items)
    (match items
      [(cons x rest)
       (if (headed? 'scheme x)
           (match (scheme-names path x)
             [(cons pred ()) (pair (some pred) rest)]
             [else (bad-schema path x)])
           (pair none items))]
      [() (pair none items)]))

  ;; Is rest just the symbol opaque?
  (define (opaque-rest? rest)
    (match rest
      [(cons x ())
       (let ([sym (syn-symbol x)])
         (and sym (eq? sym 'opaque)))]
      [else #f]))

  (define (parse-ctors path ss)
    (map (lambda (c) (parse-ctor path c)) ss))

  ;; (constructor NAME FUNCTOR (scheme MAKE PRED) FIELD ...). PRED ends
  ;; in ?. The fields must be all labelled or all unlabelled.
  (define (parse-ctor path s)
    (match (args-of path 'constructor s)
      [(cons name-s (cons functor-s (cons names-s fields-s)))
       (let ([name (symbol-of path name-s)]
             [fs (map (lambda (f) (parse-field path f)) fields-s)])
         (match (scheme-names path names-s)
           [(cons make (cons pred ()))
            (cond
              [(not (syn-symbol functor-s)) (bad-schema path functor-s)]
              [(not (predicate-name? pred)) (bad-schema path names-s)]
              [(or (for-all labelled? fs) (not (exists labelled? fs)))
               (cs:make-schema_ctor name make pred fs)]
              [else (bad-schema path s)])]
           [else (bad-schema path names-s)]))]
      [else (bad-schema path s)]))

  ;; Does sym end in ?, with something before it?
  (define (predicate-name? sym)
    (let* ([str (symbol->string sym)]
           [len (string-length str)])
      (and (> len 1) (char=? (string-ref str (- len 1)) #\?))))

  (define (labelled? f)
    (match f
      [(cs:labelled _ _ _ _) #t]
      [(cs:unlabelled _ _) #f]))

  ;; (field LABEL TYPE (scheme GET SET)), or
  ;; (field #f TYPE (scheme GET)) for an unlabelled one.
  (define (parse-field path s)
    (match (args-of path 'field s)
      [(cons label-s (cons type-s (cons names-s ())))
       (let ([type (syn:syn-datum type-s)]
             [names (scheme-names path names-s)])
         (match (syn:syn-form label-s)
           [(syn:s_symbol label)
            (match names
              [(cons get (cons set ())) (cs:make-labelled label type get set)]
              [else (bad-schema path names-s)])]
           [(syn:s_bool b)
            (match names
              [(cons get ())
               (if b (bad-schema path label-s) (cs:make-unlabelled type get))]
              [else (bad-schema path names-s)])]
           [else (bad-schema path label-s)]))]
      [else (bad-schema path s)])))
