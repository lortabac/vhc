;;; A top-level name is tested, but never refined.
(library (tests checker fail type-refine-top)
  (export entry f)
  (import (chezscheme) (vhc std))

  (define entry (assq 'a (list (pair 'a 1))))

  (define (f)
    (if entry (snd entry) 0)))
