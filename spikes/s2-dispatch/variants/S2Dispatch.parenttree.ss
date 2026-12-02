;;; Variant parenttree of baseline/S2Dispatch.ss (made by edit.ss).
;;; T20's con rtds have field-less, non-sealed parents that form a
;;; balanced tree (%ptree); a K = 20 record part is a tree of
;;; (record? S NODE) tests. Documented API, objects unchanged, but
;;; a con rtd with a parent is against spec 8.1 / D200. Other parts
;;; as the baseline. Needs S2Lib.parenttree.ss.
;;; Rows: s2.dispatch.*.parenttree.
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
             [%ptree (lambda (x)
                       (define (sym . parts)
                         (string->symbol
                           (apply
                             string-append
                             (map (lambda (p)
                                    (if (number? p) (number->string p) p))
                                  parts))))
                       (define (node lo hi k)
                         (make-record-type-descriptor (sym "s2:node" k "-" lo "-" hi)
                           (parent-of lo hi k)
                           (sym "s2:node" k "-" lo "-" hi "%pt") #f #f
                           (cons 0 0)))
                       (define (parent-of lo hi k)
                         (let loop ([a 0] [b k])
                           (let ([m (+ a (quotient (- b a) 2))])
                             (cond
                               [(or (and (= lo a) (= hi m))
                                    (and (= lo m) (= hi b)))
                                (if (and (= a 0) (= b k)) #f (node a b k))]
                               [(< lo m) (loop a m)]
                               [else (loop m b)]))))
                       (syntax-case x ()
                         [(k kind lo hi n)
                          (eq? (syntax->datum #'kind) 'node)
                          (datum->syntax
                            #'k
                            (list
                              'quote
                              (node
                                (syntax->datum #'lo)
                                (syntax->datum #'hi)
                                (syntax->datum #'n))))]
                         [(k kind uid name n tag kk)
                          (eq? (syntax->datum #'kind) 'con)
                          (let ([n (syntax->datum #'n)]
                                [tag (syntax->datum #'tag)])
                            (datum->syntax
                              #'k
                              (list
                                'quote
                                (make-record-type-descriptor (syntax->datum #'name)
                                  (parent-of
                                    tag
                                    (+ tag 1)
                                    (syntax->datum #'kk))
                                  (sym (syntax->datum #'uid) "%pt") #t #f
                                  (cons n (- (expt 2 n) 1))))))]))])
  (define main:S2Dispatch.goK2uA
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A2%rtd%0d3da89c0a7d0a68"
                               main:S2Lib.A2%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A2%rtd%0d3da89c0a7d0a68"
                                        main:S2Lib.A2%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%10 (prim:-^ n%0 1)])
                            (let ([a%11 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK2uA a%10 rest%6 a%11))))]
                       [else
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B2%rtd%169baeb4408a186b"
                                        main:S2Lib.B2%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%12 (prim:-^ n%0 1)])
                            (let ([a%13 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK2uA
                                a%12
                                rest%6
                                a%13))))]))))
               acc%2))])))
  (define main:S2Dispatch.goK2uB
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A2%rtd%0d3da89c0a7d0a68"
                               main:S2Lib.A2%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A2%rtd%0d3da89c0a7d0a68"
                                        main:S2Lib.A2%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%10 (prim:-^ n%0 1)])
                            (let ([a%11 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK2uB a%10 rest%6 a%11))))]
                       [else
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B2%rtd%169baeb4408a186b"
                                        main:S2Lib.B2%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%12 (prim:-^ n%0 1)])
                            (let ([a%13 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK2uB
                                a%12
                                rest%6
                                a%13))))]))))
               acc%2))])))
  (define main:S2Dispatch.goK2uC
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A2%rtd%0d3da89c0a7d0a68"
                               main:S2Lib.A2%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A2%rtd%0d3da89c0a7d0a68"
                                        main:S2Lib.A2%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%10 (prim:-^ n%0 1)])
                            (let ([a%11 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK2uC a%10 rest%6 a%11))))]
                       [else
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B2%rtd%169baeb4408a186b"
                                        main:S2Lib.B2%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%12 (prim:-^ n%0 1)])
                            (let ([a%13 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK2uC
                                a%12
                                rest%6
                                a%13))))]))))
               acc%2))])))
  (define main:S2Dispatch.loopK2uA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK2uA m%2 main:S2Lib.pat2u 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK2uB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK2uB m%2 main:S2Lib.pat2u 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK2uC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK2uC m%2 main:S2Lib.pat2u 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goK5uA
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5uA a%13 rest%6 a%14))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                        main:S2Lib.B5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%15 (prim:-^ n%0 1)])
                            (let ([a%16 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5uA a%15 rest%6 a%16))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%17 (prim:-^ n%0 1)])
                            (let ([a%18 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5uA a%17 rest%6 a%18))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%19 (prim:-^ n%0 1)])
                            (let ([a%20 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5uA a%19 rest%6 a%20))))]
                       [else
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%21 (prim:-^ n%0 1)])
                            (let ([a%22 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5uA
                                a%21
                                rest%6
                                a%22))))]))))
               acc%2))])))
  (define main:S2Dispatch.goK5uB
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5uB a%13 rest%6 a%14))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                        main:S2Lib.B5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%15 (prim:-^ n%0 1)])
                            (let ([a%16 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5uB a%15 rest%6 a%16))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%17 (prim:-^ n%0 1)])
                            (let ([a%18 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5uB a%17 rest%6 a%18))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%19 (prim:-^ n%0 1)])
                            (let ([a%20 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5uB a%19 rest%6 a%20))))]
                       [else
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%21 (prim:-^ n%0 1)])
                            (let ([a%22 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5uB
                                a%21
                                rest%6
                                a%22))))]))))
               acc%2))])))
  (define main:S2Dispatch.goK5uC
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5uC a%13 rest%6 a%14))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                        main:S2Lib.B5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%15 (prim:-^ n%0 1)])
                            (let ([a%16 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5uC a%15 rest%6 a%16))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%17 (prim:-^ n%0 1)])
                            (let ([a%18 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5uC a%17 rest%6 a%18))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%19 (prim:-^ n%0 1)])
                            (let ([a%20 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5uC a%19 rest%6 a%20))))]
                       [else
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%21 (prim:-^ n%0 1)])
                            (let ([a%22 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5uC
                                a%21
                                rest%6
                                a%22))))]))))
               acc%2))])))
  (define main:S2Dispatch.loopK5uA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5uA m%2 main:S2Lib.pat5u 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK5uB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5uB m%2 main:S2Lib.pat5u 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK5uC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5uC m%2 main:S2Lib.pat5u 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goK5fA
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5fA a%13 rest%6 a%14))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                        main:S2Lib.B5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%15 (prim:-^ n%0 1)])
                            (let ([a%16 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5fA a%15 rest%6 a%16))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%17 (prim:-^ n%0 1)])
                            (let ([a%18 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5fA a%17 rest%6 a%18))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%19 (prim:-^ n%0 1)])
                            (let ([a%20 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5fA a%19 rest%6 a%20))))]
                       [else
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%21 (prim:-^ n%0 1)])
                            (let ([a%22 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5fA
                                a%21
                                rest%6
                                a%22))))]))))
               acc%2))])))
  (define main:S2Dispatch.goK5fB
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5fB a%13 rest%6 a%14))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                        main:S2Lib.B5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%15 (prim:-^ n%0 1)])
                            (let ([a%16 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5fB a%15 rest%6 a%16))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%17 (prim:-^ n%0 1)])
                            (let ([a%18 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5fB a%17 rest%6 a%18))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%19 (prim:-^ n%0 1)])
                            (let ([a%20 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5fB a%19 rest%6 a%20))))]
                       [else
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%21 (prim:-^ n%0 1)])
                            (let ([a%22 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5fB
                                a%21
                                rest%6
                                a%22))))]))))
               acc%2))])))
  (define main:S2Dispatch.goK5fC
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5fC a%13 rest%6 a%14))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                        main:S2Lib.B5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%15 (prim:-^ n%0 1)])
                            (let ([a%16 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5fC a%15 rest%6 a%16))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%17 (prim:-^ n%0 1)])
                            (let ([a%18 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5fC a%17 rest%6 a%18))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%19 (prim:-^ n%0 1)])
                            (let ([a%20 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5fC a%19 rest%6 a%20))))]
                       [else
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%21 (prim:-^ n%0 1)])
                            (let ([a%22 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5fC
                                a%21
                                rest%6
                                a%22))))]))))
               acc%2))])))
  (define main:S2Dispatch.loopK5fA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5fA m%2 main:S2Lib.pat5f 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK5fB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5fB m%2 main:S2Lib.pat5f 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK5fC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5fC m%2 main:S2Lib.pat5f 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goK5lA
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5lA a%13 rest%6 a%14))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                        main:S2Lib.B5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%15 (prim:-^ n%0 1)])
                            (let ([a%16 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5lA a%15 rest%6 a%16))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%17 (prim:-^ n%0 1)])
                            (let ([a%18 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5lA a%17 rest%6 a%18))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%19 (prim:-^ n%0 1)])
                            (let ([a%20 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5lA a%19 rest%6 a%20))))]
                       [else
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%21 (prim:-^ n%0 1)])
                            (let ([a%22 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5lA
                                a%21
                                rest%6
                                a%22))))]))))
               acc%2))])))
  (define main:S2Dispatch.goK5lB
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5lB a%13 rest%6 a%14))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                        main:S2Lib.B5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%15 (prim:-^ n%0 1)])
                            (let ([a%16 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5lB a%15 rest%6 a%16))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%17 (prim:-^ n%0 1)])
                            (let ([a%18 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5lB a%17 rest%6 a%18))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%19 (prim:-^ n%0 1)])
                            (let ([a%20 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5lB a%19 rest%6 a%20))))]
                       [else
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%21 (prim:-^ n%0 1)])
                            (let ([a%22 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5lB
                                a%21
                                rest%6
                                a%22))))]))))
               acc%2))])))
  (define main:S2Dispatch.goK5lC
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([%r (record-rtd x1%7)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%8 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5lC a%13 rest%6 a%14))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                        main:S2Lib.B5%rtd
                                        1)
                                      0)
                                     x1%7)])
                          (let ([a%15 (prim:-^ n%0 1)])
                            (let ([a%16 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5lC a%15 rest%6 a%16))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%17 (prim:-^ n%0 1)])
                            (let ([a%18 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5lC a%17 rest%6 a%18))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%19 (prim:-^ n%0 1)])
                            (let ([a%20 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5lC a%19 rest%6 a%20))))]
                       [else
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%7)])
                          (let ([a%21 (prim:-^ n%0 1)])
                            (let ([a%22 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5lC
                                a%21
                                rest%6
                                a%22))))]))))
               acc%2))])))
  (define main:S2Dispatch.loopK5lA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5lA m%2 main:S2Lib.pat5l 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK5lB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5lB m%2 main:S2Lib.pat5l 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK5lC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5lC m%2 main:S2Lib.pat5l 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goK5rA
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (let ([%r (record-rtd x1%8)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%8)])
                          (let ([a%14 (prim:-^ n%0 1)])
                            (let ([a%15 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5rA
                                a%14
                                rest%7
                                a%15
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                         main:S2Lib.B5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%16 (prim:-^ n%0 1)])
                            (let ([a%17 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5rA
                                a%16
                                rest%7
                                a%17
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%18 (prim:-^ n%0 1)])
                            (let ([a%19 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5rA
                                a%18
                                rest%7
                                a%19
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%20 (prim:-^ n%0 1)])
                            (let ([a%21 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5rA
                                a%20
                                rest%7
                                a%21
                                head%3))))]
                       [else
                        (let ([a%13 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%22 (prim:-^ n%0 1)])
                            (let ([a%23 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5rA
                                a%22
                                rest%7
                                a%23
                                head%3))))]))))
               (main:S2Dispatch.goK5rA n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.goK5rB
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (let ([%r (record-rtd x1%8)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%8)])
                          (let ([a%14 (prim:-^ n%0 1)])
                            (let ([a%15 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5rB
                                a%14
                                rest%7
                                a%15
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                         main:S2Lib.B5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%16 (prim:-^ n%0 1)])
                            (let ([a%17 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5rB
                                a%16
                                rest%7
                                a%17
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%18 (prim:-^ n%0 1)])
                            (let ([a%19 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5rB
                                a%18
                                rest%7
                                a%19
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%20 (prim:-^ n%0 1)])
                            (let ([a%21 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5rB
                                a%20
                                rest%7
                                a%21
                                head%3))))]
                       [else
                        (let ([a%13 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%22 (prim:-^ n%0 1)])
                            (let ([a%23 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5rB
                                a%22
                                rest%7
                                a%23
                                head%3))))]))))
               (main:S2Dispatch.goK5rB n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.goK5rC
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (let ([%r (record-rtd x1%8)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%8)])
                          (let ([a%14 (prim:-^ n%0 1)])
                            (let ([a%15 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5rC
                                a%14
                                rest%7
                                a%15
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                         main:S2Lib.B5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%16 (prim:-^ n%0 1)])
                            (let ([a%17 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5rC
                                a%16
                                rest%7
                                a%17
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%18 (prim:-^ n%0 1)])
                            (let ([a%19 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5rC
                                a%18
                                rest%7
                                a%19
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%20 (prim:-^ n%0 1)])
                            (let ([a%21 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5rC
                                a%20
                                rest%7
                                a%21
                                head%3))))]
                       [else
                        (let ([a%13 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%22 (prim:-^ n%0 1)])
                            (let ([a%23 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5rC
                                a%22
                                rest%7
                                a%23
                                head%3))))]))))
               (main:S2Dispatch.goK5rC n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.loopK5rA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5rA
                       m%2
                       main:S2Lib.pat5r
                       0
                       main:S2Lib.pat5r)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK5rB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5rB
                       m%2
                       main:S2Lib.pat5r
                       0
                       main:S2Lib.pat5r)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK5rC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5rC
                       m%2
                       main:S2Lib.pat5r
                       0
                       main:S2Lib.pat5r)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goK5rlA
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (let ([%r (record-rtd x1%8)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%8)])
                          (let ([a%14 (prim:-^ n%0 1)])
                            (let ([a%15 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5rlA
                                a%14
                                rest%7
                                a%15
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                         main:S2Lib.B5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%16 (prim:-^ n%0 1)])
                            (let ([a%17 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5rlA
                                a%16
                                rest%7
                                a%17
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%18 (prim:-^ n%0 1)])
                            (let ([a%19 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5rlA
                                a%18
                                rest%7
                                a%19
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%20 (prim:-^ n%0 1)])
                            (let ([a%21 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5rlA
                                a%20
                                rest%7
                                a%21
                                head%3))))]
                       [else
                        (let ([a%13 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%22 (prim:-^ n%0 1)])
                            (let ([a%23 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5rlA
                                a%22
                                rest%7
                                a%23
                                head%3))))]))))
               (main:S2Dispatch.goK5rlA n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.goK5rlB
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (let ([%r (record-rtd x1%8)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%8)])
                          (let ([a%14 (prim:-^ n%0 1)])
                            (let ([a%15 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5rlB
                                a%14
                                rest%7
                                a%15
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                         main:S2Lib.B5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%16 (prim:-^ n%0 1)])
                            (let ([a%17 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5rlB
                                a%16
                                rest%7
                                a%17
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%18 (prim:-^ n%0 1)])
                            (let ([a%19 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5rlB
                                a%18
                                rest%7
                                a%19
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%20 (prim:-^ n%0 1)])
                            (let ([a%21 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5rlB
                                a%20
                                rest%7
                                a%21
                                head%3))))]
                       [else
                        (let ([a%13 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%22 (prim:-^ n%0 1)])
                            (let ([a%23 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5rlB
                                a%22
                                rest%7
                                a%23
                                head%3))))]))))
               (main:S2Dispatch.goK5rlB n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.goK5rlC
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (let ([%r (record-rtd x1%8)])
                     (cond
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                               main:S2Lib.A5%rtd
                               1))
                        (let ([a%9 ((record-accessor
                                      (%rtd
                                        "main:S2Lib.A5%rtd%6576c8c2e5a16021"
                                        main:S2Lib.A5%rtd
                                        1)
                                      0)
                                     x1%8)])
                          (let ([a%14 (prim:-^ n%0 1)])
                            (let ([a%15 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goK5rlC
                                a%14
                                rest%7
                                a%15
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                               main:S2Lib.B5%rtd
                               1))
                        (let ([a%10 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.B5%rtd%ac1e28ecc725b0ae"
                                         main:S2Lib.B5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%16 (prim:-^ n%0 1)])
                            (let ([a%17 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goK5rlC
                                a%16
                                rest%7
                                a%17
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                               main:S2Lib.C5%rtd
                               1))
                        (let ([a%11 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.C5%rtd%edaf82d1cb88a8af"
                                         main:S2Lib.C5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%18 (prim:-^ n%0 1)])
                            (let ([a%19 (prim:+^ acc%2 3)])
                              (main:S2Dispatch.goK5rlC
                                a%18
                                rest%7
                                a%19
                                head%3))))]
                       [(eq? %r
                             (%rtd
                               "main:S2Lib.D5%rtd%56e39448ff50eb74"
                               main:S2Lib.D5%rtd
                               1))
                        (let ([a%12 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.D5%rtd%56e39448ff50eb74"
                                         main:S2Lib.D5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%20 (prim:-^ n%0 1)])
                            (let ([a%21 (prim:+^ acc%2 4)])
                              (main:S2Dispatch.goK5rlC
                                a%20
                                rest%7
                                a%21
                                head%3))))]
                       [else
                        (let ([a%13 ((record-accessor
                                       (%rtd
                                         "main:S2Lib.E5%rtd%90eab84ad7830975"
                                         main:S2Lib.E5%rtd
                                         1)
                                       0)
                                      x1%8)])
                          (let ([a%22 (prim:-^ n%0 1)])
                            (let ([a%23 (prim:+^ acc%2 5)])
                              (main:S2Dispatch.goK5rlC
                                a%22
                                rest%7
                                a%23
                                head%3))))]))))
               (main:S2Dispatch.goK5rlC n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.loopK5rlA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5rlA
                       m%2
                       main:S2Lib.pat5rl
                       0
                       main:S2Lib.pat5rl)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK5rlB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5rlB
                       m%2
                       main:S2Lib.pat5rl
                       0
                       main:S2Lib.pat5rl)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK5rlC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK5rlC
                       m%2
                       main:S2Lib.pat5rl
                       0
                       main:S2Lib.pat5rl)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goK20uA
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (record? x1%7 (%ptree node 0 10 20))
                       (if (record? x1%7 (%ptree node 0 5 20))
                           (if (record? x1%7 (%ptree node 0 2 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%8 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%28 (prim:-^ n%0 1)])
                                       (let ([a%29 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20uA
                                           a%28
                                           rest%6
                                           a%29))))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                   main:S2Lib.C02%rtd 1 1
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%30 (prim:-^ n%0 1)])
                                       (let ([a%31 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20uA
                                           a%30
                                           rest%6
                                           a%31)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%32 (prim:-^ n%0 1)])
                                       (let ([a%33 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20uA
                                           a%32
                                           rest%6
                                           a%33))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%11 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%34 (prim:-^ n%0 1)])
                                           (let ([a%35 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20uA
                                               a%34
                                               rest%6
                                               a%35))))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%36 (prim:-^ n%0 1)])
                                           (let ([a%37 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20uA
                                               a%36
                                               rest%6
                                               a%37)))))))
                           (if (record? x1%7 (%ptree node 5 7 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%13 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%38 (prim:-^ n%0 1)])
                                       (let ([a%39 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20uA
                                           a%38
                                           rest%6
                                           a%39))))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%40 (prim:-^ n%0 1)])
                                       (let ([a%41 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20uA
                                           a%40
                                           rest%6
                                           a%41)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%42 (prim:-^ n%0 1)])
                                       (let ([a%43 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20uA
                                           a%42
                                           rest%6
                                           a%43))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%16 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%44 (prim:-^ n%0 1)])
                                           (let ([a%45 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20uA
                                               a%44
                                               rest%6
                                               a%45))))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%46 (prim:-^ n%0 1)])
                                           (let ([a%47 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20uA
                                               a%46
                                               rest%6
                                               a%47))))))))
                       (if (record? x1%7 (%ptree node 10 15 20))
                           (if (record? x1%7 (%ptree node 10 12 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%18 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%48 (prim:-^ n%0 1)])
                                       (let ([a%49 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20uA
                                           a%48
                                           rest%6
                                           a%49))))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%50 (prim:-^ n%0 1)])
                                       (let ([a%51 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20uA
                                           a%50
                                           rest%6
                                           a%51)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%52 (prim:-^ n%0 1)])
                                       (let ([a%53 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20uA
                                           a%52
                                           rest%6
                                           a%53))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%21 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%54 (prim:-^ n%0 1)])
                                           (let ([a%55 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20uA
                                               a%54
                                               rest%6
                                               a%55))))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%56 (prim:-^ n%0 1)])
                                           (let ([a%57 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20uA
                                               a%56
                                               rest%6
                                               a%57)))))))
                           (if (record? x1%7 (%ptree node 15 17 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%23 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%58 (prim:-^ n%0 1)])
                                       (let ([a%59 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20uA
                                           a%58
                                           rest%6
                                           a%59))))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%60 (prim:-^ n%0 1)])
                                       (let ([a%61 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20uA
                                           a%60
                                           rest%6
                                           a%61)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%62 (prim:-^ n%0 1)])
                                       (let ([a%63 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20uA
                                           a%62
                                           rest%6
                                           a%63))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%26 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%64 (prim:-^ n%0 1)])
                                           (let ([a%65 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20uA
                                               a%64
                                               rest%6
                                               a%65))))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%66 (prim:-^ n%0 1)])
                                           (let ([a%67 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20uA
                                               a%66
                                               rest%6
                                               a%67)))))))))))
               acc%2))])))
  (define main:S2Dispatch.goK20uB
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (record? x1%7 (%ptree node 0 10 20))
                       (if (record? x1%7 (%ptree node 0 5 20))
                           (if (record? x1%7 (%ptree node 0 2 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%8 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%28 (prim:-^ n%0 1)])
                                       (let ([a%29 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20uB
                                           a%28
                                           rest%6
                                           a%29))))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                   main:S2Lib.C02%rtd 1 1
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%30 (prim:-^ n%0 1)])
                                       (let ([a%31 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20uB
                                           a%30
                                           rest%6
                                           a%31)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%32 (prim:-^ n%0 1)])
                                       (let ([a%33 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20uB
                                           a%32
                                           rest%6
                                           a%33))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%11 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%34 (prim:-^ n%0 1)])
                                           (let ([a%35 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20uB
                                               a%34
                                               rest%6
                                               a%35))))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%36 (prim:-^ n%0 1)])
                                           (let ([a%37 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20uB
                                               a%36
                                               rest%6
                                               a%37)))))))
                           (if (record? x1%7 (%ptree node 5 7 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%13 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%38 (prim:-^ n%0 1)])
                                       (let ([a%39 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20uB
                                           a%38
                                           rest%6
                                           a%39))))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%40 (prim:-^ n%0 1)])
                                       (let ([a%41 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20uB
                                           a%40
                                           rest%6
                                           a%41)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%42 (prim:-^ n%0 1)])
                                       (let ([a%43 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20uB
                                           a%42
                                           rest%6
                                           a%43))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%16 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%44 (prim:-^ n%0 1)])
                                           (let ([a%45 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20uB
                                               a%44
                                               rest%6
                                               a%45))))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%46 (prim:-^ n%0 1)])
                                           (let ([a%47 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20uB
                                               a%46
                                               rest%6
                                               a%47))))))))
                       (if (record? x1%7 (%ptree node 10 15 20))
                           (if (record? x1%7 (%ptree node 10 12 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%18 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%48 (prim:-^ n%0 1)])
                                       (let ([a%49 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20uB
                                           a%48
                                           rest%6
                                           a%49))))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%50 (prim:-^ n%0 1)])
                                       (let ([a%51 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20uB
                                           a%50
                                           rest%6
                                           a%51)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%52 (prim:-^ n%0 1)])
                                       (let ([a%53 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20uB
                                           a%52
                                           rest%6
                                           a%53))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%21 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%54 (prim:-^ n%0 1)])
                                           (let ([a%55 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20uB
                                               a%54
                                               rest%6
                                               a%55))))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%56 (prim:-^ n%0 1)])
                                           (let ([a%57 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20uB
                                               a%56
                                               rest%6
                                               a%57)))))))
                           (if (record? x1%7 (%ptree node 15 17 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%23 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%58 (prim:-^ n%0 1)])
                                       (let ([a%59 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20uB
                                           a%58
                                           rest%6
                                           a%59))))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%60 (prim:-^ n%0 1)])
                                       (let ([a%61 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20uB
                                           a%60
                                           rest%6
                                           a%61)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%62 (prim:-^ n%0 1)])
                                       (let ([a%63 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20uB
                                           a%62
                                           rest%6
                                           a%63))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%26 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%64 (prim:-^ n%0 1)])
                                           (let ([a%65 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20uB
                                               a%64
                                               rest%6
                                               a%65))))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%66 (prim:-^ n%0 1)])
                                           (let ([a%67 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20uB
                                               a%66
                                               rest%6
                                               a%67)))))))))))
               acc%2))])))
  (define main:S2Dispatch.goK20uC
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (record? x1%7 (%ptree node 0 10 20))
                       (if (record? x1%7 (%ptree node 0 5 20))
                           (if (record? x1%7 (%ptree node 0 2 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%8 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%28 (prim:-^ n%0 1)])
                                       (let ([a%29 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20uC
                                           a%28
                                           rest%6
                                           a%29))))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                   main:S2Lib.C02%rtd 1 1
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%30 (prim:-^ n%0 1)])
                                       (let ([a%31 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20uC
                                           a%30
                                           rest%6
                                           a%31)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%32 (prim:-^ n%0 1)])
                                       (let ([a%33 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20uC
                                           a%32
                                           rest%6
                                           a%33))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%11 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%34 (prim:-^ n%0 1)])
                                           (let ([a%35 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20uC
                                               a%34
                                               rest%6
                                               a%35))))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%36 (prim:-^ n%0 1)])
                                           (let ([a%37 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20uC
                                               a%36
                                               rest%6
                                               a%37)))))))
                           (if (record? x1%7 (%ptree node 5 7 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%13 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%38 (prim:-^ n%0 1)])
                                       (let ([a%39 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20uC
                                           a%38
                                           rest%6
                                           a%39))))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%40 (prim:-^ n%0 1)])
                                       (let ([a%41 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20uC
                                           a%40
                                           rest%6
                                           a%41)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%42 (prim:-^ n%0 1)])
                                       (let ([a%43 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20uC
                                           a%42
                                           rest%6
                                           a%43))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%16 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%44 (prim:-^ n%0 1)])
                                           (let ([a%45 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20uC
                                               a%44
                                               rest%6
                                               a%45))))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%46 (prim:-^ n%0 1)])
                                           (let ([a%47 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20uC
                                               a%46
                                               rest%6
                                               a%47))))))))
                       (if (record? x1%7 (%ptree node 10 15 20))
                           (if (record? x1%7 (%ptree node 10 12 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%18 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%48 (prim:-^ n%0 1)])
                                       (let ([a%49 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20uC
                                           a%48
                                           rest%6
                                           a%49))))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%50 (prim:-^ n%0 1)])
                                       (let ([a%51 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20uC
                                           a%50
                                           rest%6
                                           a%51)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%52 (prim:-^ n%0 1)])
                                       (let ([a%53 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20uC
                                           a%52
                                           rest%6
                                           a%53))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%21 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%54 (prim:-^ n%0 1)])
                                           (let ([a%55 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20uC
                                               a%54
                                               rest%6
                                               a%55))))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%56 (prim:-^ n%0 1)])
                                           (let ([a%57 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20uC
                                               a%56
                                               rest%6
                                               a%57)))))))
                           (if (record? x1%7 (%ptree node 15 17 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%23 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%58 (prim:-^ n%0 1)])
                                       (let ([a%59 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20uC
                                           a%58
                                           rest%6
                                           a%59))))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%60 (prim:-^ n%0 1)])
                                       (let ([a%61 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20uC
                                           a%60
                                           rest%6
                                           a%61)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%62 (prim:-^ n%0 1)])
                                       (let ([a%63 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20uC
                                           a%62
                                           rest%6
                                           a%63))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%26 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%64 (prim:-^ n%0 1)])
                                           (let ([a%65 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20uC
                                               a%64
                                               rest%6
                                               a%65))))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%66 (prim:-^ n%0 1)])
                                           (let ([a%67 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20uC
                                               a%66
                                               rest%6
                                               a%67)))))))))))
               acc%2))])))
  (define main:S2Dispatch.loopK20uA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20uA
                       m%2
                       main:S2Lib.pat20u
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK20uB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20uB
                       m%2
                       main:S2Lib.pat20u
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK20uC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20uC
                       m%2
                       main:S2Lib.pat20u
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goK20fA
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (record? x1%7 (%ptree node 0 10 20))
                       (if (record? x1%7 (%ptree node 0 5 20))
                           (if (record? x1%7 (%ptree node 0 2 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%8 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%28 (prim:-^ n%0 1)])
                                       (let ([a%29 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20fA
                                           a%28
                                           rest%6
                                           a%29))))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                   main:S2Lib.C02%rtd 1 1
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%30 (prim:-^ n%0 1)])
                                       (let ([a%31 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20fA
                                           a%30
                                           rest%6
                                           a%31)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%32 (prim:-^ n%0 1)])
                                       (let ([a%33 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20fA
                                           a%32
                                           rest%6
                                           a%33))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%11 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%34 (prim:-^ n%0 1)])
                                           (let ([a%35 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20fA
                                               a%34
                                               rest%6
                                               a%35))))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%36 (prim:-^ n%0 1)])
                                           (let ([a%37 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20fA
                                               a%36
                                               rest%6
                                               a%37)))))))
                           (if (record? x1%7 (%ptree node 5 7 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%13 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%38 (prim:-^ n%0 1)])
                                       (let ([a%39 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20fA
                                           a%38
                                           rest%6
                                           a%39))))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%40 (prim:-^ n%0 1)])
                                       (let ([a%41 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20fA
                                           a%40
                                           rest%6
                                           a%41)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%42 (prim:-^ n%0 1)])
                                       (let ([a%43 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20fA
                                           a%42
                                           rest%6
                                           a%43))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%16 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%44 (prim:-^ n%0 1)])
                                           (let ([a%45 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20fA
                                               a%44
                                               rest%6
                                               a%45))))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%46 (prim:-^ n%0 1)])
                                           (let ([a%47 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20fA
                                               a%46
                                               rest%6
                                               a%47))))))))
                       (if (record? x1%7 (%ptree node 10 15 20))
                           (if (record? x1%7 (%ptree node 10 12 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%18 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%48 (prim:-^ n%0 1)])
                                       (let ([a%49 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20fA
                                           a%48
                                           rest%6
                                           a%49))))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%50 (prim:-^ n%0 1)])
                                       (let ([a%51 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20fA
                                           a%50
                                           rest%6
                                           a%51)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%52 (prim:-^ n%0 1)])
                                       (let ([a%53 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20fA
                                           a%52
                                           rest%6
                                           a%53))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%21 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%54 (prim:-^ n%0 1)])
                                           (let ([a%55 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20fA
                                               a%54
                                               rest%6
                                               a%55))))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%56 (prim:-^ n%0 1)])
                                           (let ([a%57 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20fA
                                               a%56
                                               rest%6
                                               a%57)))))))
                           (if (record? x1%7 (%ptree node 15 17 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%23 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%58 (prim:-^ n%0 1)])
                                       (let ([a%59 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20fA
                                           a%58
                                           rest%6
                                           a%59))))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%60 (prim:-^ n%0 1)])
                                       (let ([a%61 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20fA
                                           a%60
                                           rest%6
                                           a%61)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%62 (prim:-^ n%0 1)])
                                       (let ([a%63 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20fA
                                           a%62
                                           rest%6
                                           a%63))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%26 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%64 (prim:-^ n%0 1)])
                                           (let ([a%65 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20fA
                                               a%64
                                               rest%6
                                               a%65))))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%66 (prim:-^ n%0 1)])
                                           (let ([a%67 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20fA
                                               a%66
                                               rest%6
                                               a%67)))))))))))
               acc%2))])))
  (define main:S2Dispatch.goK20fB
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (record? x1%7 (%ptree node 0 10 20))
                       (if (record? x1%7 (%ptree node 0 5 20))
                           (if (record? x1%7 (%ptree node 0 2 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%8 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%28 (prim:-^ n%0 1)])
                                       (let ([a%29 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20fB
                                           a%28
                                           rest%6
                                           a%29))))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                   main:S2Lib.C02%rtd 1 1
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%30 (prim:-^ n%0 1)])
                                       (let ([a%31 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20fB
                                           a%30
                                           rest%6
                                           a%31)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%32 (prim:-^ n%0 1)])
                                       (let ([a%33 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20fB
                                           a%32
                                           rest%6
                                           a%33))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%11 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%34 (prim:-^ n%0 1)])
                                           (let ([a%35 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20fB
                                               a%34
                                               rest%6
                                               a%35))))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%36 (prim:-^ n%0 1)])
                                           (let ([a%37 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20fB
                                               a%36
                                               rest%6
                                               a%37)))))))
                           (if (record? x1%7 (%ptree node 5 7 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%13 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%38 (prim:-^ n%0 1)])
                                       (let ([a%39 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20fB
                                           a%38
                                           rest%6
                                           a%39))))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%40 (prim:-^ n%0 1)])
                                       (let ([a%41 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20fB
                                           a%40
                                           rest%6
                                           a%41)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%42 (prim:-^ n%0 1)])
                                       (let ([a%43 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20fB
                                           a%42
                                           rest%6
                                           a%43))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%16 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%44 (prim:-^ n%0 1)])
                                           (let ([a%45 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20fB
                                               a%44
                                               rest%6
                                               a%45))))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%46 (prim:-^ n%0 1)])
                                           (let ([a%47 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20fB
                                               a%46
                                               rest%6
                                               a%47))))))))
                       (if (record? x1%7 (%ptree node 10 15 20))
                           (if (record? x1%7 (%ptree node 10 12 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%18 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%48 (prim:-^ n%0 1)])
                                       (let ([a%49 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20fB
                                           a%48
                                           rest%6
                                           a%49))))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%50 (prim:-^ n%0 1)])
                                       (let ([a%51 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20fB
                                           a%50
                                           rest%6
                                           a%51)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%52 (prim:-^ n%0 1)])
                                       (let ([a%53 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20fB
                                           a%52
                                           rest%6
                                           a%53))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%21 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%54 (prim:-^ n%0 1)])
                                           (let ([a%55 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20fB
                                               a%54
                                               rest%6
                                               a%55))))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%56 (prim:-^ n%0 1)])
                                           (let ([a%57 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20fB
                                               a%56
                                               rest%6
                                               a%57)))))))
                           (if (record? x1%7 (%ptree node 15 17 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%23 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%58 (prim:-^ n%0 1)])
                                       (let ([a%59 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20fB
                                           a%58
                                           rest%6
                                           a%59))))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%60 (prim:-^ n%0 1)])
                                       (let ([a%61 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20fB
                                           a%60
                                           rest%6
                                           a%61)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%62 (prim:-^ n%0 1)])
                                       (let ([a%63 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20fB
                                           a%62
                                           rest%6
                                           a%63))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%26 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%64 (prim:-^ n%0 1)])
                                           (let ([a%65 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20fB
                                               a%64
                                               rest%6
                                               a%65))))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%66 (prim:-^ n%0 1)])
                                           (let ([a%67 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20fB
                                               a%66
                                               rest%6
                                               a%67)))))))))))
               acc%2))])))
  (define main:S2Dispatch.goK20fC
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (record? x1%7 (%ptree node 0 10 20))
                       (if (record? x1%7 (%ptree node 0 5 20))
                           (if (record? x1%7 (%ptree node 0 2 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%8 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%28 (prim:-^ n%0 1)])
                                       (let ([a%29 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20fC
                                           a%28
                                           rest%6
                                           a%29))))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                   main:S2Lib.C02%rtd 1 1
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%30 (prim:-^ n%0 1)])
                                       (let ([a%31 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20fC
                                           a%30
                                           rest%6
                                           a%31)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%32 (prim:-^ n%0 1)])
                                       (let ([a%33 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20fC
                                           a%32
                                           rest%6
                                           a%33))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%11 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%34 (prim:-^ n%0 1)])
                                           (let ([a%35 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20fC
                                               a%34
                                               rest%6
                                               a%35))))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%36 (prim:-^ n%0 1)])
                                           (let ([a%37 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20fC
                                               a%36
                                               rest%6
                                               a%37)))))))
                           (if (record? x1%7 (%ptree node 5 7 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%13 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%38 (prim:-^ n%0 1)])
                                       (let ([a%39 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20fC
                                           a%38
                                           rest%6
                                           a%39))))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%40 (prim:-^ n%0 1)])
                                       (let ([a%41 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20fC
                                           a%40
                                           rest%6
                                           a%41)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%42 (prim:-^ n%0 1)])
                                       (let ([a%43 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20fC
                                           a%42
                                           rest%6
                                           a%43))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%16 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%44 (prim:-^ n%0 1)])
                                           (let ([a%45 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20fC
                                               a%44
                                               rest%6
                                               a%45))))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%46 (prim:-^ n%0 1)])
                                           (let ([a%47 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20fC
                                               a%46
                                               rest%6
                                               a%47))))))))
                       (if (record? x1%7 (%ptree node 10 15 20))
                           (if (record? x1%7 (%ptree node 10 12 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%18 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%48 (prim:-^ n%0 1)])
                                       (let ([a%49 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20fC
                                           a%48
                                           rest%6
                                           a%49))))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%50 (prim:-^ n%0 1)])
                                       (let ([a%51 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20fC
                                           a%50
                                           rest%6
                                           a%51)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%52 (prim:-^ n%0 1)])
                                       (let ([a%53 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20fC
                                           a%52
                                           rest%6
                                           a%53))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%21 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%54 (prim:-^ n%0 1)])
                                           (let ([a%55 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20fC
                                               a%54
                                               rest%6
                                               a%55))))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%56 (prim:-^ n%0 1)])
                                           (let ([a%57 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20fC
                                               a%56
                                               rest%6
                                               a%57)))))))
                           (if (record? x1%7 (%ptree node 15 17 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%23 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%58 (prim:-^ n%0 1)])
                                       (let ([a%59 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20fC
                                           a%58
                                           rest%6
                                           a%59))))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%60 (prim:-^ n%0 1)])
                                       (let ([a%61 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20fC
                                           a%60
                                           rest%6
                                           a%61)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%62 (prim:-^ n%0 1)])
                                       (let ([a%63 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20fC
                                           a%62
                                           rest%6
                                           a%63))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%26 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%64 (prim:-^ n%0 1)])
                                           (let ([a%65 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20fC
                                               a%64
                                               rest%6
                                               a%65))))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%66 (prim:-^ n%0 1)])
                                           (let ([a%67 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20fC
                                               a%66
                                               rest%6
                                               a%67)))))))))))
               acc%2))])))
  (define main:S2Dispatch.loopK20fA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20fA
                       m%2
                       main:S2Lib.pat20f
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK20fB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20fB
                       m%2
                       main:S2Lib.pat20f
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK20fC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20fC
                       m%2
                       main:S2Lib.pat20f
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goK20lA
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (record? x1%7 (%ptree node 0 10 20))
                       (if (record? x1%7 (%ptree node 0 5 20))
                           (if (record? x1%7 (%ptree node 0 2 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%8 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%28 (prim:-^ n%0 1)])
                                       (let ([a%29 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20lA
                                           a%28
                                           rest%6
                                           a%29))))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                   main:S2Lib.C02%rtd 1 1
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%30 (prim:-^ n%0 1)])
                                       (let ([a%31 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20lA
                                           a%30
                                           rest%6
                                           a%31)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%32 (prim:-^ n%0 1)])
                                       (let ([a%33 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20lA
                                           a%32
                                           rest%6
                                           a%33))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%11 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%34 (prim:-^ n%0 1)])
                                           (let ([a%35 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20lA
                                               a%34
                                               rest%6
                                               a%35))))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%36 (prim:-^ n%0 1)])
                                           (let ([a%37 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20lA
                                               a%36
                                               rest%6
                                               a%37)))))))
                           (if (record? x1%7 (%ptree node 5 7 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%13 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%38 (prim:-^ n%0 1)])
                                       (let ([a%39 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20lA
                                           a%38
                                           rest%6
                                           a%39))))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%40 (prim:-^ n%0 1)])
                                       (let ([a%41 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20lA
                                           a%40
                                           rest%6
                                           a%41)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%42 (prim:-^ n%0 1)])
                                       (let ([a%43 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20lA
                                           a%42
                                           rest%6
                                           a%43))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%16 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%44 (prim:-^ n%0 1)])
                                           (let ([a%45 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20lA
                                               a%44
                                               rest%6
                                               a%45))))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%46 (prim:-^ n%0 1)])
                                           (let ([a%47 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20lA
                                               a%46
                                               rest%6
                                               a%47))))))))
                       (if (record? x1%7 (%ptree node 10 15 20))
                           (if (record? x1%7 (%ptree node 10 12 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%18 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%48 (prim:-^ n%0 1)])
                                       (let ([a%49 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20lA
                                           a%48
                                           rest%6
                                           a%49))))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%50 (prim:-^ n%0 1)])
                                       (let ([a%51 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20lA
                                           a%50
                                           rest%6
                                           a%51)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%52 (prim:-^ n%0 1)])
                                       (let ([a%53 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20lA
                                           a%52
                                           rest%6
                                           a%53))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%21 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%54 (prim:-^ n%0 1)])
                                           (let ([a%55 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20lA
                                               a%54
                                               rest%6
                                               a%55))))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%56 (prim:-^ n%0 1)])
                                           (let ([a%57 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20lA
                                               a%56
                                               rest%6
                                               a%57)))))))
                           (if (record? x1%7 (%ptree node 15 17 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%23 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%58 (prim:-^ n%0 1)])
                                       (let ([a%59 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20lA
                                           a%58
                                           rest%6
                                           a%59))))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%60 (prim:-^ n%0 1)])
                                       (let ([a%61 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20lA
                                           a%60
                                           rest%6
                                           a%61)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%62 (prim:-^ n%0 1)])
                                       (let ([a%63 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20lA
                                           a%62
                                           rest%6
                                           a%63))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%26 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%64 (prim:-^ n%0 1)])
                                           (let ([a%65 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20lA
                                               a%64
                                               rest%6
                                               a%65))))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%66 (prim:-^ n%0 1)])
                                           (let ([a%67 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20lA
                                               a%66
                                               rest%6
                                               a%67)))))))))))
               acc%2))])))
  (define main:S2Dispatch.goK20lB
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (record? x1%7 (%ptree node 0 10 20))
                       (if (record? x1%7 (%ptree node 0 5 20))
                           (if (record? x1%7 (%ptree node 0 2 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%8 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%28 (prim:-^ n%0 1)])
                                       (let ([a%29 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20lB
                                           a%28
                                           rest%6
                                           a%29))))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                   main:S2Lib.C02%rtd 1 1
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%30 (prim:-^ n%0 1)])
                                       (let ([a%31 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20lB
                                           a%30
                                           rest%6
                                           a%31)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%32 (prim:-^ n%0 1)])
                                       (let ([a%33 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20lB
                                           a%32
                                           rest%6
                                           a%33))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%11 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%34 (prim:-^ n%0 1)])
                                           (let ([a%35 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20lB
                                               a%34
                                               rest%6
                                               a%35))))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%36 (prim:-^ n%0 1)])
                                           (let ([a%37 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20lB
                                               a%36
                                               rest%6
                                               a%37)))))))
                           (if (record? x1%7 (%ptree node 5 7 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%13 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%38 (prim:-^ n%0 1)])
                                       (let ([a%39 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20lB
                                           a%38
                                           rest%6
                                           a%39))))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%40 (prim:-^ n%0 1)])
                                       (let ([a%41 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20lB
                                           a%40
                                           rest%6
                                           a%41)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%42 (prim:-^ n%0 1)])
                                       (let ([a%43 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20lB
                                           a%42
                                           rest%6
                                           a%43))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%16 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%44 (prim:-^ n%0 1)])
                                           (let ([a%45 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20lB
                                               a%44
                                               rest%6
                                               a%45))))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%46 (prim:-^ n%0 1)])
                                           (let ([a%47 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20lB
                                               a%46
                                               rest%6
                                               a%47))))))))
                       (if (record? x1%7 (%ptree node 10 15 20))
                           (if (record? x1%7 (%ptree node 10 12 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%18 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%48 (prim:-^ n%0 1)])
                                       (let ([a%49 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20lB
                                           a%48
                                           rest%6
                                           a%49))))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%50 (prim:-^ n%0 1)])
                                       (let ([a%51 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20lB
                                           a%50
                                           rest%6
                                           a%51)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%52 (prim:-^ n%0 1)])
                                       (let ([a%53 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20lB
                                           a%52
                                           rest%6
                                           a%53))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%21 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%54 (prim:-^ n%0 1)])
                                           (let ([a%55 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20lB
                                               a%54
                                               rest%6
                                               a%55))))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%56 (prim:-^ n%0 1)])
                                           (let ([a%57 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20lB
                                               a%56
                                               rest%6
                                               a%57)))))))
                           (if (record? x1%7 (%ptree node 15 17 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%23 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%58 (prim:-^ n%0 1)])
                                       (let ([a%59 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20lB
                                           a%58
                                           rest%6
                                           a%59))))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%60 (prim:-^ n%0 1)])
                                       (let ([a%61 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20lB
                                           a%60
                                           rest%6
                                           a%61)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%62 (prim:-^ n%0 1)])
                                       (let ([a%63 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20lB
                                           a%62
                                           rest%6
                                           a%63))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%26 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%64 (prim:-^ n%0 1)])
                                           (let ([a%65 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20lB
                                               a%64
                                               rest%6
                                               a%65))))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%66 (prim:-^ n%0 1)])
                                           (let ([a%67 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20lB
                                               a%66
                                               rest%6
                                               a%67)))))))))))
               acc%2))])))
  (define main:S2Dispatch.goK20lC
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (record? x1%7 (%ptree node 0 10 20))
                       (if (record? x1%7 (%ptree node 0 5 20))
                           (if (record? x1%7 (%ptree node 0 2 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%8 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%28 (prim:-^ n%0 1)])
                                       (let ([a%29 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20lC
                                           a%28
                                           rest%6
                                           a%29))))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                   main:S2Lib.C02%rtd 1 1
                                                   20)
                                                 0)
                                                x1%7)])
                                     (let ([a%30 (prim:-^ n%0 1)])
                                       (let ([a%31 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20lC
                                           a%30
                                           rest%6
                                           a%31)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%32 (prim:-^ n%0 1)])
                                       (let ([a%33 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20lC
                                           a%32
                                           rest%6
                                           a%33))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%11 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%34 (prim:-^ n%0 1)])
                                           (let ([a%35 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20lC
                                               a%34
                                               rest%6
                                               a%35))))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%36 (prim:-^ n%0 1)])
                                           (let ([a%37 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20lC
                                               a%36
                                               rest%6
                                               a%37)))))))
                           (if (record? x1%7 (%ptree node 5 7 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%13 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%38 (prim:-^ n%0 1)])
                                       (let ([a%39 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20lC
                                           a%38
                                           rest%6
                                           a%39))))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%40 (prim:-^ n%0 1)])
                                       (let ([a%41 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20lC
                                           a%40
                                           rest%6
                                           a%41)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%42 (prim:-^ n%0 1)])
                                       (let ([a%43 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20lC
                                           a%42
                                           rest%6
                                           a%43))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%16 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%44 (prim:-^ n%0 1)])
                                           (let ([a%45 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20lC
                                               a%44
                                               rest%6
                                               a%45))))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%46 (prim:-^ n%0 1)])
                                           (let ([a%47 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20lC
                                               a%46
                                               rest%6
                                               a%47))))))))
                       (if (record? x1%7 (%ptree node 10 15 20))
                           (if (record? x1%7 (%ptree node 10 12 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%18 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%48 (prim:-^ n%0 1)])
                                       (let ([a%49 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20lC
                                           a%48
                                           rest%6
                                           a%49))))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%50 (prim:-^ n%0 1)])
                                       (let ([a%51 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20lC
                                           a%50
                                           rest%6
                                           a%51)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%52 (prim:-^ n%0 1)])
                                       (let ([a%53 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20lC
                                           a%52
                                           rest%6
                                           a%53))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%21 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%54 (prim:-^ n%0 1)])
                                           (let ([a%55 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20lC
                                               a%54
                                               rest%6
                                               a%55))))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%56 (prim:-^ n%0 1)])
                                           (let ([a%57 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20lC
                                               a%56
                                               rest%6
                                               a%57)))))))
                           (if (record? x1%7 (%ptree node 15 17 20))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%23 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%58 (prim:-^ n%0 1)])
                                       (let ([a%59 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20lC
                                           a%58
                                           rest%6
                                           a%59))))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%60 (prim:-^ n%0 1)])
                                       (let ([a%61 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20lC
                                           a%60
                                           rest%6
                                           a%61)))))
                               (if (record?
                                     x1%7
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%7)])
                                     (let ([a%62 (prim:-^ n%0 1)])
                                       (let ([a%63 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20lC
                                           a%62
                                           rest%6
                                           a%63))))
                                   (if (record?
                                         x1%7
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%26 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%64 (prim:-^ n%0 1)])
                                           (let ([a%65 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20lC
                                               a%64
                                               rest%6
                                               a%65))))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%7)])
                                         (let ([a%66 (prim:-^ n%0 1)])
                                           (let ([a%67 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20lC
                                               a%66
                                               rest%6
                                               a%67)))))))))))
               acc%2))])))
  (define main:S2Dispatch.loopK20lA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20lA
                       m%2
                       main:S2Lib.pat20l
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK20lB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20lB
                       m%2
                       main:S2Lib.pat20l
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK20lC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20lC
                       m%2
                       main:S2Lib.pat20l
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goK20rA
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (if (record? x1%8 (%ptree node 0 10 20))
                       (if (record? x1%8 (%ptree node 0 5 20))
                           (if (record? x1%8 (%ptree node 0 2 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%8)])
                                     (let ([a%29 (prim:-^ n%0 1)])
                                       (let ([a%30 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20rA
                                           a%29
                                           rest%7
                                           a%30
                                           head%3))))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                    main:S2Lib.C02%rtd 1 1
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%31 (prim:-^ n%0 1)])
                                       (let ([a%32 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20rA
                                           a%31
                                           rest%7
                                           a%32
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%11 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%33 (prim:-^ n%0 1)])
                                       (let ([a%34 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20rA
                                           a%33
                                           rest%7
                                           a%34
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%35 (prim:-^ n%0 1)])
                                           (let ([a%36 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20rA
                                               a%35
                                               rest%7
                                               a%36
                                               head%3))))
                                       (let ([a%13 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%37 (prim:-^ n%0 1)])
                                           (let ([a%38 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20rA
                                               a%37
                                               rest%7
                                               a%38
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 5 7 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%39 (prim:-^ n%0 1)])
                                       (let ([a%40 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20rA
                                           a%39
                                           rest%7
                                           a%40
                                           head%3))))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%41 (prim:-^ n%0 1)])
                                       (let ([a%42 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20rA
                                           a%41
                                           rest%7
                                           a%42
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%16 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%43 (prim:-^ n%0 1)])
                                       (let ([a%44 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20rA
                                           a%43
                                           rest%7
                                           a%44
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%45 (prim:-^ n%0 1)])
                                           (let ([a%46 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20rA
                                               a%45
                                               rest%7
                                               a%46
                                               head%3))))
                                       (let ([a%18 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%47 (prim:-^ n%0 1)])
                                           (let ([a%48 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20rA
                                               a%47
                                               rest%7
                                               a%48
                                               head%3))))))))
                       (if (record? x1%8 (%ptree node 10 15 20))
                           (if (record? x1%8 (%ptree node 10 12 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%49 (prim:-^ n%0 1)])
                                       (let ([a%50 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20rA
                                           a%49
                                           rest%7
                                           a%50
                                           head%3))))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%51 (prim:-^ n%0 1)])
                                       (let ([a%52 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20rA
                                           a%51
                                           rest%7
                                           a%52
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%21 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%53 (prim:-^ n%0 1)])
                                       (let ([a%54 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20rA
                                           a%53
                                           rest%7
                                           a%54
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%55 (prim:-^ n%0 1)])
                                           (let ([a%56 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20rA
                                               a%55
                                               rest%7
                                               a%56
                                               head%3))))
                                       (let ([a%23 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%57 (prim:-^ n%0 1)])
                                           (let ([a%58 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20rA
                                               a%57
                                               rest%7
                                               a%58
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 15 17 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%59 (prim:-^ n%0 1)])
                                       (let ([a%60 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20rA
                                           a%59
                                           rest%7
                                           a%60
                                           head%3))))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%61 (prim:-^ n%0 1)])
                                       (let ([a%62 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20rA
                                           a%61
                                           rest%7
                                           a%62
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%26 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%63 (prim:-^ n%0 1)])
                                       (let ([a%64 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20rA
                                           a%63
                                           rest%7
                                           a%64
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%65 (prim:-^ n%0 1)])
                                           (let ([a%66 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20rA
                                               a%65
                                               rest%7
                                               a%66
                                               head%3))))
                                       (let ([a%28 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%67 (prim:-^ n%0 1)])
                                           (let ([a%68 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20rA
                                               a%67
                                               rest%7
                                               a%68
                                               head%3)))))))))))
               (main:S2Dispatch.goK20rA n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.goK20rB
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (if (record? x1%8 (%ptree node 0 10 20))
                       (if (record? x1%8 (%ptree node 0 5 20))
                           (if (record? x1%8 (%ptree node 0 2 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%8)])
                                     (let ([a%29 (prim:-^ n%0 1)])
                                       (let ([a%30 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20rB
                                           a%29
                                           rest%7
                                           a%30
                                           head%3))))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                    main:S2Lib.C02%rtd 1 1
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%31 (prim:-^ n%0 1)])
                                       (let ([a%32 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20rB
                                           a%31
                                           rest%7
                                           a%32
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%11 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%33 (prim:-^ n%0 1)])
                                       (let ([a%34 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20rB
                                           a%33
                                           rest%7
                                           a%34
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%35 (prim:-^ n%0 1)])
                                           (let ([a%36 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20rB
                                               a%35
                                               rest%7
                                               a%36
                                               head%3))))
                                       (let ([a%13 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%37 (prim:-^ n%0 1)])
                                           (let ([a%38 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20rB
                                               a%37
                                               rest%7
                                               a%38
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 5 7 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%39 (prim:-^ n%0 1)])
                                       (let ([a%40 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20rB
                                           a%39
                                           rest%7
                                           a%40
                                           head%3))))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%41 (prim:-^ n%0 1)])
                                       (let ([a%42 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20rB
                                           a%41
                                           rest%7
                                           a%42
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%16 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%43 (prim:-^ n%0 1)])
                                       (let ([a%44 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20rB
                                           a%43
                                           rest%7
                                           a%44
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%45 (prim:-^ n%0 1)])
                                           (let ([a%46 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20rB
                                               a%45
                                               rest%7
                                               a%46
                                               head%3))))
                                       (let ([a%18 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%47 (prim:-^ n%0 1)])
                                           (let ([a%48 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20rB
                                               a%47
                                               rest%7
                                               a%48
                                               head%3))))))))
                       (if (record? x1%8 (%ptree node 10 15 20))
                           (if (record? x1%8 (%ptree node 10 12 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%49 (prim:-^ n%0 1)])
                                       (let ([a%50 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20rB
                                           a%49
                                           rest%7
                                           a%50
                                           head%3))))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%51 (prim:-^ n%0 1)])
                                       (let ([a%52 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20rB
                                           a%51
                                           rest%7
                                           a%52
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%21 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%53 (prim:-^ n%0 1)])
                                       (let ([a%54 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20rB
                                           a%53
                                           rest%7
                                           a%54
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%55 (prim:-^ n%0 1)])
                                           (let ([a%56 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20rB
                                               a%55
                                               rest%7
                                               a%56
                                               head%3))))
                                       (let ([a%23 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%57 (prim:-^ n%0 1)])
                                           (let ([a%58 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20rB
                                               a%57
                                               rest%7
                                               a%58
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 15 17 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%59 (prim:-^ n%0 1)])
                                       (let ([a%60 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20rB
                                           a%59
                                           rest%7
                                           a%60
                                           head%3))))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%61 (prim:-^ n%0 1)])
                                       (let ([a%62 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20rB
                                           a%61
                                           rest%7
                                           a%62
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%26 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%63 (prim:-^ n%0 1)])
                                       (let ([a%64 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20rB
                                           a%63
                                           rest%7
                                           a%64
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%65 (prim:-^ n%0 1)])
                                           (let ([a%66 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20rB
                                               a%65
                                               rest%7
                                               a%66
                                               head%3))))
                                       (let ([a%28 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%67 (prim:-^ n%0 1)])
                                           (let ([a%68 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20rB
                                               a%67
                                               rest%7
                                               a%68
                                               head%3)))))))))))
               (main:S2Dispatch.goK20rB n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.goK20rC
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (if (record? x1%8 (%ptree node 0 10 20))
                       (if (record? x1%8 (%ptree node 0 5 20))
                           (if (record? x1%8 (%ptree node 0 2 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%8)])
                                     (let ([a%29 (prim:-^ n%0 1)])
                                       (let ([a%30 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20rC
                                           a%29
                                           rest%7
                                           a%30
                                           head%3))))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                    main:S2Lib.C02%rtd 1 1
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%31 (prim:-^ n%0 1)])
                                       (let ([a%32 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20rC
                                           a%31
                                           rest%7
                                           a%32
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%11 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%33 (prim:-^ n%0 1)])
                                       (let ([a%34 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20rC
                                           a%33
                                           rest%7
                                           a%34
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%35 (prim:-^ n%0 1)])
                                           (let ([a%36 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20rC
                                               a%35
                                               rest%7
                                               a%36
                                               head%3))))
                                       (let ([a%13 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%37 (prim:-^ n%0 1)])
                                           (let ([a%38 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20rC
                                               a%37
                                               rest%7
                                               a%38
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 5 7 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%39 (prim:-^ n%0 1)])
                                       (let ([a%40 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20rC
                                           a%39
                                           rest%7
                                           a%40
                                           head%3))))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%41 (prim:-^ n%0 1)])
                                       (let ([a%42 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20rC
                                           a%41
                                           rest%7
                                           a%42
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%16 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%43 (prim:-^ n%0 1)])
                                       (let ([a%44 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20rC
                                           a%43
                                           rest%7
                                           a%44
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%45 (prim:-^ n%0 1)])
                                           (let ([a%46 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20rC
                                               a%45
                                               rest%7
                                               a%46
                                               head%3))))
                                       (let ([a%18 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%47 (prim:-^ n%0 1)])
                                           (let ([a%48 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20rC
                                               a%47
                                               rest%7
                                               a%48
                                               head%3))))))))
                       (if (record? x1%8 (%ptree node 10 15 20))
                           (if (record? x1%8 (%ptree node 10 12 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%49 (prim:-^ n%0 1)])
                                       (let ([a%50 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20rC
                                           a%49
                                           rest%7
                                           a%50
                                           head%3))))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%51 (prim:-^ n%0 1)])
                                       (let ([a%52 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20rC
                                           a%51
                                           rest%7
                                           a%52
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%21 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%53 (prim:-^ n%0 1)])
                                       (let ([a%54 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20rC
                                           a%53
                                           rest%7
                                           a%54
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%55 (prim:-^ n%0 1)])
                                           (let ([a%56 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20rC
                                               a%55
                                               rest%7
                                               a%56
                                               head%3))))
                                       (let ([a%23 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%57 (prim:-^ n%0 1)])
                                           (let ([a%58 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20rC
                                               a%57
                                               rest%7
                                               a%58
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 15 17 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%59 (prim:-^ n%0 1)])
                                       (let ([a%60 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20rC
                                           a%59
                                           rest%7
                                           a%60
                                           head%3))))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%61 (prim:-^ n%0 1)])
                                       (let ([a%62 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20rC
                                           a%61
                                           rest%7
                                           a%62
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%26 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%63 (prim:-^ n%0 1)])
                                       (let ([a%64 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20rC
                                           a%63
                                           rest%7
                                           a%64
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%65 (prim:-^ n%0 1)])
                                           (let ([a%66 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20rC
                                               a%65
                                               rest%7
                                               a%66
                                               head%3))))
                                       (let ([a%28 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%67 (prim:-^ n%0 1)])
                                           (let ([a%68 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20rC
                                               a%67
                                               rest%7
                                               a%68
                                               head%3)))))))))))
               (main:S2Dispatch.goK20rC n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.loopK20rA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20rA
                       m%2
                       main:S2Lib.pat20r
                       0
                       main:S2Lib.pat20r)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK20rB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20rB
                       m%2
                       main:S2Lib.pat20r
                       0
                       main:S2Lib.pat20r)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK20rC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20rC
                       m%2
                       main:S2Lib.pat20r
                       0
                       main:S2Lib.pat20r)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goK20rlA
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (if (record? x1%8 (%ptree node 0 10 20))
                       (if (record? x1%8 (%ptree node 0 5 20))
                           (if (record? x1%8 (%ptree node 0 2 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%8)])
                                     (let ([a%29 (prim:-^ n%0 1)])
                                       (let ([a%30 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20rlA
                                           a%29
                                           rest%7
                                           a%30
                                           head%3))))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                    main:S2Lib.C02%rtd 1 1
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%31 (prim:-^ n%0 1)])
                                       (let ([a%32 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20rlA
                                           a%31
                                           rest%7
                                           a%32
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%11 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%33 (prim:-^ n%0 1)])
                                       (let ([a%34 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20rlA
                                           a%33
                                           rest%7
                                           a%34
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%35 (prim:-^ n%0 1)])
                                           (let ([a%36 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20rlA
                                               a%35
                                               rest%7
                                               a%36
                                               head%3))))
                                       (let ([a%13 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%37 (prim:-^ n%0 1)])
                                           (let ([a%38 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20rlA
                                               a%37
                                               rest%7
                                               a%38
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 5 7 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%39 (prim:-^ n%0 1)])
                                       (let ([a%40 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20rlA
                                           a%39
                                           rest%7
                                           a%40
                                           head%3))))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%41 (prim:-^ n%0 1)])
                                       (let ([a%42 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20rlA
                                           a%41
                                           rest%7
                                           a%42
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%16 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%43 (prim:-^ n%0 1)])
                                       (let ([a%44 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20rlA
                                           a%43
                                           rest%7
                                           a%44
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%45 (prim:-^ n%0 1)])
                                           (let ([a%46 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20rlA
                                               a%45
                                               rest%7
                                               a%46
                                               head%3))))
                                       (let ([a%18 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%47 (prim:-^ n%0 1)])
                                           (let ([a%48 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20rlA
                                               a%47
                                               rest%7
                                               a%48
                                               head%3))))))))
                       (if (record? x1%8 (%ptree node 10 15 20))
                           (if (record? x1%8 (%ptree node 10 12 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%49 (prim:-^ n%0 1)])
                                       (let ([a%50 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20rlA
                                           a%49
                                           rest%7
                                           a%50
                                           head%3))))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%51 (prim:-^ n%0 1)])
                                       (let ([a%52 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20rlA
                                           a%51
                                           rest%7
                                           a%52
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%21 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%53 (prim:-^ n%0 1)])
                                       (let ([a%54 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20rlA
                                           a%53
                                           rest%7
                                           a%54
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%55 (prim:-^ n%0 1)])
                                           (let ([a%56 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20rlA
                                               a%55
                                               rest%7
                                               a%56
                                               head%3))))
                                       (let ([a%23 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%57 (prim:-^ n%0 1)])
                                           (let ([a%58 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20rlA
                                               a%57
                                               rest%7
                                               a%58
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 15 17 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%59 (prim:-^ n%0 1)])
                                       (let ([a%60 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20rlA
                                           a%59
                                           rest%7
                                           a%60
                                           head%3))))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%61 (prim:-^ n%0 1)])
                                       (let ([a%62 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20rlA
                                           a%61
                                           rest%7
                                           a%62
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%26 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%63 (prim:-^ n%0 1)])
                                       (let ([a%64 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20rlA
                                           a%63
                                           rest%7
                                           a%64
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%65 (prim:-^ n%0 1)])
                                           (let ([a%66 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20rlA
                                               a%65
                                               rest%7
                                               a%66
                                               head%3))))
                                       (let ([a%28 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%67 (prim:-^ n%0 1)])
                                           (let ([a%68 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20rlA
                                               a%67
                                               rest%7
                                               a%68
                                               head%3)))))))))))
               (main:S2Dispatch.goK20rlA n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.goK20rlB
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (if (record? x1%8 (%ptree node 0 10 20))
                       (if (record? x1%8 (%ptree node 0 5 20))
                           (if (record? x1%8 (%ptree node 0 2 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%8)])
                                     (let ([a%29 (prim:-^ n%0 1)])
                                       (let ([a%30 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20rlB
                                           a%29
                                           rest%7
                                           a%30
                                           head%3))))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                    main:S2Lib.C02%rtd 1 1
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%31 (prim:-^ n%0 1)])
                                       (let ([a%32 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20rlB
                                           a%31
                                           rest%7
                                           a%32
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%11 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%33 (prim:-^ n%0 1)])
                                       (let ([a%34 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20rlB
                                           a%33
                                           rest%7
                                           a%34
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%35 (prim:-^ n%0 1)])
                                           (let ([a%36 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20rlB
                                               a%35
                                               rest%7
                                               a%36
                                               head%3))))
                                       (let ([a%13 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%37 (prim:-^ n%0 1)])
                                           (let ([a%38 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20rlB
                                               a%37
                                               rest%7
                                               a%38
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 5 7 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%39 (prim:-^ n%0 1)])
                                       (let ([a%40 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20rlB
                                           a%39
                                           rest%7
                                           a%40
                                           head%3))))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%41 (prim:-^ n%0 1)])
                                       (let ([a%42 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20rlB
                                           a%41
                                           rest%7
                                           a%42
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%16 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%43 (prim:-^ n%0 1)])
                                       (let ([a%44 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20rlB
                                           a%43
                                           rest%7
                                           a%44
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%45 (prim:-^ n%0 1)])
                                           (let ([a%46 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20rlB
                                               a%45
                                               rest%7
                                               a%46
                                               head%3))))
                                       (let ([a%18 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%47 (prim:-^ n%0 1)])
                                           (let ([a%48 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20rlB
                                               a%47
                                               rest%7
                                               a%48
                                               head%3))))))))
                       (if (record? x1%8 (%ptree node 10 15 20))
                           (if (record? x1%8 (%ptree node 10 12 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%49 (prim:-^ n%0 1)])
                                       (let ([a%50 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20rlB
                                           a%49
                                           rest%7
                                           a%50
                                           head%3))))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%51 (prim:-^ n%0 1)])
                                       (let ([a%52 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20rlB
                                           a%51
                                           rest%7
                                           a%52
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%21 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%53 (prim:-^ n%0 1)])
                                       (let ([a%54 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20rlB
                                           a%53
                                           rest%7
                                           a%54
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%55 (prim:-^ n%0 1)])
                                           (let ([a%56 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20rlB
                                               a%55
                                               rest%7
                                               a%56
                                               head%3))))
                                       (let ([a%23 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%57 (prim:-^ n%0 1)])
                                           (let ([a%58 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20rlB
                                               a%57
                                               rest%7
                                               a%58
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 15 17 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%59 (prim:-^ n%0 1)])
                                       (let ([a%60 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20rlB
                                           a%59
                                           rest%7
                                           a%60
                                           head%3))))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%61 (prim:-^ n%0 1)])
                                       (let ([a%62 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20rlB
                                           a%61
                                           rest%7
                                           a%62
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%26 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%63 (prim:-^ n%0 1)])
                                       (let ([a%64 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20rlB
                                           a%63
                                           rest%7
                                           a%64
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%65 (prim:-^ n%0 1)])
                                           (let ([a%66 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20rlB
                                               a%65
                                               rest%7
                                               a%66
                                               head%3))))
                                       (let ([a%28 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%67 (prim:-^ n%0 1)])
                                           (let ([a%68 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20rlB
                                               a%67
                                               rest%7
                                               a%68
                                               head%3)))))))))))
               (main:S2Dispatch.goK20rlB n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.goK20rlC
    (lambda (n%0 xs%1 acc%2 head%3)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%5 (whnf xs%1)])
           (if (pair? xs1%5)
               (let ([x%6 (car xs1%5)] [rest%7 (cdr xs1%5)])
                 (let ([x1%8 (if (thunk? x%6)
                                 (let ([%w (force-thunk x%6)])
                                   (set-car! xs1%5 %w)
                                   %w)
                                 x%6)])
                   (if (record? x1%8 (%ptree node 0 10 20))
                       (if (record? x1%8 (%ptree node 0 5 20))
                           (if (record? x1%8 (%ptree node 0 2 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                       main:S2Lib.C01%rtd 1 0 20))
                                   (let ([a%9 ((record-accessor
                                                 (%ptree con
                                                   "main:S2Lib.C01%rtd%67e731a68bb3041b"
                                                   main:S2Lib.C01%rtd 1 0
                                                   20)
                                                 0)
                                                x1%8)])
                                     (let ([a%29 (prim:-^ n%0 1)])
                                       (let ([a%30 (prim:+^ acc%2 1)])
                                         (main:S2Dispatch.goK20rlC
                                           a%29
                                           rest%7
                                           a%30
                                           head%3))))
                                   (let ([a%10 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C02%rtd%a7c8c1b7d67d076a"
                                                    main:S2Lib.C02%rtd 1 1
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%31 (prim:-^ n%0 1)])
                                       (let ([a%32 (prim:+^ acc%2 2)])
                                         (main:S2Dispatch.goK20rlC
                                           a%31
                                           rest%7
                                           a%32
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C03%rtd%942d07cc99418061"
                                       main:S2Lib.C03%rtd 1 2 20))
                                   (let ([a%11 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C03%rtd%942d07cc99418061"
                                                    main:S2Lib.C03%rtd 1 2
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%33 (prim:-^ n%0 1)])
                                       (let ([a%34 (prim:+^ acc%2 3)])
                                         (main:S2Dispatch.goK20rlC
                                           a%33
                                           rest%7
                                           a%34
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                           main:S2Lib.C04%rtd 1 3 20))
                                       (let ([a%12 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C04%rtd%7fb8ec8a80b090a8"
                                                        main:S2Lib.C04%rtd
                                                        1 3 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%35 (prim:-^ n%0 1)])
                                           (let ([a%36 (prim:+^ acc%2 4)])
                                             (main:S2Dispatch.goK20rlC
                                               a%35
                                               rest%7
                                               a%36
                                               head%3))))
                                       (let ([a%13 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C05%rtd%d623ec48bb089ccf"
                                                        main:S2Lib.C05%rtd
                                                        1 4 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%37 (prim:-^ n%0 1)])
                                           (let ([a%38 (prim:+^ acc%2 5)])
                                             (main:S2Dispatch.goK20rlC
                                               a%37
                                               rest%7
                                               a%38
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 5 7 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                       main:S2Lib.C06%rtd 1 5 20))
                                   (let ([a%14 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C06%rtd%20ff02e080f73f1e"
                                                    main:S2Lib.C06%rtd 1 5
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%39 (prim:-^ n%0 1)])
                                       (let ([a%40 (prim:+^ acc%2 6)])
                                         (main:S2Dispatch.goK20rlC
                                           a%39
                                           rest%7
                                           a%40
                                           head%3))))
                                   (let ([a%15 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C07%rtd%1d1b9c76cce84c25"
                                                    main:S2Lib.C07%rtd 1 6
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%41 (prim:-^ n%0 1)])
                                       (let ([a%42 (prim:+^ acc%2 7)])
                                         (main:S2Dispatch.goK20rlC
                                           a%41
                                           rest%7
                                           a%42
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                       main:S2Lib.C08%rtd 1 7 20))
                                   (let ([a%16 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C08%rtd%162352d07bea8c6c"
                                                    main:S2Lib.C08%rtd 1 7
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%43 (prim:-^ n%0 1)])
                                       (let ([a%44 (prim:+^ acc%2 8)])
                                         (main:S2Dispatch.goK20rlC
                                           a%43
                                           rest%7
                                           a%44
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C09%rtd%ca0198ace7417453"
                                           main:S2Lib.C09%rtd 1 8 20))
                                       (let ([a%17 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C09%rtd%ca0198ace7417453"
                                                        main:S2Lib.C09%rtd
                                                        1 8 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%45 (prim:-^ n%0 1)])
                                           (let ([a%46 (prim:+^ acc%2 9)])
                                             (main:S2Dispatch.goK20rlC
                                               a%45
                                               rest%7
                                               a%46
                                               head%3))))
                                       (let ([a%18 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C10%rtd%5ead17dba9ff4b51"
                                                        main:S2Lib.C10%rtd
                                                        1 9 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%47 (prim:-^ n%0 1)])
                                           (let ([a%48 (prim:+^ acc%2 10)])
                                             (main:S2Dispatch.goK20rlC
                                               a%47
                                               rest%7
                                               a%48
                                               head%3))))))))
                       (if (record? x1%8 (%ptree node 10 15 20))
                           (if (record? x1%8 (%ptree node 10 12 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                       main:S2Lib.C11%rtd 1 10 20))
                                   (let ([a%19 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C11%rtd%87ae638a1049b4da"
                                                    main:S2Lib.C11%rtd 1 10
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%49 (prim:-^ n%0 1)])
                                       (let ([a%50 (prim:+^ acc%2 11)])
                                         (main:S2Dispatch.goK20rlC
                                           a%49
                                           rest%7
                                           a%50
                                           head%3))))
                                   (let ([a%20 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C12%rtd%20c29d7a8d81e88b"
                                                    main:S2Lib.C12%rtd 1 11
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%51 (prim:-^ n%0 1)])
                                       (let ([a%52 (prim:+^ acc%2 12)])
                                         (main:S2Dispatch.goK20rlC
                                           a%51
                                           rest%7
                                           a%52
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                       main:S2Lib.C13%rtd 1 12 20))
                                   (let ([a%21 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C13%rtd%e68a249ac14a3664"
                                                    main:S2Lib.C13%rtd 1 12
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%53 (prim:-^ n%0 1)])
                                       (let ([a%54 (prim:+^ acc%2 13)])
                                         (main:S2Dispatch.goK20rlC
                                           a%53
                                           rest%7
                                           a%54
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                           main:S2Lib.C14%rtd 1 13 20))
                                       (let ([a%22 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C14%rtd%845d8bf6f334fa15"
                                                        main:S2Lib.C14%rtd
                                                        1 13 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%55 (prim:-^ n%0 1)])
                                           (let ([a%56 (prim:+^ acc%2 14)])
                                             (main:S2Dispatch.goK20rlC
                                               a%55
                                               rest%7
                                               a%56
                                               head%3))))
                                       (let ([a%23 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C15%rtd%0c57c2e62fb701ce"
                                                        main:S2Lib.C15%rtd
                                                        1 14 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%57 (prim:-^ n%0 1)])
                                           (let ([a%58 (prim:+^ acc%2 15)])
                                             (main:S2Dispatch.goK20rlC
                                               a%57
                                               rest%7
                                               a%58
                                               head%3)))))))
                           (if (record? x1%8 (%ptree node 15 17 20))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                       main:S2Lib.C16%rtd 1 15 20))
                                   (let ([a%24 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C16%rtd%6d8893fcb386be3f"
                                                    main:S2Lib.C16%rtd 1 15
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%59 (prim:-^ n%0 1)])
                                       (let ([a%60 (prim:+^ acc%2 16)])
                                         (main:S2Dispatch.goK20rlC
                                           a%59
                                           rest%7
                                           a%60
                                           head%3))))
                                   (let ([a%25 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C17%rtd%9cc3812b6f345598"
                                                    main:S2Lib.C17%rtd 1 16
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%61 (prim:-^ n%0 1)])
                                       (let ([a%62 (prim:+^ acc%2 17)])
                                         (main:S2Dispatch.goK20rlC
                                           a%61
                                           rest%7
                                           a%62
                                           head%3)))))
                               (if (record?
                                     x1%8
                                     (%ptree con
                                       "main:S2Lib.C18%rtd%62c709e048b13a89"
                                       main:S2Lib.C18%rtd 1 17 20))
                                   (let ([a%26 ((record-accessor
                                                  (%ptree con
                                                    "main:S2Lib.C18%rtd%62c709e048b13a89"
                                                    main:S2Lib.C18%rtd 1 17
                                                    20)
                                                  0)
                                                 x1%8)])
                                     (let ([a%63 (prim:-^ n%0 1)])
                                       (let ([a%64 (prim:+^ acc%2 18)])
                                         (main:S2Dispatch.goK20rlC
                                           a%63
                                           rest%7
                                           a%64
                                           head%3))))
                                   (if (record?
                                         x1%8
                                         (%ptree con
                                           "main:S2Lib.C19%rtd%3e347672f17067f2"
                                           main:S2Lib.C19%rtd 1 18 20))
                                       (let ([a%27 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C19%rtd%3e347672f17067f2"
                                                        main:S2Lib.C19%rtd
                                                        1 18 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%65 (prim:-^ n%0 1)])
                                           (let ([a%66 (prim:+^ acc%2 19)])
                                             (main:S2Dispatch.goK20rlC
                                               a%65
                                               rest%7
                                               a%66
                                               head%3))))
                                       (let ([a%28 ((record-accessor
                                                      (%ptree con
                                                        "main:S2Lib.C20%rtd%dc84bcd0d3d93d7e"
                                                        main:S2Lib.C20%rtd
                                                        1 19 20)
                                                      0)
                                                     x1%8)])
                                         (let ([a%67 (prim:-^ n%0 1)])
                                           (let ([a%68 (prim:+^ acc%2 20)])
                                             (main:S2Dispatch.goK20rlC
                                               a%67
                                               rest%7
                                               a%68
                                               head%3)))))))))))
               (main:S2Dispatch.goK20rlC n%0 head%3 acc%2 head%3)))])))
  (define main:S2Dispatch.loopK20rlA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20rlA
                       m%2
                       main:S2Lib.pat20rl
                       0
                       main:S2Lib.pat20rl)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK20rlB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20rlB
                       m%2
                       main:S2Lib.pat20rl
                       0
                       main:S2Lib.pat20rl)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopK20rlC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goK20rlC
                       m%2
                       main:S2Lib.pat20rl
                       0
                       main:S2Lib.pat20rl)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goM5uA
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (fixnum? x1%7)
                       (case x1%7
                         [(0)
                          (let ([a%11 (prim:-^ n%0 1)])
                            (let ([a%12 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goM5uA a%11 rest%6 a%12)))]
                         [else
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goM5uA a%13 rest%6 a%14)))])
                       (let ([%r (record-rtd x1%7)])
                         (cond
                           [(eq? %r
                                 (%rtd
                                   "main:S2Lib.R2%rtd%8824838395b20e7b"
                                   main:S2Lib.R2%rtd
                                   1))
                            (let ([a%8 ((record-accessor
                                          (%rtd
                                            "main:S2Lib.R2%rtd%8824838395b20e7b"
                                            main:S2Lib.R2%rtd
                                            1)
                                          0)
                                         x1%7)])
                              (let ([a%15 (prim:-^ n%0 1)])
                                (let ([a%16 (prim:+^ acc%2 3)])
                                  (main:S2Dispatch.goM5uA
                                    a%15
                                    rest%6
                                    a%16))))]
                           [(eq? %r
                                 (%rtd
                                   "main:S2Lib.R3%rtd%6f10e3089c89d914"
                                   main:S2Lib.R3%rtd
                                   1))
                            (let ([a%9 ((record-accessor
                                          (%rtd
                                            "main:S2Lib.R3%rtd%6f10e3089c89d914"
                                            main:S2Lib.R3%rtd
                                            1)
                                          0)
                                         x1%7)])
                              (let ([a%17 (prim:-^ n%0 1)])
                                (let ([a%18 (prim:+^ acc%2 4)])
                                  (main:S2Dispatch.goM5uA
                                    a%17
                                    rest%6
                                    a%18))))]
                           [else
                            (let ([a%10 ((record-accessor
                                           (%rtd
                                             "main:S2Lib.R4%rtd%b12c7c6f9a503885"
                                             main:S2Lib.R4%rtd
                                             1)
                                           0)
                                          x1%7)])
                              (let ([a%19 (prim:-^ n%0 1)])
                                (let ([a%20 (prim:+^ acc%2 5)])
                                  (main:S2Dispatch.goM5uA
                                    a%19
                                    rest%6
                                    a%20))))])))))
               acc%2))])))
  (define main:S2Dispatch.goM5uB
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (fixnum? x1%7)
                       (case x1%7
                         [(0)
                          (let ([a%11 (prim:-^ n%0 1)])
                            (let ([a%12 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goM5uB a%11 rest%6 a%12)))]
                         [else
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goM5uB a%13 rest%6 a%14)))])
                       (let ([%r (record-rtd x1%7)])
                         (cond
                           [(eq? %r
                                 (%rtd
                                   "main:S2Lib.R2%rtd%8824838395b20e7b"
                                   main:S2Lib.R2%rtd
                                   1))
                            (let ([a%8 ((record-accessor
                                          (%rtd
                                            "main:S2Lib.R2%rtd%8824838395b20e7b"
                                            main:S2Lib.R2%rtd
                                            1)
                                          0)
                                         x1%7)])
                              (let ([a%15 (prim:-^ n%0 1)])
                                (let ([a%16 (prim:+^ acc%2 3)])
                                  (main:S2Dispatch.goM5uB
                                    a%15
                                    rest%6
                                    a%16))))]
                           [(eq? %r
                                 (%rtd
                                   "main:S2Lib.R3%rtd%6f10e3089c89d914"
                                   main:S2Lib.R3%rtd
                                   1))
                            (let ([a%9 ((record-accessor
                                          (%rtd
                                            "main:S2Lib.R3%rtd%6f10e3089c89d914"
                                            main:S2Lib.R3%rtd
                                            1)
                                          0)
                                         x1%7)])
                              (let ([a%17 (prim:-^ n%0 1)])
                                (let ([a%18 (prim:+^ acc%2 4)])
                                  (main:S2Dispatch.goM5uB
                                    a%17
                                    rest%6
                                    a%18))))]
                           [else
                            (let ([a%10 ((record-accessor
                                           (%rtd
                                             "main:S2Lib.R4%rtd%b12c7c6f9a503885"
                                             main:S2Lib.R4%rtd
                                             1)
                                           0)
                                          x1%7)])
                              (let ([a%19 (prim:-^ n%0 1)])
                                (let ([a%20 (prim:+^ acc%2 5)])
                                  (main:S2Dispatch.goM5uB
                                    a%19
                                    rest%6
                                    a%20))))])))))
               acc%2))])))
  (define main:S2Dispatch.goM5uC
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (if (fixnum? x1%7)
                       (case x1%7
                         [(0)
                          (let ([a%11 (prim:-^ n%0 1)])
                            (let ([a%12 (prim:+^ acc%2 1)])
                              (main:S2Dispatch.goM5uC a%11 rest%6 a%12)))]
                         [else
                          (let ([a%13 (prim:-^ n%0 1)])
                            (let ([a%14 (prim:+^ acc%2 2)])
                              (main:S2Dispatch.goM5uC a%13 rest%6 a%14)))])
                       (let ([%r (record-rtd x1%7)])
                         (cond
                           [(eq? %r
                                 (%rtd
                                   "main:S2Lib.R2%rtd%8824838395b20e7b"
                                   main:S2Lib.R2%rtd
                                   1))
                            (let ([a%8 ((record-accessor
                                          (%rtd
                                            "main:S2Lib.R2%rtd%8824838395b20e7b"
                                            main:S2Lib.R2%rtd
                                            1)
                                          0)
                                         x1%7)])
                              (let ([a%15 (prim:-^ n%0 1)])
                                (let ([a%16 (prim:+^ acc%2 3)])
                                  (main:S2Dispatch.goM5uC
                                    a%15
                                    rest%6
                                    a%16))))]
                           [(eq? %r
                                 (%rtd
                                   "main:S2Lib.R3%rtd%6f10e3089c89d914"
                                   main:S2Lib.R3%rtd
                                   1))
                            (let ([a%9 ((record-accessor
                                          (%rtd
                                            "main:S2Lib.R3%rtd%6f10e3089c89d914"
                                            main:S2Lib.R3%rtd
                                            1)
                                          0)
                                         x1%7)])
                              (let ([a%17 (prim:-^ n%0 1)])
                                (let ([a%18 (prim:+^ acc%2 4)])
                                  (main:S2Dispatch.goM5uC
                                    a%17
                                    rest%6
                                    a%18))))]
                           [else
                            (let ([a%10 ((record-accessor
                                           (%rtd
                                             "main:S2Lib.R4%rtd%b12c7c6f9a503885"
                                             main:S2Lib.R4%rtd
                                             1)
                                           0)
                                          x1%7)])
                              (let ([a%19 (prim:-^ n%0 1)])
                                (let ([a%20 (prim:+^ acc%2 5)])
                                  (main:S2Dispatch.goM5uC
                                    a%19
                                    rest%6
                                    a%20))))])))))
               acc%2))])))
  (define main:S2Dispatch.loopM5uA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goM5uA
                       m%2
                       main:S2Lib.patM5u
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopM5uB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goM5uB
                       m%2
                       main:S2Lib.patM5u
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopM5uC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goM5uC
                       m%2
                       main:S2Lib.patM5u
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.gofloorA
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([a%8 (prim:-^ n%0 1)])
                     (let ([a%9 (prim:+^ acc%2 1)])
                       (main:S2Dispatch.gofloorA a%8 rest%6 a%9)))))
               acc%2))])))
  (define main:S2Dispatch.gofloorB
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([a%8 (prim:-^ n%0 1)])
                     (let ([a%9 (prim:+^ acc%2 1)])
                       (main:S2Dispatch.gofloorB a%8 rest%6 a%9)))))
               acc%2))])))
  (define main:S2Dispatch.gofloorC
    (lambda (n%0 xs%1 acc%2)
      (case n%0
        [(0) acc%2]
        [else
         (let ([xs1%4 (whnf xs%1)])
           (if (pair? xs1%4)
               (let ([x%5 (car xs1%4)] [rest%6 (cdr xs1%4)])
                 (let ([x1%7 (if (thunk? x%5)
                                 (let ([%w (force-thunk x%5)])
                                   (set-car! xs1%4 %w)
                                   %w)
                                 x%5)])
                   (let ([a%8 (prim:-^ n%0 1)])
                     (let ([a%9 (prim:+^ acc%2 1)])
                       (main:S2Dispatch.gofloorC a%8 rest%6 a%9)))))
               acc%2))])))
  (define main:S2Dispatch.loopfloorA
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.gofloorA
                       m%2
                       main:S2Lib.pat20u
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopfloorB
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.gofloorB
                       m%2
                       main:S2Lib.pat20u
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopfloorC
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.gofloorC
                       m%2
                       main:S2Lib.pat20u
                       0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goAlloc1A
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([a%5 n%0])
           (let ([c%3 ((record-constructor
                         (%rtd
                           "main:S2Lib.A2%rtd%0d3da89c0a7d0a68"
                           main:S2Lib.A2%rtd
                           1))
                        a%5)])
             (let ([r%4 (main:S2Lib.keep1 c%3)])
               (let ([a%6 (prim:-^ n%0 1)])
                 (let ([a%7 (prim:+^ acc%1 r%4)])
                   (main:S2Dispatch.goAlloc1A a%6 a%7))))))])))
  (define main:S2Dispatch.goAlloc1B
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([a%5 n%0])
           (let ([c%3 ((record-constructor
                         (%rtd
                           "main:S2Lib.A2%rtd%0d3da89c0a7d0a68"
                           main:S2Lib.A2%rtd
                           1))
                        a%5)])
             (let ([r%4 (main:S2Lib.keep1 c%3)])
               (let ([a%6 (prim:-^ n%0 1)])
                 (let ([a%7 (prim:+^ acc%1 r%4)])
                   (main:S2Dispatch.goAlloc1B a%6 a%7))))))])))
  (define main:S2Dispatch.goAlloc1C
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([a%5 n%0])
           (let ([c%3 ((record-constructor
                         (%rtd
                           "main:S2Lib.A2%rtd%0d3da89c0a7d0a68"
                           main:S2Lib.A2%rtd
                           1))
                        a%5)])
             (let ([r%4 (main:S2Lib.keep1 c%3)])
               (let ([a%6 (prim:-^ n%0 1)])
                 (let ([a%7 (prim:+^ acc%1 r%4)])
                   (main:S2Dispatch.goAlloc1C a%6 a%7))))))])))
  (define main:S2Dispatch.loopAlloc1A
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goAlloc1A m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopAlloc1B
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goAlloc1B m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopAlloc1C
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goAlloc1C m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.goAlloc2A
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([a%5 n%0])
           (let ([a%6 n%0])
             (let ([c%3 ((record-constructor
                           (%rtd
                             "main:S2Lib.Q1%rtd%5d62302bc5c20954"
                             main:S2Lib.Q1%rtd
                             2))
                          a%5
                          a%6)])
               (let ([r%4 (main:S2Lib.keep2 c%3)])
                 (let ([a%7 (prim:-^ n%0 1)])
                   (let ([a%8 (prim:+^ acc%1 r%4)])
                     (main:S2Dispatch.goAlloc2A a%7 a%8)))))))])))
  (define main:S2Dispatch.goAlloc2B
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([a%5 n%0])
           (let ([a%6 n%0])
             (let ([c%3 ((record-constructor
                           (%rtd
                             "main:S2Lib.Q1%rtd%5d62302bc5c20954"
                             main:S2Lib.Q1%rtd
                             2))
                          a%5
                          a%6)])
               (let ([r%4 (main:S2Lib.keep2 c%3)])
                 (let ([a%7 (prim:-^ n%0 1)])
                   (let ([a%8 (prim:+^ acc%1 r%4)])
                     (main:S2Dispatch.goAlloc2B a%7 a%8)))))))])))
  (define main:S2Dispatch.goAlloc2C
    (lambda (n%0 acc%1)
      (case n%0
        [(0) acc%1]
        [else
         (let ([a%5 n%0])
           (let ([a%6 n%0])
             (let ([c%3 ((record-constructor
                           (%rtd
                             "main:S2Lib.Q1%rtd%5d62302bc5c20954"
                             main:S2Lib.Q1%rtd
                             2))
                          a%5
                          a%6)])
               (let ([r%4 (main:S2Lib.keep2 c%3)])
                 (let ([a%7 (prim:-^ n%0 1)])
                   (let ([a%8 (prim:+^ acc%1 r%4)])
                     (main:S2Dispatch.goAlloc2C a%7 a%8)))))))])))
  (define main:S2Dispatch.loopAlloc2A
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goAlloc2A m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopAlloc2B
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goAlloc2B m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.loopAlloc2C
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r%3 (main:S2Dispatch.goAlloc2C m%2 0)])
            (let ([r%4 r%3]) r%4))))))
  (define main:S2Dispatch.check
    (lambda (n%0)
      (let ([n1%1 (whnf n%0)])
        (let ([m%2 n1%1])
          (let ([r0%3 (main:S2Dispatch.goK2uA
                        m%2
                        main:S2Lib.pat2u
                        0)])
            (let ([r1%4 (main:S2Dispatch.goK5uA
                          m%2
                          main:S2Lib.pat5u
                          0)])
              (let ([r2%5 (main:S2Dispatch.goK5fA
                            m%2
                            main:S2Lib.pat5f
                            0)])
                (let ([r3%6 (main:S2Dispatch.goK5lA
                              m%2
                              main:S2Lib.pat5l
                              0)])
                  (let ([r4%7 (main:S2Dispatch.goK5rA
                                m%2
                                main:S2Lib.pat5r
                                0
                                main:S2Lib.pat5r)])
                    (let ([r5%8 (main:S2Dispatch.goK5rlA
                                  m%2
                                  main:S2Lib.pat5rl
                                  0
                                  main:S2Lib.pat5rl)])
                      (let ([r6%9 (main:S2Dispatch.goK20uA
                                    m%2
                                    main:S2Lib.pat20u
                                    0)])
                        (let ([r7%10 (main:S2Dispatch.goK20fA
                                       m%2
                                       main:S2Lib.pat20f
                                       0)])
                          (let ([r8%11 (main:S2Dispatch.goK20lA
                                         m%2
                                         main:S2Lib.pat20l
                                         0)])
                            (let ([r9%12 (main:S2Dispatch.goK20rA
                                           m%2
                                           main:S2Lib.pat20r
                                           0
                                           main:S2Lib.pat20r)])
                              (let ([r10%13 (main:S2Dispatch.goK20rlA
                                              m%2
                                              main:S2Lib.pat20rl
                                              0
                                              main:S2Lib.pat20rl)])
                                (let ([r11%14 (main:S2Dispatch.goM5uA
                                                m%2
                                                main:S2Lib.patM5u
                                                0)])
                                  (let ([r12%15 (main:S2Dispatch.gofloorA
                                                  m%2
                                                  main:S2Lib.pat20u
                                                  0)])
                                    (let ([r13%16 (main:S2Dispatch.goAlloc1A
                                                    m%2
                                                    0)])
                                      (let ([r14%17 (main:S2Dispatch.goAlloc2A
                                                      m%2
                                                      0)])
                                        (let ([a%31 (let ([a%30 (let ([a%29 (let ([a%28 (let ([a%27 (let ([a%26 (let ([a%25 (let ([a%24 (let ([a%23 (let ([a%22 (let ([a%21 (let ([a%20 (let ([a%19 (let ([a%18 (prim:+^
                                                                                                                                                                                                                  r0%3
                                                                                                                                                                                                                  r1%4)])
                                                                                                                                                                                                      (prim:+^
                                                                                                                                                                                                        a%18
                                                                                                                                                                                                        r2%5))])
                                                                                                                                                                                          (prim:+^
                                                                                                                                                                                            a%19
                                                                                                                                                                                            r3%6))])
                                                                                                                                                                              (prim:+^
                                                                                                                                                                                a%20
                                                                                                                                                                                r4%7))])
                                                                                                                                                                  (prim:+^
                                                                                                                                                                    a%21
                                                                                                                                                                    r5%8))])
                                                                                                                                                      (prim:+^
                                                                                                                                                        a%22
                                                                                                                                                        r6%9))])
                                                                                                                                          (prim:+^
                                                                                                                                            a%23
                                                                                                                                            r7%10))])
                                                                                                                              (prim:+^
                                                                                                                                a%24
                                                                                                                                r8%11))])
                                                                                                                  (prim:+^
                                                                                                                    a%25
                                                                                                                    r9%12))])
                                                                                                      (prim:+^
                                                                                                        a%26
                                                                                                        r10%13))])
                                                                                          (prim:+^
                                                                                            a%27
                                                                                            r11%14))])
                                                                              (prim:+^
                                                                                a%28
                                                                                r12%15))])
                                                                  (prim:+^
                                                                    a%29
                                                                    r13%16))])
                                                      (prim:+^
                                                        a%30
                                                        r14%17))])
                                          (let ([r%32 a%31])
                                            r%32))))))))))))))))))))))
