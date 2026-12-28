;;; Spike S10 part 2: the Q1 bench, the costs and the memory (plan
;;; §5). Two modes, one process each:
;;;   scheme --script bench.ss mask ROUNDS N ROOT HERE
;;;     ns per call of four shapes, for renamed copies of control.sls
;;;     at level 2: before (today's with-mask and handle) and after
;;;     (mask-frames mode: a mask frame at every mask primop and under
;;;     a handler entered at 0), two copies of each. The runtime under
;;;     them is the fixed set. Shapes: mask = mask_ (return ()) at 0;
;;;     bracket = mask_ of a catch# of an unmask; same = mask_ (mask_
;;;     (return ())) (the inner call keeps the mask); handler = catch#
;;;     of a raise, the handler runs at 0. One warm-up, then ROUNDS
;;;     rounds of N calls per config and shape, the config order
;;;     rotated each round.
;;;     stdout: H rows, B rows (B SHAPE CONFIG ROUND NS).
;;;   scheme --script bench.ss cost MODE REPS ROOT HERE
;;;     The patched runtime in MODE (fixed or kf1-outer). At depths 10,
;;;     10^3, 10^5, rep-major: each rep runs every depth and item once.
;;;     stdout: H rows, C rows (C WHAT DEPTH MODE REPS MEDIAN MIN MAX
;;;     UNIT), M rows (M WHAT DEPTH MODE VALUE UNIT).

(define args (command-line-arguments))
(define what (string->symbol (car args)))
(define root (list-ref args 3))
(define here (list-ref args 4))
(define mode (if (eq? what 'cost) (string->symbol (cadr args)) 'fixed))

(load (string-append here "/patches.ss"))
(load (string-append here "/load.ss"))
(load-runtime! root mode here)

(import (vhc runtime thunk) (vhc runtime thread) (vhc runtime sched)
        (vhc runtime control) (vhc runtime exception)
        (only (vhc runtime prims) prims-variant)
        (s10c cont))

(print-load-rows! mode prims-variant)

(define (now-ns)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000000) (time-nanosecond t))))

(define (median xs)
  (let* ([v (list->vector (sort < xs))] [n (vector-length v)])
    (if (odd? n)
        (vector-ref v (quotient n 2))
        (/ (+ (vector-ref v (- (quotient n 2) 1)) (vector-ref v (quotient n 2))) 2))))

(define (fix3 x) (/ (round (* 1000 (inexact x))) 1000))

(define (eval2 form)
  (parameterize ([optimize-level 2] [generate-inspector-information #f])
    (eval form)))

(define (rotate xs k)
  (let ([k (mod k (length xs))]) (append (list-tail xs k) (list-head xs k))))

;;; Mode mask

(define (mask-mode)
  (define rounds (string->number (cadr args)))
  (define n (string->number (caddr args)))
  (define source (read-library root "vhc/runtime/control.sls"))

  ;; control.sls as (s10c bench NAME), with the patches of m.
  (define (copy name m)
    (let ([lib (apply-patches source (control-patches m))])
      (when bad-patch? (printf "H\terror\tpatch\tnot hit once\n") (exit 2))
      (cons* 'library (list 's10c 'bench name) (cddr lib))))

  ;; The loops, in a library that imports the copy (cp0 inlines as in
  ;; generated code).
  (define (loops-lib name)
    `(library (s10c bench loops ,name)
       (export run-mask run-bracket run-same run-handler)
       (import (chezscheme)
               (only (s10c bench ,name) prim:maskAsyncExceptions^
                     prim:unmaskAsyncExceptions^ prim:catch^ prim:raiseIO^))
       (define (run-mask n)
         (let loop ([i 0] [acc 0])
           (if (fx= i n)
               acc
               (loop (fx+ i 1) (fx+ acc (prim:maskAsyncExceptions^ (lambda (s) 1)))))))
       (define (run-bracket n)
         (let loop ([i 0] [acc 0])
           (if (fx= i n)
               acc
               (loop (fx+ i 1)
                     (fx+ acc
                          (prim:maskAsyncExceptions^
                           (lambda (s)
                             (prim:catch^ (lambda (s) (prim:unmaskAsyncExceptions^ (lambda (s) 1)))
                                          (lambda (e s) 0)))))))))
       (define (run-same n)
         (let loop ([i 0] [acc 0])
           (if (fx= i n)
               acc
               (loop (fx+ i 1)
                     (fx+ acc
                          (prim:maskAsyncExceptions^
                           (lambda (s) (prim:maskAsyncExceptions^ (lambda (s) 1)))))))))
       (define (run-handler n)
         (let loop ([i 0] [acc 0])
           (if (fx= i n)
               acc
               (loop (fx+ i 1)
                     (fx+ acc
                          (prim:catch^ (lambda (s) (prim:raiseIO^ 'e))
                                       (lambda (e s) 1)))))))))

  (define configs
    (map (lambda (c)
           (let ([name (car c)])
             (eval2 (copy name (cadr c)))
             (eval2 (loops-lib name))
             (let ([env (environment (list 's10c 'bench 'loops name))])
               (list name
                     (list (cons 'mask (eval 'run-mask env))
                           (cons 'bracket (eval 'run-bracket env))
                           (cons 'same (eval 'run-same env))
                           (cons 'handler (eval 'run-handler env)))))))
         '((before-1 fixed) (before-2 fixed) (after-1 mask-frames) (after-2 mask-frames))))

  ;; One timed run: ns per call. A wrong sum or a dirty thread exits 1.
  (define (timed run)
    (collect)
    (let* ([t0 (now-ns)] [acc (run n)] [t1 (now-ns)])
      (unless (and (= acc n) (null? (thread-handlers (current-thread)))
                   (= 0 (thread-mask (current-thread))))
        (printf "H\terror\tbench\twrong sum or state ~a\n" acc)
        (exit 1))
      (/ (- t1 t0) n)))

  (printf "H\tbench\tmask\n")
  (printf "H\trounds\t~a\n" rounds)
  (printf "H\tcalls-per-run\t~a\n" n)
  (for-each (lambda (c) (for-each (lambda (sh) (timed (cdr sh))) (cadr c))) configs)
  (let loop ([r 1])
    (when (<= r rounds)
      (for-each
       (lambda (c)
         (for-each
          (lambda (sh)
            (printf "B\t~a\t~a\t~a\t~a\n" (car sh) (car c) r (fix3 (timed (cdr sh)))))
          (cadr c)))
       (rotate configs (- r 1)))
      (loop (+ r 1)))))

;;; Mode cost

(define (cost-mode)
  (define reps (string->number (caddr args)))
  (define depths '(10 1000 100000))
  (define (spawn f) (prim:fork^ (lambda (s) (f) 0)))
  (define (done? t) (memv (thread-status t) (list status-finished status-died)))
  (define (join t)
    (let loop ([i 0]) (unless (or (done? t) (> i 1000000)) (prim:yield^) (loop (+ i 1)))))
  (define (run-in-thread f) (let ([r #f]) (join (spawn (lambda () (set! r (f))))) r))
  (define (prompt tag io) (prim:prompt^ tag (lambda (s) (io))))
  (define (control0 tag f) (prim:control0^ tag (lambda (k) (lambda (s) (f k)))))
  (define (resume k io) ((k (lambda (s) (io))) 0))
  ;; d non-tail frames, then (f); gives f's value + d.
  (define (deep d f) (if (= d 0) (f) (+ 1 (deep (- d 1) f))))
  (define overhead (median (map (lambda (i) (let* ([a (now-ns)] [b (now-ns)]) (- b a)))
                                (iota 101))))
  (define (crow what depth xs unit)
    (printf "C\t~a\t~a\t~a\t~a\t~a\t~a\t~a\t~a\n" what depth mode (length xs)
            (fix3 (median xs)) (fix3 (apply min xs)) (fix3 (apply max xs)) unit))
  (define (mrow what depth v unit)
    (printf "M\t~a\t~a\t~a\t~a\t~a\n" what depth mode v unit))
  (define (bad what v)
    (printf "H\terror\tcost\t~a ~s\n" what v)
    (exit 1))

  ;; prompt# entry + exit, per call, a loop of 10^4.
  (define (prompt-empty-once)
    (run-in-thread
     (lambda ()
       (let ([tag (prim:newPromptTag^)] [n 10000])
         (let* ([t0 (now-ns)]
                [acc (let loop ([i 0] [acc 0])
                       (if (fx= i n) acc (loop (fx+ i 1) (fx+ acc (prompt tag (lambda () 1))))))]
                [t1 (now-ns)])
           (unless (= acc n) (bad "prompt-empty" acc))
           (/ (- t1 t0 overhead) n))))))

  ;; d frames return, no prompt.
  (define (unwind-once d)
    (run-in-thread
     (lambda ()
       (let ([t0 #f])
         (deep d (lambda () (set! t0 (now-ns)) 0))
         (- (now-ns) t0 overhead)))))

  ;; One capture of a region d frames deep and one resume + exit.
  ;; Gives an alist of what to value (ns or bytes).
  (define (capture-resume-once d)
    (run-in-thread
     (lambda ()
       (let* ([tag (prim:newPromptTag^)]
              [t0 #f] [t1 #f] [b0 #f] [b1 #f]
              [y (prompt tag
                         (lambda ()
                           (deep d (lambda ()
                                     (set! b0 (bytes-allocated))
                                     (set! t0 (now-ns))
                                     (control0 tag
                                               (lambda (k)
                                                 (set! t1 (now-ns))
                                                 (set! b1 (bytes-allocated))
                                                 k))))))]
              [t2 #f] [t3 #f] [b2 #f] [b3 #f]
              [r0 (begin (set! b2 (bytes-allocated)) (now-ns))]
              [v (resume y (lambda () (set! t2 (now-ns)) (set! b3 (bytes-allocated))
                                   (set! t3 (now-ns)) 0))]
              [r1 (now-ns)]
              [b4 (bytes-allocated)])
         (unless (= v d) (bad "capture-resume" v))
         (list (cons 'capture (- t1 t0 overhead))
               (cons 'resume (- t2 r0 overhead))
               (cons 'exit (- r1 t3 overhead))
               (cons 'resume+exit (- r1 r0 overhead))
               (cons 'alloc-capture (- b1 b0))
               (cons 'alloc-resume (- b3 b2))
               (cons 'alloc-resume+exit (- b4 b2)))))))

  ;; The same capture with d frames under the prompt and a body of 10:
  ;; D299 (1) (the body only).
  (define (capture-under-once d)
    (run-in-thread
     (lambda ()
       (let* ([tag (prim:newPromptTag^)] [t0 #f] [t1 #f]
              [y (deep d
                       (lambda ()
                         (prompt tag
                                 (lambda ()
                                   (deep 10 (lambda ()
                                              (set! t0 (now-ns))
                                              (control0 tag (lambda (k) (set! t1 (now-ns)) 0))))))))])
         (unless (= y d) (bad "capture-under" y))
         (- t1 t0 overhead)))))

  ;; Live bytes with one k of depth d held, less after it is dropped.
  (define (retained d)
    (let ([cell (list #f)])
      (run-in-thread
       (lambda ()
         (let ([tag (prim:newPromptTag^)])
           (set-car! cell
                     (prompt tag (lambda () (deep d (lambda () (control0 tag (lambda (k) k))))))))))
      (collect (collect-maximum-generation))
      (let ([l1 (bytes-allocated)])
        (set-car! cell #f)
        (collect (collect-maximum-generation))
        (- l1 (bytes-allocated)))))

  (set-scheduler-quantum! 10000000000)
  (join (spawn void))
  (printf "C\tclock-overhead\t-\t~a\t101\t~a\t-\t-\tns\n" mode overhead)
  ;; samples: (what . depth) to the values so far.
  (let ([samples (make-hashtable equal-hash equal?)])
    (define (add! what d v)
      (hashtable-update! samples (cons what d) (lambda (xs) (cons v xs)) '()))
    (define (got what d) (hashtable-ref samples (cons what d) '()))
    ;; Rep-major: each rep runs every depth and item once.
    (let rep ([i 0])
      (when (< i reps)
        (add! 'prompt-empty '- (prompt-empty-once))
        (for-each
         (lambda (d)
           (add! 'unwind-base d (unwind-once d))
           (for-each (lambda (p) (add! (car p) d (cdr p))) (capture-resume-once d))
           (add! 'capture-under d (capture-under-once d)))
         depths)
        (rep (+ i 1))))
    (crow "prompt-empty" "-" (got 'prompt-empty '-) "ns")
    (for-each
     (lambda (d)
       (for-each (lambda (w) (crow w d (got w d) "ns"))
                 '(unwind-base capture resume exit resume+exit capture-under))
       (for-each (lambda (w) (mrow w d (median (got w d)) "bytes"))
                 '(alloc-capture alloc-resume alloc-resume+exit)))
     depths)
    (for-each (lambda (d) (mrow "retained" d (retained d) "bytes")) depths)))

(case what
  [(mask) (mask-mode)]
  [(cost) (cost-mode)]
  [else (printf "H\terror\tusage\tbench.ss mask|cost\n") (exit 2)])
