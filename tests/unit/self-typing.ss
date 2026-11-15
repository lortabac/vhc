;;; Types the checker's own code and the sample: bin/vhc-check checker
;;; tests/sample, with types. It must not crash. The number of type
;;; diags is only printed, never checked: many are holes for now.
(import (chezscheme) (tests harness) (tests unit-util))

;; The text after the first occurrence of sub in str, or #f.
(define (after str sub)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) (substring str (+ i m) n)]
        [else (loop (+ i 1))]))))

;; A label for a diag message, to count by kind.
(define (message-kind msg)
  (cond
    ;; Keep "of the or" first: its texts also hold "but bool was expected"
    ;; and "is not allowed".
    [(after msg "of the or") "bad or arg"]
    [(after msg "but bool was expected") "type mismatch: bool expected"]
    [(after msg "but a test was expected") "not a test"]
    [(after msg "is not allowed") "bad opt"]
    [(after msg "but unquote") "bad unquote"]
    [(after msg "and this use does not say") "value-of not decided"]
    [(after msg "cannot be used as a value") "special as a value"]
    [(after msg "no signature of ") "no signature"]
    [(after msg "this expression has type") "type mismatch"]
    [(after msg "wrong number of arguments") "wrong number of arguments"]
    [(after msg "no type for ") => (lambda (name) (string-append "no type for " name))]
    [(after msg "infinite type") "infinite type"]
    [(after msg "is not solved by the end of the library") "not solved"]
    [(after msg "more type errors not shown") "cap"]
    [else msg]))

;; Adds 1 to the count of key in the alist counts, and returns counts.
(define (bump! counts key)
  (cond
    [(assoc key counts)
     => (lambda (p) (set-cdr! p (+ (cdr p) 1)) counts)]
    [else (cons (cons key 1) counts)]))

(define command
  (string-append (scheme-bin) " --script bin/vhc-check checker tests/sample"))

(let-values ([(status out err) (run-capture command)])
  (let* ([lines (split-lines err)]
         [errors (filter (lambda (l) (after l ": error: ")) lines)]
         [warnings (filter (lambda (l) (after l ": warning: ")) lines)]
         [kinds (fold-left (lambda (counts l)
                             (bump! counts (message-kind (or (after l ": error: ")
                                                            (after l ": warning: ")))))
                           '()
                           (append errors warnings))])
    (check! "self-typing: status 0 or 1" (and (memv status '(0 1)) #t))
    (check-equal! "self-typing: no stdout" "" out)
    (check! "self-typing: no internal error" (not (contains? err "vhc-check: ")))
    (printf "self-typing: ~a errors, ~a warnings\n" (length errors) (length warnings))
    (for-each (lambda (p) (printf "  ~a: ~a\n" (cdr p) (car p)))
              (list-sort (lambda (a b) (> (cdr a) (cdr b))) kinds))))
