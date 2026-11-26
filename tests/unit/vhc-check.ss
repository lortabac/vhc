;;; bin/vhc-check: usage, exit statuses, dirs, dumps, and the checker's
;;; own code (the self-check, as make check runs it). The fixtures are
;;; in fixtures.ss.
(import (chezscheme) (tests harness) (tests unit-util) (only (checker main) main))

(define dir "build/test-cli")

(system (string-append "rm -rf " dir " && mkdir -p " dir))

;; Runs bin/vhc-check with args. Returns the exit status, stdout and
;; stderr.
(define (vhc-check args)
  (run-capture (string-append (scheme-bin) " --script bin/vhc-check " args)))

;; Writes text to dir/name, making the dirs it needs. Replaces the file
;; if it is there. Returns the path.
(define (write-test-file! name text)
  (let ([path (string-append dir "/" name)])
    (system (string-append "mkdir -p " (path-parent path)))
    (when (file-exists? path) (delete-file path))
    (call-with-output-file path (lambda (p) (display text p)))
    path))

;; The text of a library named after its path under dir, whose body
;; is an if with no else. sub: the path under dir, without .sls.
(define (if-library sub)
  (format "(library (build test-cli ~a) (export) (import (rnrs))\n(if 1 2))\n"
          (list->string (map (lambda (c) (if (char=? c #\/) #\space c))
                             (string->list sub)))))

;; The error of if-library at path.
(define (if-error path)
  (string-append path ":2:1: error: if needs an else arm\n"))

;;; Usage

(define usage "usage: vhc-check [--dump-ast|--dump-scope|--dump-groups|--dump-interface]")

(for-each
 (lambda (args)
   (let-values ([(status out err) (vhc-check args)])
     (check-equal! (string-append "usage '" args "': status 2") 2 status)
     (check! (string-append "usage '" args "': prints usage") (contains? err usage))
     (check-equal! (string-append "usage '" args "': no stdout") "" out)))
 (list ""
       "--frob tests/checker/pass/hello.sls"
       "--dump-ast --dump-groups tests/checker/pass/hello.sls"
       "--dump-interface --dump-ast tests/checker/pass/hello.sls"
       "tests/checker/pass/hello.sls --schema-dir"
       "--schema-dir build/gen --schema-dir build/gen tests/checker/pass/hello.sls"
       "--dump-ast --schema-dir build/gen"
       "-x tests/checker/pass/hello.sls"
       "--schema-dir --dump-ast tests/checker/pass/hello.sls"
       "--no-types --no-types tests/checker/pass/hello.sls"
       "tests/checker/pass/hello.sls --max-type-errors"
       "--max-type-errors tests/checker/pass/hello.sls"
       "--max-type-errors '' tests/checker/pass/hello.sls"
       "--max-type-errors -1 tests/checker/pass/hello.sls"
       "--max-type-errors 1.5 tests/checker/pass/hello.sls"
       "--max-type-errors +3 tests/checker/pass/hello.sls"
       "--max-type-errors 2 --max-type-errors 2 tests/checker/pass/hello.sls"
       "--stats --stats tests/checker/pass/hello.sls"))

(let-values ([(status out err)
              (vhc-check "--no-types tests/checker/pass/hello.sls --no-types")])
  (check! "--no-types twice: message"
          (contains? err "vhc-check: --no-types given twice\n")))

;; --stats twice: the message.
(let-values ([(status out err)
              (vhc-check "--stats tests/checker/pass/hello.sls --stats")])
  (check! "--stats twice: message" (contains? err "vhc-check: --stats given twice\n")))

;; --max-type-errors: the messages.
(for-each
 (lambda (p)
   (let-values ([(status out err) (vhc-check (car p))])
     (check! (string-append "'" (car p) "': message")
             (contains? err (string-append "vhc-check: " (cdr p) "\n")))))
 '(("tests/checker/pass/hello.sls --max-type-errors"
    . "--max-type-errors needs a number")
   ("--max-type-errors '' tests/checker/pass/hello.sls"
    . "--max-type-errors needs a number")
   ("--max-type-errors -1 tests/checker/pass/hello.sls"
    . "--max-type-errors needs a number, got -1")
   ("--max-type-errors 1 tests/checker/pass/hello.sls --max-type-errors 2"
    . "--max-type-errors given twice")))

;; --schema-dir doesn't take an option as its dir.
(let-values ([(status out err)
              (vhc-check "--schema-dir --dump-ast tests/checker/pass/hello.sls")])
  (check! "--schema-dir then an option: message"
          (contains? err "vhc-check: --schema-dir needs a directory\n")))

;;; Status 2

;; - alone is a path, not an option.
(let-values ([(status out err) (vhc-check "-")])
  (check-equal! "- as a path: status 2" 2 status)
  (check-equal! "- as a path: message" "vhc-check: -: no such file or directory\n" err))

(let-values ([(status out err) (vhc-check (string-append dir "/none.sls"))])
  (check-equal! "missing path: status 2" 2 status)
  (check-equal! "missing path: message"
                (string-append "vhc-check: " dir "/none.sls: no such file or directory\n")
                err))

(let-values ([(status out err)
              (vhc-check "--schema-dir tests/checker/pass/hello.sls tests/checker/pass")])
  (check-equal! "schema dir is a file: status 2" 2 status)
  (check! "schema dir is a file: message" (contains? err "not a directory")))

(let-values ([(status out err) (vhc-check "tests/unit/data/bad-utf8.txt")])
  (check-equal! "bad UTF-8: status 2" 2 status)
  (check-equal! "bad UTF-8: message"
                "vhc-check: tests/unit/data/bad-utf8.txt: not valid UTF-8\n" err))

;; Are we root? Root reads a chmod 000 file, and the CI container runs
;; as root.
(define root?
  (let-values ([(status out err) (run-capture "id -u")])
    (string=? out "0\n")))

;; A file with no read permission. Skipped as root.
(unless root?
  (let ([path (write-test-file! "locked.sls" (if-library "locked"))])
    (system (string-append "chmod 000 " path))
    (let-values ([(status out err) (vhc-check path)])
      (check-equal! "unreadable file: status 2" 2 status)
      (check! "unreadable file: i/o error"
              (and (contains? err "vhc-check: i/o error: ")
                   (contains? err "permission denied"))))
    (system (string-append "chmod 644 " path))))

;; bad.sls is reached only by the chase from user.sls. Its diags and
;; user.sls's are not printed.
(system (string-append "cp tests/unit/data/bad-utf8.txt " dir "/bad.sls"))
(let-values ([(status out err)
              (vhc-check (write-test-file! "user.sls"
                                          (string-append
                                           "(library (build test-cli user) (export)\n"
                                           "  (import (rnrs) (build test-cli bad))\n"
                                           "(if 1 2))\n")))])
  (check-equal! "chased bad UTF-8: status 2" 2 status)
  (check-equal! "chased bad UTF-8: message"
                (string-append "vhc-check: " dir "/bad.sls: not valid UTF-8\n") err))

;;; Dirs

;; Only the .sls files are read, at any depth, in sorted order. The
;; others would give diags if read.
(for-each (lambda (name) (write-test-file! name "(("))
          (list "tree/run.ss" "tree/x.expected" "tree/inputs/y.mini" "tree/.hid/c.sls"))
(let* ([a (write-test-file! "tree/a.sls" (if-library "tree/a"))]
       [b (write-test-file! "tree/sub/b.sls" (if-library "tree/sub/b"))]
       [z (write-test-file! "tree/z.sls" (if-library "tree/z"))])
  (let-values ([(status out err) (vhc-check (string-append dir "/tree"))])
    (check-equal! "dir: status 1" 1 status)
    (check-equal! "dir: the .sls files, sorted"
                  (string-append (if-error a) (if-error b) (if-error z)) err))
  ;; The same file twice, spelled two ways, is read once.
  (let-values ([(status out err)
                (vhc-check (string-append "./" dir "//tree/a.sls " a))])
    (check-equal! "one file, two spellings" (if-error a) err)))

;; A dir with no .sls: nothing to do, status 0.
(write-test-file! "nosls/x.txt" "((")
(let-values ([(status out err) (vhc-check (string-append dir "/nosls"))])
  (check-equal! "no .sls: status 0" 0 status)
  (check-equal! "no .sls: no output" "" (string-append out err)))

;;; Two files

;; a imports b and b imports a: one import_cycle, at a's import.
(define (cycle-library self other)
  (format (string-append "(library (build test-cli cyc ~a) (export)\n"
                         "  (import (rnrs) (build test-cli cyc ~a)))\n")
          self other))

(let ([a (write-test-file! "cyc/a.sls" (cycle-library "a" "b"))]
      [b (write-test-file! "cyc/b.sls" (cycle-library "b" "a"))])
  (let-values ([(status out err) (vhc-check (string-append dir "/cyc"))])
    (check-equal! "import cycle: status 1" 1 status)
    (check-equal! "import cycle: no stdout" "" out)
    (check-equal! "import cycle: the diag"
                  (string-append a ":2:18: error: import cycle: (build test-cli cyc a)"
                                 " imports (build test-cli cyc b), which imports"
                                 " (build test-cli cyc a)\n"
                                 b ":2:18: note: (build test-cli cyc b) imports"
                                 " (build test-cli cyc a) here\n")
                  err)))

;; Two files hold (build test-cli dup a). The second is dropped.
(let* ([text "(library (build test-cli dup a) (export) (import (rnrs)))\n"]
       [a (write-test-file! "dup/a.sls" text)]
       [b (write-test-file! "dup/b.sls" text)])
  (let-values ([(status out err) (vhc-check (string-append a " " b))])
    (check-equal! "duplicate library: status 1" 1 status)
    (check-equal! "duplicate library: no stdout" "" out)
    (check-equal! "duplicate library: the diag"
                  (string-append b ":1:10: error: library (build test-cli dup a)"
                                 " is defined twice\n"
                                 a ":1:10: note: first defined here\n")
                  err)))

;;; Dumps

(let-values ([(status out err) (vhc-check "--dump-ast tests/unit/data/ast/imports.sls")])
  (check-equal! "--dump-ast: status 0" 0 status)
  (check-equal! "--dump-ast: golden" (slurp "tests/unit/data/ast/imports.ast") out)
  (check-equal! "--dump-ast: no stderr" "" err))

(let-values ([(status out err)
              (vhc-check "tests/unit/data/groups/basic.sls --dump-groups")])
  (check-equal! "--dump-groups: status 0" 0 status)
  (check-equal! "--dump-groups: golden"
                (string-append "library (tests unit data groups basic)\n"
                               (slurp "tests/unit/data/groups/basic.groups"))
                out)
  (check-equal! "--dump-groups: no stderr" "" err))

;; basic.sls imports dep.sls: only the given library is dumped.
(let-values ([(status out err)
              (vhc-check "--dump-scope tests/unit/data/scope/basic.sls")])
  (check-equal! "--dump-scope: status 0" 0 status)
  (check-equal! "--dump-scope: golden"
                (string-append "library (tests unit data scope basic)\n"
                               (slurp "tests/unit/data/scope/basic.scope"))
                out)
  (check-equal! "--dump-scope: no stderr" "" err))

(let-values ([(status out err) (vhc-check "--no-types --dump-ast checker/read.sls")])
  (check-equal! "--dump-ast read.sls: status 0" 0 status)
  (check! "--dump-ast read.sls: the AST"
          (let ([start "(library \"checker/read.sls\"\n"])
            (and (>= (string-length out) (string-length start))
                 (string=? (substring out 0 (string-length start)) start))))
  (check-equal! "--dump-ast read.sls: no stderr" "" err))

;; A library with body errors has no AST: only its diags. Its scope
;; is still dumped.
(let ([path (write-test-file! "noast.sls" (if-library "noast"))])
  (let-values ([(status out err) (vhc-check (string-append "--dump-ast " path))])
    (check-equal! "no AST: status 1" 1 status)
    (check-equal! "no AST: no dump" "" out)
    (check-equal! "no AST: the diag" (if-error path) err))
  (let-values ([(status out err) (vhc-check (string-append "--dump-scope " path))])
    (check-equal! "scope of no AST: status 1" 1 status)
    (check! "scope of no AST: dumped"
            (contains? out "library (build test-cli noast)\nvalue "))
    (check-equal! "scope of no AST: the diag" (if-error path) err)))

;;; Interfaces

(let-values ([(status out err)
              (vhc-check "--dump-interface tests/checker/pass/poly.sls")])
  (check-equal! "--dump-interface: status 0" 0 status)
  (check-equal! "--dump-interface: golden"
                (string-append "library (tests checker pass poly)\n"
                               (slurp "tests/unit/data/iface/poly.txt"))
                out)
  (check-equal! "--dump-interface: no stderr" "" err))

;; Multiple values in the interface.
(let-values ([(status out err)
              (vhc-check "--dump-interface tests/checker/pass/values.sls")])
  (check-equal! "--dump-interface, values: status 0" 0 status)
  (check-equal! "--dump-interface, values: golden"
                (string-append "library (tests checker pass values)\n"
                               (slurp "tests/unit/data/iface/values.txt"))
                out)
  (check-equal! "--dump-interface, values: no stderr" "" err))

;; Several signatures: " | " between them.
(let-values ([(status out err)
              (vhc-check "--dump-interface tests/checker/pass/varargs.sls")])
  (check-equal! "--dump-interface, varargs: status 0" 0 status)
  (check-equal! "--dump-interface, varargs: golden"
                (string-append "library (tests checker pass varargs)\n"
                               (slurp "tests/unit/data/iface/varargs.txt"))
                out)
  (check-equal! "--dump-interface, varargs: no stderr" "" err))

;; Errors and format: open results, condition guards.
(let-values ([(status out err)
              (vhc-check "--dump-interface tests/checker/pass/errors.sls")])
  (check-equal! "--dump-interface, errors: status 0" 0 status)
  (check-equal! "--dump-interface, errors: golden"
                (string-append "library (tests checker pass errors)\n"
                               (slurp "tests/unit/data/iface/errors.txt"))
                out)
  (check-equal! "--dump-interface, errors: no stderr" "" err))

;; Records: the values, then every record.
(let-values ([(status out err)
              (vhc-check "--dump-interface tests/checker/pass/records.sls")])
  (check-equal! "--dump-interface, records: status 0" 0 status)
  (check-equal! "--dump-interface, records: golden"
                (string-append "library (tests checker pass records)\n"
                               (slurp "tests/unit/data/iface/records.txt"))
                out)
  (check-equal! "--dump-interface, records: no stderr" "" err))

;; Interface goldens: libraries that other fixtures import, plus
;; narrowing, refine, opt, value-of, deferred-user and match.
(for-each
 (lambda (name)
   (let-values ([(status out err)
                 (vhc-check (format "--dump-interface tests/checker/pass/~a.sls" name))])
     (check-equal! (format "--dump-interface, ~a: status 0" name) 0 status)
     (check-equal! (format "--dump-interface, ~a: golden" name)
                   (string-append (format "library (tests checker pass ~a)\n" name)
                                  (slurp (format "tests/unit/data/iface/~a.txt" name)))
                   out)
     (check-equal! (format "--dump-interface, ~a: no stderr" name) "" err)))
 '("shared" "cross-lib" "quote" "narrowing" "refine" "opt" "value-of" "deferred"
   "deferred-user" "match"))

;; An unsolved field: still dumped, closed like a scheme.
(let-values ([(status out err)
              (vhc-check (string-append "--dump-interface "
                                        "tests/checker/fail/type-record-field-free.sls"))])
  (check-equal! "--dump-interface, unsolved field: status 1" 1 status)
  (check! "--dump-interface, unsolved field: the records"
          (contains? out (string-append "record job = (id : number, tags : list(α))\n"
                                        "record tag = (name : α)\n")))
  (check-equal! "--dump-interface, unsolved field: the diags"
                (slurp "tests/checker/fail/type-record-field-free.expected") err))

;; A library with a syntax error is not typed.
(let-values ([(status out err)
              (vhc-check "--dump-interface tests/checker/fail/syntax-if.sls")])
  (check-equal! "--dump-interface, not typed: status 1" 1 status)
  (check-equal! "--dump-interface, not typed: the dump"
                "library (tests checker fail syntax-if)\n(not typed)\n" out))

(let-values ([(status out err)
              (vhc-check "--no-types --dump-interface tests/checker/pass/hello.sls")])
  (check-equal! "--dump-interface, --no-types: status 0" 0 status)
  (check-equal! "--dump-interface, --no-types: the dump"
                "library (tests checker pass hello)\n(not typed)\n" out)
  (check-equal! "--dump-interface, --no-types: no stderr" "" err))

;; Libraries are typed in dependency order, not in argument order.
(let ([a "tests/checker/fail/type-cross-mismatch.sls"]
      [b "tests/checker/pass/cross-lib.sls"])
  (let-values ([(status-1 out-1 err-1) (vhc-check (string-append a " " b))]
               [(status-2 out-2 err-2) (vhc-check (string-append b " " a))])
    (check-equal! "two libraries, either order: status" '(1 1) (list status-1 status-2))
    (check-equal! "two libraries, either order: the diags"
                  (slurp "tests/checker/fail/type-cross-mismatch.expected") err-1)
    (check-equal! "two libraries, either order: same diags" err-1 err-2))
  (let-values ([(status-1 out-1 err-1)
                (vhc-check (string-append "--dump-interface " a " " b))]
               [(status-2 out-2 err-2)
                (vhc-check (string-append "--dump-interface " b " " a))])
    (check! "two libraries, either order: both dumped"
            (and (contains? out-1 "library (tests checker pass cross-lib)\n")
                 (contains? out-1 "library (tests checker fail type-cross-mismatch)\n")))
    (check-equal! "two libraries, either order: same dump" out-1 out-2)))

;;; Types

;; A library with a type error: status 1 typed, 0 with --no-types.
(let ([path (write-test-file! "typed.sls"
                              (string-append "(library (build test-cli typed) (export)"
                                             " (import (chezscheme))\n"
                                             "(string-length 5))\n"))])
  (let-values ([(status out err) (vhc-check path)])
    (check-equal! "type error: status 1" 1 status)
    (check-equal! "type error: the diag"
                  (string-append path ":2:16: error: this expression has type number,"
                                 " but string was expected\n")
                  err))
  (let-values ([(status out err) (vhc-check (string-append "--no-types " path))])
    (check-equal! "type error, --no-types: status 0" 0 status)
    (check-equal! "type error, --no-types: no output" "" (string-append out err))))

;; A front-end error is the same with --no-types: match arity.
(let-values ([(status out err)
              (vhc-check "--no-types tests/checker/fail/syntax-match.sls")])
  (check-equal! "match arity, --no-types: status 1" 1 status)
  (check-equal! "match arity, --no-types: the diags"
                (slurp "tests/checker/fail/syntax-match.expected") err))

;; Type errors in a library that come from the interface of another:
;; values where one is expected, and a number used as a string.
(let ([path (write-test-file! "importer.sls"
                              (string-append "(library (build test-cli importer) (export)"
                                             " (import (chezscheme)"
                                             " (tests checker pass shared))\n"
                                             "(let-values ([(a) (split-sign (list 1))]) a)\n"
                                             "(string-length (area 2)))\n"))])
  (let-values ([(status out err) (vhc-check path)])
    (check-equal! "error from an interface: status 1" 1 status)
    (check-equal! "error from an interface: the diags"
                  (string-append path ":2:19: error: multiple values where one value"
                                 " is expected\n"
                                 path ":3:16: error: this expression has type number,"
                                 " but string was expected\n")
                  err)))

;; --dump-ast on it: the dump, and the type diag.
(let-values ([(status out err)
              (vhc-check (string-append "--dump-ast " dir "/typed.sls"))])
  (check-equal! "type error, --dump-ast: status 1" 1 status)
  (check! "type error, --dump-ast: the AST"
          (contains? out (string-append "(library \"" dir "/typed.sls\"\n")))
  (check! "type error, --dump-ast: the diag" (contains? err ":2:16: error: ")))

;; A library with n type errors, one per line from line 2. Runs it
;; with flags (a string, maybe ""). Returns the path and the lines of
;; stderr.
(define (cap-run-with flags n)
  (let ([path (write-test-file!
               (format "many-~a.sls" n)
               (apply string-append
                      (format "(library (build test-cli many-~a) (export)" n)
                      " (import (chezscheme))\n"
                      (append (map (lambda (i) "(string-length 1)\n") (iota n))
                              (list ")\n"))))])
    (let-values ([(status out err) (vhc-check (string-append flags " " path))])
      (check-equal! (format "cap ~a~a: status 1" n
                            (if (string=? flags "") "" (string-append ", " flags)))
                    1 status)
      (values path (split-lines err)))))

;; cap-run-with, no flags.
(define (cap-run n)
  (cap-run-with "" n))

;; The error at line of path.
(define (cap-error path line)
  (format "~a:~a:16: error: this expression has type number, but string was expected"
          path line))

;; 50: all shown, no warning.
(let-values ([(path lines) (cap-run 50)])
  (check-equal! "cap 50: 50 lines" 50 (length lines))
  (check-equal! "cap 50: the last error" (cap-error path 51) (list-ref lines 49)))

;; 51: 50, then "1 more type error".
(let-values ([(path lines) (cap-run 51)])
  (check-equal! "cap 51: 51 lines" 51 (length lines))
  (check-equal! "cap 51: the last error" (cap-error path 51) (list-ref lines 49))
  (check-equal! "cap 51: the warning"
                (string-append path ":52:16: warning: 1 more type error not shown")
                (list-ref lines 50)))

;; 55: 50, then a warning at the 51st.
(let-values ([(path lines) (cap-run 55)])
  (check-equal! "cap 55: 51 lines" 51 (length lines))
  (check-equal! "cap 55: 50 errors" 50
                (length (filter (lambda (l) (contains? l ": error: ")) lines)))
  (check-equal! "cap 55: the last error" (cap-error path 51) (list-ref lines 49))
  (check-equal! "cap 55: the warning"
                (string-append path ":52:16: warning: 5 more type errors not shown")
                (list-ref lines 50)))

;; --max-type-errors 0: no cap.
(let-values ([(path lines) (cap-run-with "--max-type-errors 0" 55)])
  (check-equal! "cap 0: 55 lines" 55 (length lines))
  (check-equal! "cap 0: no warning" #f
                (exists (lambda (l) (contains? l ": warning: ")) lines))
  (check-equal! "cap 0: the last error" (cap-error path 56) (list-ref lines 54)))

;; --max-type-errors 3: 3, then a warning at the 4th.
(let-values ([(path lines) (cap-run-with "--max-type-errors 3" 55)])
  (check-equal! "cap 3: 4 lines" 4 (length lines))
  (check-equal! "cap 3: the last error" (cap-error path 4) (list-ref lines 2))
  (check-equal! "cap 3: the warning"
                (string-append path ":5:16: warning: 52 more type errors not shown")
                (list-ref lines 3)))

;; --max-type-errors 55 with 55 errors: all shown.
(let-values ([(path lines) (cap-run-with "--max-type-errors 55" 55)])
  (check-equal! "cap 55 of 55: 55 lines" 55 (length lines)))

;; A type_name field in a schema is a scope error: --no-types gives it
;; too.
(let-values ([(status out err)
              (vhc-check "--no-types tests/checker/fail/type-schema-field.sls")])
  (check-equal! "type_name field, --no-types: status 1" 1 status)
  (check-equal! "type_name field, --no-types: the diag"
                (slurp "tests/checker/fail/type-schema-field.expected") err))

;; A bad signature table is a tool error. main is called directly,
;; with its stderr in a string.
(let-values ([(status err)
              (let-values ([(port get) (open-string-output-port)])
                (let ([status (parameterize ([current-error-port port])
                                (main (list "tests/checker/pass/hello.sls")
                                      (map car (library-directories))
                                      "build/gen"
                                      "tests/unit/data/sigs/tables-bad"))])
                  (values status (get))))])
  (check-equal! "bad table: status 2" 2 status)
  (check! "bad table: a tool error" (contains? err "vhc-check: internal error: "))
  (check! "bad table: the place and the problem"
          (contains? err (string-append "tests/unit/data/sigs/tables-bad/bad.scm:3:7:"
                                        " unknown type nosuch"))))

;; --no-types doesn't read the tables.
(let-values ([(port get) (open-string-output-port)])
  (check-equal! "bad table, --no-types: status 0" 0
                (parameterize ([current-error-port port])
                  (main (list "--no-types" "tests/checker/pass/hello.sls")
                        (map car (library-directories))
                        "build/gen"
                        "tests/unit/data/sigs/tables-bad"))))

;;; --schema-dir

(system (string-append "mkdir -p " dir "/no-schemas"))
(let-values ([(status out err)
              (vhc-check (string-append "--schema-dir " dir
                                        "/no-schemas checker/read.sls"))])
  (check-equal! "empty schema dir: status 1" 1 status)
  (check! "empty schema dir: missing library"
          (contains? err "error: library (ychr ground-types sx) not found")))

;;; --stats

;; str split at each space.
(define (split-spaces str)
  (let loop ([cs (string->list str)] [word '()] [words '()])
    (cond
      [(null? cs) (reverse (cons (list->string (reverse word)) words))]
      [(char=? (car cs) #\space)
       (loop (cdr cs) '() (cons (list->string (reverse word)) words))]
      [else (loop (cdr cs) (cons (car cs) word) words)])))

;; Is str all digits?
(define (digits? str)
  (and (> (string-length str) 0)
       (for-all char-numeric? (string->list str))))

;; The keys of a split line after its first n words, and their values.
(define (keys-of words n)
  (let loop ([ws (list-tail words n)])
    (if (or (null? ws) (null? (cdr ws))) '() (cons (car ws) (loop (cddr ws))))))

(define (values-of words n)
  (let loop ([ws (list-tail words n)])
    (if (or (null? ws) (null? (cdr ws))) '() (cons (cadr ws) (loop (cddr ws))))))

;; The value of key in a split line.
(define (field words key)
  (let ([m (member key words)])
    (and m (pair? (cdr m)) (cadr m))))

(define unit-keys '("lines" "front_ms" "types_ms" "match_ms" "store" "alloc_kb"))
(define total-keys '("units" "typed" "lines" "front_ms" "types_ms" "match_ms" "store_max"
                     "alloc_kb" "run_ms" "cpu_ms" "gc_ms"))

;; The newlines in the file at path.
(define (newlines path)
  (length (filter (lambda (c) (char=? c #\newline)) (string->list (slurp path)))))

(let-values ([(status out err) (vhc-check "--stats tests/checker/pass/hello.sls")])
  (let* ([lines (split-lines out)]
         [unit (split-spaces (car lines))]
         [total (split-spaces (cadr lines))])
    (check-equal! "--stats: status 0" 0 status)
    (check-equal! "--stats: no stderr" "" err)
    (check-equal! "--stats: two lines" 2 (length lines))
    (check-equal! "--stats: unit line head" '("stats" "tests/checker/pass/hello.sls")
                  (list-head unit 2))
    (check-equal! "--stats: unit keys" unit-keys (keys-of unit 2))
    (check! "--stats: unit values are numbers" (for-all digits? (values-of unit 2)))
    (check-equal! "--stats: unit line length" 14 (length unit))
    (check-equal! "--stats: lines of the file"
                  (number->string (newlines "tests/checker/pass/hello.sls"))
                  (field unit "lines"))
    (check-equal! "--stats: total head" "stats-total" (car total))
    (check-equal! "--stats: total keys" total-keys (keys-of total 1))
    (check-equal! "--stats: total line length" 23 (length total))
    (check! "--stats: total values are numbers" (for-all digits? (values-of total 1)))
    (check-equal! "--stats: one unit, typed" '("1" "1")
                  (list (field total "units") (field total "typed")))))

;; Status and stderr don't change with --stats.
(for-each
 (lambda (args)
   (let-values ([(status out err) (vhc-check args)]
                [(status-s out-s err-s) (vhc-check (string-append "--stats " args))])
     (check-equal! (string-append "--stats '" args "': same status") status status-s)
     (check-equal! (string-append "--stats '" args "': same stderr") err err-s)
     (check! (string-append "--stats '" args "': stats lines")
             (for-all (lambda (l) (starts-with? l "stats")) (split-lines out-s)))))
 '("tests/checker/fail/type-cross-mismatch.sls" "tests/checker/pass"))

;; After a dump: the dump, then the stats.
(let-values ([(status out err) (vhc-check "--dump-interface tests/checker/pass/poly.sls")]
             [(status-s out-s err-s)
              (vhc-check "--dump-interface --stats tests/checker/pass/poly.sls")])
  (check! "--stats after a dump: the dump first" (starts-with? out-s out))
  (check-equal! "--stats after a dump: then the stats"
                '("stats" "stats-total")
                (map (lambda (l) (car (split-spaces l)))
                     (split-lines (substring out-s (string-length out)
                                             (string-length out-s))))))

;; --no-types: no types, no match, no store.
(let-values ([(status out err)
              (vhc-check "--no-types --stats tests/checker/pass/hello.sls")])
  (let ([unit (split-spaces (car (split-lines out)))]
        [total (split-spaces (cadr (split-lines out)))])
    (check-equal! "--stats --no-types: status 0" 0 status)
    (check-equal! "--stats --no-types: not typed" '("-" "-" "-")
                  (map (lambda (k) (field unit k)) '("types_ms" "match_ms" "store")))
    (check! "--stats --no-types: front and alloc"
            (for-all digits? (map (lambda (k) (field unit k)) '("front_ms" "alloc_kb"))))
    (check-equal! "--stats --no-types: typed 0" "0" (field total "typed"))
    (check-equal! "--stats --no-types: no store_max" "-" (field total "store_max"))))

;; A body error: not typed.
(let ([path (write-test-file! "stats-noast.sls" (if-library "stats-noast"))])
  (let-values ([(status out err) (vhc-check (string-append "--stats " path))])
    (let ([unit (split-spaces (car (split-lines out)))])
      (check-equal! "--stats, body error: status 1" 1 status)
      (check-equal! "--stats, body error: the path" path (cadr unit))
      (check-equal! "--stats, body error: not typed" "-" (field unit "types_ms")))))

;; Exit 2: nothing on stdout.
(let-values ([(status out err) (vhc-check "--stats tests/unit/data/bad-utf8.txt")])
  (check-equal! "--stats, bad UTF-8: status 2" 2 status)
  (check-equal! "--stats, bad UTF-8: no stdout" "" out))

;;; The checked set

(define (make-lines target)
  (let-values ([(status out err)
                (run-capture (string-append "make -s --no-print-directory " target))])
    (split-lines out)))

;; What make check runs: the typed list, then the runtime files with
;; --no-types.
(let-values ([(status out err)
              (vhc-check (join-with (make-lines "print-check-typed") " "))])
  (check-equal! "checked set: status 0" 0 status)
  (check-equal! "checked set: no output" "" (string-append out err)))

(let-values ([(status out err)
              (vhc-check (string-append "--no-types "
                                        (join-with (make-lines "print-check-runtime") " ")))])
  (check-equal! "runtime: status 0" 0 status)
  (check-equal! "runtime: no output" "" (string-append out err)))

;; (vhc runtime prims) is trusted: an importer passes --no-types, and
;; the file itself is dropped from a typed run.
(let-values ([(status out err)
              (vhc-check "--no-types tests/checker/pass/runtime-prims.sls")])
  (check-equal! "runtime prims importer, --no-types: status 0" 0 status)
  (check-equal! "runtime prims importer, --no-types: no output" ""
                (string-append out err)))

(let-values ([(status out err) (vhc-check "vhc/runtime/prims.sls")])
  (check-equal! "runtime prims, typed: status 0" 0 status)
  (check-equal! "runtime prims, typed: no output" "" (string-append out err)))

;; Same for (vhc runtime exception).
(let-values ([(status out err)
              (vhc-check "--no-types tests/checker/pass/runtime-exception.sls")])
  (check-equal! "runtime exception importer, --no-types: status 0" 0 status)
  (check-equal! "runtime exception importer, --no-types: no output" ""
                (string-append out err)))

(let-values ([(status out err) (vhc-check "vhc/runtime/exception.sls")])
  (check-equal! "runtime exception, typed: status 0" 0 status)
  (check-equal! "runtime exception, typed: no output" "" (string-append out err)))

;; A record parent passes --no-types, and is an error in a typed run.
(let ([path (write-test-file!
             "parent.sls"
             (string-append
              "(library (build test-cli parent) (export make-kid kid-s base-code)\n"
              "  (import (chezscheme))\n"
              "(define-record-type base (fields (mutable code)))\n"
              "(define-record-type kid (parent base) (fields s) (sealed #t))\n)\n"))])
  (let-values ([(status out err) (vhc-check (string-append "--no-types " path))])
    (check-equal! "parent, --no-types: status 0" 0 status)
    (check-equal! "parent, --no-types: no output" "" (string-append out err)))
  (let-values ([(status out err) (vhc-check path)])
    (check-equal! "parent, typed: status 1" 1 status)
    (check-equal! "parent, typed: the diag"
                  (string-append path ":4:25: error: parent is only allowed"
                                 " in untyped libraries (--no-types)\n")
                  err)))

;; From another dir: the launcher finds the root by its own path, so
;; the paths start with ../.
(define (add-dotdot text)
  (list->string
   (let loop ([cs (string->list text)] [start? #t])
     (cond
       [(null? cs) '()]
       [start? (append (string->list "../") (loop cs #f))]
       [else (cons (car cs) (loop (cdr cs) (char=? (car cs) #\newline)))]))))

(let-values ([(status out err)
              (run-capture (string-append "cd bin && " (scheme-bin)
                                          " --script ./vhc-check"
                                          " ../tests/checker/fail/syntax-if.sls"))])
  (check-equal! "from bin/: status 1" 1 status)
  (check-equal! "from bin/: the diags"
                (add-dotdot (slurp "tests/checker/fail/syntax-if.expected")) err))
