;;; Variant fx of baseline/S3Fast.ss (made by edit.ss).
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
  (define main:S3Fast.Node%rtd
    (%rtd
      "main:S3Fast.Node%rtd%aae00cd575ae9a66"
      main:S3Fast.Node%rtd
      3))
  (define main:S3Fast.Leaf%rtd
    (%rtd
      "main:S3Fast.Leaf%rtd%36a21500b557a744"
      main:S3Fast.Leaf%rtd
      2))
  (register-tag-table!
    'main:S3Fast.Tree
    (list
      (cons
        (%rtd
          "main:S3Fast.Node%rtd%aae00cd575ae9a66"
          main:S3Fast.Node%rtd
          3)
        0)
      (cons
        (%rtd
          "main:S3Fast.Leaf%rtd%36a21500b557a744"
          main:S3Fast.Leaf%rtd
          2)
        1)
      (cons 2 2)))
  (define main:S3Fast.visited%t0
    (lambda (%t %n)
      (let ([a%0 1])
        (let ([a%1 11])
          (let ([a%2 18])
            (let ([a%3 28])
              (let ([a%4 35])
                (let ([a%5 45])
                  (let ([a%6 52])
                    (let ([a%7 62])
                      (let ([a%8 7])
                        (let ([a%9 21])
                          (let ([a%10 '()])
                            (let ([a%11 (cons a%9 a%10)])
                              (let ([a%12 (cons a%8 a%11)])
                                (let ([a%13 (cons a%7 a%12)])
                                  (let ([a%14 (cons a%6 a%13)])
                                    (let ([a%15 (cons a%5 a%14)])
                                      (let ([a%16 (cons a%4 a%15)])
                                        (let ([a%17 (cons a%3 a%16)])
                                          (let ([a%18 (cons a%2 a%17)])
                                            (let ([a%19 (cons a%1 a%18)])
                                              (let ([r%20 (cons a%0 a%19)])
                                                r%20)))))))))))))))))))))))
  (define main:S3Fast.visited
    (make-thunk1 main:S3Fast.visited%t0 0))
  (define main:S3Fast.notElemI
    (lambda (x%0 xs%1)
      (let ([cb%2 (whnf xs%1)])
        (if (pair? cb%2)
            (let ([y%3 (car cb%2)] [ys%4 (cdr cb%2)])
              (let ([cb%5 (if (thunk? y%3)
                              (let ([%w (force-thunk y%3)])
                                (set-car! cb%2 %w)
                                %w)
                              y%3)])
                (let ([v%6 cb%5])
                  (let ([cb%7 (if (#3%fx= x%0 v%6) 1 0)])
                    (case cb%7
                      [(0) (main:S3Fast.notElemI x%0 ys%4)]
                      [else 0])))))
            1))))
  (define main:S3Fast.lookupT
    (lambda (k%0 t%1)
      (let ([cb%2 (whnf t%1)])
        (if (fixnum? cb%2)
            0
            (let ([%r (record-rtd cb%2)])
              (cond
                [(eq? %r
                      (%rtd
                        "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                        main:S3Fast.Node%rtd
                        3))
                 (let ([k2%3 ((record-accessor
                                (%rtd
                                  "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                  main:S3Fast.Node%rtd
                                  3)
                                0)
                               cb%2)]
                       [l%4 ((record-accessor
                               (%rtd
                                 "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                 main:S3Fast.Node%rtd
                                 3)
                               1)
                              cb%2)]
                       [r%5 ((record-accessor
                               (%rtd
                                 "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                 main:S3Fast.Node%rtd
                                 3)
                               2)
                              cb%2)])
                   (let ([cb%6 (if (#3%fx<= k%0 k2%3) 1 0)])
                     (case cb%6
                       [(0) (main:S3Fast.lookupT k%0 r%5)]
                       [else (main:S3Fast.lookupT k%0 l%4)])))]
                [else
                 (let ([k2%7 ((record-accessor
                                (%rtd
                                  "main:S3Fast.Leaf%rtd%36a21500b557a744"
                                  main:S3Fast.Leaf%rtd
                                  2)
                                0)
                               cb%2)]
                       [v%8 ((record-accessor
                               (%rtd
                                 "main:S3Fast.Leaf%rtd%36a21500b557a744"
                                 main:S3Fast.Leaf%rtd
                                 2)
                               1)
                              cb%2)])
                   (let ([cb%9 (if (#3%fx= k%0 k2%7) 1 0)])
                     (case cb%9 [(0) 0] [else v%8])))]))))))
  (define main:S3Fast.insertT
    (lambda (k%0 e%1 t%2)
      (let ([cb%3 (whnf t%2)])
        (if (fixnum? cb%3)
            (let ([r%21 ((record-constructor
                           (%rtd
                             "main:S3Fast.Leaf%rtd%36a21500b557a744"
                             main:S3Fast.Leaf%rtd
                             2))
                          k%0
                          e%1)])
              r%21)
            (let ([%r (record-rtd cb%3)])
              (cond
                [(eq? %r
                      (%rtd
                        "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                        main:S3Fast.Node%rtd
                        3))
                 (let ([k2%4 ((record-accessor
                                (%rtd
                                  "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                  main:S3Fast.Node%rtd
                                  3)
                                0)
                               cb%3)]
                       [l%5 ((record-accessor
                               (%rtd
                                 "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                 main:S3Fast.Node%rtd
                                 3)
                               1)
                              cb%3)]
                       [r%6 ((record-accessor
                               (%rtd
                                 "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                 main:S3Fast.Node%rtd
                                 3)
                               2)
                              cb%3)])
                   (let ([cb%7 (if (#3%fx<= k%0 k2%4) 1 0)])
                     (case cb%7
                       [(0)
                        (let ([r2%9 (main:S3Fast.insertT k%0 e%1 r%6)])
                          (let ([r%15 ((record-constructor
                                         (%rtd
                                           "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                           main:S3Fast.Node%rtd
                                           3))
                                        k2%4
                                        l%5
                                        r2%9)])
                            r%15))]
                       [else
                        (let ([l2%8 (main:S3Fast.insertT k%0 e%1 l%5)])
                          (let ([r%14 ((record-constructor
                                         (%rtd
                                           "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                           main:S3Fast.Node%rtd
                                           3))
                                        k2%4
                                        l2%8
                                        r%6)])
                            r%14))])))]
                [else
                 (let ([k2%10 ((record-accessor
                                 (%rtd
                                   "main:S3Fast.Leaf%rtd%36a21500b557a744"
                                   main:S3Fast.Leaf%rtd
                                   2)
                                 0)
                                cb%3)]
                       [v%11 ((record-accessor
                                (%rtd
                                  "main:S3Fast.Leaf%rtd%36a21500b557a744"
                                  main:S3Fast.Leaf%rtd
                                  2)
                                1)
                               cb%3)])
                   (let ([cb%12 (if (#3%fx< k%0 k2%10) 1 0)])
                     (case cb%12
                       [(0)
                        (let ([cb%13 (if (#3%fx> k%0 k2%10) 1 0)])
                          (case cb%13
                            [(0)
                             (let ([r%20 ((record-constructor
                                            (%rtd
                                              "main:S3Fast.Leaf%rtd%36a21500b557a744"
                                              main:S3Fast.Leaf%rtd
                                              2))
                                           k%0
                                           e%1)])
                               r%20)]
                            [else
                             (let ([a%18 ((record-constructor
                                            (%rtd
                                              "main:S3Fast.Leaf%rtd%36a21500b557a744"
                                              main:S3Fast.Leaf%rtd
                                              2))
                                           k%0
                                           e%1)])
                               (let ([r%19 ((record-constructor
                                              (%rtd
                                                "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                                main:S3Fast.Node%rtd
                                                3))
                                             k2%10
                                             t%2
                                             a%18)])
                                 r%19))]))]
                       [else
                        (let ([a%16 ((record-constructor
                                       (%rtd
                                         "main:S3Fast.Leaf%rtd%36a21500b557a744"
                                         main:S3Fast.Leaf%rtd
                                         2))
                                      k%0
                                      e%1)])
                          (let ([r%17 ((record-constructor
                                         (%rtd
                                           "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                           main:S3Fast.Node%rtd
                                           3))
                                        k%0
                                        a%16
                                        t%2)])
                            r%17))])))]))))))
  (define main:S3Fast.tjBuild
    (lambda (arr%0 j%1 cnt%2 t%3)
      (let ([cb%4 (if (#3%fx= j%1 cnt%2) 1 0)])
        (case cb%4
          [(0)
           (let ([t2%5 (let ([a%7 (#3%bytevector-s64-native-ref
                                    arr%0
                                    (#3%fx* j%1 8))])
                         (main:S3Fast.insertT a%7 j%1 t%3))])
             (let ([a%8 (#3%fx+/wraparound j%1 1)])
               (main:S3Fast.tjBuild arr%0 a%8 cnt%2 t2%5)))]
          [else (let ([y%6 (whnf t%3)]) y%6)]))))
  (define main:S3Fast.tjNew
    (lambda (arr%0 cnt%1)
      (let ([a%2 2]) (main:S3Fast.tjBuild arr%0 0 cnt%1 a%2))))
  (define main:S3Fast.insRound
    (lambda (arr%0 j%1 end%2 b%3 mask%4 t%5)
      (let ([cb%6 (if (#3%fx= j%1 end%2) 1 0)])
        (case cb%6
          [(0)
           (let ([t2%7 (let ([a%10 (let ([a%9 (#3%fxlogand
                                                j%1
                                                mask%4)])
                                     (#3%bytevector-s64-native-ref
                                       arr%0
                                       (#3%fx* a%9 8)))])
                         (let ([a%11 (#3%fx-/wraparound j%1 b%3)])
                           (main:S3Fast.insertT a%10 a%11 t%5)))])
             (let ([a%12 (#3%fx+/wraparound j%1 1)])
               (main:S3Fast.insRound arr%0 a%12 end%2 b%3 mask%4 t2%7)))]
          [else (let ([y%8 (whnf t%5)]) y%8)]))))
  (define main:S3Fast.walk
    (lambda (t%0 p%1)
      (let ([cb%2 (whnf t%0)])
        (if (fixnum? cb%2)
            0
            (let ([%r (record-rtd cb%2)])
              (cond
                [(eq? %r
                      (%rtd
                        "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                        main:S3Fast.Node%rtd
                        3))
                 (let ([k2%3 ((record-accessor
                                (%rtd
                                  "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                  main:S3Fast.Node%rtd
                                  3)
                                0)
                               cb%2)]
                       [l%4 ((record-accessor
                               (%rtd
                                 "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                 main:S3Fast.Node%rtd
                                 3)
                               1)
                              cb%2)]
                       [r%5 ((record-accessor
                               (%rtd
                                 "main:S3Fast.Node%rtd%aae00cd575ae9a66"
                                 main:S3Fast.Node%rtd
                                 3)
                               2)
                              cb%2)])
                   (let ([a%11 (let ([a%10 (let ([a%9 (let ([a%8 (#3%fx*/wraparound
                                                                   p%1
                                                                   2)])
                                                        (#3%fx+/wraparound
                                                          a%8
                                                          1))])
                                             (#3%fxlogand a%9 1048575))])
                                 (main:S3Fast.walk l%4 a%10))])
                     (let ([a%15 (let ([a%14 (let ([a%13 (let ([a%12 (#3%fx*/wraparound
                                                                       p%1
                                                                       2)])
                                                           (#3%fx+/wraparound
                                                             a%12
                                                             2))])
                                               (#3%fxlogand
                                                 a%13
                                                 1048575))])
                                   (main:S3Fast.walk r%5 a%14))])
                       (#3%fx+/wraparound a%11 a%15))))]
                [else
                 (let ([k2%6 ((record-accessor
                                (%rtd
                                  "main:S3Fast.Leaf%rtd%36a21500b557a744"
                                  main:S3Fast.Leaf%rtd
                                  2)
                                0)
                               cb%2)]
                       [v%7 ((record-accessor
                               (%rtd
                                 "main:S3Fast.Leaf%rtd%36a21500b557a744"
                                 main:S3Fast.Leaf%rtd
                                 2)
                               1)
                              cb%2)])
                   (#3%fxlogxor v%7 p%1))]))))))
  (define main:S3Fast.knightsA
    (lambda (n%0 i%1 arr%2 mask%3 s%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([t%7 (let ([a%73 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%73 8)))])
           (let ([yn%8 (if (#3%fx< s%4 0) 1 0)])
             (let ([c0%9 (let ([a%74 (if (#3%fx< t%7 0) 1 0)])
                           (let ([a%75 (#3%fxlognot yn%8)])
                             (#3%fxlogand a%74 a%75)))])
               (let ([c1%10 (let ([a%76 (if (#3%fx> t%7 0) 1 0)])
                              (#3%fxlogand a%76 yn%8))])
                 (let ([q%11 (let ([a%79 (let ([a%78 (let ([a%77 (#3%fx-/wraparound
                                                                   c0%9
                                                                   c1%10)])
                                                       (#3%fx+/wraparound
                                                         t%7
                                                         a%77))])
                                           (#3%fxquotient a%78 s%4))])
                               (let ([a%80 (#3%fxlogior c0%9 c1%10)])
                                 (#3%fx-/wraparound a%79 a%80)))])
                   (let ([r%12 (#3%fxremainder t%7 s%4)])
                     (let ([sm%13 (let ([a%83 (let ([a%81 (#3%fxlogior
                                                            c0%9
                                                            c1%10)])
                                                (let ([a%82 (if (#3%fx=
                                                                  r%12
                                                                  0)
                                                                0
                                                                1)])
                                                  (#3%fxlogand
                                                    a%81
                                                    a%82)))])
                                    (#3%fx-/wraparound 0 a%83))])
                       (let ([m%14 (let ([a%84 (#3%fxlogand sm%13 s%4)])
                                     (#3%fx+/wraparound r%12 a%84))])
                         (let ([x%15 (#3%fx+/wraparound q%11 1)])
                           (let ([y%16 (#3%fx+/wraparound m%14 1)])
                             (let ([k1%23 (let ([x2%17 (#3%fx-/wraparound
                                                         x%15
                                                         1)])
                                            (let ([y2%18 (#3%fx-/wraparound
                                                           y%16
                                                           2)])
                                              (let ([cb%19 (if (#3%fx>=
                                                                 x2%17
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%19
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%20 (if (#3%fx<=
                                                                      x2%17
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%20
                                                       [(0) 0]
                                                       [else
                                                        (let ([cb%21 (if (#3%fx>=
                                                                           y2%18
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%21
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%22 (if (#3%fx<=
                                                                                y2%18
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%22
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([a%87 (let ([a%86 (let ([a%85 (#3%fx-/wraparound
                                                                                                        x2%17
                                                                                                        1)])
                                                                                            (#3%fx*/wraparound
                                                                                              a%85
                                                                                              s%4))])
                                                                                (#3%fx+/wraparound
                                                                                  a%86
                                                                                  y2%18))])
                                                                    (main:S3Fast.notElemI
                                                                      a%87
                                                                      main:S3Fast.visited))]))]))]))]))))])
                               (let ([k2%30 (let ([x2%24 (#3%fx+/wraparound
                                                           x%15
                                                           1)])
                                              (let ([y2%25 (#3%fx-/wraparound
                                                             y%16
                                                             2)])
                                                (let ([cb%26 (if (#3%fx>=
                                                                   x2%24
                                                                   1)
                                                                 1
                                                                 0)])
                                                  (case cb%26
                                                    [(0) 0]
                                                    [else
                                                     (let ([cb%27 (if (#3%fx<=
                                                                        x2%24
                                                                        s%4)
                                                                      1
                                                                      0)])
                                                       (case cb%27
                                                         [(0) 0]
                                                         [else
                                                          (let ([cb%28 (if (#3%fx>=
                                                                             y2%25
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%28
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%29 (if (#3%fx<=
                                                                                  y2%25
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%29
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([a%90 (let ([a%89 (let ([a%88 (#3%fx-/wraparound
                                                                                                          x2%24
                                                                                                          1)])
                                                                                              (#3%fx*/wraparound
                                                                                                a%88
                                                                                                s%4))])
                                                                                  (#3%fx+/wraparound
                                                                                    a%89
                                                                                    y2%25))])
                                                                      (main:S3Fast.notElemI
                                                                        a%90
                                                                        main:S3Fast.visited))]))]))]))]))))])
                                 (let ([k3%37 (let ([x2%31 (#3%fx-/wraparound
                                                             x%15
                                                             1)])
                                                (let ([y2%32 (#3%fx+/wraparound
                                                               y%16
                                                               2)])
                                                  (let ([cb%33 (if (#3%fx>=
                                                                     x2%31
                                                                     1)
                                                                   1
                                                                   0)])
                                                    (case cb%33
                                                      [(0) 0]
                                                      [else
                                                       (let ([cb%34 (if (#3%fx<=
                                                                          x2%31
                                                                          s%4)
                                                                        1
                                                                        0)])
                                                         (case cb%34
                                                           [(0) 0]
                                                           [else
                                                            (let ([cb%35 (if (#3%fx>=
                                                                               y2%32
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%35
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%36 (if (#3%fx<=
                                                                                    y2%32
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%36
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([a%93 (let ([a%92 (let ([a%91 (#3%fx-/wraparound
                                                                                                            x2%31
                                                                                                            1)])
                                                                                                (#3%fx*/wraparound
                                                                                                  a%91
                                                                                                  s%4))])
                                                                                    (#3%fx+/wraparound
                                                                                      a%92
                                                                                      y2%32))])
                                                                        (main:S3Fast.notElemI
                                                                          a%93
                                                                          main:S3Fast.visited))]))]))]))]))))])
                                   (let ([k4%44 (let ([x2%38 (#3%fx+/wraparound
                                                               x%15
                                                               1)])
                                                  (let ([y2%39 (#3%fx+/wraparound
                                                                 y%16
                                                                 2)])
                                                    (let ([cb%40 (if (#3%fx>=
                                                                       x2%38
                                                                       1)
                                                                     1
                                                                     0)])
                                                      (case cb%40
                                                        [(0) 0]
                                                        [else
                                                         (let ([cb%41 (if (#3%fx<=
                                                                            x2%38
                                                                            s%4)
                                                                          1
                                                                          0)])
                                                           (case cb%41
                                                             [(0) 0]
                                                             [else
                                                              (let ([cb%42 (if (#3%fx>=
                                                                                 y2%39
                                                                                 1)
                                                                               1
                                                                               0)])
                                                                (case cb%42
                                                                  [(0) 0]
                                                                  [else
                                                                   (let ([cb%43 (if (#3%fx<=
                                                                                      y2%39
                                                                                      s%4)
                                                                                    1
                                                                                    0)])
                                                                     (case cb%43
                                                                       [(0)
                                                                        0]
                                                                       [else
                                                                        (let ([a%96 (let ([a%95 (let ([a%94 (#3%fx-/wraparound
                                                                                                              x2%38
                                                                                                              1)])
                                                                                                  (#3%fx*/wraparound
                                                                                                    a%94
                                                                                                    s%4))])
                                                                                      (#3%fx+/wraparound
                                                                                        a%95
                                                                                        y2%39))])
                                                                          (main:S3Fast.notElemI
                                                                            a%96
                                                                            main:S3Fast.visited))]))]))]))]))))])
                                     (let ([k5%51 (let ([x2%45 (#3%fx-/wraparound
                                                                 x%15
                                                                 2)])
                                                    (let ([y2%46 (#3%fx-/wraparound
                                                                   y%16
                                                                   1)])
                                                      (let ([cb%47 (if (#3%fx>=
                                                                         x2%45
                                                                         1)
                                                                       1
                                                                       0)])
                                                        (case cb%47
                                                          [(0) 0]
                                                          [else
                                                           (let ([cb%48 (if (#3%fx<=
                                                                              x2%45
                                                                              s%4)
                                                                            1
                                                                            0)])
                                                             (case cb%48
                                                               [(0) 0]
                                                               [else
                                                                (let ([cb%49 (if (#3%fx>=
                                                                                   y2%46
                                                                                   1)
                                                                                 1
                                                                                 0)])
                                                                  (case cb%49
                                                                    [(0) 0]
                                                                    [else
                                                                     (let ([cb%50 (if (#3%fx<=
                                                                                        y2%46
                                                                                        s%4)
                                                                                      1
                                                                                      0)])
                                                                       (case cb%50
                                                                         [(0)
                                                                          0]
                                                                         [else
                                                                          (let ([a%99 (let ([a%98 (let ([a%97 (#3%fx-/wraparound
                                                                                                                x2%45
                                                                                                                1)])
                                                                                                    (#3%fx*/wraparound
                                                                                                      a%97
                                                                                                      s%4))])
                                                                                        (#3%fx+/wraparound
                                                                                          a%98
                                                                                          y2%46))])
                                                                            (main:S3Fast.notElemI
                                                                              a%99
                                                                              main:S3Fast.visited))]))]))]))]))))])
                                       (let ([k6%58 (let ([x2%52 (#3%fx-/wraparound
                                                                   x%15
                                                                   2)])
                                                      (let ([y2%53 (#3%fx+/wraparound
                                                                     y%16
                                                                     1)])
                                                        (let ([cb%54 (if (#3%fx>=
                                                                           x2%52
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%54
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%55 (if (#3%fx<=
                                                                                x2%52
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%55
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([cb%56 (if (#3%fx>=
                                                                                     y2%53
                                                                                     1)
                                                                                   1
                                                                                   0)])
                                                                    (case cb%56
                                                                      [(0)
                                                                       0]
                                                                      [else
                                                                       (let ([cb%57 (if (#3%fx<=
                                                                                          y2%53
                                                                                          s%4)
                                                                                        1
                                                                                        0)])
                                                                         (case cb%57
                                                                           [(0)
                                                                            0]
                                                                           [else
                                                                            (let ([a%102 (let ([a%101 (let ([a%100 (#3%fx-/wraparound
                                                                                                                     x2%52
                                                                                                                     1)])
                                                                                                        (#3%fx*/wraparound
                                                                                                          a%100
                                                                                                          s%4))])
                                                                                           (#3%fx+/wraparound
                                                                                             a%101
                                                                                             y2%53))])
                                                                              (main:S3Fast.notElemI
                                                                                a%102
                                                                                main:S3Fast.visited))]))]))]))]))))])
                                         (let ([k7%65 (let ([x2%59 (#3%fx+/wraparound
                                                                     x%15
                                                                     2)])
                                                        (let ([y2%60 (#3%fx-/wraparound
                                                                       y%16
                                                                       1)])
                                                          (let ([cb%61 (if (#3%fx>=
                                                                             x2%59
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%61
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%62 (if (#3%fx<=
                                                                                  x2%59
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%62
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([cb%63 (if (#3%fx>=
                                                                                       y2%60
                                                                                       1)
                                                                                     1
                                                                                     0)])
                                                                      (case cb%63
                                                                        [(0)
                                                                         0]
                                                                        [else
                                                                         (let ([cb%64 (if (#3%fx<=
                                                                                            y2%60
                                                                                            s%4)
                                                                                          1
                                                                                          0)])
                                                                           (case cb%64
                                                                             [(0)
                                                                              0]
                                                                             [else
                                                                              (let ([a%105 (let ([a%104 (let ([a%103 (#3%fx-/wraparound
                                                                                                                       x2%59
                                                                                                                       1)])
                                                                                                          (#3%fx*/wraparound
                                                                                                            a%103
                                                                                                            s%4))])
                                                                                             (#3%fx+/wraparound
                                                                                               a%104
                                                                                               y2%60))])
                                                                                (main:S3Fast.notElemI
                                                                                  a%105
                                                                                  main:S3Fast.visited))]))]))]))]))))])
                                           (let ([k8%72 (let ([x2%66 (#3%fx+/wraparound
                                                                       x%15
                                                                       2)])
                                                          (let ([y2%67 (#3%fx+/wraparound
                                                                         y%16
                                                                         1)])
                                                            (let ([cb%68 (if (#3%fx>=
                                                                               x2%66
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%68
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%69 (if (#3%fx<=
                                                                                    x2%66
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%69
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([cb%70 (if (#3%fx>=
                                                                                         y2%67
                                                                                         1)
                                                                                       1
                                                                                       0)])
                                                                        (case cb%70
                                                                          [(0)
                                                                           0]
                                                                          [else
                                                                           (let ([cb%71 (if (#3%fx<=
                                                                                              y2%67
                                                                                              s%4)
                                                                                            1
                                                                                            0)])
                                                                             (case cb%71
                                                                               [(0)
                                                                                0]
                                                                               [else
                                                                                (let ([a%108 (let ([a%107 (let ([a%106 (#3%fx-/wraparound
                                                                                                                         x2%66
                                                                                                                         1)])
                                                                                                            (#3%fx*/wraparound
                                                                                                              a%106
                                                                                                              s%4))])
                                                                                               (#3%fx+/wraparound
                                                                                                 a%107
                                                                                                 y2%67))])
                                                                                  (main:S3Fast.notElemI
                                                                                    a%108
                                                                                    main:S3Fast.visited))]))]))]))]))))])
                                             (let ([a%109 (#3%fx-/wraparound
                                                            n%0
                                                            1)])
                                               (let ([a%110 (#3%fx+/wraparound
                                                              i%1
                                                              1)])
                                                 (let ([a%118 (let ([a%117 (let ([a%116 (let ([a%115 (let ([a%114 (let ([a%113 (let ([a%112 (let ([a%111 (#3%fx+/wraparound
                                                                                                                                                           k1%23
                                                                                                                                                           k2%30)])
                                                                                                                                              (#3%fx+/wraparound
                                                                                                                                                a%111
                                                                                                                                                k3%37))])
                                                                                                                                 (#3%fx+/wraparound
                                                                                                                                   a%112
                                                                                                                                   k4%44))])
                                                                                                                    (#3%fx+/wraparound
                                                                                                                      a%113
                                                                                                                      k5%51))])
                                                                                                       (#3%fx+/wraparound
                                                                                                         a%114
                                                                                                         k6%58))])
                                                                                          (#3%fx+/wraparound
                                                                                            a%115
                                                                                            k7%65))])
                                                                             (#3%fx+/wraparound
                                                                               a%116
                                                                               k8%72))])
                                                                (#3%fx+/wraparound
                                                                  acc%5
                                                                  a%117))])
                                                   (main:S3Fast.knightsA a%109 a%110 arr%2
                                                     mask%3 s%4
                                                     a%118))))))))))))))))))))))])))
  (define main:S3Fast.knightsB
    (lambda (n%0 i%1 arr%2 mask%3 s%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([t%7 (let ([a%73 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%73 8)))])
           (let ([yn%8 (if (#3%fx< s%4 0) 1 0)])
             (let ([c0%9 (let ([a%74 (if (#3%fx< t%7 0) 1 0)])
                           (let ([a%75 (#3%fxlognot yn%8)])
                             (#3%fxlogand a%74 a%75)))])
               (let ([c1%10 (let ([a%76 (if (#3%fx> t%7 0) 1 0)])
                              (#3%fxlogand a%76 yn%8))])
                 (let ([q%11 (let ([a%79 (let ([a%78 (let ([a%77 (#3%fx-/wraparound
                                                                   c0%9
                                                                   c1%10)])
                                                       (#3%fx+/wraparound
                                                         t%7
                                                         a%77))])
                                           (#3%fxquotient a%78 s%4))])
                               (let ([a%80 (#3%fxlogior c0%9 c1%10)])
                                 (#3%fx-/wraparound a%79 a%80)))])
                   (let ([r%12 (#3%fxremainder t%7 s%4)])
                     (let ([sm%13 (let ([a%83 (let ([a%81 (#3%fxlogior
                                                            c0%9
                                                            c1%10)])
                                                (let ([a%82 (if (#3%fx=
                                                                  r%12
                                                                  0)
                                                                0
                                                                1)])
                                                  (#3%fxlogand
                                                    a%81
                                                    a%82)))])
                                    (#3%fx-/wraparound 0 a%83))])
                       (let ([m%14 (let ([a%84 (#3%fxlogand sm%13 s%4)])
                                     (#3%fx+/wraparound r%12 a%84))])
                         (let ([x%15 (#3%fx+/wraparound q%11 1)])
                           (let ([y%16 (#3%fx+/wraparound m%14 1)])
                             (let ([k1%23 (let ([x2%17 (#3%fx-/wraparound
                                                         x%15
                                                         1)])
                                            (let ([y2%18 (#3%fx-/wraparound
                                                           y%16
                                                           2)])
                                              (let ([cb%19 (if (#3%fx>=
                                                                 x2%17
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%19
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%20 (if (#3%fx<=
                                                                      x2%17
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%20
                                                       [(0) 0]
                                                       [else
                                                        (let ([cb%21 (if (#3%fx>=
                                                                           y2%18
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%21
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%22 (if (#3%fx<=
                                                                                y2%18
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%22
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([a%87 (let ([a%86 (let ([a%85 (#3%fx-/wraparound
                                                                                                        x2%17
                                                                                                        1)])
                                                                                            (#3%fx*/wraparound
                                                                                              a%85
                                                                                              s%4))])
                                                                                (#3%fx+/wraparound
                                                                                  a%86
                                                                                  y2%18))])
                                                                    (main:S3Fast.notElemI
                                                                      a%87
                                                                      main:S3Fast.visited))]))]))]))]))))])
                               (let ([k2%30 (let ([x2%24 (#3%fx+/wraparound
                                                           x%15
                                                           1)])
                                              (let ([y2%25 (#3%fx-/wraparound
                                                             y%16
                                                             2)])
                                                (let ([cb%26 (if (#3%fx>=
                                                                   x2%24
                                                                   1)
                                                                 1
                                                                 0)])
                                                  (case cb%26
                                                    [(0) 0]
                                                    [else
                                                     (let ([cb%27 (if (#3%fx<=
                                                                        x2%24
                                                                        s%4)
                                                                      1
                                                                      0)])
                                                       (case cb%27
                                                         [(0) 0]
                                                         [else
                                                          (let ([cb%28 (if (#3%fx>=
                                                                             y2%25
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%28
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%29 (if (#3%fx<=
                                                                                  y2%25
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%29
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([a%90 (let ([a%89 (let ([a%88 (#3%fx-/wraparound
                                                                                                          x2%24
                                                                                                          1)])
                                                                                              (#3%fx*/wraparound
                                                                                                a%88
                                                                                                s%4))])
                                                                                  (#3%fx+/wraparound
                                                                                    a%89
                                                                                    y2%25))])
                                                                      (main:S3Fast.notElemI
                                                                        a%90
                                                                        main:S3Fast.visited))]))]))]))]))))])
                                 (let ([k3%37 (let ([x2%31 (#3%fx-/wraparound
                                                             x%15
                                                             1)])
                                                (let ([y2%32 (#3%fx+/wraparound
                                                               y%16
                                                               2)])
                                                  (let ([cb%33 (if (#3%fx>=
                                                                     x2%31
                                                                     1)
                                                                   1
                                                                   0)])
                                                    (case cb%33
                                                      [(0) 0]
                                                      [else
                                                       (let ([cb%34 (if (#3%fx<=
                                                                          x2%31
                                                                          s%4)
                                                                        1
                                                                        0)])
                                                         (case cb%34
                                                           [(0) 0]
                                                           [else
                                                            (let ([cb%35 (if (#3%fx>=
                                                                               y2%32
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%35
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%36 (if (#3%fx<=
                                                                                    y2%32
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%36
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([a%93 (let ([a%92 (let ([a%91 (#3%fx-/wraparound
                                                                                                            x2%31
                                                                                                            1)])
                                                                                                (#3%fx*/wraparound
                                                                                                  a%91
                                                                                                  s%4))])
                                                                                    (#3%fx+/wraparound
                                                                                      a%92
                                                                                      y2%32))])
                                                                        (main:S3Fast.notElemI
                                                                          a%93
                                                                          main:S3Fast.visited))]))]))]))]))))])
                                   (let ([k4%44 (let ([x2%38 (#3%fx+/wraparound
                                                               x%15
                                                               1)])
                                                  (let ([y2%39 (#3%fx+/wraparound
                                                                 y%16
                                                                 2)])
                                                    (let ([cb%40 (if (#3%fx>=
                                                                       x2%38
                                                                       1)
                                                                     1
                                                                     0)])
                                                      (case cb%40
                                                        [(0) 0]
                                                        [else
                                                         (let ([cb%41 (if (#3%fx<=
                                                                            x2%38
                                                                            s%4)
                                                                          1
                                                                          0)])
                                                           (case cb%41
                                                             [(0) 0]
                                                             [else
                                                              (let ([cb%42 (if (#3%fx>=
                                                                                 y2%39
                                                                                 1)
                                                                               1
                                                                               0)])
                                                                (case cb%42
                                                                  [(0) 0]
                                                                  [else
                                                                   (let ([cb%43 (if (#3%fx<=
                                                                                      y2%39
                                                                                      s%4)
                                                                                    1
                                                                                    0)])
                                                                     (case cb%43
                                                                       [(0)
                                                                        0]
                                                                       [else
                                                                        (let ([a%96 (let ([a%95 (let ([a%94 (#3%fx-/wraparound
                                                                                                              x2%38
                                                                                                              1)])
                                                                                                  (#3%fx*/wraparound
                                                                                                    a%94
                                                                                                    s%4))])
                                                                                      (#3%fx+/wraparound
                                                                                        a%95
                                                                                        y2%39))])
                                                                          (main:S3Fast.notElemI
                                                                            a%96
                                                                            main:S3Fast.visited))]))]))]))]))))])
                                     (let ([k5%51 (let ([x2%45 (#3%fx-/wraparound
                                                                 x%15
                                                                 2)])
                                                    (let ([y2%46 (#3%fx-/wraparound
                                                                   y%16
                                                                   1)])
                                                      (let ([cb%47 (if (#3%fx>=
                                                                         x2%45
                                                                         1)
                                                                       1
                                                                       0)])
                                                        (case cb%47
                                                          [(0) 0]
                                                          [else
                                                           (let ([cb%48 (if (#3%fx<=
                                                                              x2%45
                                                                              s%4)
                                                                            1
                                                                            0)])
                                                             (case cb%48
                                                               [(0) 0]
                                                               [else
                                                                (let ([cb%49 (if (#3%fx>=
                                                                                   y2%46
                                                                                   1)
                                                                                 1
                                                                                 0)])
                                                                  (case cb%49
                                                                    [(0) 0]
                                                                    [else
                                                                     (let ([cb%50 (if (#3%fx<=
                                                                                        y2%46
                                                                                        s%4)
                                                                                      1
                                                                                      0)])
                                                                       (case cb%50
                                                                         [(0)
                                                                          0]
                                                                         [else
                                                                          (let ([a%99 (let ([a%98 (let ([a%97 (#3%fx-/wraparound
                                                                                                                x2%45
                                                                                                                1)])
                                                                                                    (#3%fx*/wraparound
                                                                                                      a%97
                                                                                                      s%4))])
                                                                                        (#3%fx+/wraparound
                                                                                          a%98
                                                                                          y2%46))])
                                                                            (main:S3Fast.notElemI
                                                                              a%99
                                                                              main:S3Fast.visited))]))]))]))]))))])
                                       (let ([k6%58 (let ([x2%52 (#3%fx-/wraparound
                                                                   x%15
                                                                   2)])
                                                      (let ([y2%53 (#3%fx+/wraparound
                                                                     y%16
                                                                     1)])
                                                        (let ([cb%54 (if (#3%fx>=
                                                                           x2%52
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%54
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%55 (if (#3%fx<=
                                                                                x2%52
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%55
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([cb%56 (if (#3%fx>=
                                                                                     y2%53
                                                                                     1)
                                                                                   1
                                                                                   0)])
                                                                    (case cb%56
                                                                      [(0)
                                                                       0]
                                                                      [else
                                                                       (let ([cb%57 (if (#3%fx<=
                                                                                          y2%53
                                                                                          s%4)
                                                                                        1
                                                                                        0)])
                                                                         (case cb%57
                                                                           [(0)
                                                                            0]
                                                                           [else
                                                                            (let ([a%102 (let ([a%101 (let ([a%100 (#3%fx-/wraparound
                                                                                                                     x2%52
                                                                                                                     1)])
                                                                                                        (#3%fx*/wraparound
                                                                                                          a%100
                                                                                                          s%4))])
                                                                                           (#3%fx+/wraparound
                                                                                             a%101
                                                                                             y2%53))])
                                                                              (main:S3Fast.notElemI
                                                                                a%102
                                                                                main:S3Fast.visited))]))]))]))]))))])
                                         (let ([k7%65 (let ([x2%59 (#3%fx+/wraparound
                                                                     x%15
                                                                     2)])
                                                        (let ([y2%60 (#3%fx-/wraparound
                                                                       y%16
                                                                       1)])
                                                          (let ([cb%61 (if (#3%fx>=
                                                                             x2%59
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%61
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%62 (if (#3%fx<=
                                                                                  x2%59
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%62
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([cb%63 (if (#3%fx>=
                                                                                       y2%60
                                                                                       1)
                                                                                     1
                                                                                     0)])
                                                                      (case cb%63
                                                                        [(0)
                                                                         0]
                                                                        [else
                                                                         (let ([cb%64 (if (#3%fx<=
                                                                                            y2%60
                                                                                            s%4)
                                                                                          1
                                                                                          0)])
                                                                           (case cb%64
                                                                             [(0)
                                                                              0]
                                                                             [else
                                                                              (let ([a%105 (let ([a%104 (let ([a%103 (#3%fx-/wraparound
                                                                                                                       x2%59
                                                                                                                       1)])
                                                                                                          (#3%fx*/wraparound
                                                                                                            a%103
                                                                                                            s%4))])
                                                                                             (#3%fx+/wraparound
                                                                                               a%104
                                                                                               y2%60))])
                                                                                (main:S3Fast.notElemI
                                                                                  a%105
                                                                                  main:S3Fast.visited))]))]))]))]))))])
                                           (let ([k8%72 (let ([x2%66 (#3%fx+/wraparound
                                                                       x%15
                                                                       2)])
                                                          (let ([y2%67 (#3%fx+/wraparound
                                                                         y%16
                                                                         1)])
                                                            (let ([cb%68 (if (#3%fx>=
                                                                               x2%66
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%68
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%69 (if (#3%fx<=
                                                                                    x2%66
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%69
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([cb%70 (if (#3%fx>=
                                                                                         y2%67
                                                                                         1)
                                                                                       1
                                                                                       0)])
                                                                        (case cb%70
                                                                          [(0)
                                                                           0]
                                                                          [else
                                                                           (let ([cb%71 (if (#3%fx<=
                                                                                              y2%67
                                                                                              s%4)
                                                                                            1
                                                                                            0)])
                                                                             (case cb%71
                                                                               [(0)
                                                                                0]
                                                                               [else
                                                                                (let ([a%108 (let ([a%107 (let ([a%106 (#3%fx-/wraparound
                                                                                                                         x2%66
                                                                                                                         1)])
                                                                                                            (#3%fx*/wraparound
                                                                                                              a%106
                                                                                                              s%4))])
                                                                                               (#3%fx+/wraparound
                                                                                                 a%107
                                                                                                 y2%67))])
                                                                                  (main:S3Fast.notElemI
                                                                                    a%108
                                                                                    main:S3Fast.visited))]))]))]))]))))])
                                             (let ([a%109 (#3%fx-/wraparound
                                                            n%0
                                                            1)])
                                               (let ([a%110 (#3%fx+/wraparound
                                                              i%1
                                                              1)])
                                                 (let ([a%118 (let ([a%117 (let ([a%116 (let ([a%115 (let ([a%114 (let ([a%113 (let ([a%112 (let ([a%111 (#3%fx+/wraparound
                                                                                                                                                           k1%23
                                                                                                                                                           k2%30)])
                                                                                                                                              (#3%fx+/wraparound
                                                                                                                                                a%111
                                                                                                                                                k3%37))])
                                                                                                                                 (#3%fx+/wraparound
                                                                                                                                   a%112
                                                                                                                                   k4%44))])
                                                                                                                    (#3%fx+/wraparound
                                                                                                                      a%113
                                                                                                                      k5%51))])
                                                                                                       (#3%fx+/wraparound
                                                                                                         a%114
                                                                                                         k6%58))])
                                                                                          (#3%fx+/wraparound
                                                                                            a%115
                                                                                            k7%65))])
                                                                             (#3%fx+/wraparound
                                                                               a%116
                                                                               k8%72))])
                                                                (#3%fx+/wraparound
                                                                  acc%5
                                                                  a%117))])
                                                   (main:S3Fast.knightsB a%109 a%110 arr%2
                                                     mask%3 s%4
                                                     a%118))))))))))))))))))))))])))
  (define main:S3Fast.knightsC
    (lambda (n%0 i%1 arr%2 mask%3 s%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([t%7 (let ([a%73 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%73 8)))])
           (let ([yn%8 (if (#3%fx< s%4 0) 1 0)])
             (let ([c0%9 (let ([a%74 (if (#3%fx< t%7 0) 1 0)])
                           (let ([a%75 (#3%fxlognot yn%8)])
                             (#3%fxlogand a%74 a%75)))])
               (let ([c1%10 (let ([a%76 (if (#3%fx> t%7 0) 1 0)])
                              (#3%fxlogand a%76 yn%8))])
                 (let ([q%11 (let ([a%79 (let ([a%78 (let ([a%77 (#3%fx-/wraparound
                                                                   c0%9
                                                                   c1%10)])
                                                       (#3%fx+/wraparound
                                                         t%7
                                                         a%77))])
                                           (#3%fxquotient a%78 s%4))])
                               (let ([a%80 (#3%fxlogior c0%9 c1%10)])
                                 (#3%fx-/wraparound a%79 a%80)))])
                   (let ([r%12 (#3%fxremainder t%7 s%4)])
                     (let ([sm%13 (let ([a%83 (let ([a%81 (#3%fxlogior
                                                            c0%9
                                                            c1%10)])
                                                (let ([a%82 (if (#3%fx=
                                                                  r%12
                                                                  0)
                                                                0
                                                                1)])
                                                  (#3%fxlogand
                                                    a%81
                                                    a%82)))])
                                    (#3%fx-/wraparound 0 a%83))])
                       (let ([m%14 (let ([a%84 (#3%fxlogand sm%13 s%4)])
                                     (#3%fx+/wraparound r%12 a%84))])
                         (let ([x%15 (#3%fx+/wraparound q%11 1)])
                           (let ([y%16 (#3%fx+/wraparound m%14 1)])
                             (let ([k1%23 (let ([x2%17 (#3%fx-/wraparound
                                                         x%15
                                                         1)])
                                            (let ([y2%18 (#3%fx-/wraparound
                                                           y%16
                                                           2)])
                                              (let ([cb%19 (if (#3%fx>=
                                                                 x2%17
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%19
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%20 (if (#3%fx<=
                                                                      x2%17
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%20
                                                       [(0) 0]
                                                       [else
                                                        (let ([cb%21 (if (#3%fx>=
                                                                           y2%18
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%21
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%22 (if (#3%fx<=
                                                                                y2%18
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%22
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([a%87 (let ([a%86 (let ([a%85 (#3%fx-/wraparound
                                                                                                        x2%17
                                                                                                        1)])
                                                                                            (#3%fx*/wraparound
                                                                                              a%85
                                                                                              s%4))])
                                                                                (#3%fx+/wraparound
                                                                                  a%86
                                                                                  y2%18))])
                                                                    (main:S3Fast.notElemI
                                                                      a%87
                                                                      main:S3Fast.visited))]))]))]))]))))])
                               (let ([k2%30 (let ([x2%24 (#3%fx+/wraparound
                                                           x%15
                                                           1)])
                                              (let ([y2%25 (#3%fx-/wraparound
                                                             y%16
                                                             2)])
                                                (let ([cb%26 (if (#3%fx>=
                                                                   x2%24
                                                                   1)
                                                                 1
                                                                 0)])
                                                  (case cb%26
                                                    [(0) 0]
                                                    [else
                                                     (let ([cb%27 (if (#3%fx<=
                                                                        x2%24
                                                                        s%4)
                                                                      1
                                                                      0)])
                                                       (case cb%27
                                                         [(0) 0]
                                                         [else
                                                          (let ([cb%28 (if (#3%fx>=
                                                                             y2%25
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%28
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%29 (if (#3%fx<=
                                                                                  y2%25
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%29
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([a%90 (let ([a%89 (let ([a%88 (#3%fx-/wraparound
                                                                                                          x2%24
                                                                                                          1)])
                                                                                              (#3%fx*/wraparound
                                                                                                a%88
                                                                                                s%4))])
                                                                                  (#3%fx+/wraparound
                                                                                    a%89
                                                                                    y2%25))])
                                                                      (main:S3Fast.notElemI
                                                                        a%90
                                                                        main:S3Fast.visited))]))]))]))]))))])
                                 (let ([k3%37 (let ([x2%31 (#3%fx-/wraparound
                                                             x%15
                                                             1)])
                                                (let ([y2%32 (#3%fx+/wraparound
                                                               y%16
                                                               2)])
                                                  (let ([cb%33 (if (#3%fx>=
                                                                     x2%31
                                                                     1)
                                                                   1
                                                                   0)])
                                                    (case cb%33
                                                      [(0) 0]
                                                      [else
                                                       (let ([cb%34 (if (#3%fx<=
                                                                          x2%31
                                                                          s%4)
                                                                        1
                                                                        0)])
                                                         (case cb%34
                                                           [(0) 0]
                                                           [else
                                                            (let ([cb%35 (if (#3%fx>=
                                                                               y2%32
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%35
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%36 (if (#3%fx<=
                                                                                    y2%32
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%36
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([a%93 (let ([a%92 (let ([a%91 (#3%fx-/wraparound
                                                                                                            x2%31
                                                                                                            1)])
                                                                                                (#3%fx*/wraparound
                                                                                                  a%91
                                                                                                  s%4))])
                                                                                    (#3%fx+/wraparound
                                                                                      a%92
                                                                                      y2%32))])
                                                                        (main:S3Fast.notElemI
                                                                          a%93
                                                                          main:S3Fast.visited))]))]))]))]))))])
                                   (let ([k4%44 (let ([x2%38 (#3%fx+/wraparound
                                                               x%15
                                                               1)])
                                                  (let ([y2%39 (#3%fx+/wraparound
                                                                 y%16
                                                                 2)])
                                                    (let ([cb%40 (if (#3%fx>=
                                                                       x2%38
                                                                       1)
                                                                     1
                                                                     0)])
                                                      (case cb%40
                                                        [(0) 0]
                                                        [else
                                                         (let ([cb%41 (if (#3%fx<=
                                                                            x2%38
                                                                            s%4)
                                                                          1
                                                                          0)])
                                                           (case cb%41
                                                             [(0) 0]
                                                             [else
                                                              (let ([cb%42 (if (#3%fx>=
                                                                                 y2%39
                                                                                 1)
                                                                               1
                                                                               0)])
                                                                (case cb%42
                                                                  [(0) 0]
                                                                  [else
                                                                   (let ([cb%43 (if (#3%fx<=
                                                                                      y2%39
                                                                                      s%4)
                                                                                    1
                                                                                    0)])
                                                                     (case cb%43
                                                                       [(0)
                                                                        0]
                                                                       [else
                                                                        (let ([a%96 (let ([a%95 (let ([a%94 (#3%fx-/wraparound
                                                                                                              x2%38
                                                                                                              1)])
                                                                                                  (#3%fx*/wraparound
                                                                                                    a%94
                                                                                                    s%4))])
                                                                                      (#3%fx+/wraparound
                                                                                        a%95
                                                                                        y2%39))])
                                                                          (main:S3Fast.notElemI
                                                                            a%96
                                                                            main:S3Fast.visited))]))]))]))]))))])
                                     (let ([k5%51 (let ([x2%45 (#3%fx-/wraparound
                                                                 x%15
                                                                 2)])
                                                    (let ([y2%46 (#3%fx-/wraparound
                                                                   y%16
                                                                   1)])
                                                      (let ([cb%47 (if (#3%fx>=
                                                                         x2%45
                                                                         1)
                                                                       1
                                                                       0)])
                                                        (case cb%47
                                                          [(0) 0]
                                                          [else
                                                           (let ([cb%48 (if (#3%fx<=
                                                                              x2%45
                                                                              s%4)
                                                                            1
                                                                            0)])
                                                             (case cb%48
                                                               [(0) 0]
                                                               [else
                                                                (let ([cb%49 (if (#3%fx>=
                                                                                   y2%46
                                                                                   1)
                                                                                 1
                                                                                 0)])
                                                                  (case cb%49
                                                                    [(0) 0]
                                                                    [else
                                                                     (let ([cb%50 (if (#3%fx<=
                                                                                        y2%46
                                                                                        s%4)
                                                                                      1
                                                                                      0)])
                                                                       (case cb%50
                                                                         [(0)
                                                                          0]
                                                                         [else
                                                                          (let ([a%99 (let ([a%98 (let ([a%97 (#3%fx-/wraparound
                                                                                                                x2%45
                                                                                                                1)])
                                                                                                    (#3%fx*/wraparound
                                                                                                      a%97
                                                                                                      s%4))])
                                                                                        (#3%fx+/wraparound
                                                                                          a%98
                                                                                          y2%46))])
                                                                            (main:S3Fast.notElemI
                                                                              a%99
                                                                              main:S3Fast.visited))]))]))]))]))))])
                                       (let ([k6%58 (let ([x2%52 (#3%fx-/wraparound
                                                                   x%15
                                                                   2)])
                                                      (let ([y2%53 (#3%fx+/wraparound
                                                                     y%16
                                                                     1)])
                                                        (let ([cb%54 (if (#3%fx>=
                                                                           x2%52
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%54
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%55 (if (#3%fx<=
                                                                                x2%52
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%55
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([cb%56 (if (#3%fx>=
                                                                                     y2%53
                                                                                     1)
                                                                                   1
                                                                                   0)])
                                                                    (case cb%56
                                                                      [(0)
                                                                       0]
                                                                      [else
                                                                       (let ([cb%57 (if (#3%fx<=
                                                                                          y2%53
                                                                                          s%4)
                                                                                        1
                                                                                        0)])
                                                                         (case cb%57
                                                                           [(0)
                                                                            0]
                                                                           [else
                                                                            (let ([a%102 (let ([a%101 (let ([a%100 (#3%fx-/wraparound
                                                                                                                     x2%52
                                                                                                                     1)])
                                                                                                        (#3%fx*/wraparound
                                                                                                          a%100
                                                                                                          s%4))])
                                                                                           (#3%fx+/wraparound
                                                                                             a%101
                                                                                             y2%53))])
                                                                              (main:S3Fast.notElemI
                                                                                a%102
                                                                                main:S3Fast.visited))]))]))]))]))))])
                                         (let ([k7%65 (let ([x2%59 (#3%fx+/wraparound
                                                                     x%15
                                                                     2)])
                                                        (let ([y2%60 (#3%fx-/wraparound
                                                                       y%16
                                                                       1)])
                                                          (let ([cb%61 (if (#3%fx>=
                                                                             x2%59
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%61
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%62 (if (#3%fx<=
                                                                                  x2%59
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%62
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([cb%63 (if (#3%fx>=
                                                                                       y2%60
                                                                                       1)
                                                                                     1
                                                                                     0)])
                                                                      (case cb%63
                                                                        [(0)
                                                                         0]
                                                                        [else
                                                                         (let ([cb%64 (if (#3%fx<=
                                                                                            y2%60
                                                                                            s%4)
                                                                                          1
                                                                                          0)])
                                                                           (case cb%64
                                                                             [(0)
                                                                              0]
                                                                             [else
                                                                              (let ([a%105 (let ([a%104 (let ([a%103 (#3%fx-/wraparound
                                                                                                                       x2%59
                                                                                                                       1)])
                                                                                                          (#3%fx*/wraparound
                                                                                                            a%103
                                                                                                            s%4))])
                                                                                             (#3%fx+/wraparound
                                                                                               a%104
                                                                                               y2%60))])
                                                                                (main:S3Fast.notElemI
                                                                                  a%105
                                                                                  main:S3Fast.visited))]))]))]))]))))])
                                           (let ([k8%72 (let ([x2%66 (#3%fx+/wraparound
                                                                       x%15
                                                                       2)])
                                                          (let ([y2%67 (#3%fx+/wraparound
                                                                         y%16
                                                                         1)])
                                                            (let ([cb%68 (if (#3%fx>=
                                                                               x2%66
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%68
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%69 (if (#3%fx<=
                                                                                    x2%66
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%69
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([cb%70 (if (#3%fx>=
                                                                                         y2%67
                                                                                         1)
                                                                                       1
                                                                                       0)])
                                                                        (case cb%70
                                                                          [(0)
                                                                           0]
                                                                          [else
                                                                           (let ([cb%71 (if (#3%fx<=
                                                                                              y2%67
                                                                                              s%4)
                                                                                            1
                                                                                            0)])
                                                                             (case cb%71
                                                                               [(0)
                                                                                0]
                                                                               [else
                                                                                (let ([a%108 (let ([a%107 (let ([a%106 (#3%fx-/wraparound
                                                                                                                         x2%66
                                                                                                                         1)])
                                                                                                            (#3%fx*/wraparound
                                                                                                              a%106
                                                                                                              s%4))])
                                                                                               (#3%fx+/wraparound
                                                                                                 a%107
                                                                                                 y2%67))])
                                                                                  (main:S3Fast.notElemI
                                                                                    a%108
                                                                                    main:S3Fast.visited))]))]))]))]))))])
                                             (let ([a%109 (#3%fx-/wraparound
                                                            n%0
                                                            1)])
                                               (let ([a%110 (#3%fx+/wraparound
                                                              i%1
                                                              1)])
                                                 (let ([a%118 (let ([a%117 (let ([a%116 (let ([a%115 (let ([a%114 (let ([a%113 (let ([a%112 (let ([a%111 (#3%fx+/wraparound
                                                                                                                                                           k1%23
                                                                                                                                                           k2%30)])
                                                                                                                                              (#3%fx+/wraparound
                                                                                                                                                a%111
                                                                                                                                                k3%37))])
                                                                                                                                 (#3%fx+/wraparound
                                                                                                                                   a%112
                                                                                                                                   k4%44))])
                                                                                                                    (#3%fx+/wraparound
                                                                                                                      a%113
                                                                                                                      k5%51))])
                                                                                                       (#3%fx+/wraparound
                                                                                                         a%114
                                                                                                         k6%58))])
                                                                                          (#3%fx+/wraparound
                                                                                            a%115
                                                                                            k7%65))])
                                                                             (#3%fx+/wraparound
                                                                               a%116
                                                                               k8%72))])
                                                                (#3%fx+/wraparound
                                                                  acc%5
                                                                  a%117))])
                                                   (main:S3Fast.knightsC a%109 a%110 arr%2
                                                     mask%3 s%4
                                                     a%118))))))))))))))))))))))])))
  (define main:S3Fast.knightsArithA
    (lambda (n%0 i%1 arr%2 mask%3 s%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([t%7 (let ([a%73 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%73 8)))])
           (let ([yn%8 (if (#3%fx< s%4 0) 1 0)])
             (let ([c0%9 (let ([a%74 (if (#3%fx< t%7 0) 1 0)])
                           (let ([a%75 (#3%fxlognot yn%8)])
                             (#3%fxlogand a%74 a%75)))])
               (let ([c1%10 (let ([a%76 (if (#3%fx> t%7 0) 1 0)])
                              (#3%fxlogand a%76 yn%8))])
                 (let ([q%11 (let ([a%79 (let ([a%78 (let ([a%77 (#3%fx-/wraparound
                                                                   c0%9
                                                                   c1%10)])
                                                       (#3%fx+/wraparound
                                                         t%7
                                                         a%77))])
                                           (#3%fxquotient a%78 s%4))])
                               (let ([a%80 (#3%fxlogior c0%9 c1%10)])
                                 (#3%fx-/wraparound a%79 a%80)))])
                   (let ([r%12 (#3%fxremainder t%7 s%4)])
                     (let ([sm%13 (let ([a%83 (let ([a%81 (#3%fxlogior
                                                            c0%9
                                                            c1%10)])
                                                (let ([a%82 (if (#3%fx=
                                                                  r%12
                                                                  0)
                                                                0
                                                                1)])
                                                  (#3%fxlogand
                                                    a%81
                                                    a%82)))])
                                    (#3%fx-/wraparound 0 a%83))])
                       (let ([m%14 (let ([a%84 (#3%fxlogand sm%13 s%4)])
                                     (#3%fx+/wraparound r%12 a%84))])
                         (let ([x%15 (#3%fx+/wraparound q%11 1)])
                           (let ([y%16 (#3%fx+/wraparound m%14 1)])
                             (let ([k1%23 (let ([x2%17 (#3%fx-/wraparound
                                                         x%15
                                                         1)])
                                            (let ([y2%18 (#3%fx-/wraparound
                                                           y%16
                                                           2)])
                                              (let ([cb%19 (if (#3%fx>=
                                                                 x2%17
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%19
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%20 (if (#3%fx<=
                                                                      x2%17
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%20
                                                       [(0) 0]
                                                       [else
                                                        (let ([cb%21 (if (#3%fx>=
                                                                           y2%18
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%21
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%22 (if (#3%fx<=
                                                                                y2%18
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%22
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([a%86 (let ([a%85 (#3%fx-/wraparound
                                                                                            x2%17
                                                                                            1)])
                                                                                (#3%fx*/wraparound
                                                                                  a%85
                                                                                  s%4))])
                                                                    (#3%fx+/wraparound
                                                                      a%86
                                                                      y2%18))]))]))]))]))))])
                               (let ([k2%30 (let ([x2%24 (#3%fx+/wraparound
                                                           x%15
                                                           1)])
                                              (let ([y2%25 (#3%fx-/wraparound
                                                             y%16
                                                             2)])
                                                (let ([cb%26 (if (#3%fx>=
                                                                   x2%24
                                                                   1)
                                                                 1
                                                                 0)])
                                                  (case cb%26
                                                    [(0) 0]
                                                    [else
                                                     (let ([cb%27 (if (#3%fx<=
                                                                        x2%24
                                                                        s%4)
                                                                      1
                                                                      0)])
                                                       (case cb%27
                                                         [(0) 0]
                                                         [else
                                                          (let ([cb%28 (if (#3%fx>=
                                                                             y2%25
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%28
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%29 (if (#3%fx<=
                                                                                  y2%25
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%29
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([a%88 (let ([a%87 (#3%fx-/wraparound
                                                                                              x2%24
                                                                                              1)])
                                                                                  (#3%fx*/wraparound
                                                                                    a%87
                                                                                    s%4))])
                                                                      (#3%fx+/wraparound
                                                                        a%88
                                                                        y2%25))]))]))]))]))))])
                                 (let ([k3%37 (let ([x2%31 (#3%fx-/wraparound
                                                             x%15
                                                             1)])
                                                (let ([y2%32 (#3%fx+/wraparound
                                                               y%16
                                                               2)])
                                                  (let ([cb%33 (if (#3%fx>=
                                                                     x2%31
                                                                     1)
                                                                   1
                                                                   0)])
                                                    (case cb%33
                                                      [(0) 0]
                                                      [else
                                                       (let ([cb%34 (if (#3%fx<=
                                                                          x2%31
                                                                          s%4)
                                                                        1
                                                                        0)])
                                                         (case cb%34
                                                           [(0) 0]
                                                           [else
                                                            (let ([cb%35 (if (#3%fx>=
                                                                               y2%32
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%35
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%36 (if (#3%fx<=
                                                                                    y2%32
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%36
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([a%90 (let ([a%89 (#3%fx-/wraparound
                                                                                                x2%31
                                                                                                1)])
                                                                                    (#3%fx*/wraparound
                                                                                      a%89
                                                                                      s%4))])
                                                                        (#3%fx+/wraparound
                                                                          a%90
                                                                          y2%32))]))]))]))]))))])
                                   (let ([k4%44 (let ([x2%38 (#3%fx+/wraparound
                                                               x%15
                                                               1)])
                                                  (let ([y2%39 (#3%fx+/wraparound
                                                                 y%16
                                                                 2)])
                                                    (let ([cb%40 (if (#3%fx>=
                                                                       x2%38
                                                                       1)
                                                                     1
                                                                     0)])
                                                      (case cb%40
                                                        [(0) 0]
                                                        [else
                                                         (let ([cb%41 (if (#3%fx<=
                                                                            x2%38
                                                                            s%4)
                                                                          1
                                                                          0)])
                                                           (case cb%41
                                                             [(0) 0]
                                                             [else
                                                              (let ([cb%42 (if (#3%fx>=
                                                                                 y2%39
                                                                                 1)
                                                                               1
                                                                               0)])
                                                                (case cb%42
                                                                  [(0) 0]
                                                                  [else
                                                                   (let ([cb%43 (if (#3%fx<=
                                                                                      y2%39
                                                                                      s%4)
                                                                                    1
                                                                                    0)])
                                                                     (case cb%43
                                                                       [(0)
                                                                        0]
                                                                       [else
                                                                        (let ([a%92 (let ([a%91 (#3%fx-/wraparound
                                                                                                  x2%38
                                                                                                  1)])
                                                                                      (#3%fx*/wraparound
                                                                                        a%91
                                                                                        s%4))])
                                                                          (#3%fx+/wraparound
                                                                            a%92
                                                                            y2%39))]))]))]))]))))])
                                     (let ([k5%51 (let ([x2%45 (#3%fx-/wraparound
                                                                 x%15
                                                                 2)])
                                                    (let ([y2%46 (#3%fx-/wraparound
                                                                   y%16
                                                                   1)])
                                                      (let ([cb%47 (if (#3%fx>=
                                                                         x2%45
                                                                         1)
                                                                       1
                                                                       0)])
                                                        (case cb%47
                                                          [(0) 0]
                                                          [else
                                                           (let ([cb%48 (if (#3%fx<=
                                                                              x2%45
                                                                              s%4)
                                                                            1
                                                                            0)])
                                                             (case cb%48
                                                               [(0) 0]
                                                               [else
                                                                (let ([cb%49 (if (#3%fx>=
                                                                                   y2%46
                                                                                   1)
                                                                                 1
                                                                                 0)])
                                                                  (case cb%49
                                                                    [(0) 0]
                                                                    [else
                                                                     (let ([cb%50 (if (#3%fx<=
                                                                                        y2%46
                                                                                        s%4)
                                                                                      1
                                                                                      0)])
                                                                       (case cb%50
                                                                         [(0)
                                                                          0]
                                                                         [else
                                                                          (let ([a%94 (let ([a%93 (#3%fx-/wraparound
                                                                                                    x2%45
                                                                                                    1)])
                                                                                        (#3%fx*/wraparound
                                                                                          a%93
                                                                                          s%4))])
                                                                            (#3%fx+/wraparound
                                                                              a%94
                                                                              y2%46))]))]))]))]))))])
                                       (let ([k6%58 (let ([x2%52 (#3%fx-/wraparound
                                                                   x%15
                                                                   2)])
                                                      (let ([y2%53 (#3%fx+/wraparound
                                                                     y%16
                                                                     1)])
                                                        (let ([cb%54 (if (#3%fx>=
                                                                           x2%52
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%54
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%55 (if (#3%fx<=
                                                                                x2%52
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%55
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([cb%56 (if (#3%fx>=
                                                                                     y2%53
                                                                                     1)
                                                                                   1
                                                                                   0)])
                                                                    (case cb%56
                                                                      [(0)
                                                                       0]
                                                                      [else
                                                                       (let ([cb%57 (if (#3%fx<=
                                                                                          y2%53
                                                                                          s%4)
                                                                                        1
                                                                                        0)])
                                                                         (case cb%57
                                                                           [(0)
                                                                            0]
                                                                           [else
                                                                            (let ([a%96 (let ([a%95 (#3%fx-/wraparound
                                                                                                      x2%52
                                                                                                      1)])
                                                                                          (#3%fx*/wraparound
                                                                                            a%95
                                                                                            s%4))])
                                                                              (#3%fx+/wraparound
                                                                                a%96
                                                                                y2%53))]))]))]))]))))])
                                         (let ([k7%65 (let ([x2%59 (#3%fx+/wraparound
                                                                     x%15
                                                                     2)])
                                                        (let ([y2%60 (#3%fx-/wraparound
                                                                       y%16
                                                                       1)])
                                                          (let ([cb%61 (if (#3%fx>=
                                                                             x2%59
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%61
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%62 (if (#3%fx<=
                                                                                  x2%59
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%62
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([cb%63 (if (#3%fx>=
                                                                                       y2%60
                                                                                       1)
                                                                                     1
                                                                                     0)])
                                                                      (case cb%63
                                                                        [(0)
                                                                         0]
                                                                        [else
                                                                         (let ([cb%64 (if (#3%fx<=
                                                                                            y2%60
                                                                                            s%4)
                                                                                          1
                                                                                          0)])
                                                                           (case cb%64
                                                                             [(0)
                                                                              0]
                                                                             [else
                                                                              (let ([a%98 (let ([a%97 (#3%fx-/wraparound
                                                                                                        x2%59
                                                                                                        1)])
                                                                                            (#3%fx*/wraparound
                                                                                              a%97
                                                                                              s%4))])
                                                                                (#3%fx+/wraparound
                                                                                  a%98
                                                                                  y2%60))]))]))]))]))))])
                                           (let ([k8%72 (let ([x2%66 (#3%fx+/wraparound
                                                                       x%15
                                                                       2)])
                                                          (let ([y2%67 (#3%fx+/wraparound
                                                                         y%16
                                                                         1)])
                                                            (let ([cb%68 (if (#3%fx>=
                                                                               x2%66
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%68
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%69 (if (#3%fx<=
                                                                                    x2%66
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%69
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([cb%70 (if (#3%fx>=
                                                                                         y2%67
                                                                                         1)
                                                                                       1
                                                                                       0)])
                                                                        (case cb%70
                                                                          [(0)
                                                                           0]
                                                                          [else
                                                                           (let ([cb%71 (if (#3%fx<=
                                                                                              y2%67
                                                                                              s%4)
                                                                                            1
                                                                                            0)])
                                                                             (case cb%71
                                                                               [(0)
                                                                                0]
                                                                               [else
                                                                                (let ([a%100 (let ([a%99 (#3%fx-/wraparound
                                                                                                           x2%66
                                                                                                           1)])
                                                                                               (#3%fx*/wraparound
                                                                                                 a%99
                                                                                                 s%4))])
                                                                                  (#3%fx+/wraparound
                                                                                    a%100
                                                                                    y2%67))]))]))]))]))))])
                                             (let ([a%101 (#3%fx-/wraparound
                                                            n%0
                                                            1)])
                                               (let ([a%102 (#3%fx+/wraparound
                                                              i%1
                                                              1)])
                                                 (let ([a%110 (let ([a%109 (let ([a%108 (let ([a%107 (let ([a%106 (let ([a%105 (let ([a%104 (let ([a%103 (#3%fx+/wraparound
                                                                                                                                                           k1%23
                                                                                                                                                           k2%30)])
                                                                                                                                              (#3%fx+/wraparound
                                                                                                                                                a%103
                                                                                                                                                k3%37))])
                                                                                                                                 (#3%fx+/wraparound
                                                                                                                                   a%104
                                                                                                                                   k4%44))])
                                                                                                                    (#3%fx+/wraparound
                                                                                                                      a%105
                                                                                                                      k5%51))])
                                                                                                       (#3%fx+/wraparound
                                                                                                         a%106
                                                                                                         k6%58))])
                                                                                          (#3%fx+/wraparound
                                                                                            a%107
                                                                                            k7%65))])
                                                                             (#3%fx+/wraparound
                                                                               a%108
                                                                               k8%72))])
                                                                (#3%fx+/wraparound
                                                                  acc%5
                                                                  a%109))])
                                                   (main:S3Fast.knightsArithA a%101 a%102 arr%2
                                                     mask%3 s%4
                                                     a%110))))))))))))))))))))))])))
  (define main:S3Fast.knightsArithB
    (lambda (n%0 i%1 arr%2 mask%3 s%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([t%7 (let ([a%73 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%73 8)))])
           (let ([yn%8 (if (#3%fx< s%4 0) 1 0)])
             (let ([c0%9 (let ([a%74 (if (#3%fx< t%7 0) 1 0)])
                           (let ([a%75 (#3%fxlognot yn%8)])
                             (#3%fxlogand a%74 a%75)))])
               (let ([c1%10 (let ([a%76 (if (#3%fx> t%7 0) 1 0)])
                              (#3%fxlogand a%76 yn%8))])
                 (let ([q%11 (let ([a%79 (let ([a%78 (let ([a%77 (#3%fx-/wraparound
                                                                   c0%9
                                                                   c1%10)])
                                                       (#3%fx+/wraparound
                                                         t%7
                                                         a%77))])
                                           (#3%fxquotient a%78 s%4))])
                               (let ([a%80 (#3%fxlogior c0%9 c1%10)])
                                 (#3%fx-/wraparound a%79 a%80)))])
                   (let ([r%12 (#3%fxremainder t%7 s%4)])
                     (let ([sm%13 (let ([a%83 (let ([a%81 (#3%fxlogior
                                                            c0%9
                                                            c1%10)])
                                                (let ([a%82 (if (#3%fx=
                                                                  r%12
                                                                  0)
                                                                0
                                                                1)])
                                                  (#3%fxlogand
                                                    a%81
                                                    a%82)))])
                                    (#3%fx-/wraparound 0 a%83))])
                       (let ([m%14 (let ([a%84 (#3%fxlogand sm%13 s%4)])
                                     (#3%fx+/wraparound r%12 a%84))])
                         (let ([x%15 (#3%fx+/wraparound q%11 1)])
                           (let ([y%16 (#3%fx+/wraparound m%14 1)])
                             (let ([k1%23 (let ([x2%17 (#3%fx-/wraparound
                                                         x%15
                                                         1)])
                                            (let ([y2%18 (#3%fx-/wraparound
                                                           y%16
                                                           2)])
                                              (let ([cb%19 (if (#3%fx>=
                                                                 x2%17
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%19
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%20 (if (#3%fx<=
                                                                      x2%17
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%20
                                                       [(0) 0]
                                                       [else
                                                        (let ([cb%21 (if (#3%fx>=
                                                                           y2%18
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%21
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%22 (if (#3%fx<=
                                                                                y2%18
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%22
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([a%86 (let ([a%85 (#3%fx-/wraparound
                                                                                            x2%17
                                                                                            1)])
                                                                                (#3%fx*/wraparound
                                                                                  a%85
                                                                                  s%4))])
                                                                    (#3%fx+/wraparound
                                                                      a%86
                                                                      y2%18))]))]))]))]))))])
                               (let ([k2%30 (let ([x2%24 (#3%fx+/wraparound
                                                           x%15
                                                           1)])
                                              (let ([y2%25 (#3%fx-/wraparound
                                                             y%16
                                                             2)])
                                                (let ([cb%26 (if (#3%fx>=
                                                                   x2%24
                                                                   1)
                                                                 1
                                                                 0)])
                                                  (case cb%26
                                                    [(0) 0]
                                                    [else
                                                     (let ([cb%27 (if (#3%fx<=
                                                                        x2%24
                                                                        s%4)
                                                                      1
                                                                      0)])
                                                       (case cb%27
                                                         [(0) 0]
                                                         [else
                                                          (let ([cb%28 (if (#3%fx>=
                                                                             y2%25
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%28
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%29 (if (#3%fx<=
                                                                                  y2%25
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%29
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([a%88 (let ([a%87 (#3%fx-/wraparound
                                                                                              x2%24
                                                                                              1)])
                                                                                  (#3%fx*/wraparound
                                                                                    a%87
                                                                                    s%4))])
                                                                      (#3%fx+/wraparound
                                                                        a%88
                                                                        y2%25))]))]))]))]))))])
                                 (let ([k3%37 (let ([x2%31 (#3%fx-/wraparound
                                                             x%15
                                                             1)])
                                                (let ([y2%32 (#3%fx+/wraparound
                                                               y%16
                                                               2)])
                                                  (let ([cb%33 (if (#3%fx>=
                                                                     x2%31
                                                                     1)
                                                                   1
                                                                   0)])
                                                    (case cb%33
                                                      [(0) 0]
                                                      [else
                                                       (let ([cb%34 (if (#3%fx<=
                                                                          x2%31
                                                                          s%4)
                                                                        1
                                                                        0)])
                                                         (case cb%34
                                                           [(0) 0]
                                                           [else
                                                            (let ([cb%35 (if (#3%fx>=
                                                                               y2%32
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%35
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%36 (if (#3%fx<=
                                                                                    y2%32
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%36
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([a%90 (let ([a%89 (#3%fx-/wraparound
                                                                                                x2%31
                                                                                                1)])
                                                                                    (#3%fx*/wraparound
                                                                                      a%89
                                                                                      s%4))])
                                                                        (#3%fx+/wraparound
                                                                          a%90
                                                                          y2%32))]))]))]))]))))])
                                   (let ([k4%44 (let ([x2%38 (#3%fx+/wraparound
                                                               x%15
                                                               1)])
                                                  (let ([y2%39 (#3%fx+/wraparound
                                                                 y%16
                                                                 2)])
                                                    (let ([cb%40 (if (#3%fx>=
                                                                       x2%38
                                                                       1)
                                                                     1
                                                                     0)])
                                                      (case cb%40
                                                        [(0) 0]
                                                        [else
                                                         (let ([cb%41 (if (#3%fx<=
                                                                            x2%38
                                                                            s%4)
                                                                          1
                                                                          0)])
                                                           (case cb%41
                                                             [(0) 0]
                                                             [else
                                                              (let ([cb%42 (if (#3%fx>=
                                                                                 y2%39
                                                                                 1)
                                                                               1
                                                                               0)])
                                                                (case cb%42
                                                                  [(0) 0]
                                                                  [else
                                                                   (let ([cb%43 (if (#3%fx<=
                                                                                      y2%39
                                                                                      s%4)
                                                                                    1
                                                                                    0)])
                                                                     (case cb%43
                                                                       [(0)
                                                                        0]
                                                                       [else
                                                                        (let ([a%92 (let ([a%91 (#3%fx-/wraparound
                                                                                                  x2%38
                                                                                                  1)])
                                                                                      (#3%fx*/wraparound
                                                                                        a%91
                                                                                        s%4))])
                                                                          (#3%fx+/wraparound
                                                                            a%92
                                                                            y2%39))]))]))]))]))))])
                                     (let ([k5%51 (let ([x2%45 (#3%fx-/wraparound
                                                                 x%15
                                                                 2)])
                                                    (let ([y2%46 (#3%fx-/wraparound
                                                                   y%16
                                                                   1)])
                                                      (let ([cb%47 (if (#3%fx>=
                                                                         x2%45
                                                                         1)
                                                                       1
                                                                       0)])
                                                        (case cb%47
                                                          [(0) 0]
                                                          [else
                                                           (let ([cb%48 (if (#3%fx<=
                                                                              x2%45
                                                                              s%4)
                                                                            1
                                                                            0)])
                                                             (case cb%48
                                                               [(0) 0]
                                                               [else
                                                                (let ([cb%49 (if (#3%fx>=
                                                                                   y2%46
                                                                                   1)
                                                                                 1
                                                                                 0)])
                                                                  (case cb%49
                                                                    [(0) 0]
                                                                    [else
                                                                     (let ([cb%50 (if (#3%fx<=
                                                                                        y2%46
                                                                                        s%4)
                                                                                      1
                                                                                      0)])
                                                                       (case cb%50
                                                                         [(0)
                                                                          0]
                                                                         [else
                                                                          (let ([a%94 (let ([a%93 (#3%fx-/wraparound
                                                                                                    x2%45
                                                                                                    1)])
                                                                                        (#3%fx*/wraparound
                                                                                          a%93
                                                                                          s%4))])
                                                                            (#3%fx+/wraparound
                                                                              a%94
                                                                              y2%46))]))]))]))]))))])
                                       (let ([k6%58 (let ([x2%52 (#3%fx-/wraparound
                                                                   x%15
                                                                   2)])
                                                      (let ([y2%53 (#3%fx+/wraparound
                                                                     y%16
                                                                     1)])
                                                        (let ([cb%54 (if (#3%fx>=
                                                                           x2%52
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%54
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%55 (if (#3%fx<=
                                                                                x2%52
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%55
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([cb%56 (if (#3%fx>=
                                                                                     y2%53
                                                                                     1)
                                                                                   1
                                                                                   0)])
                                                                    (case cb%56
                                                                      [(0)
                                                                       0]
                                                                      [else
                                                                       (let ([cb%57 (if (#3%fx<=
                                                                                          y2%53
                                                                                          s%4)
                                                                                        1
                                                                                        0)])
                                                                         (case cb%57
                                                                           [(0)
                                                                            0]
                                                                           [else
                                                                            (let ([a%96 (let ([a%95 (#3%fx-/wraparound
                                                                                                      x2%52
                                                                                                      1)])
                                                                                          (#3%fx*/wraparound
                                                                                            a%95
                                                                                            s%4))])
                                                                              (#3%fx+/wraparound
                                                                                a%96
                                                                                y2%53))]))]))]))]))))])
                                         (let ([k7%65 (let ([x2%59 (#3%fx+/wraparound
                                                                     x%15
                                                                     2)])
                                                        (let ([y2%60 (#3%fx-/wraparound
                                                                       y%16
                                                                       1)])
                                                          (let ([cb%61 (if (#3%fx>=
                                                                             x2%59
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%61
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%62 (if (#3%fx<=
                                                                                  x2%59
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%62
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([cb%63 (if (#3%fx>=
                                                                                       y2%60
                                                                                       1)
                                                                                     1
                                                                                     0)])
                                                                      (case cb%63
                                                                        [(0)
                                                                         0]
                                                                        [else
                                                                         (let ([cb%64 (if (#3%fx<=
                                                                                            y2%60
                                                                                            s%4)
                                                                                          1
                                                                                          0)])
                                                                           (case cb%64
                                                                             [(0)
                                                                              0]
                                                                             [else
                                                                              (let ([a%98 (let ([a%97 (#3%fx-/wraparound
                                                                                                        x2%59
                                                                                                        1)])
                                                                                            (#3%fx*/wraparound
                                                                                              a%97
                                                                                              s%4))])
                                                                                (#3%fx+/wraparound
                                                                                  a%98
                                                                                  y2%60))]))]))]))]))))])
                                           (let ([k8%72 (let ([x2%66 (#3%fx+/wraparound
                                                                       x%15
                                                                       2)])
                                                          (let ([y2%67 (#3%fx+/wraparound
                                                                         y%16
                                                                         1)])
                                                            (let ([cb%68 (if (#3%fx>=
                                                                               x2%66
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%68
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%69 (if (#3%fx<=
                                                                                    x2%66
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%69
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([cb%70 (if (#3%fx>=
                                                                                         y2%67
                                                                                         1)
                                                                                       1
                                                                                       0)])
                                                                        (case cb%70
                                                                          [(0)
                                                                           0]
                                                                          [else
                                                                           (let ([cb%71 (if (#3%fx<=
                                                                                              y2%67
                                                                                              s%4)
                                                                                            1
                                                                                            0)])
                                                                             (case cb%71
                                                                               [(0)
                                                                                0]
                                                                               [else
                                                                                (let ([a%100 (let ([a%99 (#3%fx-/wraparound
                                                                                                           x2%66
                                                                                                           1)])
                                                                                               (#3%fx*/wraparound
                                                                                                 a%99
                                                                                                 s%4))])
                                                                                  (#3%fx+/wraparound
                                                                                    a%100
                                                                                    y2%67))]))]))]))]))))])
                                             (let ([a%101 (#3%fx-/wraparound
                                                            n%0
                                                            1)])
                                               (let ([a%102 (#3%fx+/wraparound
                                                              i%1
                                                              1)])
                                                 (let ([a%110 (let ([a%109 (let ([a%108 (let ([a%107 (let ([a%106 (let ([a%105 (let ([a%104 (let ([a%103 (#3%fx+/wraparound
                                                                                                                                                           k1%23
                                                                                                                                                           k2%30)])
                                                                                                                                              (#3%fx+/wraparound
                                                                                                                                                a%103
                                                                                                                                                k3%37))])
                                                                                                                                 (#3%fx+/wraparound
                                                                                                                                   a%104
                                                                                                                                   k4%44))])
                                                                                                                    (#3%fx+/wraparound
                                                                                                                      a%105
                                                                                                                      k5%51))])
                                                                                                       (#3%fx+/wraparound
                                                                                                         a%106
                                                                                                         k6%58))])
                                                                                          (#3%fx+/wraparound
                                                                                            a%107
                                                                                            k7%65))])
                                                                             (#3%fx+/wraparound
                                                                               a%108
                                                                               k8%72))])
                                                                (#3%fx+/wraparound
                                                                  acc%5
                                                                  a%109))])
                                                   (main:S3Fast.knightsArithB a%101 a%102 arr%2
                                                     mask%3 s%4
                                                     a%110))))))))))))))))))))))])))
  (define main:S3Fast.knightsArithC
    (lambda (n%0 i%1 arr%2 mask%3 s%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([t%7 (let ([a%73 (#3%fxlogand i%1 mask%3)])
                      (#3%bytevector-s64-native-ref
                        arr%2
                        (#3%fx* a%73 8)))])
           (let ([yn%8 (if (#3%fx< s%4 0) 1 0)])
             (let ([c0%9 (let ([a%74 (if (#3%fx< t%7 0) 1 0)])
                           (let ([a%75 (#3%fxlognot yn%8)])
                             (#3%fxlogand a%74 a%75)))])
               (let ([c1%10 (let ([a%76 (if (#3%fx> t%7 0) 1 0)])
                              (#3%fxlogand a%76 yn%8))])
                 (let ([q%11 (let ([a%79 (let ([a%78 (let ([a%77 (#3%fx-/wraparound
                                                                   c0%9
                                                                   c1%10)])
                                                       (#3%fx+/wraparound
                                                         t%7
                                                         a%77))])
                                           (#3%fxquotient a%78 s%4))])
                               (let ([a%80 (#3%fxlogior c0%9 c1%10)])
                                 (#3%fx-/wraparound a%79 a%80)))])
                   (let ([r%12 (#3%fxremainder t%7 s%4)])
                     (let ([sm%13 (let ([a%83 (let ([a%81 (#3%fxlogior
                                                            c0%9
                                                            c1%10)])
                                                (let ([a%82 (if (#3%fx=
                                                                  r%12
                                                                  0)
                                                                0
                                                                1)])
                                                  (#3%fxlogand
                                                    a%81
                                                    a%82)))])
                                    (#3%fx-/wraparound 0 a%83))])
                       (let ([m%14 (let ([a%84 (#3%fxlogand sm%13 s%4)])
                                     (#3%fx+/wraparound r%12 a%84))])
                         (let ([x%15 (#3%fx+/wraparound q%11 1)])
                           (let ([y%16 (#3%fx+/wraparound m%14 1)])
                             (let ([k1%23 (let ([x2%17 (#3%fx-/wraparound
                                                         x%15
                                                         1)])
                                            (let ([y2%18 (#3%fx-/wraparound
                                                           y%16
                                                           2)])
                                              (let ([cb%19 (if (#3%fx>=
                                                                 x2%17
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%19
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%20 (if (#3%fx<=
                                                                      x2%17
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%20
                                                       [(0) 0]
                                                       [else
                                                        (let ([cb%21 (if (#3%fx>=
                                                                           y2%18
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%21
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%22 (if (#3%fx<=
                                                                                y2%18
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%22
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([a%86 (let ([a%85 (#3%fx-/wraparound
                                                                                            x2%17
                                                                                            1)])
                                                                                (#3%fx*/wraparound
                                                                                  a%85
                                                                                  s%4))])
                                                                    (#3%fx+/wraparound
                                                                      a%86
                                                                      y2%18))]))]))]))]))))])
                               (let ([k2%30 (let ([x2%24 (#3%fx+/wraparound
                                                           x%15
                                                           1)])
                                              (let ([y2%25 (#3%fx-/wraparound
                                                             y%16
                                                             2)])
                                                (let ([cb%26 (if (#3%fx>=
                                                                   x2%24
                                                                   1)
                                                                 1
                                                                 0)])
                                                  (case cb%26
                                                    [(0) 0]
                                                    [else
                                                     (let ([cb%27 (if (#3%fx<=
                                                                        x2%24
                                                                        s%4)
                                                                      1
                                                                      0)])
                                                       (case cb%27
                                                         [(0) 0]
                                                         [else
                                                          (let ([cb%28 (if (#3%fx>=
                                                                             y2%25
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%28
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%29 (if (#3%fx<=
                                                                                  y2%25
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%29
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([a%88 (let ([a%87 (#3%fx-/wraparound
                                                                                              x2%24
                                                                                              1)])
                                                                                  (#3%fx*/wraparound
                                                                                    a%87
                                                                                    s%4))])
                                                                      (#3%fx+/wraparound
                                                                        a%88
                                                                        y2%25))]))]))]))]))))])
                                 (let ([k3%37 (let ([x2%31 (#3%fx-/wraparound
                                                             x%15
                                                             1)])
                                                (let ([y2%32 (#3%fx+/wraparound
                                                               y%16
                                                               2)])
                                                  (let ([cb%33 (if (#3%fx>=
                                                                     x2%31
                                                                     1)
                                                                   1
                                                                   0)])
                                                    (case cb%33
                                                      [(0) 0]
                                                      [else
                                                       (let ([cb%34 (if (#3%fx<=
                                                                          x2%31
                                                                          s%4)
                                                                        1
                                                                        0)])
                                                         (case cb%34
                                                           [(0) 0]
                                                           [else
                                                            (let ([cb%35 (if (#3%fx>=
                                                                               y2%32
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%35
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%36 (if (#3%fx<=
                                                                                    y2%32
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%36
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([a%90 (let ([a%89 (#3%fx-/wraparound
                                                                                                x2%31
                                                                                                1)])
                                                                                    (#3%fx*/wraparound
                                                                                      a%89
                                                                                      s%4))])
                                                                        (#3%fx+/wraparound
                                                                          a%90
                                                                          y2%32))]))]))]))]))))])
                                   (let ([k4%44 (let ([x2%38 (#3%fx+/wraparound
                                                               x%15
                                                               1)])
                                                  (let ([y2%39 (#3%fx+/wraparound
                                                                 y%16
                                                                 2)])
                                                    (let ([cb%40 (if (#3%fx>=
                                                                       x2%38
                                                                       1)
                                                                     1
                                                                     0)])
                                                      (case cb%40
                                                        [(0) 0]
                                                        [else
                                                         (let ([cb%41 (if (#3%fx<=
                                                                            x2%38
                                                                            s%4)
                                                                          1
                                                                          0)])
                                                           (case cb%41
                                                             [(0) 0]
                                                             [else
                                                              (let ([cb%42 (if (#3%fx>=
                                                                                 y2%39
                                                                                 1)
                                                                               1
                                                                               0)])
                                                                (case cb%42
                                                                  [(0) 0]
                                                                  [else
                                                                   (let ([cb%43 (if (#3%fx<=
                                                                                      y2%39
                                                                                      s%4)
                                                                                    1
                                                                                    0)])
                                                                     (case cb%43
                                                                       [(0)
                                                                        0]
                                                                       [else
                                                                        (let ([a%92 (let ([a%91 (#3%fx-/wraparound
                                                                                                  x2%38
                                                                                                  1)])
                                                                                      (#3%fx*/wraparound
                                                                                        a%91
                                                                                        s%4))])
                                                                          (#3%fx+/wraparound
                                                                            a%92
                                                                            y2%39))]))]))]))]))))])
                                     (let ([k5%51 (let ([x2%45 (#3%fx-/wraparound
                                                                 x%15
                                                                 2)])
                                                    (let ([y2%46 (#3%fx-/wraparound
                                                                   y%16
                                                                   1)])
                                                      (let ([cb%47 (if (#3%fx>=
                                                                         x2%45
                                                                         1)
                                                                       1
                                                                       0)])
                                                        (case cb%47
                                                          [(0) 0]
                                                          [else
                                                           (let ([cb%48 (if (#3%fx<=
                                                                              x2%45
                                                                              s%4)
                                                                            1
                                                                            0)])
                                                             (case cb%48
                                                               [(0) 0]
                                                               [else
                                                                (let ([cb%49 (if (#3%fx>=
                                                                                   y2%46
                                                                                   1)
                                                                                 1
                                                                                 0)])
                                                                  (case cb%49
                                                                    [(0) 0]
                                                                    [else
                                                                     (let ([cb%50 (if (#3%fx<=
                                                                                        y2%46
                                                                                        s%4)
                                                                                      1
                                                                                      0)])
                                                                       (case cb%50
                                                                         [(0)
                                                                          0]
                                                                         [else
                                                                          (let ([a%94 (let ([a%93 (#3%fx-/wraparound
                                                                                                    x2%45
                                                                                                    1)])
                                                                                        (#3%fx*/wraparound
                                                                                          a%93
                                                                                          s%4))])
                                                                            (#3%fx+/wraparound
                                                                              a%94
                                                                              y2%46))]))]))]))]))))])
                                       (let ([k6%58 (let ([x2%52 (#3%fx-/wraparound
                                                                   x%15
                                                                   2)])
                                                      (let ([y2%53 (#3%fx+/wraparound
                                                                     y%16
                                                                     1)])
                                                        (let ([cb%54 (if (#3%fx>=
                                                                           x2%52
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%54
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%55 (if (#3%fx<=
                                                                                x2%52
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%55
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([cb%56 (if (#3%fx>=
                                                                                     y2%53
                                                                                     1)
                                                                                   1
                                                                                   0)])
                                                                    (case cb%56
                                                                      [(0)
                                                                       0]
                                                                      [else
                                                                       (let ([cb%57 (if (#3%fx<=
                                                                                          y2%53
                                                                                          s%4)
                                                                                        1
                                                                                        0)])
                                                                         (case cb%57
                                                                           [(0)
                                                                            0]
                                                                           [else
                                                                            (let ([a%96 (let ([a%95 (#3%fx-/wraparound
                                                                                                      x2%52
                                                                                                      1)])
                                                                                          (#3%fx*/wraparound
                                                                                            a%95
                                                                                            s%4))])
                                                                              (#3%fx+/wraparound
                                                                                a%96
                                                                                y2%53))]))]))]))]))))])
                                         (let ([k7%65 (let ([x2%59 (#3%fx+/wraparound
                                                                     x%15
                                                                     2)])
                                                        (let ([y2%60 (#3%fx-/wraparound
                                                                       y%16
                                                                       1)])
                                                          (let ([cb%61 (if (#3%fx>=
                                                                             x2%59
                                                                             1)
                                                                           1
                                                                           0)])
                                                            (case cb%61
                                                              [(0) 0]
                                                              [else
                                                               (let ([cb%62 (if (#3%fx<=
                                                                                  x2%59
                                                                                  s%4)
                                                                                1
                                                                                0)])
                                                                 (case cb%62
                                                                   [(0) 0]
                                                                   [else
                                                                    (let ([cb%63 (if (#3%fx>=
                                                                                       y2%60
                                                                                       1)
                                                                                     1
                                                                                     0)])
                                                                      (case cb%63
                                                                        [(0)
                                                                         0]
                                                                        [else
                                                                         (let ([cb%64 (if (#3%fx<=
                                                                                            y2%60
                                                                                            s%4)
                                                                                          1
                                                                                          0)])
                                                                           (case cb%64
                                                                             [(0)
                                                                              0]
                                                                             [else
                                                                              (let ([a%98 (let ([a%97 (#3%fx-/wraparound
                                                                                                        x2%59
                                                                                                        1)])
                                                                                            (#3%fx*/wraparound
                                                                                              a%97
                                                                                              s%4))])
                                                                                (#3%fx+/wraparound
                                                                                  a%98
                                                                                  y2%60))]))]))]))]))))])
                                           (let ([k8%72 (let ([x2%66 (#3%fx+/wraparound
                                                                       x%15
                                                                       2)])
                                                          (let ([y2%67 (#3%fx+/wraparound
                                                                         y%16
                                                                         1)])
                                                            (let ([cb%68 (if (#3%fx>=
                                                                               x2%66
                                                                               1)
                                                                             1
                                                                             0)])
                                                              (case cb%68
                                                                [(0) 0]
                                                                [else
                                                                 (let ([cb%69 (if (#3%fx<=
                                                                                    x2%66
                                                                                    s%4)
                                                                                  1
                                                                                  0)])
                                                                   (case cb%69
                                                                     [(0)
                                                                      0]
                                                                     [else
                                                                      (let ([cb%70 (if (#3%fx>=
                                                                                         y2%67
                                                                                         1)
                                                                                       1
                                                                                       0)])
                                                                        (case cb%70
                                                                          [(0)
                                                                           0]
                                                                          [else
                                                                           (let ([cb%71 (if (#3%fx<=
                                                                                              y2%67
                                                                                              s%4)
                                                                                            1
                                                                                            0)])
                                                                             (case cb%71
                                                                               [(0)
                                                                                0]
                                                                               [else
                                                                                (let ([a%100 (let ([a%99 (#3%fx-/wraparound
                                                                                                           x2%66
                                                                                                           1)])
                                                                                               (#3%fx*/wraparound
                                                                                                 a%99
                                                                                                 s%4))])
                                                                                  (#3%fx+/wraparound
                                                                                    a%100
                                                                                    y2%67))]))]))]))]))))])
                                             (let ([a%101 (#3%fx-/wraparound
                                                            n%0
                                                            1)])
                                               (let ([a%102 (#3%fx+/wraparound
                                                              i%1
                                                              1)])
                                                 (let ([a%110 (let ([a%109 (let ([a%108 (let ([a%107 (let ([a%106 (let ([a%105 (let ([a%104 (let ([a%103 (#3%fx+/wraparound
                                                                                                                                                           k1%23
                                                                                                                                                           k2%30)])
                                                                                                                                              (#3%fx+/wraparound
                                                                                                                                                a%103
                                                                                                                                                k3%37))])
                                                                                                                                 (#3%fx+/wraparound
                                                                                                                                   a%104
                                                                                                                                   k4%44))])
                                                                                                                    (#3%fx+/wraparound
                                                                                                                      a%105
                                                                                                                      k5%51))])
                                                                                                       (#3%fx+/wraparound
                                                                                                         a%106
                                                                                                         k6%58))])
                                                                                          (#3%fx+/wraparound
                                                                                            a%107
                                                                                            k7%65))])
                                                                             (#3%fx+/wraparound
                                                                               a%108
                                                                               k8%72))])
                                                                (#3%fx+/wraparound
                                                                  acc%5
                                                                  a%109))])
                                                   (main:S3Fast.knightsArithC a%101 a%102 arr%2
                                                     mask%3 s%4
                                                     a%110))))))))))))))))))))))])))
  (define main:S3Fast.knightsWA
    (lambda (n%0 i%1 arr%2 mask%3 s%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([t%7 (let ([a%66 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%66 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([x%8 (let ([a%67 (#3%fxquotient t%7 s%4)])
                        (#3%fx+/wraparound a%67 1))])
             (let ([y%9 (let ([a%68 (#3%fxremainder t%7 s%4)])
                          (#3%fx+/wraparound a%68 1))])
               (let ([k1%16 (let ([x2%10 (#3%fx-/wraparound x%8 1)])
                              (let ([y2%11 (#3%fx-/wraparound y%9 2)])
                                (let ([cb%12 (if (#3%fx>= x2%10 1) 1 0)])
                                  (case cb%12
                                    [(0) 0]
                                    [else
                                     (let ([cb%13 (if (#3%fx<= x2%10 s%4)
                                                      1
                                                      0)])
                                       (case cb%13
                                         [(0) 0]
                                         [else
                                          (let ([cb%14 (if (#3%fx>=
                                                             y2%11
                                                             1)
                                                           1
                                                           0)])
                                            (case cb%14
                                              [(0) 0]
                                              [else
                                               (let ([cb%15 (if (#3%fx<=
                                                                  y2%11
                                                                  s%4)
                                                                1
                                                                0)])
                                                 (case cb%15
                                                   [(0) 0]
                                                   [else
                                                    (let ([a%72 (let ([a%71 (let ([a%70 (let ([a%69 (#3%fx-/wraparound
                                                                                                      x2%10
                                                                                                      1)])
                                                                                          (#3%fx*/wraparound
                                                                                            a%69
                                                                                            s%4))])
                                                                              (#3%fx+/wraparound
                                                                                a%70
                                                                                y2%11))])
                                                                  a%71)])
                                                      (main:S3Fast.notElemI
                                                        a%72
                                                        main:S3Fast.visited))]))]))]))]))))])
                 (let ([k2%23 (let ([x2%17 (#3%fx+/wraparound x%8 1)])
                                (let ([y2%18 (#3%fx-/wraparound y%9 2)])
                                  (let ([cb%19 (if (#3%fx>= x2%17 1) 1 0)])
                                    (case cb%19
                                      [(0) 0]
                                      [else
                                       (let ([cb%20 (if (#3%fx<= x2%17 s%4)
                                                        1
                                                        0)])
                                         (case cb%20
                                           [(0) 0]
                                           [else
                                            (let ([cb%21 (if (#3%fx>=
                                                               y2%18
                                                               1)
                                                             1
                                                             0)])
                                              (case cb%21
                                                [(0) 0]
                                                [else
                                                 (let ([cb%22 (if (#3%fx<=
                                                                    y2%18
                                                                    s%4)
                                                                  1
                                                                  0)])
                                                   (case cb%22
                                                     [(0) 0]
                                                     [else
                                                      (let ([a%76 (let ([a%75 (let ([a%74 (let ([a%73 (#3%fx-/wraparound
                                                                                                        x2%17
                                                                                                        1)])
                                                                                            (#3%fx*/wraparound
                                                                                              a%73
                                                                                              s%4))])
                                                                                (#3%fx+/wraparound
                                                                                  a%74
                                                                                  y2%18))])
                                                                    a%75)])
                                                        (main:S3Fast.notElemI
                                                          a%76
                                                          main:S3Fast.visited))]))]))]))]))))])
                   (let ([k3%30 (let ([x2%24 (#3%fx-/wraparound x%8 1)])
                                  (let ([y2%25 (#3%fx+/wraparound y%9 2)])
                                    (let ([cb%26 (if (#3%fx>= x2%24 1)
                                                     1
                                                     0)])
                                      (case cb%26
                                        [(0) 0]
                                        [else
                                         (let ([cb%27 (if (#3%fx<=
                                                            x2%24
                                                            s%4)
                                                          1
                                                          0)])
                                           (case cb%27
                                             [(0) 0]
                                             [else
                                              (let ([cb%28 (if (#3%fx>=
                                                                 y2%25
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%28
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%29 (if (#3%fx<=
                                                                      y2%25
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%29
                                                       [(0) 0]
                                                       [else
                                                        (let ([a%80 (let ([a%79 (let ([a%78 (let ([a%77 (#3%fx-/wraparound
                                                                                                          x2%24
                                                                                                          1)])
                                                                                              (#3%fx*/wraparound
                                                                                                a%77
                                                                                                s%4))])
                                                                                  (#3%fx+/wraparound
                                                                                    a%78
                                                                                    y2%25))])
                                                                      a%79)])
                                                          (main:S3Fast.notElemI
                                                            a%80
                                                            main:S3Fast.visited))]))]))]))]))))])
                     (let ([k4%37 (let ([x2%31 (#3%fx+/wraparound x%8 1)])
                                    (let ([y2%32 (#3%fx+/wraparound
                                                   y%9
                                                   2)])
                                      (let ([cb%33 (if (#3%fx>= x2%31 1)
                                                       1
                                                       0)])
                                        (case cb%33
                                          [(0) 0]
                                          [else
                                           (let ([cb%34 (if (#3%fx<=
                                                              x2%31
                                                              s%4)
                                                            1
                                                            0)])
                                             (case cb%34
                                               [(0) 0]
                                               [else
                                                (let ([cb%35 (if (#3%fx>=
                                                                   y2%32
                                                                   1)
                                                                 1
                                                                 0)])
                                                  (case cb%35
                                                    [(0) 0]
                                                    [else
                                                     (let ([cb%36 (if (#3%fx<=
                                                                        y2%32
                                                                        s%4)
                                                                      1
                                                                      0)])
                                                       (case cb%36
                                                         [(0) 0]
                                                         [else
                                                          (let ([a%84 (let ([a%83 (let ([a%82 (let ([a%81 (#3%fx-/wraparound
                                                                                                            x2%31
                                                                                                            1)])
                                                                                                (#3%fx*/wraparound
                                                                                                  a%81
                                                                                                  s%4))])
                                                                                    (#3%fx+/wraparound
                                                                                      a%82
                                                                                      y2%32))])
                                                                        a%83)])
                                                            (main:S3Fast.notElemI
                                                              a%84
                                                              main:S3Fast.visited))]))]))]))]))))])
                       (let ([k5%44 (let ([x2%38 (#3%fx-/wraparound
                                                   x%8
                                                   2)])
                                      (let ([y2%39 (#3%fx-/wraparound
                                                     y%9
                                                     1)])
                                        (let ([cb%40 (if (#3%fx>= x2%38 1)
                                                         1
                                                         0)])
                                          (case cb%40
                                            [(0) 0]
                                            [else
                                             (let ([cb%41 (if (#3%fx<=
                                                                x2%38
                                                                s%4)
                                                              1
                                                              0)])
                                               (case cb%41
                                                 [(0) 0]
                                                 [else
                                                  (let ([cb%42 (if (#3%fx>=
                                                                     y2%39
                                                                     1)
                                                                   1
                                                                   0)])
                                                    (case cb%42
                                                      [(0) 0]
                                                      [else
                                                       (let ([cb%43 (if (#3%fx<=
                                                                          y2%39
                                                                          s%4)
                                                                        1
                                                                        0)])
                                                         (case cb%43
                                                           [(0) 0]
                                                           [else
                                                            (let ([a%88 (let ([a%87 (let ([a%86 (let ([a%85 (#3%fx-/wraparound
                                                                                                              x2%38
                                                                                                              1)])
                                                                                                  (#3%fx*/wraparound
                                                                                                    a%85
                                                                                                    s%4))])
                                                                                      (#3%fx+/wraparound
                                                                                        a%86
                                                                                        y2%39))])
                                                                          a%87)])
                                                              (main:S3Fast.notElemI
                                                                a%88
                                                                main:S3Fast.visited))]))]))]))]))))])
                         (let ([k6%51 (let ([x2%45 (#3%fx-/wraparound
                                                     x%8
                                                     2)])
                                        (let ([y2%46 (#3%fx+/wraparound
                                                       y%9
                                                       1)])
                                          (let ([cb%47 (if (#3%fx>=
                                                             x2%45
                                                             1)
                                                           1
                                                           0)])
                                            (case cb%47
                                              [(0) 0]
                                              [else
                                               (let ([cb%48 (if (#3%fx<=
                                                                  x2%45
                                                                  s%4)
                                                                1
                                                                0)])
                                                 (case cb%48
                                                   [(0) 0]
                                                   [else
                                                    (let ([cb%49 (if (#3%fx>=
                                                                       y2%46
                                                                       1)
                                                                     1
                                                                     0)])
                                                      (case cb%49
                                                        [(0) 0]
                                                        [else
                                                         (let ([cb%50 (if (#3%fx<=
                                                                            y2%46
                                                                            s%4)
                                                                          1
                                                                          0)])
                                                           (case cb%50
                                                             [(0) 0]
                                                             [else
                                                              (let ([a%92 (let ([a%91 (let ([a%90 (let ([a%89 (#3%fx-/wraparound
                                                                                                                x2%45
                                                                                                                1)])
                                                                                                    (#3%fx*/wraparound
                                                                                                      a%89
                                                                                                      s%4))])
                                                                                        (#3%fx+/wraparound
                                                                                          a%90
                                                                                          y2%46))])
                                                                            a%91)])
                                                                (main:S3Fast.notElemI
                                                                  a%92
                                                                  main:S3Fast.visited))]))]))]))]))))])
                           (let ([k7%58 (let ([x2%52 (#3%fx+/wraparound
                                                       x%8
                                                       2)])
                                          (let ([y2%53 (#3%fx-/wraparound
                                                         y%9
                                                         1)])
                                            (let ([cb%54 (if (#3%fx>=
                                                               x2%52
                                                               1)
                                                             1
                                                             0)])
                                              (case cb%54
                                                [(0) 0]
                                                [else
                                                 (let ([cb%55 (if (#3%fx<=
                                                                    x2%52
                                                                    s%4)
                                                                  1
                                                                  0)])
                                                   (case cb%55
                                                     [(0) 0]
                                                     [else
                                                      (let ([cb%56 (if (#3%fx>=
                                                                         y2%53
                                                                         1)
                                                                       1
                                                                       0)])
                                                        (case cb%56
                                                          [(0) 0]
                                                          [else
                                                           (let ([cb%57 (if (#3%fx<=
                                                                              y2%53
                                                                              s%4)
                                                                            1
                                                                            0)])
                                                             (case cb%57
                                                               [(0) 0]
                                                               [else
                                                                (let ([a%96 (let ([a%95 (let ([a%94 (let ([a%93 (#3%fx-/wraparound
                                                                                                                  x2%52
                                                                                                                  1)])
                                                                                                      (#3%fx*/wraparound
                                                                                                        a%93
                                                                                                        s%4))])
                                                                                          (#3%fx+/wraparound
                                                                                            a%94
                                                                                            y2%53))])
                                                                              a%95)])
                                                                  (main:S3Fast.notElemI
                                                                    a%96
                                                                    main:S3Fast.visited))]))]))]))]))))])
                             (let ([k8%65 (let ([x2%59 (#3%fx+/wraparound
                                                         x%8
                                                         2)])
                                            (let ([y2%60 (#3%fx+/wraparound
                                                           y%9
                                                           1)])
                                              (let ([cb%61 (if (#3%fx>=
                                                                 x2%59
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%61
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%62 (if (#3%fx<=
                                                                      x2%59
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%62
                                                       [(0) 0]
                                                       [else
                                                        (let ([cb%63 (if (#3%fx>=
                                                                           y2%60
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%63
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%64 (if (#3%fx<=
                                                                                y2%60
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%64
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([a%100 (let ([a%99 (let ([a%98 (let ([a%97 (#3%fx-/wraparound
                                                                                                                     x2%59
                                                                                                                     1)])
                                                                                                         (#3%fx*/wraparound
                                                                                                           a%97
                                                                                                           s%4))])
                                                                                             (#3%fx+/wraparound
                                                                                               a%98
                                                                                               y2%60))])
                                                                                 a%99)])
                                                                    (main:S3Fast.notElemI
                                                                      a%100
                                                                      main:S3Fast.visited))]))]))]))]))))])
                               (let ([a%101 (#3%fx-/wraparound n%0 1)])
                                 (let ([a%102 (#3%fx+/wraparound i%1 1)])
                                   (let ([a%110 (let ([a%109 (let ([a%108 (let ([a%107 (let ([a%106 (let ([a%105 (let ([a%104 (let ([a%103 (#3%fx+/wraparound
                                                                                                                                             k1%16
                                                                                                                                             k2%23)])
                                                                                                                                (#3%fx+/wraparound
                                                                                                                                  a%103
                                                                                                                                  k3%30))])
                                                                                                                   (#3%fx+/wraparound
                                                                                                                     a%104
                                                                                                                     k4%37))])
                                                                                                      (#3%fx+/wraparound
                                                                                                        a%105
                                                                                                        k5%44))])
                                                                                         (#3%fx+/wraparound
                                                                                           a%106
                                                                                           k6%51))])
                                                                            (#3%fx+/wraparound
                                                                              a%107
                                                                              k7%58))])
                                                               (#3%fx+/wraparound
                                                                 a%108
                                                                 k8%65))])
                                                  (#3%fx+/wraparound
                                                    acc%5
                                                    a%109))])
                                     (main:S3Fast.knightsWA a%101 a%102
                                       arr%2 mask%3 s%4
                                       a%110)))))))))))))))])))
  (define main:S3Fast.knightsWB
    (lambda (n%0 i%1 arr%2 mask%3 s%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([t%7 (let ([a%66 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%66 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([x%8 (let ([a%67 (#3%fxquotient t%7 s%4)])
                        (#3%fx+/wraparound a%67 1))])
             (let ([y%9 (let ([a%68 (#3%fxremainder t%7 s%4)])
                          (#3%fx+/wraparound a%68 1))])
               (let ([k1%16 (let ([x2%10 (#3%fx-/wraparound x%8 1)])
                              (let ([y2%11 (#3%fx-/wraparound y%9 2)])
                                (let ([cb%12 (if (#3%fx>= x2%10 1) 1 0)])
                                  (case cb%12
                                    [(0) 0]
                                    [else
                                     (let ([cb%13 (if (#3%fx<= x2%10 s%4)
                                                      1
                                                      0)])
                                       (case cb%13
                                         [(0) 0]
                                         [else
                                          (let ([cb%14 (if (#3%fx>=
                                                             y2%11
                                                             1)
                                                           1
                                                           0)])
                                            (case cb%14
                                              [(0) 0]
                                              [else
                                               (let ([cb%15 (if (#3%fx<=
                                                                  y2%11
                                                                  s%4)
                                                                1
                                                                0)])
                                                 (case cb%15
                                                   [(0) 0]
                                                   [else
                                                    (let ([a%72 (let ([a%71 (let ([a%70 (let ([a%69 (#3%fx-/wraparound
                                                                                                      x2%10
                                                                                                      1)])
                                                                                          (#3%fx*/wraparound
                                                                                            a%69
                                                                                            s%4))])
                                                                              (#3%fx+/wraparound
                                                                                a%70
                                                                                y2%11))])
                                                                  a%71)])
                                                      (main:S3Fast.notElemI
                                                        a%72
                                                        main:S3Fast.visited))]))]))]))]))))])
                 (let ([k2%23 (let ([x2%17 (#3%fx+/wraparound x%8 1)])
                                (let ([y2%18 (#3%fx-/wraparound y%9 2)])
                                  (let ([cb%19 (if (#3%fx>= x2%17 1) 1 0)])
                                    (case cb%19
                                      [(0) 0]
                                      [else
                                       (let ([cb%20 (if (#3%fx<= x2%17 s%4)
                                                        1
                                                        0)])
                                         (case cb%20
                                           [(0) 0]
                                           [else
                                            (let ([cb%21 (if (#3%fx>=
                                                               y2%18
                                                               1)
                                                             1
                                                             0)])
                                              (case cb%21
                                                [(0) 0]
                                                [else
                                                 (let ([cb%22 (if (#3%fx<=
                                                                    y2%18
                                                                    s%4)
                                                                  1
                                                                  0)])
                                                   (case cb%22
                                                     [(0) 0]
                                                     [else
                                                      (let ([a%76 (let ([a%75 (let ([a%74 (let ([a%73 (#3%fx-/wraparound
                                                                                                        x2%17
                                                                                                        1)])
                                                                                            (#3%fx*/wraparound
                                                                                              a%73
                                                                                              s%4))])
                                                                                (#3%fx+/wraparound
                                                                                  a%74
                                                                                  y2%18))])
                                                                    a%75)])
                                                        (main:S3Fast.notElemI
                                                          a%76
                                                          main:S3Fast.visited))]))]))]))]))))])
                   (let ([k3%30 (let ([x2%24 (#3%fx-/wraparound x%8 1)])
                                  (let ([y2%25 (#3%fx+/wraparound y%9 2)])
                                    (let ([cb%26 (if (#3%fx>= x2%24 1)
                                                     1
                                                     0)])
                                      (case cb%26
                                        [(0) 0]
                                        [else
                                         (let ([cb%27 (if (#3%fx<=
                                                            x2%24
                                                            s%4)
                                                          1
                                                          0)])
                                           (case cb%27
                                             [(0) 0]
                                             [else
                                              (let ([cb%28 (if (#3%fx>=
                                                                 y2%25
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%28
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%29 (if (#3%fx<=
                                                                      y2%25
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%29
                                                       [(0) 0]
                                                       [else
                                                        (let ([a%80 (let ([a%79 (let ([a%78 (let ([a%77 (#3%fx-/wraparound
                                                                                                          x2%24
                                                                                                          1)])
                                                                                              (#3%fx*/wraparound
                                                                                                a%77
                                                                                                s%4))])
                                                                                  (#3%fx+/wraparound
                                                                                    a%78
                                                                                    y2%25))])
                                                                      a%79)])
                                                          (main:S3Fast.notElemI
                                                            a%80
                                                            main:S3Fast.visited))]))]))]))]))))])
                     (let ([k4%37 (let ([x2%31 (#3%fx+/wraparound x%8 1)])
                                    (let ([y2%32 (#3%fx+/wraparound
                                                   y%9
                                                   2)])
                                      (let ([cb%33 (if (#3%fx>= x2%31 1)
                                                       1
                                                       0)])
                                        (case cb%33
                                          [(0) 0]
                                          [else
                                           (let ([cb%34 (if (#3%fx<=
                                                              x2%31
                                                              s%4)
                                                            1
                                                            0)])
                                             (case cb%34
                                               [(0) 0]
                                               [else
                                                (let ([cb%35 (if (#3%fx>=
                                                                   y2%32
                                                                   1)
                                                                 1
                                                                 0)])
                                                  (case cb%35
                                                    [(0) 0]
                                                    [else
                                                     (let ([cb%36 (if (#3%fx<=
                                                                        y2%32
                                                                        s%4)
                                                                      1
                                                                      0)])
                                                       (case cb%36
                                                         [(0) 0]
                                                         [else
                                                          (let ([a%84 (let ([a%83 (let ([a%82 (let ([a%81 (#3%fx-/wraparound
                                                                                                            x2%31
                                                                                                            1)])
                                                                                                (#3%fx*/wraparound
                                                                                                  a%81
                                                                                                  s%4))])
                                                                                    (#3%fx+/wraparound
                                                                                      a%82
                                                                                      y2%32))])
                                                                        a%83)])
                                                            (main:S3Fast.notElemI
                                                              a%84
                                                              main:S3Fast.visited))]))]))]))]))))])
                       (let ([k5%44 (let ([x2%38 (#3%fx-/wraparound
                                                   x%8
                                                   2)])
                                      (let ([y2%39 (#3%fx-/wraparound
                                                     y%9
                                                     1)])
                                        (let ([cb%40 (if (#3%fx>= x2%38 1)
                                                         1
                                                         0)])
                                          (case cb%40
                                            [(0) 0]
                                            [else
                                             (let ([cb%41 (if (#3%fx<=
                                                                x2%38
                                                                s%4)
                                                              1
                                                              0)])
                                               (case cb%41
                                                 [(0) 0]
                                                 [else
                                                  (let ([cb%42 (if (#3%fx>=
                                                                     y2%39
                                                                     1)
                                                                   1
                                                                   0)])
                                                    (case cb%42
                                                      [(0) 0]
                                                      [else
                                                       (let ([cb%43 (if (#3%fx<=
                                                                          y2%39
                                                                          s%4)
                                                                        1
                                                                        0)])
                                                         (case cb%43
                                                           [(0) 0]
                                                           [else
                                                            (let ([a%88 (let ([a%87 (let ([a%86 (let ([a%85 (#3%fx-/wraparound
                                                                                                              x2%38
                                                                                                              1)])
                                                                                                  (#3%fx*/wraparound
                                                                                                    a%85
                                                                                                    s%4))])
                                                                                      (#3%fx+/wraparound
                                                                                        a%86
                                                                                        y2%39))])
                                                                          a%87)])
                                                              (main:S3Fast.notElemI
                                                                a%88
                                                                main:S3Fast.visited))]))]))]))]))))])
                         (let ([k6%51 (let ([x2%45 (#3%fx-/wraparound
                                                     x%8
                                                     2)])
                                        (let ([y2%46 (#3%fx+/wraparound
                                                       y%9
                                                       1)])
                                          (let ([cb%47 (if (#3%fx>=
                                                             x2%45
                                                             1)
                                                           1
                                                           0)])
                                            (case cb%47
                                              [(0) 0]
                                              [else
                                               (let ([cb%48 (if (#3%fx<=
                                                                  x2%45
                                                                  s%4)
                                                                1
                                                                0)])
                                                 (case cb%48
                                                   [(0) 0]
                                                   [else
                                                    (let ([cb%49 (if (#3%fx>=
                                                                       y2%46
                                                                       1)
                                                                     1
                                                                     0)])
                                                      (case cb%49
                                                        [(0) 0]
                                                        [else
                                                         (let ([cb%50 (if (#3%fx<=
                                                                            y2%46
                                                                            s%4)
                                                                          1
                                                                          0)])
                                                           (case cb%50
                                                             [(0) 0]
                                                             [else
                                                              (let ([a%92 (let ([a%91 (let ([a%90 (let ([a%89 (#3%fx-/wraparound
                                                                                                                x2%45
                                                                                                                1)])
                                                                                                    (#3%fx*/wraparound
                                                                                                      a%89
                                                                                                      s%4))])
                                                                                        (#3%fx+/wraparound
                                                                                          a%90
                                                                                          y2%46))])
                                                                            a%91)])
                                                                (main:S3Fast.notElemI
                                                                  a%92
                                                                  main:S3Fast.visited))]))]))]))]))))])
                           (let ([k7%58 (let ([x2%52 (#3%fx+/wraparound
                                                       x%8
                                                       2)])
                                          (let ([y2%53 (#3%fx-/wraparound
                                                         y%9
                                                         1)])
                                            (let ([cb%54 (if (#3%fx>=
                                                               x2%52
                                                               1)
                                                             1
                                                             0)])
                                              (case cb%54
                                                [(0) 0]
                                                [else
                                                 (let ([cb%55 (if (#3%fx<=
                                                                    x2%52
                                                                    s%4)
                                                                  1
                                                                  0)])
                                                   (case cb%55
                                                     [(0) 0]
                                                     [else
                                                      (let ([cb%56 (if (#3%fx>=
                                                                         y2%53
                                                                         1)
                                                                       1
                                                                       0)])
                                                        (case cb%56
                                                          [(0) 0]
                                                          [else
                                                           (let ([cb%57 (if (#3%fx<=
                                                                              y2%53
                                                                              s%4)
                                                                            1
                                                                            0)])
                                                             (case cb%57
                                                               [(0) 0]
                                                               [else
                                                                (let ([a%96 (let ([a%95 (let ([a%94 (let ([a%93 (#3%fx-/wraparound
                                                                                                                  x2%52
                                                                                                                  1)])
                                                                                                      (#3%fx*/wraparound
                                                                                                        a%93
                                                                                                        s%4))])
                                                                                          (#3%fx+/wraparound
                                                                                            a%94
                                                                                            y2%53))])
                                                                              a%95)])
                                                                  (main:S3Fast.notElemI
                                                                    a%96
                                                                    main:S3Fast.visited))]))]))]))]))))])
                             (let ([k8%65 (let ([x2%59 (#3%fx+/wraparound
                                                         x%8
                                                         2)])
                                            (let ([y2%60 (#3%fx+/wraparound
                                                           y%9
                                                           1)])
                                              (let ([cb%61 (if (#3%fx>=
                                                                 x2%59
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%61
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%62 (if (#3%fx<=
                                                                      x2%59
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%62
                                                       [(0) 0]
                                                       [else
                                                        (let ([cb%63 (if (#3%fx>=
                                                                           y2%60
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%63
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%64 (if (#3%fx<=
                                                                                y2%60
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%64
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([a%100 (let ([a%99 (let ([a%98 (let ([a%97 (#3%fx-/wraparound
                                                                                                                     x2%59
                                                                                                                     1)])
                                                                                                         (#3%fx*/wraparound
                                                                                                           a%97
                                                                                                           s%4))])
                                                                                             (#3%fx+/wraparound
                                                                                               a%98
                                                                                               y2%60))])
                                                                                 a%99)])
                                                                    (main:S3Fast.notElemI
                                                                      a%100
                                                                      main:S3Fast.visited))]))]))]))]))))])
                               (let ([a%101 (#3%fx-/wraparound n%0 1)])
                                 (let ([a%102 (#3%fx+/wraparound i%1 1)])
                                   (let ([a%110 (let ([a%109 (let ([a%108 (let ([a%107 (let ([a%106 (let ([a%105 (let ([a%104 (let ([a%103 (#3%fx+/wraparound
                                                                                                                                             k1%16
                                                                                                                                             k2%23)])
                                                                                                                                (#3%fx+/wraparound
                                                                                                                                  a%103
                                                                                                                                  k3%30))])
                                                                                                                   (#3%fx+/wraparound
                                                                                                                     a%104
                                                                                                                     k4%37))])
                                                                                                      (#3%fx+/wraparound
                                                                                                        a%105
                                                                                                        k5%44))])
                                                                                         (#3%fx+/wraparound
                                                                                           a%106
                                                                                           k6%51))])
                                                                            (#3%fx+/wraparound
                                                                              a%107
                                                                              k7%58))])
                                                               (#3%fx+/wraparound
                                                                 a%108
                                                                 k8%65))])
                                                  (#3%fx+/wraparound
                                                    acc%5
                                                    a%109))])
                                     (main:S3Fast.knightsWB a%101 a%102
                                       arr%2 mask%3 s%4
                                       a%110)))))))))))))))])))
  (define main:S3Fast.knightsWC
    (lambda (n%0 i%1 arr%2 mask%3 s%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([t%7 (let ([a%66 (#3%fxlogand i%1 mask%3)])
                      (let ([%o (#3%fx* a%66 8)])
                        (#3%fxlogor
                          (#3%fxsll/wraparound
                            (#3%bytevector-u32-native-ref
                              arr%2
                              (#3%fx+ %o 4))
                            32)
                          (#3%bytevector-u32-native-ref arr%2 %o))))])
           (let ([x%8 (let ([a%67 (#3%fxquotient t%7 s%4)])
                        (#3%fx+/wraparound a%67 1))])
             (let ([y%9 (let ([a%68 (#3%fxremainder t%7 s%4)])
                          (#3%fx+/wraparound a%68 1))])
               (let ([k1%16 (let ([x2%10 (#3%fx-/wraparound x%8 1)])
                              (let ([y2%11 (#3%fx-/wraparound y%9 2)])
                                (let ([cb%12 (if (#3%fx>= x2%10 1) 1 0)])
                                  (case cb%12
                                    [(0) 0]
                                    [else
                                     (let ([cb%13 (if (#3%fx<= x2%10 s%4)
                                                      1
                                                      0)])
                                       (case cb%13
                                         [(0) 0]
                                         [else
                                          (let ([cb%14 (if (#3%fx>=
                                                             y2%11
                                                             1)
                                                           1
                                                           0)])
                                            (case cb%14
                                              [(0) 0]
                                              [else
                                               (let ([cb%15 (if (#3%fx<=
                                                                  y2%11
                                                                  s%4)
                                                                1
                                                                0)])
                                                 (case cb%15
                                                   [(0) 0]
                                                   [else
                                                    (let ([a%72 (let ([a%71 (let ([a%70 (let ([a%69 (#3%fx-/wraparound
                                                                                                      x2%10
                                                                                                      1)])
                                                                                          (#3%fx*/wraparound
                                                                                            a%69
                                                                                            s%4))])
                                                                              (#3%fx+/wraparound
                                                                                a%70
                                                                                y2%11))])
                                                                  a%71)])
                                                      (main:S3Fast.notElemI
                                                        a%72
                                                        main:S3Fast.visited))]))]))]))]))))])
                 (let ([k2%23 (let ([x2%17 (#3%fx+/wraparound x%8 1)])
                                (let ([y2%18 (#3%fx-/wraparound y%9 2)])
                                  (let ([cb%19 (if (#3%fx>= x2%17 1) 1 0)])
                                    (case cb%19
                                      [(0) 0]
                                      [else
                                       (let ([cb%20 (if (#3%fx<= x2%17 s%4)
                                                        1
                                                        0)])
                                         (case cb%20
                                           [(0) 0]
                                           [else
                                            (let ([cb%21 (if (#3%fx>=
                                                               y2%18
                                                               1)
                                                             1
                                                             0)])
                                              (case cb%21
                                                [(0) 0]
                                                [else
                                                 (let ([cb%22 (if (#3%fx<=
                                                                    y2%18
                                                                    s%4)
                                                                  1
                                                                  0)])
                                                   (case cb%22
                                                     [(0) 0]
                                                     [else
                                                      (let ([a%76 (let ([a%75 (let ([a%74 (let ([a%73 (#3%fx-/wraparound
                                                                                                        x2%17
                                                                                                        1)])
                                                                                            (#3%fx*/wraparound
                                                                                              a%73
                                                                                              s%4))])
                                                                                (#3%fx+/wraparound
                                                                                  a%74
                                                                                  y2%18))])
                                                                    a%75)])
                                                        (main:S3Fast.notElemI
                                                          a%76
                                                          main:S3Fast.visited))]))]))]))]))))])
                   (let ([k3%30 (let ([x2%24 (#3%fx-/wraparound x%8 1)])
                                  (let ([y2%25 (#3%fx+/wraparound y%9 2)])
                                    (let ([cb%26 (if (#3%fx>= x2%24 1)
                                                     1
                                                     0)])
                                      (case cb%26
                                        [(0) 0]
                                        [else
                                         (let ([cb%27 (if (#3%fx<=
                                                            x2%24
                                                            s%4)
                                                          1
                                                          0)])
                                           (case cb%27
                                             [(0) 0]
                                             [else
                                              (let ([cb%28 (if (#3%fx>=
                                                                 y2%25
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%28
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%29 (if (#3%fx<=
                                                                      y2%25
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%29
                                                       [(0) 0]
                                                       [else
                                                        (let ([a%80 (let ([a%79 (let ([a%78 (let ([a%77 (#3%fx-/wraparound
                                                                                                          x2%24
                                                                                                          1)])
                                                                                              (#3%fx*/wraparound
                                                                                                a%77
                                                                                                s%4))])
                                                                                  (#3%fx+/wraparound
                                                                                    a%78
                                                                                    y2%25))])
                                                                      a%79)])
                                                          (main:S3Fast.notElemI
                                                            a%80
                                                            main:S3Fast.visited))]))]))]))]))))])
                     (let ([k4%37 (let ([x2%31 (#3%fx+/wraparound x%8 1)])
                                    (let ([y2%32 (#3%fx+/wraparound
                                                   y%9
                                                   2)])
                                      (let ([cb%33 (if (#3%fx>= x2%31 1)
                                                       1
                                                       0)])
                                        (case cb%33
                                          [(0) 0]
                                          [else
                                           (let ([cb%34 (if (#3%fx<=
                                                              x2%31
                                                              s%4)
                                                            1
                                                            0)])
                                             (case cb%34
                                               [(0) 0]
                                               [else
                                                (let ([cb%35 (if (#3%fx>=
                                                                   y2%32
                                                                   1)
                                                                 1
                                                                 0)])
                                                  (case cb%35
                                                    [(0) 0]
                                                    [else
                                                     (let ([cb%36 (if (#3%fx<=
                                                                        y2%32
                                                                        s%4)
                                                                      1
                                                                      0)])
                                                       (case cb%36
                                                         [(0) 0]
                                                         [else
                                                          (let ([a%84 (let ([a%83 (let ([a%82 (let ([a%81 (#3%fx-/wraparound
                                                                                                            x2%31
                                                                                                            1)])
                                                                                                (#3%fx*/wraparound
                                                                                                  a%81
                                                                                                  s%4))])
                                                                                    (#3%fx+/wraparound
                                                                                      a%82
                                                                                      y2%32))])
                                                                        a%83)])
                                                            (main:S3Fast.notElemI
                                                              a%84
                                                              main:S3Fast.visited))]))]))]))]))))])
                       (let ([k5%44 (let ([x2%38 (#3%fx-/wraparound
                                                   x%8
                                                   2)])
                                      (let ([y2%39 (#3%fx-/wraparound
                                                     y%9
                                                     1)])
                                        (let ([cb%40 (if (#3%fx>= x2%38 1)
                                                         1
                                                         0)])
                                          (case cb%40
                                            [(0) 0]
                                            [else
                                             (let ([cb%41 (if (#3%fx<=
                                                                x2%38
                                                                s%4)
                                                              1
                                                              0)])
                                               (case cb%41
                                                 [(0) 0]
                                                 [else
                                                  (let ([cb%42 (if (#3%fx>=
                                                                     y2%39
                                                                     1)
                                                                   1
                                                                   0)])
                                                    (case cb%42
                                                      [(0) 0]
                                                      [else
                                                       (let ([cb%43 (if (#3%fx<=
                                                                          y2%39
                                                                          s%4)
                                                                        1
                                                                        0)])
                                                         (case cb%43
                                                           [(0) 0]
                                                           [else
                                                            (let ([a%88 (let ([a%87 (let ([a%86 (let ([a%85 (#3%fx-/wraparound
                                                                                                              x2%38
                                                                                                              1)])
                                                                                                  (#3%fx*/wraparound
                                                                                                    a%85
                                                                                                    s%4))])
                                                                                      (#3%fx+/wraparound
                                                                                        a%86
                                                                                        y2%39))])
                                                                          a%87)])
                                                              (main:S3Fast.notElemI
                                                                a%88
                                                                main:S3Fast.visited))]))]))]))]))))])
                         (let ([k6%51 (let ([x2%45 (#3%fx-/wraparound
                                                     x%8
                                                     2)])
                                        (let ([y2%46 (#3%fx+/wraparound
                                                       y%9
                                                       1)])
                                          (let ([cb%47 (if (#3%fx>=
                                                             x2%45
                                                             1)
                                                           1
                                                           0)])
                                            (case cb%47
                                              [(0) 0]
                                              [else
                                               (let ([cb%48 (if (#3%fx<=
                                                                  x2%45
                                                                  s%4)
                                                                1
                                                                0)])
                                                 (case cb%48
                                                   [(0) 0]
                                                   [else
                                                    (let ([cb%49 (if (#3%fx>=
                                                                       y2%46
                                                                       1)
                                                                     1
                                                                     0)])
                                                      (case cb%49
                                                        [(0) 0]
                                                        [else
                                                         (let ([cb%50 (if (#3%fx<=
                                                                            y2%46
                                                                            s%4)
                                                                          1
                                                                          0)])
                                                           (case cb%50
                                                             [(0) 0]
                                                             [else
                                                              (let ([a%92 (let ([a%91 (let ([a%90 (let ([a%89 (#3%fx-/wraparound
                                                                                                                x2%45
                                                                                                                1)])
                                                                                                    (#3%fx*/wraparound
                                                                                                      a%89
                                                                                                      s%4))])
                                                                                        (#3%fx+/wraparound
                                                                                          a%90
                                                                                          y2%46))])
                                                                            a%91)])
                                                                (main:S3Fast.notElemI
                                                                  a%92
                                                                  main:S3Fast.visited))]))]))]))]))))])
                           (let ([k7%58 (let ([x2%52 (#3%fx+/wraparound
                                                       x%8
                                                       2)])
                                          (let ([y2%53 (#3%fx-/wraparound
                                                         y%9
                                                         1)])
                                            (let ([cb%54 (if (#3%fx>=
                                                               x2%52
                                                               1)
                                                             1
                                                             0)])
                                              (case cb%54
                                                [(0) 0]
                                                [else
                                                 (let ([cb%55 (if (#3%fx<=
                                                                    x2%52
                                                                    s%4)
                                                                  1
                                                                  0)])
                                                   (case cb%55
                                                     [(0) 0]
                                                     [else
                                                      (let ([cb%56 (if (#3%fx>=
                                                                         y2%53
                                                                         1)
                                                                       1
                                                                       0)])
                                                        (case cb%56
                                                          [(0) 0]
                                                          [else
                                                           (let ([cb%57 (if (#3%fx<=
                                                                              y2%53
                                                                              s%4)
                                                                            1
                                                                            0)])
                                                             (case cb%57
                                                               [(0) 0]
                                                               [else
                                                                (let ([a%96 (let ([a%95 (let ([a%94 (let ([a%93 (#3%fx-/wraparound
                                                                                                                  x2%52
                                                                                                                  1)])
                                                                                                      (#3%fx*/wraparound
                                                                                                        a%93
                                                                                                        s%4))])
                                                                                          (#3%fx+/wraparound
                                                                                            a%94
                                                                                            y2%53))])
                                                                              a%95)])
                                                                  (main:S3Fast.notElemI
                                                                    a%96
                                                                    main:S3Fast.visited))]))]))]))]))))])
                             (let ([k8%65 (let ([x2%59 (#3%fx+/wraparound
                                                         x%8
                                                         2)])
                                            (let ([y2%60 (#3%fx+/wraparound
                                                           y%9
                                                           1)])
                                              (let ([cb%61 (if (#3%fx>=
                                                                 x2%59
                                                                 1)
                                                               1
                                                               0)])
                                                (case cb%61
                                                  [(0) 0]
                                                  [else
                                                   (let ([cb%62 (if (#3%fx<=
                                                                      x2%59
                                                                      s%4)
                                                                    1
                                                                    0)])
                                                     (case cb%62
                                                       [(0) 0]
                                                       [else
                                                        (let ([cb%63 (if (#3%fx>=
                                                                           y2%60
                                                                           1)
                                                                         1
                                                                         0)])
                                                          (case cb%63
                                                            [(0) 0]
                                                            [else
                                                             (let ([cb%64 (if (#3%fx<=
                                                                                y2%60
                                                                                s%4)
                                                                              1
                                                                              0)])
                                                               (case cb%64
                                                                 [(0) 0]
                                                                 [else
                                                                  (let ([a%100 (let ([a%99 (let ([a%98 (let ([a%97 (#3%fx-/wraparound
                                                                                                                     x2%59
                                                                                                                     1)])
                                                                                                         (#3%fx*/wraparound
                                                                                                           a%97
                                                                                                           s%4))])
                                                                                             (#3%fx+/wraparound
                                                                                               a%98
                                                                                               y2%60))])
                                                                                 a%99)])
                                                                    (main:S3Fast.notElemI
                                                                      a%100
                                                                      main:S3Fast.visited))]))]))]))]))))])
                               (let ([a%101 (#3%fx-/wraparound n%0 1)])
                                 (let ([a%102 (#3%fx+/wraparound i%1 1)])
                                   (let ([a%110 (let ([a%109 (let ([a%108 (let ([a%107 (let ([a%106 (let ([a%105 (let ([a%104 (let ([a%103 (#3%fx+/wraparound
                                                                                                                                             k1%16
                                                                                                                                             k2%23)])
                                                                                                                                (#3%fx+/wraparound
                                                                                                                                  a%103
                                                                                                                                  k3%30))])
                                                                                                                   (#3%fx+/wraparound
                                                                                                                     a%104
                                                                                                                     k4%37))])
                                                                                                      (#3%fx+/wraparound
                                                                                                        a%105
                                                                                                        k5%44))])
                                                                                         (#3%fx+/wraparound
                                                                                           a%106
                                                                                           k6%51))])
                                                                            (#3%fx+/wraparound
                                                                              a%107
                                                                              k7%58))])
                                                               (#3%fx+/wraparound
                                                                 a%108
                                                                 k8%65))])
                                                  (#3%fx+/wraparound
                                                    acc%5
                                                    a%109))])
                                     (main:S3Fast.knightsWC a%101 a%102
                                       arr%2 mask%3 s%4
                                       a%110)))))))))))))))])))
  (define main:S3Fast.tjLookupA
    (lambda (n%0 i%1 arr%2 mask%3 t%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([v%7 (let ([a%9 (let ([a%8 (#3%fxlogand i%1 mask%3)])
                                 (#3%bytevector-s64-native-ref
                                   arr%2
                                   (#3%fx* a%8 8)))])
                      (main:S3Fast.lookupT a%9 t%4))])
           (let ([a%10 (#3%fx-/wraparound n%0 1)])
             (let ([a%11 (#3%fx+/wraparound i%1 1)])
               (let ([a%12 (#3%fx+/wraparound acc%5 v%7)])
                 (main:S3Fast.tjLookupA a%10 a%11 arr%2 mask%3 t%4
                   a%12)))))])))
  (define main:S3Fast.tjLookupB
    (lambda (n%0 i%1 arr%2 mask%3 t%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([v%7 (let ([a%9 (let ([a%8 (#3%fxlogand i%1 mask%3)])
                                 (#3%bytevector-s64-native-ref
                                   arr%2
                                   (#3%fx* a%8 8)))])
                      (main:S3Fast.lookupT a%9 t%4))])
           (let ([a%10 (#3%fx-/wraparound n%0 1)])
             (let ([a%11 (#3%fx+/wraparound i%1 1)])
               (let ([a%12 (#3%fx+/wraparound acc%5 v%7)])
                 (main:S3Fast.tjLookupB a%10 a%11 arr%2 mask%3 t%4
                   a%12)))))])))
  (define main:S3Fast.tjLookupC
    (lambda (n%0 i%1 arr%2 mask%3 t%4 acc%5)
      (case n%0
        [(0) acc%5]
        [else
         (let ([v%7 (let ([a%9 (let ([a%8 (#3%fxlogand i%1 mask%3)])
                                 (#3%bytevector-s64-native-ref
                                   arr%2
                                   (#3%fx* a%8 8)))])
                      (main:S3Fast.lookupT a%9 t%4))])
           (let ([a%10 (#3%fx-/wraparound n%0 1)])
             (let ([a%11 (#3%fx+/wraparound i%1 1)])
               (let ([a%12 (#3%fx+/wraparound acc%5 v%7)])
                 (main:S3Fast.tjLookupC a%10 a%11 arr%2 mask%3 t%4
                   a%12)))))])))
  (define main:S3Fast.tjInsA
    (lambda (n%0 b%1 arr%2 mask%3 acc%4)
      (case n%0
        [(0) acc%4]
        [else
         (let ([t%6 (let ([a%8 (#3%fx+/wraparound b%1 256)])
                      (let ([a%9 2])
                        (main:S3Fast.insRound arr%2 b%1 a%8 b%1 mask%3
                          a%9)))])
           (let ([w%7 (main:S3Fast.walk t%6 0)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound b%1 256)])
                 (let ([a%12 (#3%fx+/wraparound acc%4 w%7)])
                   (main:S3Fast.tjInsA a%10 a%11 arr%2 mask%3
                     a%12))))))])))
  (define main:S3Fast.tjInsB
    (lambda (n%0 b%1 arr%2 mask%3 acc%4)
      (case n%0
        [(0) acc%4]
        [else
         (let ([t%6 (let ([a%8 (#3%fx+/wraparound b%1 256)])
                      (let ([a%9 2])
                        (main:S3Fast.insRound arr%2 b%1 a%8 b%1 mask%3
                          a%9)))])
           (let ([w%7 (main:S3Fast.walk t%6 0)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound b%1 256)])
                 (let ([a%12 (#3%fx+/wraparound acc%4 w%7)])
                   (main:S3Fast.tjInsB a%10 a%11 arr%2 mask%3
                     a%12))))))])))
  (define main:S3Fast.tjInsC
    (lambda (n%0 b%1 arr%2 mask%3 acc%4)
      (case n%0
        [(0) acc%4]
        [else
         (let ([t%6 (let ([a%8 (#3%fx+/wraparound b%1 256)])
                      (let ([a%9 2])
                        (main:S3Fast.insRound arr%2 b%1 a%8 b%1 mask%3
                          a%9)))])
           (let ([w%7 (main:S3Fast.walk t%6 0)])
             (let ([a%10 (#3%fx-/wraparound n%0 1)])
               (let ([a%11 (#3%fx+/wraparound b%1 256)])
                 (let ([a%12 (#3%fx+/wraparound acc%4 w%7)])
                   (main:S3Fast.tjInsC a%10 a%11 arr%2 mask%3
                     a%12))))))]))))
