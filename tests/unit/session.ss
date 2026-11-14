;;; (checker session) runs the hello checker: the define count comes
;;; back, the host call runs, and diags built in CHR read back in Scheme.
(import (chezscheme) (tests harness)
        (only (ychr runtime) ground?)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types check_diag) diag:)
        (checker session)
        (checker hosts))

(define (at node) (sx:make-at (sx:make-loc "t.sls" 1 1) node))

;; A ref to a name of the library (t).
(define (own name) (sx:make-ref_global (sx:make-o_library '(t)) name))

;; A top-level (define name x).
(define (def name)
  (at (sx:make-top_define
       (sx:make-bind (at name) (at (sx:make-e_var 'x (own 'x)))))))

;; A top-level expression.
(define (expr name) (at (sx:make-top_expr (sx:make-e_var name (own name)))))

(define (library-with body)
  (sx:make-library "t.sls" (at '(t)) '() '() body))

(define two-defs (library-with (list (def 'f) (expr 'g) (def 'h))))

;; The diags and the interface, as a list.
(define (check lib)
  (let-values ([(diags iface) (check-library lib)])
    (list diags iface)))

(check-equal! "two defines: no diags, iface 2" (list '() 2) (check two-defs))

(let ([out (call-with-string-output-port
            (lambda (p)
              (parameterize ([current-log-port p])
                (check-library two-defs))))])
  (check-equal! "the host call ran" "definitions: 2\n" out))

(check! "no log port: vhc_log returns its value"
        (and (not (current-log-port)) (= 5 (vhc_log "x" 5))))
(check-equal! "no log port: same result" (list '() 2) (check two-defs))

(let-values ([(diags iface) (check-library (library-with '()))])
  (check-equal! "empty body: iface 0" 0 iface)
  (check-equal! "empty body: one diag" 1 (length diags))
  (let* ([diag (car diags)]
         [loc (diag:diag-loc diag)])
    (check! "diag is a diag" (diag:diag? diag))
    (check! "diag is ground" (ground? diag))
    (check! "severity is warning" (diag:warning? (diag:diag-severity diag)))
    (check! "code is bad_library" (diag:bad_library? (diag:diag-code diag)))
    (check! "loc is a loc" (sx:loc? loc))
    (check-equal! "loc file" "t.sls" (sx:loc-file loc))
    (check-equal! "loc line" 0 (sx:loc-line loc))
    (check-equal! "loc col" 0 (sx:loc-col loc))
    (check-equal! "message" "no definitions" (diag:diag-message diag))
    (check-equal! "details" '() (diag:diag-details diag))))

(let*-values ([(diags-1 iface-1) (check-library two-defs)]
              [(diags-2 iface-2) (check-library (library-with '()))])
  (check-equal! "two calls are independent" '(0 2 1 0)
                (list (length diags-1) iface-1 (length diags-2) iface-2)))

(check-error! "not a library raises"
              (lambda () (check-library (sx:make-e_var 'x (own 'x)))))
