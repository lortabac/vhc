;;; (vhc runtime exception) is a trusted library: its names come from
;;; its header, their types from checker/prims/vhc-runtime-exception.scm.
(library (tests checker pass runtime-exception)
  (export loop-condition loop-payload raise-loop loop-or-zero)
  (import (chezscheme) (vhc runtime exception))

  ;; A <<loop>> condition, not raised.
  (define (loop-condition)
    (make-haskell-exception 'NonTermination))

  ;; The payload of c, a Haskell exception. any: opaque.
  (define (loop-payload c)
    (assert (haskell-exception? c))
    (haskell-exception-payload c))

  ;; Raises <<loop>>. The raise never returns: its result fits any
  ;; type, here string.
  (define (raise-loop)
    (string-length (raise-haskell-exception 'NonTermination "<<loop>>")))

  ;; 0, from the handler. The guard is here to type the predicate in
  ;; a guard clause, as the runner will use it.
  (define (loop-or-zero)
    (guard (c [(haskell-exception? c) 0])
      (raise-loop))))
