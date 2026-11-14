;;; The renamer of the sample compiler. Gives every binder a unique
;;; name x.N, links each ref to its binder, and reports names it can't
;;; find, wrong argument counts, duplicates and unused binders.
(library (tests sample rename)
  (export
    ;; Sessions
    new-session session? session-counter
    ;; Renaming
    rename-program!)
  (import (chezscheme)
          (vhc match)
          (vhc std)
          (prefix (ychr ground-types sample_core) core:)
          (tests sample util))

  ;; See Note [Reporting in order] in (tests sample reader). Here the
  ;; diagnostics are in the session: a function that reports ends in !.

  ;;; Data

  ;; One renaming: the fresh-name counter, the top-level names, the
  ;; locals by new name, and the diagnostics, newest first.
  (define-record-type session
    (fields (mutable counter) top binders (mutable diags))
    (sealed #t))

  ;; A bound name. All its refs share uses. form is where it is bound.
  (define-record-type bound
    (fields source name uses ty form)
    (sealed #t))

  ;; A session for one program.
  (define (new-session)
    (make-session 0 (make-eq-hashtable) (make-eq-hashtable) '()))

  (define (report! s form message)
    (session-diags-set! s (cons (core:make-diag core:error form message)
                                (session-diags s))))

  ;;; Helpers

  (define (name<? a b) (string<? (symbol->string a) (symbol->string b)))

  (define (strings->symbol . parts) (string->symbol (apply string-append parts)))

  ;; "a, b, c"
  (define (names->string names)
    (match names
      [() ""]
      [(cons name rest)
       (fold-left (lambda (acc x) (string-append acc ", " (symbol->string x)))
                  (symbol->string name)
                  rest)]))

  (define (arguments n)
    (case n
      [(0) "no arguments"]
      [(1) "one argument"]
      [else (format "~a arguments" n)]))

  ;;; Types of values

  (define (lit-ty l)
    (match l
      [(core:num _) core:ty_num]
      [(core:str _) core:ty_str]
      [(core:ch _) core:ty_char]
      [(core:truth _) core:ty_bool]
      [(core:sym _) core:ty_sym]))

  ;; The OP's name, the fewest args, and the most if there is a limit.
  (define (op-info o)
    (match o
      [(core:add) (values '+ 0 none)]
      [(core:sub) (values '- 1 none)]
      [(core:mul) (values '* 0 none)]
      [(core:less) (values '< 2 (some 2))]
      [(core:num_eq) (values '= 2 (some 2))]))

  (define (ty-word t)
    (match t
      [(core:ty_num) "a number"]
      [(core:ty_str) "a string"]
      [(core:ty_char) "a char"]
      [(core:ty_bool) "a boolean"]
      [(core:ty_sym) "a symbol"]
      [(core:ty_fun _) "a function"]
      [(core:ty_unknown) "unknown"]))

  ;; Locals first, then the top level.
  (define (lookup s scope name)
    (or (hashtable-lookup scope name) (hashtable-lookup (session-top s) name)))

  ;; What e is, as far as we can tell without running it. e is not
  ;; renamed yet.
  (define (value-ty s scope e)
    (match e
      [(core:lit l) (lit-ty l)]
      [(core:ref name _)
       (let ([b (lookup s scope name)])
         (if b (bound-ty b) core:ty_unknown))]
      [(core:prim (core:less) _) core:ty_bool]
      [(core:prim (core:num_eq) _) core:ty_bool]
      [(core:prim _ _) core:ty_num]
      [(core:lam _ params _) (core:make-ty_fun (length params))]
      [(core:app _ _) core:ty_unknown]
      [(core:branch _ _ _) core:ty_unknown]
      [(core:local _ _) core:ty_unknown]
      [(core:seq _) core:ty_unknown]
      [(core:hole) core:ty_unknown]))

  ;;; Binding

  (define (fresh-name! s name)
    (let ([n (+ (session-counter s) 1)])
      (session-counter-set! s n)
      (strings->symbol (symbol->string name) "." (number->string n))))

  ;; Binds name in scope, with a fresh name. A param has no ty.
  (define bind-local!
    (case-lambda
      [(s scope form name) (bind-local-ty! s scope form name core:ty_unknown)]
      [(s scope form name ty) (bind-local-ty! s scope form name ty)]))

  (define (bind-local-ty! s scope form name ty)
    (let ([b (make-bound name (fresh-name! s name) (box 0) ty form)])
      (hashtable-set! scope name b)
      (hashtable-set! (session-binders s) (bound-name b) b)
      b))

  ;; The names that are in names more than once, each once.
  (define (duplicates names)
    (let loop ([names names] [seen '()] [dups '()])
      (match names
        [() (reverse dups)]
        [(cons x rest)
         (let ([again? (and (some? (memq x seen)) (not (memq x dups)))])
           (loop rest (cons x seen) (if again? (cons x dups) dups)))])))

  ;; what names the kind of name in the message ("parameter", "let name").
  (define (check-unique! s form names what)
    (let ([dups (duplicates names)])
      (unless (null? dups)
        (report! s form (format "duplicate ~a: ~a" what (names->string dups))))))

  ;;; Checks

  ;; n is the number of args. When there is a most, it is also the fewest.
  (define (check-prim! s form o n)
    (let-values ([(name fewest most) (op-info o)])
      (unless (and (>= n fewest) (or (not most) (<= n most)))
        (let ([wanted (if most
                          (arguments most)
                          (string-append "at least " (arguments fewest)))])
          (report! s form (format "~a takes ~a, got ~a" name wanted n))))))

  ;; A call of a value of type ty with n args. label is the callee's
  ;; name, if it has one.
  (define (check-call! s form ty label n)
    (match ty
      [(core:ty_fun arity)
       (unless (= arity n)
         (report! s form
                  (format "~a takes ~a, got ~a" (or label 'lambda) (arguments arity) n)))]
      [(core:ty_unknown) (void)]
      [else
       (report! s form (if label
                           (format "can't call ~a: it is ~a" label (ty-word ty))
                           (format "can't call ~a" (ty-word ty))))]))

  ;; Only names have a label. A named lam is never a callee.
  (define (callee-label fn)
    (match fn
      [(core:ref name _) (some name)]
      [else none]))

  ;;; Renaming
  ;; form is the number of the top-level form we are in. scope has the
  ;; locals in scope, by source name. Diagnostics come in walk order,
  ;; but a duplicate check comes before the values and body of its form.

  ;; An unbound name becomes a hole.
  (define (rename-ref! s scope form name)
    (let ([b (lookup s scope name)])
      (cond
        [(not b) (report! s form (format "unbound name ~a" name)) core:hole]
        [else
         (let ([uses (bound-uses b)])
           (set-box! uses (+ (unbox uses) 1))
           (core:make-ref (bound-name b) uses))])))

  (define (rename-list! s scope form es)
    (map-in-order (lambda (e) (rename-expr! s scope form e)) es))

  (define (rename-expr! s scope form e)
    (match e
      [(core:lit _) e]
      [(core:ref name _) (rename-ref! s scope form name)]
      [(core:prim o args)
       (check-prim! s form o (length args))
       (core:make-prim o (rename-list! s scope form args))]
      ;; Before the generic app clause, which would cover it.
      [(core:app (core:lit l) args)
       (report! s form (format "can't call a literal: it is ~a" (ty-word (lit-ty l))))
       (core:make-app (core:make-lit l) (rename-list! s scope form args))]
      [(core:app fn args) (rename-call! s scope form fn args)]
      [(core:lam name params body) (rename-lam! s scope form name params body)]
      [(core:branch test yes no)
       (let* ([test (rename-expr! s scope form test)]
              [yes (rename-expr! s scope form yes)]
              [no (rename-expr! s scope form no)])
         (core:make-branch test yes no))]
      [(core:local bindings body) (rename-local! s scope form bindings body)]
      [(core:seq es) (core:make-seq (rename-list! s scope form es))]
      [(core:hole) core:hole]))

  (define (rename-call! s scope form fn args)
    (let* ([ty (value-ty s scope fn)]
           [f (rename-expr! s scope form fn)])
      (check-call! s form ty (callee-label fn) (length args))
      (core:make-app f (rename-list! s scope form args))))

  ;; name stays the source name: codegen uses the def's name.
  (define (rename-lam! s scope form name params body)
    (check-unique! s form params "parameter")
    (let* ([inner (hashtable-copy scope #t)]
           [bounds (map-in-order (lambda (p) (bind-local! s inner form p)) params)]
           [body (rename-expr! s inner form body)])
      (core:make-lam name (map bound-name bounds) body)))

  ;; let is not recursive: each value, and its ty, is in the outer scope.
  (define (rename-local! s scope form bindings body)
    (check-unique! s form (map core:binding-name bindings) "let name")
    (let* ([inner (hashtable-copy scope #t)]
           [renamed
            (map-in-order
             (lambda (b)
               (let* ([ty (value-ty s scope (core:binding-value b))]
                      [v (rename-expr! s scope form (core:binding-value b))]
                      [new (bind-local! s inner form (core:binding-name b) ty)])
                 (core:binding-with-value (core:binding-with-name b (bound-name new)) v)))
             bindings)]
           [body (rename-expr! s inner form body)])
      (core:make-local renamed body)))

  ;;; The program

  ;; Defines see each other, so all are bound before any is renamed. A
  ;; name defined twice (in twice) is an error, the last define wins,
  ;; and its ty is unknown: an alias may have seen another define. The
  ;; ty of a define comes from the defines before it.
  (define (bind-def! s no-locals twice d)
    (let* ([name (core:def-name d)]
           [old (hashtable-lookup (session-top s) name)]
           [ty (if (memq name twice)
                   core:ty_unknown
                   (value-ty s no-locals (core:def-value d)))]
           [b (make-bound name (fresh-name! s name) (box 0) ty (core:def-form d))])
      (when old
        (report! s (core:def-form d)
                 (format "~a is already defined in form ~a" name (bound-form old))))
      (hashtable-set! (session-top s) name b)
      (pair d b)))

  (define (rename-defs! s no-locals entries)
    (match entries
      [() '()]
      [(cons (pair d b) rest)
       (let* ([value (rename-expr! s no-locals (core:def-form d) (core:def-value d))]
              [rest (rename-defs! s no-locals rest)])
         (cons (core:make-def (bound-name b) value (core:def-form d)) rest))]))

  ;; A warning for each local that is never used, sorted by new name as
  ;; a string: x.10 comes before x.2. Top-level defines get none.
  (define (unused-warnings s)
    (let ([out '()])
      (for-each (lambda (name)
                  (let ([b (hashtable-lookup (session-binders s) name)])
                    (assert b)
                    (when (= (unbox (bound-uses b)) 0)
                      (set! out (cons (core:make-diag core:warning (bound-form b)
                                                      (format "~a is never used"
                                                              (bound-source b)))
                                      out)))))
                (sort name<? (vector->list (hashtable-keys (session-binders s)))))
      (reverse out)))

  ;; main is the last form.
  (define (rename-main! s no-locals prog)
    (match (core:program-main prog)
      [(core:empty) core:empty]
      [(core:full e)
       (core:make-full (rename-expr! s no-locals (core:program-forms prog) e))]))

  ;; Renames prog, the reader's output. Gives two values: the renamed
  ;; program and its diagnostics, sorted by form. In one form, the errors
  ;; come first, then the warnings by name. A session renames one program.
  (define (rename-program! s prog)
    (unless (and (= (session-counter s) 0) (null? (session-diags s)))
      (error 'rename-program! "session already used" s (session-counter s)))
    ;; The input comes from another library: check its shape once.
    (for-each (lambda (d) (assert (core:expr-type? (core:def-value d))))
              (core:program-defs prog))
    (let* ([no-locals (make-eq-hashtable)]
           [twice (duplicates (map core:def-name (core:program-defs prog)))]
           [entries (map-in-order (lambda (d) (bind-def! s no-locals twice d))
                                  (core:program-defs prog))]
           [defs (rename-defs! s no-locals entries)]
           [main (rename-main! s no-locals prog)])
      (values (core:make-program defs main (core:program-forms prog))
              (sort (lambda (a b) (< (core:diag-form a) (core:diag-form b)))
                    (append (reverse (session-diags s)) (unused-warnings s)))))))
