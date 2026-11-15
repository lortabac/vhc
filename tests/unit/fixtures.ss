;;; Runs the checker fixtures through bin/vhc-check, one process per
;;; file: each pass/ file gives status 0 and no output, each fail/ file
;;; status 1 and its .expected lines on stderr. Then one run on all the
;;; fail/ files gives all the .expected texts, in file order. pending/
;;; files are forms the typechecker can't take yet. With --no-types they
;;; give status 0 and no output. Typed, they give what they give today:
;;; status 1 and their .expected lines, or with no .expected, status 0
;;; and no output.
(import (chezscheme) (tests harness) (tests unit-util))

;; Runs bin/vhc-check on paths. Returns the exit status, stdout and
;; stderr.
(define (vhc-check paths)
  (run-capture (apply string-append (scheme-bin) " --script bin/vhc-check"
                      (map (lambda (p) (string-append " " p)) paths))))

;; The .sls files in dir, sorted, as dir/name.
(define (sls-files dir)
  (map (lambda (f) (string-append dir "/" f))
       (filter (lambda (f) (string=? (path-extension f) "sls"))
               (list-sort string<? (directory-list dir)))))

(define (expected-of path)
  (string-append (path-root path) ".expected"))

;;; pass/

(define pass-files (sls-files "tests/checker/pass"))

(check! "pass fixtures" (>= (length pass-files) 3))

(for-each
 (lambda (path)
   (let-values ([(status out err) (vhc-check (list path))])
     (check-equal! (string-append path ": status 0") 0 status)
     (check-equal! (string-append path ": no output") "" (string-append out err))))
 pass-files)

;;; pending/

(define pending-files (sls-files "tests/checker/pending"))

(check! "pending fixtures" (>= (length pending-files) 2))

(for-each
 (lambda (path)
   (let-values ([(status out err) (vhc-check (list "--no-types" path))])
     (check-equal! (string-append path ": --no-types, status 0") 0 status)
     (check-equal! (string-append path ": --no-types, no output") ""
                   (string-append out err)))
   (let ([expected (expected-of path)])
     (let-values ([(status out err) (vhc-check (list path))])
       (cond
         [(file-exists? expected)
          (check-equal! (string-append path ": typed, status 1") 1 status)
          (check-equal! (string-append path ": typed, diags") (slurp expected) err)]
         [else
          (check-equal! (string-append path ": typed, status 0") 0 status)
          (check-equal! (string-append path ": typed, no stderr") "" err)])
       (check-equal! (string-append path ": typed, no stdout") "" out))))
 pending-files)

;;; fail/

(define fail-files (sls-files "tests/checker/fail"))

(check! "at least 12 fail fixtures" (>= (length fail-files) 12))

(for-each
 (lambda (path)
   (let ([expected (expected-of path)])
     (cond
       [(not (file-exists? expected))
        (check! (string-append expected " exists") #f)]
       [else
        (let-values ([(status out err) (vhc-check (list path))])
          (check-equal! (string-append path ": status 1") 1 status)
          (check-equal! (string-append path ": diags") (slurp expected) err)
          (check-equal! (string-append path ": no stdout") "" out))])))
 fail-files)

;; All at once: the diags are sorted by file, so the texts come in file
;; order.
(let-values ([(status out err) (vhc-check fail-files)])
  (check-equal! "all fail fixtures: status 1" 1 status)
  (check-equal! "all fail fixtures: no stdout" "" out)
  (check-equal! "all fail fixtures: diags"
                (apply string-append
                       (map (lambda (p)
                              (let ([expected (expected-of p)])
                                (if (file-exists? expected) (slurp expected) "")))
                            fail-files))
                err))

;; No .expected without its .sls, in fail/, pass/ and pending/.
(for-each
 (lambda (fixture-dir)
   (check-equal! (string-append fixture-dir ": no stray .expected") '()
                 (filter (lambda (f)
                           (let ([sls (string-append fixture-dir "/"
                                                     (path-root f) ".sls")])
                             (and (string=? (path-extension f) "expected")
                                  (not (file-exists? sls)))))
                         (directory-list fixture-dir))))
 (list "tests/checker/fail" "tests/checker/pass" "tests/checker/pending"))
