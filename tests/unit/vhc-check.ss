;;; bin/vhc-check: the stub prints ok on a library, and refuses bad
;;; usage, missing files and files that aren't libraries.
(import (chezscheme) (tests harness) (tests unit-util))

(system "rm -rf build/test-check && mkdir -p build/test-check")

;; Runs bin/vhc-check with args. Returns the exit status, stdout and
;; stderr.
(define (vhc-check args)
  (run-capture (string-append (scheme-bin) " --script bin/vhc-check " args)))

;; The exit status of vhc-check.
(define (vhc-check-status args)
  (let-values ([(status out err) (vhc-check args)])
    status))

;; Writes text to build/test-check/NAME. Returns the path.
(define (write-test-file name text)
  (let ([path (string-append "build/test-check/" name)])
    (call-with-output-file path (lambda (p) (display text p)))
    path))

(let-values ([(status out err) (vhc-check "tests/checker/pass/hello.sls")])
  (check-equal! "hello.sls: status 0" 0 status)
  (check-equal! "hello.sls: prints ok" "ok\n" out))

(check-equal! "no arguments: status 2" 2 (vhc-check-status ""))

(check-equal! "a missing file: status 2" 2 (vhc-check-status "build/test-check/none.sls"))

(let-values ([(status out err) (vhc-check "tests/unit/data/not-library.sls")])
  (check-equal! "not a library: status 1" 1 status)
  (check-equal! "not a library: prints nothing" "" out))

;; A library with no defines gets a warning, and is still ok.
(let-values ([(status out err)
              (vhc-check (write-test-file "no-defs.sls"
                                          "(library (a) (export) (import (rnrs)) 1)"))])
  (check-equal! "no definitions: status 0" 0 status)
  (check-equal! "no definitions: prints ok" "ok\n" out)
  (check! "no definitions: warns"
          (contains? err "no-defs.sls:0:0: warning: no definitions")))

;; Writes text to build/test-check/NAME, runs vhc-check on it, and
;; returns whether it exits 1 with msg on stderr.
(define (refused? name text msg)
  (let-values ([(status out err) (vhc-check (write-test-file name text))])
    (and (= 1 status) (contains? err msg))))

(check! "an empty name is refused"
        (refused? "empty-name.sls" "(library () (export) (import (rnrs)))"
                  "not a (library NAME"))
(check! "a version is refused"
        (refused? "version.sls" "(library (a (1)) (export) (import (rnrs)))"
                  "library versions are not supported"))
(check! "a syntax error names the file"
        (refused? "syntax.sls" "(library (a) (export) (import (rnrs))"
                  "build/test-check/syntax.sls: syntax error"))
(check! "an empty file is refused"
        (refused? "empty.sls" "" "empty file"))
