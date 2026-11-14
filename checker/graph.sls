;;; Directed graphs on the vertices 0 to n-1: SCCs and cycles.
(library (checker graph)
  (export strongly-connected cyclic-scc? find-cycle for-each-index)
  (import (chezscheme)
          (vhc std)
          (vhc match))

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
         (list-sort < (vector-ref succs v)))))
