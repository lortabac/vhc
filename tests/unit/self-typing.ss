;;; Types the checker's own code and the sample: bin/vhc-check checker
;;; tests/sample, with types. It must not crash, and each diag must
;;; have a known kind. The number of type diags is only printed, never
;;; checked: the checker's own code still has type errors.
(import (chezscheme) (tests harness) (tests unit-util))

;; The text after the first occurrence of sub in str, or #f.
(define (after str sub)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) (substring str (+ i m) n)]
        [else (loop (+ i 1))]))))

;; The kind of a type diag message: its code (check_diag.chr), or
;; "bool expected" for a type_mismatch on a test. Only the typechecker's
;; codes: a front-end diag gives #f too. The output has no codes, so
;; this goes by the text. #f for an unknown text: a new code or message,
;; add it here.
(define (message-kind msg)
  (define (has? sub) (contains? msg sub))
  (cond
    ;; bad_or_arg first: its texts also hold "but bool was expected" and
    ;; "is not allowed".
    [(has? "the result of the or") "bad_or_arg"]
    [(has? "each argument of the or") "bad_or_arg"]
    [(has? "but bool was expected") "type_mismatch: bool expected"]
    [(has? "but a test was expected") "not_a_test"]
    [(has? "but where the test holds it is used as") "not_a_test"]
    ;; A not_a_test on an opt of a type that can be #f has this text too.
    ;; It counts as bad_opt.
    [(has? "is not allowed: ") "bad_opt"]
    [(has? "but unquote") "bad_unquote"]
    [(has? "and this use does not say") "bad_value_of"]
    ;; Before arg_count: same start.
    [(and (has? "no signature of ") (has? " has type ")) "bad_value_of"]
    [(has? "cannot be used as a value") "special_value"]
    [(has? "no signature of ") "arg_count"]
    [(has? "wrong number of arguments") "arg_count"]
    [(has? " before the list, got ") "arg_count"]
    [(has? "infinite type") "infinite_type"]
    [(has? "this pattern has type") "type_mismatch"]
    [(has? "this expression has type") "type_mismatch"]
    [(has? "wrong number of values") "values_count"]
    [(has? " where one value is expected") "values_count"]
    [(has? "values are expected") "values_count"]
    [(has? "rest formals in let-values") "values_rest"]
    [(has? "no type for ") "no_type"]
    [(has? " uses type_name: ") "bad_field_type"]
    [(has? "case keys must be") "bad_case_key"]
    [(has? "the type of field ") "unsolved_field"]
    [(has? " has no type") "unsolved_field"]
    [(has? "is not solved by the end of the library") "unsolved_top"]
    [(has? " used as ") "field_conflict"]
    [(has? "apply needs a function") "bad_apply"]
    [(has? "apply of ") "bad_apply"]
    [(has? "set! of ") "bad_set"]
    [(has? "more type error") "too_many_errors"]
    [(has? "missing case: ") "missing_case"]
    [(has? "this clause can never match") "redundant_clause"]
    [(has? "else is never used") "redundant_else"]
    [else #f]))

;; Adds 1 to the count of key in the alist counts, and returns counts.
(define (bump! counts key)
  (cond
    [(assoc key counts)
     => (lambda (p) (set-cdr! p (+ (cdr p) 1)) counts)]
    [else (cons (cons key 1) counts)]))

;; A sample text for each type message, with its kind.
(define known-messages
  '(("this expression has type number, but string was expected" . "type_mismatch")
    ("this pattern has type list(α), but shapes:shape was expected" . "type_mismatch")
    ("this expression has type opt(α), but bool was expected"
     . "type_mismatch: bool expected")
    ("infinite type: α = list(α)" . "infinite_type")
    ("infinite type: list(α) does not fit α" . "infinite_type")
    ("wrong number of arguments: expected 1, got 2" . "arg_count")
    ("wrong number of arguments: expected at least 1, got 0" . "arg_count")
    ("no signature of f takes 3 arguments: it takes 1 or 2" . "arg_count")
    ("apply of f needs at least 2 arguments before the list, got 1" . "arg_count")
    ("wrong number of values: expected 2, got 3" . "values_count")
    ("no value where one value is expected" . "values_count")
    ("multiple values where one value is expected" . "values_count")
    ("one value where 2 values are expected" . "values_count")
    ("rest formals in let-values are not supported" . "values_rest")
    ("no type for f" . "no_type")
    ("m: field x of c uses type_name: make-c gets no type" . "bad_field_type")
    ("case keys must be symbols, numbers or chars" . "bad_case_key")
    ("the type of x, list(α), is not solved by the end of the library" . "unsolved_top")
    ("field x of r used as number at a:1:2 and as string at a:3:4" . "field_conflict")
    ("field x of r has no type" . "unsolved_field")
    ("the type of field x of r, list(α), is not solved by the end of the library"
     . "unsolved_field")
    ("apply needs a function with a rest parameter" . "bad_apply")
    ("apply of f is ambiguous: it has several signatures with a rest parameter"
     . "bad_apply")
    ("apply of f is ambiguous: with 2 arguments before the list, its signature for 2 arguments could run"
     . "bad_apply")
    ("set! of f is not supported: it has a rest parameter" . "bad_set")
    ("set! of f is not supported: it has several signatures" . "bad_set")
    ("this expression has type number, but a test was expected (a bool or an opt)"
     . "not_a_test")
    ("this expression has type number, but where the test holds it is used as string"
     . "not_a_test")
    ("f is a function, but a test was expected (a bool or an opt): it has number → number"
     . "not_a_test")
    ("opt(bool) is not allowed: bool can be #f" . "bad_opt")
    ("opt(opt(α)) is not allowed: opt(α) can be #f" . "bad_opt")
    ("this expression has type number, but bool was expected: the result of the or has type bool"
     . "bad_or_arg")
    ("this expression has type number, but each argument of the or but the last must be a bool or an opt"
     . "bad_or_arg")
    ("this expression has type number, but the result of the or has type bool, and opt(bool) is not allowed"
     . "bad_or_arg")
    ("this expression has type number, but opt(string) was expected: the result of the or has type opt(string)"
     . "bad_or_arg")
    ("this expression has type number, but opt(string) was expected: the result of the or has type string"
     . "bad_or_arg")
    ("this expression has type number, but unquote takes a datum, symbol, number, string, char or bool"
     . "bad_unquote")
    ("this expression has type list(number), but unquote-splicing takes a list of datum, symbol, number, string, char or bool"
     . "bad_unquote")
    ("this expression has type number, but unquote after a dot takes a datum, symbol, number, string, char or bool, or a list of one of them"
     . "bad_unquote")
    ("f has several signatures, and this use does not say which: number → number"
     . "bad_value_of")
    ("f has a rest parameter, and this use does not say how many arguments it takes: number* → number"
     . "bad_value_of")
    ("no signature of f has type α → α: it has number → number" . "bad_value_of")
    ("values cannot be used as a value" . "special_value")
    ("3 more type errors not shown" . "too_many_errors")
    ("1 more type error not shown" . "too_many_errors")
    ("missing case: (core:app (core:ref _ _) _)" . "missing_case")
    ("this clause can never match: the clauses above cover it" . "redundant_clause")
    ("else is never used: the clauses above cover every case" . "redundant_else")))

(for-each (lambda (p)
            (check-equal! (string-append "self-typing: kind of " (car p))
                          (cdr p) (message-kind (car p))))
          known-messages)

;; The message of a diag line.
(define (message-of l)
  (or (after l ": error: ") (after l ": warning: ")))

(define command
  (string-append (scheme-bin) " --script bin/vhc-check checker tests/sample"))

(let-values ([(status out err) (run-capture command)])
  (let* ([lines (split-lines err)]
         [errors (filter (lambda (l) (after l ": error: ")) lines)]
         [warnings (filter (lambda (l) (after l ": warning: ")) lines)]
         [kinds (fold-left (lambda (counts l)
                             (let ([msg (message-of l)])
                               (bump! counts (or (message-kind msg)
                                                 (string-append "unknown: " msg)))))
                           '()
                           (append errors warnings))])
    (check! "self-typing: status 0 or 1" (and (memv status '(0 1)) #t))
    (check-equal! "self-typing: no stdout" "" out)
    (check! "self-typing: no internal error" (not (contains? err "vhc-check: ")))
    (check! "self-typing: some diags" (pair? errors))
    (check! "self-typing: every diag has a known kind"
            (not (exists (lambda (p) (contains? (car p) "unknown: ")) kinds)))
    (printf "self-typing: ~a errors, ~a warnings\n" (length errors) (length warnings))
    (for-each (lambda (p) (printf "  ~a: ~a\n" (cdr p) (car p)))
              (list-sort (lambda (a b) (> (cdr a) (cdr b))) kinds))))
