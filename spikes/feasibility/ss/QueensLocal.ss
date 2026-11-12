;; Hand-compiled Queens.hs at VHC -O1.
;; Demand: safe strict in the list only; place strict in q only; extend strict.
;; Cheap eagerness: d+1 and q+1 computed eagerly (operand known evaluated).
(import (vhc rt))
(let ()


(define |main:Main.safe|
  (lambda (q d xs)
    (let ([xs (force xs)])
      (if (null? xs) 1
          (let* ([q (force q)]
                 [c (force-field car set-car! xs)])
            (if (= q c) 0
                (let* ([x (int- q c)]
                       [a (if (>= x 0) x (int- 0 x))]
                       [d (force d)])
                  (if (= a d) 0
                      (|main:Main.safe| q (int+ d 1) (cdr xs))))))))))

(define |main:Main.$wqueens|
  (let* ([place-tail-code                ; place q1 qs rest: fv1=q1 s2=qs s3=rest s4=place
          (lambda (t q1)
            (let ([qs (thunk4-s2 t)] [rest (thunk4-s3 t)] [place (thunk4-s4 t)])
              (thunk4-s2-set! t #f) (thunk4-s3-set! t #f) (thunk4-s4-set! t #f)
              (place q1 qs rest)))]
         [extend-code                    ; extend qss: fv1=qss s2=extend
          (lambda (t qss)
            (let ([extend (thunk2-s2 t)])
              (thunk2-s2-set! t #f)
              (extend qss)))])
    (lambda (n)
      (letrec* ([place (lambda (q qs rest)
                         (if (> q n) (force rest)
                             (if (eqv? (|main:Main.safe| q 1 qs) 0)
                                 (place (int+ q 1) qs rest)
                                 (cons (cons q qs)
                                       (make-thunk4 place-tail-code (int+ q 1) qs rest place)))))]
                [extend (lambda (l)
                          (let ([l (force l)])
                            (if (null? l) '()
                                (place 1 (car l) (make-thunk2 extend-code (cdr l) extend)))))]
                [go (lambda (k)
                      (if (= k 0) '(())
                          (extend (go (int- k 1)))))])
        (go n)))))

(define |main:Main.main|
  (lambda (s)
    (display (|base:GHC.Internal.List.$wlenAcc| (|main:Main.$wqueens| 13) 0))
    (newline)))

(vhc-start |main:Main.main|)

)
