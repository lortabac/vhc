;;; Variant unsafe of baseline/S2Force.ss (made by edit.ss).
;;; Thunk code reads and clears its slots with record-accessor and
;;; record-mutator on the quoted thunk rtd (%trtd), not the runtime's
;;; thunkK-sJ: at level 3 they are a bare record-ref/record-set!.
;;; Rows: s2.slot.*.unsafe.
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
                              (syntax->datum #'n))))]))]
             [%trtd (lambda (x)
                      (syntax-case x ()
                        [(k n)
                         (datum->syntax
                           #'k
                           (list
                             'quote
                             (record-rtd
                               (case (syntax->datum #'n)
                                 [(2) (make-thunk2 #f 0 0)]
                                 [(3) (make-thunk3 #f 0 0 0)]
                                 [(4) (make-thunk4 #f 0 0 0 0)]
                                 [(5) (make-thunk5 #f 0 0 0 0 0)]
                                 [(6) (make-thunk6 #f 0 0 0 0 0 0)]
                                 [(7) (make-thunk7 #f 0 0 0 0 0 0 0)]
                                 [(8) (make-thunk8 #f 0 0 0 0 0 0 0 0)]
                                 [else
                                  (syntax-error
                                    x
                                    "no thunk with that many slots")]))))]))])
  (define main:S2Force.goValueA
    (lambda (n%0 x%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([x1%4 (whnf x%1)])
           (let ([v%5 x1%4])
             (let ([a%6 (prim:-^ n%0 1)])
               (let ([a%7 (prim:+^ acc%2 v%5)])
                 (main:S2Force.goValueA a%6 x%1 a%7)))))])))
  (define main:S2Force.goValueB
    (lambda (n%0 x%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([x1%4 (whnf x%1)])
           (let ([v%5 x1%4])
             (let ([a%6 (prim:-^ n%0 1)])
               (let ([a%7 (prim:+^ acc%2 v%5)])
                 (main:S2Force.goValueB a%6 x%1 a%7)))))])))
  (define main:S2Force.goValueC
    (lambda (n%0 x%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([x1%4 (whnf x%1)])
           (let ([v%5 x1%4])
             (let ([a%6 (prim:-^ n%0 1)])
               (let ([a%7 (prim:+^ acc%2 v%5)])
                 (main:S2Force.goValueC a%6 x%1 a%7)))))])))
  (define main:S2Force.loopValueA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goValueA m%2 main:S2Lib.i1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopValueB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goValueB m%2 main:S2Lib.i1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopValueC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goValueC m%2 main:S2Lib.i1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.goEvaldA
    (lambda (n%0 x%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([x1%4 (whnf x%1)])
           (let ([v%5 x1%4])
             (let ([a%6 (prim:-^ n%0 1)])
               (let ([a%7 (prim:+^ acc%2 v%5)])
                 (main:S2Force.goEvaldA a%6 x%1 a%7)))))])))
  (define main:S2Force.goEvaldB
    (lambda (n%0 x%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([x1%4 (whnf x%1)])
           (let ([v%5 x1%4])
             (let ([a%6 (prim:-^ n%0 1)])
               (let ([a%7 (prim:+^ acc%2 v%5)])
                 (main:S2Force.goEvaldB a%6 x%1 a%7)))))])))
  (define main:S2Force.goEvaldC
    (lambda (n%0 x%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([x1%4 (whnf x%1)])
           (let ([v%5 x1%4])
             (let ([a%6 (prim:-^ n%0 1)])
               (let ([a%7 (prim:+^ acc%2 v%5)])
                 (main:S2Force.goEvaldC a%6 x%1 a%7)))))])))
  (define main:S2Force.loopEvaldA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goEvaldA m%2 main:S2Lib.evOne 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopEvaldB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goEvaldB m%2 main:S2Lib.evOne 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopEvaldC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goEvaldC m%2 main:S2Lib.evOne 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.goCheapA%t0
    (lambda (%t acc%1)
      (let ([a%6 acc%1]) (main:S2Lib.add1 a%6))))
  (define main:S2Force.goCheapA
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([t%3 (make-thunk1 main:S2Force.goCheapA%t0 acc%1)])
           (let ([t1%4 (whnf t%3)])
             (let ([v%5 t1%4])
               (let ([a%7 (prim:-^ n%0 1)])
                 (main:S2Force.goCheapA a%7 v%5)))))])))
  (define main:S2Force.goCheapB%t0
    (lambda (%t acc%1)
      (let ([a%6 acc%1]) (main:S2Lib.add1 a%6))))
  (define main:S2Force.goCheapB
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([t%3 (make-thunk1 main:S2Force.goCheapB%t0 acc%1)])
           (let ([t1%4 (whnf t%3)])
             (let ([v%5 t1%4])
               (let ([a%7 (prim:-^ n%0 1)])
                 (main:S2Force.goCheapB a%7 v%5)))))])))
  (define main:S2Force.goCheapC%t0
    (lambda (%t acc%1)
      (let ([a%6 acc%1]) (main:S2Lib.add1 a%6))))
  (define main:S2Force.goCheapC
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([t%3 (make-thunk1 main:S2Force.goCheapC%t0 acc%1)])
           (let ([t1%4 (whnf t%3)])
             (let ([v%5 t1%4])
               (let ([a%7 (prim:-^ n%0 1)])
                 (main:S2Force.goCheapC a%7 v%5)))))])))
  (define main:S2Force.loopCheapA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goCheapA m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopCheapB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goCheapB m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopCheapC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goCheapC m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.goFieldwbA
    (lambda (n%0 b%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([b1%4 (whnf b%1)])
           (let ([f%5 ((record-accessor
                         (%rtd
                           "main:S2Lib.Box%rtd%9ea205136fdec850"
                           main:S2Lib.Box%rtd
                           1)
                         0)
                        b1%4)])
             (let ([f1%6 (if (thunk? f%5)
                             (let ([%w (force-thunk f%5)])
                               ((record-mutator
                                  (%rtd
                                    "main:S2Lib.Box%rtd%9ea205136fdec850"
                                    main:S2Lib.Box%rtd
                                    1)
                                  0)
                                 b1%4
                                 %w)
                               %w)
                             f%5)])
               (let ([v%7 f1%6])
                 (let ([a%8 (prim:-^ n%0 1)])
                   (let ([a%9 (prim:+^ acc%2 v%7)])
                     (main:S2Force.goFieldwbA a%8 b%1 a%9)))))))])))
  (define main:S2Force.goFieldwbB
    (lambda (n%0 b%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([b1%4 (whnf b%1)])
           (let ([f%5 ((record-accessor
                         (%rtd
                           "main:S2Lib.Box%rtd%9ea205136fdec850"
                           main:S2Lib.Box%rtd
                           1)
                         0)
                        b1%4)])
             (let ([f1%6 (if (thunk? f%5)
                             (let ([%w (force-thunk f%5)])
                               ((record-mutator
                                  (%rtd
                                    "main:S2Lib.Box%rtd%9ea205136fdec850"
                                    main:S2Lib.Box%rtd
                                    1)
                                  0)
                                 b1%4
                                 %w)
                               %w)
                             f%5)])
               (let ([v%7 f1%6])
                 (let ([a%8 (prim:-^ n%0 1)])
                   (let ([a%9 (prim:+^ acc%2 v%7)])
                     (main:S2Force.goFieldwbB a%8 b%1 a%9)))))))])))
  (define main:S2Force.goFieldwbC
    (lambda (n%0 b%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([b1%4 (whnf b%1)])
           (let ([f%5 ((record-accessor
                         (%rtd
                           "main:S2Lib.Box%rtd%9ea205136fdec850"
                           main:S2Lib.Box%rtd
                           1)
                         0)
                        b1%4)])
             (let ([f1%6 (if (thunk? f%5)
                             (let ([%w (force-thunk f%5)])
                               ((record-mutator
                                  (%rtd
                                    "main:S2Lib.Box%rtd%9ea205136fdec850"
                                    main:S2Lib.Box%rtd
                                    1)
                                  0)
                                 b1%4
                                 %w)
                               %w)
                             f%5)])
               (let ([v%7 f1%6])
                 (let ([a%8 (prim:-^ n%0 1)])
                   (let ([a%9 (prim:+^ acc%2 v%7)])
                     (main:S2Force.goFieldwbC a%8 b%1 a%9)))))))])))
  (define main:S2Force.loopFieldwbA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goFieldwbA m%2 main:S2Lib.box1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopFieldwbB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goFieldwbB m%2 main:S2Lib.box1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopFieldwbC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goFieldwbC m%2 main:S2Lib.box1 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.goFieldwbTA
    (lambda (n%0 t%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([b%4 ((record-constructor
                       (%rtd
                         "main:S2Lib.Box%rtd%9ea205136fdec850"
                         main:S2Lib.Box%rtd
                         1))
                      t%1)])
           (let ([f%6 ((record-accessor
                         (%rtd
                           "main:S2Lib.Box%rtd%9ea205136fdec850"
                           main:S2Lib.Box%rtd
                           1)
                         0)
                        b%4)])
             (let ([f1%7 (if (thunk? f%6)
                             (let ([%w (force-thunk f%6)])
                               ((record-mutator
                                  (%rtd
                                    "main:S2Lib.Box%rtd%9ea205136fdec850"
                                    main:S2Lib.Box%rtd
                                    1)
                                  0)
                                 b%4
                                 %w)
                               %w)
                             f%6)])
               (let ([v%8 f1%7])
                 (let ([a%9 (prim:-^ n%0 1)])
                   (let ([a%10 (prim:+^ acc%2 v%8)])
                     (main:S2Force.goFieldwbTA a%9 t%1 a%10)))))))])))
  (define main:S2Force.goFieldwbTB
    (lambda (n%0 t%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([b%4 ((record-constructor
                       (%rtd
                         "main:S2Lib.Box%rtd%9ea205136fdec850"
                         main:S2Lib.Box%rtd
                         1))
                      t%1)])
           (let ([f%6 ((record-accessor
                         (%rtd
                           "main:S2Lib.Box%rtd%9ea205136fdec850"
                           main:S2Lib.Box%rtd
                           1)
                         0)
                        b%4)])
             (let ([f1%7 (if (thunk? f%6)
                             (let ([%w (force-thunk f%6)])
                               ((record-mutator
                                  (%rtd
                                    "main:S2Lib.Box%rtd%9ea205136fdec850"
                                    main:S2Lib.Box%rtd
                                    1)
                                  0)
                                 b%4
                                 %w)
                               %w)
                             f%6)])
               (let ([v%8 f1%7])
                 (let ([a%9 (prim:-^ n%0 1)])
                   (let ([a%10 (prim:+^ acc%2 v%8)])
                     (main:S2Force.goFieldwbTB a%9 t%1 a%10)))))))])))
  (define main:S2Force.goFieldwbTC
    (lambda (n%0 t%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([b%4 ((record-constructor
                       (%rtd
                         "main:S2Lib.Box%rtd%9ea205136fdec850"
                         main:S2Lib.Box%rtd
                         1))
                      t%1)])
           (let ([f%6 ((record-accessor
                         (%rtd
                           "main:S2Lib.Box%rtd%9ea205136fdec850"
                           main:S2Lib.Box%rtd
                           1)
                         0)
                        b%4)])
             (let ([f1%7 (if (thunk? f%6)
                             (let ([%w (force-thunk f%6)])
                               ((record-mutator
                                  (%rtd
                                    "main:S2Lib.Box%rtd%9ea205136fdec850"
                                    main:S2Lib.Box%rtd
                                    1)
                                  0)
                                 b%4
                                 %w)
                               %w)
                             f%6)])
               (let ([v%8 f1%7])
                 (let ([a%9 (prim:-^ n%0 1)])
                   (let ([a%10 (prim:+^ acc%2 v%8)])
                     (main:S2Force.goFieldwbTC a%9 t%1 a%10)))))))])))
  (define main:S2Force.loopFieldwbTA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goFieldwbTA
                       m%2
                       main:S2Lib.evOne
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopFieldwbTB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goFieldwbTB
                       m%2
                       main:S2Lib.evOne
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopFieldwbTC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goFieldwbTC
                       m%2
                       main:S2Lib.evOne
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.goSlot1A%t0
    (lambda (%t x%1) (main:S2Lib.add1 x%1)))
  (define main:S2Force.goSlot1A
    (lambda (n%0 x%1)
      (case n%0
        [(0) (let ([x1%6 (whnf x%1)]) (let ([r%7 x1%6]) r%7))]
        [else
         (let ([t%3 (make-thunk1 main:S2Force.goSlot1A%t0 x%1)])
           (let ([t1%4 (whnf t%3)])
             (let ([v%5 t1%4])
               (let ([a%8 (prim:-^ n%0 1)])
                 (let ([a%9 v%5]) (main:S2Force.goSlot1A a%8 a%9))))))])))
  (define main:S2Force.goSlot1B%t0
    (lambda (%t x%1) (main:S2Lib.add1 x%1)))
  (define main:S2Force.goSlot1B
    (lambda (n%0 x%1)
      (case n%0
        [(0) (let ([x1%6 (whnf x%1)]) (let ([r%7 x1%6]) r%7))]
        [else
         (let ([t%3 (make-thunk1 main:S2Force.goSlot1B%t0 x%1)])
           (let ([t1%4 (whnf t%3)])
             (let ([v%5 t1%4])
               (let ([a%8 (prim:-^ n%0 1)])
                 (let ([a%9 v%5]) (main:S2Force.goSlot1B a%8 a%9))))))])))
  (define main:S2Force.goSlot1C%t0
    (lambda (%t x%1) (main:S2Lib.add1 x%1)))
  (define main:S2Force.goSlot1C
    (lambda (n%0 x%1)
      (case n%0
        [(0) (let ([x1%6 (whnf x%1)]) (let ([r%7 x1%6]) r%7))]
        [else
         (let ([t%3 (make-thunk1 main:S2Force.goSlot1C%t0 x%1)])
           (let ([t1%4 (whnf t%3)])
             (let ([v%5 t1%4])
               (let ([a%8 (prim:-^ n%0 1)])
                 (let ([a%9 v%5]) (main:S2Force.goSlot1C a%8 a%9))))))])))
  (define main:S2Force.loopSlot1A
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goSlot1A m%2 main:S2Lib.i0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopSlot1B
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goSlot1B m%2 main:S2Lib.i0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopSlot1C
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goSlot1C m%2 main:S2Lib.i0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.goSlot3A%t0
    (lambda (%t x%1)
      (let ([a0%2 ((record-accessor (%trtd 3) 0) %t)]
            [a1%3 ((record-accessor (%trtd 3) 1) %t)])
        ((record-mutator (%trtd 3) 0) %t 0)
        ((record-mutator (%trtd 3) 1) %t 0)
        (main:S2Lib.add3 x%1 a0%2 a1%3))))
  (define main:S2Force.goSlot3A
    (lambda (n%0 x%1 a0%2 a1%3)
      (case n%0
        [(0) (let ([x1%8 (whnf x%1)]) (let ([r%9 x1%8]) r%9))]
        [else
         (let ([t%5 (make-thunk3
                      main:S2Force.goSlot3A%t0
                      x%1
                      a0%2
                      a1%3)])
           (let ([t1%6 (whnf t%5)])
             (let ([v%7 t1%6])
               (let ([a%10 (prim:-^ n%0 1)])
                 (let ([a%11 v%7])
                   (main:S2Force.goSlot3A a%10 a%11 a0%2 a1%3))))))])))
  (define main:S2Force.goSlot3B%t0
    (lambda (%t x%1)
      (let ([a0%2 ((record-accessor (%trtd 3) 0) %t)]
            [a1%3 ((record-accessor (%trtd 3) 1) %t)])
        ((record-mutator (%trtd 3) 0) %t 0)
        ((record-mutator (%trtd 3) 1) %t 0)
        (main:S2Lib.add3 x%1 a0%2 a1%3))))
  (define main:S2Force.goSlot3B
    (lambda (n%0 x%1 a0%2 a1%3)
      (case n%0
        [(0) (let ([x1%8 (whnf x%1)]) (let ([r%9 x1%8]) r%9))]
        [else
         (let ([t%5 (make-thunk3
                      main:S2Force.goSlot3B%t0
                      x%1
                      a0%2
                      a1%3)])
           (let ([t1%6 (whnf t%5)])
             (let ([v%7 t1%6])
               (let ([a%10 (prim:-^ n%0 1)])
                 (let ([a%11 v%7])
                   (main:S2Force.goSlot3B a%10 a%11 a0%2 a1%3))))))])))
  (define main:S2Force.goSlot3C%t0
    (lambda (%t x%1)
      (let ([a0%2 ((record-accessor (%trtd 3) 0) %t)]
            [a1%3 ((record-accessor (%trtd 3) 1) %t)])
        ((record-mutator (%trtd 3) 0) %t 0)
        ((record-mutator (%trtd 3) 1) %t 0)
        (main:S2Lib.add3 x%1 a0%2 a1%3))))
  (define main:S2Force.goSlot3C
    (lambda (n%0 x%1 a0%2 a1%3)
      (case n%0
        [(0) (let ([x1%8 (whnf x%1)]) (let ([r%9 x1%8]) r%9))]
        [else
         (let ([t%5 (make-thunk3
                      main:S2Force.goSlot3C%t0
                      x%1
                      a0%2
                      a1%3)])
           (let ([t1%6 (whnf t%5)])
             (let ([v%7 t1%6])
               (let ([a%10 (prim:-^ n%0 1)])
                 (let ([a%11 v%7])
                   (main:S2Force.goSlot3C a%10 a%11 a0%2 a1%3))))))])))
  (define main:S2Force.loopSlot3A
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goSlot3A
                       m%2
                       main:S2Lib.i0
                       main:S2Lib.i0
                       main:S2Lib.i0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopSlot3B
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goSlot3B
                       m%2
                       main:S2Lib.i0
                       main:S2Lib.i0
                       main:S2Lib.i0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopSlot3C
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goSlot3C
                       m%2
                       main:S2Lib.i0
                       main:S2Lib.i0
                       main:S2Lib.i0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.goSlot8A%t0
    (lambda (%t x%1)
      (let ([a0%2 ((record-accessor (%trtd 8) 0) %t)]
            [a1%3 ((record-accessor (%trtd 8) 1) %t)]
            [a2%4 ((record-accessor (%trtd 8) 2) %t)]
            [a3%5 ((record-accessor (%trtd 8) 3) %t)]
            [a4%6 ((record-accessor (%trtd 8) 4) %t)]
            [a5%7 ((record-accessor (%trtd 8) 5) %t)]
            [a6%8 ((record-accessor (%trtd 8) 6) %t)])
        ((record-mutator (%trtd 8) 0) %t 0)
        ((record-mutator (%trtd 8) 1) %t 0)
        ((record-mutator (%trtd 8) 2) %t 0)
        ((record-mutator (%trtd 8) 3) %t 0)
        ((record-mutator (%trtd 8) 4) %t 0)
        ((record-mutator (%trtd 8) 5) %t 0)
        ((record-mutator (%trtd 8) 6) %t 0)
        (main:S2Lib.add8 x%1 a0%2 a1%3 a2%4 a3%5 a4%6 a5%7 a6%8))))
  (define main:S2Force.goSlot8A
    (lambda (n%0 x%1 a0%2 a1%3 a2%4 a3%5 a4%6 a5%7 a6%8)
      (case n%0
        [(0) (let ([x1%13 (whnf x%1)]) (let ([r%14 x1%13]) r%14))]
        [else
         (let ([t%10 (make-thunk8 main:S2Force.goSlot8A%t0 x%1 a0%2
                       a1%3 a2%4 a3%5 a4%6 a5%7 a6%8)])
           (let ([t1%11 (whnf t%10)])
             (let ([v%12 t1%11])
               (let ([a%15 (prim:-^ n%0 1)])
                 (let ([a%16 v%12])
                   (main:S2Force.goSlot8A a%15 a%16 a0%2 a1%3 a2%4 a3%5
                     a4%6 a5%7 a6%8))))))])))
  (define main:S2Force.goSlot8B%t0
    (lambda (%t x%1)
      (let ([a0%2 ((record-accessor (%trtd 8) 0) %t)]
            [a1%3 ((record-accessor (%trtd 8) 1) %t)]
            [a2%4 ((record-accessor (%trtd 8) 2) %t)]
            [a3%5 ((record-accessor (%trtd 8) 3) %t)]
            [a4%6 ((record-accessor (%trtd 8) 4) %t)]
            [a5%7 ((record-accessor (%trtd 8) 5) %t)]
            [a6%8 ((record-accessor (%trtd 8) 6) %t)])
        ((record-mutator (%trtd 8) 0) %t 0)
        ((record-mutator (%trtd 8) 1) %t 0)
        ((record-mutator (%trtd 8) 2) %t 0)
        ((record-mutator (%trtd 8) 3) %t 0)
        ((record-mutator (%trtd 8) 4) %t 0)
        ((record-mutator (%trtd 8) 5) %t 0)
        ((record-mutator (%trtd 8) 6) %t 0)
        (main:S2Lib.add8 x%1 a0%2 a1%3 a2%4 a3%5 a4%6 a5%7 a6%8))))
  (define main:S2Force.goSlot8B
    (lambda (n%0 x%1 a0%2 a1%3 a2%4 a3%5 a4%6 a5%7 a6%8)
      (case n%0
        [(0) (let ([x1%13 (whnf x%1)]) (let ([r%14 x1%13]) r%14))]
        [else
         (let ([t%10 (make-thunk8 main:S2Force.goSlot8B%t0 x%1 a0%2
                       a1%3 a2%4 a3%5 a4%6 a5%7 a6%8)])
           (let ([t1%11 (whnf t%10)])
             (let ([v%12 t1%11])
               (let ([a%15 (prim:-^ n%0 1)])
                 (let ([a%16 v%12])
                   (main:S2Force.goSlot8B a%15 a%16 a0%2 a1%3 a2%4 a3%5
                     a4%6 a5%7 a6%8))))))])))
  (define main:S2Force.goSlot8C%t0
    (lambda (%t x%1)
      (let ([a0%2 ((record-accessor (%trtd 8) 0) %t)]
            [a1%3 ((record-accessor (%trtd 8) 1) %t)]
            [a2%4 ((record-accessor (%trtd 8) 2) %t)]
            [a3%5 ((record-accessor (%trtd 8) 3) %t)]
            [a4%6 ((record-accessor (%trtd 8) 4) %t)]
            [a5%7 ((record-accessor (%trtd 8) 5) %t)]
            [a6%8 ((record-accessor (%trtd 8) 6) %t)])
        ((record-mutator (%trtd 8) 0) %t 0)
        ((record-mutator (%trtd 8) 1) %t 0)
        ((record-mutator (%trtd 8) 2) %t 0)
        ((record-mutator (%trtd 8) 3) %t 0)
        ((record-mutator (%trtd 8) 4) %t 0)
        ((record-mutator (%trtd 8) 5) %t 0)
        ((record-mutator (%trtd 8) 6) %t 0)
        (main:S2Lib.add8 x%1 a0%2 a1%3 a2%4 a3%5 a4%6 a5%7 a6%8))))
  (define main:S2Force.goSlot8C
    (lambda (n%0 x%1 a0%2 a1%3 a2%4 a3%5 a4%6 a5%7 a6%8)
      (case n%0
        [(0) (let ([x1%13 (whnf x%1)]) (let ([r%14 x1%13]) r%14))]
        [else
         (let ([t%10 (make-thunk8 main:S2Force.goSlot8C%t0 x%1 a0%2
                       a1%3 a2%4 a3%5 a4%6 a5%7 a6%8)])
           (let ([t1%11 (whnf t%10)])
             (let ([v%12 t1%11])
               (let ([a%15 (prim:-^ n%0 1)])
                 (let ([a%16 v%12])
                   (main:S2Force.goSlot8C a%15 a%16 a0%2 a1%3 a2%4 a3%5
                     a4%6 a5%7 a6%8))))))])))
  (define main:S2Force.loopSlot8A
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goSlot8A m%2 main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                       main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                       main:S2Lib.i0 main:S2Lib.i0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopSlot8B
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goSlot8B m%2 main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                       main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                       main:S2Lib.i0 main:S2Lib.i0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.loopSlot8C
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Force.goSlot8C m%2 main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                       main:S2Lib.i0 main:S2Lib.i0 main:S2Lib.i0
                       main:S2Lib.i0 main:S2Lib.i0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Force.check
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r0%3 (main:S2Force.goValueA m%2 main:S2Lib.i1 0)])
            (let ([r1%4 (main:S2Force.goEvaldA m%2 main:S2Lib.evOne 0)])
              (let ([r2%5 (main:S2Force.goCheapA m%2 0)])
                (let ([r3%6 (main:S2Force.goFieldwbA
                              m%2
                              main:S2Lib.box1
                              0)])
                  (let ([r4%7 (main:S2Force.goFieldwbTA
                                m%2
                                main:S2Lib.evOne
                                0)])
                    (let ([r5%8 (main:S2Force.goSlot1A m%2 main:S2Lib.i0)])
                      (let ([r6%9 (main:S2Force.goSlot3A
                                    m%2
                                    main:S2Lib.i0
                                    main:S2Lib.i0
                                    main:S2Lib.i0)])
                        (let ([r7%10 (main:S2Force.goSlot8A m%2 main:S2Lib.i0 main:S2Lib.i0
                                       main:S2Lib.i0 main:S2Lib.i0
                                       main:S2Lib.i0 main:S2Lib.i0
                                       main:S2Lib.i0 main:S2Lib.i0)])
                          (let ([a%17 (let ([a%16 (let ([a%15 (let ([a%14 (let ([a%13 (let ([a%12 (let ([a%11 (prim:+^
                                                                                                                r0%3
                                                                                                                r1%4)])
                                                                                                    (prim:+^
                                                                                                      a%11
                                                                                                      r2%5))])
                                                                                        (prim:+^
                                                                                          a%12
                                                                                          r3%6))])
                                                                            (prim:+^
                                                                              a%13
                                                                              r4%7))])
                                                                (prim:+^
                                                                  a%14
                                                                  r5%8))])
                                                    (prim:+^ a%15 r6%9))])
                                        (prim:+^ a%16 r7%10))])
                            (let ([r%18 a%17]) r%18)))))))))))))))
