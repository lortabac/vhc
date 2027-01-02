;;; Spike m4-micro (M4/S07.T03a): the micro benchmarks of the shipped
;;; runtime. run.sh runs one process per group, against the objects
;;; of make build (build/obj, build/gen). No patches. The export part
;;; is export.ss (a compiled program).
;;; Usage: scheme --script bench.ss GROUP ROUNDS N LIB
;;;   GROUP   force, ffi-calls, ffi-dyn, callback, mask or event
;;;   ROUNDS  timed rounds
;;;   N       ops per timed run (event: of the tick loops; the $event
;;;           call loop does N/10)
;;;   LIB     the C helper (m4.c), built by run.sh
;;; Method: one untimed warm-up of each job, then ROUNDS rounds. The
;;; jobs come in units (a config pair that is compared, or one job).
;;; Each round runs every unit once, the unit order rotated by r - 1;
;;; inside a unit the order is reversed in even rounds (ABBA). Before
;;; each run a collect (prep), then the monotonic clock. Bytes come
;;; from (bytes-allocated) + (bytes-deallocated).
;;; stdout:
;;;   H key value...
;;;   B group config shape round ns_per_op bytes_per_op gcs
;;;   T group config shape round ticks expiries ops  (event only)
;;;   M what value unit
;;; A failed check prints an H error row and exits 1.

(import (vhc runtime thunk) (vhc runtime thread) (vhc runtime sched)
        (vhc runtime mvar) (vhc runtime control) (vhc runtime callback)
        (only (vhc runtime ffi) foreign-call foreign-call-dynamic
              foreign-procedure-for set-safe-call-hooks!)
        (only (vhc runtime rtsflags) default-quantum-ns)
        (only (vhc runtime prims) prims-variant))

(define args (command-line-arguments))
(define group (string->symbol (list-ref args 0)))
(define rounds (string->number (list-ref args 1)))
(define n (string->number (list-ref args 2)))
(define lib (list-ref args 3))

;;; Helpers

(define (now-ns)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000000) (time-nanosecond t))))

(define (fix3 x) (format "~,3f" (inexact x)))
(define (fix6 x) (format "~,6f" (inexact x)))

(define (rotate xs k)
  (let ([k (mod k (length xs))]) (append (list-tail xs k) (list-head xs k))))

(define (bad what v)
  (printf "H\terror\t~a\t~s\n" what v)
  (flush-output-port (current-output-port))
  (exit 1))

;; Bytes allocated so far (bytes-allocated alone is the heap's size).
(define (bytes-so-far) (+ (bytes-deallocated) (bytes-allocated)))

(define (full-collect!) (collect (collect-maximum-generation)))

;; The timer's ticks left, the timer left as it was. 0: off.
(define (peek-timer) (let ([r (set-timer 0)]) (set-timer r) r))

;; k(k-1)/2: the sum of 0 ... k-1.
(define (tri k) (quotient (* k (- k 1)) 2))

;;; Jobs and rounds

;; One timed thing. go: (go k) does k ops and gives a checksum. expect:
;; (expect k) is that checksum. prep: run before the clock (a
;; collect). pre: run right before the clock, gives a state. post:
;; (post state) right after the clock: #f, or (ticks expiries) for a T
;; row. check: (check) after each run, #t if fine.
(define-record-type job
  (fields group config shape ops go expect prep pre post check)
  (nongenerative m4:job)
  (sealed #t))

(define (no-pre) #f)
(define (no-post state) #f)
(define (no-check) #t)

(define (simple-job group config shape ops go expect check)
  (make-job group config shape ops go expect collect no-pre no-post check))

;; As simple-job, with a full collect before each run (S11's prep).
(define (full-job group config shape ops go expect check)
  (make-job group config shape ops go expect full-collect! no-pre no-post check))

(define (job-name j) (format "~a/~a/~a" (job-group j) (job-config j) (job-shape j)))

;; One timed run of j: ns per op, bytes per op, collections, post's
;; value.
(define (timed j)
  (let ([k (job-ops j)])
    ((job-prep j))
    (let* ([b0 (bytes-so-far)] [g0 (collections)]
           [state ((job-pre j))]
           [t0 (now-ns)]
           [acc ((job-go j) k)]
           [t1 (now-ns)]
           [post-value ((job-post j) state)]
           [g1 (collections)] [b1 (bytes-so-far)])
      (unless (= acc ((job-expect j) k))
        (bad (string-append (job-name j) ": checksum") acc))
      (unless ((job-check j))
        (bad (string-append (job-name j) ": check after the run") 0))
      (values (/ (- t1 t0) k) (/ (- b1 b0) k) (- g1 g0) post-value))))

;; The rounds of units (lists of jobs): the warm-up, then ROUNDS
;; rounds, ABBA inside a unit. Prints B rows, and T rows for jobs
;; whose post gives ticks. Even rotation wants ROUNDS a multiple of
;; the unit count (run.sh's sizes are).
(define (time-units units)
  (for-each (lambda (u) (for-each timed u)) units)
  (let loop ([r 1])
    (when (<= r rounds)
      (for-each
       (lambda (u)
         (for-each
          (lambda (j)
            (let-values ([(ns bytes gcs post-value) (timed j)])
              (printf "B\t~a\t~a\t~a\t~a\t~a\t~a\t~a\n" (job-group j) (job-config j)
                      (job-shape j) r (fix6 ns) (fix3 bytes) gcs)
              (when post-value
                (printf "T\t~a\t~a\t~a\t~a\t~a\t~a\t~a\n" (job-group j) (job-config j)
                        (job-shape j) r (car post-value) (cadr post-value) (job-ops j)))))
          (if (even? r) (reverse u) u)))
       (rotate units (- r 1)))
      (loop (+ r 1)))))

;; Every job its own unit.
(define (time-jobs js) (time-units (map list js)))

;; Runs (f) in a forked green thread at quantum q; main blocks on an
;; MVar. As spikes/s11-callbacks/bench.ss. Sets the quantum back to
;; the default after.
(define (in-thread! q f)
  (set-scheduler-quantum! q)
  (let ([m (prim:newMVar^)])
    (prim:fork^ (lambda (s) (f) (prim:putMVar^ m 0) 0))
    (prim:takeMVar^ m))
  (set-scheduler-quantum! default-quantum-ns))

;; eval at the level make build compiles the runtime at (2), without
;; inspector information, as s10's bench did: the loops see what
;; generated code sees.
(define (eval-as-built form)
  (parameterize ([optimize-level 2] [generate-inspector-information #f])
    (eval form)))

;;; Part 1: force (main thread, the timer off)

;; chez-pin's force-claim and force-on, verbatim from
;; spikes/s10-resume/bench.ss pin-lib (itself a copy of
;; spikes/chez-pin/micro.ss), with its records. Only the library name
;; differs.
(define pin-lib
  '(library (m4 bench pin)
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

;; The two loops, in a library that imports from, so make-thunk1 and
;; thunk? are inlined as in generated code. From
;; spikes/s10-resume/bench.ss loops-lib: A is S01.T05's loop (a fresh
;; thunk1 through a box, generic +), B chez-pin's loop-update. The box
;; and the vector come from outside, so the last thunk can be checked.
(define (force-loops name from force)
  `(library (m4 loops ,name)
     (export run-a run-b)
     (import (chezscheme) (only ,from make-thunk1 thunk? ,force))
     (define (shape-a force mk n cell)
       (let ([code (lambda (t fv1) fv1)])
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
     (define (run-a n cell) (shape-a ,force (lambda (c i) (make-thunk1 c i)) n cell))
     (define (run-b n box) (loop-update (vector ,force) (vector trivial-code) box n))))

;; Shape B as codegen emits a force: a call of the imported whnf.
(define whnf-loops
  '(library (m4 loops whnf)
     (export run-b)
     (import (chezscheme) (only (vhc runtime thunk) make-thunk1 whnf))
     (define (trivial-code t fv) fv)
     (define (loop-whnf code-cell box n)
       (let loop ([i 0] [acc 0])
         (if (fx= i n)
             acc
             (let ([t (make-thunk1 (vector-ref code-cell 0) i)])
               (vector-set! box 0 t)
               (loop (fx+ i 1) (fx+ acc (whnf (vector-ref box 0))))))))
     (define (run-b n box) (loop-whnf (vector trivial-code) box n))))

;; A thunk's code field, for both record kinds (field 0 of the parent).
(define (code-of t)
  ((record-accessor (record-type-parent (record-rtd t)) 0) t))

(define (force-part)
  (eval-as-built pin-lib)
  ;; master-1 and master-2 are the same code on purpose: the control.
  (eval-as-built (force-loops 'master-1 '(vhc runtime thunk) 'force-thunk))
  (eval-as-built (force-loops 'master-2 '(vhc runtime thunk) 'force-thunk))
  (eval-as-built (force-loops 'on '(m4 bench pin) 'force-on))
  (eval-as-built (force-loops 'claim '(m4 bench pin) 'force-claim))
  (eval-as-built whnf-loops)
  (let ([cell (box #f)] [vec (vector #f)])
    ;; After a run: the last thunk is evaluated, the timer is still
    ;; off, and for the shipped force the update list is empty (pin-lib
    ;; has its own head, not exported).
    (define (shipped? config) (memq config '(master-1 master-2 whnf)))
    (define (check-of config last)
      (lambda ()
        (and (not (code-of (last)))
             (= 0 (peek-timer))
             (or (not (shipped? config)) (not (update-list-head))))))
    (define (lib-ref config what)
      (eval what (environment (list 'm4 'loops config))))
    (define (job-a config)
      (let ([run (lib-ref config 'run-a)])
        (simple-job 'force config 'A n (lambda (k) (run k cell)) tri
                    (check-of config (lambda () (unbox cell))))))
    (define (job-b config)
      (let ([run (lib-ref config 'run-b)])
        (simple-job 'force config 'B n (lambda (k) (run k vec)) tri
                    (check-of config (lambda () (vector-ref vec 0))))))
    (unless (= 0 (peek-timer)) (bad "force: timer on at the start" (peek-timer)))
    (time-jobs (append (map job-a '(master-1 master-2 on claim))
                       (map job-b '(master-1 master-2 whnf on claim))))))

;;; Part 2: ffi (a forked thread, the default quantum)

;; k calls of (f), the sum of its results.
(define (calls-of f)
  (lambda (k)
    (let loop ([i 0] [acc 0])
      (if (fx= i k) acc (loop (fx+ i 1) (+ acc (f)))))))

;; k calls of (f -i), the sum of its results.
(define (calls-of-1 f)
  (lambda (k)
    (let loop ([i 0] [acc 0])
      (if (fx= i k) acc (loop (fx+ i 1) (+ acc (f (fx- 0 i))))))))

;; A bench copy of a safe getpid: ffi's errno-call-body (ffi.sls) for
;; no args, with its own errno box, between sched's hooks (copy-enter!
;; below). The level-3 foreign-set! is part of the copy. conv is the
;; calling convention: () for a plain __errno call, as the shipped
;; 'safe; (__collect_safe) for the one D305 compared (M12 would need
;; it: the OS thread is let go during the call).
(define (getpid-copy conv errno-addr)
  (as-foreign-call
   ((eval `(lambda (cell addr enter leave)
             (let ([p (foreign-procedure ,@conv __errno "getpid" () integer-32)])
               (lambda ()
                 (enter ,status-blocked-on-foreign-call)
                 (($primitive 3 foreign-set!) 'int addr 0 (unbox cell))
                 (let-values ([(r e) (p)])
                   (set-box! cell e)
                   (leave)
                   r))))
          (scheme-environment))
    (box 0) errno-addr copy-enter! copy-leave!)))

;; p0 behind foreign-call's wrapper for no args (build-foreign-call in
;; ffi.sls): a closure that gets p0 at the first call.
(define (as-foreign-call p0)
  (let ([proc #f])
    (define (get) (or proc (begin (set! proc p0) p0)))
    (lambda () ((get)))))

;; The same for one arg. abs-old is this: s05-errno's shape of
;; foreign-call before errno.
(define (as-foreign-call-1 p0)
  (let ([proc #f])
    (define (get) (or proc (begin (set! proc p0) p0)))
    (lambda (a) ((get) a))))

;; The copy's hooks: as ffi's safe-enter! and safe-leave!, a call of
;; a hook variable, here set to sched's hooks. So the copy pays the
;; same indirection as the shipped call.
(define enter-hook safe-call-enter!)
(define leave-hook safe-call-leave!)
(define (copy-enter! status) (enter-hook status))
(define (copy-leave!) (leave-hook))

(define (status-ok?) (= (thread-status (current-thread)) status-running))

;; One safe call between counting hooks: enter and leave once each.
;; Then sched's hooks again.
(define (hooks-check! safe)
  (let ([enters 0] [leaves 0])
    (set-safe-call-hooks! (lambda (st) (set! enters (+ enters 1)) (safe-call-enter! st))
                          (lambda () (set! leaves (+ leaves 1)) (safe-call-leave!)))
    (safe)
    (set-safe-call-hooks! safe-call-enter! safe-call-leave!)
    (unless (and (= enters 1) (= leaves 1)) (bad "ffi: hooks" (list enters leaves)))
    (unless (status-ok?) (bad "ffi: status after the hooks check" 0))))

;; Every ffi run has a full collect first (S11's prep): cs+hooks
;; leaves a lock pair per call, freed only by a collection of its
;; generation.
(define (ffi-calls-part)
  (let* (;; unsafe-1 and unsafe-2 are the same code on purpose: the
         ;; control.
         [unsafe-1 (foreign-call "getpid" '() 'int32)]
         [unsafe-2 (foreign-call "getpid" '() 'int32)]
         [safe (foreign-call "getpid" '() 'int32 'safe)]
         [pid (unsafe-1)]
         [errno-addr ((foreign-procedure-for "__errno_location" '() 'addr))]
         [plain+hooks (getpid-copy '() errno-addr)]
         [cs+hooks (getpid-copy '(__collect_safe) errno-addr)]
         ;; The s05-errno shapes. abs-unsafe and abs-vhc are both
         ;; foreign-call (the same code: one is the other's control);
         ;; abs-old is the raw procedure behind a closure.
         [abs-unsafe (foreign-call "abs" '(int32) 'int32)]
         [abs-old (as-foreign-call-1 (foreign-procedure-for "abs" '(int32) 'int32))]
         [abs-vhc (foreign-call "abs" '(int32) 'int32)])
    (define (pid-sum k) (* k pid))
    (define (getpid-job config f)
      (full-job 'ffi config '- n (calls-of f) pid-sum status-ok?))
    (define (abs-job config f) (full-job 'ffi config '- n (calls-of-1 f) tri status-ok?))
    (hooks-check! safe)
    (time-jobs (list (getpid-job 'unsafe-1 unsafe-1)
                     (getpid-job 'unsafe-2 unsafe-2)
                     (getpid-job 'safe safe)
                     (getpid-job 'plain+hooks plain+hooks)
                     (getpid-job 'cs+hooks cs+hooks)
                     (abs-job 'abs-unsafe abs-unsafe)
                     (abs-job 'abs-old abs-old)
                     (abs-job 'abs-vhc abs-vhc)))))

;; Its own process: dyn allocates (16 bytes per call here). With an
;; unsafe call next to it (ABBA), so dyn - unsafe pairs up.
(define (ffi-dyn-part)
  (let* ([unsafe (foreign-call "getpid" '() 'int32)]
         [pid (unsafe)]
         [dyn (foreign-call-dynamic '() 'int32 'unsafe)]
         [addr (foreign-entry "getpid")])
    (define (pid-sum k) (* k pid))
    (time-units
     (list (list (full-job 'ffi 'dyn '- n (calls-of (lambda () (dyn addr))) pid-sum
                           status-ok?)
                 (full-job 'ffi 'dyn-unsafe '- n (calls-of unsafe) pid-sum
                           status-ok?))))))

;;; Part 3: callback (a forked thread)

;; Full collects with the dead threads the guardian gave back dropped
;; (gc's step does that in a program; a tool has no step), until the
;; guardian gives none. A thread can come back a cycle late. From
;; spikes/s11-callbacks/bench.ss, made a loop (at most 10 rounds).
(define (drain-collect!)
  (let loop ([i 0])
    (full-collect!)
    (when (and (pair? (drain-unreachable-threads!)) (< i 10))
      (loop (+ i 1)))))

;; The heap's size after drain-collect!, twice: what the drained
;; threads held is freed only in the second pass (with one pass the
;; quick run read -190 KB for retained(10^4)).
(define (live-bytes) (drain-collect!) (drain-collect!) (bytes-allocated))

(define (callback-part)
  (let* ([entry (make-callback-entry "io int64 > int64" (lambda (x s) x))]
         [outer (foreign-call "m4_call1" '(addr int64) 'int64 'safe)]
         [count0 (callback-entry-count)])
    ;; k round trips: m4_call1(entry, i) = i + 1.
    (define (go k)
      (let loop ([i 0] [acc 0])
        (if (fx= i k) acc (loop (fx+ i 1) (+ acc (outer entry i))))))
    (define (check)
      (and (= 0 (incall-depth)) (= count0 (callback-entry-count)) (status-ok?)))
    ;; Live bytes after m round trips, less before; m round trips
    ;; first, so tables that grow once are grown. S11's retained.
    (define (retained m)
      (go m)
      (let ([b0 (live-bytes)])
        (go m)
        (- (live-bytes) b0)))
    (time-jobs (list (make-job 'callback 'incall '- n go
                               (lambda (k) (quotient (* k (+ k 1)) 2))
                               drain-collect! no-pre no-post check)))
    (printf "M\tretained-10^4\t~a\tbytes\n" (retained 10000))
    (printf "M\tretained-10^5\t~a\tbytes\n" (retained 100000))
    (unless (check) (bad "callback: after retained" 0))))

;;; Part 5: mask (main thread, the shipped control)

;; The shapes of spikes/s10-cont/bench.ss mask mode, plus base: the
;; same loop calling (lambda (io) (io 0)) through a vector cell. In a
;; library, so cp0 inlines as in generated code.
(define mask-loops
  '(library (m4 loops mask)
     (export run-mask run-bracket run-same run-handler run-base)
     (import (chezscheme)
             (only (vhc runtime control) prim:maskAsyncExceptions^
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
                           (prim:catch^
                            (lambda (s) (prim:unmaskAsyncExceptions^ (lambda (s) 1)))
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
                                     (lambda (e s) 1)))))))
     (define base-cell (vector (lambda (io) (io 0))))
     (define (run-base n)
       (let loop ([i 0] [acc 0])
         (if (fx= i n)
             acc
             (loop (fx+ i 1) (fx+ acc ((vector-ref base-cell 0) (lambda (s) 1)))))))))

(define (mask-part)
  (eval-as-built mask-loops)
  (let ([env (environment '(m4 loops mask))])
    (define (check)
      (let ([t (current-thread)])
        (and (null? (thread-handlers t)) (= 0 (thread-mask t)))))
    (define (mask-job shape name)
      (let ([run (eval name env)])
        (simple-job 'mask 'shipped shape n run (lambda (k) k) check)))
    (time-jobs (list (mask-job 'mask 'run-mask)
                     (mask-job 'bracket 'run-bracket)
                     (mask-job 'same 'run-same)
                     (mask-job 'handler 'run-handler)
                     (mask-job 'base 'run-base)))))

;;; Part 6: event (a forked thread, a far-off slice)

;; The shapes. bare.ss has the same three. call: k explicit calls of
;; Chez's event routine ($event), so each op is one event: the
;; measure. loop: 1 tick per iteration, no allocation, an event per
;; 1000 iterations. alloc: the same with one pair per iteration. loop
;; and alloc are the cross-check.
(define (call-shape k)
  ;; Its checksum is not a check (it gives (tri k) anyway); the 1000
  ;; ticks per call T check in rows.awk shows the calls ran.
  (let loop ([i 0])
    (if (fx= i k)
        (tri k)
        (begin
          (#%$event)
          (loop (fx+ i 1))))))

(define (loop-shape k)
  (let loop ([i 0] [acc 0])
    (if (fx= i k) acc (loop (fx+ i 1) (fx+ acc i)))))

(define alloc-cell (vector #f))

(define (alloc-shape k)
  (let loop ([i 0] [acc 0])
    (if (fx= i k)
        acc
        (begin
          (vector-set! alloc-cell 0 (cons i acc))
          (loop (fx+ i 1) (fx+ acc (car (vector-ref alloc-cell 0))))))))

;; A quantum that is surely not reached in a run (s4's off: an armed
;; timer that never fires).
(define far-quantum (expt 10 15))

;; The expiry config's quantum (0.1 ms): short, so a run has hundreds of
;; expiries (one per slice).
(define expiry-quantum-ns 100000)

(define (expiries-now) (let-values ([(e s) (timer-counts)]) e))

;; A slice of quantum q: sched arms it at the yield's switch-in.
(define (arm-slice! q)
  (set-scheduler-quantum! q)
  (prim:yield^))

(define (event-part)
  ;; armed: the timer as sched left it. Ticks from the timer, outside
  ;; the clock. No expiry may happen.
  (define (armed-pre) (cons (peek-timer) (expiries-now)))
  (define (armed-post state)
    (let ([r1 (peek-timer)])
      (unless (= (cdr state) (expiries-now))
        (bad "event: armed: an expiry" (expiries-now)))
      (list (- (car state) r1) 0)))
  ;; none: the timer off for the run, then back as it was. Nothing may
  ;; turn it on in between.
  (define (none-pre) (cons (set-timer 0) (expiries-now)))
  (define (none-post state)
    (let ([left (set-timer 0)])
      (set-timer (car state))
      (unless (= left 0) (bad "event: none: the timer was re-armed" left))
      (unless (= (cdr state) (expiries-now))
        (bad "event: none: an expiry" (expiries-now)))
      #f))
  ;; expiry: a slice of expiry-quantum-ns, so the run has expiries.
  ;; After it the far-off slice again.
  (define (expiry-pre) (arm-slice! expiry-quantum-ns) (expiries-now))
  (define (expiry-post e0)
    (let ([e (- (expiries-now) e0)])
      (arm-slice! far-quantum)
      (list 0 e)))
  (define (event-job config shape ops go pre post)
    (make-job 'event config shape ops go tri collect pre post no-check))
  (define calls (quotient n 10))
  (arm-slice! far-quantum)
  (let ([r0 (peek-timer)])
    (unless (> r0 (expt 10 12)) (bad "event: armed slice too short" r0)))
  (time-units
   (list (list (event-job 'armed 'call calls call-shape armed-pre armed-post)
               (event-job 'none 'call calls call-shape none-pre none-post))
         ;; expiry between armed and none: it pairs with armed.
         (list (event-job 'armed 'loop n loop-shape armed-pre armed-post)
               (event-job 'expiry 'loop n loop-shape expiry-pre expiry-post)
               (event-job 'none 'loop n loop-shape none-pre none-post))
         (list (event-job 'armed 'alloc n alloc-shape armed-pre armed-post)
               (event-job 'none 'alloc n alloc-shape none-pre none-post)))))

;;; The objfile rows

;; One H row per (vhc runtime ...) library: where its object came
;; from, #f if Chez loaded the source.
(define (objfile-rows)
  (for-each
   (lambda (l)
     (when (and (>= (length l) 2) (eq? (car l) 'vhc) (eq? (cadr l) 'runtime))
       (printf "H\tobjfile\t~s\t~a\n" l (library-object-filename l))))
   (library-list)))

;;; Main

(printf "H\tgroup\t~a\n" group)
(printf "H\trounds\t~a\n" rounds)
(printf "H\tops\t~a\n" n)
(printf "H\tprims-variant\t~a\n" prims-variant)
(load-shared-object lib)

(case group
  [(force) (force-part)]
  [(ffi-calls) (in-thread! default-quantum-ns ffi-calls-part)]
  [(ffi-dyn) (in-thread! default-quantum-ns ffi-dyn-part)]
  [(callback) (in-thread! default-quantum-ns callback-part)]
  [(mask) (mask-part)]
  [(event) (in-thread! default-quantum-ns event-part)]
  [else (bad "usage: bad group" group)])

(objfile-rows)
(flush-output-port (current-output-port))
