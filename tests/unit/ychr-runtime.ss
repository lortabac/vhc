;;; The YCHR runtime loads from our object roots and works.
(import (chezscheme) (tests harness) (ychr runtime))

(let ([t (make-term 'f (vector 1 2))])
  (check-equal! "term-arity" 2 (term-arity t))
  (check-equal! "term-arg is 0-based" 1 (term-arg t 0)))
