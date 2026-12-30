;;; Tests for killThread# to another thread: GHC's throwTo rules
;;; (Note [Throwing] in (vhc runtime async), Note [Delivery] in (vhc
;;; runtime sched)). The table: target state x mask x op, with the
;;; statuses before and after. An rt- test: make test runs it against
;;; both variants.
;;;
;;; This file's thread is the main thread. Children record what they
;;; see and main checks it (rt-sched.ss's header). It sets
;;; base-exception-handler like rt-sched.ss, and restores it and the
;;; quantum at the end. Every wait has a bound: a broken throwTo makes
;;; a check fail, not the run hang.
;;;
;;; Main throws only where the thrower does not block. Where it would
;;; block, a child throws: main must never wait unmasked with no frame
;;; while something could be thrown at it.
(import (chezscheme) (tests harness) (tests rt-util)
        (only (tests unit-util) contains?)
        (vhc runtime sched)
        (vhc runtime async)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime mvar)
        (vhc runtime thunk)
        (vhc runtime thread)
        (only (vhc runtime ffi) foreign-call)
        (only (vhc runtime stm) prim:atomically^ prim:newTVar^ prim:writeTVar^
              prim:readTVarIO^))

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
    (if (and t (not (main-thread? t)))
        (begin
          (set! child-errors (cons (text-of c) child-errors))
          (thread-exit! status-died))
        (old-handler c))))

(base-exception-handler (lambda (c) (handle-uncaught! c report)))

;; The text of the Chez error f raises, or #f.
(define (error-text f)
  (guard (c [(haskell-exception? c) #f]
            [(error? c) (text-of c)]
            [else #f])
    (f)
    #f))

(set-scheduler-quantum! long-quantum)
(prim:yield^)

(define (spawn f) (prim:fork^ (act f)))

(define (hcatch io h) (catch (lambda (s) (io)) (lambda (e s) (h e))))

(define (mask2 io) (prim:maskAsyncExceptions^ (lambda (s) (io))))

(define (mask1 io) (prim:maskUninterruptible^ (lambda (s) (io))))

(define (unmask io) (prim:unmaskAsyncExceptions^ (lambda (s) (io))))

(define (no-mask io) (io))

(define (kill t e) (prim:killThread^ t e))

;; A thunk whose code runs (body).
(define (mk body) (make-thunk1 (lambda (t fv1) (body)) 0))

;; Yields until (pred), at most 20000 times. #f if it never held.
(define (wait-until pred)
  (let loop ([n 0])
    (cond
      [(pred) #t]
      [(= n 20000) #f]
      [else (prim:yield^) (loop (+ n 1))])))

(define (status-is? t s) (lambda () (= (thread-status t) s)))

;; Is t blocked in throwTo (12)? As status-is?.
(define (throwing? t) (status-is? t status-blocked-on-msg-throw-to))

;; label, then ": ", then s.
(define (at label s) (string-append label ": " s))

;; A log of what a thread saw: log! adds to it, logged gives it in
;; order.
(define (new-log) (box '()))
(define (log! b x) (set-box! b (cons x (unbox b))))
(define (logged b) (reverse (unbox b)))

;; A child that runs io under catch#; its handler logs into b.
(define (spawn-logging b io) (spawn (lambda () (hcatch io (lambda (e) (log! b e))))))

;; Runs the MVar op on m: 'take, 'read or 'put (of 7). Gives the
;; op's value, or 'put.
(define (mvar-op op m)
  (case op
    [(take) (prim:takeMVar^ m)]
    [(read) (prim:readMVar^ m)]
    [else (prim:putMVar^ m 7) 'put]))

;; The status of a thread blocked in op.
(define (op-status op)
  (if (eq? op 'read) status-blocked-on-mvar-read status-blocked-on-mvar))

;; The payloads of t's pending entries, and their raised? flags.
(define (pending-of t)
  (map (lambda (e) (list (throwto-msg-payload e) (throwto-msg-raised? e)))
       (thread-pending t)))

;; check-clean!, plus nothing pending on main and main running.
(define (clean! label)
  (check-equal! (string-append label ": nothing pending") '() (thread-pending me))
  (check-equal! (string-append label ": main running") status-running (thread-status me))
  (check! (string-append label ": interrupts on") (interrupts-on?))
  (check-clean! label))

(define c-pipe (foreign-call "pipe" '(unlifted) 'int32))
(define c-close (foreign-call "close" '(int32) 'int32))

;; A new pipe: (read-fd . write-fd).
(define (pipe!)
  (let ([fds (make-bytevector 8 0)])
    (unless (= 0 (c-pipe fds)) (error 'pipe! "pipe failed"))
    (cons (bytevector-s32-native-ref fds 0) (bytevector-s32-native-ref fds 4))))

;; One fork first: in the portable pass the first fork takes the base
;; continuation of every thread (rt-sched.ss's header).
(check! "first fork: join" (begin (spawn void) (join!)))

;;; A dead target

(let ([c (spawn void)])
  (check! "finished: join" (join!))
  (check-equal! "finished: 0" 0 (kill c 'x))
  (check-equal! "finished: nothing pending" '() (thread-pending c))
  (check-equal! "finished: still finished" status-finished (thread-status c))
  (clean! "finished"))

;;; Never started, mask 0: it dies now (GHC's STOP_FRAME case)

(let* ([ran? #f]
       [c (spawn (lambda () (set! ran? #t)))]
       [live (live-thread-count)]
       [queued (run-queue-length)]
       [r (kill c 'x)])
  (check-equal! "never started: 0" 0 r)
  (check-equal! "never started: died at once" status-died (thread-status c))
  (check-equal! "never started: live and queue one less" (list (- live 1) (- queued 1))
                (list (live-thread-count) (run-queue-length)))
  (check-equal! "never started: nothing pending, no cont" '(() #f)
                (list (thread-pending c) (thread-cont c)))
  (check-equal! "never started: killed again, 0" 0 (kill c 'y))
  (check! "never started: join" (join!))
  (check! "never started: nothing ran" (not ran?))
  (clean! "never started"))

;;; Never started, masked (GHC's T2910): the thrower blocks until the
;;; target ends

(let* ([x #f]
       [b-status #f]
       [b-got #f]
       [b (spawn (lambda ()
                   (wait-until (lambda () x))
                   (set! b-got (kill x 'x))))])
  (set! x (mask2 (lambda () (spawn (lambda () (set! b-status (thread-status b)))))))
  (check! "never started, masked: join" (join!))
  (check-equal! "never started, masked: the thrower had 12"
                status-blocked-on-msg-throw-to b-status)
  (check-equal! "never started, masked: the thrower got 0" 0 b-got)
  (check-equal! "never started, masked: both finished"
                (list status-finished status-finished)
                (list (thread-status x) (thread-status b)))
  (check-equal! "never started, masked: nothing pending" '() (thread-pending x))
  (clean! "never started, masked"))

;;; Runnable, mask 0, already started

;; Main throws: it gets 0 at once and keeps running before the target.
;; The target takes the raised entry before its next step.
(let* ([counter 0]
       [seen #f]
       [a (spawn (lambda ()
                   (hcatch (lambda ()
                             (let loop ()
                               (set! counter (+ counter 1))
                               (prim:yield^)
                               (loop)))
                           (lambda (e) (set! seen (list e counter))))))])
  (check! "runnable: A runs" (wait-until (lambda () (> counter 0))))
  (let* ([c counter]
         [r (kill a 'stop)])
    (check-equal! "runnable: 0 at once" 0 r)
    (check-equal! "runnable: A did not run yet" c counter)
    (check-equal! "runnable: one raised entry" '((stop #t)) (pending-of a))
    (check-equal! "runnable: A still runnable" status-running (thread-status a))
    (check! "runnable: join" (join!))
    (check-equal! "runnable: delivered before A's next step" (list 'stop c) seen))
  (clean! "runnable"))

;; A child throws twice: the second blocks (12) until the target's
;; handler unmasks. pending never holds more than 2.
(let* ([counter 0]
       [seen (new-log)]
       [c #f]
       [c-saw #f]
       [c-got '()]
       [spin (lambda ()
               (let loop ()
                 (set! counter (+ counter 1))
                 (prim:yield^)
                 (loop)))]
       [first-handler (lambda (e)
                        (log! seen e)
                        (set! c-saw (list (thread-status c)
                                          (pending-of (current-thread)))))]
       [a (spawn-logging seen (lambda () (hcatch spin first-handler)))])
  (check! "kill twice: A runs" (wait-until (lambda () (> counter 0))))
  (set! c (spawn (lambda ()
                   (let* ([r1 (kill a 'first)]
                          [p (pending-of a)]
                          [r2 (kill a 'second)])
                     (set! c-got (list r1 p r2))))))
  (check! "kill twice: join" (join!))
  (check-equal! "kill twice: C's results" '(0 ((first #t)) 0) c-got)
  (check-equal! "kill twice: C blocked, its entry queued"
                (list status-blocked-on-msg-throw-to '((second #f)))
                c-saw)
  (check-equal! "kill twice: both delivered, in order" '(first second) (logged seen))
  (clean! "kill twice"))

;;; Runnable and masked: the thrower blocks until the target unmasks

(define (masked-runnable label maskf)
  (let* ([go? #f]
         [seen (new-log)]
         [b #f]
         [b-got #f]
         [a (spawn-logging seen
                           (lambda ()
                             (maskf (lambda ()
                                      (wait-until (lambda () go?))
                                      (log! seen 'mask-end)))
                             (log! seen 'after)))])
    (prim:yield^)
    (set! b (spawn (lambda () (set! b-got (kill a 'kill)))))
    (check! (at label "the thrower blocks") (wait-until (throwing? b)))
    (check-equal! (at label "the entry, not raised") '((kill #f)) (pending-of a))
    (check-equal! (at label "A runnable") status-running (thread-status a))
    (set! go? #t)
    (check! (at label "join") (join!))
    (check-equal! (at label "delivered at the mask's end") '(mask-end kill) (logged seen))
    (check-equal! (at label "the thrower got 0") 0 b-got)
    (clean! label)))

(masked-runnable "runnable, mask 2" mask2)
(masked-runnable "runnable, mask 1" mask1)

;;; The MVar ops

;; A blocks in op on m under maskf. Main kills it: off the MVar's
;; queue, delivered; a put's value is gone.
(define (mvar-case label op maskf)
  (let* ([m (prim:newMVar^)]
         [seen #f]
         [after? #f]
         [status (op-status op)])
    (when (eq? op 'put) (prim:putMVar^ m 1))
    (let ([a (spawn (lambda ()
                      (hcatch (lambda ()
                                (maskf (lambda () (mvar-op op m) (set! after? #t))))
                              (lambda (e) (set! seen e)))))])
      (check! (string-append label ": A blocks") (wait-until (status-is? a status)))
      (check-equal! (string-append label ": 0") 0 (kill a 'kill))
      (check-equal! (string-append label ": off the queue, woken")
                    (list 0 status-running '((kill #t)))
                    (list (mvar-queue-length m) (thread-status a) (pending-of a)))
      (check! (string-append label ": join") (join!))
      (check-equal! (string-append label ": delivered, the op not done") '(kill #f)
                    (list seen after?))
      (check-equal! (string-append label ": the MVar")
                    (if (eq? op 'put) '(1 1) '(0 0))
                    (call-with-values (lambda () (prim:tryTakeMVar^ m)) list))
      (check-equal! (string-append label ": MVar empty after") '(0 0)
                    (call-with-values (lambda () (prim:tryTakeMVar^ m)) list))
      (clean! label))))

(for-each (lambda (op)
            (mvar-case (format "~a, mask 0" op) op no-mask)
            (mvar-case (format "~a, mask 2" op) op mask2))
          '(take read put))

;; Mask 1: a child thrower blocks; the op completes, then the entry
;; comes at the mask's end.
(define (mvar-case-1 label op)
  (let* ([m (prim:newMVar^)]
         [seen (new-log)]
         [b-got #f]
         [status (op-status op)])
    (when (eq? op 'put) (prim:putMVar^ m 1))
    (let* ([a (spawn-logging seen
                             (lambda ()
                               (mask1 (lambda () (log! seen (mvar-op op m))))
                               (log! seen 'after)))]
           [_ (check! (at label "A blocks") (wait-until (status-is? a status)))]
           [b (spawn (lambda () (set! b-got (kill a 'kill))))])
      (check! (at label "the thrower blocks") (wait-until (throwing? b)))
      (check-equal! (at label "A still blocked") status (thread-status a))
      (if (eq? op 'put)
          (check-equal! (at label "take the old value") 1 (prim:takeMVar^ m))
          (prim:putMVar^ m 42))
      (check! (at label "join") (join!))
      (check-equal! (at label "the op, then the entry")
                    (list (if (eq? op 'put) 'put 42) 'kill)
                    (logged seen))
      (check-equal! (string-append label ": the thrower got 0") 0 b-got)
      (prim:tryTakeMVar^ m)
      (clean! label))))

(mvar-case-1 "take, mask 1" 'take)
(mvar-case-1 "read, mask 1" 'read)
(mvar-case-1 "put, mask 1" 'put)

;; Woken by its op at mask 2, then killed: the thread is runnable and
;; masked, so the thrower blocks. The value is kept; the entry comes at
;; the mask's end.
(let* ([m (prim:newMVar^)]
       [seen (new-log)]
       [b-got #f]
       [a (spawn-logging seen
                         (lambda ()
                           (mask2 (lambda () (log! seen (prim:takeMVar^ m))))
                           (log! seen 'after)))])
  (check! "woken, mask 2: A blocks" (wait-until (status-is? a status-blocked-on-mvar)))
  (let ([b (spawn (lambda ()
                    (prim:putMVar^ m 42)
                    (set! b-got (kill a 'kill))))])
    (check! "woken, mask 2: B blocks" (wait-until (throwing? b)))
    (check-equal! "woken, mask 2: A runnable, the entry not raised"
                  (list status-running '((kill #f)))
                  (list (thread-status a) (pending-of a)))
    (check! "woken, mask 2: join" (join!))
    (check-equal! "woken, mask 2: the value kept, then the entry" '(42 kill)
                  (logged seen))
    (check-equal! "woken, mask 2: B got 0" 0 b-got)
    (clean! "woken, mask 2")))

;;; delay# and waitRead#

(let* ([seen (new-log)]
       [a (spawn-logging seen (lambda () (prim:delay^ 10000000)))])
  (check! "delay: A sleeps" (wait-until (status-is? a status-blocked-on-delay)))
  (check-equal! "delay: one sleeper" 1 (sleeper-count))
  (check-equal! "delay: 0" 0 (kill a 'kill))
  (check-equal! "delay: no sleeper, A runnable" (list 0 status-running #f)
                (list (sleeper-count) (thread-status a) (thread-wake-at a)))
  (check! "delay: join" (join!))
  (check-equal! "delay: delivered" '(kill) (logged seen))
  (clean! "delay"))

(let* ([p (pipe!)]
       [seen (new-log)]
       [a (spawn-logging seen (lambda () (prim:waitRead^ (car p))))])
  (check! "waitRead: A waits" (wait-until (status-is? a status-blocked-on-read)))
  (check-equal! "waitRead: one IO waiter" 1 (io-waiter-count))
  (check-equal! "waitRead: 0" 0 (kill a 'kill))
  (check-equal! "waitRead: no IO waiter, A runnable" (list 0 status-running #f)
                (list (io-waiter-count) (thread-status a) (thread-fd a)))
  (check! "waitRead: join" (join!))
  (check-equal! "waitRead: delivered" '(kill) (logged seen))
  (c-close (car p))
  (c-close (cdr p))
  (clean! "waitRead"))

;;; A blackhole

;; B owns th and blocks inside it on gate. A forces th too and waits.
;; Mask 0: main takes A off the waiters; the owner's update later wakes
;; nobody.
(let* ([gate (prim:newMVar^)]
       [th (mk (lambda () (prim:takeMVar^ gate) 'value))]
       [b (spawn (lambda () (whnf th)))]
       [seen (new-log)]
       [a (spawn-logging seen (lambda () (whnf th)))]
       [waiters (lambda () (blackhole-waiters-length (thunk-code th)))])
  (check! "blackhole, mask 0: A waits"
          (wait-until (status-is? a status-blocked-on-black-hole)))
  (check-equal! "blackhole, mask 0: one waiter" 1 (waiters))
  (check-equal! "blackhole, mask 0: 0" 0 (kill a 'kill))
  (check-equal! "blackhole, mask 0: off the waiters, runnable" (list 0 status-running)
                (list (waiters) (thread-status a)))
  (check! "blackhole, mask 0: A ends" (wait-until (status-is? a status-finished)))
  (check-equal! "blackhole, mask 0: delivered" '(kill) (logged seen))
  (prim:putMVar^ gate 0)
  (check! "blackhole, mask 0: join" (join!))
  (check-equal! "blackhole, mask 0: the owner's value" 'value (whnf th))
  (clean! "blackhole, mask 0"))

;; Masked (2 or 1): not interruptible, so the thrower blocks until the
;; owner updates and A's mask ends.
(define (blackhole-masked label maskf)
  (let* ([gate (prim:newMVar^)]
         [th (mk (lambda () (prim:takeMVar^ gate) 'value))]
         [b (spawn (lambda () (whnf th)))]
         [seen (new-log)]
         [c-got #f]
         [a (spawn-logging seen (lambda () (maskf (lambda () (log! seen (whnf th))))))])
    (check! (at label "A waits") (wait-until (status-is? a status-blocked-on-black-hole)))
    (let ([c (spawn (lambda () (set! c-got (kill a 'kill))))])
      (check! (at label "the thrower blocks") (wait-until (throwing? c)))
      (check-equal! (at label "A still waits") status-blocked-on-black-hole
                    (thread-status a))
      (prim:putMVar^ gate 0)
      (check! (at label "join") (join!))
      (check-equal! (at label "the value, then the entry") '(value kill) (logged seen))
      (check-equal! (at label "the thrower got 0") 0 c-got)
      (clean! label))))

(blackhole-masked "blackhole, mask 2" mask2)
(blackhole-masked "blackhole, mask 1" mask1)

;;; A target blocked in throwTo (12)

;; X is masked (1) and blocked on gate. A throws to X and blocks. A is
;; then killed: its entry leaves X's pending.
(define (masked-x gate) (mask1 (lambda () (spawn (lambda () (prim:takeMVar^ gate))))))

(define (twelve-case label maskf)
  (let* ([gate (prim:newMVar^)]
         [x (masked-x gate)]
         [seen #f]
         [a (spawn (lambda ()
                     (hcatch (lambda () (maskf (lambda () (kill x 'to-x))))
                             (lambda (e) (set! seen e)))))])
    (check! (at label "A blocks") (wait-until (throwing? a)))
    (check-equal! (at label "X has A's entry") '((to-x #f)) (pending-of x))
    (check-equal! (string-append label ": 0") 0 (kill a 'kill))
    (check-equal! (string-append label ": X's pending is empty") '() (thread-pending x))
    (check-equal! (string-append label ": A runnable") status-running (thread-status a))
    (prim:putMVar^ gate 0)
    (check! (string-append label ": join") (join!))
    (check-equal! (string-append label ": delivered to A") 'kill seen)
    (check-equal! (string-append label ": X finished") status-finished (thread-status x))
    (clean! label)))

(twelve-case "12, mask 0" no-mask)
(twelve-case "12, mask 2" mask2)

;; Mask 1: a third thread T blocks on A. X's end wakes A (0); A's mask
;; ends and takes T's entry; T wakes.
(let* ([gate (prim:newMVar^)]
       [x (masked-x gate)]
       [seen (new-log)]
       [t-got #f]
       [throw (lambda () (log! seen (kill x 'to-x)))]
       [a (spawn-logging seen (lambda () (mask1 throw)))])
  (check! "12, mask 1: A blocks" (wait-until (throwing? a)))
  (let ([t (spawn (lambda () (set! t-got (kill a 'kill))))])
    (check! "12, mask 1: T blocks" (wait-until (throwing? t)))
    (check-equal! "12, mask 1: X still has A's entry" '((to-x #f)) (pending-of x))
    (prim:putMVar^ gate 0)
    (check! "12, mask 1: join" (join!))
    (check-equal! "12, mask 1: A's kill gave 0, then T's entry" '(0 kill) (logged seen))
    (check-equal! "12, mask 1: T got 0" 0 t-got)
    (clean! "12, mask 1")))

;;; Two threads throwing at each other

;; B, at mask 1, is blocked throwing at A. A, at mask 2, throws at B:
;; B is masked, so A blocks too, and block!'s entry delivers B's entry
;; in A (A is interruptible there) and wakes B. No deadlock.
(let* ([a-seen (new-log)]
       [b-got #f]
       [a #f]
       [b #f]
       [a-body (lambda ()
                 (mask2 (lambda ()
                          (wait-until (lambda () (and b ((throwing? b)))))
                          (log! a-seen (list 'killed-b (kill b 'from-a))))))])
  (set! a (spawn-logging a-seen a-body))
  (prim:yield^)
  (set! b (spawn (lambda () (mask1 (lambda () (set! b-got (kill a 'from-b)))))))
  (check! "mutual: join" (join!))
  (check-equal! "mutual: A got B's exception" '(from-b) (logged a-seen))
  (check-equal! "mutual: B got 0" 0 b-got)
  (check-equal! "mutual: both pendings empty" '(() ())
                (list (thread-pending a) (thread-pending b)))
  (clean! "mutual"))

;;; A thrower with its own pending entry

;; A, at mask 2, has an entry of its own and throws to a masked X:
;; block!'s entry takes A's entry out of X's pending and delivers A's.
(let* ([gate (prim:newMVar^)]
       [x (masked-x gate)]
       [seen #f]
       [a (spawn (lambda ()
                   (hcatch (lambda ()
                             (mask2 (lambda ()
                                      (queue-throwto! (current-thread) #f 'own "own")
                                      (kill x 'to-x))))
                           (lambda (e) (set! seen e)))))])
  (check! "own pending: A ends" (wait-until (status-is? a status-finished)))
  (check-equal! "own pending: A took its own" 'own seen)
  (check-equal! "own pending: X's pending is empty" '() (thread-pending x))
  (prim:putMVar^ gate 0)
  (check! "own pending: join" (join!))
  (clean! "own pending"))

;;; conc068's shape

;; A child forked under mask_ throws at main; main, inside catch#,
;; kills the child and blocks (the child is masked). The child's throw
;; takes main's entry out of its pending and main gets "foo".
(let* ([c #f]
       [c-got #f]
       [child (lambda () (set! c-got (kill me 'foo)))]
       [r (hcatch (lambda ()
                    (set! c (mask2 (lambda () (spawn child))))
                    (kill c 'kill)
                    'not-here)
                  (lambda (e) e))])
  (check-equal! "conc068: main got foo" 'foo r)
  (check-equal! "conc068: the child's pending is empty" '() (thread-pending c))
  (check! "conc068: join" (join!))
  (check-equal! "conc068: the child got 0, finished" (list 0 status-finished)
                (list c-got (thread-status c)))
  (clean! "conc068"))

;;; thread-exit! wakes the blocked throwers

;; Three throwers block on X (masked, on gate). X's end wakes them
;; all. finished: X returns; died: X kills itself with no frame.
(define (exit-case label die?)
  (let* ([gate (prim:newMVar^)]
         [x (mask1 (lambda ()
                     (spawn (lambda ()
                              (prim:takeMVar^ gate)
                              (when die? (kill (current-thread) 'self))))))]
         [got (list #f #f #f)]
         [ts (map (lambda (i)
                    (spawn (lambda () (set-car! (list-tail got i) (kill x i)))))
                  '(0 1 2))])
    (check! (string-append label ": the throwers block")
            (wait-until (lambda ()
                          (for-all (lambda (t) (= (thread-status t)
                                                  status-blocked-on-msg-throw-to))
                                   ts))))
    (check-equal! (string-append label ": X has the three, newest first")
                  '((2 #f) (1 #f) (0 #f)) (pending-of x))
    (prim:putMVar^ gate 0)
    (check! (string-append label ": join") (join!))
    (check-equal! (string-append label ": all got 0") '(0 0 0) got)
    (check-equal! (string-append label ": X's status, pending")
                  (list (if die? status-died status-finished) '())
                  (list (thread-status x) (thread-pending x)))
    (clean! label)))

(exit-case "exit wakes, finished" #f)
(exit-case "exit wakes, died" #t)

;;; LIFO

;; Two throwers on a masked X: the newest is delivered first.
(let* ([gate (prim:newMVar^)]
       [seen (new-log)]
       [inner (lambda ()
                (hcatch (lambda () (mask1 (lambda () (prim:takeMVar^ gate))))
                        (lambda (e) (log! seen e))))]
       [x (spawn-logging seen inner)])
  (check! "LIFO: X blocks" (wait-until (status-is? x status-blocked-on-mvar)))
  (let* ([b1 (spawn (lambda () (kill x 'p1)))]
         [_ (check! "LIFO: b1 blocks" (wait-until (throwing? b1)))]
         [b2 (spawn (lambda () (kill x 'p2)))])
    (check! "LIFO: b2 blocks" (wait-until (throwing? b2)))
    (prim:putMVar^ gate 0)
    (check! "LIFO: join" (join!))
    (check-equal! "LIFO: p2 first" '(p2 p1) (logged seen))
    (clean! "LIFO")))

;;; Inside atomically# at mask 0: the thrower does not block, and the
;;; transaction aborts at A's next step (D290)

(let* ([go? #f]
       [seen (new-log)]
       [after? #f]
       [b-got #f]
       [tv (prim:newTVar^ 0)]
       [tx (lambda (s)
             (prim:writeTVar^ tv 1)
             (wait-until (lambda () go?))
             'tx)]
       [a (spawn-logging seen
                         (lambda ()
                           (prim:atomically^ tx)
                           (prim:yield^)
                           (set! after? #t)))])
  (check! "atomically#: A inside" (wait-until (lambda () (thread-trec a))))
  (check-equal! "atomically#: A at mask 0" 0 (thread-mask a))
  (let ([b (spawn (lambda () (set! b-got (kill a 'kill))))])
    (check! "atomically#: join" (join!))
    (check-equal! "atomically#: the thrower got 0, no block" '(0 #f)
                  (list b-got go?))
    (check-equal! "atomically#: aborted, nothing committed" '((kill) #f 0 #f)
                  (list (logged seen) after? (prim:readTVarIO^ tv) (thread-trec a)))
    (clean! "atomically#")))

;;; A frameless target with thunks under evaluation (a tool thread)

;; It does not die now: it keeps status 0 until its step. A second
;; kill sees the raised entry and no frame: 0.
(let* ([gate (prim:newMVar^)]
       [th (mk (lambda () (prim:takeMVar^ gate) 'never))]
       [after? #f]
       [a (spawn (lambda () (whnf th) (set! after? #t)))])
  (check! "frameless with thunks: A blocks"
          (wait-until (status-is? a status-blocked-on-mvar)))
  (check-equal! "frameless with thunks: 0" 0 (kill a 'kill))
  (check-equal! "frameless with thunks: runnable, raised"
                (list status-running '((kill #t)))
                (list (thread-status a) (pending-of a)))
  (check-equal! "frameless with thunks: again, 0" 0 (kill a 'again))
  (check-equal! "frameless with thunks: nothing more queued" '((kill #t)) (pending-of a))
  (check! "frameless with thunks: join" (join!))
  (check-equal! "frameless with thunks: died, frozen, nothing after"
                (list status-died 'frozen #f)
                (list (thread-status a) (thunk-state th) after?))
  (clean! "frameless with thunks"))

;;; throwto002's shape

;; Two children under mask kill each other in restore, n rounds each.
;; Both make progress, no deadlock, pending never holds more than 2.
;; No yield in the loop: only the blocked kills switch. Without the
;; raised entries one thread would queue n entries in its slice.
(let* ([n 300]
       [max-pending 0]
       [a #f]
       [b #f]
       [counts (list 0 0)]
       [caught (list 0 0)]
       [bump! (lambda (l i) (set-car! (list-tail l i) (+ 1 (list-ref l i))))]
       [body (lambda (i other)
               (lambda ()
                 (wait-until (lambda () (and a b)))
                 (let loop ([k 0])
                   (when (< k n)
                     (hcatch (lambda ()
                               (unmask (lambda ()
                                         (kill (other) 'k)
                                         (bump! counts i))))
                             (lambda (e) (bump! caught i)))
                     (set! max-pending (max max-pending
                                            (length (thread-pending a))
                                            (length (thread-pending b))))
                     (loop (+ k 1))))))])
  (mask2 (lambda ()
           (set! a (spawn (body 0 (lambda () b))))
           (set! b (spawn (body 1 (lambda () a))))))
  (check! "throwto002: join" (join!))
  (check-equal! "throwto002: both finished" (list status-finished status-finished)
                (list (thread-status a) (thread-status b)))
  (check! "throwto002: both killed and caught some"
          (for-all positive? (append counts caught)))
  (check! "throwto002: pending at most 2" (<= max-pending 2))
  (clean! "throwto002"))

;;; A blocked thrower killed inside a thunk, then resumed

;; A forces t, whose code throws to a masked X: A blocks (12) in it.
;; Main kills A: t is frozen. B forces t and resumes it: killThread#
;; runs again in B, blocks B on a new entry, and returns 0 when X
;; ends. t's value is that 0.
(let* ([gate (prim:newMVar^)]
       [x (masked-x gate)]
       [runs 0]
       [body-thread #f]
       [t (mk (lambda ()
                (set! runs (+ runs 1))
                (let ([v (kill x 'to-x)])
                  (set! body-thread (current-thread))
                  v)))]
       [a-saw (new-log)]
       [a (spawn-logging a-saw (lambda () (whnf t)))])
  (check! "resume: A blocks" (wait-until (throwing? a)))
  (check-equal! "resume: 0" 0 (kill a 'kill))
  (check! "resume: A ends" (wait-until (status-is? a status-finished)))
  (check-equal! "resume: A's handler, t frozen, X's pending empty"
                (list '(kill) 'frozen '())
                (list (logged a-saw) (thunk-state t) (thread-pending x)))
  (let* ([got #f]
         [b (spawn (lambda () (set! got (whnf t))))])
    (check! "resume: B blocks on a new entry" (wait-until (throwing? b)))
    (check-equal! "resume: X has B's entry" (list '((to-x #f)) #t)
                  (list (pending-of x)
                        (eq? (throwto-msg-source (car (thread-pending x))) b)))
    (prim:putMVar^ gate 0)
    (check! "resume: join" (join!))
    (check-equal! "resume: killThread# gave 0 in B, the code ran once"
                  (list 0 1 #t 'evaluated)
                  (list got runs (eq? body-thread b) (thunk-state t)))
    (clean! "resume")))

;;; A target in a safe C call (10, 11): the thrower blocks, whatever
;;; the mask (Note [Throwing] case 4). The target is a thread record
;;; set by hand: the real call is in rt-async.ss.

(for-each
 (lambda (status)
   (for-each
    (lambda (mask)
      (let* ([label (format "C call ~a, mask ~a" status mask)]
             [t (new-thread!)]
             [got 'none])
        (thread-status-set! t status)
        (thread-blocked-on-set! t 'foreign)
        (thread-mask-set! t mask)
        (let ([c (spawn (lambda () (set! got (kill t 'x))))]
              [source-of (lambda (t) (throwto-msg-source (car (thread-pending t))))])
          (check! (at label "the thrower blocks with 12") (wait-until (throwing? c)))
          (check-equal! (at label "its entry is in the target's pending")
                        (list '((x #f)) #t)
                        (list (pending-of t)
                              (and (pair? (thread-pending t)) (eq? (source-of t) c))))
          (check-equal! (at label "the target is as it was") (list status 'foreign mask)
                        (list (thread-status t) (thread-blocked-on t) (thread-mask t)))
          ;; Clean up: 12 is interruptible, so the thrower dies now; its
          ;; entry goes with it.
          (check-equal! (at label "the thrower killed: 0") 0 (kill c 'stop))
          (check! (at label "join") (join!))
          (check-equal! (at label "the thrower died, killThread# never returned")
                        (list status-died 'none)
                        (list (thread-status c) got))
          (check-equal! (at label "the target's pending is empty") '() (thread-pending t))
          (clean! label))))
    '(0 1 2)))
 (list status-blocked-on-foreign-call status-blocked-on-foreign-call-interruptible))

;;; A status throwTo does not know: a Chez error

(let ([t (new-thread!)])
  (thread-status-set! t 13)
  (check! "status 13: a Chez error"
          (let ([text (error-text (lambda () (kill t 'x)))])
            (and text (contains? text "unknown state"))))
  (check! "status 13: interrupts on" (interrupts-on?))
  (check-equal! "status 13: nothing pending" '() (thread-pending t)))

;;; The end

(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no Chez error in a forked thread" '() child-errors)
