;; Stand-ins for the few `base` functions the programs call, compiled as a
;; separate object and reached through top-level variables (§9.1, D78).
(import (vhc rt))

;; GHC.Internal.List.lenAcc (length = lenAcc xs 0), worker: n evaluated
(define |base:GHC.Internal.List.$wlenAcc|
  (lambda (xs n)
    (let ([xs (force xs)])
      (if (null? xs) n
          (|base:GHC.Internal.List.$wlenAcc| (cdr xs) (int+ n 1))))))

;; GHC.Internal.Enum.eftInt x0 y: go x = I# x : (if x ==# y then [] else go (x +# 1#))
(define |base:GHC.Internal.Enum.eftInt|
  (let* ([tail-code
          ;; fv1 = x, s2 = y, s3 = go
          (lambda (t x)
            (let ([y (thunk3-s2 t)] [go (thunk3-s3 t)])
              (thunk3-s2-set! t #f) (thunk3-s3-set! t #f)
              (if (= x y) '() (go (int+ x 1)))))])
    (lambda (x0 y)
      (if (> x0 y) '()
          (letrec ([go (lambda (x) (cons x (make-thunk3 tail-code x y go)))])
            (go x0))))))

;; GHC.Internal.List.(!!) on a non-negative index, worker form
(define |base:GHC.Internal.List.$w!!|
  (lambda (xs n)
    (let ([xs (force xs)])
      (if (null? xs) (error 'vhc "index too large")
          (if (= n 0) (force (car xs))
              (|base:GHC.Internal.List.$w!!| (cdr xs) (int- n 1)))))))

(define |base:GHC.Internal.Real.divZeroError|
  (lambda () (error 'vhc "divide by zero")))
