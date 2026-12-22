;;; Test driver. Runs every tests/unit/*.ss, then counts the fixtures.
;;; Arguments: files to run instead of all of tests/unit.
;;; Exit status is 1 if any check failed or any file crashed.
(import (chezscheme) (tests harness)
        (only (vhc runtime control) reset-haskell-state!)
        (only (vhc runtime sched) scheduler-quantum set-scheduler-quantum!)
        (only (vhc runtime gc) reset-gc-for-tests!)
        (only (vhc runtime rts) reset-exit-for-tests!))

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
;; counts as a crash, so it can't end the whole run. After each file,
;; the Haskell state is reset (the tool rule, docs/runtime.md): a
;; crash can leave a catch# frame, and the next file's first raise
;; would resume it. The scheduler's quantum goes back to the default
;; too: a crash can leave a test's -C0. So do gc's pending C work,
;; the deadlock hooks and the exit's state: a crash can leave them
;; set too.
(define (run-file path)
  (printf "-- ~a\n" path)
  (let ([r (guard (e [else
                      (printf "~a: ERROR ~a\n" path (crash->string e))
                      1])
             (parameterize ([exit-handler
                             (lambda args (raise 'exit-called))])
               (load-program path))
             0)])
    (reset-haskell-state!)
    (reset-gc-for-tests!)
    (reset-exit-for-tests!)
    (set-scheduler-quantum! default-quantum)
    r))

;; The quantum when the run starts: the default, 20 ms.
(define default-quantum (scheduler-quantum))

(define (fixture-count)
  (+ (length (files-in "tests/checker/pass" ".sls"))
     (length (files-in "tests/checker/fail" ".sls"))))

(define run (make-test-run 0 0))
(define args (cdr (command-line)))

(define crashes
  (parameterize ([current-test-run run])
    ;; fold-left runs the files in order. map doesn't promise it.
    (fold-left (lambda (n f) (+ n (run-file f)))
               0
               (if (null? args) (files-in "tests/unit" ".ss") args))))

(printf "fixtures: ~a found\n" (fixture-count))
(printf "passed ~a, failed ~a, crashed ~a\n"
        (test-run-passed run) (test-run-failed run) crashes)
(exit (if (and (= (test-run-failed run) 0) (= crashes 0)) 0 1))
