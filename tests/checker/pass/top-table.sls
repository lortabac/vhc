;;; Top-level tables and parameters, solved by their uses.
(library (tests checker pass top-table)
  (export seen? see! log-port)
  (import (chezscheme))

  (define seen (make-eq-hashtable))

  (define (seen? x)
    (hashtable-ref seen x #f))

  (define (see! x)
    (hashtable-set! seen x #t))

  (define log-port (make-parameter (current-output-port)))

  (define (log! s)
    (put-string (log-port) s))

  (define (use)
    (see! 'a)
    (log! "x")))
