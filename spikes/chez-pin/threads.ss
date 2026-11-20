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

;; One unit: COMPILES compile + check calls under one name. Each compile
;; replaces the library of the last one. The check runs here, in the
;; thread that made the code (csug, threads). t0 is the run's start.
(define (run-unit! in u compiles t0 r)
  (let ([name (unit-name u)]
        [form (unit-form in u)]
        [cpu0 (thread-ns)])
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
                 [_ (compile form (interaction-environment))]
                 [b (now-ns)]
                 [c1 (thread-ns)]
                 [f (eval `(let () (import (only ,name ,(input-fun in)))
                             ,(input-fun in))
                          (interaction-environment))]
                 [v (f 7)]
                 [c (now-ns)])
            (result-compiles-set! r (cons (vector i (- a t0) (- b t0) (- c1 c0)
                                                  (getcpu))
                                          (result-compiles r)))
            (result-compile-set! r (+ (result-compile r) (- b a)))
            (result-check-set! r (+ (result-check r) (- c b)))
            (result-total-set! r (+ (result-total r) 1))
            (when (equal? v (input-want in))
              (result-ok-set! r (+ (result-ok r) 1)))
            (loop (+ i 1))))))
    (result-cpu-set! r (- (thread-ns) cpu0))
    (result-end-set! r (- (now-ns) t0))))

;; run-unit!, with an error stored in r instead of raised: a Chez thread
;; that dies with an unhandled exception is not safe to rely on.
(define (safe-unit! in u compiles t0 r)
  (guard (c [#t (result-err-set! r (call-with-string-output-port
                                     (lambda (p) (display-condition c p))))])
    (run-unit! in u compiles t0 r)))

;; ---- The timing

(define-record-type summary
  (fields wall pcpu gc-count gc-cpu gc-real alloc live)
  (sealed #t))

;; A full collect: every generation, so bytes-allocated after it is
;; the live heap.
(define (collect-all) (collect (collect-maximum-generation)))

;; The units in a row, in this thread.
(define (units-in-row! in units compiles unit0 t0 rs)
  (for-each (lambda (k r) (safe-unit! in (+ unit0 k) compiles t0 r))
            (iota units) rs))

;; One forked thread per unit; returns when all are joined.
(define (units-on-threads! in units compiles unit0 t0 rs)
  (let loop ([k 0] [rs rs] [ts '()])
    (if (null? rs)
        (for-each thread-join ts)
        (let ([u (+ unit0 k)] [r (car rs)])
          (loop (+ k 1) (cdr rs)
                (cons (fork-thread (lambda () (safe-unit! in u compiles t0 r)))
                      ts))))))

;; Runs the units and returns (values summary results).
(define (timed-run in units workers compiles unit0)
  (let ([rs (map (lambda (k) (new-result)) (iota units))])
    (collect-all)
    (let* ([s0 (statistics)]
           [p0 (process-ns)]
           [t0 (now-ns)])
      (cond
        [(= workers 0) (units-in-row! in units compiles unit0 t0 rs)]
        [(= workers 1)
         (thread-join
           (fork-thread (lambda () (units-in-row! in units compiles unit0 t0 rs))))]
        [else (units-on-threads! in units compiles unit0 t0 rs)])
      (let* ([t1 (now-ns)]
             [p1 (process-ns)]
             [d (sstats-difference (statistics) s0)])
        (collect-all)
        (values (make-summary (- t1 t0) (- p1 p0) (sstats-gc-count d)
                              (time->ns (sstats-gc-cpu d))
                              (time->ns (sstats-gc-real d)) (sstats-bytes d)
                              (bytes-allocated))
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

(define (run-mode module expect units workers compiles trip unit0 out)
  (unless (or (<= workers 1) (= workers units))
    (fail "threads: WORKERS must be 0, 1 or UNITS"))
  (when (and (> workers 0) (not (threaded?)))
    (fail "threads: this Chez is not threaded"))
  (unless (string=? trip "default")
    (collect-trip-bytes (count-arg trip)))
  (let ([in (read-input module expect)])
    (let-values ([(s rs) (timed-run in units workers compiles unit0)])
      (write-out out s rs units workers compiles trip)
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
      [else (fail (format #f "threads: unknown mode: ~a" mode))])))
