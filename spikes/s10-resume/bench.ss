;;; Spike S10: the bench, the costs and the memory (plan §B7, opus §6).
;;; Two modes, one process each:
;;;   scheme --script bench.ss force ROUNDS N ROOT HERE OUT OLD
;;;     ns per force-thunk at level 2, normal path, for renamed copies
;;;     of thunk.sls as it was before D277 (OLD, from git: run.sh), so
;;;     before is the entry the spike measured. Copies: before (HEAD's
;;;     at the spike's run, OLD), after (+ the thunk patches), reread
;;;     (after with the entry read again in the calling arm), fallback
;;;     (a disable/enable pair around both hot windows), two of each but
;;;     fallback, plus chez-pin's force-on and force-claim verbatim. Two
;;;     loop shapes: A (S01.T05: a fresh thunk1 through a box, generic +)
;;;     and B (chez-pin's loop-update). One warm-up round, then ROUNDS
;;;     rounds of N forces per config and shape, the config order
;;;     rotated each round. Writes each copy's force-thunk after cp0 to
;;;     OUT/force-thunk-COPY.ss (gensym names off), for run.sh's diff.
;;;     stdout: H rows, B rows (B SHAPE CONFIG ROUND NS), F rows
;;;     (F COPY LINES: the force-thunk form's size).
;;;   scheme --script bench.ss cost MODE REPS ROOT HERE
;;;     The patched runtime (MODE fixed, or bench-kf1: kf by call/1cc).
;;;     At depth 10^3 and 10^5, two shapes: the frames below the
;;;     frozen thunks (A's own stack: "below") or inside the region
;;;     ("inside"). Each timed part REPS times, median, min, max.
;;;     stdout: H rows, C rows (C WHAT SHAPE DEPTH KF REPS MEDIAN MIN MAX
;;;     UNIT), M rows (M WHAT SHAPE DEPTH KF VALUE UNIT).

(define args (command-line-arguments))
(define what (string->symbol (car args)))

(define (now-ns)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000000) (time-nanosecond t))))

(define (median xs)
  (let* ([v (list->vector (sort < xs))] [n (vector-length v)])
    (if (odd? n)
        (vector-ref v (quotient n 2))
        (/ (+ (vector-ref v (- (quotient n 2) 1)) (vector-ref v (quotient n 2))) 2))))

;; Both modes: HERE is the fifth argument.
(load (string-append (list-ref args 4) "/patches.ss"))
(load (string-append (list-ref args 4) "/load.ss"))

(define (fix3 x) (/ (round (* 1000 (inexact x))) 1000))

;;; Mode force

(define (force-mode)
  (define rounds (string->number (cadr args)))
  (define n (string->number (caddr args)))
  (define root (cadddr args))
  (define here (car (cddddr args)))
  (define out (cadr (cddddr args)))
  (define old (caddr (cddddr args)))

  (define source (with-input-from-file old read))

  ;; The thunk library as (s10 bench NAME), with patches.
  (define (copy name patches)
    (let ([lib (apply-patches source patches)])
      (when bad-patch? (printf "H\terror\tpatch\tnot hit once\n") (exit 2))
      (cons* 'library (list 's10 'bench name) (cddr lib))))

  (define fallback-patches
    (append (thunk-patches 'fixed) `((redefine force-thunk ,fallback-force-thunk))))

  ;; (config copy-name patches). Two copies of each but fallback.
  (define copies
    `((before-1 () ) (before-2 ())
      (after-1 ,(thunk-patches 'fixed)) (after-2 ,(thunk-patches 'fixed))
      (reread-1 ,(thunk-patches 'reread)) (reread-2 ,(thunk-patches 'reread))
      (fallback-1 ,fallback-patches)))

  ;; chez-pin's force-claim and force-on, verbatim (spikes/chez-pin/
  ;; micro.ss), with its records.
  (define pin-lib
    '(library (s10 bench pin)
       (export make-thunk1 thunk? force-claim force-on)
       (import (chezscheme))
       (define-record-type thunk
         (fields (mutable code) (mutable s1))
         (nongenerative chez-pin:thunk))
       (define-record-type thunk1
         (parent thunk)
         (nongenerative chez-pin:thunk1)
         (sealed #t))
       (define-record-type blackhole
         (fields owner)
         (sealed #t))
       (define upd-head #f)
       (define the-blackhole (make-blackhole 'main))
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
             [else (error 'force-on "<<loop>>")])))))

  ;; The two loops, in a library that imports lib, so make-thunk1 and
  ;; thunk? are inlined as in generated code. The force is a closure
  ;; call (A: an argument, as S01.T05's eval'd procedure; B: a vector
  ;; cell, as chez-pin).
  (define (loops-lib name lib force)
    `(library (s10 bench loops ,name)
       (export run-a run-b)
       (import (chezscheme) (only ,lib make-thunk1 thunk? ,force))
       (define (shape-a force mk n)
         (let ([cell (box #f)] [code (lambda (t fv1) fv1)])
           (let loop ([i 0] [acc 0])
             (if (fx= i n)
                 acc
                 (begin
                   (set-box! cell (mk code i))
                   (loop (fx+ i 1) (+ acc (force (unbox cell)))))))))
       (define (trivial-code t fv) fv)
       (define (loop-update force-cell code-cell box n)
         (let loop ([i 0] [acc 0])
           (if (fx= i n)
               acc
               (let ([t (make-thunk1 (vector-ref code-cell 0) i)])
                 (vector-set! box 0 t)
                 (let ([x (vector-ref box 0)])
                   (loop (fx+ i 1)
                         (fx+ acc (if (thunk? x) ((vector-ref force-cell 0) x) x))))))))
       (define (run-a n) (shape-a ,force (lambda (c i) (make-thunk1 c i)) n))
       (define (run-b n)
         (loop-update (vector ,force) (vector trivial-code) (vector #f) n))))

  ;; One timed run: ns per force. A wrong sum exits 1.
  (define (timed run)
    (collect)
    (let* ([t0 (now-ns)] [acc (run n)] [t1 (now-ns)])
      (unless (= acc (quotient (* n (- n 1)) 2))
        (printf "H\terror\tbench\twrong sum ~a\n" acc)
        (exit 1))
      (/ (- t1 t0) n)))

  ;; x with each gensym the expander made (pretty name gN) renamed
  ;; %1, %2, ... in order of first use: their numbers change from copy
  ;; to copy.
  (define (canon x)
    (let ([names (make-eq-hashtable)] [k 0])
      (let walk ([x x])
        (cond
          [(and (gensym? x)
                (let ([s (symbol->string x)])
                  (and (> (string-length s) 1) (char=? (string-ref s 0) #\g)
                       (string->number (substring s 1 (string-length s))))))
           (or (hashtable-ref names x #f)
               (begin
                 (set! k (+ k 1))
                 (let ([n (string->symbol (format "%~a" k))])
                   (hashtable-set! names x n)
                   n)))]
          [(pair? x) (cons (walk (car x)) (walk (cdr x)))]
          [else x]))))

  ;; The force-thunk form of lib after cp0, with gensym names off.
  (define (optimized-force lib)
    (let ([x (parameterize ([optimize-level 2])
               (expand/optimize `(let () ,(cadddr lib) ,@(cddddr lib) force-thunk)))])
      (let find ([x x])
        (cond
          [(and (pair? x) (pair? (cdr x)) (symbol? (car x))
                (string=? (symbol->string (car x)) "force-thunk")
                (pair? (cadr x)) (memq (caadr x) '(lambda case-lambda)))
           x]
          [(pair? x) (or (find (car x)) (find (cdr x)))]
          [else #f]))))

  (define (eval2 form)
    (parameterize ([optimize-level 2] [generate-inspector-information #f])
      (eval form)))

  ;; configs: (name run-a run-b)
  (define configs
    (append
     (map (lambda (c)
            (let* ([name (car c)]
                   [lib (copy name (cadr c))]
                   [form (canon (optimized-force lib))])
              (eval2 lib)
              (eval2 (loops-lib name (list 's10 'bench name) 'force-thunk))
              (let ([p (string-append out "/force-thunk-" (symbol->string name) ".ss")])
                (call-with-output-file p
                  (lambda (o) (parameterize ([print-gensym #f]) (pretty-print form o)))
                  'replace)
                (printf "F\t~a\t~a\n" name
                        (with-input-from-file p
                          (lambda () (let loop ([n 0]) (if (eof-object? (get-line (current-input-port))) n (loop (+ n 1))))))))
              (let ([env (environment (list 's10 'bench 'loops name))])
                (list name (eval 'run-a env) (eval 'run-b env)))))
          copies)
     (map (lambda (f)
            (eval2 pin-lib)
            (eval2 (loops-lib f '(s10 bench pin) f))
            (let ([env (environment (list 's10 'bench 'loops f))])
              (list (if (eq? f 'force-on) 'on 'claim) (eval 'run-a env) (eval 'run-b env))))
          '(force-on force-claim))))

  (define (rotate xs k)
    (let ([k (mod k (length xs))]) (append (list-tail xs k) (list-head xs k))))

  ;; Warm-up, then the rounds.
  (printf "H\tbench\tforce\n")
  (printf "H\trounds\t~a\n" rounds)
  (printf "H\tforces-per-run\t~a\n" n)
  (for-each (lambda (c) (timed (cadr c)) (timed (caddr c))) configs)
  (let loop ([r 1])
    (when (<= r rounds)
      (for-each
       (lambda (c)
         (printf "B\tA\t~a\t~a\t~a\n" (car c) r (fix3 (timed (cadr c))))
         (printf "B\tB\t~a\t~a\t~a\n" (car c) r (fix3 (timed (caddr c)))))
       (rotate configs (- r 1)))
      (loop (+ r 1)))))

;;; Mode cost

(define (cost-mode)
  (define mode (string->symbol (cadr args)))
  (define reps (string->number (caddr args)))
  (define root (cadddr args))
  (define here (car (cddddr args)))
  (load-runtime! root mode)
  (eval '(import (vhc runtime thunk) (vhc runtime thread) (vhc runtime sched)
                 (vhc runtime control) (only (vhc runtime prims) prims-variant)))
  (print-load-rows! mode (eval 'prims-variant))
  (cost-run mode reps))

(define (cost-run mode reps)
  (define kf (if (eq? mode 'bench-kf1) 'call/1cc 'call/cc))
  (define (env-ref s) (eval s))
  (define spawn (lambda (f) ((env-ref 'prim:fork^) (lambda (s) (f) 0))))
  (define (hcatch io h) ((env-ref 'prim:catch^) (lambda (s) (io)) (lambda (e s) (h e))))
  (define force-thunk (env-ref 'force-thunk))
  (define make-thunk1 (env-ref 'make-thunk1))
  (define thunk-code (env-ref 'thunk-code))
  (define frozen? (env-ref 'frozen?))
  (define self-throw (env-ref 's10-self-throw!))
  (define clear-last (env-ref 's10-clear-last-delivery!))
  (define thread-status (env-ref 'thread-status))
  (define yield (env-ref 'prim:yield^))
  (define (done? t) (memv (thread-status t) '(16 17)))
  (define (join t) (let loop ([i 0]) (unless (or (done? t) (> i 1000000)) (yield) (loop (+ i 1)))))
  (define (run-in-thread f) (let ([r #f]) (join (spawn (lambda () (set! r (f))))) r))
  (define (mk body) (make-thunk1 (lambda (t fv1) (body)) 0))
  ;; d non-tail frames, then (f); gives f's value + d.
  (define (deep d f) (if (= d 0) (f) (+ 1 (deep (- d 1) f))))
  (define overhead (median (map (lambda (i) (let* ([a (now-ns)] [b (now-ns)]) (- b a)))
                                (iota 101))))
  (define (crow what shape depth xs unit)
    (printf "C\t~a\t~a\t~a\t~a\t~a\t~a\t~a\t~a\t~a\n" what shape depth kf (length xs)
            (fix3 (median xs)) (fix3 (apply min xs)) (fix3 (apply max xs)) unit))
  (define (mrow what shape depth v unit)
    (printf "M\t~a\t~a\t~a\t~a\t~a\t~a\n" what shape depth kf v unit))
  ;; The call/cc alone at depth d (time minus the clock's overhead).
  (define (callcc-once d)
    (run-in-thread
     (lambda ()
       (deep d (lambda ()
                 (let* ([t0 (now-ns)] [k (call/cc (lambda (k) k))] [t1 (now-ns)])
                   (set! callcc-t (- t1 t0 overhead))
                   0))))
     )
    callcc-t)
  (define callcc-t 0)

  ;; One frozen pair at depth d, shape below or inside. A: t1 > t2, t2
  ;; self-throws. Gives (t1 delivery-ns after-ns alloc-bytes).
  (define (freeze-once shape d)
    (let* ([t0 #f] [t-land #f] [t-end #f] [b0 #f] [b1 #f]
           [t2 (mk (lambda ()
                     (let ([body (lambda ()
                                   (set! b0 (bytes-allocated))
                                   (set! t0 (now-ns))
                                   (self-throw 'p)
                                   5)])
                       (if (eq? shape 'inside) (- (deep d body) d) (body)))))]
           [t1 (mk (lambda () (+ 1 (force-thunk t2))))])
      (run-in-thread
       (lambda ()
         (let ([go (lambda ()
                     (hcatch (lambda () (force-thunk t1))
                             (lambda (e)
                               (set! t-land (now-ns))
                               (set! b1 (bytes-allocated))
                               0)))])
           (if (eq? shape 'below) (deep d go) (go)))
         (set! t-end (now-ns))))
      (list t1 (- t-land t0 overhead) (- t-end t-land overhead) (- b1 b0))))

;; The baseline: d frames return with no delivery (ns from the deepest
  ;; point to the end).
  (define (unwind-once d)
    (let ([t0 #f] [t-end #f])
      (run-in-thread
       (lambda ()
         (deep d (lambda () (set! t0 (now-ns)) 0))
         (set! t-end (now-ns))))
      (- t-end t0 overhead)))

  ;; Forces frozen t1 in a new thread: (value ns alloc).
  (define (resume-once t1)
    (let ([v #f] [ns #f] [al #f])
      (run-in-thread
       (lambda ()
         (let* ([b0 (bytes-allocated)] [t0 (now-ns)] [x (force-thunk t1)] [t1* (now-ns)])
           (set! al (- (bytes-allocated) b0))
           (set! ns (- t1* t0 overhead))
           (set! v x))))
      (list v ns al)))

  ((env-ref 'set-scheduler-quantum!) 10000000000)
  (join (spawn void))
  (printf "C\tclock-overhead\t-\t-\t~a\t101\t~a\t-\t-\tns\n" kf overhead)
  (for-each
   (lambda (d)
     (crow "callcc" "-" d (map (lambda (i) (callcc-once d)) (iota reps)) "ns")
     (crow "unwind-base" "-" d (map (lambda (i) (unwind-once d)) (iota reps)) "ns")
     (for-each
      (lambda (shape)
        (let loop ([i 0] [del '()] [aft '()] [res '()] [ad '()] [ar '()])
          (if (= i reps)
              (begin
                (crow "delivery" shape d del "ns")
                (crow "after-landing" shape d aft "ns")
                (crow "resume" shape d res "ns")
                (mrow "alloc-delivery" shape d (median ad) "bytes")
                (mrow "alloc-resume" shape d (median ar) "bytes"))
              (let* ([f (freeze-once shape d)]
                     [r (resume-once (car f))])
                (unless (eqv? (car r) 6)
                  (printf "H\terror\tcost\twrong value ~a\n" (car r))
                  (exit 1))
                (loop (+ i 1) (cons (cadr f) del) (cons (caddr f) aft)
                      (cons (cadr r) res) (cons (cadddr f) ad) (cons (caddr r) ar))))))
      '(below inside))
     ;; Retained: the live bytes with one frozen pair held, less after
     ;; it is dropped.
     (for-each
      (lambda (shape)
        (let ([cell (list (car (freeze-once shape d)))])
          (unless (frozen? (thunk-code (car cell)))
            (printf "H\terror\tcost\tnot frozen\n")
            (exit 1))
          (clear-last)
          (collect (collect-maximum-generation))
          (let ([l1 (bytes-allocated)])
            (set-car! cell #f)
            (collect (collect-maximum-generation))
            (mrow "retained" shape d (- l1 (bytes-allocated)) "bytes"))))
      '(below inside)))
   '(1000 100000)))

(case what
  [(force) (force-mode)]
  [(cost) (cost-mode)]
  [else (printf "H\terror\tusage\tbench.ss force|cost\n") (exit 2)])
