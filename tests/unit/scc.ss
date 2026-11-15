;;; Tests for (checker graph) and (checker scc): Tarjan on raw graphs,
;;; top-level groups and their dump.
(import (chezscheme) (tests harness) (tests unit-util) (tests front-end)
        (vhc std)
        (checker graph)
        (checker scc)
        (prefix (ychr ground-types sx) sx:))

;;; strongly-connected

(define (sccs n succs) (strongly-connected n (list->vector succs)))

(check-equal! "no vertices" '() (sccs 0 '()))
(check-equal! "no edges: input order" '((0) (1) (2)) (sccs 3 '(() () ())))
(check-equal! "a chain" '((2) (1) (0)) (sccs 3 '((1) (2) ())))
(check-equal! "a 3-cycle" '((0 1 2)) (sccs 3 '((1) (2) (0))))
(check-equal! "a self-loop" '((0)) (sccs 1 '((0))))
(check-equal! "a diamond" '((3) (1) (2) (0)) (sccs 4 '((1 2) (3) (3) ())))
(check-equal! "unknown vertices are dropped" '((1) (0)) (sccs 2 '((5 -1 1) ())))
(check-equal! "edges are sorted" '((1) (2) (0)) (sccs 3 '((2 1 2) () ())))
(check-equal! "a cycle with a tail, sorted" '((3) (0 1 2) (4))
              (sccs 5 '((2 3) (0) (1) () (1))))
(check-equal! "two cycles, one uses the other" '((2 3) (0 1))
              (sccs 4 '((1) (0 2) (3) (2))))

;;; cyclic-scc? and find-cycle

(define (cyclic? succs scc) (cyclic-scc? (list->vector succs) scc))
(define (cycle succs scc) (find-cycle (list->vector succs) scc))

(check! "one vertex is not a cycle" (not (cyclic? '(()) '(0))))
(check! "a self-loop is a cycle" (cyclic? '((0)) '(0)))
(check! "two vertices are a cycle" (cyclic? '((1) (0)) '(0 1)))
(check-equal! "find-cycle: a self-loop" '(0) (cycle '((0)) '(0)))
(check-equal! "find-cycle: two" '(0 1) (cycle '((1) (0)) '(0 1)))
(check-equal! "find-cycle: a shortest one through the first"
              '(0 3) (cycle '((1 3) (2) (0) (0)) '(0 1 2 3)))
(check-equal! "find-cycle: edges out of the SCC are skipped"
              '(1 2) (cycle '(() (0 2) (1)) '(1 2)))
(check-equal! "find-cycle: sorted edges, so the smallest first"
              '(0 1 3) (cycle '((2 1) (3) (3) (0)) '(0 1 2 3)))

;;; Groups

(define imports
  "(chezscheme) (vhc std) (vhc match) (prefix (ychr ground-types shapes) sh:)")

;; The library (t) with body. The body starts at line 2, col 1. It
;; must give no diags.
(define (lib-of body)
  (let ([text (string-append "(library (t) (export) (import " imports ")\n" body ")")])
    (let-values ([(lib diags) (ast-of text)])
      (unless (and lib (null? diags))
        (error 'lib-of "diags" (diag-lines diags)))
      lib)))

;; The group lines of body.
(define (groups-of body)
  (groups->lines (library-groups (lib-of body))))

(check-equal! "a forward ref"
              '("(group f)" "(group g)")
              (groups-of "(define (g) (f))\n(define (f) 1)"))

(check-equal! "mutual recursion"
              '("(group ev? od?)")
              (groups-of (string-append
                          "(define (ev? n) (if (= n 0) #t (od? (- n 1))))\n"
                          "(define (od? n) (if (= n 0) #f (ev? (- n 1))))")))

(check-equal! "a 3-cycle with a tail"
              '("(group e)" "(group a b c)" "(group d)")
              (groups-of (string-append "(define (d) (a))\n(define (a) (b))\n"
                                        "(define (b) (c))\n(define (c) (a) (e))\n"
                                        "(define (e) 1)")))

(check-equal! "self-recursion"
              '("(group spin)")
              (groups-of "(define (spin n) (spin n))"))

(check-equal! "an unused define keeps its place"
              '("(group a)" "(group b)" "(group c)")
              (groups-of "(define a 1)\n(define b 2)\n(define c 3)"))

;; Each user of f is before f, so a wrong edge would put f first.
(for-each
 (lambda (c)
   (check-equal! (string-append "shadowed by " (car c))
                 '("(group g)" "(group f)")
                 (groups-of (string-append (cdr c) "\n(define (f) 1)"))))
 '(("a parameter" . "(define (g f) (f))")
   ("let" . "(define (g) (let ([f 1]) f))")
   ("let*" . "(define (g) (let* ([f 1]) f))")
   ("letrec" . "(define (g) (letrec ([f (lambda () 1)]) (f)))")
   ("named let" . "(define (g) (let f ([i 0]) (f i)))")
   ("let-values" . "(define (g) (let-values ([(f) (values 1)]) f))")
   ("a rest parameter" . "(define (g . f) f)")
   ("an internal define" . "(define (g) (define (f) 2) (f))")
   ("a match pattern" . "(define (g x) (match x [(cons f _) f] [() 0]))")
   ("the guard variable" . "(define (g) (guard (f [#t f]) 1))")))

;;; set!

(check-equal! "set! from another define"
              '("(group acc (set! acc))" "(group push!)")
              (groups-of "(define acc '())\n(define (push! x) (set! acc (cons x acc)))"))

(check-equal! "set! from a top-level expression"
              '("(group n (set! n))" "(group (expr 3 1))")
              (groups-of "(define n 0)\n(set! n 1)"))

(check-equal! "set! of a local is not marked"
              '("(group f)")
              (groups-of "(define (f x) (set! x 1) x)"))

(check-equal! "set! of itself"
              '("(group f (set! f))")
              (groups-of "(define (f) (set! f 1))"))

(check-equal! "set! marks in definition order"
              '("(group a b (set! a b))")
              (groups-of (string-append "(define (a) (set! b 1) (b))\n"
                                        "(define (b) (set! a 1) (a))")))

;;; Records and top-level expressions

(check-equal! "users of a record come after it"
              '("(group (record p))" "(group u1)" "(group u2)" "(group u3)"
                "(group u4)")
              (groups-of (string-append "(define (u1) (make-p 1 2))\n"
                                        "(define (u2 x) (p? x))\n"
                                        "(define (u3 x) (p-x x))\n"
                                        "(define (u4 x) (p-y-set! x 2))\n"
                                        "(define-record-type p (fields x (mutable y)))")))

(check-equal! "a record with no users"
              '("(group (record p))")
              (groups-of "(define-record-type p (fields x))"))

(check-equal! "a top-level expression comes after what it uses"
              '("(group f)" "(group (expr 2 1))")
              (groups-of "(display (f))\n(define (f) 1)"))

;;; Every constructor

;; uses-all uses v1 ... vN, one in each place that can hold an expr.
;; List slots hold two or more, so a walk that skips all but the first
;; is caught. They are defined after uses-all, so each one is a group
;; before it only if the walk finds it. vq is quoted: not a use.
(define uses-all
  (string-append
   "(define (uses-all x)\n"
   "  (define inner v1)\n"
   "  (define inner2 v56)\n"
   "  `(,v2 ,@v3 (,v4) . ,v5)\n"
   "  (v6 v7 v57)\n"
   "  (lambda () v8)\n"
   "  (let ([cl (case-lambda [() v9] [(y) v58])]) cl)\n"
   "  (let ([a v10] [b v59]) v11)\n"
   "  (let* ([a v12] [b v60]) v13)\n"
   "  (letrec ([a v14] [b v61]) v15)\n"
   "  (let lp ([a v16] [b v62]) v17)\n"
   "  (let-values ([(a) v18] [(b) v63]) v19)\n"
   "  (let*-values ([(a) v20] [(b) v64]) v21)\n"
   "  (begin v22 v65)\n"
   "  (if v23 v24 v25)\n"
   "  (cond [v26 v27] [v28 => v29] [else v30])\n"
   "  (case v31 [(1) v32] [(2) v66] [else v33])\n"
   "  (when v34 v35 v67)\n"
   "  (unless v36 v37)\n"
   "  (and v38 v68)\n"
   "  (or v39 v69)\n"
   "  (set! x v40)\n"
   "  (assert v41)\n"
   "  (guard (e [v42 v43] [v44 => v45] [else v46]) v47)\n"
   "  (parameterize ([v48 v49] [v70 v71]) v50)\n"
   "  (match v51 [(sh:dot) v52] [else v53])\n"
   "  (match x [() v54] [(cons a b) v55])\n"
   "  'vq)\n"))

(define n-uses 71)

;; 1 ... n-uses.
(define v-numbers (map (lambda (i) (+ i 1)) (iota n-uses)))

;; (define v1 1) ... (define vN 1), one per line.
(define v-defines
  (apply string-append
         (map (lambda (i) (format "(define v~a 1)\n" i)) v-numbers)))

(check-equal! "the walk sees every constructor"
              (append (map (lambda (i) (format "(group v~a)" i)) v-numbers)
                      '("(group uses-all)" "(group vq)"))
              (groups-of (string-append uses-all v-defines "(define vq 1)")))

;;; The terms

(let* ([lib (lib-of "(define (g) (f))\n(define (f) 1)\n(set! f 2)")]
       [body (sx:library-body lib)]
       [groups (library-groups lib)])
  (check! "tops are the library's own terms"
          (and (eq? (car (sx:group-tops (car groups))) (cadr body))
               (eq? (car (sx:group-tops (cadr groups))) (car body))))
  (check-equal! "assigned" '((f) () ()) (map sx:group-assigned groups)))

;; The set! locals of each group of body, as (line . col) pairs.
(define (set-locals-of body)
  (map (lambda (g)
         (map (lambda (l) (cons (sx:loc-line l) (sx:loc-col l)))
              (sx:group-set_locals g)))
       (library-groups (lib-of body))))

(check-equal! "set_locals: a parameter" '(((2 . 12)))
              (set-locals-of "(define (f x) (set! x 1) x)"))
(check-equal! "set_locals: in a lambda in a let" '(((2 . 20)))
              (set-locals-of "(define (f) (let ([n 0]) (lambda () (set! n 1))))"))
(check-equal! "set_locals: a top-level set!" '((() ()) ((n) ()))
              (let ([lib (lib-of "(define n 0)\n(define (f) (set! n 1))")])
                (list (map sx:group-set_locals (library-groups lib))
                      (map sx:group-assigned (library-groups lib)))))

;;; Goldens

;; Each golden: a source and its .groups file. forms.sls is a checker
;; fixture.
(define goldens
  (list (pair "tests/unit/data/groups/basic.sls" "tests/unit/data/groups/basic.groups")
        (pair "tests/checker/pass/forms.sls" "tests/unit/data/groups/pass-forms.groups")))

(for-each
 (lambda (g)
   (let-values ([(lib diags) (front-end (fst g))])
     (check-equal! (string-append (fst g) ": no diags") '() (diag-lines diags))
     (when lib
       (check-equal! (string-append (fst g) ": groups") (slurp (snd g))
                     (apply string-append
                            (map (lambda (l) (string-append l "\n"))
                                 (groups->lines (library-groups lib))))))))
 goldens)
