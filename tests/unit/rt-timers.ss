;;; Tests for delay#, waitRead# and waitWrite# in (vhc runtime sched):
;;; the sleepers, the IO waiters, the rounds, the idle loop, EINTR,
;;; errno, the S02 hook (Note [Timers and IO]). An rt- test: make test
;;; runs it against both variants.
;;;
;;; This file's thread is the main thread. Children record what they
;;; see and main checks it (see rt-sched.ss's header). It sets
;;; base-exception-handler like rt-preempt.ss, and restores it and the
;;; quantum at the end.
;;;
;;; Every wait is bounded: a watchdog sleeper or a spin limit, so a
;;; broken wake fails a check instead of hanging. Timing checks are
;;; lower bounds (never early) plus generous upper bounds. Main never
;;; blocks with no waiter left: the idle loop's errors would go to
;;; base-exception-handler.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime sched)
        (vhc runtime control)
        (vhc runtime thread)
        (vhc runtime mvar)
        (only (vhc runtime ffi) foreign-call)
        (only (vhc runtime prims) prims-variant))

;;; Helpers

;; Chez errors seen in forked threads, as text.
(define child-errors '())

(define old-handler (base-exception-handler))

(define old-quantum (scheduler-quantum))

;; The text of the condition (or other value) c.
(define (text-of c)
  (call-with-string-output-port
   (lambda (p) (if (condition? c) (display-condition c p) (write c p)))))

;; A Chez error in a forked thread is recorded and ends the thread.
;; Anything else goes to Chez's handler.
(define (report c)
  (let ([t (current-thread)])
    (cond
      [(and t (not (main-thread? t)))
       (set! child-errors (cons (text-of c) child-errors))
       (thread-exit! status-died)]
      [else (old-handler c)])))

(base-exception-handler (lambda (c) (handle-uncaught! c report)))

;; The monotonic clock in ns.
(define (now-ns)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000000) (time-nanosecond t))))

(define ms 1000000)

;; The ticks left on the timer, 0 if it is off.
(define (timer-left)
  (disable-interrupts)
  (let ([n (set-timer 0)])
    (set-timer n)
    (enable-interrupts)
    n))

;; Turns the timer off: only yields, blocks and exits switch.
(define (timer-off!)
  (disable-interrupts)
  (set-timer 0)
  (enable-interrupts))

;; Sets the quantum and starts a slice with it.
(define (quantum! ns)
  (set-scheduler-quantum! ns)
  (prim:yield^))

;; Forks f with the timer off after, so only main's yields and blocks
;; switch. Gives the thread.
(define (fork-quiet! f)
  (disable-interrupts)
  (let ([t (prim:fork^ (act f))])
    (set-timer 0)
    (enable-interrupts)
    t))

;; Spins with no yield until the clock reaches end-ns, or 5 s pass.
(define (spin-to! end-ns)
  (let ([limit (+ (now-ns) (* 5000 ms))])
    (let loop ()
      (let ([t (now-ns)])
        (when (and (< t end-ns) (< t limit)) (loop))))))

;; Sleeps main 1 ms at a time until it is the only live thread, at
;; most n times. #t if it got there.
(define (settle! n)
  (let loop ([i 0])
    (cond
      [(= (live-thread-count) 1) #t]
      [(= i n) #f]
      [else (prim:delay^ 1000) (loop (+ i 1))])))

;; A thread that sleeps 10 ms at a time until (done?) or n ms passed.
;; Then, if not done, it calls (rescue!) and sets watchdog-fired?.
(define watchdog-fired? #f)
(define (watchdog! n done? rescue!)
  (prim:fork^
   (act (lambda ()
          (let loop ([i 0])
            (cond
              [(done?) (void)]
              [(>= i n) (set! watchdog-fired? #t) (rescue!)]
              [else (prim:delay^ 10000) (loop (+ i 10))]))))))

;; A thread that sleeps n ms in one delay#, then, unless cancel-watchdog!
;; woke it first, calls (rescue!) and sets watchdog-fired?. One sleep:
;; the thread does not run while main waits idle. Gives the thread.
(define (long-watchdog! n rescue!)
  (fork-quiet! (lambda ()
                 (unless (eq? (prim:delay^ (* n 1000)) 'cancel)
                   (set! watchdog-fired? #t)
                   (rescue!)))))

;; Wakes the long watchdog t with 'cancel, if it still sleeps.
(define (cancel-watchdog! t)
  (disable-interrupts)
  (when (remove-from-waiters! t) (wake! t 'cancel))
  (enable-interrupts))

;; Wakes t if it still sleeps or waits on IO.
(define (rescue! t)
  (disable-interrupts)
  (when (remove-from-waiters! t) (wake! t 0))
  (enable-interrupts))

;; The number of values thunk returns.
(define (value-count thunk) (length (call-with-values thunk list)))

;;; C calls

(define c-pipe (foreign-call "pipe" '(unlifted) 'int32))
(define c-write (foreign-call "write" '(int32 unlifted word) 'int64))
(define c-read (foreign-call "read" '(int32 unlifted word) 'int64))
(define c-close (foreign-call "close" '(int32) 'int32))
(define c-fcntl (foreign-call "fcntl" '(int32 int32 int32) 'int32))
(define c-ualarm (foreign-call "ualarm" '(word32 word32) 'word32))
(define get-errno (foreign-call "__hscore_get_errno" '() 'int32))
(define set-errno (foreign-call "__hscore_set_errno" '(int32) 'void))

;; A new pipe: (read-fd . write-fd).
(define (pipe!)
  (let ([fds (make-bytevector 8 0)])
    (unless (= 0 (c-pipe fds)) (error 'pipe! "pipe failed"))
    (cons (bytevector-s32-native-ref fds 0) (bytevector-s32-native-ref fds 4))))

(define (close-pipe! p)
  (c-close (car p))
  (c-close (cdr p)))

;; Writes one byte b to fd.
(define (write-byte! fd b) (c-write fd (bytevector b) 1))

;; Reads one byte from fd: the byte, or 'eof, or #f on an error.
(define (read-byte! fd)
  (let* ([buf (make-bytevector 1 0)]
         [n (c-read fd buf 1)])
    (cond
      [(= n 1) (bytevector-u8-ref buf 0)]
      [(= n 0) 'eof]
      [else #f])))

;; SIGALRM: one Chez handler, which runs on-alarm.
(define sigalrm 14)
(define on-alarm void)
(register-signal-handler sigalrm (lambda (sig) (on-alarm)))

;;; Setup

(check! "setup: waiters empty"
        (and (= 0 (sleeper-count)) (= 0 (io-waiter-count))))
(quantum! long-quantum)

;;; Sleepers that wake in one round run newest first

(let ([order '()]
      [early '()]
      [last-due 0])
  (define (sleeper k)
    (lambda ()
      (let ([due (+ (now-ns) (* k 20 ms))])
        (set! last-due (max last-due due))
        (prim:delay^ (* k 20000))
        (set! order (cons k order))
        (when (< (now-ns) due) (set! early (cons k early))))))
  (let ([t (fork-quiet! (sleeper 1))])
    (fork-quiet! (sleeper 2))
    (fork-quiet! (sleeper 3))
    (prim:yield^)
    (check-equal! "one round: three sleepers" 3 (sleeper-count))
    (check-equal! "one round: status 5 (BlockedOnDelay)" '(5 delay)
                  (list (thread-status t) (thread-blocked-on t))))
  (timer-off!)
  (spin-to! (+ last-due (* 5 ms)))
  (check-equal! "one round: none ran while main spun" '() order)
  (prim:yield^)
  (check-equal! "one round: newest first" '(3 2 1) (reverse order))
  (check-equal! "one round: none early" '() early)
  (check! "one round: join" (join!)))
(check-clean! "one round")

;;; Three sleepers while a fourth thread runs

(let ([seen '()]
      [done (prim:newMVar^)])
  (define (sleeper k)
    (lambda ()
      (let ([due (+ (now-ns) (* k ms))])
        (prim:delay^ (* k 1000))
        (set! seen (cons (list (waiter-rounds) k (>= (now-ns) due)) seen)))))
  (fork-quiet! (sleeper 10))
  (fork-quiet! (sleeper 110))
  (fork-quiet! (sleeper 210))
  ;; The fourth thread yields until the three ran, at most 2 s.
  (fork-quiet! (lambda ()
                 (let ([limit (+ (now-ns) (* 2000 ms))])
                   (let loop ()
                     (unless (or (= (length seen) 3) (> (now-ns) limit))
                       (prim:yield^)
                       (loop))))
                 (prim:putMVar^ done 0)))
  (prim:takeMVar^ done)
  (let ([in-order (reverse seen)])
    (check-equal! "fourth runs: all three woke" '(10 110 210) (map cadr in-order))
    (check! "fourth runs: none early" (for-all caddr in-order))
    (check! "fourth runs: rounds go up"
            (and (= 3 (length in-order))
                 (apply < (map car in-order)))))
  (check! "fourth runs: join" (join!)))
(check-clean! "fourth runs")

;;; The timer runs a round

(quantum! ms)
(let ([woke? #f])
  (prim:fork^ (act (lambda () (prim:delay^ 5000) (set! woke? #t))))
  (let ([limit (+ (now-ns) (* 2000 ms))])
    (let loop ()
      (unless (or woke? (> (now-ns) limit)) (loop))))
  (check! "timer: the sleeper woke while main spun" woke?)
  (check! "timer: join" (join!)))
(quantum! long-quantum)

;;; Accuracy: main alone

(let ([late (let loop ([i 0] [acc '()])
              (if (= i 5)
                  acc
                  (let ([t0 (now-ns)])
                    (prim:delay^ 20000)
                    (loop (+ i 1) (cons (- (now-ns) t0 (* 20 ms)) acc)))))])
  (let ([sorted (list-sort < late)])
    (check! "accuracy: never early" (>= (car sorted) 0))
    (check! (format "accuracy: median late < 5 ms (~a ns)" (list-ref sorted 2))
            (< (list-ref sorted 2) (* 5 ms)))))
(check-clean! "accuracy")

;;; Zero and negative delays

;; delay# 0 blocks and the round wakes it to the front: the queued
;; child does not run first (GHC).
(let ([ran? #f])
  (fork-quiet! (lambda () (set! ran? #t)))
  (check-equal! "delay# 0: one value" 1 (value-count (lambda () (prim:delay^ 0))))
  (check-equal! "delay# 0: the caller goes first" #f ran?)
  (check! "delay# 0: join" (join!))
  (check! "delay# 0: the child ran after" ran?))

;; A sleeper whose time came, with no round since, wakes in the round
;; of main's delay# 0. Main is in front of it.
(let* ([ran? #f]
       [t (fork-quiet! (lambda () (prim:delay^ 1000) (set! ran? #t)))])
  (prim:yield^)
  (check-equal! "delay# 0 wakes: the child sleeps" status-blocked-on-delay
                (thread-status t))
  (timer-off!)
  (spin-to! (+ (now-ns) (* 5 ms)))
  (prim:delay^ 0)
  (check-equal! "delay# 0 wakes: the child is runnable" status-running
                (thread-status t))
  (check-equal! "delay# 0 wakes: queued" 1 (run-queue-length))
  (check-equal! "delay# 0 wakes: not run yet" #f ran?)
  (check-equal! "delay# 0 wakes: no sleeper" 0 (sleeper-count))
  (check! "delay# 0 wakes: join" (join!))
  (check! "delay# 0 wakes: the child ran" ran?))

(let ([t0 (now-ns)])
  (check-equal! "negative delay: one value" 1
                (value-count (lambda () (prim:delay^ -5000000))))
  (check! "negative delay: at once" (< (- (now-ns) t0) (* 1000 ms))))
(check-clean! "zero delay")

;;; waitRead# on a pipe

(let* ([p (pipe!)]
       [got #f]
       [rescued? #f]
       [r (fork-quiet! (lambda ()
                         (prim:waitRead^ (car p))
                         (set! got (read-byte! (car p)))))])
  (prim:yield^)
  (check-equal! "pipe: the reader waits"
                (list status-blocked-on-read 'read (car p) 1)
                (list (thread-status r) (thread-blocked-on r) (thread-fd r)
                      (io-waiter-count)))
  (set! watchdog-fired? #f)
  (watchdog! 2000 (lambda () got)
             (lambda () (set! rescued? #t) (write-byte! (cdr p) 99)))
  (fork-quiet! (lambda () (write-byte! (cdr p) 42)))
  (check! "pipe: join" (settle! 3000))
  (check-equal! "pipe: the reader got the byte" 42 got)
  (check-equal! "pipe: no rescue" #f rescued?)
  (check-equal! "pipe: fd cleared" #f (thread-fd r))
  (check-equal! "pipe: no IO waiter" 0 (io-waiter-count))
  (close-pipe! p))
(check-clean! "pipe")

;;; POLLHUP: the write end is closed

(let* ([p (pipe!)]
       [got #f]
       [r (fork-quiet! (lambda ()
                         (prim:waitRead^ (car p))
                         (set! got (read-byte! (car p)))))])
  (prim:yield^)
  (check-equal! "hangup: the reader waits" status-blocked-on-read (thread-status r))
  (watchdog! 2000 (lambda () got) (lambda () (rescue! r)))
  (fork-quiet! (lambda () (c-close (cdr p))))
  (check! "hangup: join" (settle! 3000))
  (check-equal! "hangup: the reader saw EOF" 'eof got)
  (c-close (car p)))
(check-clean! "hangup")

;;; waitWrite# on a full pipe (Linux: F_SETFL 4, O_NONBLOCK 2048)

(when (memq (machine-type) '(a6le ta6le arm64le tarm64le))
  (let* ([p (pipe!)]
         [chunk (make-bytevector 4096 0)])
    (c-fcntl (car p) 4 2048)
    (c-fcntl (cdr p) 4 2048)
    (let fill ([i 0])
      (when (and (< i 1000) (> (c-write (cdr p) chunk 4096) 0))
        (fill (+ i 1))))
    (let* ([woke? #f]
           [w (fork-quiet! (lambda () (prim:waitWrite^ (cdr p)) (set! woke? #t)))])
      (prim:yield^)
      (check-equal! "full pipe: the writer waits"
                    (list status-blocked-on-write 'write)
                    (list (thread-status w) (thread-blocked-on w)))
      (watchdog! 2000 (lambda () woke?)
                 (lambda () (c-read (car p) (make-bytevector 65536) 65536)))
      ;; Both ends are non-blocking: a read of an empty pipe returns.
      (let drain ([i 0])
        (when (and (< i 100) (not woke?))
          (c-read (car p) (make-bytevector 65536) 65536)
          (prim:yield^)
          (drain (+ i 1))))
      (check! "full pipe: join" (settle! 3000))
      (check! "full pipe: the writer woke" woke?)
      (check-equal! "full pipe: no rescue" #f watchdog-fired?))
    (close-pipe! p)))
(check-clean! "full pipe")

;;; A sleeper and an IO waiter together, main blocked on an MVar

(let* ([p (pipe!)]
       [done (prim:newMVar^)]
       [written-at #f]
       [read-at #f]
       [due #f]
       [got #f])
  (fork-quiet! (lambda ()
                 (prim:waitRead^ (car p))
                 (set! read-at (now-ns))
                 (set! got (read-byte! (car p)))
                 (prim:tryPutMVar^ done 0)))
  (fork-quiet! (lambda ()
                 (set! due (+ (now-ns) (* 50 ms)))
                 (prim:delay^ 50000)
                 (set! written-at (now-ns))
                 (write-byte! (cdr p) 7)))
  (watchdog! 2000 (lambda () got)
             (lambda () (write-byte! (cdr p) 99) (prim:tryPutMVar^ done 0)))
  (prim:takeMVar^ done)
  (check-equal! "together: the reader got the byte" 7 got)
  (check! "together: the sleeper not early" (and written-at (>= written-at due)))
  (check! "together: the reader woke after the write"
          (and read-at written-at (>= read-at written-at)))
  (check! "together: join" (settle! 3000))
  (close-pipe! p))
(check-clean! "together")

;;; A bad fd

(check-equal! "bad fd: returns one value" 1
              (value-count (lambda () (prim:waitRead^ 987654))))
(check-equal! "bad fd: running after" status-running (thread-status me))
(check-equal! "bad fd: write too" 1
              (value-count (lambda () (prim:waitWrite^ 987654))))
(check! "negative fd: a Chez error"
        (assertion-violation? (raised (lambda () (prim:waitRead^ -1)))))
(check! "negative fd: a Chez error for write"
        (assertion-violation? (raised (lambda () (prim:waitWrite^ -1)))))
(check! "fd above 2^31-1: a Chez error"
        (assertion-violation? (raised (lambda () (prim:waitRead^ (expt 2 31))))))
(check-equal! "negative fd: nothing queued" '(0 0 #f)
              (list (io-waiter-count) (run-queue-length) (thread-blocked-on me)))
(check-clean! "bad fd")

;;; EINTR in the idle wait, and errno

(set! watchdog-fired? #f)
(let* ([p (pipe!)]
       [alarm #f]
       [due #f]
       [written-at #f])
  (set! on-alarm (lambda () (set! alarm (list (now-ns) (current-thread)))))
  (fork-quiet! (lambda ()
                 (set! due (+ (now-ns) (* 400 ms)))
                 (prim:delay^ 400000)
                 (set! written-at (now-ns))
                 (write-byte! (cdr p) 1)))
  (let ([dog (long-watchdog! 2000 (lambda () (write-byte! (cdr p) 99)))])
    (prim:yield^)
    (set-errno 77)
    (c-ualarm 100000 0)
    (prim:waitRead^ (car p))
    (cancel-watchdog! dog))
  (check-equal! "EINTR: no rescue" #f watchdog-fired?)
  (check-equal! "EINTR: errno as it was" 77 (get-errno))
  (set-errno 0)
  (set! on-alarm void)
  (check! "EINTR: the handler ran" (pair? alarm))
  (check! "EINTR: in the idle loop (no current thread)" (and alarm (not (cadr alarm))))
  (check! "EINTR: before the sleeper woke" (and alarm due (< (car alarm) due)))
  (check! "EINTR: the sleeper not early" (and written-at (>= written-at due)))
  (check-equal! "EINTR: main read the byte" 1 (read-byte! (car p)))
  (check! "EINTR: join" (settle! 3000))
  (close-pipe! p))
(check-clean! "EINTR")

;; errno across a plain idle wait on a pipe.
(let ([p (pipe!)])
  (fork-quiet! (lambda () (prim:delay^ 10000) (write-byte! (cdr p) 1)))
  (let ([dog (long-watchdog! 2000 (lambda () (write-byte! (cdr p) 99)))])
    (prim:yield^)
    (set-errno 77)
    (prim:waitRead^ (car p))
    (cancel-watchdog! dog))
  (check-equal! "errno: no rescue" #f watchdog-fired?)
  (check-equal! "errno: as it was after an idle wait" 77 (get-errno))
  (set-errno 0)
  (check! "errno: join" (settle! 3000))
  (close-pipe! p))

;;; The S02 hook

(let* ([got #f]
       [t (fork-quiet! (lambda () (set! got (prim:delay^ 10000000))))])
  (prim:yield^)
  (disable-interrupts)
  (let ([r (remove-from-waiters! t)])
    (enable-interrupts)
    (check-equal! "hook: a sleeper is removed" #t r))
  (check-equal! "hook: no sleeper left" 0 (sleeper-count))
  (check-equal! "hook: still blocked"
                (list 'delay status-blocked-on-delay #f)
                (list (thread-blocked-on t) (thread-status t) (thread-wake-at t)))
  (wake! t 'x)
  (check! "hook: join" (join!))
  (check-equal! "hook: the sleeper got the wake value" 'x got))

(let* ([p (pipe!)]
       [got #f]
       [t (fork-quiet! (lambda () (set! got (prim:waitRead^ (car p)))))])
  (prim:yield^)
  (disable-interrupts)
  (let ([r (remove-from-waiters! t)])
    (enable-interrupts)
    (check-equal! "hook: a reader is removed" #t r))
  (check-equal! "hook: no IO waiter left" 0 (io-waiter-count))
  (check-equal! "hook: the reader still blocked"
                (list 'read status-blocked-on-read #f)
                (list (thread-blocked-on t) (thread-status t) (thread-fd t)))
  (wake! t 'y)
  (check! "hook: join the reader" (join!))
  (check-equal! "hook: the reader got the wake value" 'y got)
  (close-pipe! p))

(disable-interrupts)
(let ([r (remove-from-waiters! me)])
  (enable-interrupts)
  (check-equal! "hook: #f for a running thread" #f r))

(let* ([m (prim:newMVar^)]
       [t (fork-quiet! (lambda () (prim:takeMVar^ m)))])
  (prim:yield^)
  (disable-interrupts)
  (let ([r (remove-from-waiters! t)])
    (enable-interrupts)
    (check-equal! "hook: #f for an MVar waiter" #f r))
  (prim:putMVar^ m 0)
  (check! "hook: join the MVar waiter" (join!)))
(check-clean! "hook")

;;; The tool reset

(let ([p (pipe!)])
  (fork-quiet! (lambda () (prim:delay^ 10000000)))
  (fork-quiet! (lambda () (prim:waitRead^ (car p))))
  (prim:yield^)
  (check-equal! "reset: one of each before" '(1 1)
                (list (sleeper-count) (io-waiter-count)))
  (reset!)
  (check-equal! "reset: none after" '(0 0) (list (sleeper-count) (io-waiter-count)))
  (check-equal! "reset: main's fields" '(#f #f)
                (list (thread-wake-at me) (thread-fd me)))
  (let ([t0 (now-ns)])
    (prim:delay^ 1000)
    (check! "reset: delay# works after" (>= (- (now-ns) t0) ms)))
  (close-pipe! p))
(check-clean! "reset")

;;; D103: the idle loop holds no blocked thread's frames
;;; Internal only: the portable base holds frames (Note [The empty
;;; continuation] in (vhc runtime prims)).

(when (eq? prims-variant 'internal)
  (let ([w #f])
    ;; The thread guardian holds the child after a gc! (D295): drop
    ;; what it gives, then gc! again.
    (set! on-alarm (lambda () (gc!) (drain-unreachable-threads!) (gc!)))
    ;; The child blocks last, on an MVar only it holds. Its frames
    ;; keep m and t after the take: so a stack that holds them holds
    ;; the child.
    (fork-quiet! (lambda ()
                   (let ([t (current-thread)] [m (prim:newMVar^)])
                     (set! w (weak-cons t '()))
                     (prim:takeMVar^ m)
                     (set! w (list m t)))))
    (c-ualarm 100000 0)
    (prim:delay^ 300000)
    (set! on-alarm void)
    (check! "idle: the child blocked" (pair? w))
    (check! "idle: the child was collected while idle" (and w (bwp-object? (car w)))))
  (reset!))
(check-clean! "idle")

;;; -C0 with a waiter

(quantum! 0)
(let* ([got #f]
       [t (fork-quiet! (lambda () (set! got (prim:delay^ 10000000))))])
  (prim:yield^)
  (check! "-C0: quick slices with a sleeper" (<= (timer-left) 1000))
  (disable-interrupts)
  (remove-from-waiters! t)
  (enable-interrupts)
  (wake! t 0)
  (check! "-C0: join" (join!))
  (prim:yield^)
  (check! "-C0: default slices with no waiter" (> (timer-left) 1000)))
(quantum! long-quantum)
(check-clean! "-C0")

;;; The end

(set-scheduler-quantum! old-quantum)
(base-exception-handler old-handler)
(check-equal! "no Chez error in a forked thread" '() child-errors)
(check-equal! "waiters empty at the end" '(0 0)
              (list (sleeper-count) (io-waiter-count)))
