;;; Tests for (tests harness). Each case runs in an inner test run, with
;;; its output captured, so inner failures don't count in the real run.
(import (chezscheme) (tests harness))

;; Runs thunk in a fresh run. Returns (list output passed failed). The
;; list is mixed (string and numbers) on purpose: tests compare it whole.
(define (inner thunk)
  (let* ([run (make-test-run 0 0)]
         [out (parameterize ([current-test-run run])
                (with-output-to-string thunk))])
    (list out (test-run-passed run) (test-run-failed run))))

(check-equal! "check! #t passes" (list "t: ok\n" 1 0)
              (inner (lambda () (check! "t" #t))))
(check-equal! "check! #f fails" (list "t: FAIL expected #t got #f\n" 0 1)
              (inner (lambda () (check! "t" #f))))
(check-equal! "check! non-boolean fails"
              (list "t: FAIL expected #t got 5\n" 0 1)
              (inner (lambda () (check! "t" 5))))
(check-equal! "check-equal! passes" (list "x: ok\n" 1 0)
              (inner (lambda () (check-equal! "x" '(1 2) (list 1 2)))))
(check-equal! "check-equal! fails" (list "x: FAIL expected 1 got 2\n" 0 1)
              (inner (lambda () (check-equal! "x" 1 2))))
(check-equal! "strings are written with quotes"
              (list "x: FAIL expected \"a\" got \"b\"\n" 0 1)
              (inner (lambda () (check-equal! "x" "a" "b"))))
(check-equal! "check-error! passes on error" (list "e: ok\n" 1 0)
              (inner (lambda () (check-error! "e" (lambda () (error 'f "boom"))))))
;; Raising a non-condition is on purpose: check-error! accepts anything.
(check-equal! "check-error! passes on raise" (list "e: ok\n" 1 0)
              (inner (lambda () (check-error! "e" (lambda () (raise 'x))))))
(check-equal! "check-error! fails on a value"
              (list "e: FAIL expected an error, got 1\n" 0 1)
              (inner (lambda () (check-error! "e" (lambda () 1)))))
(check-error! "check! without a run is an error"
              (lambda ()
                (parameterize ([current-test-run #f])
                  (check! "t" #t))))
