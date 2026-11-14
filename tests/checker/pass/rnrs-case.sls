;;; case from (rnrs) is r6rs:case, and still the case form.
(library (tests checker pass rnrs-case)
  (export classify)
  (import (rnrs))

  (define (classify n)
    (case n
      [(0) 'zero]
      [(1 2 3) 'small]
      [else 'big])))
