;;; Tests for (vhc runtime exception). An rt- test: make test runs it
;;; against both variants (it uses nothing from prims).
(import (chezscheme) (tests harness) (only (tests unit-util) contains?)
        (vhc runtime exception))

;;; Exports

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

(define exports (environment-symbols (environment '(vhc runtime exception))))

;; The list is a contract: checker/prims/vhc-runtime-exception.scm has
;; a type for each name.
(check-equal! "exports"
              (sort-symbols
               '(make-haskell-exception haskell-exception? haskell-exception-payload
                 raise-haskell-exception raise-div-zero raise-overflow raise-underflow))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

(check-equal! "no export is a keyword" '()
              (filter (lambda (x)
                        (guard (e [else #t])
                          (eval x (environment '(vhc runtime exception)))
                          #f))
                      exports))

;;; raise-haskell-exception

;; The condition that thunk raises, or #f if it returns.
(define (raised thunk)
  (call/cc
   (lambda (k)
     (with-exception-handler
      (lambda (c) (k c))
      (lambda () (thunk) #f)))))

(define nonterm (raised (lambda () (raise-haskell-exception 'NonTermination "<<loop>>"))))

(check! "raise: condition?" (condition? nonterm))
(check! "raise: haskell-exception?" (haskell-exception? nonterm))
(check! "raise: serious-condition?" (serious-condition? nonterm))
(check! "raise: message-condition?" (message-condition? nonterm))
(check! "raise: not an error?" (not (error? nonterm)))
(check-equal! "raise: message" "<<loop>>" (condition-message nonterm))
(check-equal! "raise: payload" 'NonTermination (haskell-exception-payload nonterm))

(check! "display-condition shows the message"
        (contains? (call-with-string-output-port
                    (lambda (p) (display-condition nonterm p)))
                   "<<loop>>"))

;; A string payload, as a panic gives.
(let ([c (raised (lambda () (raise-haskell-exception "boom" "panic: boom")))])
  (check-equal! "raise: a string payload" "boom" (haskell-exception-payload c))
  (check-equal! "raise: its message" "panic: boom" (condition-message c)))

;; guard catches it, as the runner will.
(check-equal! "guard: haskell-exception?" 'NonTermination
              (guard (c [(haskell-exception? c) (haskell-exception-payload c)])
                (raise-haskell-exception 'NonTermination "<<loop>>")))

;;; make-haskell-exception

(let ([c (make-haskell-exception 'divZero)])
  (check! "make: haskell-exception?" (haskell-exception? c))
  (check! "make: serious-condition?" (serious-condition? c))
  (check! "make: no message" (not (message-condition? c)))
  (check-equal! "make: payload" 'divZero (haskell-exception-payload c)))

;;; Other conditions

(let ([c (raised (lambda () (error 'f "not haskell")))])
  (check! "error: not haskell-exception?" (not (haskell-exception? c))))

(check! "a non-condition: not haskell-exception?" (not (haskell-exception? 'x)))

;;; raise-div-zero

(let ([c (raised raise-div-zero)])
  (check! "div-zero: haskell-exception?" (haskell-exception? c))
  (check-equal! "div-zero: payload" 'divZero (haskell-exception-payload c))
  (check-equal! "div-zero: message" "divide by zero" (condition-message c)))

;;; raise-overflow, raise-underflow

(let ([c (raised raise-overflow)])
  (check! "overflow: haskell-exception?" (haskell-exception? c))
  (check-equal! "overflow: payload" 'overflow (haskell-exception-payload c))
  (check-equal! "overflow: message" "arithmetic overflow" (condition-message c)))

(let ([c (raised raise-underflow)])
  (check! "underflow: haskell-exception?" (haskell-exception? c))
  (check-equal! "underflow: payload" 'underflow (haskell-exception-payload c))
  (check-equal! "underflow: message" "arithmetic underflow" (condition-message c)))
