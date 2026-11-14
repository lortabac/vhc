;;; A Chez parameter called: current-output-port gives a port.
(library (tests checker fail type-chez-parameter)
  (export f)
  (import (chezscheme))

  (define (f)
    (string-length (current-output-port))))
