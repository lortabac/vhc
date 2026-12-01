;;; Variant fx of baseline/S3Slow.ss (made by edit.ss).
;;; Every int primop call is the #3% fx form of edit.ss's fx-forms,
;;; and integer literals beyond the fixnum range wrap to 61 bits:
;;; plain fixnum arithmetic. Rows: s3.*.fx.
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
         (let ([z0%5 (let ([a%12 (let ([a%11 (let ([a%10 (let ([a%9 (#3%fx+/wraparound
                                                                      i%1
                                                                      1)])
                                                           a%9)])
                                               a%10)])
                                   (#3%fx*/wraparound
                                     a%11
                                     -128500226745271275))])
                       (#3%fx+/wraparound s%2 a%12))])
           (let ([r%8 (let ([z1%6 (let ([a%14 (let ([a%13 (#3%fxsrl
                                                            z0%5
                                                            30)])
                                                (#3%fxlogxor z0%5 a%13))])
                                    (#3%fx*/wraparound
                                      a%14
                                      -47209262125619783))])
                        (let ([z2%7 (let ([a%16 (let ([a%15 (#3%fxsrl
                                                              z1%6
                                                              27)])
                                                  (#3%fxlogxor
                                                    z1%6
                                                    a%15))])
                                      (#3%fx*/wraparound
                                        a%16
                                        -806063265469623829))])
                          (let ([a%17 (#3%fxsrl z2%7 31)])
                            (#3%fxlogxor z2%7 a%17))))])
             (let ([a%18 (#3%fx-/wraparound n%0 1)])
               (let ([a%19 (#3%fx+/wraparound i%1 1)])
                 (let ([a%20 (#3%fx+/wraparound acc%3 r%8)])
                   (main:S3Slow.mixCtrA a%18 a%19 s%2 a%20))))))])))
  (define main:S3Slow.mixCtrB
    (lambda (n%0 i%1 s%2 acc%3)
      (case n%0
        [(0) acc%3]
        [else
         (let ([z0%5 (let ([a%12 (let ([a%11 (let ([a%10 (let ([a%9 (#3%fx+/wraparound
                                                                      i%1
                                                                      1)])
                                                           a%9)])
                                               a%10)])
                                   (#3%fx*/wraparound
                                     a%11
                                     -128500226745271275))])
                       (#3%fx+/wraparound s%2 a%12))])
           (let ([r%8 (let ([z1%6 (let ([a%14 (let ([a%13 (#3%fxsrl
                                                            z0%5
                                                            30)])
                                                (#3%fxlogxor z0%5 a%13))])
                                    (#3%fx*/wraparound
                                      a%14
                                      -47209262125619783))])
                        (let ([z2%7 (let ([a%16 (let ([a%15 (#3%fxsrl
                                                              z1%6
                                                              27)])
                                                  (#3%fxlogxor
                                                    z1%6
                                                    a%15))])
                                      (#3%fx*/wraparound
                                        a%16
                                        -806063265469623829))])
                          (let ([a%17 (#3%fxsrl z2%7 31)])
                            (#3%fxlogxor z2%7 a%17))))])
             (let ([a%18 (#3%fx-/wraparound n%0 1)])
               (let ([a%19 (#3%fx+/wraparound i%1 1)])
                 (let ([a%20 (#3%fx+/wraparound acc%3 r%8)])
                   (main:S3Slow.mixCtrB a%18 a%19 s%2 a%20))))))])))
  (define main:S3Slow.mixCtrC
    (lambda (n%0 i%1 s%2 acc%3)
      (case n%0
        [(0) acc%3]
        [else
         (let ([z0%5 (let ([a%12 (let ([a%11 (let ([a%10 (let ([a%9 (#3%fx+/wraparound
                                                                      i%1
                                                                      1)])
                                                           a%9)])
                                               a%10)])
                                   (#3%fx*/wraparound
                                     a%11
                                     -128500226745271275))])
                       (#3%fx+/wraparound s%2 a%12))])
           (let ([r%8 (let ([z1%6 (let ([a%14 (let ([a%13 (#3%fxsrl
                                                            z0%5
                                                            30)])
                                                (#3%fxlogxor z0%5 a%13))])
                                    (#3%fx*/wraparound
                                      a%14
                                      -47209262125619783))])
                        (let ([z2%7 (let ([a%16 (let ([a%15 (#3%fxsrl
                                                              z1%6
                                                              27)])
                                                  (#3%fxlogxor
                                                    z1%6
                                                    a%15))])
                                      (#3%fx*/wraparound
                                        a%16
                                        -806063265469623829))])
                          (let ([a%17 (#3%fxsrl z2%7 31)])
                            (#3%fxlogxor z2%7 a%17))))])
             (let ([a%18 (#3%fx-/wraparound n%0 1)])
               (let ([a%19 (#3%fx+/wraparound i%1 1)])
                 (let ([a%20 (#3%fx+/wraparound acc%3 r%8)])
                   (main:S3Slow.mixCtrC a%18 a%19 s%2 a%20))))))])))
  (define main:S3Slow.mixChainA
    (lambda (n%0 z%1)
      (case n%0
        [(0) z%1]
        [else
         (let ([r%5 (let ([z1%3 (let ([a%7 (let ([a%6 (#3%fxsrl
                                                        z%1
                                                        30)])
                                             (#3%fxlogxor z%1 a%6))])
                                  (#3%fx*/wraparound
                                    a%7
                                    -47209262125619783))])
                      (let ([z2%4 (let ([a%9 (let ([a%8 (#3%fxsrl
                                                          z1%3
                                                          27)])
                                               (#3%fxlogxor z1%3 a%8))])
                                    (#3%fx*/wraparound
                                      a%9
                                      -806063265469623829))])
                        (let ([a%10 (#3%fxsrl z2%4 31)])
                          (#3%fxlogxor z2%4 a%10))))])
           (let ([a%11 (#3%fx-/wraparound n%0 1)])
             (main:S3Slow.mixChainA a%11 r%5)))])))
  (define main:S3Slow.mixChainB
    (lambda (n%0 z%1)
      (case n%0
        [(0) z%1]
        [else
         (let ([r%5 (let ([z1%3 (let ([a%7 (let ([a%6 (#3%fxsrl
                                                        z%1
                                                        30)])
                                             (#3%fxlogxor z%1 a%6))])
                                  (#3%fx*/wraparound
                                    a%7
                                    -47209262125619783))])
                      (let ([z2%4 (let ([a%9 (let ([a%8 (#3%fxsrl
                                                          z1%3
                                                          27)])
                                               (#3%fxlogxor z1%3 a%8))])
                                    (#3%fx*/wraparound
                                      a%9
                                      -806063265469623829))])
                        (let ([a%10 (#3%fxsrl z2%4 31)])
                          (#3%fxlogxor z2%4 a%10))))])
           (let ([a%11 (#3%fx-/wraparound n%0 1)])
             (main:S3Slow.mixChainB a%11 r%5)))])))
  (define main:S3Slow.mixChainC
    (lambda (n%0 z%1)
      (case n%0
        [(0) z%1]
        [else
         (let ([r%5 (let ([z1%3 (let ([a%7 (let ([a%6 (#3%fxsrl
                                                        z%1
                                                        30)])
                                             (#3%fxlogxor z%1 a%6))])
                                  (#3%fx*/wraparound
                                    a%7
                                    -47209262125619783))])
                      (let ([z2%4 (let ([a%9 (let ([a%8 (#3%fxsrl
                                                          z1%3
                                                          27)])
                                               (#3%fxlogxor z1%3 a%8))])
                                    (#3%fx*/wraparound
                                      a%9
                                      -806063265469623829))])
                        (let ([a%10 (#3%fxsrl z2%4 31)])
                          (#3%fxlogxor z2%4 a%10))))])
           (let ([a%11 (#3%fx-/wraparound n%0 1)])
             (main:S3Slow.mixChainC a%11 r%5)))])))
  (define main:S3Slow.fnvA
    (lambda (n%0 i%1 arr%2 mask%3 h%4)
      (case n%0
        [(0) h%4]
        [else
         (let ([x%6 (let ([a%8 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%8 8)))])
           (let ([h2%7 (let ([a%11 (let ([a%10 (let ([a%9 x%6]) a%9)])
                                     (#3%fxlogxor h%4 a%10))])
                         (#3%fx*/wraparound a%11 1099511628211))])
             (let ([a%12 (#3%fx-/wraparound n%0 1)])
               (let ([a%13 (#3%fx+/wraparound i%1 1)])
                 (main:S3Slow.fnvA a%12 a%13 arr%2 mask%3 h2%7)))))])))
  (define main:S3Slow.fnvB
    (lambda (n%0 i%1 arr%2 mask%3 h%4)
      (case n%0
        [(0) h%4]
        [else
         (let ([x%6 (let ([a%8 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%8 8)))])
           (let ([h2%7 (let ([a%11 (let ([a%10 (let ([a%9 x%6]) a%9)])
                                     (#3%fxlogxor h%4 a%10))])
                         (#3%fx*/wraparound a%11 1099511628211))])
             (let ([a%12 (#3%fx-/wraparound n%0 1)])
               (let ([a%13 (#3%fx+/wraparound i%1 1)])
                 (main:S3Slow.fnvB a%12 a%13 arr%2 mask%3 h2%7)))))])))
  (define main:S3Slow.fnvC
    (lambda (n%0 i%1 arr%2 mask%3 h%4)
      (case n%0
        [(0) h%4]
        [else
         (let ([x%6 (let ([a%8 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%8 8)))])
           (let ([h2%7 (let ([a%11 (let ([a%10 (let ([a%9 x%6]) a%9)])
                                     (#3%fxlogxor h%4 a%10))])
                         (#3%fx*/wraparound a%11 1099511628211))])
             (let ([a%12 (#3%fx-/wraparound n%0 1)])
               (let ([a%13 (#3%fx+/wraparound i%1 1)])
                 (main:S3Slow.fnvC a%12 a%13 arr%2 mask%3 h2%7)))))])))
  (define main:S3Slow.swarA
    (lambda (n%0 i%1 arr%2 mask%3 acc%4)
      (case n%0
        [(0) acc%4]
        [else
         (let ([w%6 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([v%7 (let ([a%12 (let ([a%10 (#3%fxsll/wraparound
                                                w%6
                                                1)])
                                    (let ([a%11 (#3%fxlognot w%6)])
                                      (#3%fxlogior a%10 a%11)))])
                        (#3%fxlogand a%12 36170086419038336))])
             (let ([leads%8 (let ([a%14 (let ([a%13 (#3%fxsrl v%7 7)])
                                          (#3%fx*/wraparound
                                            a%13
                                            72340172838076673))])
                              (#3%fxsrl a%14 56))])
               (let ([a%15 (#3%fx-/wraparound n%0 1)])
                 (let ([a%16 (#3%fx+/wraparound i%1 1)])
                   (let ([a%19 (let ([a%18 (let ([a%17 leads%8]) a%17)])
                                 (#3%fx+/wraparound acc%4 a%18))])
                     (main:S3Slow.swarA a%15 a%16 arr%2 mask%3
                       a%19)))))))])))
  (define main:S3Slow.swarB
    (lambda (n%0 i%1 arr%2 mask%3 acc%4)
      (case n%0
        [(0) acc%4]
        [else
         (let ([w%6 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([v%7 (let ([a%12 (let ([a%10 (#3%fxsll/wraparound
                                                w%6
                                                1)])
                                    (let ([a%11 (#3%fxlognot w%6)])
                                      (#3%fxlogior a%10 a%11)))])
                        (#3%fxlogand a%12 36170086419038336))])
             (let ([leads%8 (let ([a%14 (let ([a%13 (#3%fxsrl v%7 7)])
                                          (#3%fx*/wraparound
                                            a%13
                                            72340172838076673))])
                              (#3%fxsrl a%14 56))])
               (let ([a%15 (#3%fx-/wraparound n%0 1)])
                 (let ([a%16 (#3%fx+/wraparound i%1 1)])
                   (let ([a%19 (let ([a%18 (let ([a%17 leads%8]) a%17)])
                                 (#3%fx+/wraparound acc%4 a%18))])
                     (main:S3Slow.swarB a%15 a%16 arr%2 mask%3
                       a%19)))))))])))
  (define main:S3Slow.swarC
    (lambda (n%0 i%1 arr%2 mask%3 acc%4)
      (case n%0
        [(0) acc%4]
        [else
         (let ([w%6 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([v%7 (let ([a%12 (let ([a%10 (#3%fxsll/wraparound
                                                w%6
                                                1)])
                                    (let ([a%11 (#3%fxlognot w%6)])
                                      (#3%fxlogior a%10 a%11)))])
                        (#3%fxlogand a%12 36170086419038336))])
             (let ([leads%8 (let ([a%14 (let ([a%13 (#3%fxsrl v%7 7)])
                                          (#3%fx*/wraparound
                                            a%13
                                            72340172838076673))])
                              (#3%fxsrl a%14 56))])
               (let ([a%15 (#3%fx-/wraparound n%0 1)])
                 (let ([a%16 (#3%fx+/wraparound i%1 1)])
                   (let ([a%19 (let ([a%18 (let ([a%17 leads%8]) a%17)])
                                 (#3%fx+/wraparound acc%4 a%18))])
                     (main:S3Slow.swarC a%15 a%16 arr%2 mask%3
                       a%19)))))))]))))
