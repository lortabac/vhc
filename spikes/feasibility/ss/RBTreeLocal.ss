;; Hand-compiled RBTree.hs at VHC -O1.
;; Color: R=0 B=1 (fixnum tags). Tree: E=0, T = record (c a y b), lazy fields.
;; Demand: balance strict in color only; insert/ins/member strict in the tree;
;; build strict in n; count strict in n and acc.  The desugarer's join points
;; (demoted to lets by the plugin) are recognised again by lowering (§7.3).
(import (vhc rt))
(let ()


(define-syntax fT-c (syntax-rules () [(_ o) (force-field T-c T-c-set! o)]))
(define-syntax fT-a (syntax-rules () [(_ o) (force-field T-a T-a-set! o)]))
(define-syntax fT-y (syntax-rules () [(_ o) (force-field T-y T-y-set! o)]))
(define-syntax fT-b (syntax-rules () [(_ o) (force-field T-b T-b-set! o)]))

(define |main:Main.$wbalance|
  (lambda (col l z d)
    (let ([fail0 (lambda () (make-T col l z d))])
      (if (not (eqv? col 1)) (fail0)
          (let ([fail1
                 (lambda ()
                   (let ([d (force d)])
                     (if (fixnum? d) (fail0)
                         (if (not (eqv? (fT-c d) 0)) (fail0)
                             (let ([dz (T-y d)] [dr (T-b d)])
                               (let ([fail2
                                      (lambda ()
                                        (let ([dr (fT-b d)])
                                          (if (fixnum? dr) (fail0)
                                              (if (not (eqv? (fT-c dr) 0)) (fail0)
                                                  (make-T 0 (make-T 1 l z (T-a d)) dz
                                                          (make-T 1 (T-a dr) (T-y dr) (T-b dr)))))))])
                                 (let ([dl (fT-a d)])
                                   (if (fixnum? dl) (fail2)
                                       (if (not (eqv? (fT-c dl) 0)) (fail2)
                                           (make-T 0 (make-T 1 l z (T-a dl)) (T-y dl)
                                                   (make-T 1 (T-b dl) dz dr)))))))))))])
            (let ([l (force l)])
              (if (fixnum? l) (fail1)
                  (if (not (eqv? (fT-c l) 0)) (fail1)
                      (let ([ly (T-y l)])
                        (let ([fail3
                               (lambda ()
                                 (let ([lr (fT-b l)])
                                   (if (fixnum? lr) (fail1)
                                       (if (not (eqv? (fT-c lr) 0)) (fail1)
                                           (make-T 0 (make-T 1 (T-a l) ly (T-a lr)) (T-y lr)
                                                   (make-T 1 (T-b lr) z d))))))])
                          (let ([ll (fT-a l)])
                            (if (fixnum? ll) (fail3)
                                (if (not (eqv? (fT-c ll) 0)) (fail3)
                                    (make-T 0 (make-T 1 (T-a ll) (T-y ll) (T-b ll)) ly
                                            (make-T 1 (T-b l) z d)))))))))))))))

(define |main:Main.$winsert|
  (let ([ins-code                        ; ins a: fv1=a s2=ins
         (lambda (th a)
           (let ([ins (thunk2-s2 th)])
             (thunk2-s2-set! th #f)
             (ins (force a))))])
    (lambda (x s)
      (letrec ([ins (lambda (tr)
                      (if (fixnum? tr) (make-T 0 0 x 0)
                          (let* ([xv (force x)] [yv (fT-y tr)])
                            (if (< xv yv)
                                (|main:Main.$wbalance| (fT-c tr) (make-thunk2 ins-code (T-a tr) ins) (T-y tr) (T-b tr))
                                (if (> xv yv)
                                    (|main:Main.$wbalance| (fT-c tr) (T-a tr) (T-y tr) (make-thunk2 ins-code (T-b tr) ins))
                                    tr)))))])
        (let ([r (ins s)])
          (if (fixnum? r) 0 (make-T 1 (T-a r) (T-y r) (T-b r))))))))

(define |main:Main.$wmember|
  (lambda (x tr)
    (if (fixnum? tr) 0
        (let* ([xv (force x)] [yv (fT-y tr)])
          (if (< xv yv) (|main:Main.$wmember| x (fT-a tr))
              (if (> xv yv) (|main:Main.$wmember| x (fT-b tr)) 1))))))

(define |main:Main.$wnext|
  (lambda (s)
    (let ([a (int+ (int* s 69069) 1)])
      (if (= 16777216 0) (|base:GHC.Internal.Real.divZeroError|)
          (if (= 16777216 -1) 0 (int-mod a 16777216))))))

(define |main:Main.$wbuild|
  (let ([next-code (lambda (th s) (|main:Main.$wnext| (force s)))]
        [insert-code                     ; insert s t: fv1=s s2=t
         (lambda (th s)
           (let ([t (thunk2-s2 th)])
             (thunk2-s2-set! th #f)
             (|main:Main.$winsert| s (force t))))])
    (lambda (n s t)
      (if (eqv? n 0) (force t)
          (|main:Main.$wbuild| (int- n 1) (make-thunk1 next-code s) (make-thunk2 insert-code s t))))))

(define |main:Main.$wcount|
  (let ([next-code (lambda (th s) (|main:Main.$wnext| (force s)))])
    (lambda (n s t acc)
      (if (eqv? n 0) acc
          (|main:Main.$wcount| (int- n 1) (make-thunk1 next-code s) t
                               (if (eqv? (|main:Main.$wmember| s (force t)) 0) acc (int+ acc 1)))))))

(define |main:Main.main|
  (let ([t-code (lambda (th _) (|main:Main.$wbuild| 1000000 42 0))])
    (lambda (s)
      (let ([t (make-thunk1 t-code 0)])
        (display (|main:Main.$wcount| 1000000 42 t 0))
        (newline)))))

(vhc-start |main:Main.main|)

)
