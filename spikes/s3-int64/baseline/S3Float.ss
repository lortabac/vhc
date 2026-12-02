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
  (define main:S3Float.mandelFRowsA
    (lambda (py%0 h%1 w%2 acc%3)
      (let ([cb%4 (prim:==^ py%0 h%1)])
        (case cb%4
          [(0)
           (let ([a%5 (main:S3Float.mandelFColsA 0 w%2 py%0 acc%3)])
             (let ([a%6 (prim:+^ py%0 1)])
               (main:S3Float.mandelFRowsA a%6 h%1 w%2 a%5)))]
          [else acc%3]))))
  (define main:S3Float.mandelFColsA
    (lambda (px%0 w%1 py%2 acc%3)
      (let ([cb%4 (prim:==^ px%0 w%1)])
        (case cb%4
          [(0)
           (let ([cr%5 (let ([a%9 (let ([a%8 (prim:int2Float^ px%0)])
                                    (prim:timesFloat^ a%8 0.0029296875))])
                         (prim:plusFloat^ a%9 -2.0))])
             (let ([ci%6 (let ([a%11 (let ([a%10 (prim:int2Float^ py%2)])
                                       (prim:timesFloat^
                                         a%10
                                         0.001953125))])
                           (prim:plusFloat^ a%11 -1.0))])
               (let ([k%7 (main:S3Float.mandelFIterA cr%5 ci%6 0.0 0.0 0)])
                 (let ([a%12 (prim:+^ px%0 1)])
                   (let ([a%13 (prim:+^ acc%3 k%7)])
                     (main:S3Float.mandelFColsA a%12 w%1 py%2 a%13))))))]
          [else acc%3]))))
  (define main:S3Float.mandelFIterA
    (lambda (cr%0 ci%1 zr%2 zi%3 k%4)
      (let ([cb%5 (prim:==^ k%4 32)])
        (case cb%5
          [(0)
           (let ([zr2%6 (prim:timesFloat^ zr%2 zr%2)])
             (let ([zi2%7 (prim:timesFloat^ zi%3 zi%3)])
               (let ([cb%8 (let ([a%11 (prim:plusFloat^ zr2%6 zi2%7)])
                             (prim:gtFloat^ a%11 4.0))])
                 (case cb%8
                   [(0)
                    (let ([zr3%9 (let ([a%12 (prim:minusFloat^
                                               zr2%6
                                               zi2%7)])
                                   (prim:plusFloat^ a%12 cr%0))])
                      (let ([zi3%10 (let ([a%14 (let ([a%13 (prim:timesFloat^
                                                              2.0
                                                              zr%2)])
                                                  (prim:timesFloat^
                                                    a%13
                                                    zi%3))])
                                      (prim:plusFloat^ a%14 ci%1))])
                        (let ([a%15 (prim:+^ k%4 1)])
                          (main:S3Float.mandelFIterA cr%0 ci%1 zr3%9 zi3%10
                            a%15))))]
                   [else k%4]))))]
          [else k%4]))))
  (define main:S3Float.mandelFRowsB
    (lambda (py%0 h%1 w%2 acc%3)
      (let ([cb%4 (prim:==^ py%0 h%1)])
        (case cb%4
          [(0)
           (let ([a%5 (main:S3Float.mandelFColsB 0 w%2 py%0 acc%3)])
             (let ([a%6 (prim:+^ py%0 1)])
               (main:S3Float.mandelFRowsB a%6 h%1 w%2 a%5)))]
          [else acc%3]))))
  (define main:S3Float.mandelFColsB
    (lambda (px%0 w%1 py%2 acc%3)
      (let ([cb%4 (prim:==^ px%0 w%1)])
        (case cb%4
          [(0)
           (let ([cr%5 (let ([a%9 (let ([a%8 (prim:int2Float^ px%0)])
                                    (prim:timesFloat^ a%8 0.0029296875))])
                         (prim:plusFloat^ a%9 -2.0))])
             (let ([ci%6 (let ([a%11 (let ([a%10 (prim:int2Float^ py%2)])
                                       (prim:timesFloat^
                                         a%10
                                         0.001953125))])
                           (prim:plusFloat^ a%11 -1.0))])
               (let ([k%7 (main:S3Float.mandelFIterB cr%5 ci%6 0.0 0.0 0)])
                 (let ([a%12 (prim:+^ px%0 1)])
                   (let ([a%13 (prim:+^ acc%3 k%7)])
                     (main:S3Float.mandelFColsB a%12 w%1 py%2 a%13))))))]
          [else acc%3]))))
  (define main:S3Float.mandelFIterB
    (lambda (cr%0 ci%1 zr%2 zi%3 k%4)
      (let ([cb%5 (prim:==^ k%4 32)])
        (case cb%5
          [(0)
           (let ([zr2%6 (prim:timesFloat^ zr%2 zr%2)])
             (let ([zi2%7 (prim:timesFloat^ zi%3 zi%3)])
               (let ([cb%8 (let ([a%11 (prim:plusFloat^ zr2%6 zi2%7)])
                             (prim:gtFloat^ a%11 4.0))])
                 (case cb%8
                   [(0)
                    (let ([zr3%9 (let ([a%12 (prim:minusFloat^
                                               zr2%6
                                               zi2%7)])
                                   (prim:plusFloat^ a%12 cr%0))])
                      (let ([zi3%10 (let ([a%14 (let ([a%13 (prim:timesFloat^
                                                              2.0
                                                              zr%2)])
                                                  (prim:timesFloat^
                                                    a%13
                                                    zi%3))])
                                      (prim:plusFloat^ a%14 ci%1))])
                        (let ([a%15 (prim:+^ k%4 1)])
                          (main:S3Float.mandelFIterB cr%0 ci%1 zr3%9 zi3%10
                            a%15))))]
                   [else k%4]))))]
          [else k%4]))))
  (define main:S3Float.mandelFRowsC
    (lambda (py%0 h%1 w%2 acc%3)
      (let ([cb%4 (prim:==^ py%0 h%1)])
        (case cb%4
          [(0)
           (let ([a%5 (main:S3Float.mandelFColsC 0 w%2 py%0 acc%3)])
             (let ([a%6 (prim:+^ py%0 1)])
               (main:S3Float.mandelFRowsC a%6 h%1 w%2 a%5)))]
          [else acc%3]))))
  (define main:S3Float.mandelFColsC
    (lambda (px%0 w%1 py%2 acc%3)
      (let ([cb%4 (prim:==^ px%0 w%1)])
        (case cb%4
          [(0)
           (let ([cr%5 (let ([a%9 (let ([a%8 (prim:int2Float^ px%0)])
                                    (prim:timesFloat^ a%8 0.0029296875))])
                         (prim:plusFloat^ a%9 -2.0))])
             (let ([ci%6 (let ([a%11 (let ([a%10 (prim:int2Float^ py%2)])
                                       (prim:timesFloat^
                                         a%10
                                         0.001953125))])
                           (prim:plusFloat^ a%11 -1.0))])
               (let ([k%7 (main:S3Float.mandelFIterC cr%5 ci%6 0.0 0.0 0)])
                 (let ([a%12 (prim:+^ px%0 1)])
                   (let ([a%13 (prim:+^ acc%3 k%7)])
                     (main:S3Float.mandelFColsC a%12 w%1 py%2 a%13))))))]
          [else acc%3]))))
  (define main:S3Float.mandelFIterC
    (lambda (cr%0 ci%1 zr%2 zi%3 k%4)
      (let ([cb%5 (prim:==^ k%4 32)])
        (case cb%5
          [(0)
           (let ([zr2%6 (prim:timesFloat^ zr%2 zr%2)])
             (let ([zi2%7 (prim:timesFloat^ zi%3 zi%3)])
               (let ([cb%8 (let ([a%11 (prim:plusFloat^ zr2%6 zi2%7)])
                             (prim:gtFloat^ a%11 4.0))])
                 (case cb%8
                   [(0)
                    (let ([zr3%9 (let ([a%12 (prim:minusFloat^
                                               zr2%6
                                               zi2%7)])
                                   (prim:plusFloat^ a%12 cr%0))])
                      (let ([zi3%10 (let ([a%14 (let ([a%13 (prim:timesFloat^
                                                              2.0
                                                              zr%2)])
                                                  (prim:timesFloat^
                                                    a%13
                                                    zi%3))])
                                      (prim:plusFloat^ a%14 ci%1))])
                        (let ([a%15 (prim:+^ k%4 1)])
                          (main:S3Float.mandelFIterC cr%0 ci%1 zr3%9 zi3%10
                            a%15))))]
                   [else k%4]))))]
          [else k%4]))))
  (define main:S3Float.mandelDRowsA
    (lambda (py%0 h%1 w%2 acc%3)
      (let ([cb%4 (prim:==^ py%0 h%1)])
        (case cb%4
          [(0)
           (let ([a%5 (main:S3Float.mandelDColsA 0 w%2 py%0 acc%3)])
             (let ([a%6 (prim:+^ py%0 1)])
               (main:S3Float.mandelDRowsA a%6 h%1 w%2 a%5)))]
          [else acc%3]))))
  (define main:S3Float.mandelDColsA
    (lambda (px%0 w%1 py%2 acc%3)
      (let ([cb%4 (prim:==^ px%0 w%1)])
        (case cb%4
          [(0)
           (let ([cr%5 (let ([a%9 (let ([a%8 (prim:int2Double^ px%0)])
                                    (prim:*^^ a%8 0.0029296875))])
                         (prim:+^^ a%9 -2.0))])
             (let ([ci%6 (let ([a%11 (let ([a%10 (prim:int2Double^
                                                   py%2)])
                                       (prim:*^^ a%10 0.001953125))])
                           (prim:+^^ a%11 -1.0))])
               (let ([k%7 (main:S3Float.mandelDIterA cr%5 ci%6 0.0 0.0 0)])
                 (let ([a%12 (prim:+^ px%0 1)])
                   (let ([a%13 (prim:+^ acc%3 k%7)])
                     (main:S3Float.mandelDColsA a%12 w%1 py%2 a%13))))))]
          [else acc%3]))))
  (define main:S3Float.mandelDIterA
    (lambda (cr%0 ci%1 zr%2 zi%3 k%4)
      (let ([cb%5 (prim:==^ k%4 32)])
        (case cb%5
          [(0)
           (let ([zr2%6 (prim:*^^ zr%2 zr%2)])
             (let ([zi2%7 (prim:*^^ zi%3 zi%3)])
               (let ([cb%8 (let ([a%11 (prim:+^^ zr2%6 zi2%7)])
                             (prim:>^^ a%11 4.0))])
                 (case cb%8
                   [(0)
                    (let ([zr3%9 (let ([a%12 (prim:-^^ zr2%6 zi2%7)])
                                   (prim:+^^ a%12 cr%0))])
                      (let ([zi3%10 (let ([a%14 (let ([a%13 (prim:*^^
                                                              2.0
                                                              zr%2)])
                                                  (prim:*^^ a%13 zi%3))])
                                      (prim:+^^ a%14 ci%1))])
                        (let ([a%15 (prim:+^ k%4 1)])
                          (main:S3Float.mandelDIterA cr%0 ci%1 zr3%9 zi3%10
                            a%15))))]
                   [else k%4]))))]
          [else k%4]))))
  (define main:S3Float.mandelDRowsB
    (lambda (py%0 h%1 w%2 acc%3)
      (let ([cb%4 (prim:==^ py%0 h%1)])
        (case cb%4
          [(0)
           (let ([a%5 (main:S3Float.mandelDColsB 0 w%2 py%0 acc%3)])
             (let ([a%6 (prim:+^ py%0 1)])
               (main:S3Float.mandelDRowsB a%6 h%1 w%2 a%5)))]
          [else acc%3]))))
  (define main:S3Float.mandelDColsB
    (lambda (px%0 w%1 py%2 acc%3)
      (let ([cb%4 (prim:==^ px%0 w%1)])
        (case cb%4
          [(0)
           (let ([cr%5 (let ([a%9 (let ([a%8 (prim:int2Double^ px%0)])
                                    (prim:*^^ a%8 0.0029296875))])
                         (prim:+^^ a%9 -2.0))])
             (let ([ci%6 (let ([a%11 (let ([a%10 (prim:int2Double^
                                                   py%2)])
                                       (prim:*^^ a%10 0.001953125))])
                           (prim:+^^ a%11 -1.0))])
               (let ([k%7 (main:S3Float.mandelDIterB cr%5 ci%6 0.0 0.0 0)])
                 (let ([a%12 (prim:+^ px%0 1)])
                   (let ([a%13 (prim:+^ acc%3 k%7)])
                     (main:S3Float.mandelDColsB a%12 w%1 py%2 a%13))))))]
          [else acc%3]))))
  (define main:S3Float.mandelDIterB
    (lambda (cr%0 ci%1 zr%2 zi%3 k%4)
      (let ([cb%5 (prim:==^ k%4 32)])
        (case cb%5
          [(0)
           (let ([zr2%6 (prim:*^^ zr%2 zr%2)])
             (let ([zi2%7 (prim:*^^ zi%3 zi%3)])
               (let ([cb%8 (let ([a%11 (prim:+^^ zr2%6 zi2%7)])
                             (prim:>^^ a%11 4.0))])
                 (case cb%8
                   [(0)
                    (let ([zr3%9 (let ([a%12 (prim:-^^ zr2%6 zi2%7)])
                                   (prim:+^^ a%12 cr%0))])
                      (let ([zi3%10 (let ([a%14 (let ([a%13 (prim:*^^
                                                              2.0
                                                              zr%2)])
                                                  (prim:*^^ a%13 zi%3))])
                                      (prim:+^^ a%14 ci%1))])
                        (let ([a%15 (prim:+^ k%4 1)])
                          (main:S3Float.mandelDIterB cr%0 ci%1 zr3%9 zi3%10
                            a%15))))]
                   [else k%4]))))]
          [else k%4]))))
  (define main:S3Float.mandelDRowsC
    (lambda (py%0 h%1 w%2 acc%3)
      (let ([cb%4 (prim:==^ py%0 h%1)])
        (case cb%4
          [(0)
           (let ([a%5 (main:S3Float.mandelDColsC 0 w%2 py%0 acc%3)])
             (let ([a%6 (prim:+^ py%0 1)])
               (main:S3Float.mandelDRowsC a%6 h%1 w%2 a%5)))]
          [else acc%3]))))
  (define main:S3Float.mandelDColsC
    (lambda (px%0 w%1 py%2 acc%3)
      (let ([cb%4 (prim:==^ px%0 w%1)])
        (case cb%4
          [(0)
           (let ([cr%5 (let ([a%9 (let ([a%8 (prim:int2Double^ px%0)])
                                    (prim:*^^ a%8 0.0029296875))])
                         (prim:+^^ a%9 -2.0))])
             (let ([ci%6 (let ([a%11 (let ([a%10 (prim:int2Double^
                                                   py%2)])
                                       (prim:*^^ a%10 0.001953125))])
                           (prim:+^^ a%11 -1.0))])
               (let ([k%7 (main:S3Float.mandelDIterC cr%5 ci%6 0.0 0.0 0)])
                 (let ([a%12 (prim:+^ px%0 1)])
                   (let ([a%13 (prim:+^ acc%3 k%7)])
                     (main:S3Float.mandelDColsC a%12 w%1 py%2 a%13))))))]
          [else acc%3]))))
  (define main:S3Float.mandelDIterC
    (lambda (cr%0 ci%1 zr%2 zi%3 k%4)
      (let ([cb%5 (prim:==^ k%4 32)])
        (case cb%5
          [(0)
           (let ([zr2%6 (prim:*^^ zr%2 zr%2)])
             (let ([zi2%7 (prim:*^^ zi%3 zi%3)])
               (let ([cb%8 (let ([a%11 (prim:+^^ zr2%6 zi2%7)])
                             (prim:>^^ a%11 4.0))])
                 (case cb%8
                   [(0)
                    (let ([zr3%9 (let ([a%12 (prim:-^^ zr2%6 zi2%7)])
                                   (prim:+^^ a%12 cr%0))])
                      (let ([zi3%10 (let ([a%14 (let ([a%13 (prim:*^^
                                                              2.0
                                                              zr%2)])
                                                  (prim:*^^ a%13 zi%3))])
                                      (prim:+^^ a%14 ci%1))])
                        (let ([a%15 (prim:+^ k%4 1)])
                          (main:S3Float.mandelDIterC cr%0 ci%1 zr3%9 zi3%10
                            a%15))))]
                   [else k%4]))))]
          [else k%4])))))
