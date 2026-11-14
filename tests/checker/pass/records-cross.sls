;;; Uses the record names of another library, and its private record
;;; through the exported functions.
(library (tests checker pass records-cross)
  (export f)
  (import (chezscheme) (tests checker pass records))

  (define (f)
    (let ([s (new-session)])
      (bump! s)
      (+ (session-counter s) 1)
      (add-bound! s 'a)
      (use! (find-bound s 'a))
      (string-length (symbol->string (car (bound-names s))))
      (session? s)
      (pt? 1)
      (pt? "a")
      (+ (point-x (make-pt 1 2)) 1))))
