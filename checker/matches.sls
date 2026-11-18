;;; The match checks of a typed library: finds every match and turns
;;; the answers of (checker exhaust) into diags. See Note [Match checks].
(library (checker matches)
  (export
    ;; Finding
    library-matches match-form-loc match-form-clauses match-form-else
    ;; Checking
    match-diags)
  (import (chezscheme)
          (vhc match)
          (checker exhaust)
          (only (checker util) error-diag append-lists)
          (only (checker scope) scope-schema)
          (only (checker schema) schema-ctor-family schema-ctor-head)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types check_diag) diag:))

  #| Note [Match checks]

  The driver calls match-diags after the typing session of a library,
  with the type diags of that session. For each match:

  - it is skipped when any type diag is at the loc of one of its
    patterns, sub-patterns included, whatever its code. Today a
    pattern mismatch and a bad_opt from a constructor's instance are
    reported there; a new rule that reports at a pattern skips the
    match too. The rows may mix families, and the answer would be a
    second, wrong error;
  - with no else: a missing case is a missing_case at the match,
    with an example of the value;
  - with an else: no missing case means the else is a redundant_else,
    at the else;
  - every clause that can never match is a redundant_clause, at the
    clause.

  A match with only an else, (match x [else e]), is fine: with no rows
  the missing case is _, so the else is used and there is no diag.

  The rows and the prefixes for the example come from the same
  patterns, so a constructor in the example always has a prefix.

  The family of a constructor comes from the schema its module has in
  the library's scope. A constructor pattern got its module from that
  scope, so the schema is there.

  A unit that is not typed gets none of this, and --no-types runs
  none of it.
  |#

  ;;; Finding

  ;; A match of the source: its loc, its clauses and its else.
  (define-record-type match-form
    (fields loc clauses else)
    (sealed #t))

  ;; The matches of lib, nested ones too, in source order.
  (define (library-matches lib)
    (reverse (fold-left top-matches '() (sx:library-body lib))))

  ;; The walks below go over every constructor that can hold an expr.
  ;; Each takes the matches found so far (in reverse) and an at, or the
  ;; bare node where sx.chr has no at, and returns them with the new
  ;; ones in front.

  (define (top-matches acc a)
    (match (sx:at-node a)
      [(sx:top_define b) (bind-matches acc b)]
      [(sx:top_record _) acc]
      [(sx:top_expr e) (expr-node-matches acc (sx:at-loc a) e)]))

  (define (expr-matches acc a)
    (expr-node-matches acc (sx:at-loc a) (sx:at-node a)))

  (define (exprs-matches acc es)
    (fold-left expr-matches acc es))

  ;; The expr e at loc.
  (define (expr-node-matches acc loc e)
    (match e
      [(sx:e_var _ _) acc]
      [(sx:e_quote _) acc]
      [(sx:e_quasiquote t) (qq-matches acc t)]
      [(sx:e_call fn args) (exprs-matches (expr-matches acc fn) args)]
      [(sx:e_lambda _ b) (body-matches acc b)]
      [(sx:e_case_lambda cs) (fold-left lambda-clause-matches acc cs)]
      [(sx:e_let bs b) (binds-matches acc bs b)]
      [(sx:e_let_star bs b) (binds-matches acc bs b)]
      [(sx:e_letrec bs b) (binds-matches acc bs b)]
      [(sx:e_named_let _ bs b) (binds-matches acc bs b)]
      [(sx:e_let_values bs b) (values-binds-matches acc bs b)]
      [(sx:e_let_star_values bs b) (values-binds-matches acc bs b)]
      [(sx:e_begin es) (exprs-matches acc es)]
      [(sx:e_if test then-e else-e)
       (expr-matches (expr-matches (expr-matches acc test) then-e) else-e)]
      [(sx:e_cond cs else-b)
       (body-matches (fold-left cond-clause-matches acc cs) (sx:at-node else-b))]
      [(sx:e_case key cs else-b)
       (body-matches (fold-left case-clause-matches (expr-matches acc key) cs)
                     (sx:at-node else-b))]
      [(sx:e_when test b) (body-matches (expr-matches acc test) b)]
      [(sx:e_unless test b) (body-matches (expr-matches acc test) b)]
      [(sx:e_and args) (exprs-matches acc args)]
      [(sx:e_or args) (exprs-matches acc args)]
      [(sx:e_set _ _ value) (expr-matches acc value)]
      [(sx:e_assert test) (expr-matches acc test)]
      [(sx:e_guard _ cs else-c b)
       (body-matches (else-clause-matches (fold-left cond-clause-matches acc cs) else-c)
                     b)]
      [(sx:e_parameterize bs b)
       (body-matches (fold-left param-bind-matches acc bs) b)]
      [(sx:e_match subject cs else-c)
       (else-clause-matches
        (fold-left match-clause-matches
                   (expr-matches (cons (make-match-form loc cs else-c) acc) subject)
                   cs)
        else-c)]))

  ;; The bindings bs of a let form, then its body b.
  (define (binds-matches acc bs b)
    (body-matches (fold-left (lambda (acc x) (bind-matches acc (sx:at-node x))) acc bs)
                  b))

  (define (values-binds-matches acc bs b)
    (body-matches (fold-left (lambda (acc x)
                               (match (sx:at-node x)
                                 [(sx:values_bind _ value) (expr-matches acc value)]))
                             acc
                             bs)
                  b))

  (define (bind-matches acc b)
    (match b
      [(sx:bind _ value) (expr-matches acc value)]))

  (define (body-matches acc b)
    (match b
      [(sx:body defs exprs)
       (exprs-matches (fold-left def-matches acc defs) exprs)]))

  (define (def-matches acc d)
    (bind-matches acc (sx:at-node d)))

  (define (lambda-clause-matches acc a)
    (match (sx:at-node a)
      [(sx:lambda_clause _ b) (body-matches acc b)]))

  (define (param-bind-matches acc a)
    (match (sx:at-node a)
      [(sx:param_bind param value) (expr-matches (expr-matches acc param) value)]))

  (define (cond-clause-matches acc a)
    (match (sx:at-node a)
      [(sx:c_test test b) (body-matches (expr-matches acc test) b)]
      [(sx:c_arrow test receiver) (expr-matches (expr-matches acc test) receiver)]))

  (define (case-clause-matches acc a)
    (match (sx:at-node a)
      [(sx:case_clause _ b) (body-matches acc b)]))

  (define (else-clause-matches acc a)
    (match (sx:at-node a)
      [(sx:no_else) acc]
      [(sx:else_clause b) (body-matches acc b)]))

  (define (match-clause-matches acc a)
    (match (sx:at-node a)
      [(sx:match_clause _ b) (body-matches acc b)]))

  (define (qq-matches acc a)
    (match (sx:at-node a)
      [(sx:qq_datum _) acc]
      [(sx:qq_unquote e) (expr-matches acc e)]
      [(sx:qq_list items tail) (qq-matches (fold-left qq-item-matches acc items) tail)]))

  (define (qq-item-matches acc a)
    (match (sx:at-node a)
      [(sx:qq_elem t) (qq-matches acc t)]
      [(sx:qq_splice e) (expr-matches acc e)]))

  ;;; Checking

  ;; The match diags of lib, a typed library with scope sc. type-diags:
  ;; the diags of its typing session. See Note [Match checks].
  (define (match-diags sc lib type-diags)
    (define (family-of m c)
      (let ([sch (scope-schema sc m)])
        (if sch
            (ctors->family m (schema-ctor-family sch c))
            (error 'match-diags "no schema for a constructor" m c))))
    (define (head-of m c)
      (let ([sch (scope-schema sc m)])
        (if sch
            (schema-ctor-head sch c)
            (error 'match-diags "no schema for a constructor" m c))))
    (let ([bad (loc-set (map diag:diag-loc type-diags))])
      (append-lists
       (map (lambda (f)
              (if (exists (lambda (l) (hashtable-contains? bad (loc-key l)))
                          (form-pattern-locs f))
                  '()
                  (form-diags family-of head-of f)))
            (library-matches lib)))))

  ;; The diags of the match f.
  (define (form-diags family-of head-of f)
    (let* ([cs (match-form-clauses f)]
           [ps (map clause-pattern cs)]
           [rows (map pattern->xpat ps)]
           [missing (missing-case family-of rows)]
           [dead (redundant-clauses family-of rows)]
           [else-c (match-form-else f)])
      (append
       (match (sx:at-node else-c)
         [(sx:no_else)
          (if missing
              (let ([prefixes (pattern-prefixes head-of ps)])
                (list (error-diag (match-form-loc f) diag:missing_case
                                  (string-append "missing case: "
                                                 (example->string prefixes head-of
                                                                  missing)))))
              '())]
         [(sx:else_clause _)
          (if missing
              '()
              (list (error-diag (sx:at-loc else-c) diag:redundant_else
                                redundant-else-message)))])
       (dead-clause-diags cs dead))))

  (define redundant-else-message
    "else is never used: the clauses above cover every case")

  (define redundant-clause-message
    "this clause can never match: the clauses above cover it")

  ;; A redundant_clause for each clause of cs whose index is in dead.
  (define (dead-clause-diags cs dead)
    (let loop ([cs cs] [i 0] [acc '()])
      (match cs
        [() (reverse acc)]
        [(cons c rest)
         (loop rest
               (+ i 1)
               (if (memv i dead)
                   (cons (error-diag (sx:at-loc c) diag:redundant_clause
                                     redundant-clause-message)
                         acc)
                   acc))])))

  (define (clause-pattern c)
    (match (sx:at-node c)
      [(sx:match_clause p _) p]))

  ;; The locs of the patterns of f, sub-patterns included.
  (define (form-pattern-locs f)
    (fold-left pattern-locs '() (map clause-pattern (match-form-clauses f))))

  ;; acc with the locs of p and its sub-patterns in front.
  (define (pattern-locs acc p)
    (let ([acc (cons (sx:at-loc p) acc)])
      (match (sx:at-node p)
        [(sx:p_con _ _ _ ps) (fold-left pattern-locs acc ps)]
        [(sx:p_nil) acc]
        [(sx:p_cons a b) (pattern-locs (pattern-locs acc a) b)]
        [(sx:p_pair a b) (pattern-locs (pattern-locs acc a) b)]
        [(sx:p_var _) acc]
        [(sx:p_wild) acc])))

  ;; The locs as a set, by loc-key.
  (define (loc-set locs)
    (let ([t (make-hashtable string-hash string=?)])
      (for-each (lambda (l) (hashtable-set! t (loc-key l) #t)) locs)
      t))

  ;; "file:line:col".
  (define (loc-key l)
    (match l
      [(sx:loc file line col) (format "~a:~a:~a" file line col)])))
