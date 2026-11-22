;;; Micro-benchmarks for the Chez pin (P/S07.T01).
;;;
;;; Run: scheme -q --optimize-level 3 --script micro.ss
;;; (micro.sh does it.) Prints TSV rows, tab separated:
;;;   tag chez value min max unit runs note
;;; Writes nothing: the library is compiled in memory by load.
;;; Environment, for development only (the reference run uses the
;;; defaults): MICRO_N iterations per loop (default 10^8), MICRO_RUNS
;;; counted rounds (default 5).
;;; Exit 1: a loop or a size gave a wrong result. Exit 2: bad setup.
;;; Numbers are sandbox numbers, relative only (D117). See README.md,
;;; "Micro-benchmarks".

;;; The rows in library style: predicates and accessors are inlined, as
;;; in generated code (spec §8.1).
(library (chez-pin micro)
  ;; main runs the micro.* rows. The others are for the compat section
  ;; at the end of this file, which is top-level code.
  (export main
          make-bench run-group iterations rounds opaque-k chez-version)
  (import (chezscheme))

  ;;; Setup

  ;; Print msg on stderr and exit with code.
  (define (fail code msg)
    (display msg (current-error-port))
    (newline (current-error-port))
    (exit code))

  (define (env-count name default)
    (let ([s (getenv name)])
      (if s
          (let ([n (string->number s)])
            (if (and n (fixnum? n) (fx> n 0))
                n
                (fail 2 (format #f "micro: bad ~a: ~a" name s))))
          default)))

  ;; Iterations per timed loop.
  (define (iterations) (env-count "MICRO_N" 100000000))

  ;; Counted rounds, after one warm-up round.
  (define (rounds) (env-count "MICRO_RUNS" 5))

  ;; A small fixnum the compiler cannot know (1 under --script).
  (define (opaque-k) (length (command-line)))

  ;; "a.b.c", for the chez column.
  (define (chez-version)
    (call-with-values scheme-version-number
      (lambda (a b c) (format #f "~a.~a.~a" a b c))))

  ;;; Output

  ;; A non-negative exact number with 3 decimals.
  (define (fixed3 x)
    (let* ([m (exact (round (* x 1000)))]
           [r (remainder m 1000)])
      (string-append (number->string (quotient m 1000))
                     (cond [(< r 10) ".00"] [(< r 100) ".0"] [else "."])
                     (number->string r))))

  ;; A count: an integer as it is, a half (even median) with 3 decimals.
  (define (show-count x)
    (if (integer? x) (number->string x) (fixed3 x)))

  (define (print-row tag chez value lo hi unit runs note)
    (for-each (lambda (s) (display s) (display "\t"))
              (list tag chez value lo hi unit (number->string runs)))
    (display note)
    (newline))

  ;;; Timing

  ;; A timed loop. copies is a list of thunks, identical loops at
  ;; different places in the code; each returns the loop's acc, which
  ;; must equal expected. unit is "ns" (per iteration) or "s" (per 10^8
  ;; iterations). gc? adds the -gc and -gc-count rows.
  (define-record-type bench
    (fields tag unit note expected copies gc?)
    (sealed #t))

  ;; One timed run: elapsed, GC real time (both ns) and GC count.
  (define-record-type sample
    (fields ns gc-ns gc-count)
    (sealed #t))

  (define (time->ns t)
    (+ (* (time-second t) 1000000000) (time-nanosecond t)))

  (define (now-ns) (time->ns (current-time 'time-monotonic)))

  ;; One timed run of copy run of b. A wrong acc exits 1.
  (define (time-one b run)
    (collect)
    (let* ([s0 (statistics)]
           [t0 (now-ns)]
           [acc (run)]
           [t1 (now-ns)]
           [d (sstats-difference (statistics) s0)])
      (unless (= acc (bench-expected b))
        (fail 1 (format #f "micro: ~a: got ~a, expected ~a"
                        (bench-tag b) acc (bench-expected b))))
      (make-sample (- t1 t0) (time->ns (sstats-gc-real d)) (sstats-gc-count d))))

  (define (median xs)
    (let* ([v (list->vector (sort < xs))]
           [len (vector-length v)]
           [mid (quotient len 2)])
      (if (odd? len)
          (vector-ref v mid)
          (/ (+ (vector-ref v (- mid 1)) (vector-ref v mid)) 2))))

  (define (smallest xs) (fold-left min (car xs) (cdr xs)))

  (define (largest xs) (fold-left max (car xs) (cdr xs)))

  ;; (bench-index . thunk) for every copy of every bench, copy-major:
  ;; copy 1 of each bench, then copy 2, ... So drift is spread.
  (define (run-order benches)
    (let loop ([j 0] [acc '()])
      (let ([step (let inner ([bs benches] [i 0] [acc2 '()])
                    (cond
                      [(null? bs) (reverse acc2)]
                      [(< j (length (bench-copies (car bs))))
                       (inner (cdr bs) (+ i 1)
                              (cons (cons i (list-ref (bench-copies (car bs)) j))
                                    acc2))]
                      [else (inner (cdr bs) (+ i 1) acc2)]))])
        (if (null? step)
            acc
            (loop (+ j 1) (append acc step))))))

  ;; Runs every copy of the benches of a group in turn: one warm-up
  ;; round, then runs counted rounds. Prints the rows: the median, min
  ;; and max over all copies and counted rounds. n is the iteration
  ;; count of every loop.
  (define (run-group benches n runs chez)
    (let ([order (run-order benches)]
          [samples (make-vector (length benches) '())])
      (define (one-round counted?)
        (for-each
         (lambda (p)
           (let ([s (time-one (list-ref benches (car p)) (cdr p))])
             (when counted?
               (vector-set! samples (car p)
                            (cons s (vector-ref samples (car p)))))))
         order))
      (define (row show tag unit note runs xs)
        (print-row tag chez (show (median xs)) (show (smallest xs))
                   (show (largest xs)) unit runs note))
      (one-round #f)
      (let loop ([r 0])
        (when (< r runs)
          (one-round #t)
          (loop (+ r 1))))
      (let loop ([bs benches] [j 0])
        (unless (null? bs)
          (let* ([b (car bs)]
                 [ss (vector-ref samples j)]
                 [count (length ss)]
                 [per (if (string=? (bench-unit b) "ns")
                          (lambda (ns) (/ ns n))
                          (lambda (ns) (/ ns (* 10 n))))]) ; s per 10^8
            (row fixed3 (bench-tag b) (bench-unit b) (bench-note b) count
                 (map (lambda (s) (per (sample-ns s))) ss))
            (when (bench-gc? b)
              (row fixed3 (string-append (bench-tag b) "-gc") "ns"
                   "GC real time per iteration, part of the row above"
                   count (map (lambda (s) (/ (sample-gc-ns s) n)) ss))
              (row show-count (string-append (bench-tag b) "-gc-count") "count"
                   "collections per run" count
                   (map sample-gc-count ss))))
          (loop (cdr bs) (fx+ j 1))))))

  ;;; The objects (§8.2, §8.10)

  ;; As spikes/feasibility/ss/rt.sls: one record type per free-variable
  ;; count, common parent thunk. code: procedure, blackhole or #f.
  (define-record-type thunk
    (fields (mutable code) (mutable s1))
    (nongenerative chez-pin:thunk))

  (define-record-type thunk1
    (parent thunk)
    (nongenerative chez-pin:thunk1)
    (sealed #t))

  (define-record-type thunk2
    (parent thunk)
    (fields (mutable s2))
    (nongenerative chez-pin:thunk2)
    (sealed #t))

  (define-record-type thunk3
    (parent thunk)
    (fields (mutable s2) (mutable s3))
    (nongenerative chez-pin:thunk3)
    (sealed #t))

  (define-record-type blackhole
    (fields owner)
    (sealed #t))

  (define-record-type just
    (fields x)
    (sealed #t))

  (define-record-type tuple3
    (fields a b c)
    (sealed #t))

  ;; The arity wrapper of §8.5's last variant.
  (define-record-type fun
    (fields arity proc)
    (sealed #t))

  ;; The old YCHR term, before YCHR's flat compounds: functor and an
  ;; argument vector.
  (define-record-type term
    (fields functor args)
    (sealed #t))

  ;; The code of a trivial thunk: its value is its free variable.
  (define (trivial-code t fv) fv)

  ;; 1024 records: thunk2 at even indices, just at odd ones.
  (define (mixed-vector k)
    (let ([v (make-vector 1024)])
      (let loop ([i 0])
        (when (fx< i 1024)
          (vector-set! v i (if (fxeven? i)
                               (make-thunk2 trivial-code k k)
                               (make-just k)))
          (loop (fx+ i 1))))
      v))

  (define (slow f i)
    (error 'micro "arity check failed" f i))

  #| Note [Loop copies]
  The time of one sub-ns loop depends on where its code lands: two
  identical copies of the parent loop gave 0.70 and 0.95 ns (review of
  T01). So each predicate and arity loop exists three times, -a, -b and
  -c, and a row is over all the copies. cp0 inlines the copies into
  main, so they end up as consecutive, separate code objects (Chez has
  no identical-code folding). The copies are the same text: change all
  three.
  |#

  ;;; Loops, copy a (Note [Loop copies])

  ;; §8.1 / §8.2. The same loop with an eq? test: the loop overhead.
  (define (loop-empty-a v n)
    (let ([x0 (vector-ref v 0)])
      (let loop ([i 0] [acc 0])
        (if (fx= i n)
            acc
            (loop (fx+ i 1)
                  (fx+ acc (if (eq? (vector-ref v (fxand i 1023)) x0) 1 0)))))))

  (define (loop-parent-a v n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (loop (fx+ i 1)
                (fx+ acc (if (thunk? (vector-ref v (fxand i 1023))) 1 0))))))

  (define (loop-sealed-a v n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (loop (fx+ i 1)
                (fx+ acc (if (thunk2? (vector-ref v (fxand i 1023))) 1 0))))))

  ;; §8.5.
  (define (arity-direct-a cell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([f (vector-ref cell 0)])
            (loop (fx+ i 1) (fx+ acc (f i)))))))

  (define (arity-mask-a cell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([f (vector-ref cell 0)])
            (loop (fx+ i 1)
                  (fx+ acc (if (fxbit-set? (procedure-arity-mask f) 1)
                               (f i)
                               (slow f i))))))))

  ;; Chez internals: the arity mask of the closure's code object.
  (define (arity-code-mask-a cell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([f (vector-ref cell 0)])
            (loop (fx+ i 1)
                  (fx+ acc (if (fxbit-set? (#%$code-arity-mask
                                            (#%$closure-code f))
                                           1)
                               (f i)
                               (slow f i))))))))

  (define (arity-record-a wcell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([w (vector-ref wcell 0)])
            (loop (fx+ i 1)
                  (fx+ acc (if (fx= (fun-arity w) 1)
                               ((fun-proc w) i)
                               (slow w i))))))))

  ;;; §8.2: the update list

  ;; The update-list head. A library variable, as in rt.sls: the runtime
  ;; keeps it per capability.
  (define upd-head #f)

  (define the-blackhole (make-blackhole 'main))

  ;; Reading 1 of the old "off": evaluation with no claim and no update
  ;; list.
  (define (force-off t)
    (let ([code (thunk-code t)])
      (if (not code)
          (thunk-s1 t)
          (let ([v (code t (thunk-s1 t))])
            (thunk-s1-set! t v)
            (thunk-code-set! t #f)
            v))))

  ;; Reading 2 of the old "off": the claim (blackhole) and the writes,
  ;; but no update list and no state test.
  (define (force-claim t)
    (let ([code (thunk-code t)])
      (cond
        [(not code) (thunk-s1 t)]
        [(procedure? code)
         (thunk-code-set! t the-blackhole)
         (let ([v (code t (thunk-s1 t))])
           (thunk-s1-set! t v)
           (thunk-code-set! t #f)
           v)]
        [else (error 'force-claim "<<loop>>")])))

  ;; The full §8.2 entry and update, as rt.sls's force-thunk: claim,
  ;; link, call; then pop, store, clear code, test the old state.
  (define (force-on t)
    (let ([code (thunk-code t)])
      (cond
        [(not code) (thunk-s1 t)]
        [(procedure? code)
         (thunk-code-set! t the-blackhole)
         (let ([fv1 (thunk-s1 t)])
           (thunk-s1-set! t upd-head)
           (set! upd-head t)
           (let* ([v (code t fv1)]
                  [state (thunk-code t)])
             (set! upd-head (thunk-s1 t))
             (thunk-s1-set! t v)
             (thunk-code-set! t #f)
             (if (eq? state the-blackhole)
                 v
                 (error 'force-on "waiters: not in this spike"))))]
        [else (error 'force-on "<<loop>>")])))

  ;; Each iteration makes a thunk, stores it, reads it back and forces it
  ;; through force-cell: an out-of-line call into the runtime (D77).
  (define (loop-update force-cell code-cell box n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([t (make-thunk1 (vector-ref code-cell 0) i)])
            (vector-set! box 0 t)
            (let ([x (vector-ref box 0)])
              (loop (fx+ i 1)
                    (fx+ acc (if (thunk? x) ((vector-ref force-cell 0) x) x))))))))

  ;;; Loops, copy b (Note [Loop copies])

  (define (loop-empty-b v n)
    (let ([x0 (vector-ref v 0)])
      (let loop ([i 0] [acc 0])
        (if (fx= i n)
            acc
            (loop (fx+ i 1)
                  (fx+ acc (if (eq? (vector-ref v (fxand i 1023)) x0) 1 0)))))))

  (define (loop-parent-b v n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (loop (fx+ i 1)
                (fx+ acc (if (thunk? (vector-ref v (fxand i 1023))) 1 0))))))

  (define (loop-sealed-b v n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (loop (fx+ i 1)
                (fx+ acc (if (thunk2? (vector-ref v (fxand i 1023))) 1 0))))))

  (define (arity-direct-b cell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([f (vector-ref cell 0)])
            (loop (fx+ i 1) (fx+ acc (f i)))))))

  (define (arity-mask-b cell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([f (vector-ref cell 0)])
            (loop (fx+ i 1)
                  (fx+ acc (if (fxbit-set? (procedure-arity-mask f) 1)
                               (f i)
                               (slow f i))))))))

  (define (arity-code-mask-b cell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([f (vector-ref cell 0)])
            (loop (fx+ i 1)
                  (fx+ acc (if (fxbit-set? (#%$code-arity-mask
                                            (#%$closure-code f))
                                           1)
                               (f i)
                               (slow f i))))))))

  (define (arity-record-b wcell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([w (vector-ref wcell 0)])
            (loop (fx+ i 1)
                  (fx+ acc (if (fx= (fun-arity w) 1)
                               ((fun-proc w) i)
                               (slow w i))))))))

  ;;; Sizes

  (define (size-row chez tag got want note)
    (unless (= got want)
      ;; The spec's sizes were measured on 10.3.0, so there a mismatch
      ;; means the method is broken; elsewhere it is a finding.
      (if (string=? chez "10.3.0")
          (fail 1 (format #f "micro: ~a: ~a bytes, spec ~a: method broken"
                          tag got want))
          (display (format #f "micro: warning: ~a: ~a bytes, spec ~a~%"
                           tag got want)
                   (current-error-port))))
    (let ([s (number->string got)])
      (print-row tag chez s s s "bytes" 1 note)))

  ;; Everything static exists before the collect (record types,
  ;; trivial-code, the symbol). After it they are old, so
  ;; (compute-size obj 0) counts only the fresh object.
  (define (size-rows chez k)
    (let ([functor 'prelude__.])
      (collect (collect-maximum-generation))
      (size-row chez "size.thunk-1fv"
                (compute-size (make-thunk1 trivial-code k) 0)
                32 "spec 32 (§8.10 l. 4153)")
      (size-row chez "size.thunk-2fv"
                (compute-size (make-thunk2 trivial-code k k) 0)
                32 "spec 32 (§8.10 l. 4153)")
      (size-row chez "size.thunk-3fv"
                (compute-size (make-thunk3 trivial-code k k k) 0)
                48 "spec 48 (§8.10 l. 4153)")
      (size-row chez "size.double"
                (compute-size (fixnum->flonum k) 0)
                16 "spec 16 (§8.10 l. 4153)")
      (size-row chez "size.just"
                (compute-size (make-just k) 0)
                16 "spec 16 (§8.10 l. 4153)")
      (size-row chez "size.pair"
                (compute-size (cons k '()) 0)
                16 "spec 16 (§8.10 l. 4153)")
      (size-row chez "size.tuple3"
                (compute-size (make-tuple3 k k k) 0)
                32 "spec 32 (§8.10 l. 4153)")
      (size-row chez "size.chr-term-cell"
                (compute-size (make-term functor (vector k '())) 0)
                64 "spec 64 (§12 req. 1 l. 4593)")))

  ;;; Loops, copy c (Note [Loop copies])

  (define (loop-empty-c v n)
    (let ([x0 (vector-ref v 0)])
      (let loop ([i 0] [acc 0])
        (if (fx= i n)
            acc
            (loop (fx+ i 1)
                  (fx+ acc (if (eq? (vector-ref v (fxand i 1023)) x0) 1 0)))))))

  (define (loop-parent-c v n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (loop (fx+ i 1)
                (fx+ acc (if (thunk? (vector-ref v (fxand i 1023))) 1 0))))))

  (define (loop-sealed-c v n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (loop (fx+ i 1)
                (fx+ acc (if (thunk2? (vector-ref v (fxand i 1023))) 1 0))))))

  (define (arity-direct-c cell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([f (vector-ref cell 0)])
            (loop (fx+ i 1) (fx+ acc (f i)))))))

  (define (arity-mask-c cell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([f (vector-ref cell 0)])
            (loop (fx+ i 1)
                  (fx+ acc (if (fxbit-set? (procedure-arity-mask f) 1)
                               (f i)
                               (slow f i))))))))

  (define (arity-code-mask-c cell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([f (vector-ref cell 0)])
            (loop (fx+ i 1)
                  (fx+ acc (if (fxbit-set? (#%$code-arity-mask
                                            (#%$closure-code f))
                                           1)
                               (f i)
                               (slow f i))))))))

  (define (arity-record-c wcell n)
    (let loop ([i 0] [acc 0])
      (if (fx= i n)
          acc
          (let ([w (vector-ref wcell 0)])
            (loop (fx+ i 1)
                  (fx+ acc (if (fx= (fun-arity w) 1)
                               ((fun-proc w) i)
                               (slow w i))))))))

  ;;; Main

  ;; Checks the setup, then prints the size rows and the micro.* rows.
  (define (main)
    (unless (eqv? (optimize-level) 3)
      (fail 2 "micro: run with --optimize-level 3"))
    (let* ([chez (chez-version)]
           [n (iterations)]
           [runs (rounds)]
           [k (opaque-k)]
           [v (mixed-vector k)]
           [code-cell (vector trivial-code)]
           [off-cell (vector force-off)]
           [claim-cell (vector force-claim)]
           [on-cell (vector force-on)]
           [box (vector #f)]
           [f (lambda (x) (fx+ x k))]
           [cell (vector f)]
           [wcell (vector (make-fun 1 f))]
           [half (quotient (+ n 1) 2)]
           [sum-i (quotient (* n (- n 1)) 2)]
           [sum-ik (+ sum-i (* n k))])
      (size-rows chez k)
      (run-group
       (list (make-bench "micro.loop-empty" "ns" "loop overhead (no spec)"
                         (quotient (+ n 1023) 1024)
                         (list (lambda () (loop-empty-a v n))
                               (lambda () (loop-empty-b v n))
                               (lambda () (loop-empty-c v n)))
                         #f)
             (make-bench "micro.thunk-parent" "ns"
                         "spec 1.4 ns (10.3; §8.2 l. 3497, §8.1)" half
                         (list (lambda () (loop-parent-a v n))
                               (lambda () (loop-parent-b v n))
                               (lambda () (loop-parent-c v n)))
                         #f)
             (make-bench "micro.thunk-sealed" "ns"
                         "spec 1.2 ns (10.3; §8.2 l. 3497, §8.1)" half
                         (list (lambda () (loop-sealed-a v n))
                               (lambda () (loop-sealed-b v n))
                               (lambda () (loop-sealed-c v n)))
                         #f))
       n runs chez)
      (run-group
       (list (make-bench "micro.update-off" "ns"
                         "spec 3.6 ns (10.3; §8.2 l. 3658); no claim"
                         sum-i
                         (list (lambda () (loop-update off-cell code-cell box n)))
                         #t)
             (make-bench "micro.update-claim" "ns"
                         "spec 3.6 ns (10.3; §8.2 l. 3658); claim, no list"
                         sum-i
                         (list (lambda () (loop-update claim-cell code-cell box n)))
                         #t)
             (make-bench "micro.update-on" "ns"
                         "spec 7.2 ns (10.3; §8.2 l. 3658)"
                         sum-i
                         (list (lambda () (loop-update on-cell code-cell box n)))
                         #t))
       n runs chez)
      (run-group
       (list (make-bench "micro.arity-direct" "s"
                         "spec 0.25 s (10.3; §8.5 l. 3798)" sum-ik
                         (list (lambda () (arity-direct-a cell n))
                               (lambda () (arity-direct-b cell n))
                               (lambda () (arity-direct-c cell n)))
                         #f)
             (make-bench "micro.arity-mask" "s"
                         "spec 0.54 s (10.3; §8.5 l. 3798)" sum-ik
                         (list (lambda () (arity-mask-a cell n))
                               (lambda () (arity-mask-b cell n))
                               (lambda () (arity-mask-c cell n)))
                         #f)
             (make-bench "micro.arity-code-mask" "s"
                         "spec 0.47 s (10.3; §8.5 l. 3798)" sum-ik
                         (list (lambda () (arity-code-mask-a cell n))
                               (lambda () (arity-code-mask-b cell n))
                               (lambda () (arity-code-mask-c cell n)))
                         #f)
             (make-bench "micro.arity-record" "s"
                         "spec 0.82 s (10.3; §8.5 l. 3798)" sum-ik
                         (list (lambda () (arity-record-a wcell n))
                               (lambda () (arity-record-b wcell n))
                               (lambda () (arity-record-c wcell n)))
                         #f))
       n runs chez))))

(import (chez-pin micro))

(main)

;;; The compat.* rows: top-level style. Each form below is compiled on
;;; its own, so the record predicates and accessors are top-level
;;; variables, called out of line, and the loops use generic arithmetic.
;;; Our guess at how the lost 2026-11 scripts were written (README).
;;; One copy of each loop only: these rows are evidence for the guess,
;;; not numbers for the spec.

(define-record-type c-thunk
  (fields (mutable code) (mutable s1)))

(define-record-type c-thunk2
  (parent c-thunk)
  (fields (mutable s2))
  (sealed #t))

(define-record-type c-just
  (fields x)
  (sealed #t))

(define-record-type c-fun
  (fields arity proc)
  (sealed #t))

(define (c-code t fv) fv)

(define (c-mixed-vector k)
  (let ([v (make-vector 1024)])
    (let loop ([i 0])
      (when (< i 1024)
        (vector-set! v i (if (even? i)
                             (make-c-thunk2 c-code k k)
                             (make-c-just k)))
        (loop (+ i 1))))
    v))

(define (c-loop-parent v n)
  (let loop ([i 0] [acc 0])
    (if (= i n)
        acc
        (loop (+ i 1)
              (+ acc (if (c-thunk? (vector-ref v (fxand i 1023))) 1 0))))))

(define (c-loop-sealed v n)
  (let loop ([i 0] [acc 0])
    (if (= i n)
        acc
        (loop (+ i 1)
              (+ acc (if (c-thunk2? (vector-ref v (fxand i 1023))) 1 0))))))

(define (c-slow f i)
  (error 'micro "arity check failed" f i))

(define (c-arity-direct cell n)
  (let loop ([i 0] [acc 0])
    (if (= i n)
        acc
        (let ([f (vector-ref cell 0)])
          (loop (+ i 1) (+ acc (f i)))))))

(define (c-arity-mask cell n)
  (let loop ([i 0] [acc 0])
    (if (= i n)
        acc
        (let ([f (vector-ref cell 0)])
          (loop (+ i 1)
                (+ acc (if (fxbit-set? (procedure-arity-mask f) 1)
                           (f i)
                           (c-slow f i))))))))

(define (c-arity-code-mask cell n)
  (let loop ([i 0] [acc 0])
    (if (= i n)
        acc
        (let ([f (vector-ref cell 0)])
          (loop (+ i 1)
                (+ acc (if (fxbit-set? (#%$code-arity-mask (#%$closure-code f))
                                       1)
                           (f i)
                           (c-slow f i))))))))

(define (c-arity-record wcell n)
  (let loop ([i 0] [acc 0])
    (if (= i n)
        acc
        (let ([w (vector-ref wcell 0)])
          (loop (+ i 1)
                (+ acc (if (= (c-fun-arity w) 1)
                           ((c-fun-proc w) i)
                           (c-slow w i))))))))

(let* ([chez (chez-version)]
       [n (iterations)]
       [runs (rounds)]
       [k (opaque-k)]
       [v (c-mixed-vector k)]
       [f (lambda (x) (+ x k))]
       [cell (vector f)]
       [wcell (vector (make-c-fun 1 f))]
       [sum-ik (+ (quotient (* n (- n 1)) 2) (* n k))])
  (run-group
   (list (make-bench "compat.thunk-parent" "ns"
                     "top-level style; spec 1.4 ns (10.3)"
                     (quotient (+ n 1) 2)
                     (list (lambda () (c-loop-parent v n)))
                     #f)
         (make-bench "compat.thunk-sealed" "ns"
                     "top-level style; spec 1.2 ns (10.3)"
                     (quotient (+ n 1) 2)
                     (list (lambda () (c-loop-sealed v n)))
                     #f))
   n runs chez)
  (run-group
   (list (make-bench "compat.arity-direct" "s"
                     "top-level style; spec 0.25 s (10.3)"
                     sum-ik (list (lambda () (c-arity-direct cell n))) #f)
         (make-bench "compat.arity-mask" "s"
                     "top-level style; spec 0.54 s (10.3)"
                     sum-ik (list (lambda () (c-arity-mask cell n))) #f)
         (make-bench "compat.arity-code-mask" "s"
                     "top-level style; spec 0.47 s (10.3)"
                     sum-ik (list (lambda () (c-arity-code-mask cell n))) #f)
         (make-bench "compat.arity-record" "s"
                     "top-level style; spec 0.82 s (10.3)"
                     sum-ik (list (lambda () (c-arity-record wcell n))) #f))
   n runs chez))
