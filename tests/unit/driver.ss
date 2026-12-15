;;; Tests for (checker driver): the pipeline on many files, diag
;;; sorting, hiding and printing, and the directory walk.
(import (chezscheme) (tests harness) (vhc std)
        (checker driver)
        (only (checker sigs) load-sig-tables)
        (only (checker stats) start-stats stats->lines)
        (only (tests unit-util) contains?)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types scope) scope:)
        (prefix (ychr ground-types check_diag) diag:))

;;; Helpers

(define dir "build/test-cli/driver")

(system (string-append "rm -rf " dir " && mkdir -p " dir))

(define roots (map car (library-directories)))

;; Writes text to dir/name, making the dirs it needs. Returns the path.
(define (write-file! name text)
  (let ([path (string-append dir "/" name)])
    (system (string-append "mkdir -p " (path-parent path)))
    (when (file-exists? path) (delete-file path))
    (call-with-output-file path (lambda (p) (display text p)))
    path))

;; The units and diags of the driver on paths.
(define (run paths)
  (front-end roots "build/gen" paths))

(define (diags-of paths)
  (let-values ([(units diags) (run paths)])
    diags))

(define (lines-of paths)
  (apply append (map diag->lines (diags-of paths))))

;; (file name given?) of each unit.
(define (units-of paths)
  (let-values ([(units diags) (run paths)])
    (map (lambda (u)
           (let ([h (unit-header u)])
             (list (scope:header-file h) (sx:at-node (scope:header-name h))
                   (unit-given? u))))
         units)))

(define (code->symbol c)
  (cond
    [(diag:duplicate_library? c) 'duplicate_library]
    [(diag:library_path? c) 'library_path]
    [(diag:unbound_name? c) 'unbound_name]
    [(diag:missing_library? c) 'missing_library]
    [(diag:bad_import? c) 'bad_import]
    [(diag:bad_export? c) 'bad_export]
    [(diag:bad_form? c) 'bad_form]
    [else 'other]))

(define (codes-of paths)
  (map (lambda (d) (code->symbol (diag:diag-code d))) (diags-of paths)))

(define (new-diag severity file line col code message notes)
  (diag:make-diag severity (sx:make-loc file line col) code message notes))

(define (err file line col code message)
  (new-diag diag:error file line col code message '()))

(define (note file line col message)
  (diag:make-note (sx:make-loc file line col) message))

(define (diag-message d) (diag:diag-message d))

;;; sort-diags

(check-equal! "sort-diags: by file, line, col; ties keep their order"
              '("a1" "a2" "a3" "a4" "b1")
              (map diag-message
                   (sort-diags (list (err "b.sls" 1 1 diag:bad_form "b1")
                                     (err "a.sls" 2 1 diag:bad_form "a3")
                                     (err "a.sls" 1 9 diag:bad_form "a1")
                                     (err "a.sls" 2 1 diag:bad_form "a4")
                                     (err "a.sls" 1 10 diag:bad_form "a2")))))

(check-equal! "sort-diags: line before col" '("x" "y")
              (map diag-message
                   (sort-diags (list (err "a.sls" 3 1 diag:bad_form "y")
                                     (err "a.sls" 2 40 diag:bad_form "x")))))

;;; diag->lines and error-diag?

(check-equal! "diag->lines: an error" '("a.sls:3:7: error: bad")
              (diag->lines (err "a.sls" 3 7 diag:bad_form "bad")))

(check-equal! "diag->lines: notes after the diag, in order"
              '("a.sls:3:7: warning: w" "a.sls:1:2: note: n1" "b.sls:5:6: note: n2")
              (diag->lines (new-diag diag:warning "a.sls" 3 7 diag:bad_form "w"
                                     (list (note "a.sls" 1 2 "n1")
                                           (note "b.sls" 5 6 "n2")))))

(check! "error-diag?: error" (error-diag? (err "a.sls" 1 1 diag:bad_form "e")))
(check! "error-diag?: warning"
        (not (error-diag? (new-diag diag:warning "a.sls" 1 1 diag:bad_form "w" '()))))

;;; hide-unbound

(check-equal! "hide-unbound: only in files with an import problem"
              '("a-missing" "a-form" "b-unbound" "c-bad" "d-dup" "d-unbound")
              (map diag-message
                   (hide-unbound
                    (list (err "a.sls" 1 1 diag:missing_library "a-missing")
                          (err "a.sls" 2 1 diag:unbound_name "a-unbound")
                          (err "a.sls" 3 1 diag:bad_form "a-form")
                          (err "b.sls" 2 1 diag:unbound_name "b-unbound")
                          (err "c.sls" 9 1 diag:unbound_name "c-unbound")
                          (err "c.sls" 1 1 diag:bad_import "c-bad")
                          (err "d.sls" 1 1 diag:duplicate_import "d-dup")
                          (err "d.sls" 2 1 diag:unbound_name "d-unbound")))))

;;; read-header

(let-values ([(h diags) (read-header "tests/checker/pass/hello.sls")])
  (check-equal! "read-header: a library" '(tests checker pass hello)
                (and h (sx:at-node (scope:header-name h))))
  (check-equal! "read-header: no diags" '() diags))

(let-values ([(h diags) (read-header (write-file! "not-lib.sls" "(define x 1)\n"))])
  (check! "read-header: not a library" (not h))
  (check-equal! "read-header: one diag" 1 (length diags)))

;;; The pipeline

;; Two files named (t), and a user of (t). The env takes the first (t),
;; as library-order does.
(define t-a
  (write-file! "a/t.sls"
               "(library (t) (export from-a) (import (rnrs))\n  (define from-a 1))\n"))
(define t-b
  (write-file! "b/t.sls"
               "(library (t) (export from-b) (import (rnrs))\n  (define from-b 2))\n"))
(define user-a
  (write-file! "u.sls"
               "(library (u) (export f) (import (rnrs) (t))\n  (define (f) from-a))\n"))
(define user-b
  (write-file! "v.sls"
               "(library (v) (export f) (import (rnrs) (t))\n  (define (f) from-b))\n"))

(check-equal! "two (t): one duplicate_library, with a note at the first"
              (list (string-append t-b ":1:10: error: library (t) is defined twice")
                    (string-append t-a ":1:10: note: first defined here"))
              (lines-of (list t-b user-a t-a)))

(check-equal! "two (t): the user sees the first one's exports"
              (list (string-append t-b ":1:10: error: library (t) is defined twice")
                    (string-append t-a ":1:10: note: first defined here")
                    (string-append user-b ":2:15: error: from-b is not bound"))
              (lines-of (list t-a t-b user-b)))

(check-equal! "units in check order, the dropped (t) not there"
              (list (list t-a '(t) #t) (list user-a '(u) #t))
              (units-of (list user-a t-b t-a)))

(check-equal! "units: each has a library" '(#t #t)
              (let-values ([(units diags) (run (list t-a user-a))])
                (map (lambda (u) (some? (unit-lib u))) units)))

;;; Paths

(check-equal! "the same file twice, written two ways: once"
              (list (list t-a '(t) #t) (list user-a '(u) #t))
              (units-of (list (string-append "./" user-a) user-a t-a
                              (string-append dir "//u.sls"))))

(check-equal! "a//b/./c.sls is a/b/c.sls: no library_path" '()
              (codes-of (list "tests//checker/./pass/hello.sls")))

(check-equal! "a//b/./c.sls: the file in the unit" "tests/checker/pass/hello.sls"
              (car (car (units-of (list "tests//checker/./pass/hello.sls")))))

;; A user of (tests checker pass hello) and of a chased library with a
;; header diag. Chased files have no ./ in front.
(define chased-bad
  (write-file! "chased/bad.sls"
               (string-append "(library (build test-cli driver chased bad)\n"
                              "  (export g g) (import (rnrs))\n  (define g 1))\n")))
(define chaser
  (write-file! "chaser.sls"
               (string-append "(library (build test-cli driver chaser) (export f)\n"
                              "  (import (rnrs) (tests checker pass hello)"
                              " (build test-cli driver chased bad))\n"
                              "  (define (f) (hello) g))\n")))

(check-equal! "chased libraries come first, not given"
              (list (list "tests/checker/pass/hello.sls" '(tests checker pass hello) #f)
                    (list chased-bad '(build test-cli driver chased bad) #f)
                    (list chaser '(build test-cli driver chaser) #t))
              (units-of (list chaser)))

(check-equal! "a chased file's diag: path without ./"
              (list (string-append chased-bad ":2:13: error: g is exported twice")
                    (string-append chased-bad ":2:11: note: first exported here"))
              (lines-of (list chaser)))

;;; Non-project libraries

(check-equal! "std given: no unit, no diags" '(() ())
              (let-values ([(units diags) (run (list "vhc/std.sls" "vhc/match.sls"))])
                (list units diags)))

(check-equal! "std given with a user: one unit"
              (list (list "tests/checker/pass/forms.sls" '(tests checker pass forms) #t))
              (units-of (list "vhc/std.sls" "tests/checker/pass/forms.sls")))

;;; Unbound names after a missing import

(define missing
  (write-file! "missing.sls"
               (string-append "(library (build test-cli driver missing) (export f)\n"
                              "  (import (rnrs) (nosuch lib))\n"
                              "  (define (f) (if (frob) 1)))\n")))

(check-equal! "missing import: no unbound_name, the body is still checked"
              '(missing_library bad_form)
              (codes-of (list missing)))

;; A bad import hides them too, even one that drops nothing.
(define bad-except
  (write-file! "bad-except.sls"
               (string-append "(library (build test-cli driver bad-except) (export f)\n"
                              "  (import (except (rnrs) nosuch))\n"
                              "  (define (f) (frob)))\n")))

(check-equal! "bad import: no unbound_name"
              (list (string-append bad-except
                                   ":2:26: error: nosuch is not in this import set"))
              (lines-of (list bad-except)))

;;; Chased libraries with errors

(define unread
  (write-file! "chased/unread.sls" "(library (build test-cli driver chased unread)\n"))
(define bad-header
  (write-file! "chased/bad-header.sls"
               "(library (build test-cli driver chased bad-header) (import (rnrs)))\n"))
(define bad-user
  (write-file! "bad-user.sls"
               (string-append "(library (build test-cli driver bad-user) (export)\n"
                              "  (import (rnrs) (build test-cli driver chased unread)\n"
                              "          (build test-cli driver chased bad-header)))\n")))

(check-equal! "a chased file that doesn't read or has a bad header: its diags"
              (list (string-append bad-user ":2:18: error: library"
                                   " (build test-cli driver chased unread) has errors ("
                                   unread ")")
                    (string-append bad-user ":3:11: error: library"
                                   " (build test-cli driver chased bad-header) has errors"
                                   " (" bad-header ")")
                    (string-append bad-header ":1:1: error: expected (library NAME"
                                   " (export NAME ...) (import IMPORT ...) BODY ...)")
                    (string-append unread
                                   ":1:1: error: unexpected end-of-file reading list"))
              (lines-of (list bad-user)))

;;; Ties across phases

;; In a.sls, the import of (b) gets the import_cycle (library order) and
;; the duplicate_import (scope): at the same place, in that order.
(define cyc-a
  (write-file! "cyc/a.sls"
               (string-append "(library (build test-cli driver cyc a) (export)\n"
                              "  (import (rnrs) (build test-cli driver cyc b)))\n")))
(define cyc-b
  (write-file! "cyc/b.sls"
               (string-append "(library (build test-cli driver cyc b) (export car)\n"
                              "  (import (only (rnrs) define)"
                              " (build test-cli driver cyc a))\n"
                              "  (define car 1))\n")))

(check-equal! "ties across phases keep the phase order"
              (list (string-append cyc-a ":2:18: error: import cycle:"
                                   " (build test-cli driver cyc a) imports"
                                   " (build test-cli driver cyc b), which imports"
                                   " (build test-cli driver cyc a)")
                    (string-append cyc-b ":2:32: note: (build test-cli driver cyc b)"
                                   " imports (build test-cli driver cyc a) here")
                    (string-append cyc-a ":2:18: error: car is imported twice,"
                                   " as two different things")
                    (string-append cyc-a ":2:11: note: first imported here"))
              (lines-of (list cyc-b cyc-a)))

;;; Absolute and relative paths

(check-equal! "an absolute path next to a relative one: two files"
              '(duplicate_library)
              (codes-of (list (string-append (current-directory) "/" user-a)
                              user-a t-a)))

;;; Two given non-project files with one name

(define std-1
  (write-file! "std1/vhc/std.sls"
               "(library (vhc std) (export one) (import (rnrs))\n  (define one 1))\n"))
(define std-2
  (write-file! "std2/vhc/std.sls"
               "(library (vhc std) (export two) (import (rnrs))\n  (define two 2))\n"))
(define std-user
  (write-file! "std-user.sls"
               (string-append "(library (build test-cli driver std-user) (export f g)\n"
                              "  (import (rnrs) (vhc std))\n"
                              "  (define (f) one)\n"
                              "  (define (g) two))\n")))

(check-equal! "two given (vhc std): the first wins, no diag"
              (list (string-append std-user ":4:15: error: two is not bound"))
              (lines-of (list std-2 std-user std-1)))

;;; Diags of many files, sorted

(check-equal! "diags of many files: sorted by file"
              (list (string-append missing ":2:18: error: library (nosuch lib) not found")
                    (string-append missing ":3:15: error: if needs an else arm")
                    (string-append user-b ":2:15: error: from-b is not bound"))
              (lines-of (list user-b missing t-a)))

;;; Bad UTF-8

;; Writes the bytes to dir/name, making the dirs it needs. Returns the
;; path.
(define (write-bytes! name bytes)
  (let ([path (string-append dir "/" name)])
    (system (string-append "mkdir -p " (path-parent path)))
    (when (file-exists? path) (delete-file path))
    (let ([p (open-file-output-port path)])
      (for-each (lambda (b) (put-u8 p b)) bytes)
      (close-port p))
    path))

;; The file named by the decoding error that running on paths raises,
;; or #f.
(define (decoding-error-file paths)
  (guard (c [(i/o-decoding-error? c) (port-name (i/o-error-port c))]
            [else #f])
    (diags-of paths)
    #f))

(define bad-utf8
  (write-bytes! "utf8/bad.sls"
                (append (map char->integer
                             (string->list "(library (build test-cli driver utf8 bad)"))
                        '(#xFF #x0A)
                        (map char->integer (string->list "(export) (import))")))))

(define utf8-user
  (write-file! "utf8-user.sls"
               (string-append "(library (build test-cli driver utf8-user) (export)\n"
                              "  (import (rnrs) (build test-cli driver utf8 bad)))\n")))

(check-equal! "bad UTF-8, given: raises, names the file" bad-utf8
              (decoding-error-file (list bad-utf8)))

(check-equal! "bad UTF-8, chased: raises, names the file" bad-utf8
              (decoding-error-file (list utf8-user)))

;;; type-units

(define tables (load-sig-tables "checker/prims"))

;; The front end's diags, then the type diags, as lines.
(define (typed-lines paths)
  (let*-values ([(units diags) (run paths)]
                [(type-diags ifaces)
                 (type-units tables units diags default-max-type-diags)])
    (apply append (map diag->lines (append diags type-diags)))))

;; A library (build test-cli driver ty NAME) with imports, exports
;; and body. Returns its path.
(define (ty-lib! name imports exports body)
  (write-file! (string-append "ty/" name ".sls")
               (format (string-append "(library (build test-cli driver ty ~a)"
                                      " (export ~a)\n  (import ~a)\n~a)\n")
                       name exports imports body)))

(define bad-call "(define (bad) (string-length 1))")

;; Its type error, at line 3 of path.
(define (bad-call-line path)
  (string-append path ":3:30: error: this expression has type number,"
                 " but string was expected"))

(let ([ok (ty-lib! "ok" "(chezscheme)" "bad" bad-call)])
  (check-equal! "type-units: a library is typed" (list (bad-call-line ok))
                (typed-lines (list ok))))

;; A scope error in the file: the type error is not reported.
(let ([scope-bad (ty-lib! "scope-bad" "(chezscheme)" "bad nope"
                          (string-append bad-call " (define (nope) (frob 1))"))])
  (check-equal! "type-units: not typed after a scope error"
                (list (string-append scope-bad ":3:50: error: frob is not bound"))
                (typed-lines (list scope-bad))))

;; An importer of a library that was not typed is not typed. Of a
;; typed one it is, and the imported name has the type of the
;; exporter's iface.
(let* ([scope-bad (ty-lib! "scope-bad" "(chezscheme)" "bad nope"
                           (string-append bad-call " (define (nope) (frob 1))"))]
       [ok (ty-lib! "ok" "(chezscheme)" "bad" bad-call)]
       [user-bad (ty-lib! "user-bad"
                          "(chezscheme) (build test-cli driver ty scope-bad)" "bad2"
                          (string-append "(define (bad2) (string-length (bad)))"
                                         " (define (more) (string-length 2))"))]
       [user-ok (ty-lib! "user-ok"
                         "(chezscheme) (build test-cli driver ty ok)" "f"
                         "(define (f) (string-length (bad)))")])
  (check-equal! "type-units: an importer of an untyped library"
                (list (string-append scope-bad ":3:50: error: frob is not bound"))
                (typed-lines (list user-bad)))
  (check-equal! "type-units: an importer of a typed library"
                (list (bad-call-line ok)
                      (string-append user-ok ":3:28: error: this expression has type"
                                     " number, but string was expected"))
                (typed-lines (list user-ok))))

;; A name of a trusted library with no signature has no type: it is
;; not a hole like a project library's names.
(let ([rt (ty-lib! "trusted" "(chezscheme) (only (ychr runtime) chr-atom?)" "f"
                   "(define (f) (chr-atom? 1))")])
  (check-equal! "type-units: a trusted name with no signature"
                (list (string-append rt ":3:14: error: no type for chr-atom?"))
                (typed-lines (list rt))))

;; (vhc runtime prims) is trusted: a library can import it, and its
;; names have the types of checker/prims/vhc-runtime-prims.scm.
(let ([ok (ty-lib! "prims-ok" "(chezscheme) (vhc runtime prims)" ""
                   (string-append
                    "(define (a) (arity-mask car))"
                    " (define (b) (symbol->string prims-variant))"
                    " (define (c r) (record-ref/unchecked r 0))"
                    " (define (d r) (record-set!/unchecked r 0 1))"
                    " (define (e r) (record-cas!/unchecked r 0 1 2))"
                    " (define (f) (make-pinned-bytevector 8))"
                    " (define (g) (make-pinned-bytevector 8 0))"
                    " (define (h) (+ 1 (pinned-bytevector-address (f))))"
                    " (define (i) (+ 1 (run-in-empty-continuation (lambda () 1))))"))])
  (check-equal! "type-units: every runtime prims export" '()
                (typed-lines (list ok))))

(let ([bad (ty-lib! "prims-bad" "(chezscheme) (vhc runtime prims)" ""
                    "(define (bad bv) (string-length (pinned-bytevector-address bv)))")])
  (check-equal! "type-units: a runtime prims type"
                (list (string-append bad ":3:33: error: this expression has type number,"
                                     " but string was expected"))
                (typed-lines (list bad))))

;; (vhc runtime exception) is trusted too, with the types of
;; checker/prims/vhc-runtime-exception.scm.
(let ([ok (ty-lib! "exn-ok" "(chezscheme) (vhc runtime exception)" ""
                   (string-append
                    "(define (a) (make-haskell-exception 'NonTermination))"
                    " (define (b) (haskell-exception? (a)))"
                    " (define (c) (haskell-exception-payload (a)))"
                    " (define (d) (+ 1 (raise-haskell-exception 'x \"<<loop>>\")))"))])
  (check-equal! "type-units: every runtime exception export" '()
                (typed-lines (list ok))))

(let ([bad (ty-lib! "exn-bad" "(chezscheme) (vhc runtime exception)" ""
                    "(define (bad) (raise-haskell-exception 'x 1))")])
  (check-equal! "type-units: a runtime exception type"
                (list (string-append bad ":3:43: error: this expression has type number,"
                                     " but string was expected"))
                (typed-lines (list bad))))

;; The umbrella (vhc runtime) has a table too, with only the names
;; the tools use (checker/prims/vhc-runtime.scm). The others have no
;; type.
(let ([ok (ty-lib! "umbrella-ok" "(chezscheme) (only (vhc runtime) whnf)" ""
                   "(define (a x) (whnf (whnf x)))")])
  (check-equal! "type-units: the umbrella's typed names" '()
                (typed-lines (list ok))))

(let ([bad (ty-lib! "umbrella-bad" "(chezscheme) (only (vhc runtime) force-thunk)" ""
                    "(define (bad x) (force-thunk x))")])
  (check-equal! "type-units: an umbrella name with no signature"
                (list (string-append bad ":3:18: error: no type for force-thunk"))
                (typed-lines (list bad))))

;;; Record clauses in an untyped check (Note [Record clauses] in
;;; (checker ast))

;; The diag lines of an untyped check (--no-types) of paths.
(define (untyped-lines paths)
  (let-values ([(units diags) (front-end/stats roots "build/gen" paths #t none)])
    (apply append (map diag->lines diags))))

;; A library (build test-cli driver ty NAME) of records, with no
;; exports.
(define (record-lib! name body)
  (ty-lib! name "(chezscheme)" "" body))

(let ([ok (record-lib! "parent-ok"
                       (string-append
                        "(define-record-type base (fields (mutable code) (mutable s1))"
                        " (nongenerative t:base))"
                        " (define-record-type kid (parent base) (fields (mutable s2))"
                        " (sealed #t) (nongenerative t:kid))"
                        " (define (f) (let ([k (make-kid 1 2 3)])"
                        " (base-code-set! k 0) (+ (base-s1 k) (kid-s2 k))))"))])
  (check-equal! "untyped: a parent above, the child uses its fields" '()
                (untyped-lines (list ok)))
  (check-equal! "typed: the same parent is an error"
                (list (string-append ok ":3:111: error: parent is only allowed"
                                     " in untyped libraries (--no-types)"))
                (lines-of (list ok))))

(let ([below (record-lib! "parent-below"
                          (string-append
                           "(define-record-type kid (parent base) (fields s))"
                           " (define-record-type base (fields c))"))])
  (check-equal! "untyped: a parent below"
                (list (string-append below ":3:33: error: parent must be a record"
                                     " of this library defined above"))
                (untyped-lines (list below))))

(let ([self (record-lib! "parent-self"
                         "(define-record-type kid (parent kid) (fields s))")])
  (check-equal! "untyped: the record is its own parent"
                (list (string-append self ":3:33: error: parent must be a record"
                                     " of this library defined above"))
                (untyped-lines (list self))))

;; A record of another library can't be a parent.
(let* ([dep (record-lib! "parent-dep" "(define-record-type base (fields c))")]
       [user (ty-lib! "parent-user"
                      "(chezscheme) (build test-cli driver ty parent-dep)" ""
                      "(define-record-type kid (parent base) (fields s))")])
  (check-equal! "untyped: a parent from another library"
                (list (string-append user ":3:33: error: parent must be a record"
                                     " of this library defined above"))
                (untyped-lines (list user))))

(let ([bad (record-lib! "parent-bad"
                        (string-append
                         "(define-record-type base (fields c))"
                         " (define-record-type a (parent) (fields s))"
                         " (define-record-type b (parent base base) (fields s))"
                         " (define-record-type c (parent 1) (fields s))"
                         " (define-record-type d (parent base) (parent base)"
                         " (fields s))"))])
  (check-equal! "untyped: bad parent clauses"
                (list (string-append bad ":3:60: error: expected (parent NAME)")
                      (string-append bad ":3:103: error: expected (parent NAME)")
                      (string-append bad ":3:156: error: expected (parent NAME)")
                      (string-append bad ":3:215: error: parent comes twice"))
                (untyped-lines (list bad))))

;; A schema with a type_name field: one diag in each library that
;; imports it, with or without the other.
(let* ([import "(chezscheme) (prefix (ychr ground-types sig_shapes) ss:)"]
       [a (ty-lib! "nt-a" import "" "(define (f) 1)")]
       [b (ty-lib! "nt-b" import "" "(define (g) 2)")]
       [diag (lambda (path)
               (string-append path ":2:24: error: sig_shapes: field t of nt uses"
                              " type_name: make-nt, nt-t and nt-with-t get no type"))])
  (check-equal! "schema problem: one diag per library" (list (diag a) (diag b))
                (typed-lines (list a b))))

;; Import cycle members are not typed, even when they take no names
;; from each other: only the cycle diag and its note.
(let* ([a (ty-lib! "cyc-a" "(chezscheme) (build test-cli driver ty cyc-b)" "" bad-call)]
       [b (ty-lib! "cyc-b" "(chezscheme) (build test-cli driver ty cyc-a)" "" bad-call)]
       [lines (typed-lines (list a b))])
  (check-equal! "type-units: no type diag in a cycle" 2 (length lines))
  (check! "type-units: the cycle diag" (contains? (car lines) "error: import cycle")))

;;; Stats

;; front-end/stats and type-units/stats on paths. Returns the units as
;; units-of, the diag lines, and the stats lines.
(define (stats-run paths)
  (let*-values ([(st) (start-stats)]
                [(units diags) (front-end/stats roots "build/gen" paths #f (some st))]
                [(type-diags ifaces)
                 (type-units/stats tables units diags default-max-type-diags (some st))])
    (values (map (lambda (u)
                   (let ([h (unit-header u)])
                     (list (scope:header-file h) (sx:at-node (scope:header-name h))
                           (unit-given? u))))
                 units)
            (apply append (map diag->lines (append diags type-diags)))
            (stats->lines st
                          (map (lambda (u) (scope:header-file (unit-header u))) units)
                          read-file->string))))

;; The word after key in line.
(define (stats-field line key)
  (let ([m (member key (split-words line))])
    (and m (cadr m))))

(define (split-words str)
  (let loop ([cs (string->list str)] [word '()] [words '()])
    (cond
      [(null? cs) (reverse (cons (list->string (reverse word)) words))]
      [(char=? (car cs) #\space)
       (loop (cdr cs) '() (cons (list->string (reverse word)) words))]
      [else (loop (cdr cs) (cons (car cs) word) words)])))

(let* ([dep (ty-lib! "st-dep" "(chezscheme)" "f" "(define (f x) (+ x 1))")]
       [user (ty-lib! "st-user" "(chezscheme) (build test-cli driver ty st-dep)" "g"
                      "(define (g) (f 2))")])
  (let-values ([(units lines stats) (stats-run (list user))])
    (check-equal! "stats: same units as front-end" (units-of (list user)) units)
    (check-equal! "stats: same diags as without" (typed-lines (list user)) lines)
    (check-equal! "stats: a line per unit, then the total" 3 (length stats))
    (check! "stats: dep first, chased"
            (contains? (car stats) (string-append "stats " dep " ")))
    (check! "stats: both typed, with a store"
            (for-all (lambda (l)
                       (let ([n (string->number (stats-field l "store"))])
                         (and n (> n 0))))
                     (list-head stats 2)))
    (check-equal! "stats: the total" '("2" "2")
                  (list (stats-field (caddr stats) "units")
                        (stats-field (caddr stats) "typed")))))

;;; sls-files-under

(define tree (string-append dir "/tree"))

(for-each (lambda (name) (write-file! (string-append "tree/" name) "x"))
          '("b.sls" "a.sls" "sub/c.sls" "sub/deep/d.sls" "run.ss" "x.expected"
            "inputs/y.mini" ".hidden/e.sls" ".f.sls" "sub/.g.sls"))

(check-equal! "sls-files-under: only .sls, sorted, no dot-names"
              (map (lambda (f) (string-append tree "/" f))
                   '("a.sls" "b.sls" "sub/c.sls" "sub/deep/d.sls"))
              (sls-files-under tree))

(check-equal! "sls-files-under: no files" '()
              (sls-files-under (string-append tree "/inputs")))

;; A symlink to a file is taken. A symlink to a dir is not followed, so
;; a loop ends.
(system (string-append "ln -s ../a.sls " tree "/sub/link.sls"
                       " && ln -s .. " tree "/sub/loop"
                       " && ln -s ../sub " tree "/inputs/sub.sls"))

(check-equal! "sls-files-under: symlinks"
              (map (lambda (f) (string-append tree "/" f))
                   '("a.sls" "b.sls" "sub/c.sls" "sub/deep/d.sls" "sub/link.sls"))
              (sls-files-under tree))
