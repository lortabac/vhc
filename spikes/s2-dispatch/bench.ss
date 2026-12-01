;;; Times the loops of spike S2 (S06.T01a, T01b), in the selftest.ss pattern
;;; of spikes/m2-bench. One process per variant file: run.sh starts
;;; it once per (group, variant, runtime root).
;;;
;;;   bench.ss GROUP VARIANT RT LIB.so MOD.so
;;;     GROUP    dispatch, force (also gives the slot rows) or calls
;;;              (the call, link, pap and alias rows)
;;;     VARIANT  the variant of MOD.so: eqchain (the baseline),
;;;              recchain, tagtab, ...; base (the baseline), noforce,
;;;              ..., cell-same, value, ... (README.md, "Rows")
;;;     RT       2 or 3: the runtime root's level, for the force and
;;;              slot tags (the dispatch and calls rows are all rtl2)
;;;     LIB.so   S2Lib (or its variant), compiled against the root
;;;     MOD.so   S2Dispatch, S2Force or S2Calls, baseline or variant
;;; Rows: see README.md. Each with -bytes, -gc and -gc-count. The
;;; random lists are built by their CAF in the warm-up round.
;;; Env:
;;;   M2_N      iterations per loop (default 3*10^7), a multiple of
;;;             the pattern period (200)
;;;   M2_RUNS   counted rounds (default 5)
;;;   M2_WRONG  1: the first row expects a value off by one (a
;;;             negative test)
;;; Exit 0 ok. 1 wrong result, or a loop raised. 2 bad setup or any
;;; other error.
(load (string-append (or (getenv "M2_BENCH") ".") "/harness.ss"))
(import (m2-bench harness))

;;; Expected values

;; As kernels/src/s2/decls.sls: change both.
(define period 200)
(define random-length (expt 2 20))
(define random-seeds
  '(("pat5r" . 12345) ("pat5rl" . 23456) ("pat20r" . 34567) ("pat20rl" . 45678)))

;; The value of key (a string) in alist, or #f.
(define (string-ref-alist key alist)
  (let ([p (assp (lambda (k) (string=? k key)) alist)])
    (and p (cdr p))))

(define (string-member? s xs) (and (memp (lambda (x) (string=? x s)) xs) #t))

;; The con index (0-based) of element i of a static pattern of kind
;; ("u" uniform, "f" 90% first con, "l" 90% last con) over k cons.
(define (pattern-con kind k i)
  (cond
    [(string=? kind "u") (mod i k)]
    [(string=? kind "f") (if (< (mod i 10) 9) 0 (+ 1 (mod (div i 10) (- k 1))))]
    [else (if (< (mod i 10) 9) (- k 1) (mod (div i 10) (- k 1)))]))

;; What a dispatch loop adds over one period: con j adds j + 1.
(define (period-sum kind k)
  (let loop ([i 0] [s 0])
    (if (= i period) s (loop (+ i 1) (+ s 1 (pattern-con kind k i))))))

;; The con index of seed s in a random list of kind "r" (s rem k) or
;; "rl" (the last con unless s rem 10 = 9, then (s quot 10) rem (k - 1)).
(define (random-con kind k s)
  (cond
    [(string=? kind "r") (mod s k)]
    [(< (mod s 10) 9) (- k 1)]
    [else (mod (div s 10) (- k 1))]))

;; The weights (con + 1) of a random list, head first. S2Lib's mkP
;; makes draw 1 first and prepends: the head is the last draw.
(define (random-weights pat kind k)
  (let ([v (make-vector random-length 0)])
    (let loop ([j 1] [s (string-ref-alist pat random-seeds)])
      (if (> j random-length)
          v
          (let ([s1 (mod (* s 48271) 2147483647)])
            (vector-set! v (- random-length j) (+ 1 (random-con kind k s1)))
            (loop (+ j 1) s1))))))

;; What n steps over a random list add: it starts again from the head
;; at its end.
(define (random-sum pat kind k n)
  (let* ([v (random-weights pat kind k)]
         [prefix (lambda (m)
                   (let loop ([i 0] [acc 0])
                     (if (= i m) acc (loop (+ i 1) (+ acc (vector-ref v i))))))])
    (+ (* (quotient n random-length) (prefix random-length))
       (prefix (remainder n random-length)))))

;;; Kernels

;; A dispatch kernel: tag parts, the loop's name part, the S2Lib list,
;; the pattern kind ("u", "f", "l", "r", "rl", or "floor": no
;; dispatch, adds 1 per step) and the con count.
(define-record-type dk (fields tag-k tag-pattern name pat kind k))

(define dispatch-kernels
  (list (make-dk "K2" "uniform" "K2u" "pat2u" "u" 2)
        (make-dk "K5" "uniform" "K5u" "pat5u" "u" 5)
        (make-dk "K5" "skewfirst" "K5f" "pat5f" "f" 5)
        (make-dk "K5" "skewlast" "K5l" "pat5l" "l" 5)
        (make-dk "K5" "random" "K5r" "pat5r" "r" 5)
        (make-dk "K5" "randomlast" "K5rl" "pat5rl" "rl" 5)
        (make-dk "K20" "uniform" "K20u" "pat20u" "u" 20)
        (make-dk "K20" "skewfirst" "K20f" "pat20f" "f" 20)
        (make-dk "K20" "skewlast" "K20l" "pat20l" "l" 20)
        (make-dk "K20" "random" "K20r" "pat20r" "r" 20)
        (make-dk "K20" "randomlast" "K20rl" "pat20rl" "rl" 20)
        (make-dk "M5" "uniform" "M5u" "patM5u" "u" 5)
        (make-dk "floor" "uniform" "floor" "pat20u" "floor" 20)))

(define pattern-notes
  '(("uniform" . "con i mod K") ("skewfirst" . "90% first con")
    ("skewlast" . "90% last con")
    ("random" . "random con, 2^20 elements")
    ("randomlast" . "90% last con, else random, 2^20 elements")))

(define (dk-expected d n)
  (let ([kind (dk-kind d)])
    (cond
      [(string=? kind "floor") n]
      [(string-member? kind '("r" "rl")) (random-sum (dk-pat d) kind (dk-k d) n)]
      [else (* (quotient n period) (period-sum kind (dk-k d)))])))

;; The variants whose K = 20 parts are trees: only those rows.
(define tree-variants
  '("tagtab-tree" "eqht-tree" "rtdtag-tree" "tagfield-tree" "parenttree"))

(define (dispatch-rows variant)
  (if (string-member? variant tree-variants)
      (filter (lambda (d) (string-member? (dk-tag-k d) '("K20" "floor")))
              dispatch-kernels)
      dispatch-kernels))

;; The alloc rows: (tag kernel, loop name part, note). Only in the
;; processes of these variants (the layouts), with these names.
(define alloc-kernels
  '(("con1" "Alloc1" "per step: an A2 (one field) built and passed to keep1")
    ("con2" "Alloc2" "per step: a Q1 (two fields) built and passed to keep2")))
(define alloc-variants '(("eqchain" . "base") ("tagfield" . "tagfield")))

;; A force or slot kernel: group, tag kernel, loop name part, and the
;; variant name of the baseline.
(define-record-type fk (fields group tag-k name base))

(define force-kernels
  (list (make-fk "force" "value" "Value" "whnf")
        (make-fk "force" "evald-thunk" "Evald" "whnf")
        (make-fk "force" "cheap-thunk" "Cheap" "thunk")
        (make-fk "force" "field-wb" "Fieldwb" "wb")
        (make-fk "force" "field-wb-thunk" "FieldwbT" "wb")
        (make-fk "slot" "thunk1" "Slot1" "base")
        (make-fk "slot" "thunk3" "Slot3" "base")
        (make-fk "slot" "thunk8" "Slot8" "base")))

(define force-notes
  '(("Value" . "whnf on a fixnum, per step")
    ("Evald" . "whnf on an evaluated thunk, per step")
    ("Cheap" . "a thunk1 of add1 built and forced, per step")
    ("Fieldwb" . "lazy field read and forced, it holds a value")
    ("FieldwbT" . "fresh Box of an evaluated thunk, field forced, per step")
    ("Slot1" . "thunk1 built and forced, code reads no slot")
    ("Slot3" . "thunk3 built and forced, code reads and clears 2 slots")
    ("Slot8" . "thunk8 built and forced, code reads and clears 7 slots")))

;; The force variant files: which loops each changes. base: all.
(define force-variants
  '(("noforce" "Value") ("direct" "Cheap") ("alloc-only" "Cheap")
    ("plain" "Fieldwb" "FieldwbT") ("whnf" "Fieldwb" "FieldwbT")
    ("unsafe" "Slot3" "Slot8")))

;; A calls kernel: group and tag kernel, the variant name of the
;; baseline, the loop's name part, and the step: each adds c + d*n to
;; acc for n = N ... 1 (c #f: Link, see link-expected).
(define-record-type ck (fields group tag-k base name c d))

(define call-kernels
  (list (make-ck "call" "apply1" "exact" "Ap1" 1 0)
        (make-ck "call" "apply1" "direct" "Ap1d" 1 0)
        (make-ck "call" "apply1" "under" "Ap1u" 1 1)
        (make-ck "call" "apply1" "under-wrapper" "Ap1w" 1 1)
        (make-ck "call" "apply2" "exact" "Ap2" 1 1)
        (make-ck "call" "apply2" "direct" "Ap2d" 1 1)
        (make-ck "call" "apply2" "over" "Ap2o" 1 1)
        (make-ck "call" "apply3" "exact" "Ap3" 1 1)
        (make-ck "call" "apply4" "exact" "Ap4" 1 1)
        (make-ck "call" "applyfn" "exact" "Apf" 1 1)
        (make-ck "call" "applyfn" "direct" "Apfd" 1 1)
        (make-ck "call" "applyfn" "over" "Apfo" 1 1)
        (make-ck "call" "applyfn" "under" "Apfu" 1 1)
        (make-ck "link" "addc" "cell-other" "Link" #f #f)
        (make-ck "pap" "imported" "thunk" "PapI" 2 2)
        (make-ck "pap" "own" "value" "PapO" 2 2)
        (make-ck "pap" "map" "thunk" "PapM" 9 3)
        (make-ck "alias" "inc" "caf" "Alias" 1 0)
        (make-ck "alias" "prim" "caf" "AliasP" 1 0)))

(define call-notes
  '(("Ap1" . "f (I# acc), f = add1 unknown: eval + apply1, exact")
    ("Ap1d" . "add1 (I# acc): a known call")
    ("Ap1u" . "case f acc of g -> g n, f = add2: apply1 builds a table pap")
    ("Ap1w" . "case f acc of g -> g n 0 x7, f = add9: a wrapper pap, apply-fn")
    ("Ap2" . "f acc n, f = add2: apply2, exact")
    ("Ap2d" . "add2 acc n: a known call")
    ("Ap2o" . "f acc n, f = mk1 (arity 1): apply2, call then apply1")
    ("Ap3" . "f acc n 0, f = add3: apply3, exact")
    ("Ap4" . "f acc n 0 0, f = add4: apply4, exact")
    ("Apf" . "f acc n 0 0 0, f = add5: apply-fn, exact")
    ("Apfd" . "add5 acc n 0 0 0: a known call")
    ("Apfo" . "f acc n 0 0 0, f = mk3 (arity 3): apply-fn, call then apply")
    ("Apfu" . "case f acc n 0 0 0 of g -> g 0 0 0, f = add8: wrapper pap")
    ("Link" . "two calls of addc per step")
    ("PapI" . "let h = add2 n in twice h acc, add2 imported")
    ("PapO" . "let h = add2own n in twice h acc, add2own own: a pap value")
    ("PapM" . "sumAcc (mapI (add2 n) [1,2,3]): per step, 3 elements")
    ("Alias" . "inc acc, inc = add1 a top")
    ("AliasP" . "plusOne acc, plusOne = (+#) 1# a top")))

;; The calls variant files: which loops each changes. base: all.
(define call-variants
  '(("cell-same" "Link") ("known" "Link") ("inlined" "Link")
    ("value" "PapI" "PapM") ("direct" "Alias" "AliasP") ("eta" "Alias" "AliasP")))

;; Link: two calls of addc per step, each adds 2 (n rem 6) + 1. The
;; sum of (k rem 6) for k = 1 ... n is 15 per 6, plus the rest.
(define (link-expected n)
  (let ([q (quotient n 6)] [r (remainder n 6)])
    (+ (* 2 n) (* 4 (+ (* 15 q) (quotient (* r (+ r 1)) 2))))))

(define (ck-expected k n)
  (if (ck-c k)
      (+ (* (ck-c k) n) (* (ck-d k) (quotient (* n (+ n 1)) 2)))
      (link-expected n)))

;;; Benches

;; A row to time: make-bench's arguments.
(define-record-type spec (fields tag note expected copies))

;; The three copies of a loop, as thunks on n.
(define (copies module name n)
  (map (lambda (c)
         (let ([f (top-proc (string->symbol
                             (string-append "main:" module ".loop" name c)))])
           (lambda () (f n))))
       '("A" "B" "C")))

(define (dispatch-specs variant n)
  (append
   (map (lambda (d)
          (make-spec (string-append "s2.dispatch." (dk-tag-k d) "." (dk-tag-pattern d) "."
                                    variant)
                     (if (string=? (dk-kind d) "floor")
                         "per element: whnf of the element, no dispatch"
                         (string-append
                          "per element: K = " (number->string (dk-k d)) ", "
                          (string-ref-alist (dk-tag-pattern d) pattern-notes)))
                     (dk-expected d n)
                     (copies "S2Dispatch" (dk-name d) n)))
        (dispatch-rows variant))
   (let ([v (string-ref-alist variant alloc-variants)])
     (if v
         (map (lambda (a)
                (make-spec (string-append "s2.alloc." (car a) "." v)
                           (caddr a)
                           n
                           (copies "S2Dispatch" (cadr a) n)))
              alloc-kernels)
         '()))))

(define (force-specs variant rt n)
  (let ([changed (cond
                   [(string=? variant "base") (map fk-name force-kernels)]
                   [(string-ref-alist variant force-variants) => values]
                   [else
                    (fail 2 (string-append "bench.ss: unknown variant: " variant))])])
    (map (lambda (k)
           (make-spec (string-append "s2." (fk-group k) "." (fk-tag-k k) "."
                                     (if (string=? variant "base") (fk-base k) variant)
                                     ".rtl" (number->string rt))
                      (string-ref-alist (fk-name k) force-notes)
                      n
                      (copies "S2Force" (fk-name k) n)))
         (filter (lambda (k) (string-member? (fk-name k) changed)) force-kernels))))

(define (calls-specs variant n)
  (let ([changed (cond
                   [(string=? variant "base") (map ck-name call-kernels)]
                   [(string-ref-alist variant call-variants) => values]
                   [else
                    (fail 2 (string-append "bench.ss: unknown variant: " variant))])])
    (map (lambda (k)
           (make-spec (string-append "s2." (ck-group k) "." (ck-tag-k k) "."
                                     (if (string=? variant "base") (ck-base k) variant))
                      (string-ref-alist (ck-name k) call-notes)
                      (ck-expected k n)
                      (copies "S2Calls" (ck-name k) n)))
         (filter (lambda (k) (string-member? (ck-name k) changed)) call-kernels))))

;; The bench of spec s, its expected value plus bump.
(define (spec->bench s bump)
  (make-bench (spec-tag s) (spec-note s) (+ bump (spec-expected s)) (spec-copies s)))

(define (main args)
  (unless (= (length args) 5)
    (fail 2 "usage: bench.ss GROUP VARIANT RT LIB.so MOD.so"))
  (let* ([group (list-ref args 0)]
         [variant (list-ref args 1)]
         [rt (opaque-int "RT" (list-ref args 2))]
         [n (env-count "M2_N" 30000000)]
         [runs (env-count "M2_RUNS" 5)]
         [w (getenv "M2_WRONG")]
         [wrong? (and w (string=? w "1"))])
    (unless (memv rt '(2 3)) (fail 2 "bench.ss: RT must be 2 or 3"))
    (unless (= 0 (mod n period))
      (fail 2 (format #f "bench.ss: M2_N must be a multiple of ~a" period)))
    (load-runtime!)
    (load-so! (list-ref args 3))
    (load-so! (list-ref args 4))
    (let ([specs (cond
                     [(string=? group "dispatch") (dispatch-specs variant n)]
                     [(string=? group "force") (force-specs variant rt n)]
                     [(string=? group "calls") (calls-specs variant n)]
                     [else (fail 2 (string-append "bench.ss: unknown group: " group))])])
      (run-group (cons (spec->bench (car specs) (if wrong? 1 0))
                       (map (lambda (s) (spec->bench s 0)) (cdr specs)))
                 n runs (chez-version)))))

;; Any other error is exit 2. fail and check! exit by themselves; a
;; raise inside a timed loop is exit 1 (run-group).
(guard (c [else
           (display "bench.ss: " (current-error-port))
           (display (condition-text c) (current-error-port))
           (newline (current-error-port))
           (exit 2)])
  (main (cdr (command-line))))
