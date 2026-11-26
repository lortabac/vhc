;;; Tests for (checker scope) and (checker schema): what imports bring
;;; in, the diags, the generated names and the r6rs: mapping.
(import (chezscheme) (tests harness) (vhc std)
        (checker read)
        (checker header)
        (checker schema)
        (checker scope)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types scope) scope:)
        (prefix (ychr ground-types check_schema) cs:)
        (prefix (ychr ground-types check_diag) diag:))

;;; Helpers

;; The source dirs of the library path: ".", build/gen and YCHR's
;; scheme dir.
(define roots (map car (library-directories)))

(define (new-env) (new-library-env roots "build/gen" '()))

;; The header of text, read as the file t.sls. The text must parse.
(define (parse text)
  (let-values ([(s diags) (read-library "t.sls" text)])
    (unless (and s (null? diags))
      (error 'parse "does not read" text))
    (let-values ([(h diags) (parse-header "t.sls" s)])
      (unless (and h (null? diags))
        (error 'parse "bad header" text))
      h)))

;; "(library (t) (export) (import " is 30 chars, so the first import
;; starts at column 31.
(define (with-imports imports)
  (string-append "(library (t) (export) (import " imports "))"))

;; The scope and diags of a library with these imports.
(define (scope-of imports)
  (library-scope! (new-env) (parse (with-imports imports))))

;; The scope and diags of a library that imports only lib, a library
;; name.
(define (lib-scope lib)
  (scope-of (format "~s" lib)))

(define (code->symbol c)
  (cond
    [(diag:bad_import? c) 'bad_import]
    [(diag:duplicate_import? c) 'duplicate_import]
    [(diag:missing_library? c) 'missing_library]
    [else 'other]))

;; (code line col) of a diag.
(define (diag-summary d)
  (let ([l (diag:diag-loc d)])
    (list (code->symbol (diag:diag-code d)) (sx:loc-line l) (sx:loc-col l))))

(define (origin->list o)
  (cond
    [(sx:o_primitive? o) '(primitive)]
    [(sx:o_std? o) '(std)]
    [(sx:o_match? o) '(match)]
    [(sx:o_library? o) (list 'library (sx:o_library-name o))]
    [(sx:o_schema? o) (list 'schema (sx:o_schema-module o))]
    [else (error 'origin->list "not an origin" o)]))

;; A binding as (origin original col), col that of its import.
(define (binding->list b)
  (and b
       (append (origin->list (scope:binding-origin b))
               (list (scope:binding-name b)
                     (sx:loc-col (scope:binding-import b))))))

;; The bindings of names in sc, as binding->list.
(define (refs sc names)
  (map (lambda (n) (binding->list (scope-ref sc n))) names))

;; Checks that imports give no diags, and returns refs of names.
(define (refs-ok! name imports names)
  (let-values ([(sc diags) (scope-of imports)])
    (check-equal! (string-append name ": no diags") '() (map diag-summary diags))
    (refs sc names)))

;; The diags of a library with these imports, as diag-summary.
(define (diags-of imports)
  (let-values ([(sc diags) (scope-of imports)])
    (map diag-summary diags)))

;; The message of the first diag of these imports.
(define (first-message imports)
  (let-values ([(sc diags) (scope-of imports)])
    (if (null? diags) "" (diag:diag-message (car diags)))))

;;; Built-ins

(check-equal! "chezscheme car" '((primitive car 31))
              (refs-ok! "chezscheme" "(chezscheme)" '(car)))

(check-equal! "rnrs char>=? is r6rs:char>=?" '((primitive r6rs:char>=? 31))
              (refs-ok! "rnrs" "(only (rnrs) char>=?)" '(char>=?)))

(check-equal! "rnrs car is car" '((primitive car 31))
              (refs-ok! "rnrs car" "(only (rnrs) car)" '(car)))

(check-equal! "rnrs sub-library" '((primitive assq 31))
              (refs-ok! "rnrs lists" "(rnrs lists)" '(assq)))

(check-equal! "chezscheme then rnrs car: same binding, keep the first"
              '((primitive car 31))
              (refs-ok! "same binding" "(chezscheme) (only (rnrs) car)" '(car)))

(check-equal! "the same binding twice through std" '((std pair 31) (std fst 53))
              (refs-ok! "std twice" "(only (vhc std) pair) (only (vhc std) pair fst)"
                       '(pair fst)))

(let-values ([(sc diags) (scope-of "(chezscheme) (rnrs)")])
  (check! "chezscheme and rnrs clash" (> (length diags) 10))
  (check! "chezscheme and rnrs: all duplicate_import at the rnrs"
          (for-all (lambda (d) (equal? (diag-summary d) '(duplicate_import 1 44))) diags))
  (let ([d (find (lambda (d)
                   (string=? (diag:diag-message d)
                             "char>=? is imported twice, as two different things"))
                 diags)])
    (check! "chezscheme and rnrs: char>=?" (and d #t))
    (when d
      (check-equal! "chezscheme and rnrs: note" '(((1 31) "first imported here"))
                    (map (lambda (n)
                           (list (list (sx:loc-line (diag:note-loc n))
                                       (sx:loc-col (diag:note-loc n)))
                                 (diag:note-message n)))
                         (diag:diag-details d)))))
  (check-equal! "chezscheme and rnrs: the first one stays" '((primitive char>=? 31))
                (refs sc '(char>=?))))

(check-equal! "rename onto a name in the same set"
              '((duplicate_import 1 31))
              (diags-of "(rename (only (chezscheme) car cdr) (car cdr))"))

(check-equal! "two renames to one name" '((duplicate_import 1 31))
              (diags-of "(rename (rnrs) (car x) (cdr x))"))

(check-equal! "duplicate: message" "x is imported twice, as two different things"
              (first-message "(rename (rnrs) (car x) (cdr x))"))

(check-equal! "r6rs:case clashes with case" '((duplicate_import 1 55))
              (diags-of "(only (rnrs base) case) (only (chezscheme) case)"))

(check-equal! "missing rnrs library" '((missing_library 1 31))
              (diags-of "(rnrs nosuch)"))

(check-equal! "missing rnrs library: message" "library (rnrs nosuch) not found"
              (first-message "(rnrs nosuch)"))

;;; Import sets

(let-values ([(sc diags) (scope-of "(only (rnrs) car nosuch cdr)")])
  (check-equal! "only: a missing name" '((bad_import 1 48)) (map diag-summary diags))
  (check-equal! "only: missing name: message" "nosuch is not in this import set"
                (diag:diag-message (car diags)))
  (check-equal! "only: the rest comes in" '(car cdr) (scope-names sc)))

(check-equal! "only: two missing names" '((bad_import 1 44) (bad_import 1 52))
              (diags-of "(only (rnrs) nosuch1 nosuch2)"))

(let-values ([(sc diags) (scope-of "(only (rename (rnrs) (car kar)) car)")])
  (check-equal! "only: a name renamed away" '((bad_import 1 63)) (map diag-summary diags))
  (check-equal! "only: a name renamed away: nothing comes in" '() (scope-names sc)))

(let-values ([(sc diags) (scope-of "(except (rnrs lists) assq nosuch)")])
  (check-equal! "except: a missing name" '((bad_import 1 57)) (map diag-summary diags))
  (check-equal! "except: the rest comes in" '(#f (primitive assv 31))
                (refs sc '(assq assv))))

(let-values ([(sc diags) (scope-of "(rename (only (rnrs) car) (car kar) (nosuch x))")])
  (check-equal! "rename: a missing name" '((bad_import 1 67)) (map diag-summary diags))
  (check-equal! "rename: the rest comes in" '(kar) (scope-names sc)))

(check-equal! "prefix over rename over only"
              '((primitive car 31) (primitive cdr 31))
              (refs-ok! "nested" "(prefix (rename (only (rnrs) car cdr) (car kar)) p:)"
                       '(p:kar p:cdr)))

(let-values ([(sc diags) (scope-of "(prefix (rename (only (rnrs) car) (car kar)) p:)")])
  (check-equal! "nested: only the new names" '(p:kar) (scope-names sc)))

(check-equal! "for: the loc of the for" '((primitive car 31))
              (refs-ok! "for" "(for (only (rnrs) car) run)" '(car)))

;;; Source libraries

(check-equal! "std and match"
              '((std pair 31) (std some? 31) (match match 41))
              (refs-ok! "std" "(vhc std) (vhc match)" '(pair some? match)))

(check-equal! "project library from source"
              '((library (tests unit data scope dep) f 31)
                (library (tests unit data scope dep) g 31))
              (refs-ok! "project" "(tests unit data scope dep)" '(f g)))

(check-equal! "project library not found" '((missing_library 1 37))
              (diags-of "(only (tests unit data scope nosuch) f)"))

(check-equal! "not found: message" "library (tests unit data scope nosuch) not found"
              (first-message "(tests unit data scope nosuch)"))

(check-equal! "a file that holds another library: message"
              (string-append "tests/unit/data/scope/other-name.sls holds library"
                             " (tests unit data scope something-else),"
                             " not (tests unit data scope other-name)")
              (first-message "(tests unit data scope other-name)"))

(check-equal! "a library with errors" '((missing_library 1 31))
              (diags-of "(tests unit data scope broken)"))

(check-equal! "a library with errors: message"
              (string-append "library (tests unit data scope broken) has errors"
                             " (tests/unit/data/scope/broken.sls)")
              (first-message "(tests unit data scope broken)"))

(check-equal! "runtime and generated, through only"
              '((library (ychr runtime) ground? 31)
                (library (ychr generated checker) checker 61))
              (refs-ok! "trusted"
                       (string-append "(only (ychr runtime) ground?)"
                                      " (only (ychr generated checker) checker)")
                       '(ground? checker)))

;; (vhc runtime prims) is trusted: its names have the library as
;; origin, read from its header.
(check-equal! "runtime prims, through only"
              '((library (vhc runtime prims) arity-mask 31))
              (refs-ok! "runtime prims" "(only (vhc runtime prims) arity-mask)"
                        '(arity-mask)))

(let-values ([(sc diags)
              (scope-of "(only (vhc runtime prims) arity-mask prims-variant)")])
  (check-equal! "runtime prims: scope->lines"
                '("value arity-mask library (vhc runtime prims) arity-mask"
                  "value prims-variant library (vhc runtime prims) prims-variant")
                (scope->lines sc)))

(check-equal! "runtime exception, through only"
              '((library (vhc runtime exception) haskell-exception? 31))
              (refs-ok! "runtime exception"
                        "(only (vhc runtime exception) haskell-exception?)"
                        '(haskell-exception?)))

;; A header given to the env is used, with no file.
(let* ([h (parse "(library (tests unit data scope given) (export z) (import))")]
       [env (new-library-env roots "build/gen" (list h))]
       [user (parse (with-imports "(tests unit data scope given)"))])
  (let-values ([(sc diags) (library-scope! env user)])
    (check-equal! "given header: no diags" '() (map diag-summary diags))
    (check-equal! "given header" '((library (tests unit data scope given) z 31))
                  (refs sc '(z)))))

;; Each import of a missing library gets its diag.
(check-equal! "missing twice" '((missing_library 1 31) (missing_library 1 50))
              (diags-of "(a b nosuch) (only (a b nosuch) x)"))

(check-equal! "clash of a project name and a built-in" '((duplicate_import 1 68))
              (diags-of (string-append "(only (tests unit data scope dep) f)"
                                       " (rename (only (rnrs) car) (car f))")))

;;; Generated libraries

(let-values ([(sc diags) (scope-of "(prefix (ychr ground-types shapes) s:)")])
  (check-equal! "schema: no diags" '() (map diag-summary diags))
  (check-equal! "schema values"
                '((schema shapes make-circle 31) (schema shapes dot 31)
                  (schema shapes circle? 31) (schema shapes shape-type? 31)
                  (schema shapes node-with-left 31) #f)
                (refs sc '(s:make-circle s:dot s:circle? s:shape-type? s:node-with-left
                           s:circle)))
  (let ([c (scope-con sc 's:circle)])
    (check-equal! "schema con" '(shapes circle 31)
                  (and c (list (scope:con-module c) (scope:con-name c)
                               (sx:loc-col (scope:con-import c))))))
  (check-equal! "schema con: nullary" #t (and (scope-con sc 's:dot) #t))
  (check-equal! "schema con: not a value name" #f (scope-con sc 's:circle?)))

(let-values ([(sc diags)
              (scope-of "(chezscheme) (prefix (ychr ground-types shapes) s:)")])
  (let ([sch (scope-schema sc 'shapes)])
    (check-equal! "scope-schema: an imported schema" 'shapes
                  (and sch (cs:schema-module sch))))
  (check-equal! "scope-schema: not imported" #f (scope-schema sc 'sample_core))
  (check-equal! "scope-schema: not a schema" #f (scope-schema sc 'chezscheme))
  (check-equal! "scope-con-arity" '(2 0 3 9)
                (map (lambda (name) (scope-con-arity sc (scope-con sc name)))
                     '(s:point s:dot s:rect s:wide))))

(let-values ([(sc diags)
              (scope-of "(for (prefix (ychr ground-types shapes) s:) run)")])
  (check-equal! "schema under for: no diags" '() (map diag-summary diags))
  (let ([c (scope-con sc 's:circle)])
    (check-equal! "schema under for: con" '(shapes circle 31)
                  (and c (list (scope:con-module c) (scope:con-name c)
                               (sx:loc-col (scope:con-import c)))))))

(define shapes-import "(prefix (ychr ground-types shapes) s:)")

(let-values ([(sc diags) (scope-of (string-append shapes-import " " shapes-import))])
  (check-equal! "schema twice: no diags" '() (map diag-summary diags))
  (let ([c (scope-con sc 's:circle)])
    (check-equal! "schema twice: the first con stays" '(shapes circle 31)
                  (and c (list (scope:con-module c) (scope:con-name c)
                               (sx:loc-col (scope:con-import c)))))))

(check-equal! "positional fields"
              '((schema shapes make-pt 31) (schema shapes pt? 31) (schema shapes pt-1 31)
                (schema shapes pt-2 31) (schema shapes pos-type? 31) #f)
              (let-values ([(sc diags) (scope-of shapes-import)])
                (refs sc '(s:make-pt s:pt? s:pt-1 s:pt-2 s:pos-type? s:pt-with-1))))

(check-equal! "missing schema" '((missing_library 1 39))
              (diags-of "(prefix (ychr ground-types nosuch) n:)"))

(check-equal! "missing schema: message"
              (string-append "library (ychr ground-types nosuch) not found:"
                             " no build/gen/ychr/ground-types/nosuch.schema.scm")
              (first-message "(prefix (ychr ground-types nosuch) n:)"))

(define fixture-dir "tests/unit/data/scope")

(check-equal! "a type with no constructors listed still has T-type?" '(t-type?)
              (schema-value-names (read-schema fixture-dir 'nocons)))
(check-equal! "no schema file" #f (read-schema fixture-dir 'nosuch))

;; The irritants of the error that (read-schema fixture-dir m) raises,
;; or 'no-error.
(define (schema-error m)
  (guard (e [(irritants-condition? e) (condition-irritants e)])
    (read-schema fixture-dir m)
    'no-error))

;; What schema-error gives for the fixture m, before the bad part: the
;; path of m.
(define (bad-part m)
  (list (schema-path fixture-dir m)))

(check-equal! "a schema of another module raises"
              (append (bad-part 'other) '((module wrong)))
              (schema-error 'other))
(check-equal! "a schema of version 1 raises" (append (bad-part 'v1) '(1))
              (schema-error 'v1))
(check-equal! "a string name in a schema raises" (append (bad-part 'strname) '("a b"))
              (schema-error 'strname))
(check-equal! "a constructor with no scheme names raises"
              (append (bad-part 'noscheme) '((field x int (scheme c-x c-with-x))))
              (schema-error 'noscheme))
(check-equal! "a labelled field with no update raises"
              (append (bad-part 'noset) '((scheme c-x)))
              (schema-error 'noset))
(check-equal! "an unlabelled field with an update raises"
              (append (bad-part 'posset) '((scheme c-1 c-with-1)))
              (schema-error 'posset))
(check-equal! "a predicate with no ? raises" (append (bad-part 'badpred) '((scheme c c)))
              (schema-error 'badpred))
(check-equal! "two type predicates raise"
              (append (bad-part 'twopreds) '((scheme t-type? t-type2?)))
              (schema-error 'twopreds))
(check-equal! "a constructor with one scheme name raises"
              (append (bad-part 'ctorone) '((scheme c?)))
              (schema-error 'ctorone))
(check-equal! "a constructor with three scheme names raises"
              (append (bad-part 'ctorthree) '((scheme make-c c? c-x)))
              (schema-error 'ctorthree))
(check-equal! "an unlabelled field with no accessor raises"
              (append (bad-part 'posnone) '((scheme)))
              (schema-error 'posnone))
(check-equal! "a labelled field with three names raises"
              (append (bad-part 'labelthree) '((scheme c-x c-with-x c-y)))
              (schema-error 'labelthree))
(check-equal! "a type predicate on an opaque type raises"
              (append (bad-part 'opaquescheme) '(opaque))
              (schema-error 'opaquescheme))
;; YCHR escapes 9lives in the library name, so the module is a string
;; in the schema (Note [Generated names]).
(check-equal! "an escaped module name raises"
              (append (bad-part '__u39__lives) '("9lives"))
              (schema-error '__u39__lives))

;; The names come from the schema, not from the source names (Note
;; [Generated names]): names.schema.scm has names YCHR escapes, and
;; vhc-core.
(let ([sc (read-schema fixture-dir 'names)])
  (check-equal! "schema names as listed"
                '(make-a__u2f__b a__u2f__b? a__u2f__b-x__u2f__y a__u2f__b-with-x__u2f__y
                  vhc-core vhc-core? t-type? make-p p? p-1 p-type?)
                (schema-value-names sc))
  (check-equal! "constructors: source names" '(a/b vhc-core p) (schema-ctor-names sc))
  (check-equal! "constructors: pattern heads"
                '((a__u2f__b . a/b) (vhc-core . vhc-core) (p . p))
                (schema-ctor-heads sc)))

(define names-import "(prefix (ychr ground-types names) n:)")

(let-values ([(sc diags)
              (library-scope! (new-library-env roots fixture-dir '())
                              (parse (with-imports names-import)))])
  (check-equal! "escaped names: no diags" '() (map diag-summary diags))
  (check-equal! "escaped names: values"
                '((schema names make-a__u2f__b 31) (schema names vhc-core? 31) #f)
                (refs sc '(n:make-a__u2f__b n:vhc-core? n:make-a/b)))
  (check-equal! "escaped names: the con is under its pattern head"
                '((names a/b) (names vhc-core) #f)
                (map (lambda (name)
                       (let ([c (scope-con sc name)])
                         (and c (list (scope:con-module c) (scope:con-name c)))))
                     '(n:a__u2f__b n:vhc-core n:a/b))))

;;; checked-imports

(let-values ([(sc diags) (scope-of "(only (ychr var) term-arg) (only (rnrs) car)")])
  (check-equal! "checked-imports diags come first" '((bad_import 1 37))
                (map diag-summary diags))
  (check-equal! "checked-imports: the bad import brings nothing" '(car)
                (scope-names sc)))

(check-equal! "D131 diag" '((bad_import 1 31))
              (diags-of "(ychr ground-types shapes)"))

;;; library-kind

(check-equal! "library kinds"
              '(#t #t #t #t #t #t #t #t #t #t #t)
              (list (scope:k_chez? (library-kind '(chezscheme)))
                    (scope:k_rnrs? (library-kind '(rnrs lists)))
                    (scope:k_std? (library-kind '(vhc std)))
                    (scope:k_match? (library-kind '(vhc match)))
                    (eq? 'sx (scope:k_ground-module
                              (library-kind '(ychr ground-types sx))))
                    (scope:k_trusted? (library-kind '(ychr runtime)))
                    (scope:k_trusted? (library-kind '(ychr generated checker)))
                    (scope:k_trusted? (library-kind '(vhc runtime prims)))
                    (scope:k_trusted? (library-kind '(vhc runtime exception)))
                    (scope:k_project? (library-kind '(vhc runtime thunk)))
                    (scope:k_project? (library-kind '(checker read)))))

;;; Paths

(check-equal! "normalize-path"
              '("x" "a/b" "a/b" "a" "/a" "." "." "../a" "a/../b" "/" "/a/b")
              (map normalize-path
                   '("./x" "a/./b" "a//b" "a/" "/a" "." "" "../a" "a/../b" "/"
                     "//a/./b/")))

(check-equal! "library-file with root ." "checker/read.sls"
              (library-file '(".") '(checker read)))
(check-equal! "library-file with root ./" "checker/read.sls"
              (library-file '("./") '(checker read)))
(check-equal! "library-file: the first root that has it" "checker/read.sls"
              (library-file '("nosuch" ".") '(checker read)))
(check! "library-file: none" (not (library-file '(".") '(checker nosuch))))

;;; Cross-checks with Chez

(define (name<? a b) (string<? (symbol->string a) (symbol->string b)))

(define (sorted names) (list-sort name<? names))

;; The modules with a schema in build/gen.
(define schema-modules
  (let ([suffix ".schema.scm"])
    (map (lambda (f)
           (string->symbol (substring f 0 (- (string-length f) (string-length suffix)))))
         (filter (lambda (f)
                   (let ([n (string-length f)] [m (string-length suffix)])
                     (and (> n m) (string=? (substring f (- n m) n) suffix))))
                 (directory-list "build/gen/ychr/ground-types")))))

(check! "some schemas" (>= (length schema-modules) 6))

(for-each
 (lambda (m)
   (let ([lib (list 'ychr 'ground-types m)]
         [sc (read-schema "build/gen" m)])
     ;; environment loads the library, so library-exports works.
     (environment lib)
     (check-equal! (format "~a: names as in the generated library" m)
                   (sorted (library-exports lib))
                   (sorted (schema-value-names sc)))))
 schema-modules)

(let ([sc (read-schema "build/gen" 'shapes)])
  (check-equal! "shapes constructors"
                '(red green blue point dot circle square rect group leaf node wide pt)
                (schema-ctor-names sc)))

;; The scope keeps the sig facts of each schema it imports. Two scopes
;; of one env share them: the schema is converted once.
(let* ([env (new-env)]
       [imports "(prefix (ychr ground-types shapes) s:)"])
  (let-values ([(sc1 d1) (library-scope! env (parse (with-imports imports)))]
               [(sc2 d2) (library-scope! env (parse (with-imports imports)))]
               [(facts msgs) (schema->sigs (read-schema "build/gen" 'shapes))])
    (check-equal! "schema facts: no diags" '() (append d1 d2))
    (check-equal! "schema facts: as many as schema->sigs gives" (length facts)
                  (length (scope-schema-facts sc1 'shapes)))
    (check! "schema facts: converted once per env"
            (eq? (scope-schema-facts sc1 'shapes) (scope-schema-facts sc2 'shapes)))))

;; Checks our r6rs: mapping for every (rnrs ...) library. Chez refuses
;; two bindings with one name, so these load only if it is right.
(define rnrs-libs
  (filter (lambda (n) (eq? (car n) 'rnrs)) (library-list)))

(check! "some rnrs libraries" (> (length rnrs-libs) 20))

(for-each
 (lambda (lib)
   (let-values ([(sc diags) (lib-scope lib)])
     (let* ([names (scope-names sc)]
            [mapped (filter (lambda (n)
                              (not (eq? n (scope:binding-name (scope-ref sc n)))))
                            names)]
            [plain (filter (lambda (n) (not (memq n mapped))) names)])
       (check-equal! (format "~s: no diags" lib) '() diags)
       (check! (format "~s: r6rs: names are Chez's" lib)
               (guard (e [else #f])
                 (eval `(library (scope-test ,@lib mapped) (export)
                          (import (chezscheme)
                                  (rename (only ,lib ,@mapped)
                                          ,@(map (lambda (n)
                                                   (list n (scope:binding-name
                                                            (scope-ref sc n))))
                                                 mapped)))))
                 #t))
       (check! (format "~s: other names are Chez's" lib)
               (guard (e [else #f])
                 (eval `(library (scope-test ,@lib plain) (export)
                          (import (chezscheme) (only ,lib ,@plain))))
                 #t)))))
 rnrs-libs)

(check-equal! "57 r6rs: names over all (rnrs ...) libraries" 57
              (let ([seen (make-eq-hashtable)])
                (for-each
                 (lambda (lib)
                   (let-values ([(sc diags) (lib-scope lib)])
                     (for-each (lambda (n)
                                 (let ([o (scope:binding-name (scope-ref sc n))])
                                   (unless (eq? n o) (hashtable-set! seen o #t))))
                               (scope-names sc))))
                 rnrs-libs)
                (hashtable-size seen)))

;;; Golden dumps

;; The .sls files in dir that have a .scope file next to them.
(define (golden-files dir)
  (filter (lambda (f) (file-exists? (string-append (path-root f) ".scope")))
          (map (lambda (f) (string-append dir "/" f))
               (filter (lambda (f) (string=? (path-extension f) "sls"))
                       (list-sort string<? (directory-list dir))))))

(define (lines->string lines)
  (apply string-append (map (lambda (l) (string-append l "\n")) lines)))

(check-equal! "golden files" 2 (length (golden-files "tests/unit/data/scope")))

(for-each
 (lambda (path)
   (let-values ([(s read-diags) (read-library path (read-file->string path))])
     (let-values ([(h diags) (parse-header path s)])
       (let-values ([(sc scope-diags) (library-scope! (new-env) h)])
         (check-equal! (string-append path ": no diags") '()
                       (map diag-summary (append read-diags diags scope-diags)))
         (check-equal! (string-append path ": scope dump")
                       (read-file->string (string-append (path-root path) ".scope"))
                       (lines->string (scope->lines sc)))))))
 (golden-files "tests/unit/data/scope"))
