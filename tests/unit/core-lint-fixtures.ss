;;; Runs the Lint fixtures (tests/core/lint) through bin/vhc-core lint
;;; and check --lint, one process per file: each pass/ file gives
;;; status 0 and "PATH: ok", each fail/ file status 1 and its .expected
;;; lines on stderr. Plain check is ok on all of them. Then the exit 2
;;; cases: no externals section (X1) and usage.
(import (chezscheme) (tests harness) (tests unit-util) (tests core-util))

;; The paths joined, each with a space before it.
(define (join paths)
  (apply string-append (map (lambda (p) (string-append " " p)) paths)))

;; The files in dir with extension ext, sorted, as dir/name.
(define (files-of dir ext)
  (map (lambda (f) (string-append dir "/" f))
       (filter (lambda (f) (string=? (path-extension f) ext))
               (list-sort string<? (directory-list dir)))))

(define (expected-of path)
  (string-append (path-root path) ".expected"))

;; The .expected of path, "" if there is none (a check fails then).
(define (expected-text path)
  (let ([expected (expected-of path)])
    (if (file-exists? expected) (slurp expected) "")))

(define no-externals "tests/core/lint/no-externals.vcore")

(define x1-line
  (string-append "vhc-core: " no-externals
                 ": no externals section: run the exporter with the externals option\n"))

(define pass-files (files-of "tests/core/lint/pass" "vcore"))

(define fail-files (files-of "tests/core/lint/fail" "vcore"))

(check! "at least 3 lint pass fixtures" (>= (length pass-files) 3))
(check! "at least 6 lint fail fixtures" (>= (length fail-files) 6))

;;; Exit 0

(for-each
 (lambda (path)
   (for-each
    (lambda (command)
      (let-values ([(status out err) (vhc-core (string-append command " " path))])
        (check-equal! (string-append path ": " command ": status 0") 0 status)
        (check-equal! (string-append path ": " command ": ok")
                      (string-append path ": ok\n") out)
        (check-equal! (string-append path ": " command ": no stderr") "" err)))
    '("lint" "check --lint")))
 pass-files)

(let-values ([(status out err) (vhc-core (string-append "lint" (join pass-files)))])
  (check-equal! "all lint pass fixtures: status 0" 0 status)
  (check-equal! "all lint pass fixtures: ok lines"
                (apply string-append
                       (map (lambda (p) (string-append p ": ok\n")) pass-files))
                out)
  (check-equal! "all lint pass fixtures: no stderr" "" err))

;;; Exit 1

(for-each
 (lambda (path)
   (check! (string-append (expected-of path) " exists") (file-exists? (expected-of path)))
   (for-each
    (lambda (command)
      (let-values ([(status out err) (vhc-core (string-append command " " path))])
        (check-equal! (string-append path ": " command ": status 1") 1 status)
        (check-equal! (string-append path ": " command ": diags")
                      (expected-text path) err)
        (check-equal! (string-append path ": " command ": no stdout") "" out)))
    '("lint" "check --lint")))
 fail-files)

(let-values ([(status out err) (vhc-core (string-append "lint" (join fail-files)))])
  (check-equal! "all lint fail fixtures: status 1" 1 status)
  (check-equal! "all lint fail fixtures: no stdout" "" out)
  (check-equal! "all lint fail fixtures: diags"
                (apply string-append (map expected-text fail-files))
                err))

;; A reader diag: no lint runs, the diags are the reader's.
(let ([path "tests/core/sexp/fail/version.vcore"])
  (let-values ([(status out err) (vhc-core (string-append "lint " path))])
    (check-equal! "lint of a file that doesn't read: status 1" 1 status)
    (check-equal! "lint of a file that doesn't read: reader diags"
                  (expected-text path) err)
    (check-equal! "lint of a file that doesn't read: no stdout" "" out)))

;;; Plain check

;; The failures are Lint's, not the reader's.
(for-each
 (lambda (path)
   (let-values ([(status out err) (vhc-core (string-append "check " path))])
     (check-equal! (string-append path ": check: status 0") 0 status)
     (check-equal! (string-append path ": check: ok") (string-append path ": ok\n") out)
     (check-equal! (string-append path ": check: no stderr") "" err)))
 (append pass-files fail-files (list no-externals)))

;;; Exit 2

;; No externals section (X1): one line, nothing linted.
(for-each
 (lambda (command)
   (let-values ([(status out err) (vhc-core (string-append command " " no-externals))])
     (check-equal! (string-append "X1: " command ": status 2") 2 status)
     (check-equal! (string-append "X1: " command ": message") x1-line err)
     (check-equal! (string-append "X1: " command ": no stdout") "" out)))
 '("lint" "check --lint"))

;; The other files are still linted, and the status is 2 at the end.
(let-values ([(status out err)
              (vhc-core (string-append "lint " (car pass-files) " " no-externals " "
                                       (cadr pass-files)))])
  (check-equal! "X1 among good files: status 2" 2 status)
  (check-equal! "X1 among good files: ok lines"
                (string-append (car pass-files) ": ok\n" (cadr pass-files) ": ok\n")
                out)
  (check-equal! "X1 among good files: message" x1-line err))

(let-values ([(status out err)
              (vhc-core (string-append "lint " (car fail-files) " " no-externals))])
  (check-equal! "X1 after a fail file: status 2" 2 status)
  (check-equal! "X1 after a fail file: no stdout" "" out)
  (check-equal! "X1 after a fail file: diags, then the message"
                (string-append (expected-text (car fail-files)) x1-line)
                err))

;; Usage errors: --lint only right after check.
(define usage
  (string-append "usage: vhc-core check [--lint] FILE... | vhc-core lint FILE..."
                 " | vhc-core print [--pretty] FILE..."))

;; How many times sub is in str.
(define (count-of str sub)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i 0] [k 0])
      (cond
        [(> (+ i m) n) k]
        [(string=? (substring str i (+ i m)) sub) (loop (+ i 1) (+ k 1))]
        [else (loop (+ i 1) k)]))))

(define (check-usage! name args)
  (let-values ([(status out err) (vhc-core args)])
    (check-equal! (string-append name ": status 2") 2 status)
    (check-equal! (string-append name ": no stdout") "" out)
    (check! (string-append name ": message on stderr") (starts-with? err "vhc-core: "))
    (check-equal! (string-append name ": the usage line once") 1 (count-of err usage))))

(define a-pass (car pass-files))

(check-usage! "lint without a file" "lint")
(check-usage! "check --lint without a file" "check --lint")
(check-usage! "--lint after the file" (string-append "check " a-pass " --lint"))
(check-usage! "lint --lint" (string-append "lint --lint " a-pass))
(check-usage! "print --lint" (string-append "print --lint " a-pass))
(check-usage! "check --lint --lint" (string-append "check --lint --lint " a-pass))

(let-values ([(status out err) (vhc-core "lint build/no-such-file.vcore")])
  (check-equal! "lint of a missing file: status 2" 2 status)
  (check-equal! "lint of a missing file: no stdout" "" out)
  (check-equal! "lint of a missing file: message"
                "vhc-core: build/no-such-file.vcore: no such file or directory\n" err))

;;; No stray .expected

;; In fail/, each .expected has its .vcore. Elsewhere there is none.
(check-equal! "tests/core/lint/fail: no stray .expected" '()
              (filter (lambda (f)
                        (and (string=? (path-extension f) "expected")
                             (not (file-exists? (string-append "tests/core/lint/fail/"
                                                               (path-root f) ".vcore")))))
                      (directory-list "tests/core/lint/fail")))

(for-each
 (lambda (dir)
   (check-equal! (string-append dir ": no .expected") '()
                 (filter (lambda (f) (string=? (path-extension f) "expected"))
                         (directory-list dir))))
 (list "tests/core/lint/pass" "tests/core/lint"))
