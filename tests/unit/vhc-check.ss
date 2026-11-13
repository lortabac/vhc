;;; bin/vhc-check: the stub prints ok on a library, and refuses bad
;;; usage, missing files and files that aren't libraries.
(import (chezscheme) (tests harness) (tests unit-util))

(system "rm -rf build/test-check && mkdir -p build/test-check")

;; Runs bin/vhc-check with args. Returns the exit status.
(define (vhc-check args)
  (system (string-append
           (or (getenv "SCHEME") "scheme")
           " --script bin/vhc-check " args
           " >build/test-check/out.txt 2>build/test-check/err.txt")))

;; What the last vhc-check printed on stdout.
(define (last-out) (slurp "build/test-check/out.txt"))

(check-equal! "hello.sls: status 0" 0 (vhc-check "tests/checker/pass/hello.sls"))
(check-equal! "hello.sls: prints ok" "ok\n" (last-out))

(check-equal! "no arguments: status 2" 2 (vhc-check ""))

(check-equal! "a missing file: status 2" 2 (vhc-check "build/test-check/none.sls"))

(check-equal! "not a library: status 1" 1 (vhc-check "tests/unit/data/not-library.sls"))
(check-equal! "not a library: prints nothing" "" (last-out))

;; Writes text to build/test-check/NAME, runs vhc-check on it, and
;; returns whether it exits 1 with msg on stderr.
(define (refused? name text msg)
  (let ([path (string-append "build/test-check/" name)])
    (call-with-output-file path (lambda (p) (display text p)))
    (and (= 1 (vhc-check path))
         (contains? (slurp "build/test-check/err.txt") msg))))

(check! "an empty name is refused"
        (refused? "empty-name.sls" "(library () (export) (import (rnrs)))"
                  "not a (library NAME"))
(check! "a version is refused"
        (refused? "version.sls" "(library (a (1)) (export) (import (rnrs)))"
                  "library versions are not supported"))
(check! "a syntax error names the file"
        (refused? "syntax.sls" "(library (a) (export) (import (rnrs))"
                  "of #<input port build/test-check/syntax.sls>"))
(check! "an empty file is refused"
        (refused? "empty.sls" "" "empty file"))
