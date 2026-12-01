;;; Variant inlined of baseline/S2Calls.ss (made by edit.ss).
;;; goLink: each call of S2Lib's addc is (ADDC X Y), ADDC a copy of its
;;; lambda: cp0 puts the body in the loop (what cross-module inlining
;;; would give).
;;; Rows: s2.link.addc.inlined.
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
  (define main:S2Calls.add2own
    (lambda (a0%0 a1%1)
      (let ([b0%2 (whnf a0%0)])
        (let ([x0%3 b0%2])
          (let ([b1%4 (whnf a1%1)])
            (let ([x1%5 b1%4])
              (let ([a%7 (let ([a%6 (prim:+^ 1 x0%3)])
                           (prim:+^ a%6 x1%5))])
                (let ([r%8 a%7]) r%8))))))))
  (define main:S2Calls.inc%t0
    (lambda (%t %n) main:S2Lib.add1))
  (define main:S2Calls.inc
    (make-thunk1 main:S2Calls.inc%t0 0))
  (define main:S2Calls.plusOne%t0
    (lambda (%t %n)
      (let ([f%1 (lambda (eta%0) (prim:+^ 1 eta%0))]) f%1)))
  (define main:S2Calls.plusOne
    (make-thunk1 main:S2Calls.plusOne%t0 0))
  (define main:S2Calls.goAp1A
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2]) (apply1 h%6 a%7)))])
           (let ([v%5 r%4])
             (let ([a%8 (prim:-^ n%0 1)])
               (main:S2Calls.goAp1A a%8 f%1 v%5))))])))
  (define main:S2Calls.goAp1B
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2]) (apply1 h%6 a%7)))])
           (let ([v%5 r%4])
             (let ([a%8 (prim:-^ n%0 1)])
               (main:S2Calls.goAp1B a%8 f%1 v%5))))])))
  (define main:S2Calls.goAp1C
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2]) (apply1 h%6 a%7)))])
           (let ([v%5 r%4])
             (let ([a%8 (prim:-^ n%0 1)])
               (main:S2Calls.goAp1C a%8 f%1 v%5))))])))
  (define main:S2Calls.loopAp1A
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1A m%2 main:S2Lib.add1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp1B
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1B m%2 main:S2Lib.add1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp1C
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1C m%2 main:S2Lib.add1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goAp1dA
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%5 acc%1]) (main:S2Lib.add1 a%5))])
           (let ([v%4 r%3])
             (let ([a%6 (prim:-^ n%0 1)])
               (main:S2Calls.goAp1dA a%6 v%4))))])))
  (define main:S2Calls.goAp1dB
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%5 acc%1]) (main:S2Lib.add1 a%5))])
           (let ([v%4 r%3])
             (let ([a%6 (prim:-^ n%0 1)])
               (main:S2Calls.goAp1dB a%6 v%4))))])))
  (define main:S2Calls.goAp1dC
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%5 acc%1]) (main:S2Lib.add1 a%5))])
           (let ([v%4 r%3])
             (let ([a%6 (prim:-^ n%0 1)])
               (main:S2Calls.goAp1dC a%6 v%4))))])))
  (define main:S2Calls.loopAp1dA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1dA m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp1dB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1dB m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp1dC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1dC m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goAp1uA
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([g%4 (let ([h%7 (whnf f%1)])
                      (let ([a%8 acc%2]) (apply1 h%7 a%8)))])
           (let ([r%5 (let ([a%9 n%0]) (apply1 g%4 a%9))])
             (let ([v%6 r%5])
               (let ([a%10 (prim:-^ n%0 1)])
                 (main:S2Calls.goAp1uA a%10 f%1 v%6)))))])))
  (define main:S2Calls.goAp1uB
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([g%4 (let ([h%7 (whnf f%1)])
                      (let ([a%8 acc%2]) (apply1 h%7 a%8)))])
           (let ([r%5 (let ([a%9 n%0]) (apply1 g%4 a%9))])
             (let ([v%6 r%5])
               (let ([a%10 (prim:-^ n%0 1)])
                 (main:S2Calls.goAp1uB a%10 f%1 v%6)))))])))
  (define main:S2Calls.goAp1uC
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([g%4 (let ([h%7 (whnf f%1)])
                      (let ([a%8 acc%2]) (apply1 h%7 a%8)))])
           (let ([r%5 (let ([a%9 n%0]) (apply1 g%4 a%9))])
             (let ([v%6 r%5])
               (let ([a%10 (prim:-^ n%0 1)])
                 (main:S2Calls.goAp1uC a%10 f%1 v%6)))))])))
  (define main:S2Calls.loopAp1uA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1uA m%2 main:S2Lib.add2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp1uB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1uB m%2 main:S2Lib.add2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp1uC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1uC m%2 main:S2Lib.add2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goAp1wA
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([g%4 (let ([h%7 (whnf f%1)])
                      (let ([a%8 acc%2]) (apply1 h%7 a%8)))])
           (let ([r%5 (let ([a%9 n%0])
                        (apply-fn g%4 a%9 main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                          main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                          main:S2Lib.i0))])
             (let ([v%6 r%5])
               (let ([a%10 (prim:-^ n%0 1)])
                 (main:S2Calls.goAp1wA a%10 f%1 v%6)))))])))
  (define main:S2Calls.goAp1wB
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([g%4 (let ([h%7 (whnf f%1)])
                      (let ([a%8 acc%2]) (apply1 h%7 a%8)))])
           (let ([r%5 (let ([a%9 n%0])
                        (apply-fn g%4 a%9 main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                          main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                          main:S2Lib.i0))])
             (let ([v%6 r%5])
               (let ([a%10 (prim:-^ n%0 1)])
                 (main:S2Calls.goAp1wB a%10 f%1 v%6)))))])))
  (define main:S2Calls.goAp1wC
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([g%4 (let ([h%7 (whnf f%1)])
                      (let ([a%8 acc%2]) (apply1 h%7 a%8)))])
           (let ([r%5 (let ([a%9 n%0])
                        (apply-fn g%4 a%9 main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                          main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                          main:S2Lib.i0))])
             (let ([v%6 r%5])
               (let ([a%10 (prim:-^ n%0 1)])
                 (main:S2Calls.goAp1wC a%10 f%1 v%6)))))])))
  (define main:S2Calls.loopAp1wA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1wA m%2 main:S2Lib.add9 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp1wB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1wB m%2 main:S2Lib.add9 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp1wC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp1wC m%2 main:S2Lib.add9 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goAp2A
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0]) (apply2 h%6 a%7 a%8))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp2A a%9 f%1 v%5))))])))
  (define main:S2Calls.goAp2B
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0]) (apply2 h%6 a%7 a%8))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp2B a%9 f%1 v%5))))])))
  (define main:S2Calls.goAp2C
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0]) (apply2 h%6 a%7 a%8))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp2C a%9 f%1 v%5))))])))
  (define main:S2Calls.loopAp2A
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp2A m%2 main:S2Lib.add2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp2B
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp2B m%2 main:S2Lib.add2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp2C
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp2C m%2 main:S2Lib.add2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goAp2dA
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%5 acc%1])
                      (let ([a%6 n%0]) (main:S2Lib.add2 a%5 a%6)))])
           (let ([v%4 r%3])
             (let ([a%7 (prim:-^ n%0 1)])
               (main:S2Calls.goAp2dA a%7 v%4))))])))
  (define main:S2Calls.goAp2dB
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%5 acc%1])
                      (let ([a%6 n%0]) (main:S2Lib.add2 a%5 a%6)))])
           (let ([v%4 r%3])
             (let ([a%7 (prim:-^ n%0 1)])
               (main:S2Calls.goAp2dB a%7 v%4))))])))
  (define main:S2Calls.goAp2dC
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%5 acc%1])
                      (let ([a%6 n%0]) (main:S2Lib.add2 a%5 a%6)))])
           (let ([v%4 r%3])
             (let ([a%7 (prim:-^ n%0 1)])
               (main:S2Calls.goAp2dC a%7 v%4))))])))
  (define main:S2Calls.loopAp2dA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp2dA m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp2dB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp2dB m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp2dC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp2dC m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goAp2oA
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0]) (apply2 h%6 a%7 a%8))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp2oA a%9 f%1 v%5))))])))
  (define main:S2Calls.goAp2oB
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0]) (apply2 h%6 a%7 a%8))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp2oB a%9 f%1 v%5))))])))
  (define main:S2Calls.goAp2oC
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0]) (apply2 h%6 a%7 a%8))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp2oC a%9 f%1 v%5))))])))
  (define main:S2Calls.loopAp2oA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp2oA m%2 main:S2Lib.mk1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp2oB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp2oB m%2 main:S2Lib.mk1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp2oC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp2oC m%2 main:S2Lib.mk1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goAp3A
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply3 h%6 a%7 a%8 main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp3A a%9 f%1 v%5))))])))
  (define main:S2Calls.goAp3B
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply3 h%6 a%7 a%8 main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp3B a%9 f%1 v%5))))])))
  (define main:S2Calls.goAp3C
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply3 h%6 a%7 a%8 main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp3C a%9 f%1 v%5))))])))
  (define main:S2Calls.loopAp3A
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp3A m%2 main:S2Lib.add3 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp3B
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp3B m%2 main:S2Lib.add3 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp3C
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp3C m%2 main:S2Lib.add3 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goAp4A
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply4 h%6 a%7 a%8 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp4A a%9 f%1 v%5))))])))
  (define main:S2Calls.goAp4B
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply4 h%6 a%7 a%8 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp4B a%9 f%1 v%5))))])))
  (define main:S2Calls.goAp4C
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply4 h%6 a%7 a%8 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goAp4C a%9 f%1 v%5))))])))
  (define main:S2Calls.loopAp4A
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp4A m%2 main:S2Lib.add4 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp4B
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp4B m%2 main:S2Lib.add4 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAp4C
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAp4C m%2 main:S2Lib.add4 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goApfA
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply-fn h%6 a%7 a%8 main:S2Lib.i0 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goApfA a%9 f%1 v%5))))])))
  (define main:S2Calls.goApfB
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply-fn h%6 a%7 a%8 main:S2Lib.i0 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goApfB a%9 f%1 v%5))))])))
  (define main:S2Calls.goApfC
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply-fn h%6 a%7 a%8 main:S2Lib.i0 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goApfC a%9 f%1 v%5))))])))
  (define main:S2Calls.loopApfA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfA m%2 main:S2Lib.add5 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopApfB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfB m%2 main:S2Lib.add5 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopApfC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfC m%2 main:S2Lib.add5 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goApfdA
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%5 acc%1])
                      (let ([a%6 n%0])
                        (main:S2Lib.add5 a%5 a%6 main:S2Lib.i0
                          main:S2Lib.i0 main:S2Lib.i0)))])
           (let ([v%4 r%3])
             (let ([a%7 (prim:-^ n%0 1)])
               (main:S2Calls.goApfdA a%7 v%4))))])))
  (define main:S2Calls.goApfdB
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%5 acc%1])
                      (let ([a%6 n%0])
                        (main:S2Lib.add5 a%5 a%6 main:S2Lib.i0
                          main:S2Lib.i0 main:S2Lib.i0)))])
           (let ([v%4 r%3])
             (let ([a%7 (prim:-^ n%0 1)])
               (main:S2Calls.goApfdB a%7 v%4))))])))
  (define main:S2Calls.goApfdC
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%5 acc%1])
                      (let ([a%6 n%0])
                        (main:S2Lib.add5 a%5 a%6 main:S2Lib.i0
                          main:S2Lib.i0 main:S2Lib.i0)))])
           (let ([v%4 r%3])
             (let ([a%7 (prim:-^ n%0 1)])
               (main:S2Calls.goApfdC a%7 v%4))))])))
  (define main:S2Calls.loopApfdA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfdA m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopApfdB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfdB m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopApfdC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfdC m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goApfoA
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply-fn h%6 a%7 a%8 main:S2Lib.i0 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goApfoA a%9 f%1 v%5))))])))
  (define main:S2Calls.goApfoB
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply-fn h%6 a%7 a%8 main:S2Lib.i0 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goApfoB a%9 f%1 v%5))))])))
  (define main:S2Calls.goApfoC
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([r%4 (let ([h%6 (whnf f%1)])
                      (let ([a%7 acc%2])
                        (let ([a%8 n%0])
                          (apply-fn h%6 a%7 a%8 main:S2Lib.i0 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([v%5 r%4])
             (let ([a%9 (prim:-^ n%0 1)])
               (main:S2Calls.goApfoC a%9 f%1 v%5))))])))
  (define main:S2Calls.loopApfoA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfoA m%2 main:S2Lib.mk3 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopApfoB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfoB m%2 main:S2Lib.mk3 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopApfoC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfoC m%2 main:S2Lib.mk3 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goApfuA
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([g%4 (let ([h%7 (whnf f%1)])
                      (let ([a%8 acc%2])
                        (let ([a%9 n%0])
                          (apply-fn h%7 a%8 a%9 main:S2Lib.i0 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([r%5 (apply3
                        g%4
                        main:S2Lib.i0
                        main:S2Lib.i0
                        main:S2Lib.i0)])
             (let ([v%6 r%5])
               (let ([a%10 (prim:-^ n%0 1)])
                 (main:S2Calls.goApfuA a%10 f%1 v%6)))))])))
  (define main:S2Calls.goApfuB
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([g%4 (let ([h%7 (whnf f%1)])
                      (let ([a%8 acc%2])
                        (let ([a%9 n%0])
                          (apply-fn h%7 a%8 a%9 main:S2Lib.i0 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([r%5 (apply3
                        g%4
                        main:S2Lib.i0
                        main:S2Lib.i0
                        main:S2Lib.i0)])
             (let ([v%6 r%5])
               (let ([a%10 (prim:-^ n%0 1)])
                 (main:S2Calls.goApfuB a%10 f%1 v%6)))))])))
  (define main:S2Calls.goApfuC
    (lambda (n%0 f%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([g%4 (let ([h%7 (whnf f%1)])
                      (let ([a%8 acc%2])
                        (let ([a%9 n%0])
                          (apply-fn h%7 a%8 a%9 main:S2Lib.i0 main:S2Lib.i0
                            main:S2Lib.i0))))])
           (let ([r%5 (apply3
                        g%4
                        main:S2Lib.i0
                        main:S2Lib.i0
                        main:S2Lib.i0)])
             (let ([v%6 r%5])
               (let ([a%10 (prim:-^ n%0 1)])
                 (main:S2Calls.goApfuC a%10 f%1 v%6)))))])))
  (define main:S2Calls.loopApfuA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfuA m%2 main:S2Lib.add8 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopApfuB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfuB m%2 main:S2Lib.add8 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopApfuC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goApfuC m%2 main:S2Lib.add8 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goLinkA
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%7 acc%1])
                      (let ([a%8 n%0])
                        ((lambda (a%0 b%1)
                           (let ([a1%2 (whnf a%0)])
                             (let ([x%3 a1%2])
                               (let ([b1%4 (whnf b%1)])
                                 (let ([y%5 b1%4])
                                   (let ([r%6 (prim:remInt^ y%5 6)])
                                     (case r%6
                                       [(1)
                                        (let ([a%9 (prim:+^ x%3 3)])
                                          (let ([r%10 a%9]) r%10))]
                                       [(2)
                                        (let ([a%11 (prim:+^ x%3 5)])
                                          (let ([r%12 a%11]) r%12))]
                                       [(3)
                                        (let ([a%13 (prim:+^ x%3 7)])
                                          (let ([r%14 a%13]) r%14))]
                                       [(4)
                                        (let ([a%15 (prim:+^ x%3 9)])
                                          (let ([r%16 a%15]) r%16))]
                                       [(5)
                                        (let ([a%17 (prim:+^ x%3 11)])
                                          (let ([r%18 a%17]) r%18))]
                                       [else
                                        (let ([a%7 (prim:+^ x%3 1)])
                                          (let ([r%8 a%7]) r%8))])))))))
                          a%7
                          a%8)))])
           (let ([v%4 r%3])
             (let ([r%5 (let ([a%9 v%4])
                          (let ([a%10 n%0])
                            ((lambda (a%0 b%1)
                               (let ([a1%2 (whnf a%0)])
                                 (let ([x%3 a1%2])
                                   (let ([b1%4 (whnf b%1)])
                                     (let ([y%5 b1%4])
                                       (let ([r%6 (prim:remInt^ y%5 6)])
                                         (case r%6
                                           [(1)
                                            (let ([a%9 (prim:+^ x%3 3)])
                                              (let ([r%10 a%9]) r%10))]
                                           [(2)
                                            (let ([a%11 (prim:+^ x%3 5)])
                                              (let ([r%12 a%11]) r%12))]
                                           [(3)
                                            (let ([a%13 (prim:+^ x%3 7)])
                                              (let ([r%14 a%13]) r%14))]
                                           [(4)
                                            (let ([a%15 (prim:+^ x%3 9)])
                                              (let ([r%16 a%15]) r%16))]
                                           [(5)
                                            (let ([a%17 (prim:+^ x%3 11)])
                                              (let ([r%18 a%17]) r%18))]
                                           [else
                                            (let ([a%7 (prim:+^ x%3 1)])
                                              (let ([r%8 a%7])
                                                r%8))])))))))
                              a%9
                              a%10)))])
               (let ([v%6 r%5])
                 (let ([a%11 (prim:-^ n%0 1)])
                   (main:S2Calls.goLinkA a%11 v%6))))))])))
  (define main:S2Calls.goLinkB
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%7 acc%1])
                      (let ([a%8 n%0])
                        ((lambda (a%0 b%1)
                           (let ([a1%2 (whnf a%0)])
                             (let ([x%3 a1%2])
                               (let ([b1%4 (whnf b%1)])
                                 (let ([y%5 b1%4])
                                   (let ([r%6 (prim:remInt^ y%5 6)])
                                     (case r%6
                                       [(1)
                                        (let ([a%9 (prim:+^ x%3 3)])
                                          (let ([r%10 a%9]) r%10))]
                                       [(2)
                                        (let ([a%11 (prim:+^ x%3 5)])
                                          (let ([r%12 a%11]) r%12))]
                                       [(3)
                                        (let ([a%13 (prim:+^ x%3 7)])
                                          (let ([r%14 a%13]) r%14))]
                                       [(4)
                                        (let ([a%15 (prim:+^ x%3 9)])
                                          (let ([r%16 a%15]) r%16))]
                                       [(5)
                                        (let ([a%17 (prim:+^ x%3 11)])
                                          (let ([r%18 a%17]) r%18))]
                                       [else
                                        (let ([a%7 (prim:+^ x%3 1)])
                                          (let ([r%8 a%7]) r%8))])))))))
                          a%7
                          a%8)))])
           (let ([v%4 r%3])
             (let ([r%5 (let ([a%9 v%4])
                          (let ([a%10 n%0])
                            ((lambda (a%0 b%1)
                               (let ([a1%2 (whnf a%0)])
                                 (let ([x%3 a1%2])
                                   (let ([b1%4 (whnf b%1)])
                                     (let ([y%5 b1%4])
                                       (let ([r%6 (prim:remInt^ y%5 6)])
                                         (case r%6
                                           [(1)
                                            (let ([a%9 (prim:+^ x%3 3)])
                                              (let ([r%10 a%9]) r%10))]
                                           [(2)
                                            (let ([a%11 (prim:+^ x%3 5)])
                                              (let ([r%12 a%11]) r%12))]
                                           [(3)
                                            (let ([a%13 (prim:+^ x%3 7)])
                                              (let ([r%14 a%13]) r%14))]
                                           [(4)
                                            (let ([a%15 (prim:+^ x%3 9)])
                                              (let ([r%16 a%15]) r%16))]
                                           [(5)
                                            (let ([a%17 (prim:+^ x%3 11)])
                                              (let ([r%18 a%17]) r%18))]
                                           [else
                                            (let ([a%7 (prim:+^ x%3 1)])
                                              (let ([r%8 a%7])
                                                r%8))])))))))
                              a%9
                              a%10)))])
               (let ([v%6 r%5])
                 (let ([a%11 (prim:-^ n%0 1)])
                   (main:S2Calls.goLinkB a%11 v%6))))))])))
  (define main:S2Calls.goLinkC
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([a%7 acc%1])
                      (let ([a%8 n%0])
                        ((lambda (a%0 b%1)
                           (let ([a1%2 (whnf a%0)])
                             (let ([x%3 a1%2])
                               (let ([b1%4 (whnf b%1)])
                                 (let ([y%5 b1%4])
                                   (let ([r%6 (prim:remInt^ y%5 6)])
                                     (case r%6
                                       [(1)
                                        (let ([a%9 (prim:+^ x%3 3)])
                                          (let ([r%10 a%9]) r%10))]
                                       [(2)
                                        (let ([a%11 (prim:+^ x%3 5)])
                                          (let ([r%12 a%11]) r%12))]
                                       [(3)
                                        (let ([a%13 (prim:+^ x%3 7)])
                                          (let ([r%14 a%13]) r%14))]
                                       [(4)
                                        (let ([a%15 (prim:+^ x%3 9)])
                                          (let ([r%16 a%15]) r%16))]
                                       [(5)
                                        (let ([a%17 (prim:+^ x%3 11)])
                                          (let ([r%18 a%17]) r%18))]
                                       [else
                                        (let ([a%7 (prim:+^ x%3 1)])
                                          (let ([r%8 a%7]) r%8))])))))))
                          a%7
                          a%8)))])
           (let ([v%4 r%3])
             (let ([r%5 (let ([a%9 v%4])
                          (let ([a%10 n%0])
                            ((lambda (a%0 b%1)
                               (let ([a1%2 (whnf a%0)])
                                 (let ([x%3 a1%2])
                                   (let ([b1%4 (whnf b%1)])
                                     (let ([y%5 b1%4])
                                       (let ([r%6 (prim:remInt^ y%5 6)])
                                         (case r%6
                                           [(1)
                                            (let ([a%9 (prim:+^ x%3 3)])
                                              (let ([r%10 a%9]) r%10))]
                                           [(2)
                                            (let ([a%11 (prim:+^ x%3 5)])
                                              (let ([r%12 a%11]) r%12))]
                                           [(3)
                                            (let ([a%13 (prim:+^ x%3 7)])
                                              (let ([r%14 a%13]) r%14))]
                                           [(4)
                                            (let ([a%15 (prim:+^ x%3 9)])
                                              (let ([r%16 a%15]) r%16))]
                                           [(5)
                                            (let ([a%17 (prim:+^ x%3 11)])
                                              (let ([r%18 a%17]) r%18))]
                                           [else
                                            (let ([a%7 (prim:+^ x%3 1)])
                                              (let ([r%8 a%7])
                                                r%8))])))))))
                              a%9
                              a%10)))])
               (let ([v%6 r%5])
                 (let ([a%11 (prim:-^ n%0 1)])
                   (main:S2Calls.goLinkC a%11 v%6))))))])))
  (define main:S2Calls.loopLinkA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goLinkA m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopLinkB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goLinkB m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopLinkC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goLinkC m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goPapIA%t0
    (lambda (%t n%0)
      (let ([a%6 n%0])
        (let ([p%7 (lambda (%v1) (main:S2Lib.add2 a%6 %v1))])
          p%7))))
  (define main:S2Calls.goPapIA
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([h%3 (make-thunk1 main:S2Calls.goPapIA%t0 n%0)])
           (let ([r%4 (let ([a%8 acc%1]) (main:S2Lib.twice h%3 a%8))])
             (let ([v%5 r%4])
               (let ([a%9 (prim:-^ n%0 1)])
                 (main:S2Calls.goPapIA a%9 v%5)))))])))
  (define main:S2Calls.goPapIB%t0
    (lambda (%t n%0)
      (let ([a%6 n%0])
        (let ([p%7 (lambda (%v1) (main:S2Lib.add2 a%6 %v1))])
          p%7))))
  (define main:S2Calls.goPapIB
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([h%3 (make-thunk1 main:S2Calls.goPapIB%t0 n%0)])
           (let ([r%4 (let ([a%8 acc%1]) (main:S2Lib.twice h%3 a%8))])
             (let ([v%5 r%4])
               (let ([a%9 (prim:-^ n%0 1)])
                 (main:S2Calls.goPapIB a%9 v%5)))))])))
  (define main:S2Calls.goPapIC%t0
    (lambda (%t n%0)
      (let ([a%6 n%0])
        (let ([p%7 (lambda (%v1) (main:S2Lib.add2 a%6 %v1))])
          p%7))))
  (define main:S2Calls.goPapIC
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([h%3 (make-thunk1 main:S2Calls.goPapIC%t0 n%0)])
           (let ([r%4 (let ([a%8 acc%1]) (main:S2Lib.twice h%3 a%8))])
             (let ([v%5 r%4])
               (let ([a%9 (prim:-^ n%0 1)])
                 (main:S2Calls.goPapIC a%9 v%5)))))])))
  (define main:S2Calls.loopPapIA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goPapIA m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopPapIB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goPapIB m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopPapIC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goPapIC m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goPapOA
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([a%6 n%0])
           (let ([h%3 (lambda (%v1) (main:S2Calls.add2own a%6 %v1))])
             (let ([r%4 (let ([a%7 acc%1]) (main:S2Lib.twice h%3 a%7))])
               (let ([v%5 r%4])
                 (let ([a%8 (prim:-^ n%0 1)])
                   (main:S2Calls.goPapOA a%8 v%5))))))])))
  (define main:S2Calls.goPapOB
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([a%6 n%0])
           (let ([h%3 (lambda (%v1) (main:S2Calls.add2own a%6 %v1))])
             (let ([r%4 (let ([a%7 acc%1]) (main:S2Lib.twice h%3 a%7))])
               (let ([v%5 r%4])
                 (let ([a%8 (prim:-^ n%0 1)])
                   (main:S2Calls.goPapOB a%8 v%5))))))])))
  (define main:S2Calls.goPapOC
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([a%6 n%0])
           (let ([h%3 (lambda (%v1) (main:S2Calls.add2own a%6 %v1))])
             (let ([r%4 (let ([a%7 acc%1]) (main:S2Lib.twice h%3 a%7))])
               (let ([v%5 r%4])
                 (let ([a%8 (prim:-^ n%0 1)])
                   (main:S2Calls.goPapOC a%8 v%5))))))])))
  (define main:S2Calls.loopPapOA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goPapOA m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopPapOB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goPapOB m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopPapOC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goPapOC m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goPapMA%t0
    (lambda (%t n%0)
      (let ([a%5 n%0])
        (let ([p%6 (lambda (%v1) (main:S2Lib.add2 a%5 %v1))])
          p%6))))
  (define main:S2Calls.goPapMA%t1
    (lambda (%t h%3) (main:S2Lib.mapI h%3 main:S2Lib.xs3)))
  (define main:S2Calls.goPapMA
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([h%3 (make-thunk1 main:S2Calls.goPapMA%t0 n%0)])
           (let ([r%4 (let ([a%7 (make-thunk1
                                   main:S2Calls.goPapMA%t1
                                   h%3)])
                        (main:S2Lib.sumAcc a%7 0))])
             (let ([a%8 (prim:-^ n%0 1)])
               (let ([a%9 (prim:+^ acc%1 r%4)])
                 (main:S2Calls.goPapMA a%8 a%9)))))])))
  (define main:S2Calls.goPapMB%t0
    (lambda (%t n%0)
      (let ([a%5 n%0])
        (let ([p%6 (lambda (%v1) (main:S2Lib.add2 a%5 %v1))])
          p%6))))
  (define main:S2Calls.goPapMB%t1
    (lambda (%t h%3) (main:S2Lib.mapI h%3 main:S2Lib.xs3)))
  (define main:S2Calls.goPapMB
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([h%3 (make-thunk1 main:S2Calls.goPapMB%t0 n%0)])
           (let ([r%4 (let ([a%7 (make-thunk1
                                   main:S2Calls.goPapMB%t1
                                   h%3)])
                        (main:S2Lib.sumAcc a%7 0))])
             (let ([a%8 (prim:-^ n%0 1)])
               (let ([a%9 (prim:+^ acc%1 r%4)])
                 (main:S2Calls.goPapMB a%8 a%9)))))])))
  (define main:S2Calls.goPapMC%t0
    (lambda (%t n%0)
      (let ([a%5 n%0])
        (let ([p%6 (lambda (%v1) (main:S2Lib.add2 a%5 %v1))])
          p%6))))
  (define main:S2Calls.goPapMC%t1
    (lambda (%t h%3) (main:S2Lib.mapI h%3 main:S2Lib.xs3)))
  (define main:S2Calls.goPapMC
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([h%3 (make-thunk1 main:S2Calls.goPapMC%t0 n%0)])
           (let ([r%4 (let ([a%7 (make-thunk1
                                   main:S2Calls.goPapMC%t1
                                   h%3)])
                        (main:S2Lib.sumAcc a%7 0))])
             (let ([a%8 (prim:-^ n%0 1)])
               (let ([a%9 (prim:+^ acc%1 r%4)])
                 (main:S2Calls.goPapMC a%8 a%9)))))])))
  (define main:S2Calls.loopPapMA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goPapMA m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopPapMB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goPapMB m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopPapMC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goPapMC m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goAliasA
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([h%5 (whnf main:S2Calls.inc)])
                      (let ([a%6 acc%1]) (apply1 h%5 a%6)))])
           (let ([v%4 r%3])
             (let ([a%7 (prim:-^ n%0 1)])
               (main:S2Calls.goAliasA a%7 v%4))))])))
  (define main:S2Calls.goAliasB
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([h%5 (whnf main:S2Calls.inc)])
                      (let ([a%6 acc%1]) (apply1 h%5 a%6)))])
           (let ([v%4 r%3])
             (let ([a%7 (prim:-^ n%0 1)])
               (main:S2Calls.goAliasB a%7 v%4))))])))
  (define main:S2Calls.goAliasC
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([h%5 (whnf main:S2Calls.inc)])
                      (let ([a%6 acc%1]) (apply1 h%5 a%6)))])
           (let ([v%4 r%3])
             (let ([a%7 (prim:-^ n%0 1)])
               (main:S2Calls.goAliasC a%7 v%4))))])))
  (define main:S2Calls.loopAliasA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAliasA m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAliasB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAliasB m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAliasC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAliasC m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.goAliasPA
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([h%4 (whnf main:S2Calls.plusOne)])
                      (apply1 h%4 acc%1))])
           (let ([a%5 (prim:-^ n%0 1)])
             (main:S2Calls.goAliasPA a%5 r%3)))])))
  (define main:S2Calls.goAliasPB
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([h%4 (whnf main:S2Calls.plusOne)])
                      (apply1 h%4 acc%1))])
           (let ([a%5 (prim:-^ n%0 1)])
             (main:S2Calls.goAliasPB a%5 r%3)))])))
  (define main:S2Calls.goAliasPC
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([r%3 (let ([h%4 (whnf main:S2Calls.plusOne)])
                      (apply1 h%4 acc%1))])
           (let ([a%5 (prim:-^ n%0 1)])
             (main:S2Calls.goAliasPC a%5 r%3)))])))
  (define main:S2Calls.loopAliasPA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAliasPA m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAliasPB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAliasPB m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.loopAliasPC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Calls.goAliasPC m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Calls.check
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r0%3 (main:S2Calls.goAp1A m%2 main:S2Lib.add1 0)])
            (let ([r1%4 (main:S2Calls.goAp1dA m%2 0)])
              (let ([r2%5 (main:S2Calls.goAp1uA m%2 main:S2Lib.add2 0)])
                (let ([r3%6 (main:S2Calls.goAp1wA m%2 main:S2Lib.add9 0)])
                  (let ([r4%7 (main:S2Calls.goAp2A m%2 main:S2Lib.add2 0)])
                    (let ([r5%8 (main:S2Calls.goAp2dA m%2 0)])
                      (let ([r6%9 (main:S2Calls.goAp2oA
                                    m%2
                                    main:S2Lib.mk1
                                    0)])
                        (let ([r7%10 (main:S2Calls.goAp3A
                                       m%2
                                       main:S2Lib.add3
                                       0)])
                          (let ([r8%11 (main:S2Calls.goAp4A
                                         m%2
                                         main:S2Lib.add4
                                         0)])
                            (let ([r9%12 (main:S2Calls.goApfA
                                           m%2
                                           main:S2Lib.add5
                                           0)])
                              (let ([r10%13 (main:S2Calls.goApfdA m%2 0)])
                                (let ([r11%14 (main:S2Calls.goApfoA
                                                m%2
                                                main:S2Lib.mk3
                                                0)])
                                  (let ([r12%15 (main:S2Calls.goApfuA
                                                  m%2
                                                  main:S2Lib.add8
                                                  0)])
                                    (let ([r13%16 (main:S2Calls.goLinkA
                                                    m%2
                                                    0)])
                                      (let ([r14%17 (main:S2Calls.goPapIA
                                                      m%2
                                                      0)])
                                        (let ([r15%18 (main:S2Calls.goPapOA
                                                        m%2
                                                        0)])
                                          (let ([r16%19 (main:S2Calls.goPapMA
                                                          m%2
                                                          0)])
                                            (let ([r17%20 (main:S2Calls.goAliasA
                                                            m%2
                                                            0)])
                                              (let ([r18%21 (main:S2Calls.goAliasPA
                                                              m%2
                                                              0)])
                                                (let ([a%39 (let ([a%38 (let ([a%37 (let ([a%36 (let ([a%35 (let ([a%34 (let ([a%33 (let ([a%32 (let ([a%31 (let ([a%30 (let ([a%29 (let ([a%28 (let ([a%27 (let ([a%26 (let ([a%25 (let ([a%24 (let ([a%23 (let ([a%22 (prim:+^
                                                                                                                                                                                                                                                                          r0%3
                                                                                                                                                                                                                                                                          r1%4)])
                                                                                                                                                                                                                                                              (prim:+^
                                                                                                                                                                                                                                                                a%22
                                                                                                                                                                                                                                                                r2%5))])
                                                                                                                                                                                                                                                  (prim:+^
                                                                                                                                                                                                                                                    a%23
                                                                                                                                                                                                                                                    r3%6))])
                                                                                                                                                                                                                                      (prim:+^
                                                                                                                                                                                                                                        a%24
                                                                                                                                                                                                                                        r4%7))])
                                                                                                                                                                                                                          (prim:+^
                                                                                                                                                                                                                            a%25
                                                                                                                                                                                                                            r5%8))])
                                                                                                                                                                                                              (prim:+^
                                                                                                                                                                                                                a%26
                                                                                                                                                                                                                r6%9))])
                                                                                                                                                                                                  (prim:+^
                                                                                                                                                                                                    a%27
                                                                                                                                                                                                    r7%10))])
                                                                                                                                                                                      (prim:+^
                                                                                                                                                                                        a%28
                                                                                                                                                                                        r8%11))])
                                                                                                                                                                          (prim:+^
                                                                                                                                                                            a%29
                                                                                                                                                                            r9%12))])
                                                                                                                                                              (prim:+^
                                                                                                                                                                a%30
                                                                                                                                                                r10%13))])
                                                                                                                                                  (prim:+^
                                                                                                                                                    a%31
                                                                                                                                                    r11%14))])
                                                                                                                                      (prim:+^
                                                                                                                                        a%32
                                                                                                                                        r12%15))])
                                                                                                                          (prim:+^
                                                                                                                            a%33
                                                                                                                            r13%16))])
                                                                                                              (prim:+^
                                                                                                                a%34
                                                                                                                r14%17))])
                                                                                                  (prim:+^
                                                                                                    a%35
                                                                                                    r15%18))])
                                                                                      (prim:+^
                                                                                        a%36
                                                                                        r16%19))])
                                                                          (prim:+^
                                                                            a%37
                                                                            r17%20))])
                                                              (prim:+^
                                                                a%38
                                                                r18%21))])
                                                  (let ([r%40 a%39])
                                                    r%40))))))))))))))))))))))))))
