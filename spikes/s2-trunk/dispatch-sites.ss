;;; The static case sites of one program for profile.sh (S07.T04b).
;;; Usage:
;;;   scheme --script dispatch-sites.ss PROG DUMP
;;;   PROG  the program's name, the rows' second column
;;;   DUMP  vhc-backend compile --dump-scheme of its modules
;;; stdout: the rows (README.md, "Profile rows"), tab separated:
;;;   K PROG k sites tests   record dispatch sites on types with k
;;;                          constructors ("?": a type of another
;;;                          package, not in DUMP); tests: the eq?
;;;                          tests of their chains, summed
;;;   KT PROG type k sites tests   the same per type, for k >= 12
;;;   KF PROG sites arms     case on a fixnum (nullary tags, or a
;;;                          literal: the code can't tell them apart)
;;;   KS PROG sites tests    record dispatch, all types
;;; Exit 0, or 2 on a bad argument or file.
;;;
;;; The shapes are codegen's (Note [Data] in (vhc backend codegen)).
;;; A record site:
;;;   (let ([%r (record-rtd s)]) (cond [(eq? %r RTD) ...] ... [else ...]))
;;; An RTD:
;;;   (%rtd UID NAME N)
;;; A type's constructors, from its tag table:
;;;   (register-tag-table! 'T (list (cons RTD-or-tag tag) ...))
;;; A type with no record constructor has no table and no record site.
;;; Static counts only: we don't know how often a site runs (generated
;;; code has no counters).
;;; Spike code: car/cadr on s-expressions.
(import (chezscheme))

(define (die msg)
  (display (string-append "dispatch-sites.ss: " msg "\n") (current-error-port))
  (exit 2))

;; Every datum of the file at path.
(define (read-all path)
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([x (read p)])
          (if (eof-object? x)
              (reverse acc)
              (loop (cons x acc))))))))

;; The uid of the form (%rtd UID NAME N), or #f.
(define (rtd-uid x)
  (and (pair? x) (eq? (car x) '%rtd) (pair? (cdr x)) (string? (cadr x))
       (cadr x)))

(define (proper-list? x)
  (or (null? x) (and (pair? x) (proper-list? (cdr x)))))

;; Fills types (uid -> (type . k)) from every tag table in x.
(define (find-tables! x types)
  (cond
    [(not (pair? x)) (void)]
    [(and (eq? (car x) 'register-tag-table!)
          (proper-list? x)
          (= (length x) 3)
          (pair? (caddr x))
          (eq? (car (caddr x)) 'list))
     (let* ([name (cadr x)]
            [type (if (and (pair? name) (eq? (car name) 'quote))
                      (symbol->string (cadr name))
                      "?")]
            [entries (cdr (caddr x))]
            [k (length entries)])
       (for-each (lambda (e)
                   (let ([uid (and (pair? e) (pair? (cdr e)) (rtd-uid (cadr e)))])
                     (when uid (hashtable-set! types uid (cons type k)))))
                 entries))]
    [else
     (find-tables! (car x) types)
     (find-tables! (cdr x) types)]))

;; The uids of a record site's tests if x is one, else #f.
(define (record-site x)
  (and (pair? x) (eq? (car x) 'let) (proper-list? x) (= (length x) 3)
       (let ([bs (cadr x)] [body (caddr x)])
         (and (proper-list? bs) (= (length bs) 1)
              (pair? (car bs)) (eq? (caar bs) '%r)
              (pair? (cdar bs)) (pair? (cadar bs)) (eq? (car (cadar bs)) 'record-rtd)
              (pair? body) (eq? (car body) 'cond) (proper-list? body)
              (fold-right
               (lambda (c acc)
                 (let ([test (and (pair? c) (car c))])
                   (if (and (pair? test) (eq? (car test) 'eq?) (proper-list? test)
                            (= (length test) 3) (eq? (cadr test) '%r)
                            (rtd-uid (caddr test)))
                       (cons (rtd-uid (caddr test)) acc)
                       acc)))
               '()
               (cdr body))))))

;; The number of non-else arms if x is a case on fixnum keys, else #f.
(define (fixnum-case x)
  (and (pair? x) (eq? (car x) 'case) (proper-list? x) (>= (length x) 3)
       (let ([arms (filter (lambda (c) (not (and (pair? c) (eq? (car c) 'else))))
                           (cddr x))])
         (and (for-all (lambda (c) (and (pair? c) (proper-list? (car c))
                                        (for-all fixnum? (car c))))
                       arms)
              (length arms)))))

;; Walks x: adds each record site to sites as (uids ...), each fixnum
;; case's arm count to cases. Returns the two lists.
(define (find-sites x sites cases)
  (cond
    [(not (pair? x)) (values sites cases)]
    [else
     (let* ([uids (record-site x)]
            [arms (fixnum-case x)]
            [sites (if (and uids (pair? uids)) (cons uids sites) sites)]
            [cases (if arms (cons arms cases) cases)])
       (let-values ([(sites cases) (find-sites (car x) sites cases)])
         (find-sites (cdr x) sites cases)))]))

(define (row . fields)
  (let loop ([fs fields] [first? #t])
    (unless (null? fs)
      (unless first? (display "\t"))
      (display (car fs))
      (loop (cdr fs) #f)))
  (newline))

;; Returns the (key . (sites . tests)) alist with one more site of n
;; tests for key.
(define (bump alist key n)
  (let ([e (assoc key alist)])
    (if e
        (cons (cons key (cons (+ (cadr e) 1) (+ (cddr e) n)))
              (remp (lambda (x) (equal? (car x) key)) alist))
        (cons (cons key (cons 1 n)) alist))))

(define (main args)
  (unless (= (length args) 2) (die "usage: dispatch-sites.ss PROG DUMP"))
  (let* ([prog (car args)]
         [forms (read-all (cadr args))]
         [types (make-hashtable string-hash string=?)])
    (for-each (lambda (f) (find-tables! f types)) forms)
    (let-values ([(sites cases) (find-sites forms '() '())])
      (let* ([info (lambda (uids) (hashtable-ref types (car uids) #f))]
             [by-k (fold-left (lambda (acc uids)
                                (let ([t (info uids)])
                                  (bump acc (if t (cdr t) "?") (length uids))))
                              '() sites)]
             [by-type (fold-left (lambda (acc uids)
                                   (let ([t (info uids)])
                                     (if (and t (>= (cdr t) 12))
                                         (bump acc t (length uids))
                                         acc)))
                                 '() sites)]
             [k<? (lambda (a b)
                    (cond
                      [(and (number? a) (number? b)) (< a b)]
                      [else (number? a)]))])
        (for-each (lambda (e) (row "K" prog (car e) (cadr e) (cddr e)))
                  (sort (lambda (a b) (k<? (car a) (car b))) by-k))
        (for-each (lambda (e) (row "KT" prog (caar e) (cdar e) (cadr e) (cddr e)))
                  (sort (lambda (a b)
                          (or (> (cdar a) (cdar b))
                              (and (= (cdar a) (cdar b)) (string<? (caar a) (caar b)))))
                        by-type))
        (row "KF" prog (length cases) (apply + cases))
        (row "KS" prog (length sites) (apply + (map length sites)))))))

(main (command-line-arguments))
