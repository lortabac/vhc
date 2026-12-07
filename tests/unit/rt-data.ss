;;; Tests for (vhc runtime data). An rt- test: make test runs it
;;; against both variants (only prims' record ops differ, so both must
;;; give the same results).
(import (chezscheme) (tests harness) (only (tests unit-util) contains?)
        (vhc runtime prims) (vhc runtime thunk) (vhc runtime data)
        (only (vhc runtime thread) current-thread))

(printf "prims-variant: ~a\n" prims-variant)

;;; Exports

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

(define exports (environment-symbols (environment '(vhc runtime data))))

;; The list is a contract: codegen (S04) emits these names.
(check-equal! "exports"
              (sort-symbols '(make-con-rtd register-tag-table! data->tag
                              force-field! force-car! force-cdr! value->number))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

(check-equal! "no export is a keyword" '()
              (filter (lambda (x)
                        (guard (e [else #t])
                          (eval x (environment '(vhc runtime data)))
                          #f))
                      exports))

;;; Helpers

;; What the call (f) raises, or #f if it returns.
(define (raised f)
  (call/cc
   (lambda (k)
     (with-exception-handler
      (lambda (c) (k c))
      (lambda () (f) #f)))))

;; Does (f) raise an error whose message holds sub?
(define (error-with? f sub)
  (let ([c (raised f)])
    (and c (message-condition? c) (contains? (condition-message c) sub))))

;; Does (f) raise an error whose irritants hold x?
(define (irritant? f x)
  (let ([c (raised f)])
    (and c (irritants-condition? c)
         (and (member x (condition-irritants c)) #t))))

;; A thunk whose code counts its runs in box b and gives v.
(define (counted-thunk b v)
  (make-thunk1 (lambda (t fv1) (set-box! b (+ (unbox b) 1)) v) 0))

;; Like counted-thunk, already forced once.
(define (evaluated-thunk v)
  (let ([t (counted-thunk (box 0) v)])
    (force-thunk t)
    t))

;;; make-con-rtd

(define just-rtd (make-con-rtd "main:Data.Just#0a1b" 'Just 1))
(define pair-rtd (make-con-rtd "main:Data.P#0a1b" 'P 2))
(define triple-rtd (make-con-rtd "main:Data.T#0a1b" 'T 3))
(define quad-rtd (make-con-rtd "main:Data.Q#0a1b" 'Q 4))

(check! "rtd: same uid, eq?" (eq? just-rtd (make-con-rtd "main:Data.Just#0a1b" 'Just 1)))
(check! "rtd: another name, same rtd"
        (eq? just-rtd (make-con-rtd "main:Data.Just#0a1b" 'Other 1)))
(check-equal! "rtd: uid" (string->symbol "main:Data.Just#0a1b")
              (record-type-uid just-rtd))
(check! "rtd: changed hash, new rtd"
        (not (eq? just-rtd (make-con-rtd "main:Data.Just#ffff" 'Just 1))))
(check! "rtd: sealed" (record-type-sealed? triple-rtd))
(check! "rtd: not opaque" (not (record-type-opaque? triple-rtd)))
(check-equal! "rtd: no parent" #f (record-type-parent triple-rtd))
(check-equal! "rtd: 3 fields" 3 (vector-length (record-type-field-names triple-rtd)))
(check! "rtd: fields mutable"
        (for-all (lambda (i) (record-field-mutable? triple-rtd i)) '(0 1 2)))

(check! "rtd: same uid, another count, raises"
        (error-with? (lambda () (make-con-rtd "main:Data.Just#0a1b" 'Just 2))
                     "another layout"))
(check! "rtd: the error names the uid"
        (irritant? (lambda () (make-con-rtd "main:Data.Just#0a1b" 'Just 2))
                   "main:Data.Just#0a1b"))
(check! "rtd: the error keeps Chez's message"
        (let ([c (raised (lambda () (make-con-rtd "main:Data.Just#0a1b" 'Just 2)))])
          (and (exists (lambda (x)
                         (and (string? x) (contains? x "incompatible record type")))
                       (condition-irritants c))
               #t)))
(check-error! "rtd: uid not a string" (lambda () (make-con-rtd 'x 'X 1)))
(check-error! "rtd: empty uid" (lambda () (make-con-rtd "" 'X 1)))
(check-error! "rtd: name not a symbol" (lambda () (make-con-rtd "main:A.X#1" "X" 1)))
(check-error! "rtd: negative nfields" (lambda () (make-con-rtd "main:A.X#1" 'X -1)))
(check-error! "rtd: nfields not a fixnum" (lambda () (make-con-rtd "main:A.X#1" 'X 1.0)))

(let ([r0 (make-con-rtd "main:A.Zero#1" 'Zero 0)])
  (check! "rtd: 0 fields" (record? ((record-constructor r0)) r0)))

(let* ([r64 (make-con-rtd "main:A.Big#1" 'Big 64)]
       [x (apply (record-constructor r64) (iota 64))])
  (check-equal! "rtd: 64 fields, last" 63 ((record-accessor r64 63) x))
  ((record-mutator r64 63) x 'z)
  (check-equal! "rtd: 64 fields, set last" 'z ((record-accessor r64 63) x)))

;; Sizes (spec §8.10). As in rt-thunk.ss: after the collect, the
;; statics are old, so compute-size counts only the fresh record.
(define make-just (record-constructor just-rtd))
(define make-pair (record-constructor pair-rtd))
(define make-triple (record-constructor triple-rtd))
(define make-quad (record-constructor quad-rtd))
(collect (collect-maximum-generation))
(check-equal! "sizes: 1...4 fields" '(16 32 32 48)
              (list (compute-size (make-just 1) 0)
                    (compute-size (make-pair 1 2) 0)
                    (compute-size (make-triple 1 2 3) 0)
                    (compute-size (make-quad 1 2 3 4) 0)))

;;; D102 through compiled code (in memory)

;; The object code of forms.
(define (compile-bytes forms)
  (let-values ([(p get) (open-bytevector-output-port)])
    (for-each (lambda (f) (compile-to-port (list f) p)) forms)
    (get)))

;; Loads object code: the value of its last form.
(define (load-bytes bv)
  (load-compiled-from-port (open-bytevector-input-port bv)))

;; An object that quotes the rtd (what codegen may emit).
(let* ([bv (compile-bytes (list `(lambda () ',pair-rtd)))]
       [a ((load-bytes bv))]
       [b ((load-bytes bv))])
  (check! "load: quoted rtd, first load eq?" (eq? a pair-rtd))
  (check! "load: quoted rtd, second load eq?" (eq? b pair-rtd)))

;; An object that calls make-con-rtd at load.
(let* ([bv (compile-bytes
            (list '(let ()
                     (import (vhc runtime data))
                     (make-con-rtd "main:Data.P#0a1b" 'P 2))))]
       [a (load-bytes bv)]
       [b (load-bytes bv)])
  (check! "load: make-con-rtd at load, eq?" (and (eq? a pair-rtd) (eq? b pair-rtd))))

;; An accessor from the first load reads a record made after the
;; second.
(let* ([acc-bv (compile-bytes
                (list `(lambda (x) ((record-accessor ',pair-rtd 1) x))))]
       [mk-bv (compile-bytes
               (list `(lambda (a b) ((record-constructor ',pair-rtd) a b))))]
       [acc (load-bytes acc-bv)]
       [mk (load-bytes mk-bv)])
  (load-bytes mk-bv)
  (check-equal! "load: old accessor, new record" 'b (acc (mk 'a 'b))))

;; Another uid (a changed hash) in an object gives a new rtd.
(let ([other ((load-bytes
               (compile-bytes
                (list `(lambda () ',(make-con-rtd "main:Data.P#9999" 'P 2))))))])
  (check! "load: changed hash, new rtd" (not (eq? other pair-rtd))))

;;; The cp0 contract: record ops on a quoted rtd are inline

;; Does the s-expression x hold a symbol named name? By name, since a
;; call that stays shows up as a gensym.
(define (holds? x name)
  (cond
    [(symbol? x) (string=? (symbol->string x) name)]
    [(pair? x) (or (holds? (car x) name) (holds? (cdr x) name))]
    [else #f]))

(for-each
 (lambda (n)
   (let ([code (parameterize ([optimize-level n])
                 (expand/optimize
                  `(lambda (x a b)
                     (list ((record-accessor ',pair-rtd 1) x)
                           ((record-mutator ',pair-rtd 0) x a)
                           ((record-constructor ',pair-rtd) a b)))))])
     (for-each
      (lambda (op)
        (check! (format "cp0 ~a: ~a is inline" n op) (not (holds? code op))))
      '("record-accessor" "record-mutator" "record-constructor")))
   (let ([code (parameterize ([optimize-level n])
                 (expand/optimize
                  '(lambda (r) (import (vhc runtime data)) (force-field! r 0))))])
     (printf "inline ~a: force-field! ~a\n" n
             (if (holds? code "force-field!") "stays a call" "is inlined"))))
 '(2 3))

;;; Tags

;; An enumeration: no table. Also the tagToEnum# round trip: tagToEnum#
;; is the identity, so (data->tag k) must be k.
(for-each
 (lambda (k) (check-equal! (format "tag: enum ~a" k) k (data->tag k)))
 '(0 1 2 7))

;; Maybe: Nothing is 0, Just 1.
(register-tag-table! 'Maybe (list (cons 0 0) (cons just-rtd 1)))
(check-equal! "tag: Nothing" 0 (data->tag 0))
(check-equal! "tag: Just" 1 (data->tag (make-just 'x)))

;; A | B x | C | D x y
(define b-rtd (make-con-rtd "main:M.B#1" 'B 1))
(define d-rtd (make-con-rtd "main:M.D#1" 'D 2))
(register-tag-table! 'Mixed
                     (list (cons 0 0) (cons b-rtd 1) (cons 2 2) (cons d-rtd 3)))
(check-equal! "tag: mixed"
              '(0 1 2 3)
              (list (data->tag 0)
                    (data->tag ((record-constructor b-rtd) 'x))
                    (data->tag 2)
                    (data->tag ((record-constructor d-rtd) 'x 'y))))

;; 12 constructors: odd tags are records, even ones nullary.
(let* ([rtds (map (lambda (i)
                    (and (odd? i)
                         (make-con-rtd (format "main:M.F~a#1" i)
                                       (string->symbol (format "F~a" i)) 1)))
                  (iota 12))]
       [entries (map (lambda (i r) (cons (or r i) i)) (iota 12) rtds)])
  (register-tag-table! 'Family entries)
  (check-equal! "tag: 12 constructors" (iota 12)
                (map (lambda (i r) (data->tag (if r ((record-constructor r) i) i)))
                     (iota 12) rtds)))

;; Lists never get a table.
(check-equal! "tag: []" 0 (data->tag '()))
(check-equal! "tag: (:)" 1 (data->tag (list 1 2)))

;; data->tag forces its argument.
(let* ([b (box 0)] [t (counted-thunk b (make-just 1))])
  (check-equal! "tag: thunk of Just" 1 (data->tag t))
  (check-equal! "tag: thunk again" 1 (data->tag t))
  (check-equal! "tag: thunk code ran once" 1 (unbox b)))

;; A reload with a reordered type: the new tag wins.
(let ([r (make-con-rtd "main:M.Re#1" 'Re 1)])
  (register-tag-table! 'Re (list (cons r 0) (cons 1 1)))
  (check-equal! "tag: before reorder" 0 (data->tag ((record-constructor r) 1)))
  (register-tag-table! 'Re (list (cons 0 0) (cons r 1)))
  (check-equal! "tag: after reorder" 1 (data->tag ((record-constructor r) 1))))

(let ([r (make-con-rtd "main:M.Unreg%rtd%1" 'Unreg 1)])
  (check! "tag: unregistered record raises"
          (error-with? (lambda () (data->tag ((record-constructor r) 1)))
                       "no tag table")))

;; A con rtd is told by its uid (it has a %), not by make-con-rtd:
;; in compiled code the rtd comes from the .so as a fasl constant.
;; This one is made by hand, with make-con-rtd's layout, and its
;; record goes through fasl.
(let* ([r (make-record-type-descriptor 'Fasl #f 'main:M.Fasl%rtd%1 #t #f '(1 . 1))]
       [x ((record-constructor r) 1)]
       [y (let-values ([(port get) (open-bytevector-output-port)])
            (fasl-write x port)
            (fasl-read (open-bytevector-input-port (get))))])
  (check! "tag: fasl: the same rtd" (eq? r (record-rtd y)))
  (check! "tag: a con rtd not from make-con-rtd raises"
          (error-with? (lambda () (data->tag y)) "no tag table")))

;; A runtime record type: a vhc: uid, no %.
(let ([r (make-record-type-descriptor 'pay #f 'vhc:test-payload #t #f '(1 . 0))])
  (check-equal! "tag: a vhc: record is 0" 0 (data->tag ((record-constructor r) 1))))
;; Any other value is a box's payload: 0, as GHC (one constructor).
(for-each
 (lambda (c)
   (check-equal! (string-append "tag: " (car c) " is 0") 0 (data->tag (cdr c))))
 (list (cons "flonum" 1.5)
       (cons "bignum" (expt 2 100))
       (cons "bytevector" (bytevector 1 2))
       (cons "vector" (vector 1))
       (cons "box" (box 1))
       (cons "runtime record" (current-thread))
       (cons "string" "s")))
(check! "tag: procedure raises"
        (error-with? (lambda () (data->tag car)) "not a constructor value"))

;; Bad tables register nothing.
(let ([r (make-con-rtd "main:M.Bad%rtd%1" 'Bad 1)])
  (check-error! "register: nullary key is not its tag"
                (lambda () (register-tag-table! 'Bad (list (cons r 0) (cons 2 1)))))
  (check-error! "register: tag twice"
                (lambda () (register-tag-table! 'Bad (list (cons r 0) (cons 0 0)))))
  (check-error! "register: rtd twice"
                (lambda () (register-tag-table! 'Bad (list (cons r 0) (cons r 1)))))
  (check-error! "register: bad key"
                (lambda () (register-tag-table! 'Bad (list (cons r 0) (cons 'x 1)))))
  (check-error! "register: unsealed rtd"
                (lambda ()
                  (register-tag-table!
                   'Bad (list (cons (make-record-type-descriptor 'U #f #f #f #f '#())
                                    0)))))
  (check-error! "register: negative tag"
                (lambda () (register-tag-table! 'Bad (list (cons r -1)))))
  (check-error! "register: not a list"
                (lambda () (register-tag-table! 'Bad 'x)))
  ;; Tags must be exactly 0...n-1: catches a 1-based table.
  (check! "register: tags 5 and 9"
          (error-with? (lambda () (register-tag-table! 'Bad (list (cons 5 5) (cons r 9))))
                       "not 0...n-1"))
  (check! "register: 1-based tags"
          (error-with? (lambda () (register-tag-table! 'Bad (list (cons 1 1) (cons r 2))))
                       "not 0...n-1"))
  (check! "register: a bad table stores nothing"
          (error-with? (lambda () (data->tag ((record-constructor r) 1)))
                       "no tag table")))

(check-equal! "register: empty type" (void) (register-tag-table! 'Void '()))

;;; force-field!

(define triple-refs
  (list (record-accessor triple-rtd 0) (record-accessor triple-rtd 1)
        (record-accessor triple-rtd 2)))

;; The fields of a triple.
(define (triple-fields x) (map (lambda (f) (f x)) triple-refs))

;; A non-thunk is returned, the field is untouched.
(let* ([v (list 'a)] [x (make-triple v 2 3)])
  (check! "field: non-thunk returned" (eq? v (force-field! x 0)))
  (check! "field: non-thunk stays" (eq? v ((car triple-refs) x))))

;; An unevaluated thunk: runs once, written back.
(let* ([b (box 0)] [x (make-triple 1 (counted-thunk b 'v) 3)])
  (check-equal! "field: unevaluated, value" 'v (force-field! x 1))
  (check-equal! "field: unevaluated, written back" '(1 v 3) (triple-fields x))
  (check-equal! "field: again" 'v (force-field! x 1))
  (check-equal! "field: code ran once" 1 (unbox b)))

;; An evaluated thunk is written back too.
(let ([x (make-triple 1 2 (evaluated-thunk 'w))])
  (check-equal! "field: evaluated, value" 'w (force-field! x 2))
  (check-equal! "field: evaluated, written back" '(1 2 w) (triple-fields x)))

;; Values of each kind.
(for-each
 (lambda (c)
   (let ([x (make-just (counted-thunk (box 0) (cdr c)))])
     (force-field! x 0)
     (check! (format "field: written back ~a" (car c))
             (eq? (cdr c) ((record-accessor just-rtd 0) x)))))
 (list (cons "fixnum" 42) (cons "record" (make-just 1)) (cons "procedure" car)))

;; Only the field is forced: a lazy field inside its value is not.
(let* ([inner (counted-thunk (box 0) 'deep)]
       [outer (make-just inner)]
       [x (make-just (counted-thunk (box 0) outer))])
  (check! "field: one level" (eq? outer (force-field! x 0)))
  (check-equal! "field: inner not forced" 'unevaluated (thunk-state inner)))

;; A raise: nothing stored. The thunk stays blackholed (M2, see
;; docs/runtime.md) and the update-list head points to it, so put the
;; old head back.
(let* ([saved (update-list-head)]
       [t (make-thunk1 (lambda (t fv1) (error 'test "boom")) 0)]
       [x (make-just t)])
  (check! "field: raise caught" (error-with? (lambda () (force-field! x 0)) "boom"))
  (set-update-list-head! saved)
  (check! "field: raise stores nothing" (eq? t ((record-accessor just-rtd 0) x)))
  (check-equal! "field: raise leaves it blackholed" 'evaluating (thunk-state t)))

;;; force-car! and force-cdr!

(let* ([b (box 0)] [p (cons (counted-thunk b 'h) (counted-thunk b 'tl))])
  (check-equal! "car: value" 'h (force-car! p))
  (check-equal! "cdr: value" 'tl (force-cdr! p))
  (check-equal! "pair: written back" '(h . tl) p)
  (force-car! p)
  (force-cdr! p)
  (check-equal! "pair: each ran once" 2 (unbox b)))

(let ([p (cons (evaluated-thunk 1) (evaluated-thunk '()))])
  (force-car! p)
  (force-cdr! p)
  (check-equal! "pair: evaluated, written back" '(1) p))

(let* ([v (list 'a)] [p (cons v v)])
  (check! "car: non-thunk" (eq? v (force-car! p)))
  (check! "cdr: non-thunk" (eq? v (force-cdr! p)))
  (check! "pair: untouched" (and (eq? v (car p)) (eq? v (cdr p)))))

(let* ([saved (update-list-head)]
       [t (make-thunk1 (lambda (t fv1) (error 'test "boom")) 0)]
       [p (cons t t)])
  (check! "car: raise caught" (error-with? (lambda () (force-car! p)) "boom"))
  (set-update-list-head! saved)
  (check! "car: raise stores nothing" (eq? t (car p))))

;;; value->number

(check-equal! "value->number: a fixnum" 3 (value->number 3))
(check-equal! "value->number: a flonum" 1.5 (value->number 1.5))
(check-equal! "value->number: a bignum" (expt 2 64) (value->number (expt 2 64)))
(check! "value->number: not a number"
        (error-with? (lambda () (value->number '(1))) "not a number"))
