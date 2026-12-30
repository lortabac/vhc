;;; Spike S10 part 2: loads the runtime with the patches of
;;; patches.ss, in memory. Copied from spikes/s10-resume/load.ss, plus
;;; replace-in. Each patched library is read from vhc/runtime, edited as
;;; data and evaluated before anything imports it. The rest of the
;;; runtime then loads from source and binds to the copies (no .so:
;;; run.sh gives an object dir that stays empty).
;;;
;;; Loaded by cases.ss after patches.ss. Prints H rows on stdout.

;;; Editing a library form
;;; A library is (library NAME (export ...) (import ...) body ...).

;; x with each subform equal? to old replaced by new. Gives
;; (form . hits). As (tests rt-util)'s replace.
(define (replace x old new)
  (cond
    [(equal? x old) (cons new 1)]
    [(pair? x)
     (let ([a (replace (car x) old new)] [d (replace (cdr x) old new)])
       (cons (cons (car a) (car d)) (+ (cdr a) (cdr d))))]
    [else (cons x 0)]))

;; Does the body form x define name?
(define (defines? x name)
  (and (pair? x) (eq? (car x) 'define) (pair? (cdr x))
       (or (eq? (cadr x) name)
           (and (pair? (cadr x)) (eq? (caadr x) name)))))

;; lib with each top-level (define name ...) replaced by form. Gives
;; (lib . hits).
(define (redefine lib name form)
  (let ([hits 0])
    (let ([body (map (lambda (x)
                       (if (defines? x name)
                           (begin (set! hits (+ hits 1)) form)
                           x))
                     (cddddr lib))])
      (cons (append (list (car lib) (cadr lib) (caddr lib) (cadddr lib)) body)
            hits))))

;; lib with each subform old replaced by new, only inside the define
;; of name. Gives (lib . hits).
(define (replace-in lib name old new)
  (let ([hits 0])
    (let ([body (map (lambda (x)
                       (if (defines? x name)
                           (let ([r (replace x old new)])
                             (set! hits (+ hits (cdr r)))
                             (car r))
                           x))
                     (cddddr lib))])
      (cons (append (list (car lib) (cadr lib) (caddr lib) (cadddr lib)) body)
            hits))))

;; lib with syms added to its export clause.
(define (add-exports lib syms)
  (cons (cons* (car lib) (cadr lib) (append (caddr lib) syms) (cdddr lib)) 1))

;; Is x a definition?
(define (definition? x)
  (and (pair? x) (memq (car x) '(define define-record-type define-syntax)) #t))

;; lib with forms added to its body, before the expressions that end
;; it: in Chez a definition after an expression is not seen by the
;; definitions before it.
(define (append-body lib forms)
  (let* ([body (cddddr lib)]
         [n (let loop ([xs (reverse body)] [n 0])
              (if (and (pair? xs) (not (definition? (car xs))))
                  (loop (cdr xs) (+ n 1))
                  n))]
         [k (- (length body) n)])
    (cons (append (list-head lib 4) (list-head body k) forms (list-tail body k)) 1)))

;; The label of a patch, for its H row.
(define (patch-label p)
  (case (car p)
    [(redefine replace) (cadr p)]
    [(replace-in) (string->symbol (format "~a/~a" (cadr p) (caddr p)))]
    [(exports) 'exports]
    [(append) 'append]
    [else (car p)]))

;; lib with patch p applied. Gives (lib . hits). A patch is
;;   (redefine NAME FORM)    replace the define of NAME
;;   (replace LABEL OLD NEW) replace each subform OLD
;;   (replace-in NAME LABEL OLD NEW) the same, only in NAME's define
;;   (exports SYM ...)       add exports
;;   (append FORM ...)       add body forms
(define (apply-patch lib p)
  (case (car p)
    [(redefine) (redefine lib (cadr p) (caddr p))]
    [(replace) (replace lib (caddr p) (cadddr p))]
    [(replace-in) (replace-in lib (cadr p) (cadddr p) (car (cddddr p)))]
    [(exports) (add-exports lib (cdr p))]
    [(append) (append-body lib (cdr p))]
    [else (error 'apply-patch "unknown patch" p)]))

;; Did some patch not hit exactly once?
(define bad-patch? #f)

;; lib with patches applied in order. Prints one H row per patch.
(define (apply-patches lib patches)
  (let loop ([lib lib] [ps patches])
    (if (null? ps)
        lib
        (let ([r (apply-patch lib (car ps))])
          (printf "H\tpatch\t~a\t~a\t~a\n"
                  (car (last-pair (cadr lib))) (patch-label (car ps)) (cdr r))
          (unless (= (cdr r) 1) (set! bad-patch? #t))
          (loop (car r) (cdr ps))))))

;;; Loading

;; The library form in file path, under the repo root (or absolute).
(define (read-library root path)
  (with-input-from-file
    (if (char=? (string-ref path 0) #\/) path (string-append root "/" path))
    read))

;; Evaluates the patched libraries of (patch-set mode), in order, at
;; level 2 with no inspector information (as the build). Exits 2 if a
;; patch did not hit once.
(define (load-runtime! root mode here)
  (generate-inspector-information #f)
  (optimize-level 2)
  (for-each
   (lambda (spec)
     (let ([lib (apply-patches (read-library root (car spec)) (cdr spec))])
       (unless bad-patch? (eval lib))))
   (patch-set mode here))
  (when bad-patch?
    (printf "H\terror\tpatch\tnot hit once\n")
    (exit 2)))

;; The H rows after loading: the settings, and the object file of
;; every (vhc runtime ...) library (#f: compiled in memory).
(define (print-load-rows! mode variant)
  (printf "H\tmode\t~a\n" mode)
  (printf "H\tvariant\t~a\n" variant)
  (printf "H\toptimize-level\t~a\n" (optimize-level))
  (printf "H\tinspector-information\t~a\n" (generate-inspector-information))
  (printf "H\tinterrupt-trap\t~a\n" (generate-interrupt-trap))
  (printf "H\tcross-library-optimization\t~a\n" (enable-cross-library-optimization))
  (printf "H\tcompile-imported-libraries\t~a\n" (compile-imported-libraries))
  (for-each
   (lambda (name)
     (when (and (>= (length name) 2) (eq? (car name) 'vhc) (eq? (cadr name) 'runtime))
       (printf "H\tobjfile\t~a\t~a\n" name (library-object-filename name))))
   (library-list)))
