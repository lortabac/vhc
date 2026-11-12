;; Hand-compiled Sieve.hs at VHC -O1.
;; The comprehension is build/foldr; with no consumer, build and foldr are
;; inlined (phases 1, 0): a local `go` loop per prime, the predicate beta-reduced.
;; `go (y:ys) = let r = go ys in case y `mod` p /= 0 of False -> r; True -> y : r`
;; FLOAT-IN selects whether `let r` is floated into the branches (not a listed
;; simplifier-lite transformation, so the default is the pessimistic #f).
(import (vhc rt))
(let ()


(define-syntax define-sieve
  (syntax-rules ()
    [(_ name float-in?)
     (define name
       (let* ([go-code                   ; go ys: fv1=ys s2=go
               (lambda (t ys)
                 (let ([go (thunk2-s2 t)])
                   (thunk2-s2-set! t #f)
                   (go ys)))]
              [sieve-tail-code           ; sieve (go xs): fv1=p s2=xs s3=sieve
               (lambda (t p)
                 (let ([xs (thunk3-s2 t)] [sieve (thunk3-s3 t)])
                   (thunk3-s2-set! t #f) (thunk3-s3-set! t #f)
                   (letrec ([go (lambda (l)
                                  (let ([l (force l)])
                                    (if (null? l) '()
                                        (let* ([y (car l)] [ys (cdr l)]
                                               [r (if float-in? #f (make-thunk2 go-code ys go))]
                                               [yv (force-field car set-car! l)]
                                               [pv (force p)]
                                               [m (if (= pv 0) (|base:GHC.Internal.Real.divZeroError|)
                                                      (if (= pv -1) 0 (int-mod yv pv)))])
                                          (if (= m 0)
                                              (if float-in? (go ys) (force r))
                                              (cons yv (if float-in? (make-thunk2 go-code ys go) r)))))))])
                     (sieve (go xs)))))]
              [primes-code
               (lambda (t _)
                 (letrec ([sieve (lambda (l)   ; l evaluated
                                   (let ([p (car l)] [xs (cdr l)])
                                     (cons p (make-thunk3 sieve-tail-code p xs sieve))))])
                   (sieve (|base:GHC.Internal.Enum.eftInt| 2 #x7FFFFFFFFFFFFFFF))))])
         (make-thunk1 primes-code 0)))]))

(define-sieve |main:Main.primes| #t)

(define |main:Main.main|
  (lambda (s)
    (display (|base:GHC.Internal.List.$w!!| |main:Main.primes| 12000))
    (newline)))

(vhc-start |main:Main.main|)

)
