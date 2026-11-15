;;; raise, error, format, printf and guard.
(library (tests checker pass errors)
  (export fail checked-div describe show-condition condition->string run-phases
          position-after run-code who-text)
  (import (chezscheme) (vhc std))

  ;; Mixed irritants, who from a parameter.
  (define (fail who n s)
    (error who "bad input" n s 'x #\c))

  ;; raise of a compound condition in an arm next to a number.
  (define (checked-div a b)
    (if (= b 0)
        (raise (condition (make-error)
                          (make-message-condition "division by zero")
                          (make-irritants-condition (list a))))
        (/ a b)))

  (define (describe n s)
    (format "~a: ~s (~a)" n s 'sym))

  (define (show-condition c)
    (printf "~a (~a irritants)\n" (condition-message c)
            (length (condition-irritants c))))

  (define (condition->string c)
    (call-with-string-output-port (lambda (p) (display-condition c p))))

  ;; Two clauses, no else, as in tests/sample/driver.sls.
  (define (run-phases thunk)
    (guard (c [(lexical-violation? c)
               (string-append "can't read the text: " (condition->string c))]
              [(message-condition? c)
               (string-append "internal error: " (condition->string c))])
      (thunk)))

  ;; An => clause, a re-raise and an else.
  (define (position-after thunk)
    (guard (c [(lexical-error-position c) => (lambda (n) (+ n 1))]
              [(error? c) (raise c)]
              [else 0])
      (thunk)))

  ;; printf in a clause next to a number.
  (define (run-code thunk)
    (guard (c [(message-condition? c)
               (printf "runtime error: ~a\n" (condition->string c))
               1])
      (printf "value: ~s\n" (thunk))
      0))

  ;; condition-who as a datum.
  (define (who-text c)
    (format "~s" (condition-who c))))
