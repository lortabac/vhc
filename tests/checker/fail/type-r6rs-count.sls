;;; The rnrs flush-output-port is r6rs:flush-output-port: it takes one
;;; argument, the Chez one takes none or one.
(library (tests checker fail type-r6rs-count)
  (export f)
  (import (rnrs))

  (define (f)
    (flush-output-port)))
