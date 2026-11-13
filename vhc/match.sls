;;; match: takes chr_type terms, lists and pairs apart (spec §2.3, D127,
;;; D128). The one project macro. Trusted: the checker never looks at
;;; this library, it has its own typing rule for match.
(library (vhc match)
  (export match)
  (import (chezscheme)
          (only (ychr var) term-arg term-arity)
          (only (vhc std) pair))

  #| Note [match expansion]

  (match e [pat body ...] ... [else body ...]) evaluates e once, then
  tries the clauses in order. Each clause becomes nested ifs. A failed
  test jumps to the next clause, through a thunk. The last thunk raises
  "no clause matches", unless there is an else.

  Patterns:

  - (C p ...) tests with C? and reads field i with (term-arg v i), from
    0. C itself is never used, only C?. So C? must be visible with the
    same prefix as C (sx:e_if gives sx:e_if?). With rename, or with
    only and no C?, C? may be unbound, or bound to something else
    (vector?, list?, ...) and then used silently.
  - () is null?. (cons p q) and (pair p q) are pair? with car and cdr.
  - (list p ...) and (vector p ...) are rejected. Any other head h with
    an h? in scope is taken as a constructor, even (string) or (null).
  - _ skips a field without reading it. A variable is bound with let.
  - C? is looked up inside the lets of the fields before it. So a
    pattern variable named like a predicate (sh:point?) captures a
    later (sh:point ...) test. The checker rejects such names (D128 n).

  The macro doesn't know the schema, so it can't check the number of
  fields. Until the checker does (S06), it checks at runtime: after C?
  it compares term-arity with the number of sub-patterns. A nullary
  constructor is a symbol, so (C) checks symbol?, and (C p ...) on a
  nullary C fails the check too.

  It also can't tell a variable from a nullary constructor without its
  parens. (sx:no_rest) is a constructor, sx:no_rest is a variable that
  matches anything.

  else, _, cons and pair are compared by binding (free-identifier=?),
  not by name, so they work through a prefix too.

  Ground terms only. C? and term-arg don't deref. On a CHR term with a
  bound variable in it, a test that reaches the variable cell fails,
  and a variable or _ over the cell binds or skips it. Scheme phases
  only see ground terms (D80).
  |#

  ;; See Note [match expansion].
  (define-syntax match
    (lambda (stx)
      (define (same? id kw)
        (and (identifier? id) (free-identifier=? id kw)))

      (define (match-syntax-error message form)
        (syntax-violation 'match message stx form))

      ;; C? in the context of C.
      (define (predicate-of c)
        (datum->syntax
         c
         (string->symbol (string-append (symbol->string (syntax->datum c)) "?"))))

      ;; Raises on a variable seen twice in pat. Returns the variables
      ;; of pat added to seen.
      (define (check-pattern-vars pat seen)
        (syntax-case pat ()
          [() seen]
          [(head sub ...)
           (fold-left (lambda (seen p) (check-pattern-vars p seen)) seen #'(sub ...))]
          [x
           (and (identifier? #'x) (not (same? #'x #'_)))
           (if (memp (lambda (y) (bound-identifier=? y #'x)) seen)
               (match-syntax-error "variable used twice in a pattern" #'x)
               (cons #'x seen))]
          [_ seen]))

      ;; Code that matches sub-pattern pat against the value of expr.
      ;; Runs ok on success, fail on failure.
      (define (compile-field expr pat ok fail)
        (cond
          [(same? pat #'_) ok]
          [(same? pat #'else) (match-syntax-error "else is not a pattern" pat)]
          [(identifier? pat) #`(let ([#,pat #,expr]) #,ok)]
          [else
           (with-syntax ([(t) (generate-temporaries '(t))])
             #`(let ([t #,expr]) #,(compile-pattern #'t pat ok fail)))]))

      ;; Code that matches the value of identifier t against a
      ;; constructor pattern: (), cons, pair or (C p ...).
      (define (compile-pattern t pat ok fail)
        (syntax-case pat ()
          [() #`(if (null? #,t) #,ok #,fail)]
          [(head sub ...)
           (and (identifier? #'head)
                (or (same? #'head #'cons) (same? #'head #'pair)))
           (syntax-case #'(sub ...) ()
             [(p q)
              #`(if (pair? #,t)
                    #,(compile-field #`(car #,t) #'p
                                     (compile-field #`(cdr #,t) #'q ok fail)
                                     fail)
                    #,fail)]
             [_ (match-syntax-error "cons and pair take two patterns" pat)])]
          [(head sub ...)
           (or (same? #'head #'list) (same? #'head #'vector))
           (match-syntax-error
            "no (list p ...) or (vector p ...) patterns: nest cons" pat)]
          [(c sub ...)
           (identifier? #'c)
           (let* ([subs #'(sub ...)]
                  [n (length subs)]
                  [fields
                   (let loop ([subs subs] [i 0])
                     (if (null? subs)
                         ok
                         (compile-field #`(term-arg #,t #,i) (car subs)
                                        (loop (cdr subs) (+ i 1))
                                        fail)))]
                  [message (format "wrong number of fields for ~s: ~s in the pattern"
                                   (syntax->datum #'c) n)]
                  ;; A wrong count is a bug in the pattern, not in the
                  ;; value, so it's an assertion-violation. No match is
                  ;; the plain error of spec §2.3.
                  [checked
                   #`(if #,(if (= n 0)
                               #`(symbol? #,t)
                               #`(and (not (symbol? #,t)) (= (term-arity #,t) #,n)))
                         #,fields
                         (assertion-violation 'match #,message #,t))])
             #`(if (#,(predicate-of #'c) #,t) #,checked #,fail))]
          [_ (match-syntax-error "not a pattern" pat)]))

      ;; Code for the clauses, tried in order on the value of t.
      (define (compile-clauses t clauses)
        (syntax-case clauses ()
          [() #`(error 'match "no clause matches" #,t)]
          [([kw body0 body ...] . rest)
           (same? #'kw #'else)
           (if (null? (syntax->datum #'rest))
               #'(let () body0 body ...)
               (match-syntax-error "else must be the last clause" #'kw))]
          [([pat body0 body ...] . rest)
           (if (identifier? #'pat)
               (match-syntax-error "a clause needs a constructor pattern, use else" #'pat)
               (with-syntax ([(next) (generate-temporaries '(next))])
                 (check-pattern-vars #'pat '())
                 #`(let ([next (lambda () #,(compile-clauses t #'rest))])
                     #,(compile-pattern t #'pat #'(let () body0 body ...) #'(next)))))]
          [(clause . rest)
           (match-syntax-error "not a clause, or a clause with no body" #'clause)]))

      (syntax-case stx ()
        [(_ e clause0 clause ...)
         (with-syntax ([(v) (generate-temporaries '(v))])
           #`(let ([v e])
               #,(compile-clauses #'v #'(clause0 clause ...))))]
        [(_ e) (match-syntax-error "no clauses" #f)]))))
