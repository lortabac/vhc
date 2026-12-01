;;; Size rows of a module dump, and the %rtd variants (spike S6,
;;; S06.T03). Runs with no runtime root:
;;;   prep.ss sizes BASE FORMS.ss
;;;     Rows, runs 1, unit count:
;;;       BASE.forms         defines in the let-syntax body
;;;       BASE.pairs         pairs in the read forms
;;;       BASE.rtd-uses      (%rtd UID NAME N) uses
;;;       BASE.rtd-distinct  distinct UIDs of the uses
;;;   prep.ss variant memo|hoist IN.ss OUT.ss
;;;     Writes the forms of IN.ss with another %rtd (README.md, "%rtd"):
;;;       memo   the %rtd transformer keeps the rtd of each UID in a
;;;              hashtable: one make-con-rtd per UID, not per use
;;;       hoist  one let-syntax binding per UID, an identifier macro
;;;              that gives the rtd of one make-con-rtd; each use is
;;;              that identifier
;;;     Both still quote the rtd in the code, so the .so should be the
;;;     same bytes as base's.
;;;   prep.ss slice IN.ss OUT.ss FROM TO
;;;     Writes the module of IN.ss with only the defines FROM (0-based)
;;;     up to TO (excluded; "all": to the end) of the let-syntax body.
;;;     The scale group compiles such pieces (README.md, "Scale").
;;; A dump is 2 forms: (import (vhc runtime)), then
;;; (let-syntax ([%rtd T]) DEFINE...) (Note [Module forms] in
;;; vhc/backend/codegen.sls).
;;; Exit 0 ok, 2 bad arguments, a dump of another shape, or any error.
(load (string-append (or (getenv "M2_BENCH") ".") "/harness.ss"))
(import (m2-bench harness))

(define (usage)
  (fail 2 (string-append "usage: prep.ss sizes BASE FORMS.ss\n"
                         "       prep.ss variant memo|hoist IN.ss OUT.ss\n"
                         "       prep.ss slice IN.ss OUT.ss FROM TO|all")))

(define (read-forms path)
  (unless (file-exists? path)
    (fail 2 (string-append "prep.ss: no such file: " path)))
  (call-with-input-file path
    (lambda (p)
      (let loop ([acc '()])
        (let ([x (read p)])
          (if (eof-object? x)
              (reverse acc)
              (loop (cons x acc))))))))

;; The let-syntax form of a dump, checked. Exit 2 if the dump has
;; another shape.
(define (module-form forms)
  (let ([bad (lambda () (fail 2 "prep.ss: not a dump: want import, then let-syntax"))])
    (unless (and (= (length forms) 2) (pair? (cadr forms))
                 (eq? (car (cadr forms)) 'let-syntax))
      (bad))
    (let ([bindings (cadr (cadr forms))])
      (unless (and (= (length bindings) 1) (eq? (car (car bindings)) '%rtd))
        (bad)))
    (cadr forms)))

;; Is x a use (%rtd UID NAME N)?
(define (rtd-use? x)
  (and (pair? x) (eq? (car x) '%rtd) (list? x) (= (length x) 4)
       (string? (cadr x))))

;; The pairs in x. The read data has no sharing.
(define (count-pairs x)
  (cond
    [(pair? x) (+ 1 (count-pairs (car x)) (count-pairs (cdr x)))]
    [(vector? x)
     (let loop ([i 0] [n 0])
       (if (= i (vector-length x))
           n
           (loop (+ i 1) (+ n (count-pairs (vector-ref x i))))))]
    [else 0]))

;; Calls f on each %rtd use in x.
(define (for-each-use f x)
  (cond
    [(rtd-use? x) (f x)]
    [(pair? x) (for-each-use f (car x)) (for-each-use f (cdr x))]
    [(vector? x) (vector-for-each (lambda (y) (for-each-use f y)) x)]
    [else (void)]))

(define chez (chez-version))

(define (count-row tag n note)
  (print-row tag chez (number->string n) (number->string n) (number->string n)
             "count" 1 note))

(define (sizes base path)
  (let* ([forms (read-forms path)]
         [m (module-form forms)]
         [uids (make-hashtable string-hash string=?)]
         [uses 0])
    (for-each-use (lambda (u)
                    (set! uses (+ uses 1))
                    (hashtable-set! uids (cadr u) #t))
                  m)
    (count-row (string-append base ".forms") (length (cddr m))
               "defines in the let-syntax body")
    (count-row (string-append base ".pairs") (count-pairs forms)
               "pairs in the read forms")
    (count-row (string-append base ".rtd-uses") uses "(%rtd UID NAME N) uses")
    (count-row (string-append base ".rtd-distinct") (hashtable-size uids)
               "distinct UIDs of the uses")))

;; The memo transformer: as codegen's rtd-macro, plus a cache by UID.
(define memo-transformer
  `(let ([cache (make-hashtable string-hash string=?)])
     (lambda (x)
       (syntax-case x ()
         [(k uid name n)
          (let ([u (syntax->datum (syntax uid))])
            (datum->syntax
             (syntax k)
             (list 'quote
                   (or (hashtable-ref cache u #f)
                       (let ([r (make-con-rtd u (syntax->datum (syntax name))
                                              (syntax->datum (syntax n)))])
                         (hashtable-set! cache u r)
                         r)))))]))))

;; The let-syntax binding of a hoisted use: id gives the quoted rtd.
(define (hoist-binding id use)
  `[,id (let ([r (make-con-rtd ,(cadr use) ',(caddr use) ,(cadddr use))])
          (lambda (x)
            (syntax-case x ()
              [k (identifier? (syntax k))
                 (datum->syntax (syntax k) (list 'quote r))])))])

;; x with each %rtd use replaced by (lookup use).
(define (replace-uses lookup x)
  (cond
    [(rtd-use? x) (lookup x)]
    [(pair? x) (cons (replace-uses lookup (car x)) (replace-uses lookup (cdr x)))]
    [(vector? x) (vector-map (lambda (y) (replace-uses lookup y)) x)]
    [else x]))

(define (hoist m)
  (let ([ids (make-hashtable string-hash string=?)]
        [bindings '()])
    (for-each-use
     (lambda (u)
       (unless (hashtable-contains? ids (cadr u))
         (let ([id (string->symbol
                    (string-append "%rtd:" (number->string (hashtable-size ids))))])
           (hashtable-set! ids (cadr u) id)
           (set! bindings (cons (hoist-binding id u) bindings)))))
     m)
    `(let-syntax (,(car (cadr m)) ,@(reverse bindings))
       ,@(replace-uses (lambda (u) (hashtable-ref ids (cadr u) #f)) (cddr m)))))

(define (variant kind in out)
  (let* ([forms (read-forms in)]
         [m (module-form forms)]
         [m2 (cond
               [(string=? kind "memo")
                `(let-syntax ([%rtd ,memo-transformer]) ,@(cddr m))]
               [(string=? kind "hoist") (hoist m)]
               [else (usage)])])
    (call-with-output-file out
      (lambda (p)
        (pretty-print (car forms) p)
        (pretty-print m2 p))
      'replace)))

;; The defines from (0-based) up to to (excluded, or the end if to is
;; "all") of IN's module, written to OUT. Exit 2 if out of range.
(define (slice in out from to)
  (let* ([forms (read-forms in)]
         [m (module-form forms)]
         [body (cddr m)]
         [n (length body)]
         [i (opaque-int "FROM" from)]
         [j (if (string=? to "all") n (opaque-int "TO" to))])
    (unless (<= 0 i j n)
      (fail 2 (format #f "prep.ss: bad slice ~a ~a of ~a defines" from to n)))
    (call-with-output-file out
      (lambda (p)
        (pretty-print (car forms) p)
        (pretty-print `(let-syntax ,(cadr m) ,@(list-head (list-tail body i) (- j i))) p))
      'replace)))

(define (main args)
  (cond
    [(and (= (length args) 3) (string=? (car args) "sizes"))
     (sizes (cadr args) (caddr args))]
    [(and (= (length args) 4) (string=? (car args) "variant"))
     (variant (cadr args) (caddr args) (cadddr args))]
    [(and (= (length args) 5) (string=? (car args) "slice"))
     (slice (list-ref args 1) (list-ref args 2) (list-ref args 3) (list-ref args 4))]
    [else (usage)])
  (exit 0))

(guard (c [else
           (display "prep.ss: " (current-error-port))
           (display-condition c (current-error-port))
           (newline (current-error-port))
           (exit 2)])
  (main (cdr (command-line))))
