;;; Top-level groups: the SCCs of the own refs of a library's top-level
;;; forms (spec §2.3, Generalization).
(library (checker scc)
  (export
    ;; Graphs
    strongly-connected cyclic-scc? find-cycle for-each-index
    ;; Groups
    library-groups groups->lines)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (checker ast)
          (prefix (ychr ground-types sx) sx:))

  #| Note [Ported from GHC]

  strongly-connected follows GHC.Data.Graph.Directed (GHC 9.14.1):
  - Vertices are numbered in input order, and the edges of a vertex
    are sorted, with the keys that are not vertices dropped
    (graphFromEdgedVertices: sort $ mapMaybe key_vertex ks). So the
    result depends only on the input, see GHC's Note [Deterministic
    SCC].
  - The output is in dependency order: "later components depend on
    earlier ones".
  - cyclic-scc? is the test behind AcyclicSCC and CyclicSCC: one
    vertex with an edge to itself is a cycle.
  - find-cycle is findCycle, simplified: a BFS, one level at a time,
    from a root back to itself, so the cycle is a shortest one through
    the root. GHC tries "plausible roots" (fewest deps) one by one. Here
    the root is the first vertex of the SCC, which is always on a
    cycle, and the BFS stays in the SCC. Edges are sorted, so the cycle
    is deterministic too.
  Not ported: the Graph record, reachability, edge kinds, the Ord and
  Uniq variants. The SCCs come from Tarjan's algorithm, not from
  containers' scc. Tarjan pops an SCC after every SCC it reaches, so
  its pop order is already dependency order. Roots are visited in
  input order.
  |#

  ;;; Tarjan

  ;; Tarjan's state. Per vertex: succs, its edges, sorted; visited?;
  ;; index and low, set by the visit; on-stack?. out: the SCCs found so
  ;; far, last first.
  (define-record-type tarjan
    (fields succs visited? index low on-stack?
            (mutable counter) (mutable stack) (mutable out))
    (sealed #t))

  ;; Calls (f i) for each i from 0 to n-1, in order.
  (define (for-each-index n f)
    (let loop ([i 0])
      (when (< i n)
        (f i)
        (loop (+ i 1)))))

  ;; The SCCs of a graph with the vertices 0 to n-1. succs is a vector
  ;; of n lists: the vertices each one has an edge to. Edges to a number
  ;; that is not a vertex are dropped. Returns the SCCs in dependency
  ;; order (an SCC comes after every SCC it has an edge to), each one
  ;; sorted. See Note [Ported from GHC].
  (define (strongly-connected n succs)
    (let ([t (make-tarjan (normalize-succs n succs) (make-vector n #f) (make-vector n 0)
                          (make-vector n 0) (make-vector n #f) 0 '() '())])
      (for-each-index n (lambda (v)
                          (unless (vector-ref (tarjan-visited? t) v)
                            (visit! t v))))
      (reverse (tarjan-out t))))

  ;; succs with each list sorted, without repeats and without numbers
  ;; that are not vertices.
  (define (normalize-succs n succs)
    (let ([vec (make-vector n '())])
      (for-each-index n (lambda (v)
                          (vector-set! vec v (sorted-set (filter (lambda (w)
                                                                   (and (>= w 0) (< w n)))
                                                                 (vector-ref succs v))))))
      vec))

  ;; The numbers xs, sorted, without repeats.
  (define (sorted-set xs)
    (fold-right (lambda (x acc)
                  (if (and (pair? acc) (= x (car acc))) acc (cons x acc)))
                '()
                (list-sort < xs)))

  ;; Visits v and everything it reaches. Adds the SCCs that are done to
  ;; out.
  (define (visit! t v)
    (let ([i (tarjan-counter t)])
      (vector-set! (tarjan-visited? t) v #t)
      (vector-set! (tarjan-index t) v i)
      (vector-set! (tarjan-low t) v i)
      (tarjan-counter-set! t (+ i 1))
      (tarjan-stack-set! t (cons v (tarjan-stack t)))
      (vector-set! (tarjan-on-stack? t) v #t)
      (for-each (lambda (w)
                  (cond
                    [(not (vector-ref (tarjan-visited? t) w))
                     (visit! t w)
                     (lower! t v (vector-ref (tarjan-low t) w))]
                    [(vector-ref (tarjan-on-stack? t) w)
                     (lower! t v (vector-ref (tarjan-index t) w))]
                    [else (void)]))
                (vector-ref (tarjan-succs t) v))
      (when (= (vector-ref (tarjan-low t) v) i)
        (let ([scc (pop-scc! t v)])
          (tarjan-out-set! t (cons scc (tarjan-out t)))))))

  ;; Sets the low of v to k if k is lower.
  (define (lower! t v k)
    (when (< k (vector-ref (tarjan-low t) v))
      (vector-set! (tarjan-low t) v k)))

  ;; Pops the stack down to v, v included. Returns the popped vertices,
  ;; sorted.
  (define (pop-scc! t v)
    (let loop ([members '()])
      (let ([w (car (tarjan-stack t))])
        (tarjan-stack-set! t (cdr (tarjan-stack t)))
        (vector-set! (tarjan-on-stack? t) w #f)
        (if (= w v)
            (list-sort < (cons w members))
            (loop (cons w members))))))

  ;; Is scc, an SCC of the graph succs, a cycle? It is when it has two
  ;; vertices or more, or one with an edge to itself.
  (define (cyclic-scc? succs scc)
    (match scc
      [() #f]
      [(cons v rest) (or (pair? rest) (some? (memv v (vector-ref succs v))))]))

  ;; A shortest cycle through the first vertex of scc, a cyclic SCC of
  ;; the graph succs: (v0 v1 ... vk), where each vertex has an edge to
  ;; the next one, and vk to v0. Only edges inside scc count. See Note
  ;; [Ported from GHC].
  (define (find-cycle succs scc)
    (let ([root (car scc)]
          [members (make-eqv-hashtable)]
          [visited (make-eqv-hashtable)])
      (for-each (lambda (v) (hashtable-set! members v #t)) scc)
      ;; work: the steps of this level. next: those of the next level,
      ;; last first.
      (let loop ([work (cycle-steps succs root '())] [next '()])
        (match work
          [()
           (if (null? next)
               (error 'find-cycle "not a cyclic SCC" scc)
               (loop (reverse next) '()))]
          [(cons step rest)
           (let ([v (fst step)]
                 [path (snd step)])
             (cond
               [(= v root) (cons root (reverse path))]
               [(or (hashtable-contains? visited v)
                    (not (hashtable-contains? members v)))
                (loop rest next)]
               [else
                (hashtable-set! visited v #t)
                (loop rest (fold-left (lambda (acc x) (cons x acc))
                                      next
                                      (cycle-steps succs v (cons v path))))]))]))))

  ;; The BFS steps from v, one per edge, in sorted order. A step is a
  ;; vertex and the path that led to it: the vertices after the root,
  ;; last first.
  (define (cycle-steps succs v path)
    (map (lambda (w) (pair w path))
         (list-sort < (vector-ref succs v))))

  ;;; Own refs

  ;; What the walk of one top collects. self: the library name. deps:
  ;; the own names it uses, as a set. assigned: the own names that a
  ;; set! targets, as a set, shared by the whole library.
  (define-record-type uses
    (fields self deps assigned)
    (sealed #t))

  ;; Adds the own name of r, if any, to deps.
  (define (ref-uses! u r)
    (add-own! u r (uses-deps u)))

  ;; As ref-uses!, and the name goes into assigned too.
  (define (set-uses! u r)
    (ref-uses! u r)
    (add-own! u r (uses-assigned u)))

  ;; Adds the own name of r, if any, to the set names.
  (define (add-own! u r names)
    (match r
      [(sx:ref_local _) (void)]
      [(sx:ref_global origin name)
       (when (own-origin? (uses-self u) origin)
         (hashtable-set! names name #t))]))

  ;; The walks below go over every constructor that can hold an expr.
  ;; Each takes an at, or the bare node where sx.chr has no at.

  (define (top-uses! u a)
    (match (sx:at-node a)
      [(sx:top_define b) (bind-uses! u b)]
      [(sx:top_record _) (void)]
      [(sx:top_expr e) (expr-node-uses! u e)]))

  (define (expr-uses! u a)
    (expr-node-uses! u (sx:at-node a)))

  ;; The expr e, with no at: a top_expr holds one.
  (define (expr-node-uses! u e)
    (match e
      [(sx:e_var _ r) (ref-uses! u r)]
      [(sx:e_quote _) (void)]
      [(sx:e_quasiquote t) (qq-uses! u t)]
      [(sx:e_call fn args)
       (expr-uses! u fn)
       (exprs-uses! u args)]
      [(sx:e_lambda _ b) (body-uses! u b)]
      [(sx:e_case_lambda cs)
       (for-each (lambda (c) (lambda-clause-uses! u c)) cs)]
      [(sx:e_let bs b) (binds-uses! u bs b)]
      [(sx:e_let_star bs b) (binds-uses! u bs b)]
      [(sx:e_letrec bs b) (binds-uses! u bs b)]
      [(sx:e_named_let _ bs b) (binds-uses! u bs b)]
      [(sx:e_let_values bs b) (values-binds-uses! u bs b)]
      [(sx:e_let_star_values bs b) (values-binds-uses! u bs b)]
      [(sx:e_begin es) (exprs-uses! u es)]
      [(sx:e_if test then-e else-e)
       (expr-uses! u test)
       (expr-uses! u then-e)
       (expr-uses! u else-e)]
      [(sx:e_cond cs else-b)
       (for-each (lambda (c) (cond-clause-uses! u c)) cs)
       (body-uses! u (sx:at-node else-b))]
      [(sx:e_case key cs else-b)
       (expr-uses! u key)
       (for-each (lambda (c) (case-clause-uses! u c)) cs)
       (body-uses! u (sx:at-node else-b))]
      [(sx:e_when test b)
       (expr-uses! u test)
       (body-uses! u b)]
      [(sx:e_unless test b)
       (expr-uses! u test)
       (body-uses! u b)]
      [(sx:e_and args) (exprs-uses! u args)]
      [(sx:e_or args) (exprs-uses! u args)]
      [(sx:e_set _ r value)
       (set-uses! u r)
       (expr-uses! u value)]
      [(sx:e_assert test) (expr-uses! u test)]
      [(sx:e_guard _ cs else-c b)
       (for-each (lambda (c) (cond-clause-uses! u c)) cs)
       (else-clause-uses! u else-c)
       (body-uses! u b)]
      [(sx:e_parameterize bs b)
       (for-each (lambda (p) (param-bind-uses! u p)) bs)
       (body-uses! u b)]
      [(sx:e_match subject cs else-c)
       (expr-uses! u subject)
       (for-each (lambda (c) (match-clause-uses! u c)) cs)
       (else-clause-uses! u else-c)]))

  (define (exprs-uses! u es)
    (for-each (lambda (e) (expr-uses! u e)) es))

  ;; The bindings bs of a let form, then its body b.
  (define (binds-uses! u bs b)
    (for-each (lambda (x) (bind-uses! u (sx:at-node x))) bs)
    (body-uses! u b))

  (define (values-binds-uses! u bs b)
    (for-each (lambda (x)
                (match (sx:at-node x)
                  [(sx:values_bind _ value) (expr-uses! u value)]))
              bs)
    (body-uses! u b))

  (define (bind-uses! u b)
    (match b
      [(sx:bind _ value) (expr-uses! u value)]))

  (define (body-uses! u b)
    (match b
      [(sx:body defs exprs)
       (for-each (lambda (d) (bind-uses! u (sx:at-node d))) defs)
       (exprs-uses! u exprs)]))

  (define (lambda-clause-uses! u a)
    (match (sx:at-node a)
      [(sx:lambda_clause _ b) (body-uses! u b)]))

  (define (param-bind-uses! u a)
    (match (sx:at-node a)
      [(sx:param_bind param value)
       (expr-uses! u param)
       (expr-uses! u value)]))

  (define (cond-clause-uses! u a)
    (match (sx:at-node a)
      [(sx:c_test test b)
       (expr-uses! u test)
       (body-uses! u b)]
      [(sx:c_arrow test receiver)
       (expr-uses! u test)
       (expr-uses! u receiver)]))

  ;; Case keys are quoted: only the body counts.
  (define (case-clause-uses! u a)
    (match (sx:at-node a)
      [(sx:case_clause _ b) (body-uses! u b)]))

  (define (else-clause-uses! u a)
    (match (sx:at-node a)
      [(sx:no_else) (void)]
      [(sx:else_clause b) (body-uses! u b)]))

  ;; Patterns hold no refs: only the body counts.
  (define (match-clause-uses! u a)
    (match (sx:at-node a)
      [(sx:match_clause _ b) (body-uses! u b)]))

  (define (qq-uses! u a)
    (match (sx:at-node a)
      [(sx:qq_datum _) (void)]
      [(sx:qq_unquote e) (expr-uses! u e)]
      [(sx:qq_list items tail)
       (for-each (lambda (i) (qq-item-uses! u i)) items)
       (qq-uses! u tail)]))

  (define (qq-item-uses! u a)
    (match (sx:at-node a)
      [(sx:qq_elem t) (qq-uses! u t)]
      [(sx:qq_splice e) (expr-uses! u e)]))

  ;;; Groups

  ;; The groups of lib, in dependency order. See Note [Groups] in sx.chr.
  (define (library-groups lib)
    (let* ([self (sx:at-node (sx:library-name lib))]
           [tops (list->vector (sx:library-body lib))]
           [table (top-table tops)]
           [assigned (make-eq-hashtable)]
           [succs (top-succs! self tops table assigned)])
      (map (lambda (scc) (scc->group tops assigned scc))
           (strongly-connected (vector-length tops) succs))))

  ;; Own value name to the index of the top that defines it.
  (define (top-table tops)
    (let ([table (make-eq-hashtable)])
      (for-each-index (vector-length tops)
                      (lambda (i)
                        (for-each (lambda (name) (hashtable-set! table name i))
                                  (top-names (vector-ref tops i)))))
      table))

  ;; The edges of each top: the tops it uses. Fills assigned.
  (define (top-succs! self tops table assigned)
    (let ([succs (make-vector (vector-length tops) '())])
      (for-each-index (vector-length tops)
                      (lambda (i)
                        (let ([deps (top-deps! self (vector-ref tops i) table assigned)])
                          (vector-set! succs i deps))))
      succs))

  ;; The tops that the top a uses, in any order (strongly-connected
  ;; sorts them).
  (define (top-deps! self a table assigned)
    (let ([u (make-uses self (make-eq-hashtable) assigned)])
      (top-uses! u a)
      (map (lambda (name)
             (or (hashtable-lookup table name)
                 (error 'library-groups "an own ref to no top-level name" name)))
           (vector->list (hashtable-keys (uses-deps u))))))

  ;; The value names the top a defines, in source order.
  (define (top-names a)
    (match (sx:at-node a)
      [(sx:top_define b) (list (sx:at-node (sx:bind-name b)))]
      [(sx:top_record r) (record-names r)]
      [(sx:top_expr _) '()]))

  ;; The group of the tops at the indexes in scc. scc is sorted.
  (define (scc->group tops assigned scc)
    (let ([members (map (lambda (i) (vector-ref tops i)) scc)])
      (sx:make-group members
                     (filter (lambda (name) (hashtable-contains? assigned name))
                             (fold-right (lambda (a acc) (append (top-names a) acc))
                                         '()
                                         members)))))

  ;;; Dump

  ;; One line per group, for --dump-groups and the goldens:
  ;; (group f g), (group (record point)), (group (expr LINE COL)), and
  ;; (set! NAME ...) at the end when the group has assigned names.
  (define (groups->lines groups)
    (map group->line groups))

  (define (group->line g)
    (call-with-string-output-port
     (lambda (port)
       (display "(group" port)
       (for-each (lambda (a) (display " " port) (display (top->string a) port))
                 (sx:group-tops g))
       (let ([names (sx:group-assigned g)])
         (when (pair? names)
           (display " (set!" port)
           (for-each (lambda (name) (display (format " ~s" name) port)) names)
           (display ")" port)))
       (display ")" port))))

  ;; A define is its name, a record (record NAME), an expression
  ;; (expr LINE COL).
  (define (top->string a)
    (match (sx:at-node a)
      [(sx:top_define b) (format "~s" (sx:at-node (sx:bind-name b)))]
      [(sx:top_record r) (format "(record ~s)" (sx:at-node (sx:record_def-name r)))]
      [(sx:top_expr _)
       (let ([l (sx:at-loc a)])
         (format "(expr ~s ~s)" (sx:loc-line l) (sx:loc-col l)))])))
