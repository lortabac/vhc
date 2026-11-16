;;; Exhaustiveness and redundancy of match: a value that no clause
;;; matches, and the clauses that can never match. See
;;; Note [Exhaustiveness].
(library (checker exhaust)
  (export
    ;; Checking
    missing-case redundant-clauses
    ;; Building rows and families
    pattern->xpat schema-family
    ;; Printing
    pattern-prefixes example->string)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types check_schema) cs:)
          (prefix (ychr ground-types xpat) xp:))

  #| Note [Exhaustiveness]

  The input is one row per clause (an xpat, from pattern->xpat), in
  clause order, without the else. Two questions:

  - missing-case: a value that no row matches, or none;
  - redundant-clauses: the rows that can never match.

  An else is never used exactly when missing-case gives none, so it
  needs no input of its own.

  No types are needed. There are no literals and no guards, so every
  column can be enumerated. The constructors of a column (its family)
  come from any constructor in it: all of the constructors of its type,
  in schema order. The caller gives them with family-of, a function of
  the module and the name of a constructor. () and cons are the family
  of a list, pair the family of a pair: those are built in. A column
  whose constructors don't cover its family uses Maranget's default
  matrix. A variable is the same as _.

  The keys of a column must all be in one family. On a mixed column
  the code takes the family of the first key and gives a wrong answer
  (it doesn't crash). The patterns of a well-typed match can't mix, so
  the caller must skip a match whose patterns have a type error.

  missing-case is findMissing of YCHR src/YCHR/Internal/Exhaustiveness.hs,
  ported (without its column types). redundant-clauses is the
  usefulness check U_rec of L. Maranget, "Warnings for pattern
  matching", JFP 17(3), 2007, §3.1: a row is redundant when it is not
  useful against all the rows above it, the redundant ones too (they
  match nothing new, so they change nothing). Every redundant row is
  reported.

  The cost is exponential in the worst case. Our matches are small.
  The order of the rows doesn't change a usefulness answer, so
  redundant-clauses keeps the rows above in reverse.

  Internally a matrix is a list of rows, each a list of n xpats. n is
  passed along: an empty matrix still has n columns.
  |#

  #| Note [Missing example]

  The example that missing-case gives, column by column:

  - every constructor of the family is in the column: the first one, in
    schema order, that has a missing case below it;
  - some are missing: the first missing one, in schema order, with _
    for its fields;
  - no constructor in the column: _.

  So every part that is not needed is _. YCHR gives the first
  constructor of the type for the last case. We can't: we don't know
  the type.

  example->string spells a constructor with the prefix that the source
  used for its module in the same match (pattern-prefixes). The caller
  must give pattern-prefixes the same patterns that became the rows.
  Then there is always one: a constructor shows up in an example only
  in a column where the source wrote a constructor of the same family,
  so of the same module. A module imported under two prefixes gets the
  first one in source order. Generated libraries are imported with
  prefix only (spec D131), so a source name is always prefix +
  constructor.
  |#

  ;;; Families

  ;; The constructors of a list and of a pair.
  (define list-family
    (list (xp:make-xctor xp:k_nil 0) (xp:make-xctor xp:k_cons 2)))

  (define pair-family
    (list (xp:make-xctor xp:k_pair 2)))

  ;; Are a and b the same constructor?
  (define (key=? a b)
    (match a
      [(xp:k_con m c)
       (match b
         [(xp:k_con m2 c2) (and (eq? m m2) (eq? c c2))]
         [else #f])]
      [(xp:k_nil) (xp:k_nil? b)]
      [(xp:k_cons) (xp:k_cons? b)]
      [(xp:k_pair) (xp:k_pair? b)]))

  ;; Is k one of keys?
  (define (has-key? keys k)
    (exists (lambda (k2) (key=? k k2)) keys))

  ;; The family of constructor k.
  (define (family family-of k)
    (match k
      [(xp:k_con m c) (family-of m c)]
      [(xp:k_nil) list-family]
      [(xp:k_cons) list-family]
      [(xp:k_pair) pair-family]))

  ;; The family of the parsed schema sc that constructor c is in, as
  ;; xctors in schema order. family-of can be built on this.
  (define (schema-family sc c)
    (let loop ([ts (cs:schema-types sc)])
      (match ts
        [() (error 'schema-family "no such constructor" c)]
        [(cons t rest)
         (match t
           [(cs:st_opaque _ _) (loop rest)]
           [(cs:st_algebraic _ _ ctors)
            (if (exists (lambda (x) (eq? (cs:schema_ctor-name x) c)) ctors)
                (map (lambda (x)
                       (xp:make-xctor (xp:make-k_con (cs:schema-module sc)
                                                     (cs:schema_ctor-name x))
                                      (length (cs:schema_ctor-fields x))))
                     ctors)
                (loop rest))])])))

  ;;; Matrices

  (define (wilds n)
    (make-list n xp:x_wild))

  ;; The constructors at the head of the rows of m, no repeats, in row
  ;; order.
  (define (head-keys m)
    (reverse
     (fold-left (lambda (keys row)
                  (match row
                    [() (error 'head-keys "empty row")]
                    [(cons (xp:x_wild) _) keys]
                    [(cons (xp:x_con k _) _)
                     (if (has-key? keys k) keys (cons k keys))]))
                '()
                m)))

  ;; The family of keys, when keys has all of it. Else none (also for
  ;; no keys). Port of completeSignature in YCHR
  ;; src/YCHR/Internal/Exhaustiveness.hs.
  (define (complete-family family-of keys)
    (match keys
      [() none]
      [(cons k _)
       (let ([fam (family family-of k)])
         (if (for-all (lambda (c) (has-key? keys (xp:xctor-key c))) fam)
             (some fam)
             none))]))

  ;; The rows of m for constructor c: a row with c at the head gets its
  ;; fields instead, a row with _ gets a _ per field, the others are
  ;; dropped. Port of specialize in YCHR
  ;; src/YCHR/Internal/Exhaustiveness.hs.
  (define (specialize c m)
    (let ([k (xp:xctor-key c)]
          [arity (xp:xctor-arity c)])
      (fold-right (lambda (row rows)
                    (match row
                      [() (error 'specialize "empty row")]
                      [(cons (xp:x_wild) rest) (cons (append (wilds arity) rest) rows)]
                      [(cons (xp:x_con k2 args) rest)
                       (if (key=? k k2) (cons (append args rest) rows) rows)]))
                  '()
                  m)))

  ;; The rows of m with _ at the head, without it. Port of
  ;; defaultMatrix in YCHR src/YCHR/Internal/Exhaustiveness.hs.
  (define (default-matrix m)
    (fold-right (lambda (row rows)
                  (match row
                    [() (error 'default-matrix "empty row")]
                    [(cons (xp:x_wild) rest) (cons rest rows)]
                    [(cons (xp:x_con _ _) _) rows]))
                '()
                m))

  ;;; Missing case

  ;; A list of n patterns that no row of m matches, or none. Port of
  ;; findMissing in YCHR src/YCHR/Internal/Exhaustiveness.hs. See
  ;; Note [Missing example].
  (define (find-missing family-of n m)
    (cond
      [(= n 0) (if (null? m) (some '()) none)]
      [else
       (let* ([keys (head-keys m)]
              [fam (complete-family family-of keys)])
         (if fam
             (first-witness family-of n m fam)
             (let ([w (find-missing family-of (- n 1) (default-matrix m))])
               (if w
                   (some (cons (if (null? keys) xp:x_wild (missing-head family-of keys))
                               w))
                   none))))]))

  ;; The first missing case of m that starts with a constructor of fam.
  (define (first-witness family-of n m fam)
    (match fam
      [() none]
      [(cons c rest)
       (or (specialize-witness family-of n m c)
           (first-witness family-of n m rest))]))

  ;; A missing case of m that starts with c, or none. Port of
  ;; specializeWitness in YCHR src/YCHR/Internal/Exhaustiveness.hs.
  (define (specialize-witness family-of n m c)
    (let* ([arity (xp:xctor-arity c)]
           [w (find-missing family-of (+ arity (- n 1)) (specialize c m))])
      (if w
          (some (cons (xp:make-x_con (xp:xctor-key c) (list-head w arity))
                      (list-tail w arity)))
          none)))

  ;; The first constructor of the family of keys that is not in keys,
  ;; with _ fields. keys is not empty. Port of missingHead in YCHR
  ;; src/YCHR/Internal/Exhaustiveness.hs.
  (define (missing-head family-of keys)
    (let ([c (find (lambda (c) (not (has-key? keys (xp:xctor-key c))))
                   (family family-of (car keys)))])
      (if c
          (xp:make-x_con (xp:xctor-key c) (wilds (xp:xctor-arity c)))
          (error 'missing-head "no missing constructor"))))

  ;; A value that no row matches, as a pattern, or none when the rows
  ;; cover every value. rows: one xpat per clause, in order.
  ;; family-of: the family of a schema constructor, from its module and
  ;; name (see schema-family). See Note [Missing example].
  (define (missing-case family-of rows)
    (let ([w (find-missing family-of 1 (map (lambda (p) (list p)) rows))])
      (if w (some (car w)) none)))

  ;;; Redundant clauses

  ;; Is there a value that q (a list of n patterns) matches and no row
  ;; of m matches? Maranget 2007, "Warnings for pattern matching", §3.1,
  ;; U_rec.
  (define (useful? family-of n m q)
    (cond
      [(= n 0) (null? m)]
      [else
       (match (car q)
         [(xp:x_con k args)
          (let ([c (find (lambda (c) (key=? (xp:xctor-key c) k)) (family family-of k))])
            (if c
                (useful? family-of (+ (xp:xctor-arity c) (- n 1)) (specialize c m)
                         (append args (cdr q)))
                (error 'useful? "constructor not in its family" k)))]
         [(xp:x_wild)
          (let ([fam (complete-family family-of (head-keys m))])
            (if fam
                (exists (lambda (c)
                          (let ([arity (xp:xctor-arity c)])
                            (useful? family-of (+ arity (- n 1)) (specialize c m)
                                     (append (wilds arity) (cdr q)))))
                        fam)
                (useful? family-of (- n 1) (default-matrix m) (cdr q))))])]))

  ;; The indexes (from 0, ascending) of the rows that can never match:
  ;; the rows above them cover them. rows and family-of as for
  ;; missing-case.
  (define (redundant-clauses family-of rows)
    (let loop ([rows rows] [above '()] [i 0] [dead '()])
      (match rows
        [() (reverse dead)]
        [(cons p rest)
         (loop rest
               (cons (list p) above)
               (+ i 1)
               (if (useful? family-of 1 above (list p)) dead (cons i dead)))])))

  ;;; From the source

  ;; The row of the pattern p (an at(pat)).
  (define (pattern->xpat p)
    (match (sx:at-node p)
      [(sx:p_con _ m c ps) (xp:make-x_con (xp:make-k_con m c) (map pattern->xpat ps))]
      [(sx:p_nil) (xp:make-x_con xp:k_nil '())]
      [(sx:p_cons a b)
       (xp:make-x_con xp:k_cons (list (pattern->xpat a) (pattern->xpat b)))]
      [(sx:p_pair a b)
       (xp:make-x_con xp:k_pair (list (pattern->xpat a) (pattern->xpat b)))]
      [(sx:p_var _) xp:x_wild]
      [(sx:p_wild) xp:x_wild]))

  ;; The prefix of each module that the patterns ps (at(pat)s, nested
  ;; ones too) use, as a list of module and prefix: core:app gives
  ;; core and "core:". The first use wins. See Note [Missing example].
  (define (pattern-prefixes ps)
    (reverse (fold-left add-prefixes '() ps)))

  ;; acc is in reverse.

  (define (add-prefixes acc p)
    (match (sx:at-node p)
      [(sx:p_con name m c ps)
       (fold-left add-prefixes
                  (if (assq m acc) acc (cons (pair m (name-prefix name c)) acc))
                  ps)]
      [(sx:p_nil) acc]
      [(sx:p_cons a b) (add-prefixes (add-prefixes acc a) b)]
      [(sx:p_pair a b) (add-prefixes (add-prefixes acc a) b)]
      [(sx:p_var _) acc]
      [(sx:p_wild) acc]))

  ;; name without c at its end: (name-prefix 'core:app 'app) is "core:".
  (define (name-prefix name c)
    (let* ([s (symbol->string name)]
           [n (- (string-length s) (string-length (symbol->string c)))])
      (if (and (>= n 0) (string=? (substring s n (string-length s)) (symbol->string c)))
          (substring s 0 n)
          (error 'name-prefix "name does not end with its constructor" name c))))

  ;;; Printing

  ;; The example p as the source would write it, with prefixes from
  ;; pattern-prefixes: (core:app (core:ref _ _) _). A nullary
  ;; constructor is in parens: (sh:dot). (), cons and pair have no
  ;; prefix.
  (define (example->string prefixes p)
    (call-with-string-output-port
     (lambda (port) (put-example! port prefixes p))))

  (define (put-example! port prefixes p)
    (match p
      [(xp:x_wild) (put-string port "_")]
      [(xp:x_con k args)
       (put-string port "(")
       (put-string port (key-name prefixes k))
       (for-each (lambda (a)
                   (put-string port " ")
                   (put-example! port prefixes a))
                 args)
       (put-string port ")")]))

  ;; The name of k in an example. () is the empty name.
  (define (key-name prefixes k)
    (match k
      [(xp:k_con m c)
       (let ([p (assq m prefixes)])
         (if p
             (string-append (snd p) (symbol->string c))
             (error 'key-name "no prefix for module" m)))]
      [(xp:k_nil) ""]
      [(xp:k_cons) "cons"]
      [(xp:k_pair) "pair"])))
