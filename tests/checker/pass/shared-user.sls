;;; Uses shared.sls: takes its values apart with let-values, calls its
;;; case-lambda and rest function and uses them as values, uses its
;;; record, and guards a call.
(library (tests checker pass shared-user)
  (export run)
  (import (chezscheme) (tests checker pass shared))

  (define (push-two)
    (let ([s (new-stack)])
      (push! s 'a 1)
      (push! s 'b 2)
      s))

  (define (run)
    (let-values ([(neg pos) (split-sign (list 1 -2 3))])
      (+ (length neg) (length pos)
         (area 2) (area 2 3)
         (sum-all) (sum-all 1 2) (apply sum-all 1 (list 2))
         (length (map area (list 1 2))) (fold-left sum-all 0 (list 1 2))
         (stack-size (push-two))
         (length (stack-items (push-two)))
         (string-length (top-name (push-two)))
         (safe-div 1 0)
         (string-length (guard (c [(error? c) "none"])
                          (check-name "")))))))
