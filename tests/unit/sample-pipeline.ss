;;; Tests for the whole sample compiler, through (tests sample driver):
;;; the golden inputs, werror, internal errors, odd texts.
(import (chezscheme) (tests harness) (tests unit-util)
        (vhc match)
        (prefix (ychr ground-types sample_core) core:)
        (tests sample driver))

;;; Helpers

(define inputs-dir "tests/sample/inputs")

(define (ends-with? str suffix)
  (let ([n (string-length str)] [m (string-length suffix)])
    (and (>= n m) (string=? (substring str (- n m) n) suffix))))

(define (input path) (string-append inputs-dir "/" path))

;; Sorted inputs/*.mini, with the directory.
(define inputs
  (map input (list-sort string<? (filter (lambda (f) (ends-with? f ".mini"))
                                         (directory-list inputs-dir)))))

(define (expected-path mini)
  (string-append (substring mini 0 (- (string-length mini) 5)) ".expected"))

(define (evaluate code) (eval code (environment '(chezscheme))))

(define (compile-path path) (compile-string (slurp path)))

;; The code of r, or #f.
(define (code-of r)
  (match (result-code r)
    [(core:empty) #f]
    [(core:full code) code]))

;; What run.ss --run prints for path, built here from the parts.
(define (output-of path)
  (let ([r (compile-path path)])
    (string-append
     "file: " path "\n"
     (call-with-string-output-port (lambda (p) (print-result r p)))
     (let ([code (code-of r)])
       (if code (format "value: ~s\n" (evaluate code)) "")))))

(define (value-of path) (evaluate (code-of (compile-path path))))

(define (severities r)
  (map (lambda (d) (if (core:error? (core:diag-severity d)) 'error 'warning))
       (result-diags r)))

(define (forms r) (map core:diag-form (result-diags r)))

(define (messages r) (map core:diag-message (result-diags r)))

;;; The inputs

(check! "at least 4 inputs" (>= (length inputs) 4))
(check! "each input has an .expected"
        (for-all (lambda (f) (file-exists? (expected-path f))) inputs))
(for-each (lambda (f)
            (check-equal! (string-append "golden " f)
                          (slurp (expected-path f))
                          (output-of f)))
          inputs)

;;; Values

(check-equal! "fact value" 3628800 (value-of (input "fact.mini")))
(check-equal! "closures value" 21 (value-of (input "closures.mini")))
(check-equal! "text value" "negative" (value-of (input "text.mini")))
(check-equal! "defs value" (void) (value-of (input "defs.mini")))

;;; Errors

(let ([r (compile-path (input "errors.mini"))])
  (check-equal! "errors.mini has no code" #f (code-of r))
  (check-equal! "errors.mini: forms" '(2 2 3 4 5 6 6) (forms r))
  (check-equal! "errors.mini: one warning"
                '(error warning error error error error error) (severities r)))

(let ([r (compile-path (input "reader.mini"))])
  (check-equal! "reader.mini has no code" #f (code-of r))
  ;; gone's define is dropped: the renamer would say it is unbound.
  (check! "reader.mini: no renamer diagnostics"
          (not (exists (lambda (m)
                         (or (contains? m "unbound") (contains? m "never used")))
                       (messages r)))))

;;; Werror

(let ([plain (compile-path (input "closures.mini"))]
      [strict (parameterize ([current-werror? #t])
                (compile-path (input "closures.mini")))])
  (check-equal! "no werror: a warning" '(warning) (severities plain))
  (check! "no werror: code" (pair? (code-of plain)))
  (check-equal! "werror: an error" '(error) (severities strict))
  (check-equal! "werror: same form" (forms plain) (forms strict))
  (check-equal! "werror: same message" (messages plain) (messages strict))
  (check-equal! "werror: no code" #f (code-of strict)))

(let ([r (parameterize ([current-werror? #t]) (compile-path (input "fact.mini")))])
  (check! "werror, no warnings: code" (pair? (code-of r))))

;;; Internal errors

(let ([r (run-phases (lambda () (error 'phase "boom" 42)))])
  (check-equal! "internal error: no code" #f (code-of r))
  (check-equal! "internal error: one error at form 0" '((error) (0))
                (list (severities r) (forms r)))
  (check-equal! "internal error: message"
                '("internal error: Exception in phase: boom with irritant 42")
                (messages r)))

;; condition-message would crash format on these two.
(check-equal! "internal error: ~a with no irritants"
              '("internal error: Exception in phase: bad ~a")
              (messages (run-phases (lambda () (error 'phase "bad ~a")))))

(check-equal! "internal error: a plain message condition"
              '("internal error: Exception: plain")
              (messages
               (run-phases (lambda () (raise (make-message-condition "plain"))))))

(check-equal! "internal error from Chez: readable"
              '("internal error: Exception in car: () is not a pair")
              (messages (run-phases (lambda () (car (list-tail '(1) 1))))))

(let ([r (run-phases (lambda () (assert (= 1 2))))])
  (check! "failed assert: internal error"
          (contains? (car (messages r)) "internal error")))

(check-error! "not a condition: raised again"
              (lambda () (run-phases (lambda () (raise 'x)))))

;;; Odd texts

(let ([r (compile-string "(define x")])
  (check-equal! "bad text: no code" #f (code-of r))
  (check-equal! "bad text: form 0" '(0) (forms r))
  (check! "bad text: message" (contains? (car (messages r)) "can't read the text")))

(let ([r (compile-string "#0=(f . #0#)")])
  (check-equal! "cyclic text: one error at form 0" '((error) (0))
                (list (severities r) (forms r)))
  (check! "cyclic text: can't read"
          (contains? (car (messages r)) "can't read the text")))

(let ([r (compile-string "")])
  (check-equal! "empty text: code" '(let () (void)) (code-of r))
  (check-equal! "empty text: no diags" '() (result-diags r)))

(let ([r (compile-string "#f")])
  (check-equal! "#f: code" '(let () #f) (code-of r))
  (check-equal! "#f: value" #f (evaluate (code-of r))))

;;; current-max-diags

(let* ([r (compile-path (input "errors.mini"))]
       [out (parameterize ([current-max-diags 1])
              (call-with-string-output-port (lambda (p) (print-result r p))))])
  (check-equal! "max-diags 1"
                "error in form 2: duplicate parameter: x\nerrors: 6, warnings: 1\n"
                out))
