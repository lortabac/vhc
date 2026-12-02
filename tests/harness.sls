;;; Tiny test harness. Tests call check!, check-equal! and check-error!.
;;; They count into the test run in current-test-run (set by tests/run.ss).
;;; The harness is trusted: the checker never looks at it.
(library (tests harness)
  (export
    ;; Checks
    check! check-equal! check-error!
    ;; Test runs
    make-test-run test-run-passed test-run-failed current-test-run)
  (import (chezscheme))

  ;; Counters of one test run.
  (define-record-type test-run
    (fields (mutable passed) (mutable failed))
    (sealed #t))

  ;; The run that checks count into. #f outside run.ss.
  (define current-test-run (make-parameter #f))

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

  (define (fail-expected! name expected got)
    (fail! name (format "expected ~s got ~s" expected got)))

  ;; Passes only if v is #t. It takes any value on purpose, so that a
  ;; non-boolean shows up in the FAIL line.
  (define (check! name v)
    (if (eq? v #t) (pass! name) (fail-expected! name #t v)))

  ;; Passes if expected and actual are equal?. Records are not equal?,
  ;; so compare their fields.
  (define (check-equal! name expected actual)
    (if (equal? expected actual)
        (pass! name)
        (fail-expected! name expected actual)))

  ;; Passes if the thunk raises anything.
  ;; A raise that crosses a catch# frame leaves it stale (the tool
  ;; rule, docs/runtime.md). check-error! does not reset: it may run
  ;; inside a live catch#, and a reset would drop that frame too. A
  ;; test whose thunk goes through catch# resets itself. tests/run.ss
  ;; resets after each file.
  (define (check-error! name thunk)
    ;; #f if it raised, else a list with the value it returned.
    (let ([result (guard (e [else #f]) (list (thunk)))])
      (if result
          (fail! name (format "expected an error, got ~s" (car result)))
          (pass! name)))))
