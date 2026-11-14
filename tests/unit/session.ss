;;; (checker session): check-library gives ground diags and an iface,
;;; each call has its own session, and vhc_log works with and without
;;; a log port.
(import (chezscheme) (tests harness) (vhc std)
        (only (ychr runtime) ground?)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types ty) ty:)
        (prefix (ychr ground-types check_diag) diag:)
        (only (tests front-end) ast-of)
        (checker sigs)
        (checker scc)
        (checker session)
        (checker hosts))

(define tables (load-sig-tables "checker/prims"))

(define facts
  (let ([t (sigs-for-library tables '(chezscheme))])
    (append (sig-table-facts t) (sig-table-special-facts t))))

;; The sx library of a library (t) with this body.
(define (lib-of body)
  (let-values ([(lib diags)
                (ast-of (string-append "(library (t) (export f) (import (chezscheme))\n"
                                       body ")"))])
    (unless (and lib (null? diags)) (error 'lib-of "front-end diags" body))
    lib))

;; The diags and the iface of body.
(define (check body)
  (let ([lib (lib-of body)])
    (check-library lib (library-groups lib) facts)))

;; The (name text) of each iface_sig of iface.
(define (sig-texts iface)
  (map (lambda (s) (list (ty:iface_sig-name s) (ty:iface_sig-text s)))
       (ty:iface-sigs iface)))

(let-values ([(diags iface) (check "(define (f x) (+ x 1)) (define (g) 1)")])
  (check-equal! "good library: no diags" '() diags)
  (check! "iface is an iface" (ty:iface? iface))
  (check! "iface is ground" (ground? iface))
  (check-equal! "iface lib" '(t) (ty:iface-lib iface))
  (check-equal! "iface: the exported name only"
                '((f "number → number")) (sig-texts iface))
  (check-equal! "iface: the sigs"
                1 (length (ty:iface_sig-sigs (car (ty:iface-sigs iface)))))
  (check-equal! "iface: no records yet" '() (ty:iface-records iface)))

;; f shares t's element type, which is never solved: the iface closes
;; it in both, so it is still ground.
(let-values ([(diags iface) (check "(define t (list)) (define (f k) (cons k t))")])
  (check-equal! "unsolved: one diag" 1 (length diags))
  (check! "unsolved: iface is ground" (ground? iface))
  (check-equal! "unsolved: the scheme" '((f "α → list(α)")) (sig-texts iface)))

(let-values ([(diags iface) (check "(define (f) (string-length 1))")])
  (check-equal! "one diag" 1 (length diags))
  (let* ([d (car diags)]
         [loc (diag:diag-loc d)])
    (check! "diag is a diag" (diag:diag? d))
    (check! "diag is ground" (ground? d))
    (check! "severity is error" (diag:error? (diag:diag-severity d)))
    (check! "code is type_mismatch" (diag:type_mismatch? (diag:diag-code d)))
    (check-equal! "loc file" "t.sls" (sx:loc-file loc))
    (check-equal! "loc line" 2 (sx:loc-line loc))
    (check-equal! "loc col" 28 (sx:loc-col loc))
    (check-equal! "message" "this expression has type number, but string was expected"
                  (diag:diag-message d))
    (check-equal! "details" '() (diag:diag-details d))))

;; The same name at two types in two libraries: no clash, so each
;; call has its own session.
(let*-values ([(diags-1 iface-1) (check "(define (f x) (string-length x))")]
              [(diags-2 iface-2) (check "(define (f x) (+ x 1)) (define y (f 1))")])
  (check-equal! "two calls are independent" '(() ()) (list diags-1 diags-2)))

(check-error! "not a library raises"
              (lambda ()
                (let ([x (sx:make-e_var 'x (sx:make-ref_global sx:o_std 'x))])
                  (check-library x '() facts))))

;; vhc_log is the debug host call: CHR code may call it while
;; debugging.
(let ([out (call-with-string-output-port
            (lambda (p)
              (parameterize ([current-log-port p])
                (vhc_log "n" 2))))])
  (check-equal! "vhc_log writes to the log port" "n: 2\n" out))
(check! "no log port: vhc_log returns its value"
        (and (not (current-log-port)) (= 5 (vhc_log "x" 5))))
