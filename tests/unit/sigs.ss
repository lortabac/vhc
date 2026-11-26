;;; Tests for (checker sigs) and schema->sigs of (checker schema): the
;;; table format and its errors, the real tables, the types of schema
;;; names, and the sig facts in a session.
(import (chezscheme) (tests harness) (tests unit-util) (vhc std) (vhc match)
        (checker sigs)
        (checker schema)
        (prefix (ychr ground-types ty) ty:)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types sigs) sg:)
        (prefix (ychr ground-types check_schema) cs:)
        (only (ychr runtime) make-var deep-deref)
        (only (ychr generated checker) checker
              sigs:tell_sigs/1 checker:ty_text_of/2
              checker:sig_of/3 checker:con_sig_of/3)
        ;; Load them, for library-exports.
        (only (vhc runtime prims) prims-variant)
        (only (vhc runtime exception) haskell-exception?))

;;; Helpers

(define session (checker))

;; The text of t.
(define (text t)
  (let ([out (make-var session)])
    (checker:ty_text_of/2 session t out)
    (deep-deref out)))

;; The strings with sep between them.
(define (join sep strs)
  (if (null? strs)
      ""
      (fold-left (lambda (acc s) (string-append acc sep s)) (car strs) (cdr strs))))

;; The library of the inline tables. Tables are only for libraries that
;; checked code may import, so it is a (ychr generated X).
(define t-lib '(ychr generated t))

;; The tables of one inline table text, as the file t.scm.
(define (tables-of src)
  (read-sig-tables (list (cons "t.scm" src))))

;; A table text for t-lib, with items, one per line from line 2.
(define (table . items)
  (string-append "(signatures (ychr generated t)\n" (join "\n" items) ")"))

;; The table of t-lib in tables.
(define (t-table tables)
  (let ([t (sigs-for-library tables t-lib)])
    (unless t (error 't-table "no table"))
    t))

;; The sigs of name in a table with items.
(define (sigs-of name . items)
  (sig-table-ref (t-table (tables-of (apply table items))) name))

;; The texts of the sigs of name in a table with items.
(define (texts name . items)
  (let ([sigs (apply sigs-of name items)])
    (if sigs (map text sigs) 'missing)))

;; The message of what thunk raises, or #f if it doesn't raise.
(define (raised-message thunk)
  (guard (c [(condition? c)
             (if (message-condition? c) (condition-message c) "no message")])
    (thunk)
    #f))

;; Does m have "path:LINE:COL:" in it?
(define (has-loc? m path)
  (let ([n (string-length m)] [p (string-length path)])
    (define (digits-then-colon i)   ; the index after "123:", or #f
      (let loop ([j i])
        (cond
          [(and (< j n) (char-numeric? (string-ref m j))) (loop (+ j 1))]
          [(and (> j i) (< j n) (char=? (string-ref m j) #\:)) (+ j 1)]
          [else #f])))
    (let loop ([i 0])
      (cond
        [(> (+ i p) n) #f]
        [(and (string=? (substring m i (+ i p)) path)
              (let ([j (digits-then-colon (+ i p))])
                (and j (digits-then-colon j))))
         #t]
        [else (loop (+ i 1))]))))

;; Checks that the table with items raises, with a message that has
;; t.scm:LINE:COL: and the text expect.
(define (check-bad! name expect . items)
  (let ([m (raised-message (lambda () (tables-of (apply table items))))])
    (check! name (and (string? m) (has-loc? m "t.scm:") (contains? m expect) #t))))

;; Checks that sources raise, with path:LINE:COL: and expect.
(define (check-bad-sources! name path expect sources)
  (let ([m (raised-message (lambda () (read-sig-tables sources)))])
    (check! name (and (string? m) (has-loc? m path) (contains? m expect) #t))))

;;; Format

(check-equal! "function" '("number string → bool")
              (texts 'f "(f (number string) -> bool)"))
(check-equal! "no params" '("() → void") (texts 'f "(f () -> void)"))
(check-equal! "value" '("opt(α)") (texts 'v "(v : (opt a))"))
(check-equal! "value: a function type" '("number → number")
              (texts 'v "(v : (fun (number) number))"))
(check-equal! "value: a function type with a rest" '("α* → β")
              (texts 'v "(v : (fun (a *) b))"))
(check-equal! "per count" '("(α → β) list(α) → list(β)"
                            "(α β → γ) list(α) list(β) → list(γ)")
              (texts 'map "(map ((fun (a) b) (list a)) -> (list b)"
                     "     ((fun (a b) c) (list a) (list b)) -> (list c))"))
(check-equal! "rest" '("number* → number") (texts '+ "(+ (number *) -> number)"))
(check-equal! "fixed and rest" '("number number* → number")
              (texts '- "(- (number number *) -> number)"))
(check-equal! "values" '("α β → values(α, β)") (texts 'f "(f (a b) -> (values a b))"))
(check-equal! "no values" '("() → values()") (texts 'f "(f () -> (values))"))
(check-equal! "fun with a rest" '("(number* → number) → bool")
              (texts 'f "(f ((fun (number *) number)) -> bool)"))
(check-equal! "fun returning values" '("(α → values(α, α)) → void")
              (texts 'f "(f ((fun (a) (values a a))) -> void)"))
(check-equal! "plain built-ins"
              '("number string bool symbol char void datum any condition → void")
              (texts 'f (string-append "(f (number string bool symbol char void datum"
                                       " any condition) -> void)")))
(check-equal! "built-ins with args"
              (list (string-append "list(α) opt(α) pair(α, β) box(α) vector(α)"
                                   " hashtable(α, β) parameter(α) → void"))
              (texts 'g (string-append "(g ((list a) (opt a) (pair a b) (box a)"
                                       " (vector a) (hashtable a b) (parameter a))"
                                       " -> void)")))

(let ([f (car (sigs-of 'f (string-append "(f (textual_port binary_port annotation"
                                         " source_object sfd) -> void)")))])
  (check-equal! "scheme opaques: text"
                "textual_port binary_port annotation source_object sfd → void"
                (text f))
  (check-equal! "scheme opaques: module scheme"
                '(scheme scheme scheme scheme scheme)
                (map ty:t_opaque-module (ty:t_fun-args f))))

(let* ([ts (read-sig-tables
            (list (cons "a.scm" (table "(opaque session var)"
                                       "(make-var (session) -> var)"))
                  (cons "b.scm" (string-append
                                 "(signatures (ychr generated u)"
                                 " (run (session (fun (var) void)) -> void))"))))]
       [mv (car (sig-table-ref (t-table ts) 'make-var))]
       [run (car (sig-table-ref (sigs-for-library ts '(ychr generated u)) 'run))])
  (check-equal! "opaque: text" "session → var" (text mv))
  (check-equal! "opaque: module of its table"
                (list (library-module t-lib) 'var)
                (let ([r (ty:one-type (ty:t_fun-res mv))])
                  (list (ty:t_opaque-module r) (ty:t_opaque-name r))))
  (check-equal! "library-module" "(ychr generated t)"
                (symbol->string (library-module t-lib)))
  (check-equal! "opaque from another table, in a fun too" "session (var → void) → void"
                (text run))
  (check-equal! "opaque from another table: same type"
                (ty:t_opaque-module (car (ty:t_fun-args mv)))
                (ty:t_opaque-module (car (ty:t_fun-args run)))))

(check-equal! "schema types" '("sx:library sx:at(α) → void")
              (texts 'f "(f (sx:library (sx:at a)) -> void)"))
(let ([c (car (ty:t_fun-args (car (sigs-of 'f "(f ((sx:at a)) -> void)"))))])
  (check-equal! "schema type: t_con" (list 'sx 'at 1)
                (list (ty:t_con-module c) (ty:t_con-name c) (length (ty:t_con-args c)))))

(check-equal! "numbering by first appearance" '(0 1)
              (map ty:t_gen-index (ty:t_fun-args (car (sigs-of 'f "(f (b a) -> a)")))))
(check-equal! "each SIG numbered from 0" '((0) (0 0))
              (map (lambda (t) (map ty:t_gen-index (ty:t_fun-args t)))
                   (sigs-of 'f "(f (b) -> b (z z) -> z)")))
(check-equal! "a variable used once" '("α → number") (texts 'f "(f (a) -> number)"))

(let ([t (t-table (tables-of (table "(b () -> void)" "(a : number)" "(c () -> void)")))])
  (check-equal! "names in file order" '(b a c) (sig-table-names t))
  (check-equal! "facts in file order" '(b a c) (map sg:sf_value-name (sig-table-facts t)))
  (check-equal! "facts: origin" "(ychr generated t)"
                (let ([o (sg:sf_value-origin (car (sig-table-facts t)))])
                  (format "~s" (sx:o_library-name o))))
  (check-equal! "unknown name" #f (sig-table-ref t 'nosuch)))

;;; Special names

(let ([t (t-table (tables-of (table "(special format apply)" "(f () -> void)"
                                    "(special raise)")))])
  (check-equal! "specials in file order" '(format apply raise) (sig-table-specials t))
  (check-equal! "specials have no type" #f (sig-table-ref t 'format))
  (check-equal! "specials are not names" '(f) (sig-table-names t))
  (check-equal! "specials get no fact" '(f) (map sg:sf_value-name (sig-table-facts t))))

;;; Errors

(check-bad! "unknown type" "unknown type foo" "(f (foo) -> void)")
(check-bad! "unknown type: entry in the message" "(f (foo) -> void)" "(f (foo) -> void)")
(check-bad! "line and col" "t.scm:2:5:" "(f (foo) -> void)")
(check-bad! "(list a b)" "wrong number of arguments for list" "(f ((list a b)) -> void)")
(check-bad! "(list)" "wrong number of arguments for list" "(f ((list)) -> void)")
(check-bad! "bare list" "list needs arguments" "(f (list) -> void)")
(check-bad! "(number)" "number takes no arguments" "(f ((number)) -> void)")
(check-bad! "(number a)" "number takes no arguments" "(f ((number a)) -> void)")
(check-bad! "(sx:library)" "(sx:library) with no arguments" "(f ((sx:library)) -> void)")
(check-bad! "opaque with args" "sess takes no arguments"
            "(opaque sess)" "(f ((sess a)) -> void)")
(check-bad! "variable with args" "a type variable takes no arguments"
            "(f ((a b)) -> void)")
(check-bad! "bad fun" "not (fun (PARAM ...) RESULT)" "(f ((fun a b)) -> void)")
(check-bad! "fun with no result" "not (fun (PARAM ...) RESULT)" "(f ((fun (a))) -> void)")
(check-bad! "bare fun" "fun is not a type" "(f (fun) -> void)")
(check-bad! "* first" "* must come once" "(f (* number) -> void)")
(check-bad! "* alone" "* must come once" "(f (*) -> void)")
(check-bad! "* twice" "* must come once" "(f (number * *) -> void)")
(check-bad! "* not last" "* must come once" "(f (number * string) -> void)")
(check-bad! "values as a param" "values only as a result" "(f ((values a b)) -> void)")
(check-bad! "bare values" "values is not a type" "(f (values) -> void)")
(check-bad! "keyword with args" "opaque is not a type" "(f ((opaque a)) -> void)")
(check-bad! "unknown type with args" "unknown type foo" "(f ((foo a)) -> void)")
(check-bad! "not a type" "not a type in (f (1) -> void)" "(f (1) -> void)")
(check-bad! "values of one" "(values T) with one type" "(f () -> (values a))")
(check-bad! "empty entry" "not (NAME : TYPE) or (NAME (PARAM ...) -> RESULT ...) in ()"
            "()")
(check-bad! "value with no type" "not (NAME : TYPE)" "(v :)")
(check-bad! "no signature" "not (NAME : TYPE)" "(f)")
(check-bad! "no arrow" "not (PARAM ...) -> RESULT" "(f (a) a)")
(check-bad! "no result" "not (PARAM ...) -> RESULT" "(f (a) ->)")
(check-bad! "not a list" "not (NAME : TYPE)" "f")
(check-bad! "name twice" "f twice" "(f () -> void)" "(f (a) -> void)")
(check-bad! "opaque twice" "opaque sess declared twice" "(opaque sess sess)")
(check-bad! "opaque built-in" "number can't be an opaque name" "(opaque number)")
(check-bad! "opaque one letter" "a can't be an opaque name" "(opaque a)")
(check-bad! "opaque with a colon" "m:t can't be an opaque name" "(opaque m:t)")
(check-bad! "opaque word of the format" "special can't be an opaque name"
            "(opaque special)")
(check-bad! "opaque with no names" "opaque with no names" "(opaque)")
(check-bad! "special with no names" "special with no names" "(special)")
(check-bad! "special twice" "format twice" "(special format format)")
(check-bad! "special and entry" "format twice" "(special format)" "(format () -> void)")
(check-bad! "unknown special" "unknown special name f" "(special f)")
(check-bad! "special not a symbol" "a special name must be a symbol" "(special (f))")
(check-bad! "overlapping counts" "two signatures take the same number"
            "(f (number) -> a (number *) -> a)")
(check-bad! "same count twice" "two signatures take the same number"
            "(f (number) -> a (string) -> a)")
(check-bad! "two rests" "two signatures take the same number"
            "(f (number *) -> a (string string *) -> a)")
(check-equal! "counts that don't overlap" 2
              (length (sigs-of 'f "(f (a) -> a (b b b *) -> b)")))

;; A ~ in a message is printed as is, and so by display-condition too.
(let* ([m (raised-message (lambda () (tables-of (table "(f (a~b) -> void)"))))]
       [shown (guard (c [#t (call-with-string-output-port
                             (lambda (p) (display-condition c p)))])
                (tables-of (table "(f (a~b) -> void)"))
                "")])
  (check! "~ in a message" (and (string? m) (contains? m "unknown type a~b") #t))
  (check! "~ in a message: display-condition" (contains? shown "unknown type a~b")))

(define (check-no-table! name src)
  (let ([m (raised-message (lambda () (tables-of src)))])
    (check! name (and (string? m)
                      (has-loc? m "t.scm:")
                      (contains? m "no table for library")
                      #t))))

(check-no-table! "table for (rnrs base)" "(signatures (rnrs base) (f () -> void))")
(check-no-table! "table for (vhc match)" "(signatures (vhc match) (f () -> void))")
(check-no-table! "table for a project library" "(signatures (foo bar) (f () -> void))")
(check-no-table! "table for a ground-types library"
                 "(signatures (ychr ground-types sx) (f () -> void))")
(check-no-table! "table for (ychr var)" "(signatures (ychr var) (f () -> void))")
(check! "table for (ychr runtime)"
        (some? (sigs-for-library (tables-of "(signatures (ychr runtime) (f () -> void))")
                                 '(ychr runtime))))

(check-bad-sources! "two tables for one library" "b.scm:" "a second table"
                    (list (cons "a.scm" (table "(f () -> void)"))
                          (cons "b.scm" (table "(g () -> void)"))))
(check-bad-sources! "opaque declared in two tables" "b.scm:" "declared twice"
                    (list (cons "a.scm" (table "(opaque sess)"))
                          (cons "b.scm" "(signatures (ychr generated u) (opaque sess))")))
(check-bad-sources! "the first bad table is reported" "a.scm:" "unknown type"
                    (list (cons "a.scm" (table "(f (foo) -> void)"))
                          (cons "b.scm"
                                "(signatures (ychr generated u) (g (bar) -> void))")))

(let ([m (raised-message
          (lambda () (tables-of "(signatures (ychr generated t) (f () -> void)")))])
  (check! "a table that doesn't read" (and (string? m) (has-loc? m "t.scm:") #t)))
(let ([m (raised-message (lambda () (tables-of "(sigs (ychr generated t))")))])
  (check! "not a signatures form" (and (string? m) (contains? m "not (signatures") #t)))
(let ([m (raised-message (lambda () (tables-of "(signatures () (f () -> void))")))])
  (check! "empty library name" (and (string? m) (contains? m "bad library name") #t)))

;;; Loading from a dir

(let ([ts (load-sig-tables "tests/unit/data/sigs/tables")])
  (check-equal! "load: a table, dot files skipped" '(f)
                (sig-table-names (t-table ts))))
(let ([m (raised-message
          (lambda () (load-sig-tables "tests/unit/data/sigs/tables-bad")))])
  (check! "load: a bad table names its file"
          (and (string? m) (has-loc? m "tests/unit/data/sigs/tables-bad/bad.scm:")
               (contains? m "unknown type nosuch") #t)))

;;; The real tables

(define real (load-sig-tables "checker/prims"))

(define (real-table lib)
  (let ([t (sigs-for-library real lib)])
    (unless t (error 'real-table "no table" lib))
    t))

(define (sorted syms)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b))) syms))

(check-equal! "std: every export has an entry, and nothing else"
              (sorted (library-exports '(vhc std)))
              (sorted (sig-table-names (real-table '(vhc std)))))

(check-equal! "runtime prims: every export has an entry, and nothing else"
              (sorted (library-exports '(vhc runtime prims)))
              (sorted (sig-table-names (real-table '(vhc runtime prims)))))

(check-equal! "runtime exception: every export has an entry, and nothing else"
              (sorted (library-exports '(vhc runtime exception)))
              (sorted (sig-table-names (real-table '(vhc runtime exception)))))

;; Are all the names and specials of lib's table exports of lib?
(define (all-exports? lib)
  (let ([exports (library-exports lib)]
        [t (real-table lib)])
    (for-all (lambda (n) (some? (memq n exports)))
             (append (sig-table-names t) (sig-table-specials t)))))

(check! "ychr runtime: entries are exports" (all-exports? '(ychr runtime)))
(check! "ychr generated checker: entries are exports"
        (all-exports? '(ychr generated checker)))
(check! "chezscheme: entries and specials are exports" (all-exports? '(chezscheme)))
(check-equal! "chezscheme: specials"
              '(not values apply error format printf raise)
              (sig-table-specials (real-table '(chezscheme))))

(check-equal! "origins"
              (list "o_primitive" "o_std" "(ychr runtime)" "(vhc runtime prims)"
                    "(vhc runtime exception)")
              (list (if (sx:o_primitive? (sig-table-origin (real-table '(chezscheme))))
                        "o_primitive" "other")
                    (if (sx:o_std? (sig-table-origin (real-table '(vhc std))))
                        "o_std" "other")
                    (format "~s" (sx:o_library-name
                                  (sig-table-origin (real-table '(ychr runtime)))))
                    (format "~s" (sx:o_library-name
                                  (sig-table-origin (real-table '(vhc runtime prims)))))
                    (format "~s" (sx:o_library-name
                                  (sig-table-origin
                                   (real-table '(vhc runtime exception)))))))

;; Every t_con of t, as (module name arg-count).
(define (cons-in t)
  (define (all ts) (apply append (map cons-in ts)))
  (match t
    [(ty:t_con m n args) (cons (list m n (length args)) (all args))]
    [(ty:t_list e) (cons-in e)]
    [(ty:t_opt e) (cons-in e)]
    [(ty:t_box e) (cons-in e)]
    [(ty:t_vector e) (cons-in e)]
    [(ty:t_parameter e) (cons-in e)]
    [(ty:t_pair a b) (all (list a b))]
    [(ty:t_hashtable a b) (all (list a b))]
    [(ty:t_fun args rest res)
     (append (all args)
             (match rest [(ty:t_no_rest) '()] [(ty:t_rest r) (cons-in r)])
             (match res [(ty:one r) (cons-in r)] [(ty:many rs) (all rs)]))]
    [else '()]))

;; The t_cons of every type of table t.
(define (table-cons t)
  (apply append (map (lambda (n) (apply append (map cons-in (sig-table-ref t n))))
                     (sig-table-names t))))

(define real-cons
  (apply append (map (lambda (lib) (table-cons (real-table lib)))
                     '((chezscheme) (vhc std) (ychr runtime) (ychr generated checker)
                       (vhc runtime prims) (vhc runtime exception)))))

(check! "some M:T in the tables" (pair? real-cons))

;; The params of type name in the schema sc, or #f.
(define (type-params sc name)
  (let ([t (find (lambda (t)
                   (match t
                     [(cs:st_opaque n _) (eq? n name)]
                     [(cs:st_algebraic n _ _ _) (eq? n name)]))
                 (cs:schema-types sc))])
    (and t (match t
             [(cs:st_opaque _ ps) ps]
             [(cs:st_algebraic _ ps _ _) ps]))))

(for-each
 (lambda (c)
   (let* ([sc (read-schema "build/gen" (car c))]
          [params (and sc (type-params sc (cadr c)))])
     (check-equal! (format "~a:~a exists with ~a params" (car c) (cadr c) (caddr c))
                   (caddr c)
                   (and params (length params)))))
 real-cons)

(define (real-text lib name)
  (let ([sigs (sig-table-ref (real-table lib) name)])
    (if sigs (map text sigs) 'missing)))

(check-equal! "std: some" '("α → opt(α)") (real-text '(vhc std) 'some))
(check-equal! "std: none" '("opt(α)") (real-text '(vhc std) 'none))
(check-equal! "std: get-annotated-datum-opt"
              '("textual_port sfd number → values(opt(annotation), number)")
              (real-text '(vhc std) 'get-annotated-datum-opt))
(check-equal! "std: unsafe-cast" '("α → β") (real-text '(vhc std) 'unsafe-cast))
(check-equal! "std: hashtable-lookup" '("hashtable(α, β) α → opt(β)")
              (real-text '(vhc std) 'hashtable-lookup))
(check-equal! "runtime: deep-deref" '("var → any")
              (real-text '(ychr runtime) 'deep-deref))
(check-equal! "runtime prims: make-pinned-bytevector"
              '("number → bytevector" "number number → bytevector")
              (real-text '(vhc runtime prims) 'make-pinned-bytevector))
(check-equal! "runtime prims: arity-mask" '("α → number")
              (real-text '(vhc runtime prims) 'arity-mask))
(check-equal! "runtime exception: raise-haskell-exception" '("α string → β")
              (real-text '(vhc runtime exception) 'raise-haskell-exception))
(check-equal! "generated checker: check_library"
              '("session sx:library list(sx:group) var var → void")
              (real-text '(ychr generated checker) 'checker:check_library/4))
(check-equal! "generated checker: tell_sigs"
              '("session list(sigs:sig_fact) → void")
              (real-text '(ychr generated checker) 'sigs:tell_sigs/1))
(check-equal! "special facts: chezscheme"
              '(not values apply error format printf raise)
              (map sg:sf_special-name
                   (sig-table-special-facts (real-table '(chezscheme)))))
(check! "special facts: origin"
        (for-all (lambda (f) (sx:o_primitive? (sg:sf_special-origin f)))
                 (sig-table-special-facts (real-table '(chezscheme)))))
(check-equal! "special facts: kinds"
              (list sg:sk_not sg:sk_values sg:sk_apply sg:sk_error sg:sk_format
                    sg:sk_printf sg:sk_raise)
              (map sg:sf_special-kind
                   (sig-table-special-facts (real-table '(chezscheme)))))
(check-equal! "special facts: none for std" '()
              (sig-table-special-facts (real-table '(vhc std))))

(define (origin-texts origin name)
  (let ([sigs (origin-sigs real origin name)])
    (if sigs (map text sigs) #f)))

(check-equal! "origin-sigs: car" '("list(α) → α") (origin-texts sx:o_primitive 'car))
(check-equal! "origin-sigs: r6rs:=" '("number number number* → bool")
              (origin-texts sx:o_primitive 'r6rs:=))
(check-equal! "origin-sigs: some" '("α → opt(α)") (origin-texts sx:o_std 'some))
(check-equal! "origin-sigs: make-var" '("session → var")
              (origin-texts (sx:make-o_library '(ychr runtime)) 'make-var))
(check-equal! "origin-sigs: pinned-bytevector-address" '("bytevector → number")
              (origin-texts (sx:make-o_library '(vhc runtime prims))
                            'pinned-bytevector-address))
(check-equal! "origin-sigs: unknown name" #f (origin-texts sx:o_std 'nosuch))
(check-equal! "origin-sigs: unknown library" #f
              (origin-texts (sx:make-o_library '(foo)) 'car))
(check-equal! "origin-sigs: o_schema" #f (origin-texts (sx:make-o_schema 'shapes) 'leaf))
(check-equal! "origin-sigs: o_match" #f (origin-texts sx:o_match 'match))
(check-equal! "origin-sigs: a special has none" #f (origin-texts sx:o_primitive 'format))
(check! "origin-special?: format" (origin-special? real sx:o_primitive 'format))
(check-equal! "origin-special?: car" #f (origin-special? real sx:o_primitive 'car))
(check-equal! "origin-special?: other origin" #f (origin-special? real sx:o_std 'format))
(check-equal! "origin-special?: o_schema" #f
              (origin-special? real (sx:make-o_schema 'shapes) 'leaf))

;;; Schemas

(let ([sc (read-schema "build/gen" 'scheme)])
  (check! "builtin-type: every scheme type, right param count"
          (for-all (lambda (t)
                     (match t
                       [(cs:st_opaque n ps)
                        (let ([gens (map ty:make-t_gen (iota (length ps)))])
                          (and (builtin-type n gens)
                               (not (builtin-type n (cons ty:t_number gens)))
                               (builtin-type-name? n)
                               #t))]
                       [else #f]))
                   (cs:schema-types sc))))
(check-equal! "builtin-type: string bool list any"
              '("string" "bool" "list(number)" "any")
              (list (text (builtin-type 'string '())) (text (builtin-type 'bool '()))
                    (text (builtin-type 'list (list ty:t_number)))
                    (text (builtin-type 'any '()))))
(check-equal! "builtin-type: unknown" #f (builtin-type 'nosuch '()))

;; One line per fact, as in the goldens.
(define (fact-line f)
  (if (sg:sf_value? f)
      (format "~a : ~a" (sg:sf_value-name f) (join " | " (map text (sg:sf_value-sigs f))))
      (format "con ~a : ~a" (sg:sf_con-con f) (text (sg:sf_con-scheme f)))))

(define (schema-lines m)
  (let-values ([(facts msgs) (schema->sigs (read-schema "build/gen" m))])
    (map fact-line facts)))

(define (golden m)
  (let ([str (slurp (format "tests/unit/data/sigs/~a.txt" m))])
    (call-with-port (open-string-input-port str)
      (lambda (p)
        (let loop ([acc '()])
          (let ([l (get-line p)])
            (if (eof-object? l) (reverse acc) (loop (cons l acc)))))))))

(for-each (lambda (m)
            (check-equal! (format "~a: golden" m) (golden m) (schema-lines m)))
          '(shapes sample_core sig_shapes))

(define (has-line? m line) (some? (member line (schema-lines m))))

(check! "make-node"
        (has-line? 'shapes
                   "make-node : shapes:tree(α) α shapes:tree(α) → shapes:tree(α)"))
(check! "leaf" (has-line? 'shapes "leaf : shapes:tree(α)"))
(check! "con leaf" (has-line? 'shapes "con leaf : () → shapes:tree(α)"))
(check! "point-x" (has-line? 'shapes "point-x : shapes:point → number"))
(check! "point-with-x"
        (has-line? 'shapes "point-with-x : shapes:point number → shapes:point"))
(check! "pt-1" (has-line? 'shapes "pt-1 : shapes:pos → number"))
(check! "shape-type?" (has-line? 'shapes "shape-type? : α → bool"))
(check! "make-ref"
        (has-line? 'sample_core "make-ref : symbol box(number) → sample_core:expr"))
(check! "make-lam"
        (has-line? 'sample_core
                   (string-append "make-lam : opt(symbol) list(symbol) sample_core:expr"
                                  " → sample_core:expr")))
(check! "flip: params renumbered"
        (has-line? 'sig_shapes "make-flip : α β → sig_shapes:flip(β, α)"))
(check! "fun field"
        (has-line? 'sig_shapes "hook-run : sig_shapes:hook → (number string → bool)"))
(check! "fun field, no params"
        (has-line? 'sig_shapes
                   "hook-done : sig_shapes:hook → (() → list(sig_shapes:blob))"))

(define (fact-names m)
  (let-values ([(facts msgs) (schema->sigs (read-schema "build/gen" m))])
    (map sg:sf_value-name (filter sg:sf_value? facts))))

(check! "no circle-r" (not (memq 'circle-r (fact-names 'shapes))))
(check! "no node-value" (not (memq 'node-value (fact-names 'shapes))))

;; The generated names of constructor c but make-C and C?: its
;; accessors and updates.
(define (ctor-field-names c)
  (let ([names (schema-value-names
                (cs:make-schema 'x (list (cs:make-st_algebraic 'x '() none (list c)))))])
    (filter (lambda (n)
              (not (memq n (list (cs:schema_ctor-make c) (cs:schema_ctor-pred c)))))
            names)))

;; The accessors and updates of the types with several constructors.
(define (multi-ctor-names sc)
  (apply append
         (map (lambda (t)
                (match t
                  [(cs:st_opaque _ _) '()]
                  [(cs:st_algebraic _ _ _ ctors)
                   (if (> (length ctors) 1)
                       (apply append (map ctor-field-names ctors))
                       '())]))
              (cs:schema-types sc))))

(for-each
 (lambda (m)
   (let* ([sc (read-schema "build/gen" m)]
          [names (schema-value-names sc)]
          [facts (fact-names m)]
          [left-out (filter (lambda (n) (not (memq n facts))) names)])
     (check! (format "~a: fact names are generated names" m)
             (for-all (lambda (n) (some? (memq n names))) facts))
     (check-equal! (format "~a: left out are the accessors of multi-constructor types" m)
                   (sorted (multi-ctor-names sc))
                   (sorted left-out))))
 '(shapes sample_core))

(let-values ([(facts msgs) (schema->sigs (read-schema "build/gen" 'sig_shapes))])
  (let ([names (map (lambda (f)
                      (if (sg:sf_value? f) (sg:sf_value-name f) (sg:sf_con-con f)))
                    facts)])
    (check-equal! "type_name: one message"
                  (list (string-append "sig_shapes: field t of nt uses type_name:"
                                       " make-nt, nt-t and nt-with-t get no type"))
                  msgs)
    (check! "type_name: no make-nt" (not (memq 'make-nt names)))
    (check! "type_name: no nt-t" (not (memq 'nt-t names)))
    (check! "type_name: no nt-with-t" (not (memq 'nt-with-t names)))
    (check! "type_name: nt? is there" (some? (memq 'nt? names)))
    (check! "type_name: no con_sig"
            (not (exists (lambda (f) (and (sg:sf_con? f) (eq? (sg:sf_con-con f) 'nt)))
                         facts)))
    (check! "an opaque of another schema is a t_con"
            (some? (member "hook-done : sig_shapes:hook → (() → list(sig_shapes:blob))"
                           (map fact-line facts))))))

;; The modules of the schemas in build/gen.
(define schema-modules
  (let ([suffix ".schema.scm"])
    (map (lambda (f)
           (string->symbol (substring f 0 (- (string-length f) (string-length suffix)))))
         (filter (lambda (f) (and (> (string-length f) (string-length suffix))
                                  (string=? suffix (substring f (- (string-length f)
                                                                   (string-length suffix))
                                                              (string-length f)))))
                 (directory-list "build/gen/ychr/ground-types")))))

(check! "some real schemas" (>= (length schema-modules) 10))

(for-each
 (lambda (m)
   (let-values ([(facts msgs) (schema->sigs (read-schema "build/gen" m))])
     (check-equal! (format "~a: schema->sigs gives no message" m)
                   (if (eq? m 'sig_shapes) 1 0)
                   (length msgs))))
 schema-modules)

(check! "sx: make-loc" (has-line? 'sx "make-loc : string number number → sx:loc"))
(check! "sx: loc-file" (has-line? 'sx "loc-file : sx:loc → string"))
(check! "sx: at-node" (has-line? 'sx "at-node : sx:at(α) → α"))
(check! "ty: make-t_fun"
        (has-line? 'ty "make-t_fun : list(ty:ty) ty:rest_ty ty:res → ty:ty"))
(check! "ty: t_number" (has-line? 'ty "t_number : ty:ty"))
(check! "syn: make-syn" (has-line? 'syn "make-syn : sx:loc datum syn:form → syn:syn"))
(check! "ty_print: a list(any) field"
        (has-line? 'ty_print "make-naming : list(any) number → ty_print:naming"))

;; Bad schemas, one per kind of bad field type. Each reads, then
;; schema->sigs raises.
(for-each
 (lambda (m)
   (check! (format "bad schema ~a reads" m)
           (and (read-schema "tests/unit/data/sigs/schemas" m) #t))
   (check-error! (format "bad schema ~a raises" m)
                 (lambda ()
                   (schema->sigs (read-schema "tests/unit/data/sigs/schemas" m)))))
 '(bad_arity bad_scheme bad_name bad_fun bad_param_args bad_form))

(check-equal! "a float field is a number" '("make-c : number → float_field:t(α)")
              (let-values ([(facts msgs)
                            (schema->sigs (read-schema "tests/unit/data/sigs/schemas"
                                                       'float_field))])
                (map fact-line
                     (filter (lambda (f)
                               (and (sg:sf_value? f) (eq? (sg:sf_value-name f) 'make-c)))
                             facts))))

;;; Session

(let* ([std-facts (sig-table-facts (real-table '(vhc std)))]
       [shape-facts (let-values ([(facts msgs)
                                  (schema->sigs (read-schema "build/gen" 'shapes))])
                      facts)]
       [s (checker)]
       [read-sig (lambda (origin name)
                   (let ([out (make-var s)])
                     (checker:sig_of/3 s origin name out)
                     (map text (deep-deref out))))]
       [read-con (lambda (m c)
                   (let ([out (make-var s)])
                     (checker:con_sig_of/3 s m c out)
                     (map text (deep-deref out))))])
  (sigs:tell_sigs/1 s (append std-facts shape-facts))
  (check-equal! "session: sig of some" '("α → opt(α)") (read-sig sx:o_std 'some))
  (check-equal! "session: every std fact"
                (map (lambda (f) (map text (sg:sf_value-sigs f))) std-facts)
                (map (lambda (f) (read-sig sx:o_std (sg:sf_value-name f))) std-facts))
  (check-equal! "session: schema name"
                '("shapes:tree(α) α shapes:tree(α) → shapes:tree(α)")
                (read-sig (sx:make-o_schema 'shapes) 'make-node))
  (check-equal! "session: con_sig" '("shapes:tree(α) α shapes:tree(α) → shapes:tree(α)")
                (read-con 'shapes 'node))
  (check-equal! "session: unknown sig" '() (read-sig sx:o_std 'nosuch))
  (check-equal! "session: same name, other origin" '() (read-sig sx:o_primitive 'some))
  (check-equal! "session: unknown con_sig" '() (read-con 'shapes 'nosuch)))
