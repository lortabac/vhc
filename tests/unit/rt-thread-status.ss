;;; Tests for threadStatus#, listThreads# and the labels, seen from
;;; another thread (docs/runtime.md, "(vhc runtime sched)"). An rt-
;;; test: make test runs it against both variants.
;;;
;;; This file's thread is the main thread. It forks children that
;;; block in each way, reads their status from main, then wakes them.
;;; Children record what they see and main checks it (rt-sched.ss's
;;; header). It sets base-exception-handler like rt-sched.ss, and
;;; restores it and the quantum at the end. Every wait is bounded: a
;;; blocked child is woken by main, and join! gives up.
;;;
;;; The codes and the order were checked with GHC 9.14.1 (threadStatus#
;;; of a child that takes, reads, sleeps, waits on a pipe, blocks on a
;;; thunk, waits in retry; forkOn# gives locked 1; listThreads# newest
;;; first before any collection, finished threads included).
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime sched)
        (vhc runtime async)
        (vhc runtime control)
        (vhc runtime thunk)
        (vhc runtime thread)
        (vhc runtime mvar)
        (only (vhc runtime stm) prim:atomically^ prim:retry^ prim:newTVar^
              prim:readTVar^ prim:writeTVar^)
        (only (vhc runtime ffi) foreign-call)
        (only (vhc runtime prims) make-pinned-bytevector))

;;; Helpers

;; Chez errors seen in forked threads, as text.
(define child-errors '())

(define old-handler (base-exception-handler))

;; The text of the condition (or other value) c.
(define (text-of c)
  (call-with-string-output-port
   (lambda (p) (if (condition? c) (display-condition c p) (write c p)))))

;; A Chez error in a forked thread is recorded and ends the thread.
;; Anything else goes to Chez's handler.
(define (report c)
  (let ([t (current-thread)])
    (if (and t (not (main-thread? t)))
        (begin
          (set! child-errors (cons (text-of c) child-errors))
          (thread-exit! status-died))
        (old-handler c))))

(base-exception-handler (lambda (c) (handle-uncaught! c report)))

;; This file tests the codes, not the timer.
(define old-quantum (scheduler-quantum))
(set-scheduler-quantum! long-quantum)

;; threadStatus# of t, as a list: status, capability, locked.
(define (status-of t) (vals (lambda () (prim:threadStatus^ t))))

;; threadLabel# of t, as a list.
(define (label-of t) (vals (lambda () (prim:threadLabel^ t))))

;; The ids of listThreads#'s threads, in its order.
(define (listed-ids) (map thread-id (vector->list (prim:listThreads^))))

;; Wakes t if it sleeps or waits on IO.
(define (rescue! t)
  (disable-interrupts)
  (when (remove-from-waiters! t) (wake! t 0))
  (enable-interrupts))

(define c-pipe (foreign-call "pipe" '(unlifted) 'int32))
(define c-close (foreign-call "close" '(int32) 'int32))

;; A new pipe: (read-fd . write-fd).
(define (pipe!)
  (let ([fds (make-bytevector 8 0)])
    (unless (= 0 (c-pipe fds)) (error 'pipe! "pipe failed"))
    (cons (bytevector-s32-native-ref fds 0) (bytevector-s32-native-ref fds 4))))

;;; threadStatus#: each code, read by main

(let ([t (prim:fork^ (act void))])
  (check-equal! "0: a new thread, not run yet" '(0 0 0) (status-of t))
  (check! "0: join" (join!))
  (check-equal! "16: finished" '(16 0 0) (status-of t)))

(let ([t (prim:fork^ (lambda (s) (prim:raise^ 'boom) 0))])
  (check! "17: join" (join!))
  (check-equal! "17: died of an uncaught exception" '(17 0 0) (status-of t)))

(let* ([m (prim:newMVar^)]
       [taker (prim:fork^ (act (lambda () (prim:takeMVar^ m))))]
       [reader (prim:fork^ (act (lambda () (prim:readMVar^ m))))])
  (prim:yield^)
  (check-equal! "1: takeMVar# on empty" '(1 0 0) (status-of taker))
  (check-equal! "14: readMVar# on empty" '(14 0 0) (status-of reader))
  (prim:putMVar^ m 'v)
  (check-equal! "1, 14: woken, 0 again" '((0 0 0) (0 0 0))
                (list (status-of taker) (status-of reader)))
  (check! "1, 14: join" (join!)))

(let ([m (prim:newMVar^)])
  (prim:putMVar^ m 'a)
  (let ([putter (prim:fork^ (act (lambda () (prim:putMVar^ m 'b))))])
    (prim:yield^)
    (check-equal! "1: putMVar# on full" '(1 0 0) (status-of putter))
    (prim:takeMVar^ m)
    (check! "1, put: join" (join!))))

;; A forces the thunk and blocks inside it on the gate; B forces it
;; too and waits for A.
(let* ([gate (prim:newMVar^)]
       [th (make-thunk1 (lambda (self fv1) (prim:takeMVar^ gate) 42) 0)]
       [a (prim:fork^ (act (lambda () (whnf th))))]
       [b (prim:fork^ (act (lambda () (whnf th))))])
  (prim:yield^)
  (check-equal! "2: B on A's thunk" '(2 0 0) (status-of b))
  (check-equal! "2: A inside the thunk, on the gate" '(1 0 0) (status-of a))
  (prim:putMVar^ gate 0)
  (check! "2: join" (join!))
  (check-equal! "2: both finished" '((16 0 0) (16 0 0))
                (list (status-of a) (status-of b))))

(let ([t (prim:fork^ (act (lambda () (prim:delay^ 10000000))))])
  (prim:yield^)
  (check-equal! "5: delay#" '(5 0 0) (status-of t))
  (rescue! t)
  (check! "5: join" (join!)))

;; A retry that reaches atomically#: 6 until main's commit wakes it.
(let* ([tv (prim:newTVar^ 0)]
       [t (prim:fork^ (act (lambda ()
                             (prim:atomically^
                              (lambda (s)
                                (when (eqv? 0 (prim:readTVar^ tv)) (prim:retry^))
                                0)))))])
  (prim:yield^)
  (check-equal! "6: retry#" '(6 0 0) (status-of t))
  (prim:atomically^ (lambda (s) (prim:writeTVar^ tv 1)))
  (check! "6: join" (join!))
  (check-equal! "6: finished" '(16 0 0) (status-of t)))

;; Nothing is written to the pipe, and its read end is never writable
;; (Linux), so both wait until main wakes them.
(let* ([p (pipe!)]
       [r (prim:fork^ (act (lambda () (prim:waitRead^ (car p)))))]
       [w (prim:fork^ (act (lambda () (prim:waitWrite^ (car p)))))])
  (prim:yield^)
  (check-equal! "3: waitRead# on an empty pipe" '(3 0 0) (status-of r))
  (when (memq (machine-type) '(a6le ta6le arm64le tarm64le))
    (check-equal! "4: waitWrite# on a read end" '(4 0 0) (status-of w)))
  (rescue! r)
  (rescue! w)
  (check! "3, 4: join" (join!))
  (c-close (car p))
  (c-close (cdr p)))

;; B kills A, which is blocked under uninterruptibleMask_: B waits
;; for A (12) until A ends.
(let* ([m (prim:newMVar^)]
       [a (prim:maskUninterruptible^
           (lambda (s) (prim:fork^ (act (lambda () (prim:takeMVar^ m))))))]
       [b (prim:fork^ (act (lambda () (prim:killThread^ a 'x))))])
  (prim:yield^)
  (check-equal! "12: killThread# on a masked thread" '(12 0 0) (status-of b))
  (prim:putMVar^ m 0)
  (check! "12: join" (join!))
  (check-equal! "12: both finished" '((16 0 0) (16 0 0))
                (list (status-of a) (status-of b))))

;;; threadStatus# of the current thread in a safe C call: read from
;;; a C callback (a plain callable, from qsort)

;; threadStatus# of the current thread at the comparator's last call.
(define in-call #f)

(define status-compare
  (let ([c (foreign-callable (lambda (a b)
                               (set! in-call (status-of (current-thread)))
                               (- (foreign-ref 'integer-32 a 0)
                                  (foreign-ref 'integer-32 b 0)))
                             (uptr uptr) int)])
    (lock-object c)
    (foreign-callable-entry-point c)))

;; threadStatus# seen inside a qsort of safety.
(define (status-in-call safety)
  (let ([bv (make-pinned-bytevector 8 0)])
    (set! in-call #f)
    ((foreign-call "qsort" '(unlifted word word addr) 'void safety) bv 2 4 status-compare)
    in-call))

(check-equal! "safe call: 10" '(10 0 0) (status-in-call 'safe))
(check-equal! "interruptible call: 11" '(11 0 0) (status-in-call 'interruptible))
(check-equal! "unsafe call: 0" '(0 0 0) (status-in-call 'unsafe))
(check-equal! "after the calls: 0" '(0 0 0) (status-of (current-thread)))

;;; The locked bit (GHC's conc071: threadCapability gives (0, True)
;;; for forkOn)

(let* ([m (prim:newMVar^)]
       [a (prim:fork^ (act (lambda () (prim:takeMVar^ m))))]
       [b (prim:forkOn^ 3 (act (lambda () (prim:takeMVar^ m))))])
  (check-equal! "locked: forkOn# before it runs" '(0 0 1) (status-of b))
  (prim:yield^)
  (check-equal! "locked: fork#, blocked" '(1 0 0) (status-of a))
  (check-equal! "locked: forkOn#, blocked" '(1 0 1) (status-of b))
  (prim:putMVar^ m 0)
  (prim:putMVar^ m 0)
  (check! "locked: join" (join!))
  (check-equal! "locked: forkOn#, finished" '(16 0 1) (status-of b))
  (check-equal! "locked: main is not" '(0 0 0) (status-of me)))

;;; Labels of another thread

(let* ([main-label (thread-label me)]
       [m (prim:newMVar^)]
       [seen #f]
       [t (prim:fork^ (act (lambda ()
                             (prim:takeMVar^ m)
                             (set! seen (label-of (prim:myThreadId^))))))]
       [name (string->utf8 "worker")]
       [boss (string->utf8 "boss")])
  (check-equal! "label: none on a new thread" '(0 0) (label-of t))
  (prim:labelThread^ t name)
  (prim:yield^)
  (check-equal! "label: main reads the child's" (list 1 name) (label-of t))
  (check-equal! "label: main's own is unchanged" main-label (thread-label me))
  (prim:putMVar^ m 0)
  (check! "label: join" (join!))
  (check-equal! "label: the child reads its own" (list 1 name) seen)
  (prim:fork^ (act (lambda () (prim:labelThread^ me boss))))
  (check! "label: join the labeller" (join!))
  (check-equal! "label: a child labels main" (list 1 boss) (label-of me))
  (thread-label-set! me main-label))

;;; listThreads#

(reset!)
(check-equal! "listThreads#: main only after the tool reset"
              (list (thread-id me)) (listed-ids))

(let* ([m (prim:newMVar^)]
       [a (prim:fork^ (act void))]
       [b (prim:fork^ (act (lambda () (prim:takeMVar^ m))))]
       [c (prim:fork^ (act void))]
       [ids (map thread-id (list c b a me))])
  (check-equal! "listThreads#: newest first, main last" ids (listed-ids))
  (prim:yield^)
  (check-equal! "listThreads#: a, c finished, b blocked"
                '((16 0 0) (1 0 0) (16 0 0))
                (list (status-of a) (status-of b) (status-of c)))
  (check-equal! "listThreads#: finished and blocked threads stay" ids (listed-ids))
  (prim:putMVar^ m 0)
  (check! "listThreads#: join" (join!)))

;; A finished thread stays until it is collected. Only this variable
;; holds it, so the gc! can take it.
(define held (prim:fork^ (act void)))
(check! "collected: join" (join!))
(define held-id (thread-id held))
(check! "collected: finished, still listed" (and (memv held-id (listed-ids)) #t))
(set! held #f)
;; The thread guardian holds it after the first gc!: drop it (D295).
(gc!)
(drain-unreachable-threads!)
(gc!)
(check! "collected: gone from listThreads#" (not (memv held-id (listed-ids))))

;; D103: the registry doesn't keep a blocked thread alive. The child
;; blocks on an MVar it made. Only a weak pair holds the thread after
;; this returns.
(define (blocked-alone)
  (weak-cons (prim:fork^ (act (lambda () (prim:takeMVar^ (prim:newMVar^))))) '()))

(let ([w (blocked-alone)])
  (prim:yield^)
  (let ([id (thread-id (car w))])
    (check-equal! "D103: blocked" '(1 0 0) (status-of (car w)))
    (check! "D103: listed while it lives" (and (memv id (listed-ids)) #t))
    (check! "D103: the registry doesn't keep it" (thread-gone? w))
    (check! "D103: not listed" (not (memv id (listed-ids))))))
;; The live count still has the collected thread.
(reset!)

;;; The end

(set-scheduler-quantum! old-quantum)
(base-exception-handler old-handler)
(check-equal! "no Chez error in a forked thread" '() child-errors)
(check-equal! "listThreads#: main only at the end" (list (thread-id me)) (listed-ids))
(check-clean! "the end")
