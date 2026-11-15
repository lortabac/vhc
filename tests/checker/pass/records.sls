;;; Private records, in the shape of tests/sample/rename.sls: an
;;; exported record whose fields hold a private one, mutable fields,
;;; names given in the form, names as values.
(library (tests checker pass records)
  (export new-session session? session-counter session-table bump!
          add-diag! add-bound! bound-names find-bound use!
          point make-pt pt? point-x)
  (import (chezscheme))

  ;; The table is fixed by add-bound!, the diags by add-diag!.
  (define-record-type session
    (fields (mutable counter) table (mutable diags))
    (sealed #t))

  ;; Private: only in the type of exported names.
  (define-record-type bound
    (fields name (mutable uses bound-uses bound-uses-set!))
    (sealed #t))

  (define-record-type (point make-pt pt?)
    (fields x y))

  (define (new-session)
    (make-session 0 (make-eq-hashtable) '()))

  (define (bump! s)
    (session-counter-set! s (+ (session-counter s) 1))
    (session-counter s))

  (define (add-diag! s msg)
    (session-diags-set! s (cons msg (session-diags s))))

  (define (add-bound! s name)
    (hashtable-set! (session-table s) name (make-bound name 0)))

  ;; Chez's map has several signatures (a hole for now): use our own.
  (define (map1 f xs)
    (if (null? xs) '() (cons (f (car xs)) (map1 f (cdr xs)))))

  ;; The accessor as a value.
  (define (bound-names s)
    (map1 bound-name (vector->list (hashtable-values (session-table s)))))

  (define (find-bound s name)
    (hashtable-ref (session-table s) name (make-bound name 0)))

  (define (use! b)
    (bound-uses-set! b (+ (bound-uses b) 1)))

  ;; The predicate at two types.
  (define (kinds s)
    (list (pt? s) (pt? 1) (session? s)))

  (define origin (make-pt 0 0))

  (define (start)
    (let ([s (new-session)])
      (add-diag! s "started")
      (add-bound! s 'x))))
