;;; The signature tables: the types of the names of the trusted
;;; libraries, read from checker/prims/*.scm into ty terms.
(library (checker sigs)
  (export
    ;; Loading
    load-sig-tables read-sig-tables
    ;; Tables
    sigs-for-library origin-sigs origin-special? library-module
    sig-table-library sig-table-origin sig-table-names sig-table-ref
    sig-table-specials sig-table-facts sig-table-special-facts
    special-kinds special-fact)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (checker util)
          (checker read)
          (checker schema)
          (only (checker scope) library-kind)
          (prefix (ychr ground-types syn) syn:)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types ty) ty:)
          (prefix (ychr ground-types scope) scope:)
          (prefix (ychr ground-types sigs) sg:)
          (prefix (ychr ground-types check_diag) diag:))

  #| Note [Signature tables]

  One file per library, one datum:

    (signatures LIBRARY ITEM ...)

    ITEM   ::= (opaque NAME ...)          new opaque types
             | (special NAME ...)         names with a rule in the checker
             | (NAME : TYPE)              a value
             | (NAME SIG SIG ...)         a function, one SIG per count
    SIG    ::= (PARAM ...) -> RESULT      the last PARAM may be followed by *
    RESULT ::= TYPE | (values TYPE ...)   0 or at least 2 types
    TYPE   ::= a ... z                    a type variable
             | number string bool symbol char void datum any condition
             | textual_port binary_port annotation source_object sfd bytevector
             | (list T) (opt T) (pair A B) (box T) (vector T)
             | (hashtable K V) (parameter T)
             | (fun (PARAM ...) RESULT)
             | an opaque NAME of any table
             | M:T or (M:T ARG ...)       a schema type, t_con(M, T, args)

  (P ... T *) -> R takes a rest of type T. Variables become t_gen(N),
  N by first appearance, counted for each SIG on its own. Reading in
  source order gives first appearance: t_fun holds args, rest and
  result in that order. The six opaque types of chr/scheme.chr have
  module scheme. An opaque NAME has the table's library as module,
  as one symbol (library-module), and any table can use it: (ychr
  generated checker) uses session from (ychr runtime).

  A special name (format, apply, values, ...) has no type here: the
  checker types its calls with a rule of its own. It gets no sig fact,
  but it counts as a name with a type. It must be in special-kinds:
  its special fact says which one it is.

  fun, values, opaque, special, *, -> and : are words of the format.
  They, the built-in names, the one-letter names and names with a colon
  can't be opaque names.

  LIBRARY is one that checked code may import and that is not checked:
  (chezscheme), (vhc std), (ychr runtime), (ychr generated X),
  (vhc runtime prims), (vhc runtime exception) or the umbrella (vhc
  runtime). The umbrella's table has only the names the tools use
  (vhc-run): its other names have no type.
  (rnrs ...) names are r6rs:X in the (chezscheme) table (Note [r6rs
  names] in (checker scope)), (vhc match) has only a form, and project
  libraries get their types from their source.

  Two SIGs of a name can't take the same count: n fixed params take n
  args, n plus a rest take n or more. A variable used once is fine.

  A table is our own file, so a bad one is a bug in the toolchain: we
  raise, with the file, the line and the entry.
  |#

  ;; All the tables of a run.
  (define-record-type sig-tables
    (fields tables)
    (sealed #t))

  ;; One table. origin is the origin its names have in a scope. entries
  ;; are the names with their types, in file order; index has the same.
  ;; specials are the special names, in file order.
  (define-record-type sig-table
    (fields library origin entries index specials)
    (sealed #t))

  ;; A table file as read: its items are not parsed yet. lib-loc is
  ;; where its library name is.
  (define-record-type raw
    (fields path library lib-loc origin items)
    (sealed #t))

  ;; Where we are, for errors. opaques: opaque name to its type.
  (define-record-type cx
    (fields path opaques entry)
    (sealed #t))

  ;; The arguments a SIG takes: fixed of them, or more with a rest.
  (define-record-type arity
    (fields fixed rest?)
    (sealed #t))

  ;;; Loading

  ;; The tables of the *.scm files in dir, in name order. Dot files are
  ;; skipped (editor files), as the driver does.
  (define (load-sig-tables dir)
    (let ([files (list-sort string<?
                            (filter (lambda (f)
                                      (and (not (char=? (string-ref f 0) #\.))
                                           (string=? (path-extension f) "scm")))
                                    (directory-list dir)))])
      (read-sig-tables
       (map-in-order (lambda (f)
                       (let ([path (string-append dir "/" f)])
                         (pair path (read-file->string path))))
                     files))))

  ;; The tables of sources, a list of (path . text). Raises on a bad
  ;; table, the first in order. See Note [Signature tables].
  (define (read-sig-tables sources)
    (let* ([raws (map-in-order (lambda (src) (read-raw (fst src) (snd src))) sources)]
           [opaques (make-eq-hashtable)])
      (check-libraries raws)
      (for-each (lambda (r) (collect-opaques! r opaques)) raws)
      (make-sig-tables (map-in-order (lambda (r) (parse-table r opaques)) raws))))

  ;; Reads the text of one table, up to its items.
  (define (read-raw path text)
    (let-values ([(s diags) (read-library path text)])
      (match diags
        [(cons d _) (raise-at path (diag:diag-loc d) (diag:diag-message d))]
        [()
         (assert s) ; no diag means a datum
         (match (or (syn-items s) '())
           [(cons head (cons lib-s rest))
            (if (symbol-is? head 'signatures)
                (let ([lib (library-name path lib-s)])
                  (make-raw path lib (syn:syn-loc lib-s)
                            (table-origin path lib-s lib) rest))
                (bad-header path s))]
           [else (bad-header path s)])])))

  (define (bad-header path s)
    (raise-at path (syn:syn-loc s) "not (signatures LIBRARY ITEM ...)"))

  ;; The library name of lib-s: a list of symbols, not empty.
  (define (library-name path lib-s)
    (let ([items (or (syn-items lib-s) (bad-library-name path lib-s))])
      (if (null? items)
          (bad-library-name path lib-s)
          (map-in-order (lambda (x) (or (syn-symbol x) (bad-library-name path lib-s)))
                        items))))

  (define (bad-library-name path lib-s)
    (raise-at path (syn:syn-loc lib-s) "bad library name"))

  ;; The origin of the names of library lib. Raises when lib can't have
  ;; a table.
  (define (table-origin path lib-s lib)
    (match (library-kind lib)
      [(scope:k_chez) sx:o_primitive]
      [(scope:k_std) sx:o_std]
      [(scope:k_trusted)
       (if (importable-trusted? lib)
           (sx:make-o_library lib)
           (no-table path lib-s lib))]
      [(scope:k_rnrs) (no-table path lib-s lib)]
      [(scope:k_match) (no-table path lib-s lib)]
      [(scope:k_ground _) (no-table path lib-s lib)]
      [(scope:k_project) (no-table path lib-s lib)]))

  ;; Is lib (ychr runtime), (ychr generated X), (vhc runtime prims),
  ;; (vhc runtime exception) or the umbrella (vhc runtime)? The other
  ;; (ychr ...) libraries can't be imported by checked code (D132).
  (define (importable-trusted? lib)
    ;; equal? is fine on a library name: a short list of symbols.
    (or (equal? lib '(ychr runtime))
        (equal? lib '(vhc runtime prims))
        (equal? lib '(vhc runtime exception))
        (equal? lib '(vhc runtime))
        (and (= (length lib) 3)
             (eq? (car lib) 'ychr)
             (eq? (cadr lib) 'generated))))

  (define (no-table path lib-s lib)
    (raise-at path (syn:syn-loc lib-s) (format "no table for library ~s" lib)))

  ;; Raises when two tables have the same library.
  (define (check-libraries raws)
    (let loop ([raws raws] [seen '()])
      (match raws
        [() (void)]
        [(cons r rest)
         (let ([lib (raw-library r)])
           ;; equal? is fine on a library name: a short list of symbols.
           (when (exists (lambda (x) (equal? x lib)) seen)
             (raise-at (raw-path r) (raw-lib-loc r)
                       (format "a second table for ~s" lib)))
           (loop rest (cons lib seen)))])))

  ;; Adds the opaque names of r to opaques. Raises on a bad one or one
  ;; declared twice.
  (define (collect-opaques! r opaques)
    (let ([mod (library-module (raw-library r))])
      (for-each
       (lambda (item)
         (let ([names (headed-items item 'opaque)])
           (when names
             (let ([cx (make-cx (raw-path r) opaques item)])
               (when (null? names)
                 (bad cx item "opaque with no names"))
               (for-each (lambda (name-s) (add-opaque! cx mod name-s)) names)))))
       (raw-items r))))

  (define (add-opaque! cx mod name-s)
    (let ([name (or (syn-symbol name-s)
                    (bad cx name-s "an opaque name must be a symbol"))]
          [opaques (cx-opaques cx)])
      (cond
        [(or (type-var? name) (builtin-type-name? name) (keyword? name)
             (some? (split-qualified name)))
         (bad cx name-s (format "~a can't be an opaque name" name))]
        [(hashtable-contains? opaques name)
         (bad cx name-s (format "opaque ~a declared twice" name))]
        [else (hashtable-set! opaques name (ty:make-t_opaque mod name))])))

  ;; The items after head when s is (head ...), else none.
  (define (headed-items s head)
    (let ([items (syn-items s)])
      (if (and items (pair? items) (symbol-is? (car items) head))
          (some (cdr items))
          none)))

  ;; The table of r. Its opaque lines were read already. index holds
  ;; the entries; seen holds the entries and the specials, to find a
  ;; name that comes twice.
  (define (parse-table r opaques)
    (let ([index (make-eq-hashtable)]
          [seen (make-eq-hashtable)])
      (let loop ([items (raw-items r)] [entries '()] [specials '()])
        (match items
          [()
           (make-sig-table (raw-library r) (raw-origin r) (reverse entries) index
                           (reverse specials))]
          [(cons item rest)
           (let ([cx (make-cx (raw-path r) opaques item)]
                 [special-names (headed-items item 'special)])
             (cond
               [(some? (headed-items item 'opaque)) (loop rest entries specials)]
               [special-names
                (when (null? special-names)
                  (bad cx item "special with no names"))
                (let ([names (map-in-order (lambda (s) (special-name! seen cx s))
                                           special-names)])
                  (loop rest entries (append (reverse names) specials)))]
               [else
                (let-values ([(name sigs) (parse-entry cx)])
                  (add-name! seen cx item name)
                  (hashtable-set! index name sigs)
                  (loop rest (cons (pair name sigs) entries) specials))]))]))))

  ;; Adds name to seen. Raises when it is there already: s is where.
  (define (add-name! seen cx s name)
    (when (hashtable-contains? seen name)
      (bad cx s (format "~a twice" name)))
    (hashtable-set! seen name #t))

  ;; The name of s, in a special item. Adds it to seen.
  (define (special-name! seen cx s)
    (let ([name (or (syn-symbol s) (bad cx s "a special name must be a symbol"))])
      (unless (assq name special-kinds)
        (bad cx s (format "unknown special name ~a" name)))
      (add-name! seen cx s name)
      name))

  ;;; Entries

  ;; Raises: the entry of cx is bad at s.
  (define (bad cx s what)
    (error 'read-sig-tables (bad-text cx s what)))

  ;; The message of bad. A function that raises can't be an arm next to
  ;; a values (spec §2.3), so those arms call error with this.
  (define (bad-text cx s what)
    (at-text (cx-path cx) (syn:syn-loc s)
             (format "~a in ~s" what (syn:syn-datum (cx-entry cx)))))

  ;; Raises with "path:line:col: what".
  (define (raise-at path loc what)
    (error 'read-sig-tables (at-text path loc what)))

  ;; "path:line:col: what". what is used as is, never as a format
  ;; string, so a ~ in it is fine.
  (define (at-text path loc what)
    (format "~a:~a:~a: ~a" path (sx:loc-line loc) (sx:loc-col loc) what))

  ;; The name and the types of the entry of cx. Two values.
  (define (parse-entry cx)
    (let ([items (or (syn-items (cx-entry cx)) (bad-shape cx))])
      (match items
        [(cons name-s rest)
         (let ([name (or (syn-symbol name-s) (bad-shape cx))])
           (match rest
             [(cons colon more)
              (if (symbol-is? colon ':)
                  (match more
                    [(cons type-s ())
                     (let-values ([(t env) (parse-type cx type-s '())])
                       (values name (list t)))]
                    [else (error 'read-sig-tables (bad-shape-text cx))])
                  (values name (parse-sigs cx rest '())))]
             [() (error 'read-sig-tables (bad-shape-text cx))]))]
        [() (error 'read-sig-tables (bad-shape-text cx))])))

  ;; Raises: the entry of cx has the wrong shape.
  (define (bad-shape cx)
    (error 'read-sig-tables (bad-shape-text cx)))

  ;; The message of bad-shape.
  (define (bad-shape-text cx)
    (bad-text cx (cx-entry cx) "not (NAME : TYPE) or (NAME (PARAM ...) -> RESULT ...)"))

  ;; The SIGs of rest: (PARAM ...) -> RESULT, again and again. arities:
  ;; the arities of the SIGs before.
  (define (parse-sigs cx rest arities)
    (match rest
      [() '()]
      [(cons params-s (cons arrow (cons res-s more)))
       (let ([ps (or (syn-items params-s)
                     (bad cx params-s "not (PARAM ...) -> RESULT"))])
         (unless (symbol-is? arrow '->)
           (bad cx arrow "not (PARAM ...) -> RESULT"))
         (let-values ([(fixed rest-s) (split-rest cx ps)])
           (let ([a (make-arity (length fixed) (some? rest-s))])
             (when (exists (lambda (b) (overlap? a b)) arities)
               (bad cx params-s "two signatures take the same number of arguments"))
             (let-values ([(t env) (parse-fun cx fixed rest-s res-s '())])
               (cons t (parse-sigs cx more (cons a arities)))))))]
      [(cons s _) (bad cx s "not (PARAM ...) -> RESULT")]))

  ;; Do two arities take a common number of args?
  (define (overlap? a b)
    (let ([n (arity-fixed a)] [m (arity-fixed b)])
      (cond
        [(and (arity-rest? a) (arity-rest? b)) #t]
        [(arity-rest? a) (>= m n)]
        [(arity-rest? b) (>= n m)]
        [else (= n m)])))

  ;; The fixed params of ps, and the rest type: T in (P ... T *).
  ;; Two values.
  (define (split-rest cx ps)
    (let ([star (find star? ps)])
      (if star
          (match (reverse ps)
            [(cons last (cons r before))
             (if (and (star? last) (not (star? r)) (not (exists star? before)))
                 (values (reverse before) (some r))
                 (error 'read-sig-tables (bad-text cx star bad-star-message)))]
            [else (error 'read-sig-tables (bad-text cx star bad-star-message))])
          (values ps none))))

  (define bad-star-message "* must come once, after the last parameter")

  (define (star? s) (symbol-is? s '*))

  ;;; Types

  ;; Each parse-... function takes env, the variables seen so far as
  ;; (name . index), and returns the type and the new env. Two values.

  ;; fixed ... rest* -> res.
  (define (parse-fun cx fixed rest-s res-s env)
    (let*-values ([(args env1) (parse-types cx fixed env)]
                  [(rest env2) (parse-rest cx rest-s env1)]
                  [(res env3) (parse-result cx res-s env2)])
      (values (ty:make-t_fun args rest res) env3)))

  (define (parse-types cx ss env)
    (match ss
      [() (values '() env)]
      [(cons s more)
       (let*-values ([(t env1) (parse-type cx s env)]
                     [(ts env2) (parse-types cx more env1)])
         (values (cons t ts) env2))]))

  (define (parse-rest cx rest-s env)
    (if rest-s
        (let-values ([(t env1) (parse-type cx rest-s env)])
          (values (ty:make-t_rest t) env1))
        (values ty:t_no_rest env)))

  ;; TYPE or (values TYPE ...), with 0 or at least 2 types.
  (define (parse-result cx s env)
    (let ([types (headed-items s 'values)])
      (cond
        [(not types)
         (let-values ([(t env1) (parse-type cx s env)])
           (values (ty:make-one t) env1))]
        [(= (length types) 1)
         (error 'read-sig-tables
                (bad-text cx s "(values T) with one type: write T"))]
        [else
         (let-values ([(ts env1) (parse-types cx types env)])
           (values (ty:make-many ts) env1))])))

  (define (parse-type cx s env)
    (let ([sym (syn-symbol s)]
          [items (syn-items s)])
      (cond
        [sym (parse-name cx s sym env)]
        [(and items (pair? items)) (parse-applied cx s (car items) (cdr items) env)]
        [else (error 'read-sig-tables (bad-text cx s "not a type"))])))

  ;; A bare name: a variable, a built-in, an opaque or M:T.
  (define (parse-name cx s sym env)
    (let ([builtin (builtin-type sym '())]
          [opq (hashtable-lookup (cx-opaques cx) sym)]
          [q (split-qualified sym)])
      (cond
        [(type-var? sym)
         (let ([v (assq sym env)])
           (if v
               (values (ty:make-t_gen (snd v)) env)
               (let ([n (length env)])
                 (values (ty:make-t_gen n) (cons (pair sym n) env)))))]
        [builtin (values builtin env)]
        [(builtin-type-name? sym)
         (error 'read-sig-tables (bad-text cx s (format "~a needs arguments" sym)))]
        [(keyword? sym)
         (error 'read-sig-tables (bad-text cx s (format "~a is not a type" sym)))]
        [opq (values opq env)]
        [q (values (ty:make-t_con (fst q) (snd q) '()) env)]
        [else (error 'read-sig-tables
                     (bad-text cx s (format "unknown type ~a" sym)))])))

  ;; (head arg ...): fun, a built-in or M:T, with at least one arg.
  (define (parse-applied cx s head args env)
    (let ([sym (or (syn-symbol head) (bad cx s "not a type"))])
      (cond
        [(eq? sym 'fun) (parse-fun-type cx s args env)]
        [(eq? sym 'values)
         (error 'read-sig-tables (bad-text cx s "values only as a result"))]
        [(type-var? sym)
         (error 'read-sig-tables
                (bad-text cx s "a type variable takes no arguments"))]
        [(keyword? sym)
         (error 'read-sig-tables (bad-text cx s (format "~a is not a type" sym)))]
        [(some? (hashtable-lookup (cx-opaques cx) sym))
         (error 'read-sig-tables
                (bad-text cx s (format "~a takes no arguments" sym)))]
        [(and (null? args) (some? (split-qualified sym)))
         (error 'read-sig-tables
                (bad-text cx s (format "(~a) with no arguments: write ~a" sym sym)))]
        [(and (null? args) (some? (builtin-type sym '())))
         (error 'read-sig-tables
                (bad-text cx s (format "~a takes no arguments" sym)))]
        [else
         (let-values ([(ts env1) (parse-types cx args env)])
           (let ([builtin (builtin-type sym ts)]
                 [q (split-qualified sym)])
             (cond
               [builtin (values builtin env1)]
               [(some? (builtin-type sym '()))
                (error 'read-sig-tables
                       (bad-text cx s (format "~a takes no arguments" sym)))]
               [(builtin-type-name? sym)
                (error 'read-sig-tables
                       (bad-text cx s (format "wrong number of arguments for ~a" sym)))]
               [q (values (ty:make-t_con (fst q) (snd q) ts) env1)]
               [else (error 'read-sig-tables
                            (bad-text cx s (format "unknown type ~a" sym)))])))])))

  ;; (fun (PARAM ...) RESULT), args the part after fun.
  (define (parse-fun-type cx s args env)
    (match args
      [(cons params-s (cons res-s ()))
       (let ([ps (or (syn-items params-s) (bad cx s "not (fun (PARAM ...) RESULT)"))])
         (let-values ([(fixed rest-s) (split-rest cx ps)])
           (parse-fun cx fixed rest-s res-s env)))]
      [else (error 'read-sig-tables
                   (bad-text cx s "not (fun (PARAM ...) RESULT)"))]))

  ;; Is sym one lower case letter?
  (define (type-var? sym)
    (let ([str (symbol->string sym)])
      (and (= (string-length str) 1)
           (char<=? #\a (string-ref str 0) #\z))))

  ;; Is sym a word of the format?
  (define (keyword? sym)
    (some? (memq sym '(fun values opaque special * -> :))))

  ;; Is s the symbol sym?
  (define (symbol-is? s sym)
    (let ([x (syn-symbol s)])
      (and x (eq? x sym))))

  ;;; Tables

  ;; The module of the opaque types of a table for library name: the
  ;; name written as one symbol, so (ychr runtime) gives |(ychr runtime)|.
  ;; It can't be a CHR module name, which has no spaces or parens.
  (define (library-module name)
    (string->symbol (format "~s" name)))

  ;; The table of library name, or none.
  (define (sigs-for-library tables name)
    ;; equal? is fine on a library name: a short list of symbols.
    (find (lambda (t) (equal? (sig-table-library t) name))
          (sig-tables-tables tables)))

  ;; The names of t with a type, in file order. Specials not included.
  (define (sig-table-names t)
    (map fst (sig-table-entries t)))

  ;; The types of name in t, one per count, or none.
  (define (sig-table-ref t name)
    (hashtable-lookup (sig-table-index t) name))

  ;; A sig fact for each name of t, in file order. Specials get none.
  (define (sig-table-facts t)
    (map (lambda (e) (sg:make-sf_value (sig-table-origin t) (fst e) (snd e)))
         (sig-table-entries t)))

  ;; A special fact for each special name of t, in file order.
  (define (sig-table-special-facts t)
    (map (lambda (name) (special-fact (sig-table-origin t) name))
         (sig-table-specials t)))

  ;; The kind of each special name. The CHR rules match on the kind:
  ;; they can't write a symbol (Note [Signature facts] in sigs.chr).
  (define special-kinds
    (list (pair 'not sg:sk_not)
          (pair 'values sg:sk_values)
          (pair 'apply sg:sk_apply)
          (pair 'error sg:sk_error)
          (pair 'raise sg:sk_raise)
          (pair 'format sg:sk_format)
          (pair 'printf sg:sk_printf)))

  ;; The special fact of name with origin. name is in special-kinds:
  ;; the tables only hold such names.
  (define (special-fact origin name)
    (let ([k (assq name special-kinds)])
      (assert k)
      (sg:make-sf_special origin name (snd k))))

  ;; The table of the names with origin, or none. Schema names have no
  ;; table: see schema->sigs in (checker schema).
  (define (origin-table tables origin)
    (let ([lib (match origin
                 [(sx:o_primitive) (some '(chezscheme))]
                 [(sx:o_std) (some '(vhc std))]
                 [(sx:o_library n) (some n)]
                 [(sx:o_match) none]
                 [(sx:o_schema _) none])])
      (if lib (sigs-for-library tables lib) none)))

  ;; The types of name with origin, as in ref_global(origin, name), or
  ;; none.
  (define (origin-sigs tables origin name)
    (let ([t (origin-table tables origin)])
      (if t (sig-table-ref t name) none)))

  ;; Is name with origin a special name?
  (define (origin-special? tables origin name)
    (let ([t (origin-table tables origin)])
      (and t (some? (memq name (sig-table-specials t)))))))
