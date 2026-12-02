;;; A toy module for the m2-bench self-test (S06.T00). Hand-written in
;;; the shape of `vhc-backend compile --dump-scheme` (Note [Module
;;; forms] in vhc/backend/codegen.sls): an import, then one let-syntax
;;; with %rtd. Not a capture: the idioms (con build, field read, thunk
;;; code, primop calls) are copied from dumps of tests/run/core.
;;; compile.ss reads it with read and compiles it with compile-to-port.
;;;
;;; The loops come in three copies, A, B and C (Note [Loop copies] in
;;; spikes/chez-pin/micro.ss). Change all three.
;;;   emptyA n: counts to n, gives n.
;;;   sumA n:   allocates a Box per step, gives n(n-1)/2.
;;;   check n:  emptyA n + sumA n + the CAF (42).
(import (vhc runtime))
(let-syntax ([%rtd (lambda (x)
                     (syntax-case x ()
                       [(k uid name n)
                        (datum->syntax
                          #'k
                          (list
                            'quote
                            (make-con-rtd
                              (syntax->datum #'uid)
                              (syntax->datum #'name)
                              (syntax->datum #'n))))]))])
  (define m2:Toy.Box%rtd
    (%rtd "m2:Toy.Box%rtd%00000000000000b0" m2:Toy.Box%rtd 1))
  (register-tag-table!
    'm2:Toy.Box
    (list
      (cons
        (%rtd "m2:Toy.Box%rtd%00000000000000b0" m2:Toy.Box%rtd 1)
        0)))
  ;; The empty loops.
  (define m2:Toy.emptyA%go
    (lambda (n%0 i%1)
      (let ([a%2 (prim:==^ i%1 n%0)])
        (case a%2
          [(1) (let ([r%3 i%1]) r%3)]
          [else
           (let ([a%4 (prim:+^ i%1 1)]) (m2:Toy.emptyA%go n%0 a%4))]))))
  (define m2:Toy.emptyA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([x%2 n1%1]) (m2:Toy.emptyA%go x%2 0)))))
  (define m2:Toy.emptyB%go
    (lambda (n%0 i%1)
      (let ([a%2 (prim:==^ i%1 n%0)])
        (case a%2
          [(1) (let ([r%3 i%1]) r%3)]
          [else
           (let ([a%4 (prim:+^ i%1 1)]) (m2:Toy.emptyB%go n%0 a%4))]))))
  (define m2:Toy.emptyB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([x%2 n1%1]) (m2:Toy.emptyB%go x%2 0)))))
  (define m2:Toy.emptyC%go
    (lambda (n%0 i%1)
      (let ([a%2 (prim:==^ i%1 n%0)])
        (case a%2
          [(1) (let ([r%3 i%1]) r%3)]
          [else
           (let ([a%4 (prim:+^ i%1 1)]) (m2:Toy.emptyC%go n%0 a%4))]))))
  (define m2:Toy.emptyC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([x%2 n1%1]) (m2:Toy.emptyC%go x%2 0)))))
  ;; The sum loops: one Box per step, its field read back.
  (define m2:Toy.sumA%go
    (lambda (n%0 i%1 acc%2)
      (let ([a%3 (prim:<^ i%1 n%0)])
        (case a%3
          [(1)
           (let ([b%4 ((record-constructor
                         (%rtd "m2:Toy.Box%rtd%00000000000000b0" m2:Toy.Box%rtd 1))
                        i%1)])
             (let ([v%5 ((record-accessor
                           (%rtd "m2:Toy.Box%rtd%00000000000000b0" m2:Toy.Box%rtd 1)
                           0)
                          b%4)])
               (let ([a%6 (prim:+^ acc%2 v%5)])
                 (let ([a%7 (prim:+^ i%1 1)])
                   (m2:Toy.sumA%go n%0 a%7 a%6)))))]
          [else (let ([r%8 acc%2]) r%8)]))))
  (define m2:Toy.sumA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([x%2 n1%1]) (m2:Toy.sumA%go x%2 0 0)))))
  (define m2:Toy.sumB%go
    (lambda (n%0 i%1 acc%2)
      (let ([a%3 (prim:<^ i%1 n%0)])
        (case a%3
          [(1)
           (let ([b%4 ((record-constructor
                         (%rtd "m2:Toy.Box%rtd%00000000000000b0" m2:Toy.Box%rtd 1))
                        i%1)])
             (let ([v%5 ((record-accessor
                           (%rtd "m2:Toy.Box%rtd%00000000000000b0" m2:Toy.Box%rtd 1)
                           0)
                          b%4)])
               (let ([a%6 (prim:+^ acc%2 v%5)])
                 (let ([a%7 (prim:+^ i%1 1)])
                   (m2:Toy.sumB%go n%0 a%7 a%6)))))]
          [else (let ([r%8 acc%2]) r%8)]))))
  (define m2:Toy.sumB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([x%2 n1%1]) (m2:Toy.sumB%go x%2 0 0)))))
  (define m2:Toy.sumC%go
    (lambda (n%0 i%1 acc%2)
      (let ([a%3 (prim:<^ i%1 n%0)])
        (case a%3
          [(1)
           (let ([b%4 ((record-constructor
                         (%rtd "m2:Toy.Box%rtd%00000000000000b0" m2:Toy.Box%rtd 1))
                        i%1)])
             (let ([v%5 ((record-accessor
                           (%rtd "m2:Toy.Box%rtd%00000000000000b0" m2:Toy.Box%rtd 1)
                           0)
                          b%4)])
               (let ([a%6 (prim:+^ acc%2 v%5)])
                 (let ([a%7 (prim:+^ i%1 1)])
                   (m2:Toy.sumC%go n%0 a%7 a%6)))))]
          [else (let ([r%8 acc%2]) r%8)]))))
  (define m2:Toy.sumC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([x%2 n1%1]) (m2:Toy.sumC%go x%2 0 0)))))
  ;; A CAF: a thunk with no free variable, forced by whnf.
  (define m2:Toy.caf%t0
    (lambda (%t %n)
      (let ([a%0 (prim:*^ 6 7)]) (let ([r%1 a%0]) r%1))))
  (define m2:Toy.caf (make-thunk1 m2:Toy.caf%t0 0))
  (define m2:Toy.check
    (lambda (n%0)
      (let ([e%1 (m2:Toy.emptyA n%0)])
        (let ([s%2 (m2:Toy.sumA n%0)])
          (let ([c%3 (whnf m2:Toy.caf)])
            (let ([a%4 (prim:+^ e%1 s%2)])
              (let ([a%5 (prim:+^ a%4 c%3)]) (let ([r%6 a%5]) r%6)))))))))
