;;; Conditionals, tests, set!, assert and parameters. Tests are bool
;;; here: tests on opt values are in ../pending/narrowing.sls.
(library (tests checker pass control)
  (export
    ;; if, cond and case
    sign classify grade char-kind count-kind first-or
    ;; when, unless, and, or
    warn! in-range? any-zero?
    ;; set! and assert
    next-id! sum-list half
    ;; parameters
    current-indent show with-indent to-string arg-count)
  (import (chezscheme) (vhc std))

  ;; Nested if, arms of one type.
  (define (sign n)
    (if (< n 0) -1 (if (> n 0) 1 0)))

  ;; cond with else.
  (define (classify n)
    (cond
      [(< n 0) 'negative]
      [(= n 0) 'zero]
      [else 'positive]))

  ;; case on symbols, chars and numbers.
  (define (grade s)
    (case s
      [(a b) "good"]
      [(c) "ok"]
      [else "bad"]))

  (define (char-kind c)
    (case c
      [(#\space #\tab) 'blank]
      [else 'other]))

  (define (count-kind xs)
    (case (length xs)
      [(0) 'none]
      [(1 2) 'few]
      [else 'many]))

  ;; [e => f]: e is an opt, f gets what is in it.
  (define (first-or x al)
    (cond
      [(assv x al) => snd]
      [else 0]))

  ;; when and unless give void; an if in a body with void arms.
  (define (warn! n)
    (when (> n 100)
      (display "big\n"))
    (if (> n 0) (newline) (void))
    (unless (> n 0)
      (display "not positive\n")))

  ;; and and or are bool.
  (define (in-range? n lo hi)
    (and (<= lo n) (<= n hi)))

  (define (any-zero? a b)
    (or (zero? a) (zero? b)))

  ;; set! of a top-level name and of a local. A mutable top-level is
  ;; against STYLE (no mutable global state): here only to cover it.
  (define last-id 0)

  (define (next-id!)
    (set! last-id (+ last-id 1))
    last-id)

  (define (sum-list xs)
    (let ([total 0])
      (for-each (lambda (x) (set! total (+ total x))) xs)
      total))

  ;; assert.
  (define (half n)
    (assert (even? n))
    (/ n 2))

  ;; An own parameter: called, and parameterized.
  (define current-indent (make-parameter 0))

  (define (show s)
    (string-append (number->string (current-indent)) s))

  (define (with-indent n s)
    (parameterize ([current-indent n])
      (show s)))

  ;; Chez's parameters.
  (define (to-string c)
    (call-with-string-output-port
      (lambda (p)
        (parameterize ([current-output-port p])
          (put-char (current-output-port) c)))))

  (define (arg-count)
    (length (command-line))))
