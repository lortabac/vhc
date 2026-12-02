;;; Variant fx of baseline/S3Op.ss (made by edit.ss).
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
  (define main:S3Op.timesA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fx*/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.timesA a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.timesB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fx*/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.timesB a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.timesC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fx*/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.timesC a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.plusA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fx+/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.plusA a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.plusB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fx+/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.plusB a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.plusC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fx+/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.plusC a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.minusA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fx-/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.minusA a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.minusB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fx-/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.minusB a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.minusC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fx-/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.minusC a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.quotA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxquotient a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.quotA a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.quotB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxquotient a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.quotB a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.quotC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxquotient a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.quotC a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.remA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxremainder a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.remA a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.remB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxremainder a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.remB a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.remC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxremainder a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.remC a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.ishlA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxsll/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.ishlA a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.ishlB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxsll/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.ishlB a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.ishlC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxsll/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.ishlC a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.ishraA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxsra a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.ishraA a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.ishraB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxsra a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.ishraB a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.ishraC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxsra a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.ishraC a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.ishrlA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxsrl a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.ishrlA a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.ishrlB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxsrl a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.ishrlB a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.ishrlC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([r%8 (#3%fxsrl a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%13 (let ([a%12 (#3%fxlogand r%8 1023)])
                               (#3%fx+/wraparound acc%5 a%12))])
                   (main:S3Op.ishrlC a%10 a%11 arr%2 mask%3 b%4
                     a%13))))))])))
  (define main:S3Op.loadA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([a%10 (#3%fx-/wraparound n%0 1)])
             (let ([a%11 (#3%fx+/wraparound i%1 1)])
               (let ([a%13 (let ([a%12 (#3%fxlogand a%7 1023)])
                             (#3%fx+/wraparound acc%5 a%12))])
                 (main:S3Op.loadA a%10 a%11 arr%2 mask%3 b%4 a%13)))))])))
  (define main:S3Op.loadB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([a%10 (#3%fx-/wraparound n%0 1)])
             (let ([a%11 (#3%fx+/wraparound i%1 1)])
               (let ([a%13 (let ([a%12 (#3%fxlogand a%7 1023)])
                             (#3%fx+/wraparound acc%5 a%12))])
                 (main:S3Op.loadB a%10 a%11 arr%2 mask%3 b%4 a%13)))))])))
  (define main:S3Op.loadC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%9 8)))])
           (let ([a%10 (#3%fx-/wraparound n%0 1)])
             (let ([a%11 (#3%fx+/wraparound i%1 1)])
               (let ([a%13 (let ([a%12 (#3%fxlogand a%7 1023)])
                             (#3%fx+/wraparound acc%5 a%12))])
                 (main:S3Op.loadC a%10 a%11 arr%2 mask%3 b%4 a%13)))))])))
  (define main:S3Op.shlWA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fxsll/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.shlWA a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.shlWB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fxsll/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.shlWB a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.shlWC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fxsll/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.shlWC a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.shrlWA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fxsrl a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.shrlWA a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.shrlWB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fxsrl a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.shrlWB a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.shrlWC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fxsrl a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.shrlWC a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.timesWA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fx*/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.timesWA a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.timesWB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fx*/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.timesWB a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.timesWC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fx*/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.timesWC a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.plusWA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fx+/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.plusWA a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.plusWB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fx+/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.plusWB a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.plusWC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fx+/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.plusWC a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.minusWA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fx-/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.minusWA a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.minusWB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fx-/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.minusWB a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.minusWC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fx-/wraparound a%7 b%4)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.minusWC a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.notWA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fxlognot a%7)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.notWA a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.notWB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fxlognot a%7)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.notWB a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.notWC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([r%8 (#3%fxlognot a%7)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound i%1 1)])
                 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand
                                                       r%8
                                                       1023)])
                                           a%12)])
                               (#3%fx+/wraparound acc%5 a%13))])
                   (main:S3Op.notWC a%10 a%11 arr%2 mask%3 b%4
                     a%14))))))])))
  (define main:S3Op.loadWA
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([a%10 (#3%fx-/wraparound n%0 1)])
             (let ([a%11 (#3%fx+/wraparound i%1 1)])
               (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand a%7 1023)])
                                         a%12)])
                             (#3%fx+/wraparound acc%5 a%13))])
                 (main:S3Op.loadWA a%10 a%11 arr%2 mask%3 b%4 a%14)))))])))
  (define main:S3Op.loadWB
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([a%10 (#3%fx-/wraparound n%0 1)])
             (let ([a%11 (#3%fx+/wraparound i%1 1)])
               (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand a%7 1023)])
                                         a%12)])
                             (#3%fx+/wraparound acc%5 a%13))])
                 (main:S3Op.loadWB a%10 a%11 arr%2 mask%3 b%4 a%14)))))])))
  (define main:S3Op.loadWC
    (lambda (n%0 i%1 arr%2 mask%3 b%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([a%7 (let ([a%9 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%9 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([a%10 (#3%fx-/wraparound n%0 1)])
             (let ([a%11 (#3%fx+/wraparound i%1 1)])
               (let ([a%14 (let ([a%13 (let ([a%12 (#3%fxlogand a%7 1023)])
                                         a%12)])
                             (#3%fx+/wraparound acc%5 a%13))])
                 (main:S3Op.loadWC a%10 a%11 arr%2 mask%3 b%4
                   a%14)))))]))))
