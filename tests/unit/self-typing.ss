;;; Types the checked set (checker/, tests/sample/, vhc/) as make
;;; check does: no diag at all, exit 0, and every library typed. Also
;;; pins the text of each type message: a table of samples and their
;;; kinds.
(import (chezscheme) (tests harness) (tests unit-util)
        (only (checker driver) front-end unit-lib unit-given? sls-files-under)
        (only (checker matches) library-matches))

;; The kind of a type diag message: its code (check_diag.chr), or
;; "bool expected" for a type_mismatch on a test. Only the typechecker's
;; codes: a front-end diag gives #f too. The output has no codes, so
;; this goes by the text. #f for an unknown text: a new code or message,
;; add it to known-messages.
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

;;; The checked set

;; The lines printed by a make target (print-check-typed, print-check-runtime).
(define (make-lines target)
  (let-values ([(status out err)
                (run-capture (string-append "make -s --no-print-directory " target))])
    (split-lines out)))

(let-values ([(status out err)
              (run-capture (string-append (scheme-bin) " --script bin/vhc-check "
                                          (join-with (make-lines "print-check-typed") " ")))])
  (check-equal! "self-typing: status 0" 0 status)
  (check-equal! "self-typing: no stdout" "" out)
  (check-equal! "self-typing: no diag" "" err))

;; The *.sls files under dir, from find.
(define (sls-files dir)
  (let-values ([(status out err)
                (run-capture (string-append "find " dir " -name '*.sls'"))])
    (split-lines out)))

;; Every .sls under vhc/, checker/ and tests/sample/ is in the typed
;; list (equal to an entry, or under an entry that is a dir) or in the
;; runtime list; prims.sls is the only one in neither.
(let ([typed (make-lines "print-check-typed")]
      [runtime (make-lines "print-check-runtime")])
  (define (under? file entry)
    (or (string=? file entry)
        (starts-with? file (string-append entry "/"))))
  (for-each
   (lambda (file)
     (check! (string-append "self-typing: " file " is in a check list")
             (or (exists (lambda (e) (under? file e)) typed)
                 (and (member file runtime) #t)
                 (string=? file "vhc/runtime/prims.sls"))))
   (append (sls-files "vhc") (sls-files "checker") (sls-files "tests/sample"))))

;; Does l start with "library ("?
(define (library-line? l)
  (and (>= (string-length l) 9) (string=? (substring l 0 9) "library (")))

;; Every library is typed: one "library" line per file, and no
;; "(not typed)". vhc/ is left out: std and match are read, not checked.
(let ([files (append (sls-files "checker") (sls-files "tests/sample"))])
  (let-values ([(status out err)
                (run-capture (string-append (scheme-bin) " --script bin/vhc-check"
                                            " --dump-interface checker tests/sample"))])
    (let ([lines (split-lines out)])
      (check-equal! "self-typing: dump status 0" 0 status)
      (check-equal! "self-typing: one library per file" (length files)
                    (length (filter library-line? lines)))
      (check! "self-typing: no (not typed)" (not (member "(not typed)" lines))))))

;; A match is skipped only when a type diag is at one of its patterns
;; (Note [Match checks]), so no diag and every library typed mean that
;; no match was skipped. Check that there are many to check: 282 when
;; this was written.
(let-values ([(units diags)
              (front-end (map car (library-directories)) "build/gen"
                         (append (sls-files-under "checker")
                                 (sls-files-under "tests/sample")))])
  (let ([n (fold-left (lambda (n u)
                        (let ([lib (unit-lib u)])
                          (if (and (unit-given? u) lib)
                              (+ n (length (library-matches lib)))
                              n)))
                      0
                      units)])
    (printf "self-typing: ~a matches checked\n" n)
    (check! "self-typing: at least 250 matches checked" (>= n 250))))
