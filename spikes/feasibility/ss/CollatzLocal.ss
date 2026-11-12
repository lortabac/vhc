;; Hand-compiled Collatz.hs at VHC -O1.
;; Assumed: dictionaries resolved, Ord/Num/Integral Int methods inlined
;; (INLINE), `even` specialised (INLINABLE) into a copy that is *not* inlined,
;; demand analysis + W/W (all Int args strict, passed evaluated),
;; top-level bindings are top-level variables (D78), `go` stays local.
(import (vhc rt))
(let ()


(define |main:Main.$seven|                 ; even @Int, n evaluated
  (lambda (n)
    (let ([r (if (= 2 0) (|base:GHC.Internal.Real.divZeroError|)
                 (if (= 2 -1) 0 (int-rem n 2)))])
      (if (= r 0) 1 0))))

(define |main:Main.$wcollatzLen|
  (lambda (n0)
    (letrec ([go (lambda (m acc)
                   (if (= m 1) acc
                       (go (if (eqv? (|main:Main.$seven| m) 0)
                               (int+ (int* 3 m) 1)
                               (if (= 2 0) (|base:GHC.Internal.Real.divZeroError|)
                                   (int-quot m 2)))     ; minBound/-1 test folded by cp0
                           (int+ acc 1))))])
      (go n0 1))))

(define |main:Main.$wloop|
  (lambda (i lim best)
    (if (> i lim) best
        (|main:Main.$wloop| (int+ i 1) lim
                            (let ([x (|main:Main.$wcollatzLen| i)])
                              (if (<= best x) x best))))))

(define |main:Main.main|
  (lambda (s) (display (|main:Main.$wloop| 1 5000000 0)) (newline)))

(vhc-start |main:Main.main|)

)
