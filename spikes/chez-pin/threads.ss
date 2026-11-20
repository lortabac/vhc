;;; Threaded compile of spec §10.7 (P/S07.T03).
;;;
;;; Run: scheme -q --script threads.ss run MODULE EXPECT UNITS WORKERS
;;;        COMPILES TRIP UNIT0 OUT
;;;   MODULE, EXPECT  gen-program's module.ss and module.expect
;;;   UNITS           units of work; a unit is COMPILES compile + check
;;;                   calls of the module, renamed (synth mU)
;;;   WORKERS         0: the units run one after the other in the main
;;;                   thread. 1: the same on one forked thread. N:
;;;                   N forked threads, one unit each (UNITS must be N)
;;;   TRIP            collect-trip-bytes: "default" or a byte count
;;;   UNIT0           the first unit's U (so 4 processes get m0..m3)
;;;   OUT             where the results go (see write-out)
;;; Exit 1: a check failed or a unit raised an error. Exit 2: bad
;;; arguments. Info (version, threaded?) comes from package.ss info.
;;;
;;; The workload, the timing and the writing are separate procedures,
;;; so T04 can add modes without changing these rows.
;;;
;;; T04 (profile.sh) uses: scheme -q --script threads.ss prof MODULE
;;;        EXPECT UNITS WORKERS COMPILES TRIP UNIT0 OUT WORK SAMPLE OWN
;;;   the same as run, plus:
;;;   WORK    compile (run's unit), or a control workload: compute,
;;;           alloc, intern (see "Controls"). A control does COMPILES
;;;           "pseudo-compiles" and writes the same lines.
;;;   SAMPLE  0, or N: the Scheme sampler, a timer interrupt every N
;;;           ticks in each unit (see "Sampler")
;;;   OWN     1: each unit calls (thread-preserve-ownership!) first
;;;   OUT gets run's lines plus t0, sched, gc and sample lines (see
;;;   write-prof).

(import (chezscheme))

(define (fail msg)
  (display msg (current-error-port))
  (newline (current-error-port))
  (exit 2))

(define (count-arg s)
  (let ([n (string->number s)])
    (if (and n (integer? n) (exact? n) (>= n 0))
        n
        (fail (format #f "threads: bad count: ~a" s)))))

(define (time->ns t) (+ (* (time-second t) 1000000000) (time-nanosecond t)))

(define (now-ns) (time->ns (current-time 'time-monotonic)))
(define (process-ns) (time->ns (current-time 'time-process)))
(define (thread-ns) (time->ns (current-time 'time-thread)))

;; gettid and sched_getcpu are in libc, which Chez does not load by
;; itself. A libc without that name (not glibc) is fine: the fields are
;; then -1, so only an error from load-shared-object is caught.
(define libc?
  (guard (c [(error? c) #f])
    (load-shared-object "libc.so.6")
    #t))

;; The Linux thread id and the CPU we run on, for T04.
(define gettid
  (if (and libc? (foreign-entry? "gettid"))
      (foreign-procedure "gettid" () int)
      (lambda () -1)))
(define getcpu
  (if (and libc? (foreign-entry? "sched_getcpu"))
      (foreign-procedure "sched_getcpu" () int)
      (lambda () -1)))

;; ---- The workload

;; The module form, the name of the checked function and its value.
(define-record-type input
  (fields form fun want)
  (sealed #t))

(define (read-input module expect)
  (let ([form (with-input-from-file module read)])
    (call-with-input-file expect
      (lambda (p)
        (let* ([call (read p)] [want (read p)])
          (make-input form (car call) want))))))

(define (unit-name u) (list 'synth (string->symbol (format #f "m~a" u))))

;; The module with only its name changed. Function names stay, so
;; module.expect still holds.
(define (unit-form in u)
  `(library ,(unit-name u) ,@(cddr (input-form in))))

;; A workload: (go i) does pseudo-compile i and returns a value, (ok? i
;; v) checks it. Only go is in the timed "compile" part.
(define-record-type work
  (fields go ok?)
  (sealed #t))

;; T03's unit: compile the module, then call fE of the new code.
(define (compile-work in u)
  (let ([name (unit-name u)] [form (unit-form in u)])
    (make-work
      (lambda (i) (compile form (interaction-environment)))
      (lambda (i v)
        (let ([f (eval `(let () (import (only ,name ,(input-fun in)))
                          ,(input-fun in))
                       (interaction-environment))])
          (equal? (f 7) (input-want in)))))))

;; Per-thread results. compiles: a list of #(i start end cpu core),
;; newest first (core: the CPU number at the end of the compile).
;; err: #f or the message of the condition that stopped it.
(define-record-type result
  (fields (mutable start) (mutable end) (mutable cpu) (mutable compile)
          (mutable check) (mutable tid) (mutable ok) (mutable total)
          (mutable compiles) (mutable err))
  (sealed #t))

;; An empty result: all times and counts 0, no TID yet, no compiles,
;; no error.
(define (new-result)
  (let ([start 0] [end 0] [cpu 0] [compile 0] [check 0] [tid -1]
        [ok 0] [total 0] [compiles '()] [err #f])
    (make-result start end cpu compile check tid ok total compiles err)))

(define (check-settings)
  (unless (and (= (optimize-level) 3)
               (not (generate-inspector-information))
               (not (generate-procedure-source-information)))
    (error 'threads "compiler settings not as wanted")))

;; One unit: COMPILES compile + check calls. For compile-work, each
;; compile replaces the library of the last one, and the check runs
;; here, in the thread that made the code (csug, threads). t0 is the
;; run's start.
(define (run-unit! w compiles t0 r)
  (let ([cpu0 (thread-ns)])
    (result-start-set! r (- (now-ns) t0))
    (result-tid-set! r (gettid))
    (parameterize ([optimize-level 3]
                   [generate-inspector-information #f]
                   [generate-procedure-source-information #f])
      (check-settings)
      (let loop ([i 0])
        (when (< i compiles)
          (let* ([a (now-ns)]
                 [c0 (thread-ns)]
                 [x ((work-go w) i)]
                 [b (now-ns)]
                 [c1 (thread-ns)]
                 [good ((work-ok? w) i x)]
                 [c (now-ns)])
            (result-compiles-set! r (cons (vector i (- a t0) (- b t0) (- c1 c0)
                                                  (getcpu))
                                          (result-compiles r)))
            (result-compile-set! r (+ (result-compile r) (- b a)))
            (result-check-set! r (+ (result-check r) (- c b)))
            (result-total-set! r (+ (result-total r) 1))
            (when good
              (result-ok-set! r (+ (result-ok r) 1)))
            (loop (+ i 1))))))
    (result-cpu-set! r (- (thread-ns) cpu0))
    (result-end-set! r (- (now-ns) t0))))

;; run-unit!, with an error stored in r instead of raised: a Chez thread
;; that dies with an unhandled exception is not safe to rely on.
(define (safe-unit! w compiles t0 r)
  (guard (c [#t (result-err-set! r (call-with-string-output-port
                                     (lambda (p) (display-condition c p))))])
    (run-unit! w compiles t0 r)))

;; ---- The timing

;; t0: the monotonic clock at the start, for prof's gc lines.
(define-record-type summary
  (fields wall pcpu gc-count gc-cpu gc-real alloc live t0)
  (sealed #t))

;; A full collect: every generation, so bytes-allocated after it is
;; the live heap.
(define (collect-all) (collect (collect-maximum-generation)))

;; unit! is (unit! k t0 r): run unit number k (0 = the first of this
;; process) into result r.

;; The units in a row, in this thread.
(define (units-in-row! unit! t0 rs)
  (for-each (lambda (k r) (unit! k t0 r)) (iota (length rs)) rs))

;; One forked thread per unit; returns when all are joined.
(define (units-on-threads! unit! t0 rs)
  (let loop ([k 0] [rs rs] [ts '()])
    (if (null? rs)
        (for-each thread-join ts)
        (let ([r (car rs)])
          (loop (+ k 1) (cdr rs)
                (cons (fork-thread (lambda () (unit! k t0 r))) ts))))))

;; Runs the units and returns (values summary results).
(define (timed-run unit! units workers)
  (let ([rs (map (lambda (k) (new-result)) (iota units))])
    (collect-all)
    (let* ([s0 (statistics)]
           [p0 (process-ns)]
           [t0 (now-ns)])
      (cond
        [(= workers 0) (units-in-row! unit! t0 rs)]
        [(= workers 1)
         (thread-join (fork-thread (lambda () (units-in-row! unit! t0 rs))))]
        [else (units-on-threads! unit! t0 rs)])
      (let* ([t1 (now-ns)]
             [p1 (process-ns)]
             [d (sstats-difference (statistics) s0)])
        (collect-all)
        (values (make-summary (- t1 t0) (- p1 p0) (sstats-gc-count d)
                              (time->ns (sstats-gc-cpu d))
                              (time->ns (sstats-gc-real d)) (sstats-bytes d)
                              (bytes-allocated) t0)
                rs)))))

;; ---- The writing

;; OUT has three kinds of line, fields separated by spaces:
;;   run UNITS WORKERS COMPILES TRIP WALL PCPU GC-COUNT GC-CPU GC-REAL
;;       ALLOC LIVE OK TOTAL
;;   thread K START END CPU COMPILE CHECK TID OK TOTAL
;;   compile K I START END CPU CORE
;; Times in ns, START and END from the start of the run; sizes in bytes.
(define (write-out out s rs units workers compiles trip)
  (with-output-to-file out
    (lambda ()
      (printf "run ~a ~a ~a ~a ~a ~a ~a ~a ~a ~a ~a ~a ~a\n"
              units workers compiles trip (summary-wall s) (summary-pcpu s)
              (summary-gc-count s) (summary-gc-cpu s) (summary-gc-real s)
              (summary-alloc s) (summary-live s)
              (apply + (map result-ok rs)) (apply + (map result-total rs)))
      (for-each
        (lambda (k r)
          (printf "thread ~a ~a ~a ~a ~a ~a ~a ~a ~a\n" k (result-start r)
                  (result-end r) (result-cpu r) (result-compile r)
                  (result-check r) (result-tid r) (result-ok r) (result-total r))
          (for-each (lambda (c)
                      (printf "compile ~a ~a ~a ~a ~a ~a\n" k (vector-ref c 0)
                              (vector-ref c 1) (vector-ref c 2) (vector-ref c 3)
                              (vector-ref c 4)))
                    (reverse (result-compiles r))))
        (iota units) rs))
    'replace))

;; Errors and failed checks go to stderr; the exit code says.
(define (report rs compiles)
  (let loop ([k 0] [rs rs] [good #t])
    (if (null? rs)
        good
        (let ([r (car rs)])
          (when (result-err r)
            (fprintf (current-error-port) "threads: unit ~a: error: ~a\n" k
                     (result-err r)))
          (unless (= (result-ok r) compiles)
            (fprintf (current-error-port) "threads: unit ~a: ~a of ~a checks ok\n"
                     k (result-ok r) compiles))
          (loop (+ k 1) (cdr rs)
                (and good (not (result-err r)) (= (result-ok r) compiles)))))))

(define (check-run-args units workers trip)
  (unless (or (<= workers 1) (= workers units))
    (fail "threads: WORKERS must be 0, 1 or UNITS"))
  (when (and (> workers 0) (not (threaded?)))
    (fail "threads: this Chez is not threaded"))
  (unless (string=? trip "default")
    (collect-trip-bytes (count-arg trip))))

(define (run-mode module expect units workers compiles trip unit0 out)
  (check-run-args units workers trip)
  (let* ([in (read-input module expect)]
         [unit! (lambda (k t0 r)
                  (safe-unit! (compile-work in (+ unit0 k)) compiles t0 r))])
    (let-values ([(s rs) (timed-run unit! units workers)])
      (write-out out s rs units workers compiles trip)
      (unless (report rs compiles) (exit 1)))))

;; ---- prof mode (T04)

;; Controls: a pseudo-compile of about the work of one compile, of one
;; kind only. Sizes are fixed, so 1 thread and 4 threads do the same.
;; compute: a fixnum loop, no allocation.
(define compute-steps 10000000)
;; alloc: alloc-rounds lists of alloc-len pairs (16 bytes each), about
;; the 65 MB one compile allocates. Each list is garbage at once.
(define alloc-rounds 4000)
(define alloc-len 1000)
;; intern: intern-count fresh symbols, each interned twice (string->symbol
;; on a new name, then again on the same name for the check).
(define intern-count 8000)

;; sum of j + i for j below n.
(define (sum-to n i)
  (let loop ([j 0] [s 0])
    (if (fx= j n) s (loop (fx+ j 1) (fx+ s (fx+ j i))))))

(define (compute-work)
  (let ([n compute-steps])
    (make-work
      (lambda (i) (sum-to n i))
      (lambda (i v) (= v (+ (quotient (* n (- n 1)) 2) (* n i)))))))

;; The list (i i+1 ... i+n-1), built from the end.
(define (num-list n i)
  (let loop ([j (fx- n 1)] [xs '()])
    (if (fx< j 0) xs (loop (fx- j 1) (cons (fx+ j i) xs)))))

(define (list-sum xs)
  (let loop ([xs xs] [s 0])
    (if (null? xs) s (loop (cdr xs) (fx+ s (car xs))))))

(define (alloc-work)
  (let ([rounds alloc-rounds] [n alloc-len])
    (make-work
      (lambda (i)
        (let loop ([k 0] [s 0])
          (if (fx= k rounds)
              s
              (loop (fx+ k 1) (fx+ s (list-sum (num-list n i)))))))
      (lambda (i v)
        (= v (* rounds (+ (quotient (* n (- n 1)) 2) (* n i))))))))

;; Names are unique per unit u and call i, so threads never share one.
(define (intern-name u i j)
  (string-append "vhc-p" (number->string u) "-" (number->string i) "-"
                 (number->string j)))

(define (intern-work u)
  (let ([n intern-count])
    (make-work
      (lambda (i)
        (let loop ([j 0] [good 0])
          (if (fx= j n)
              good
              (let* ([s (string->symbol (intern-name u i j))]
                     [t (string->symbol (intern-name u i j))])
                (loop (fx+ j 1) (if (eq? s t) (fx+ good 1) good))))))
      (lambda (i v) (= v n)))))

;; Kernel counters of the calling thread: run and run-queue wait ns
;; (schedstat), voluntary and involuntary context switches (status).
;; Invariant: a field is -1 when it could not be read, else >= 0. A
;; spike, so a number and not an opt; profile.sh drops -1 lines.
(define-record-type sched
  (fields run rqwait vol nonvol)
  (sealed #t))

;; An unreadable file (no /proc here) reads as no lines.
(define (read-lines file)
  (guard (c [(i/o-error? c) '()])
    (call-with-input-file file
      (lambda (p)
        (let loop ([ls '()])
          (let ([l (get-line p)])
            (if (eof-object? l) (reverse ls) (loop (cons l ls)))))))))

;; The words of a line, split at spaces and tabs.
(define (words s)
  (let loop ([cs (string->list s)] [w '()] [ws '()])
    (define (push) (if (null? w) ws (cons (list->string (reverse w)) ws)))
    (cond
      [(null? cs) (reverse (push))]
      [(memv (car cs) '(#\space #\tab)) (loop (cdr cs) '() (push))]
      [else (loop (cdr cs) (cons (car cs) w) ws)])))

(define (word-num ws i)
  (if (> (length ws) i)
      (let ([n (string->number (list-ref ws i))]) (if n n -1))
      -1))

;; The number after "KEY:" in a status file, or -1.
(define (status-num lines key)
  (let loop ([ls lines])
    (cond
      [(null? ls) -1]
      [(let ([ws (words (car ls))]) (and (pair? ws) (string=? (car ws) key)))
       (word-num (words (car ls)) 1)]
      [else (loop (cdr ls))])))

(define (read-sched)
  (let ([st (read-lines "/proc/thread-self/schedstat")]
        [ss (read-lines "/proc/thread-self/status")])
    (let ([w (if (pair? st) (words (car st)) '())])
      (make-sched (word-num w 0) (word-num w 1)
                  (status-num ss "voluntary_ctxt_switches:")
                  (status-num ss "nonvoluntary_ctxt_switches:")))))

;; b - a field by field; -1 if either is -1.
(define (sched-diff b a)
  (define (d f) (if (or (< (f a) 0) (< (f b) 0)) -1 (- (f b) (f a))))
  (make-sched (d sched-run) (d sched-rqwait) (d sched-vol) (d sched-nonvol)))

;; Per unit: its sched delta, its Chez thread id and its sampler counts
;; (frame name -> samples; empty if SAMPLE is 0).
(define-record-type extra
  (fields (mutable sched) (mutable ctid) samples)
  (sealed #t))

;; ---- Sampler (E6)
;; A timer interrupt every N ticks (timer-interrupt-handler and the
;; timer are per thread, csug system.stex), so each unit has its own
;; handler and table: no shared state. The handler takes the
;; continuation and counts the name of the first named frame under its
;; own (anonymous lambdas have none). Ticks run only in Scheme code, so
;; a thread blocked in C takes no samples. call/cc is fine here: this
;; is a spike, not compiler code.
(define sample-depth 10)

;; A frame we count: it has a name, and it is not $event-and-resume
;; (Chez's code that runs the handler when the interrupt comes in some
;; library code, like map).
(define (counted-name? name)
  (and (string? name)
       (not (and (>= (string-length name) 6)
                 (string=? (substring name 0 6) "$event")))))

;; The name of the first counted frame below the handler's own. A
;; sentinel, "(none)", when there is none within sample-depth frames
;; (a spike: profile.sh counts it as one more name). No spaces (lines
;; are split at spaces).
(define (frame-name k)
  (let loop ([o ((inspect/object k) 'link)] [i 0])
    (if (or (= i sample-depth) (not (eq? (o 'type) 'continuation)))
        "(none)"
        (let ([name ((o 'code) 'name)])
          (if (counted-name? name)
              (list->string (map (lambda (c) (if (char-whitespace? c) #\_ c))
                                 (string->list name)))
              (loop (o 'link) (+ i 1)))))))

;; (thunk) with the sampler on, counts into tab. The timer is not
;; stopped on a non-local exit: thunk is safe-unit!, which catches
;; every error, so it always returns.
(define (with-sampler ticks tab thunk)
  (parameterize ([timer-interrupt-handler
                  (lambda ()
                    (let ([name (call/cc frame-name)])
                      (hashtable-update! tab name (lambda (n) (+ n 1)) 0)
                      (set-timer ticks)))])
    (set-timer ticks)
    (thunk)
    (set-timer 0)))

;; The collections, newest first: #(ctid t0 t1 cpu), t0/t1 monotonic
;; ns, cpu the time-process difference (all sweeper threads too).
;; A top-level variable set! by the handler: collect-request-handler
;; is global and takes no arguments, so it has nowhere else to put it.
(define gc-log '())

;; collect-request-handler is global, and the last thread to reach
;; the rendezvous runs it, under the tc-mutex, with the others stopped
;; (s/7.ss $collect-rendezvous). So the set! needs no lock.
(define (wrap-collect-handler!)
  (let ([old (collect-request-handler)])
    (collect-request-handler
      (lambda ()
        (let ([t0 (now-ns)] [c0 (process-ns)])
          (old)
          (let ([t1 (now-ns)] [c1 (process-ns)])
            (set! gc-log (cons (vector (get-thread-id) t0 t1 (- c1 c0))
                               gc-log))))))))

;; The extra lines, appended to run's:
;;   t0 NS                                the run's start, monotonic ns
;;                                        (system-wide: lines up the
;;                                        processes of proc4)
;;   sched K RUN RQWAIT VOL NONVOL CTID   deltas over unit K; CTID its
;;                                        Chez thread id (0 = main)
;;   gc N CTID T0 T1 CPU                  collection N, run by thread
;;                                        CTID; T0 T1 from the run's start
;;   sample K NAME COUNT                  sampler: COUNT samples of unit K
;;                                        in a frame named NAME
(define (write-prof out s xs)
  (with-output-to-file out
    (lambda ()
      (printf "t0 ~a\n" (summary-t0 s))
      (for-each
        (lambda (k x)
          (let ([d (extra-sched x)])
            (printf "sched ~a ~a ~a ~a ~a ~a\n" k (sched-run d) (sched-rqwait d)
                    (sched-vol d) (sched-nonvol d) (extra-ctid x))))
        (iota (length xs)) xs)
      (for-each
        (lambda (n g)
          (printf "gc ~a ~a ~a ~a ~a\n" n (vector-ref g 0)
                  (- (vector-ref g 1) (summary-t0 s))
                  (- (vector-ref g 2) (summary-t0 s)) (vector-ref g 3)))
        (iota (length gc-log)) (reverse gc-log))
      (for-each
        (lambda (k x)
          (let ([tab (extra-samples x)])
            (for-each (lambda (name)
                        (printf "sample ~a ~a ~a\n" k name
                                (hashtable-ref tab name 0)))
                      (sort string<? (vector->list (hashtable-keys tab))))))
        (iota (length xs)) xs))
    'append))

;; (work-for name module expect) gives (new u): the work of unit u.
;; Only compile reads the module.
(define (work-for name module expect)
  (cond
    [(string=? name "compile")
     (let ([in (read-input module expect)]) (lambda (u) (compile-work in u)))]
    [(string=? name "compute") (lambda (u) (compute-work))]
    [(string=? name "alloc") (lambda (u) (alloc-work))]
    [(string=? name "intern") (lambda (u) (intern-work u))]
    [else (fail (format #f "threads: unknown WORK: ~a" name))]))

(define (prof-mode module expect units workers compiles trip unit0 out
                   wname sample own)
  (check-run-args units workers trip)
  (unless (<= own 1) (fail "threads: OWN must be 0 or 1"))
  (when (and (= own 1) (not (top-level-bound? 'thread-preserve-ownership!)))
    (fail "threads: no thread-preserve-ownership! in this Chez"))
  (let* ([new (work-for wname module expect)]
         [xs (map (lambda (k) (make-extra #f -1 (make-hashtable string-hash
                                                               string=?)))
                  (iota units))]
         [unit! (lambda (k t0 r)
                  (let ([x (list-ref xs k)])
                    (when (= own 1)
                      ((top-level-value 'thread-preserve-ownership!)))
                    (extra-ctid-set! x (get-thread-id))
                    (let ([s0 (read-sched)]
                          [go (lambda ()
                                (safe-unit! (new (+ unit0 k)) compiles t0 r))])
                      (if (= sample 0)
                          (go)
                          (with-sampler sample (extra-samples x) go))
                      (extra-sched-set! x (sched-diff (read-sched) s0)))))])
    (wrap-collect-handler!)
    (let-values ([(s rs) (timed-run unit! units workers)])
      (write-out out s rs units workers compiles trip)
      (write-prof out s xs)
      (unless (report rs compiles) (exit 1)))))

(let ([args (command-line-arguments)])
  (define (arg i) (list-ref args i))
  (when (null? args) (fail "usage: threads.ss MODE ARG..."))
  (let ([mode (car args)])
    (cond
      [(string=? mode "run")
       (unless (= (length args) 9) (fail "threads: run wants 8 arguments"))
       (run-mode (arg 1) (arg 2) (count-arg (arg 3)) (count-arg (arg 4))
                 (count-arg (arg 5)) (arg 6) (count-arg (arg 7)) (arg 8))]
      ;; args has the mode too: 11 arguments are 12 elements.
      [(string=? mode "prof")
       (unless (= (length args) 12) (fail "threads: prof wants 11 arguments"))
       (prof-mode (arg 1) (arg 2) (count-arg (arg 3)) (count-arg (arg 4))
                  (count-arg (arg 5)) (arg 6) (count-arg (arg 7)) (arg 8)
                  (arg 9) (count-arg (arg 10)) (count-arg (arg 11)))]
      [else (fail (format #f "threads: unknown mode: ~a" mode))])))
