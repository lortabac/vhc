;;; Primitive tables against a Chez version (spec §14 item 6).
;;; Run from the repo root:
;;;   scheme --script spikes/chez-pin/prims-diff.ss [list|check]
;;; With no argument it runs both modes.
;;; list: one sorted line per export: LIB NAME KIND MASK (tab separated).
;;; check: the tables of checker/prims/chez.scm against the exports;
;;;   exit 1 on a problem. It reads the table by hand (§2.3 grammar), so it
;;;   can drift from (checker sigs); tests/unit/prims.ss is the real test.
;;; Imports only (chezscheme): it needs no build/.
(import (chezscheme))

(define table-file "checker/prims/chez.scm")

;;; Libraries

;; The libraries we look at: (chezscheme ...), (scheme ...) (also the
;; csv7 ones) and the (rnrs …) ones.
(define (wanted? lib)
  (and (pair? lib)
       (or (eq? (car lib) 'chezscheme)
           (eq? (car lib) 'scheme)
           (eq? (car lib) 'rnrs))))

(define (wanted-libs)
  (filter wanted? (library-list)))

;; Names to strings, sorted.
(define (sorted-names syms)
  (list-sort string<? (map symbol->string syms)))

;;; list

;; "KIND\tMASK": KIND is proc, syntax or value. A keyword is not a
;; variable, so top-level-value raises on it: that is how we tell syntax.
(define (kind-and-mask name env)
  (guard (e [else "syntax\t-"])
    (let ([v (top-level-value name env)])
      (if (procedure? v)
          (string-append "proc\t" (number->string (procedure-arity-mask v)))
          "value\t-"))))

(define (lib-lines lib)
  (let ([env (environment lib)])
    (map (lambda (s)
           (string-append (format "~s" lib) "\t" s "\t"
                          (kind-and-mask (string->symbol s) env)))
         (sorted-names (library-exports lib)))))

(define (run-list)
  (let* ([libs (wanted-libs)]
         [env-syms (environment-symbols (scheme-environment))]
         [same (equal? (sorted-names env-syms)
                       (sorted-names (library-exports '(scheme))))])
    (printf "# ~a\n" (scheme-version))
    (printf "# scheme-environment: ~a names, equals (scheme) exports: ~a\n"
            (length env-syms) same)
    (for-each (lambda (l) (printf "~a\n" l))
              (list-sort string<? (apply append (map lib-lines libs))))))

;;; check

;; A counter, because the checks print as they go and we need the total
;; at the end.
(define problems 0)

(define (problem! fmt . args)
  (set! problems (+ problems 1))
  (apply printf fmt args))

(define (read-table)
  (call-with-input-file table-file read))

;; The items under (signatures LIB ITEM ...).
(define (table-items)
  (filter name-item? (cddr (read-table))))

;; Items are (special NAME ...), (opaque TYPE), (NAME : T) or
;; (NAME CLAUSE ...), a clause being (P ...) -> R.
(define (item-name item) (car item))

;; (opaque NAME ...) declares types: no signature in it.
(define (name-item? item)
  (not (eq? (item-name item) 'opaque)))

;; The argument lists of the clauses of an item, in order.
(define (clause-params rest)
  (cond
    [(null? rest) '()]
    [(and (list? (car rest)) (pair? (cdr rest)) (eq? (cadr rest) '->))
     ;; keep the params, skip "->" and the one result
     (cons (car rest) (clause-params (skip-results (cddr rest))))]
    [else '()]))

;; After "->" there is one result type; then the next clause or the end.
(define (skip-results rest)
  (if (null? rest) '() (cdr rest)))

;; Counts a clause needs: (n) or, with a trailing *, (n n+1 n+2).
(define (clause-counts params)
  (let ([len (length params)])
    (if (and (> len 0) (eq? (list-ref params (- len 1)) '*))
        (list (- len 2) (- len 1) len)
        (list len))))

(define (check-item item env exports)
  (let ([name (item-name item)])
    (cond
      [(eq? name 'special)
       (for-each (lambda (n) (check-exported n exports)) (cdr item))]
      [(memq name exports)
       (check-counts name (cdr item) env)]
      [else (check-exported name exports)])))

(define (check-exported name exports)
  (unless (memq name exports)
    (problem! "not exported: ~a\n" name)))

;; The value of name as a list of one element, or '() for a keyword.
(define (value-of name env)
  (guard (e [else '()])
    (list (top-level-value name env))))

(define (takes? v n)
  (and (procedure? v) (bitwise-bit-set? (procedure-arity-mask v) n)))

(define (check-counts name rest env)
  (let ([vals (value-of name env)])
    (cond
      [(null? vals) (problem! "syntax, not a procedure: ~a\n" name)]
      [(and (pair? rest) (eq? (car rest) ':))
       (unless (and (pair? (cdr rest)) (pair? (cadr rest))
                    (eq? (car (cadr rest)) 'parameter)
                    (takes? (car vals) 0) (takes? (car vals) 1))
         (problem! "bad parameter: ~a/?\n" name))]
      [else
       (for-each
        (lambda (params)
          (for-each
           (lambda (n)
             (unless (takes? (car vals) n)
               (problem! "count Chez refuses: ~a/~a\n" name n)))
           (clause-counts params)))
        (clause-params rest))])))

(define (table-names items)
  (apply append
         (map (lambda (item)
                (if (eq? (item-name item) 'special)
                    (cdr item)
                    (list (item-name item))))
              items)))

;; "r6rs:X" gives X, else #f.
(define (r6rs-twin sym)
  (let ([s (symbol->string sym)])
    (if (and (> (string-length s) 5) (string=? (substring s 0 5) "r6rs:"))
        (string->symbol (substring s 5 (string-length s)))
        #f)))

(define (run-check)
  (let* ([items (table-items)]
         [names (table-names items)]
         [exports (library-exports '(chezscheme))]
         [env (environment '(chezscheme))]
         [twins (filter r6rs-twin exports)])
    (printf "# ~a\n" (scheme-version))
    (for-each (lambda (item) (check-item item env exports)) items)
    (for-each
     (lambda (n)
       (let ([x (r6rs-twin n)])
         (when (and (memq x names) (not (memq n names)))
           (problem! "r6rs twin missing from the table: ~a\n" n))))
     twins)
    (printf "table names: ~a\n" (length names))
    (printf "r6rs: exports: ~a\n" (length twins))
    (printf "problems: ~a\n" problems)
    (when (> problems 0) (exit 1))))

;;; Main

(define (main args)
  (let ([mode (if (null? args) "both" (car args))])
    (cond
      [(string=? mode "list") (run-list)]
      [(string=? mode "check") (run-check)]
      [(string=? mode "both") (run-list) (run-check)]
      [else (display "usage: prims-diff.ss [list|check]\n" (current-error-port))
            (exit 2)])))

(main (command-line-arguments))
