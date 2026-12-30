;;; Tests for (vhc runtime sched): fork#, forkOn#, yield#, the switch,
;;; block! and wake!, the tool reset. An rt- test: make test runs it
;;; against both variants.
;;;
;;; This file's thread is the main thread. It joins forked threads by
;;; spinning on yield# (rt-util's join!). A Chez error in a forked
;;; thread goes to base-exception-handler (Note [The empty
;;; continuation] in (vhc runtime prims)), so the file sets it while
;;; it runs: the error is recorded and the thread ends. A forked
;;; thread can't call check!: the test run is a parameter, undone in
;;; the empty continuation. It records what it sees, and main checks
;;; it.
;;;
;;; For later test writers: in the portable pass, the first file that
;;; starts a forked thread, or blocks main in delay# or a wait (the
;;; idle loop), captures the base continuation of every thread in the
;;; process (Note [The empty continuation]). rt-ffi.ss's delay# does
;;; that first. A file that forks should set
;;; base-exception-handler like this file does. With
;;; VHC_PORTABLE_RTS=1 every test file runs portable, so this holds
;;; for any file that forks, not only an rt- one.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime sched)
        (vhc runtime control)
        (vhc runtime thunk)
        (vhc runtime thread)
        (only (vhc runtime ffi) current-errno set-current-errno!))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime sched))))

(check-equal! "exports"
              (sort-symbols
               '(prim:fork^ prim:forkOn^ prim:yield^
                 prim:delay^ prim:waitRead^ prim:waitWrite^
                 enqueue! switch-out! switch-in! run-next!
                 suspend! block! wake! remove-from-waiters!
                 deliver-pending! throw-to-self! raise-async-self! queue-throwto!
                 raise-in! async-marker interruptible-now? remove-blocked!
                 set-mvar-remove-hook! set-stm-remove-hook!
                 set-stm-switch-in-hook! set-stm-abort-hook! restart-transaction!
                 restart-count has-handler-frame?
                 safe-call-enter! safe-call-leave!
                 fork! fork-on! spawn-thread! thread-exit! finish-thread! run-main-thread!
                 main-thread? set-thread-died-hook! set-reset-hook!
                 set-deadlock-hooks!
                 reset-scheduler!
                 timer-expired! set-scheduler-quantum! scheduler-quantum
                 set-stack-limit-words! stack-limit-words check-expiry-count slice-state
                 thread-stack-words last-walk-hops
                 set-alloc-limit-flags! alloc-limit-flags check-alloc-limit!
                 bring-check-forward!
                 run-queue-length live-thread-count timer-counts
                 scheduler-tick-rate next-tick-rate
                 sleeper-count io-waiter-count waiter-rounds deadlock-hooks))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;;; Helpers

;; Chez errors seen in forked threads, as text.
(define child-errors '())

(define old-handler (base-exception-handler))

;; The text of the condition (or other value) c.
(define (text-of c)
  (call-with-string-output-port
   (lambda (p) (if (condition? c) (display-condition c p) (write c p)))))

;; The fallback: a Chez error in a forked thread is recorded and ends
;; the thread. Anything else goes to Chez's handler.
(define (report c)
  (let ([t (current-thread)])
    (if (and t (not (main-thread? t)))
        (begin
          (set! child-errors (cons (text-of c) child-errors))
          (thread-exit! status-died))
        (old-handler c))))

(base-exception-handler (lambda (c) (handle-uncaught! c report)))

;; This file tests the switch, not the timer (rt-preempt.ss does).
(define old-quantum (scheduler-quantum))
(set-scheduler-quantum! long-quantum)

;;; yield# alone

(check-equal! "yield#: one value" 1 (length (vals prim:yield^)))
(check! "yield#: main still runs" (eq? (current-thread) me))
(check-equal! "yield#: queue empty" 0 (run-queue-length))
(check! "yield#: interrupts on" (interrupts-on?))
(check-clean! "yield#")

;;; Fork and join

;; The child runs after a few ticks (Note [The timer]), so the state
;; right after fork# is read at once.
(let* ([ran? #f]
       [t (prim:fork^ (act (lambda () (set! ran? #t))))]
       [ran-at-once? ran?]
       [queued (run-queue-length)]
       [live (live-thread-count)]
       [status (thread-status t)]
       [current (current-thread)])
  (check! "fork#: a thread" (haskell-thread? t))
  (check! "fork#: not run yet" (not ran-at-once?))
  (check-equal! "fork#: queued" 1 queued)
  (check-equal! "fork#: live" 2 live)
  (check-equal! "fork#: running status" status-running status)
  (check! "fork#: main still runs" (eq? current me))
  (check! "join" (join!))
  (check! "the child ran" ran?)
  (check-equal! "joined: finished" status-finished (thread-status t))
  (check-equal! "joined: no cont" #f (thread-cont t))
  (check-equal! "joined: not blocked" #f (thread-blocked-on t))
  (check-equal! "joined: live back to 1" 1 (live-thread-count))
  (check-equal! "joined: queue empty" 0 (run-queue-length))
  (check! "joined: main runs" (eq? (current-thread) me))
  (check! "joined: interrupts on" (interrupts-on?))
  (check-clean! "fork and join"))

(check-equal! "fork#: one value" 1
              (length (vals (lambda () (prim:fork^ (act void))))))
(check! "join after the one-value fork" (join!))

;; ids count up, and the child sees itself as current.
(let* ([seen #f]
       [a (prim:fork^ (act (lambda () (set! seen (prim:myThreadId^)))))]
       [b (prim:fork^ (act void))])
  (check! "ids: above main" (> (thread-id a) 1))
  (check-equal! "ids: count up" (+ (thread-id a) 1) (thread-id b))
  (check! "join ids" (join!))
  (check! "myThreadId# in the child" (eq? seen a)))

;; forkOn#: locked, cap ignored.
(let ([a (prim:fork^ (act void))]
      [b (prim:forkOn^ 5 (act void))])
  (check-equal! "fork#: not locked" #f (thread-locked? a))
  (check-equal! "forkOn#: locked" #t (thread-locked? b))
  (check-equal! "forkOn#: one value" 1
                (length (vals (lambda () (prim:forkOn^ 0 (act void))))))
  (check! "join forkOn#" (join!))
  (check-equal! "forkOn#: finished" status-finished (thread-status b)))

;;; The mask is inherited

;; The mask a child forked inside wrap sees.
(define (child-mask wrap)
  (let ([m #f])
    (wrap (lambda (s)
            (prim:fork^ (act (lambda () (set! m (prim:getMaskingState^)))))
            0))
    (join!)
    m))

(check-equal! "inherited mask" '(2 1 0)
              (list (child-mask prim:maskAsyncExceptions^)
                    (child-mask prim:maskUninterruptible^)
                    (child-mask prim:unmaskAsyncExceptions^)))
(check-clean! "inherited mask")

;;; A thunk action

(let* ([ran? #f]
       [action (make-thunk1 (lambda (self fv1) (act (lambda () (set! ran? #t)))) 0)])
  (prim:fork^ action)
  (check! "thunk action: join" (join!))
  (check! "thunk action: ran" ran?))

;;; An uncaught Haskell exception ends the child

(let* ([after? #f]
       [t (prim:fork^ (lambda (s) (prim:raise^ 'boom) (set! after? #t) 0))])
  (check! "raise in a child: join" (join!))
  (check-equal! "raise in a child: died" status-died (thread-status t))
  (check! "raise in a child: stopped there" (not after?))
  (check! "raise in a child: main runs" (eq? (current-thread) me))
  (check! "raise in a child: interrupts on" (interrupts-on?))
  (check-clean! "raise in a child"))

;; Raised inside a thunk: the thunk gets the re-raise update before
;; the child dies. Forced again, it raises the same payload, not
;; <<loop>>.
(let* ([th (make-thunk1 (lambda (self fv1) (prim:raise^ 'boom)) 0)]
       [t (prim:fork^ (lambda (s) (whnf th) 0))])
  (check! "raise in a child's thunk: join" (join!))
  (check-equal! "raise in a child's thunk: died" status-died (thread-status t))
  (check-equal! "raise in a child's thunk: raises again" 'boom
                (prim:catch^ (lambda (s) (whnf th)) (lambda (e s) e)))
  (check-clean! "raise in a child's thunk"))

;;; No current thread at fork

;; As from a collect handler: the mask is 0, whatever main's is.
(thread-mask-set! me 2)
(set-current-thread! #f)
(define orphan (fork! (act void)))
(set-current-thread! me)
(thread-mask-set! me 0)
(check-equal! "fork with no current thread: mask 0" 0 (thread-mask orphan))
(check! "fork with no current thread: join" (join!))
(check-equal! "fork with no current thread: finished" status-finished
              (thread-status orphan))

;;; A grandchild

(let* ([grandchild #f]
       [ran? #f]
       [child (prim:fork^ (act (lambda ()
                                 (set! grandchild
                                       (prim:fork^ (act (lambda () (set! ran? #t))))))))])
  (check! "grandchild: join" (join!))
  (check! "grandchild: ran" ran?)
  (check! "grandchild: a later id" (> (thread-id grandchild) (thread-id child)))
  (check-equal! "grandchild: finished" status-finished (thread-status grandchild)))

;;; Many threads

(let ([count 0])
  (let loop ([i 0])
    (when (< i 10000)
      (prim:fork^ (act (lambda () (prim:yield^) (set! count (+ count 1)))))
      (loop (+ i 1))))
  ;; Some children may have ended already (the quick switch). A
  ;; child preempted between its count and its exit would be counted
  ;; twice (10002). The long quantum prevents it in practice: only
  ;; the quick switch cuts a slice here, and only main's, at a fork.
  (disable-interrupts)
  (let ([n (+ (live-thread-count) count)])
    (enable-interrupts)
    (check-equal! "10^4 threads: live or ended" 10001 n))
  (check! "10^4 threads: join" (join!))
  (collect)
  (check-equal! "10^4 threads: all ran" 10000 count)
  (check-equal! "10^4 threads: queue empty" 0 (run-queue-length))
  (check-clean! "10^4 threads"))

;;; Round robin

(let ([order '()])
  (for-each
   (lambda (tag)
     (prim:fork^ (act (lambda ()
                        (let loop ([i 0])
                          (when (< i 3)
                            (set! order (cons tag order))
                            (prim:yield^)
                            (loop (+ i 1))))))))
   '(a b c))
  (check! "round robin: join" (join!))
  (check-equal! "round robin: FIFO" '(a b c a b c a b c) (reverse order)))

;;; The switch moves errno, the head and the counter

(let ([seen '()])
  (set-current-errno! 7)
  (prim:fork^ (act (lambda ()
                     (set-current-errno! 9)
                     (prim:yield^)
                     (set! seen (cons (current-errno) seen)))))
  (prim:yield^)
  (set! seen (cons (current-errno) seen))
  (check! "errno: join" (join!))
  (check-equal! "errno: each thread keeps its own" '(7 9) (reverse seen))
  (check-equal! "errno: main's after the join" 7 (current-errno))
  (set-current-errno! 0))

;; Each thread's blackhole is current while it runs, and none while
;; the scheduler runs. Main's comes back.
(let ([seen '()])
  (define (child tag)
    (act (lambda ()
           (let ([before? (eq? (current-blackhole) (thread-blackhole (current-thread)))])
             (prim:yield^)
             (set! seen (cons (list tag before?
                                    (eq? (current-blackhole)
                                         (thread-blackhole (current-thread))))
                              seen))))))
  (prim:fork^ (child 'a))
  (prim:fork^ (child 'b))
  (check! "blackhole: join" (join!))
  (check-equal! "blackhole: each thread has its own" '((a #t #t) (b #t #t))
                (reverse seen))
  (check! "blackhole: main's after the join"
          (eq? (current-blackhole) (thread-blackhole me)))
  ;; reset! switches main back in.
  (disable-interrupts)
  (switch-out! me)
  (let ([no-thread-bh (current-blackhole)])
    (enable-interrupts)
    (reset!)
    (check-equal! "blackhole: none while no thread runs" #f
                  (blackhole-owner no-thread-bh))
    (check! "blackhole: main's after the reset"
            (eq? (current-blackhole) (thread-blackhole me)))))

;; Each child forces its own thunk, whose code yields. The head is the
;; thunk before and after the yields, in each thread.
(let ([seen '()])
  (define (forcer tag)
    (act (lambda ()
           (whnf (make-thunk1
                  (lambda (self fv1)
                    (let ([before? (eq? (update-list-head) self)])
                      (prim:yield^)
                      (prim:yield^)
                      (set! seen (cons (list tag before? (eq? (update-list-head) self))
                                       seen))
                      0))
                  0)))))
  (prim:fork^ (forcer 'a))
  (prim:fork^ (forcer 'b))
  (check! "head: join" (join!))
  (check-equal! "head: each thread keeps its own" '((a #t #t) (b #t #t))
                (reverse seen))
  (check-clean! "head"))

;; Main forks inside a thunk's code: the child starts with no head,
;; and main's head is the thunk again after the join.
(let ([seen '()])
  (whnf (make-thunk1
         (lambda (self fv1)
           (prim:fork^ (act (lambda () (set! seen (cons (update-list-head) seen)))))
           (join!)
           (set! seen (cons (eq? (update-list-head) self) seen))
           0)
         0))
  (check-equal! "fork in a force: child's head #f, main's the thunk" '(#f #t)
                (reverse seen))
  (check-clean! "fork in a force"))

;; The child's counter does not count main's bytes, and main's does.
(let ([child-get #f]
      [c 1000000000])
  (prim:setThreadAllocationCounter^ c)
  (prim:fork^ (act (lambda ()
                     (prim:setThreadAllocationCounter^ c)
                     (prim:yield^)
                     (set! child-get (rts:stg_getThreadAllocationCounterzh)))))
  (prim:yield^)
  (let ([bv (make-bytevector 2000000)])
    (check! "counter: join" (join!))
    (check! "counter: the child's skips main's bytes" (> child-get (- c 1000000)))
    (check! "counter: main's counts them"
            (<= (rts:stg_getThreadAllocationCounterzh) (- c 2000000)))
    (check! "keep bv" (bytevector? bv)))
  (prim:setThreadAllocationCounter^ 0))

;;; block! and wake!

(let* ([got #f]
       [on? #f]
       [t (prim:fork^ (act (lambda ()
                             (disable-interrupts)
                             (set! got (block! 'test 1 (lambda () 0)))
                             (set! on? (interrupts-on?)))))])
  (prim:yield^)
  (check-equal! "block!: blocked-on" 'test (thread-blocked-on t))
  (check-equal! "block!: the status" 1 (thread-status t))
  (check-equal! "block!: threadStatus#" '(1 0 0)
                (vals (lambda () (prim:threadStatus^ t))))
  (check-equal! "block!: not queued" 0 (run-queue-length))
  (wake! t 42)
  (check-equal! "wake!: not blocked" #f (thread-blocked-on t))
  (check-equal! "wake!: status running" status-running (thread-status t))
  (check-equal! "wake!: queued" 1 (run-queue-length))
  (check! "wake!: join" (join!))
  (check-equal! "block!: the wake value" 42 got)
  (check! "block!: interrupts on after" on?)
  (check-equal! "wake!: the value is cleared" 0 (thread-wake-value t)))

(check! "wake! of a thread that is not blocked: a Chez error"
        (chez-error? (lambda () (wake! me 1))))
(check! "wake! error: interrupts on" (interrupts-on?))

;; From inside a window too (as from MVar#'s).
(check! "wake! error in a window: a Chez error"
        (chez-error? (lambda () (disable-interrupts) (wake! me 1))))
(check! "wake! error in a window: interrupts on" (interrupts-on?))

(let ([t (prim:fork^ (act (lambda ()
                            (disable-interrupts)
                            (block! 'test 1 (lambda () 0)))))])
  (prim:yield^)
  (wake! t 1)
  (check! "a second wake!: a Chez error" (chez-error? (lambda () (wake! t 2))))
  (check-equal! "a second wake!: queued once" 1 (run-queue-length))
  (check! "a second wake!: join" (join!)))

;; Main blocks, a child wakes it: main resumes from the child's empty
;; continuation.
(let ([got #f])
  (prim:fork^ (act (lambda () (wake! me 7))))
  (disable-interrupts)
  (set! got (block! 'test 1 (lambda () 0)))
  (check-equal! "main woken: the value" 7 got)
  (check! "main woken: main runs" (eq? (current-thread) me))
  (check! "main woken: interrupts on" (interrupts-on?))
  (check! "main woken: join" (join!))
  (check-clean! "main woken"))

;;; Nothing to run

;; Main blocks with an empty queue: run-next! raises in main's stack,
;; with no thread current.
(let* ([inside #f]
       [msg (guard (c [(error? c)
                       (set! inside (list (current-thread) (interrupts-on?)))
                       (condition-message c)])
              (disable-interrupts)
              (block! 'nothing 1 (lambda () 0))
              #f)])
  (check-equal! "no threads: the error"
                "no threads to run: infinite loop or deadlock?" msg)
  (check-equal! "no threads: no current thread, interrupts on" '(#f #t) inside)
  (reset!)
  (check! "no threads: reset makes main current" (eq? (current-thread) me))
  (check! "no threads: main-thread? after reset" (main-thread? me))
  (check-equal! "no threads: reset clears main's fields" '(#f #f 0)
                (list (thread-cont me) (thread-blocked-on me) (thread-wake-value me)))
  (check! "no threads: interrupts on after reset" (interrupts-on?))
  (check-clean! "no threads"))

;; A queued thread with no cont: switch-in!'s named error, in main's
;; stack.
(let ([msg (guard (c [(error? c) (condition-message c)])
             (enqueue! (new-thread!))
             (prim:yield^)
             #f)])
  (check-equal! "no cont: the error" "the thread has no continuation" msg)
  (check! "no cont: interrupts on" (interrupts-on?))
  (reset!)
  (check! "no cont: reset makes main current" (eq? (current-thread) me))
  (check-clean! "no cont"))

;;; The tool reset

(let* ([ran? #f]
       [t (prim:fork^ (act (lambda () (set! ran? #t))))]
       [queued (run-queue-length)])
  (reset!)
  (check-equal! "reset: queued" 1 queued)
  (check-equal! "reset: queue empty" 0 (run-queue-length))
  (check-equal! "reset: live 1" 1 (live-thread-count))
  (prim:yield^)
  (check! "reset: the dropped thread never ran" (not ran?))
  (check! "reset: main runs" (eq? (current-thread) me))
  (check-clean! "reset"))

;; A tool catches while a child is current (here the child escapes to
;; main's stack). The reset brings main back with its own state.
(let* ([escape #f]
       [r (call/1cc
           (lambda (k)
             (set! escape k)
             (prim:fork^ (act (lambda () (set-current-errno! 9) (escape 'out))))
             (prim:yield^)
             'stayed))])
  (check-equal! "reset in a child: escaped" 'out r)
  (check! "reset in a child: the child is current"
          (not (main-thread? (current-thread))))
  (reset!)
  (check! "reset in a child: main is current" (eq? (current-thread) me))
  (check-equal! "reset in a child: main's errno" 0 (current-errno))
  (check-equal! "reset in a child: live 1" 1 (live-thread-count))
  (check-equal! "reset in a child: queue empty" 0 (run-queue-length))
  (check! "reset in a child: interrupts on" (interrupts-on?))
  (check-clean! "reset in a child"))

;;; The end

(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no Chez error in a forked thread" '() child-errors)
