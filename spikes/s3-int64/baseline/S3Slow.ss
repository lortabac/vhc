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
  (define main:S3Slow.mixCtrA
    (lambda (n%0 i%1 s%2 acc%3)
      (case n%0
        [(0) acc%3]
        [else
         (let ([z0%5 (let ([a%12 (let ([a%11 (let ([a%10 (let ([a%9 (prim:+^
                                                                      i%1
                                                                      1)])
                                                           (prim:intToInt64^
                                                             a%9))])
                                               (prim:int64ToWord64^
                                                 a%10))])
                                   (prim:timesWord64^
                                     a%11
                                     11400714819323198485))])
                       (prim:plusWord64^ s%2 a%12))])
           (let ([r%8 (let ([z1%6 (let ([a%14 (let ([a%13 (prim:uncheckedShiftRL64^
                                                            z0%5
                                                            30)])
                                                (prim:xor64^ z0%5 a%13))])
                                    (prim:timesWord64^
                                      a%14
                                      13787848793156543929))])
                        (let ([z2%7 (let ([a%16 (let ([a%15 (prim:uncheckedShiftRL64^
                                                              z1%6
                                                              27)])
                                                  (prim:xor64^
                                                    z1%6
                                                    a%15))])
                                      (prim:timesWord64^
                                        a%16
                                        10723151780598845931))])
                          (let ([a%17 (prim:uncheckedShiftRL64^ z2%7 31)])
                            (prim:xor64^ z2%7 a%17))))])
             (let ([a%18 (prim:-^ n%0 1)])
               (let ([a%19 (prim:+^ i%1 1)])
                 (let ([a%20 (prim:plusWord64^ acc%3 r%8)])
                   (main:S3Slow.mixCtrA a%18 a%19 s%2 a%20))))))])))
  (define main:S3Slow.mixCtrB
    (lambda (n%0 i%1 s%2 acc%3)
      (case n%0
        [(0) acc%3]
        [else
         (let ([z0%5 (let ([a%12 (let ([a%11 (let ([a%10 (let ([a%9 (prim:+^
                                                                      i%1
                                                                      1)])
                                                           (prim:intToInt64^
                                                             a%9))])
                                               (prim:int64ToWord64^
                                                 a%10))])
                                   (prim:timesWord64^
                                     a%11
                                     11400714819323198485))])
                       (prim:plusWord64^ s%2 a%12))])
           (let ([r%8 (let ([z1%6 (let ([a%14 (let ([a%13 (prim:uncheckedShiftRL64^
                                                            z0%5
                                                            30)])
                                                (prim:xor64^ z0%5 a%13))])
                                    (prim:timesWord64^
                                      a%14
                                      13787848793156543929))])
                        (let ([z2%7 (let ([a%16 (let ([a%15 (prim:uncheckedShiftRL64^
                                                              z1%6
                                                              27)])
                                                  (prim:xor64^
                                                    z1%6
                                                    a%15))])
                                      (prim:timesWord64^
                                        a%16
                                        10723151780598845931))])
                          (let ([a%17 (prim:uncheckedShiftRL64^ z2%7 31)])
                            (prim:xor64^ z2%7 a%17))))])
             (let ([a%18 (prim:-^ n%0 1)])
               (let ([a%19 (prim:+^ i%1 1)])
                 (let ([a%20 (prim:plusWord64^ acc%3 r%8)])
                   (main:S3Slow.mixCtrB a%18 a%19 s%2 a%20))))))])))
  (define main:S3Slow.mixCtrC
    (lambda (n%0 i%1 s%2 acc%3)
      (case n%0
        [(0) acc%3]
        [else
         (let ([z0%5 (let ([a%12 (let ([a%11 (let ([a%10 (let ([a%9 (prim:+^
                                                                      i%1
                                                                      1)])
                                                           (prim:intToInt64^
                                                             a%9))])
                                               (prim:int64ToWord64^
                                                 a%10))])
                                   (prim:timesWord64^
                                     a%11
                                     11400714819323198485))])
                       (prim:plusWord64^ s%2 a%12))])
           (let ([r%8 (let ([z1%6 (let ([a%14 (let ([a%13 (prim:uncheckedShiftRL64^
                                                            z0%5
                                                            30)])
                                                (prim:xor64^ z0%5 a%13))])
                                    (prim:timesWord64^
                                      a%14
                                      13787848793156543929))])
                        (let ([z2%7 (let ([a%16 (let ([a%15 (prim:uncheckedShiftRL64^
                                                              z1%6
                                                              27)])
                                                  (prim:xor64^
                                                    z1%6
                                                    a%15))])
                                      (prim:timesWord64^
                                        a%16
                                        10723151780598845931))])
                          (let ([a%17 (prim:uncheckedShiftRL64^ z2%7 31)])
                            (prim:xor64^ z2%7 a%17))))])
             (let ([a%18 (prim:-^ n%0 1)])
               (let ([a%19 (prim:+^ i%1 1)])
                 (let ([a%20 (prim:plusWord64^ acc%3 r%8)])
                   (main:S3Slow.mixCtrC a%18 a%19 s%2 a%20))))))])))
  (define main:S3Slow.mixChainA
    (lambda (n%0 z%1)
      (case n%0
        [(0) z%1]
        [else
         (let ([r%5 (let ([z1%3 (let ([a%7 (let ([a%6 (prim:uncheckedShiftRL64^
                                                        z%1
                                                        30)])
                                             (prim:xor64^ z%1 a%6))])
                                  (prim:timesWord64^
                                    a%7
                                    13787848793156543929))])
                      (let ([z2%4 (let ([a%9 (let ([a%8 (prim:uncheckedShiftRL64^
                                                          z1%3
                                                          27)])
                                               (prim:xor64^ z1%3 a%8))])
                                    (prim:timesWord64^
                                      a%9
                                      10723151780598845931))])
                        (let ([a%10 (prim:uncheckedShiftRL64^ z2%4 31)])
                          (prim:xor64^ z2%4 a%10))))])
           (let ([a%11 (prim:-^ n%0 1)])
             (main:S3Slow.mixChainA a%11 r%5)))])))
  (define main:S3Slow.mixChainB
    (lambda (n%0 z%1)
      (case n%0
        [(0) z%1]
        [else
         (let ([r%5 (let ([z1%3 (let ([a%7 (let ([a%6 (prim:uncheckedShiftRL64^
                                                        z%1
                                                        30)])
                                             (prim:xor64^ z%1 a%6))])
                                  (prim:timesWord64^
                                    a%7
                                    13787848793156543929))])
                      (let ([z2%4 (let ([a%9 (let ([a%8 (prim:uncheckedShiftRL64^
                                                          z1%3
                                                          27)])
                                               (prim:xor64^ z1%3 a%8))])
                                    (prim:timesWord64^
                                      a%9
                                      10723151780598845931))])
                        (let ([a%10 (prim:uncheckedShiftRL64^ z2%4 31)])
                          (prim:xor64^ z2%4 a%10))))])
           (let ([a%11 (prim:-^ n%0 1)])
             (main:S3Slow.mixChainB a%11 r%5)))])))
  (define main:S3Slow.mixChainC
    (lambda (n%0 z%1)
      (case n%0
        [(0) z%1]
        [else
         (let ([r%5 (let ([z1%3 (let ([a%7 (let ([a%6 (prim:uncheckedShiftRL64^
                                                        z%1
                                                        30)])
                                             (prim:xor64^ z%1 a%6))])
                                  (prim:timesWord64^
                                    a%7
                                    13787848793156543929))])
                      (let ([z2%4 (let ([a%9 (let ([a%8 (prim:uncheckedShiftRL64^
                                                          z1%3
                                                          27)])
                                               (prim:xor64^ z1%3 a%8))])
                                    (prim:timesWord64^
                                      a%9
                                      10723151780598845931))])
                        (let ([a%10 (prim:uncheckedShiftRL64^ z2%4 31)])
                          (prim:xor64^ z2%4 a%10))))])
           (let ([a%11 (prim:-^ n%0 1)])
             (main:S3Slow.mixChainC a%11 r%5)))])))
  (define main:S3Slow.fnvA
    (lambda (n%0 i%1 arr%2 mask%3 h%4)
      (case n%0
        [(0) h%4]
        [else
         (let ([x%6 (let ([a%8 (prim:andI^ i%1 mask%3)])
                      (prim:indexIntArray^ arr%2 a%8))])
           (let ([h2%7 (let ([a%11 (let ([a%10 (let ([a%9 (prim:intToInt64^
                                                            x%6)])
                                                 (prim:int64ToWord64^
                                                   a%9))])
                                     (prim:xor64^ h%4 a%10))])
                         (prim:timesWord64^ a%11 1099511628211))])
             (let ([a%12 (prim:-^ n%0 1)])
               (let ([a%13 (prim:+^ i%1 1)])
                 (main:S3Slow.fnvA a%12 a%13 arr%2 mask%3 h2%7)))))])))
  (define main:S3Slow.fnvB
    (lambda (n%0 i%1 arr%2 mask%3 h%4)
      (case n%0
        [(0) h%4]
        [else
         (let ([x%6 (let ([a%8 (prim:andI^ i%1 mask%3)])
                      (prim:indexIntArray^ arr%2 a%8))])
           (let ([h2%7 (let ([a%11 (let ([a%10 (let ([a%9 (prim:intToInt64^
                                                            x%6)])
                                                 (prim:int64ToWord64^
                                                   a%9))])
                                     (prim:xor64^ h%4 a%10))])
                         (prim:timesWord64^ a%11 1099511628211))])
             (let ([a%12 (prim:-^ n%0 1)])
               (let ([a%13 (prim:+^ i%1 1)])
                 (main:S3Slow.fnvB a%12 a%13 arr%2 mask%3 h2%7)))))])))
  (define main:S3Slow.fnvC
    (lambda (n%0 i%1 arr%2 mask%3 h%4)
      (case n%0
        [(0) h%4]
        [else
         (let ([x%6 (let ([a%8 (prim:andI^ i%1 mask%3)])
                      (prim:indexIntArray^ arr%2 a%8))])
           (let ([h2%7 (let ([a%11 (let ([a%10 (let ([a%9 (prim:intToInt64^
                                                            x%6)])
                                                 (prim:int64ToWord64^
                                                   a%9))])
                                     (prim:xor64^ h%4 a%10))])
                         (prim:timesWord64^ a%11 1099511628211))])
             (let ([a%12 (prim:-^ n%0 1)])
               (let ([a%13 (prim:+^ i%1 1)])
                 (main:S3Slow.fnvC a%12 a%13 arr%2 mask%3 h2%7)))))])))
  (define main:S3Slow.swarA
    (lambda (n%0 i%1 arr%2 mask%3 acc%4)
      (case n%0
        [(0) acc%4]
        [else
         (let ([w%6 (let ([a%9 (prim:andI^ i%1 mask%3)])
                      (prim:indexWord64Array^ arr%2 a%9))])
           (let ([v%7 (let ([a%12 (let ([a%10 (prim:uncheckedShiftL64^
                                                w%6
                                                1)])
                                    (let ([a%11 (prim:not64^ w%6)])
                                      (prim:or64^ a%10 a%11)))])
                        (prim:and64^ a%12 9259542123273814144))])
             (let ([leads%8 (let ([a%14 (let ([a%13 (prim:uncheckedShiftRL64^
                                                      v%7
                                                      7)])
                                          (prim:timesWord64^
                                            a%13
                                            72340172838076673))])
                              (prim:uncheckedShiftRL64^ a%14 56))])
               (let ([a%15 (prim:-^ n%0 1)])
                 (let ([a%16 (prim:+^ i%1 1)])
                   (let ([a%19 (let ([a%18 (let ([a%17 (prim:word64ToWord^
                                                         leads%8)])
                                             (prim:word2Int^ a%17))])
                                 (prim:+^ acc%4 a%18))])
                     (main:S3Slow.swarA a%15 a%16 arr%2 mask%3
                       a%19)))))))])))
  (define main:S3Slow.swarB
    (lambda (n%0 i%1 arr%2 mask%3 acc%4)
      (case n%0
        [(0) acc%4]
        [else
         (let ([w%6 (let ([a%9 (prim:andI^ i%1 mask%3)])
                      (prim:indexWord64Array^ arr%2 a%9))])
           (let ([v%7 (let ([a%12 (let ([a%10 (prim:uncheckedShiftL64^
                                                w%6
                                                1)])
                                    (let ([a%11 (prim:not64^ w%6)])
                                      (prim:or64^ a%10 a%11)))])
                        (prim:and64^ a%12 9259542123273814144))])
             (let ([leads%8 (let ([a%14 (let ([a%13 (prim:uncheckedShiftRL64^
                                                      v%7
                                                      7)])
                                          (prim:timesWord64^
                                            a%13
                                            72340172838076673))])
                              (prim:uncheckedShiftRL64^ a%14 56))])
               (let ([a%15 (prim:-^ n%0 1)])
                 (let ([a%16 (prim:+^ i%1 1)])
                   (let ([a%19 (let ([a%18 (let ([a%17 (prim:word64ToWord^
                                                         leads%8)])
                                             (prim:word2Int^ a%17))])
                                 (prim:+^ acc%4 a%18))])
                     (main:S3Slow.swarB a%15 a%16 arr%2 mask%3
                       a%19)))))))])))
  (define main:S3Slow.swarC
    (lambda (n%0 i%1 arr%2 mask%3 acc%4)
      (case n%0
        [(0) acc%4]
        [else
         (let ([w%6 (let ([a%9 (prim:andI^ i%1 mask%3)])
                      (prim:indexWord64Array^ arr%2 a%9))])
           (let ([v%7 (let ([a%12 (let ([a%10 (prim:uncheckedShiftL64^
                                                w%6
                                                1)])
                                    (let ([a%11 (prim:not64^ w%6)])
                                      (prim:or64^ a%10 a%11)))])
                        (prim:and64^ a%12 9259542123273814144))])
             (let ([leads%8 (let ([a%14 (let ([a%13 (prim:uncheckedShiftRL64^
                                                      v%7
                                                      7)])
                                          (prim:timesWord64^
                                            a%13
                                            72340172838076673))])
                              (prim:uncheckedShiftRL64^ a%14 56))])
               (let ([a%15 (prim:-^ n%0 1)])
                 (let ([a%16 (prim:+^ i%1 1)])
                   (let ([a%19 (let ([a%18 (let ([a%17 (prim:word64ToWord^
                                                         leads%8)])
                                             (prim:word2Int^ a%17))])
                                 (prim:+^ acc%4 a%18))])
                     (main:S3Slow.swarC a%15 a%16 arr%2 mask%3
                       a%19)))))))]))))
