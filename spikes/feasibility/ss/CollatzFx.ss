;; Hand-compiled Collatz.hs at VHC -O1.
;; Assumed: dictionaries resolved, Ord/Num/Integral Int methods inlined
;; (INLINE), `even` specialised (INLINABLE) into a copy that is *not* inlined,
;; demand analysis + W/W (all Int args strict, passed evaluated),
;; top-level bindings are top-level variables (D78), `go` stays local.
(import (vhc rt))
(let ()


(define |main:Main.$seven|                 ; even @Int, n evaluated
  (lambda (n)
    (let ([r (if (fx= 2 0) (|base:GHC.Internal.Real.divZeroError|)
                 (if (fx= 2 -1) 0 (fxremainder n 2)))])
      (if (fx= r 0) 1 0))))

(define |main:Main.$wcollatzLen|
  (lambda (n0)
    (letrec ([go (lambda (m acc)
                   (if (fx= m 1) acc
                       (go (if (eqv? (|main:Main.$seven| m) 0)
                               (fx+ (fx* 3 m) 1)
                               (if (fx= 2 0) (|base:GHC.Internal.Real.divZeroError|)
                                   (fxquotient m 2)))     ; minBound/-1 test folded by cp0
                           (fx+ acc 1))))])
      (go n0 1))))

(define |main:Main.$wloop|
  (lambda (i lim best)
    (if (fx> i lim) best
        (|main:Main.$wloop| (fx+ i 1) lim
                            (let ([x (|main:Main.$wcollatzLen| i)])
                              (if (fx<= best x) x best))))))

(define |main:Main.main|
  (lambda (s) (display (|main:Main.$wloop| 1 5000000 0)) (newline)))

(vhc-start |main:Main.main|)

)
