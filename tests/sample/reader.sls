;;; The reader of the sample compiler: top-level data to the AST of mini
;;; (the language is in a comment in sample_core.chr). A bad form is a
;;; diagnostic, not an error.
(library (tests sample reader)
  (export
    ;; Reading
    read-program)
  (import (chezscheme)
          (vhc std)
          (prefix (ychr ground-types sample_core) core:)
          (tests sample util))

  #| Note [Reporting in order]

  Each reader takes report!, a function that records one diagnostic,
  and calls it as soon as it finds a problem. So the readers have an
  effect, and their names end in !. The diagnostics come in source
  order only if the parts of a form are read in order, so callers must
  sequence reader calls: with let*, fold-left or map-in-order, which go
  left to right. Never with map, or as two arguments of one call: Chez
  evaluates the arguments of a call and the bindings of a let in any
  order, and map calls its function in any order too.
  |#

  ;;; Tables

  ;; The words of mini that aren't names: forms and OPs.
  (define keywords '(define lambda if let begin quote + - * < =))

  ;; The number of parts of each fixed-size form, head included.
  (define form-lengths '((quote . 2) (lambda . 3) (if . 4) (let . 3) (define . 3)))

  ;; The core op for each OP symbol.
  (define prim-ops
    (list (pair '+ core:add) (pair '- core:sub) (pair '* core:mul)
          (pair '< core:less) (pair '= core:num_eq)))

  ;;; Helpers

  (define (keyword? s) (some? (memq s keywords)))

  ;; The elements of d, if d is a proper list.
  (define (datum->list d)
    (cond
      [(datum-null? d) (some '())]
      [(datum-pair d)
       => (lambda (p)
            (let ([rest (datum->list (snd p))])
              (if rest (some (cons (fst p) rest)) none)))]
      [else none]))

  ;; The symbol at the head of d, if d is a pair.
  (define (form-head d)
    (let ([p (datum-pair d)])
      (if p (datum-symbol (fst p)) none)))

  (define (define-form? d)
    (let ([head (form-head d)])
      (and head (eq? head 'define))))

  ;; A char that can come after the first letter of a name.
  (define (name-char? c)
    (or (char-alphabetic? c)
        (char-numeric? c)
        (case c
          [(#\- #\_ #\? #\! #\* #\/ #\< #\> #\=) #t]
          [else #f])))

  ;; Why s isn't a good name, if it isn't.
  (define (name-problem s)
    (let ([str (symbol->string s)])
      (cond
        [(string=? str "") (some "it is empty")]
        [(not (char-alphabetic? (string-ref str 0)))
         (some "it doesn't start with a letter")]
        [else
         (let loop ([i 1])
           (cond
             [(= i (string-length str)) none]
             [(name-char? (string-ref str i)) (loop (+ i 1))]
             [(char=? (string-ref str i) #\.)
              (some "it has a dot (the renamer adds .1, .2, ...)")]
             [else (some (format "it has ~s in it" (string-ref str i)))]))])))

  ;; Why name can't be bound, if it can't.
  (define (binder-problem name)
    (cond
      [(keyword? name) (some (format "can't bind the keyword ~a" name))]
      [(name-problem name)
       => (lambda (why) (some (format "bad name ~s: ~a" (symbol->string name) why)))]
      [else none]))

  ;; What is wrong with the length of a fixed-size form, if anything.
  ;; items has the head, the counts don't.
  (define (length-problem head items)
    (cond
      [(assq head form-lengths)
       => (lambda (entry)
            (let ([wanted (- (snd entry) 1)] [has (- (length items) 1)])
              (if (= has wanted)
                  none
                  (some (format "wrong number of parts in ~a: has ~a, wants ~a"
                                head has wanted)))))]
      [else none]))

  ;; Reports message and gives a hole in place of the form.
  (define (reject! report! message)
    (report! message)
    core:hole)

  ;;; Readers
  ;; See Note [Reporting in order].

  ;; A name to bind. A bad symbol is reported and kept, for callers that
  ;; rename anyway (not the driver). Anything else is reported and dropped.
  (define (read-binder! d report!)
    (let ([name (datum-symbol d)])
      (cond
        [(not name) (report! (format "not a name: ~s" d)) none]
        [else
         (let ([problem (binder-problem name)])
           (when problem (report! problem)))
         (some name)])))

  (define (read-params! ds report!)
    (reverse (fold-left (lambda (acc d)
                          (let ([name (read-binder! d report!)])
                            (if name (cons name acc) acc)))
                        '() ds)))

  (define (read-exprs! ds report!)
    (map-in-order (lambda (d) (read-expr! d report!)) ds))

  (define (read-expr! d report!)
    (cond
      [(datum-number d) => (lambda (n) (read-number! n report!))]
      [(datum-string d) => (lambda (s) (core:make-lit (core:make-str s)))]
      [(datum-char d) => (lambda (c) (core:make-lit (core:make-ch c)))]
      [(datum-true? d) (core:make-lit (core:make-truth #t))]
      [(datum-false? d) (core:make-lit (core:make-truth #f))]
      [(datum-symbol d) => (lambda (s) (read-name! s report!))]
      [(datum-pair d) (read-form! d report!)]
      [(datum-vector d) (reject! report! (format "a vector is not an expression: ~s" d))]
      [(datum-null? d) (reject! report! "() is not an expression")]
      [else (reject! report! (format "not an expression: ~s" d))]))

  (define (read-number! n report!)
    (if (and (integer? n) (exact? n))
        (core:make-lit (core:make-num n))
        (reject! report! (format "not an integer: ~s" n))))

  ;; A fresh box in each ref: the renamer makes the shared ones.
  (define (read-name! s report!)
    (if (keyword? s)
        (reject! report! (format "keyword ~a used as a value" s))
        (core:make-ref s (box 0))))

  ;; d is a pair.
  (define (read-form! d report!)
    (let ([items (datum->list d)] [head (form-head d)])
      (cond
        [(not items) (reject! report! (format "not a list: ~s" d))]
        [(and head (keyword? head)) (read-keyword-form! head items report!)]
        [else (read-call! items report!)])))

  (define (read-keyword-form! head items report!)
    (cond
      [(eq? head 'define) (reject! report! "define is only for the top level")]
      [(length-problem head items) => (lambda (message) (reject! report! message))]
      [else
       (case head
         [(quote)
          (let ([s (datum-symbol (cadr items))])
            (if s
                (core:make-lit (core:make-sym s))
                (reject! report!
                         (format "only a symbol can be quoted: ~s" (cadr items)))))]
         [(lambda) (read-lambda! (cadr items) (caddr items) report!)]
         [(if)
          (let* ([test (read-expr! (cadr items) report!)]
                 [yes (read-expr! (caddr items) report!)]
                 [no (read-expr! (cadddr items) report!)])
            (core:make-branch test yes no))]
         [(let) (read-let! (cadr items) (caddr items) report!)]
         [(begin)
          (if (null? (cdr items))
              (reject! report! "empty begin")
              (core:make-seq (read-exprs! (cdr items) report!)))]
         [else (read-prim! head (cdr items) report!)])]))

  (define (read-lambda! params-d body-d report!)
    (let ([ds (datum->list params-d)])
      (cond
        [(not ds) (reject! report! (format "not a list: ~s" params-d))]
        [else
         (let* ([params (read-params! ds report!)]
                [body (read-expr! body-d report!)])
           (core:make-lam none params body))])))

  (define (read-let! bindings-d body-d report!)
    (let ([ds (datum->list bindings-d)])
      (cond
        [(not ds) (reject! report! (format "not a list: ~s" bindings-d))]
        [else
         (let* ([bindings (read-bindings! ds report!)]
                [body (read-expr! body-d report!)])
           (core:make-local bindings body))])))

  ;; A bad binding is reported and dropped.
  (define (read-bindings! ds report!)
    (reverse (fold-left (lambda (acc d)
                          (let ([b (read-binding! d report!)])
                            (if b (cons b acc) acc)))
                        '() ds)))

  (define (read-binding! d report!)
    (let ([parts (datum->list d)])
      (cond
        [(and parts (= (length parts) 2))
         (let* ([name (read-binder! (car parts) report!)]
                [value (read-expr! (cadr parts) report!)])
           (if name (some (core:make-binding name value)) none))]
        [else (report! (format "bad let binding: ~s" d)) none])))

  ;; head is an OP.
  (define (read-prim! head args report!)
    (let ([entry (assq head prim-ops)])
      (if entry
          (core:make-prim (snd entry) (read-exprs! args report!))
          (error 'read-prim! "keyword with no reader" head))))

  ;; items is not empty.
  (define (read-call! items report!)
    (let* ([fn (read-expr! (car items) report!)]
           [args (read-exprs! (cdr items) report!)])
      (core:make-app fn args)))

  ;; The def in d, top-level form number form. Nothing if d is bad
  ;; (reported).
  (define (read-define! d form report!)
    (let ([items (datum->list d)])
      (cond
        [(not items) (report! (format "not a list: ~s" d)) none]
        [(length-problem 'define items) => (lambda (message) (report! message) none)]
        [(datum-pair (cadr items))
         ;; (define (f p ...) e)
         (let ([parts (datum->list (cadr items))])
           (cond
             [(not parts) (report! (format "not a list: ~s" (cadr items))) none]
             [else
              (let* ([name (read-binder! (car parts) report!)]
                     [params (read-params! (cdr parts) report!)]
                     [body (read-expr! (caddr items) report!)])
                (if name
                    (let ([fn (core:make-lam (some name) params body)])
                      (some (core:make-def name fn form)))
                    none))]))]
        [else
         (let* ([name (read-binder! (cadr items) report!)]
                [value (read-expr! (caddr items) report!)])
           (if name (some (core:make-def name value form)) none))])))

  ;;; The program

  ;; Reads a program from its top-level forms, in order. Gives two
  ;; values: the program, and its diagnostics in source order. All are
  ;; errors. Each diag's form is the number of its top-level form, from 1.
  (define (read-program data)
    (define out (box '()))
    (define (reporter form)
      (lambda (message)
        (set-box! out (cons (core:make-diag core:error form message) (unbox out)))))
    (let ([prog
           (let loop ([forms data] [form 1] [defs '()] [main core:empty])
             (cond
               [(null? forms) (core:make-program (reverse defs) main (length data))]
               [else
                (let* ([d (car forms)]
                       [report! (reporter form)])
                  (cond
                    [(define-form? d)
                     (let ([def (read-define! d form report!)])
                       (loop (cdr forms) (+ form 1) (if def (cons def defs) defs)
                             main))]
                    [(null? (cdr forms))
                     (loop (cdr forms) (+ form 1) defs
                           (core:make-full (read-expr! d report!)))]
                    [else
                     ;; Still read, for the problems inside it.
                     (report! "only the last form can be an expression")
                     (read-expr! d report!)
                     (loop (cdr forms) (+ form 1) defs main)]))]))])
      (values prog (reverse (unbox out))))))
