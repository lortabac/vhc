;;; Test driver for the explorer's Scheme tests: runs every
;;; code-explorer/tests/unit/*.ss. make runs at the repo root, so the dir is
;;; the whole path.
;;; Arguments: files to run instead of all of them.
;;; Exit status is 1 if any check failed or any file crashed.
(import (chezscheme) (code-explorer tests harness))

(define (ends-with? str suffix)
  (let ([n (string-length str)] [m (string-length suffix)])
    (and (>= n m) (string=? (substring str (- n m) n) suffix))))

;; Sorted names of the files in dir that end with ext.
(define (files-in dir ext)
  (map (lambda (f) (string-append dir "/" f))
       (list-sort string<?
                  (filter (lambda (f) (ends-with? f ext))
                          (directory-list dir)))))

;; What a crash prints. A test can raise things that aren't conditions.
(define (crash->string e)
  (call-with-string-output-port
   (lambda (p)
     (if (condition? e) (display-condition e p) (write e p)))))

;; Runs one test file. Returns 1 if it crashed, else 0. A call to exit
;; counts as a crash, so it can't end the whole run.
(define (run-file path)
  (printf "-- ~a\n" path)
  (guard (e [else
             (printf "~a: ERROR ~a\n" path (crash->string e))
             1])
    (parameterize ([exit-handler
                    (lambda args (raise 'exit-called))])
      (load-program path))
    0))

(define run (make-test-run 0 0))
(define args (cdr (command-line)))
(define files (if (null? args) (files-in "code-explorer/tests/unit" ".ss") args))

;; No files is no checks: a green run of nothing would hide a broken glob.
(unless (pair? files)
  (printf "explorer tests: no test files in code-explorer/tests/unit\n")
  (exit 1))

(define crashes
  (parameterize ([current-test-run run])
    ;; fold-left runs the files in order. map doesn't promise it.
    (fold-left (lambda (n f) (+ n (run-file f))) 0 files)))

(printf "passed ~a, failed ~a, crashed ~a\n"
        (test-run-passed run) (test-run-failed run) crashes)
(exit (if (and (= (test-run-failed run) 0) (= crashes 0)) 0 1))
