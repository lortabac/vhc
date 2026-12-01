;;; The explorer's test harness. Typed, unlike VHC's (tests harness): the
;;; checker looks at this library.
;;; Tests call check! and check-equal!. They count into the test run in
;;; current-test-run (set by code-explorer/tests/run.ss).
(library (code-explorer tests harness)
  (export
    ;; Checks
    check! check-equal!
    ;; Test runs
    make-test-run test-run-passed test-run-failed current-test-run)
  (import (chezscheme)
          (vhc std))

  ;; Counters of one test run.
  (define-record-type test-run
    (fields (mutable passed) (mutable failed))
    (sealed #t))

  ;; The run that checks count into. none outside run.ss.
  (define current-test-run (make-parameter none))

  (define (the-run)
    (or (current-test-run)
        (error 'check! "no test run: set current-test-run")))

  (define (pass! name)
    (let ([run (the-run)])
      (test-run-passed-set! run (+ (test-run-passed run) 1))
      (printf "~a: ok\n" name)))

  (define (fail! name message)
    (let ([run (the-run)])
      (test-run-failed-set! run (+ (test-run-failed run) 1))
      (printf "~a: FAIL ~a\n" name message)))

  ;; Passes only if v is #t. v is a bool: (eq? v #t) says so, and a test
  ;; that hands it anything else is a bug in the test.
  (define (check! name v)
    (if (eq? v #t)
        (pass! name)
        (fail! name (format "expected #t got ~s" v))))

  ;; Passes if expected and actual are equal?. Records are not equal?,
  ;; so compare their fields.
  (define (check-equal! name expected actual)
    (if (equal? expected actual)
        (pass! name)
        (fail! name (format "expected ~s got ~s" expected actual)))))
