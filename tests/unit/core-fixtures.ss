;;; Runs the Core fixtures (tests/core/sexp) through bin/vhc-core, one
;;; process per file: each pass/ file gives status 0 and "PATH: ok",
;;; each fail/ file status 1 and its .expected lines on stderr. Then one
;;; run on all the fail/ files, the exit 2 cases, and print and print
;;; --pretty on the pass/ files.
(import (chezscheme) (tests harness) (tests unit-util))

;; Runs bin/vhc-core with args (a string). Returns the exit status,
;; stdout and stderr.
(define (vhc-core args)
  (run-capture (string-append (scheme-bin) " --script bin/vhc-core " args)))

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

;; The pretty text with each LF that is followed by a space (a break
;; inside an entry) and the spaces after it replaced by one space.
(define (undo text)
  (call-with-string-output-port
   (lambda (out)
     (let copy ([i 0])
       (when (< i (string-length text))
         (let ([c (string-ref text i)])
           (cond
             [(and (char=? c #\newline)
                   (< (+ i 1) (string-length text))
                   (char=? (string-ref text (+ i 1)) #\space))
              (put-char out #\space)
              (let skip-indent ([j (+ i 1)])
                (if (and (< j (string-length text))
                         (char=? (string-ref text j) #\space))
                    (skip-indent (+ j 1))
                    (copy j)))]
             [else
              (put-char out c)
              (copy (+ i 1))])))))))

;;; pass/

(define pass-files (files-of "tests/core/sexp/pass" "vcore"))

(check! "at least 9 pass fixtures" (>= (length pass-files) 9))

(for-each
 (lambda (path)
   (let-values ([(status out err) (vhc-core (string-append "check " path))])
     (check-equal! (string-append path ": status 0") 0 status)
     (check-equal! (string-append path ": ok") (string-append path ": ok\n") out)
     (check-equal! (string-append path ": no stderr") "" err))
   (let-values ([(status out err) (vhc-core (string-append "print " path))])
     (check-equal! (string-append path ": print status") 0 status)
     (check-equal! (string-append path ": print is the file") (slurp path) out)
     (check-equal! (string-append path ": print no stderr") "" err))
   (let-values ([(status out err) (vhc-core (string-append "print --pretty " path))])
     (check-equal! (string-append path ": pretty status") 0 status)
     (check-equal! (string-append path ": pretty undoes to the file") (slurp path)
                   (undo out))
     (check-equal! (string-append path ": pretty no stderr") "" err)))
 pass-files)

;; Several files at once: one ok line each, in order.
(let-values ([(status out err) (vhc-core (string-append "check" (join pass-files)))])
  (check-equal! "all pass fixtures: status 0" 0 status)
  (check-equal! "all pass fixtures: ok lines"
                (apply string-append
                       (map (lambda (p) (string-append p ": ok\n")) pass-files))
                out)
  (check-equal! "all pass fixtures: no stderr" "" err))

;;; fail/

(define fail-files (files-of "tests/core/sexp/fail" "vcore"))

(check! "at least 10 fail fixtures" (>= (length fail-files) 10))

(for-each
 (lambda (path)
   (let ([expected (expected-of path)])
     (cond
       [(not (file-exists? expected))
        (check! (string-append expected " exists") #f)]
       [else
        (let-values ([(status out err) (vhc-core (string-append "check " path))])
          (check-equal! (string-append path ": status 1") 1 status)
          (check-equal! (string-append path ": diags") (slurp expected) err)
          (check-equal! (string-append path ": no stdout") "" out))
        (let-values ([(status out err) (vhc-core (string-append "print " path))])
          (check-equal! (string-append path ": print status 1") 1 status)
          (check-equal! (string-append path ": print diags") (slurp expected) err)
          (check-equal! (string-append path ": print no stdout") "" out))])))
 fail-files)

;; All at once: the diags come in file order.
(let-values ([(status out err) (vhc-core (string-append "check" (join fail-files)))])
  (check-equal! "all fail fixtures: status 1" 1 status)
  (check-equal! "all fail fixtures: no stdout" "" out)
  (check-equal! "all fail fixtures: diags"
                (apply string-append
                       (map (lambda (p)
                              (let ([expected (expected-of p)])
                                (if (file-exists? expected) (slurp expected) "")))
                            fail-files))
                err))

;; A bad file between good ones: the good ones still print ok.
(let-values ([(status out err)
              (vhc-core (string-append "check " (car pass-files) " " (car fail-files)
                                       " " (cadr pass-files)))])
  (check-equal! "mixed files: status 1" 1 status)
  (check-equal! "mixed files: ok lines"
                (string-append (car pass-files) ": ok\n" (cadr pass-files) ": ok\n")
                out)
  (check-equal! "mixed files: diags" (slurp (expected-of (car fail-files))) err))

;; The same with stderr on stdout: the output comes in file order.
(let-values ([(status out err)
              (vhc-core (string-append "check " (car pass-files) " " (car fail-files)
                                       " " (cadr pass-files) " 2>&1"))])
  (check-equal! "mixed files, one stream: status 1" 1 status)
  (check-equal! "mixed files, one stream: file order"
                (string-append (car pass-files) ": ok\n"
                               (slurp (expected-of (car fail-files)))
                               (cadr pass-files) ": ok\n")
                out))

;;; Exit 2

(define (check-exit-2! name args)
  (let-values ([(status out err) (vhc-core args)])
    (check-equal! (string-append name ": status 2") 2 status)
    (check-equal! (string-append name ": no stdout") "" out)
    (check! (string-append name ": message on stderr")
            (starts-with? err "vhc-core: "))))

(check-exit-2! "no args" "")
(check-exit-2! "unknown command" "frob tests/core/sexp/pass/header.vcore")
(check-exit-2! "check without a file" "check")
(check-exit-2! "print without a file" "print --pretty")
(check-exit-2! "unknown option" "check --frob tests/core/sexp/pass/header.vcore")
(check-exit-2! "missing file" "check build/no-such-file.vcore")
(check-exit-2! "missing file after a good one"
             "print tests/core/sexp/pass/header.vcore build/no-such-file.vcore")

;; A directory as FILE.
(let-values ([(status out err)
              (vhc-core "check tests/core/sexp/pass/header.vcore tests/core/sexp")])
  (check-equal! "directory: status 2" 2 status)
  (check-equal! "directory: no stdout" "" out)
  (check-equal! "directory: message" "vhc-core: tests/core/sexp: is a directory\n" err))

;; A file that isn't UTF-8: the byte #xFF.
(system "mkdir -p build/test-core-fixtures")
(let ([path "build/test-core-fixtures/bad-utf8.vcore"])
  (call-with-port (open-file-output-port path (file-options no-fail))
    (lambda (p)
      (put-bytevector p (bytevector 40 255 41 10))))
  (let-values ([(status out err) (vhc-core (string-append "check " path))])
    (check-equal! "non-UTF-8: status 2" 2 status)
    (check-equal! "non-UTF-8: no stdout" "" out)
    (check-equal! "non-UTF-8: message"
                  (string-append "vhc-core: " path ": not valid UTF-8\n")
                  err))
  ;; A bad file before it: its diags are not printed either (D135).
  (let-values ([(status out err)
                (vhc-core (string-append "check " (car fail-files) " "
                                         (car pass-files) " " path))])
    (check-equal! "non-UTF-8 last: status 2" 2 status)
    (check-equal! "non-UTF-8 last: no stdout" "" out)
    (check-equal! "non-UTF-8 last: only the message"
                  (string-append "vhc-core: " path ": not valid UTF-8\n")
                  err)))

;;; No stray .expected

(for-each
 (lambda (dir)
   (check-equal! (string-append dir ": no stray .expected") '()
                 (filter (lambda (f)
                           (and (string=? (path-extension f) "expected")
                                (not (file-exists?
                                      (string-append dir "/" (path-root f) ".vcore")))))
                         (directory-list dir))))
 (list "tests/core/sexp/fail" "tests/core/sexp/pass"))
