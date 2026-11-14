;;; vhc-check's main: reads one library, runs the checker, reports.
;;; bin/vhc-check sets the library paths and calls main.
;;;
;;; A stub for now: every define becomes a define of a variable, every
;;; other form a variable reference, all at line 0, col 0. Nothing is
;;; type-checked yet.
(library (checker main)
  (export main)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (checker session)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types check_diag) diag:))

  ;; Runs vhc-check on args, the command-line arguments. Returns the
  ;; exit status: 0 ok, 1 errors in the file, 2 bad usage, a file that
  ;; can't be read or an internal error.
  (define (main args)
    (match args
      [(cons path rest)
       (if (null? rest) (check-file path) (usage))]
      [() (usage)]))

  ;; Prints the usage. Returns the exit status.
  (define (usage)
    (say "usage: vhc-check FILE")
    2)

  ;; Writes "vhc-check: msg" to stderr.
  (define (say msg)
    (display (string-append "vhc-check: " msg "\n") (current-error-port)))

  ;; What Chez would print for the condition e.
  (define (condition->string e)
    (call-with-string-output-port
     (lambda (p) (display-condition e p))))

  ;; Reads, checks and reports one file. Returns the exit status.
  (define (check-file path)
    (let ([text (read-text path)])
      (cond
        [(not text) 2]
        [else
         (let ([lib (parse-library path text)])
           (cond
             [(not lib) 1]
             [else (run lib)]))])))

  ;; The text of the file, or none (and a message) if it can't be read.
  (define (read-text path)
    (guard (e [else
               (say (string-append path ": can't read: " (condition->string e)))
               none])
      (some (read-file->string path))))

  ;; The sx library of the first datum of text, or none (and a
  ;; message) on a syntax error or another shape. The rest of the text
  ;; is not read.
  (define (parse-library path text)
    (guard (e [(lexical-violation? e)
               (say (string-append path ": syntax error: " (condition->string e)))
               none])
      (let ([port (open-string-input-port text)])
        ;; So a syntax error names the file, not a string port.
        (set-port-name! port path)
        (let ([d (get-datum/eof port)])
          (if (eof-datum? d)
              (refuse path "empty file")
              (datum->library path d))))))

  ;; Prints "path: msg". Returns none: no library.
  (define (refuse path msg)
    (say (string-append path ": " msg))
    none)

  (define (not-a-library path)
    (refuse path "not a (library NAME (export ...) (import ...) ...)"))

  ;;; From datum to sx

  ;; The items of a proper list, or none.
  (define (datum->list d)
    (cond
      [(datum-null? d) (some '())]
      [else
       (let ([p (datum-pair d)])
         (cond
           [(not p) none]
           [else
            (let ([rest (datum->list (snd p))])
              (if rest (some (cons (fst p) rest)) none))]))]))

  ;; Is d the symbol sym?
  (define (symbol-is? d sym)
    (let ([s (datum-symbol d)])
      (and s (eq? s sym))))

  ;; Is d a list that starts with the symbol sym?
  (define (headed? d sym)
    (let ([items (datum->list d)])
      (and items (pair? items) (symbol-is? (car items) sym))))

  ;; The symbols of items, or none if one is something else.
  (define (symbols-of items)
    (match items
      [() (some '())]
      [(cons x rest)
       (let ([s (datum-symbol x)]
             [more (symbols-of rest)])
         (if (and s more) (some (cons s more)) none))]))

  ;; A library name: one or more symbols, or none.
  (define (datum->name d)
    (let ([items (datum->list d)])
      (cond
        [(not items) none]
        [(null? items) none]
        [else (symbols-of items)])))

  ;; Does the name d end with a version, like (a b (1 0))?
  (define (versioned? d)
    (let ([items (datum->list d)])
      (and items
           (pair? items)
           (some? (datum->list (car (reverse items)))))))

  ;; The sx library of d, a whole library form, or none (and a
  ;; message). Exports and imports are left empty.
  (define (datum->library path d)
    (let ([items (datum->list d)])
      (cond
        [(not items) (not-a-library path)]
        [else
         (match items
           [(cons head (cons name-datum (cons exports (cons imports body))))
            (let ([name (datum->name name-datum)])
              (cond
                [(not (and (symbol-is? head 'library)
                           (headed? exports 'export)
                           (headed? imports 'import)))
                 (not-a-library path)]
                [(versioned? name-datum)
                 (refuse path "library versions are not supported")]
                [(not name) (not-a-library path)]
                [else
                 (some (sx:make-library path (at path name) '() '()
                                        (map (lambda (x) (top path x)) body)))]))]
           [else (not-a-library path)])])))

  ;; Wraps node with the position line 0, col 0.
  (define (at path node) (sx:make-at (sx:make-loc path 0 0) node))

  ;; A define of name f becomes (define f f), anything else a reference
  ;; to the variable form.
  (define (top path x)
    (let ([name (define-name x)])
      (if name
          (at path (sx:make-top_define
                    (sx:make-bind (at path name)
                                  (at path (sx:make-e_var name (placeholder-ref name))))))
          (at path (sx:make-top_expr (sx:make-e_var 'form (placeholder-ref 'form)))))))

  ;; A ref to name as a primitive. A placeholder: nothing is resolved
  ;; here.
  (define (placeholder-ref name) (sx:make-ref_global sx:o_primitive name))

  ;; The name a define binds: (define f ...) or (define (f ...) ...).
  (define (define-name d)
    (let ([items (datum->list d)])
      (cond
        [(not items) none]
        [else
         (match items
           [(cons head (cons target _))
            (if (symbol-is? head 'define) (target-name target) none)]
           [else none])])))

  ;; The f of f or (f ...).
  (define (target-name d)
    (let ([s (datum-symbol d)])
      (cond
        [s (some s)]
        [else
         (let ([p (datum-pair d)])
           (if p (datum-symbol (fst p)) none))])))

  ;;; Run and report

  ;; Checks lib and prints the diags. ok on stdout when there is no
  ;; error. A raise from the checker is an internal error.
  (define (run lib)
    (say "stub, nothing is type-checked yet")
    (guard (e [else
               (say (string-append "internal error: " (condition->string e)))
               2])
      ;; The interface (second value) is not used yet.
      (let-values ([(diags iface) (check-library lib)])
        (for-each print-diag diags)
        (cond
          [(exists error-diag? diags) 1]
          [else
           (display "ok\n")
           0]))))

  ;; Is d an error, not a warning?
  (define (error-diag? d)
    (match d
      [(diag:diag severity _ _ _ _)
       (match severity
         [(diag:error) #t]
         [(diag:warning) #f])]))

  ;; error or warning, as in the output.
  (define (severity->string s)
    (match s
      [(diag:error) "error"]
      [(diag:warning) "warning"]))

  ;; FILE:LINE:COL: SEVERITY: MESSAGE, on stderr.
  (define (print-diag d)
    (match d
      [(diag:diag severity (sx:loc file line col) _ message _)
       (display (format "~a:~a:~a: ~a: ~a\n" file line col
                        (severity->string severity) message)
                (current-error-port))])))
