;;; (vhc backend core-iface)'s parts: rep-width and decl->tycon's
;;; repr classes. The binder kinds are tested through bin/vhc-backend
;;; in vhc-backend.ss.
(import (chezscheme) (tests harness)
        (vhc backend core-iface)
        (vhc backend iface)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types iface) iface:))

;;; rep-width

(check-equal! "width lifted" 1 (rep-width core:lifted))
(check-equal! "width int" 1 (rep-width core:int))
(check-equal! "width double" 1 (rep-width core:double))
(check-equal! "width zero" 1 (rep-width core:zero))
(check-equal! "width tuple" 2 (rep-width (core:make-tuple (list core:int core:lifted))))
(check-equal! "width tuple with zero" 3
              (rep-width (core:make-tuple (list core:zero core:int core:lifted))))
(check-equal! "width nested tuple" 3
              (rep-width (core:make-tuple
                          (list core:int (core:make-tuple (list core:word core:double))))))
(check-equal! "width sum: its slots" 3
              (rep-width (core:make-sum (list core:word core:lifted core:int))))
(check-equal! "width tuple of a sum" 4
              (rep-width (core:make-tuple
                          (list core:lifted
                                (core:make-sum (list core:word core:lifted core:int))))))

;;; decl->tycon

(define (e u m o) (core:make-e u m o))
(define type-ty (core:make-tcon (e "ghc-internal" "GHC.Internal.Types" "Type") '()))

;; A con of the type named tname: occ, tag and the reps of its
;; repargs (none strict).
(define (con tname occ tag reps)
  (let ([n (e (core:e-unit tname) (core:e-module tname) occ)])
    (core:make-con n tag '() '() '() (core:make-tcon tname '()) n
                   (map (lambda (r) (core:make-reparg type-ty r #f)) reps)
                   #f)))

(define (data u m occ cons-of)
  (let ([n (e u m occ)])
    (core:make-data n '() type-ty (cons-of n))))

(define (reprs t)
  (map (lambda (d) (iface:dcon-repr d)) (iface:tycon-cons t)))

;; GHC.Internal.Types.List: pair and nil, listed in tag order.
(let ([t (decl->tycon
          (data "ghc-internal" "GHC.Internal.Types" "List"
                (lambda (n) (list (con n ":" 2 (list core:lifted core:lifted))
                                  (con n "[]" 1 '())))))])
  (check-equal! "List occs in tag order" '("[]" ":")
                (map iface:dcon-occ (iface:tycon-cons t)))
  (check! "List nil and pair"
          (let ([rs (reprs t)])
            (and (iface:nil? (car rs)) (iface:pair? (cadr rs))))))

;; The same shape elsewhere is a tag and a record.
(let ([t (decl->tycon
          (data "main" "M" "List"
                (lambda (n) (list (con n "[]" 1 '())
                                  (con n ":" 2 (list core:lifted core:lifted))))))])
  (check! "other List: tag and record"
          (let ([rs (reprs t)])
            (and (iface:tag? (car rs)) (iface:record? (cadr rs))))))

;; Box: one con, one scalar non-lifted field. Not with two cons, a
;; lifted field, or a tuple field.
(define (one-con-repr reps)
  (car (reprs (decl->tycon (data "main" "M" "T" (lambda (n) (list (con n "K" 1 reps))))))))

(check! "box int" (iface:box? (one-con-repr (list core:int))))
(check! "box double" (iface:box? (one-con-repr (list core:double))))
(check! "box unlifted" (iface:box? (one-con-repr (list core:unlifted))))
(check! "lifted field: record" (iface:record? (one-con-repr (list core:lifted))))
(check! "tuple field: record"
        (iface:record? (one-con-repr (list (core:make-tuple (list core:int core:int))))))
(check! "zero field: tag" (iface:tag? (one-con-repr (list core:zero))))
(check! "two int fields: record" (iface:record? (one-con-repr (list core:int core:int))))
(check! "int con of two: record"
        (iface:record?
         (cadr (reprs (decl->tycon
                       (data "main" "M" "T"
                             (lambda (n) (list (con n "A" 1 '())
                                               (con n "B" 2 (list core:int))))))))))
(check-equal! "record uid is con-uid"
              (con-uid (con (e "main" "M" "T") "K" 1 (list core:lifted)))
              (iface:record-uid (one-con-repr (list core:lifted))))

;; family, axiom and abstract have no tycon.
(check-equal! "family: none" #f
              (decl->tycon (core:make-family (e "main" "M" "F") '() type-ty)))
(check-equal! "abstract: none" #f
              (decl->tycon (core:make-abstract (e "main" "M" "A") '() type-ty)))
(check-equal! "axiom: none" #f
              (decl->tycon (core:make-axiom (e "main" "M" "N:A") core:representational
                                            (e "main" "M" "A") '())))
