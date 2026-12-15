;;; Tests for thunks shared by threads: per-thread blackholes, the
;;; waiters, the wake at update (Note [Blackholes and waiters] in
;;; (vhc runtime thunk)). An rt- test: make test runs it against both
;;; variants.
;;;
;;; This file's thread is the main thread. Children record what they
;;; see and main checks it (rt-sched.ss's header). It sorts after
;;; rt-mvar.ss, which forks first in the portable pass. It sets
;;; base-exception-handler like rt-mvar.ss, and restores it at the end.
;;;
;;; The thunks block on a gate MVar, so main decides when they end.
;;; Always open the gates before a reset (rt-mvar.ss's header).
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime mvar)
        (vhc runtime sched)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime thunk)
        (vhc runtime thread))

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

;; This file tests the switch, not the timer (rt-preempt.ss does).
(define old-quantum (scheduler-quantum))
(set-scheduler-quantum! long-quantum)

;; A thunk whose code counts its runs in (car runs), takes gate, then
;; gives (body).
(define (gated runs gate body)
  (make-thunk1 (lambda (self fv1)
                 (set-car! runs (+ (car runs) 1))
                 (prim:takeMVar^ gate)
                 (body))
               0))

;; Forces t under catch#: t's value, or (caught . payload).
(define (force-caught t)
  (catch (lambda (s) (whnf t)) (lambda (e s) (cons 'caught e))))

;; The number of waiters on t: 0 unless its code is a waiters record.
(define (waiters-on t)
  (let ([q (thunk-code t)])
    (if (blackhole-waiters? q) (blackhole-waiters-length q) 0)))

;; The payload of the Haskell exception (thunk) raises, or #f.
(define (payload-of thunk)
  (let ([c (raised thunk)])
    (and (haskell-exception? c) (haskell-exception-payload c))))

;; Opens the window, runs the S02 hook on t, closes it.
(define (unqueue! t)
  (disable-interrupts)
  (let ([r (remove-from-blackhole-queue! t)])
    (enable-interrupts)
    r))

;;; 1. Two threads, one shared thunk

(let* ([gate (prim:newMVar^)]
       [runs (list 0)]
       [t (gated runs gate (lambda () 42))]
       [got '()]
       [a (prim:fork^ (act (lambda () (set! got (cons (cons 'a (whnf t)) got)))))]
       [b (prim:fork^ (act (lambda () (set! got (cons (cons 'b (whnf t)) got)))))])
  (prim:yield^)
  (check-equal! "shared: A blocked on the gate" status-blocked-on-mvar (thread-status a))
  (check-equal! "shared: B's threadStatus# from main is 2" '(2 0 0)
                (vals (lambda () (prim:threadStatus^ b))))
  (check-equal! "shared: status-blocked-on-black-hole" status-blocked-on-black-hole
                (thread-status b))
  (check-equal! "shared: evaluating" 'evaluating (thunk-state t))
  (check! "shared: code is a waiters record" (blackhole-waiters? (thunk-code t)))
  (check-equal! "shared: one waiter" 1 (waiters-on t))
  (check! "shared: owned by A's blackhole"
          (eq? (thread-blackhole a) (blackhole-waiters-blackhole (thunk-code t))))
  (check-equal! "shared: run queue empty" 0 (run-queue-length))
  (prim:putMVar^ gate 0)
  (check! "shared: join" (join!))
  (check-equal! "shared: both got 42" '((a . 42) (b . 42)) (reverse got))
  (check-equal! "shared: the code ran once" 1 (car runs))
  (check-equal! "shared: code is #f" #f (thunk-code t))
  (check-equal! "shared: B not blocked, finished" (list #f status-finished)
                (list (thread-blocked-on b) (thread-status b)))
  (check! "shared: interrupts on" (interrupts-on?))
  (check-clean! "shared"))

;;; 2. A raise inside a shared thunk

(let* ([gate (prim:newMVar^)]
       [runs (list 0)]
       [boom (list 'boom)]
       [t (gated runs gate (lambda () (prim:raise^ boom)))]
       [got '()])
  (prim:fork^ (act (lambda () (set! got (cons (cons 'a (force-caught t)) got)))))
  (prim:fork^ (act (lambda () (set! got (cons (cons 'b (force-caught t)) got)))))
  (prim:yield^)
  (check-equal! "raise: one waiter" 1 (waiters-on t))
  (prim:putMVar^ gate 0)
  (check! "raise: join" (join!))
  (check-equal! "raise: both caught it" '(a b) (map car (reverse got)))
  (check! "raise: the same payload (eq?) in both"
          (for-all (lambda (p) (and (eq? 'caught (cadr p)) (eq? boom (cddr p)))) got))
  (check-equal! "raise: the code ran once" 1 (car runs))
  (check-equal! "raise: the re-raise code is there" 'unevaluated (thunk-state t))
  (check! "raise: interrupts on" (interrupts-on?))
  (check-clean! "raise"))

;;; 3. The owner dies of an uncaught exception

(let* ([gate (prim:newMVar^)]
       [runs (list 0)]
       [boom (list 'boom)]
       [t (gated runs gate (lambda () (prim:raise^ boom)))]
       [got #f]
       [a (prim:fork^ (act (lambda () (whnf t))))])
  (prim:fork^ (act (lambda () (set! got (force-caught t)))))
  (prim:yield^)
  (check-equal! "owner dies: one waiter" 1 (waiters-on t))
  (prim:putMVar^ gate 0)
  (check! "owner dies: join" (join!))
  (check-equal! "owner dies: A died" status-died (thread-status a))
  (check! "owner dies: B caught the same payload"
          (and (pair? got) (eq? 'caught (car got)) (eq? boom (cdr got))))
  (check-equal! "owner dies: the code ran once" 1 (car runs))
  (check-clean! "owner dies"))

;;; 4. <<loop>> per thread

;; (a) A child forces its own looping thunk: NonTermination there.
(let* ([t (make-thunk1 (lambda (self fv1) (whnf self)) 0)]
       [got #f])
  (prim:fork^ (act (lambda () (set! got (force-caught t)))))
  (check! "loop: join" (join!))
  (check-equal! "loop: the child got NonTermination" '(caught . NonTermination) got)
  (check! "loop: main runs" (eq? (current-thread) me))
  (check-clean! "loop"))

;; (b) B waits on t; then A forces t inside t: our own blackhole
;; through a waiters record. B gets the re-raise.
(let* ([gate (prim:newMVar^)]
       [runs (list 0)]
       [t #f]
       [got '()])
  (set! t (gated runs gate (lambda () (whnf t))))
  (prim:fork^ (act (lambda () (set! got (cons (cons 'a (force-caught t)) got)))))
  (prim:fork^ (act (lambda () (set! got (cons (cons 'b (force-caught t)) got)))))
  (prim:yield^)
  (check-equal! "loop with waiters: one waiter" 1 (waiters-on t))
  (prim:putMVar^ gate 0)
  (check! "loop with waiters: join" (join!))
  (check-equal! "loop with waiters: both got NonTermination"
                '((a caught . NonTermination) (b caught . NonTermination))
                (reverse got))
  (check-equal! "loop with waiters: the code ran once" 1 (car runs))
  (check-clean! "loop with waiters"))

;;; 5. Many waiters

(let* ([gate (prim:newMVar^)]
       [runs (list 0)]
       [t (gated runs gate (lambda () 42))]
       [n 0]
       [bad 0])
  (let loop ([i 0])
    (when (< i 1001)
      (prim:fork^ (act (lambda ()
                         (if (eqv? 42 (whnf t))
                             (set! n (+ n 1))
                             (set! bad (+ bad 1))))))
      (loop (+ i 1))))
  (prim:yield^)
  (check-equal! "1000 waiters: queued on t" 1000 (waiters-on t))
  (prim:putMVar^ gate 0)
  (check! "1000 waiters: join" (join!))
  (check-equal! "1000 waiters: all got 42" '(1001 0) (list n bad))
  (check-equal! "1000 waiters: the code ran once" 1 (car runs)))

;;; 6. Wake order: newest first (GHC, Order.hs)

(let* ([gate (prim:newMVar^)]
       [runs (list 0)]
       [t (gated runs gate (lambda () 42))]
       [order '()])
  (for-each
   (lambda (tag)
     (prim:fork^ (act (lambda () (whnf t) (set! order (cons tag order))))))
   '(a b c d))
  (prim:yield^)
  (check-equal! "order: three waiters" 3 (waiters-on t))
  (prim:putMVar^ gate 0)
  (check! "order: join" (join!))
  (check-equal! "order: GHC's" '(a d c b) (reverse order)))

;;; 7. The owner is promoted (GHC, Promote.hs)

;; A yields inside the thunk, so it is at the queue's tail when B
;; blocks. B's block moves it to the front: A ends before C runs.
(let* ([order '()]
       [say (lambda (s) (set! order (cons s order)))]
       [t (make-thunk1 (lambda (self fv1)
                         (say "A in")
                         (prim:yield^)
                         (say "A out")
                         42)
                       0)])
  (prim:fork^ (act (lambda () (whnf t) (say "A done"))))
  (prim:fork^ (act (lambda () (say (format "B ~a" (whnf t))))))
  (prim:fork^ (act (lambda () (say "C"))))
  (check! "promote: join" (join!))
  (check-equal! "promote: GHC's order" '("A in" "A out" "A done" "C" "B 42")
                (reverse order))
  (check-equal! "promote: run queue empty" 0 (run-queue-length)))

;;; 8. A woken waiter blocks again on a new owner

;; t raises under A's catch#; the landing wakes B. A's handler then
;; gives t a new code and forces it before B runs: B finds A's new
;; claim and blocks again.
(let* ([gate (prim:newMVar^)]
       [gate2 (prim:newMVar^)]
       [runs (list 0)]
       [t (gated runs gate (lambda () (prim:raise^ 'boom)))]
       [code2 (lambda (self fv1) (prim:takeMVar^ gate2) 7)]
       [got '()]
       [b #f])
  (prim:fork^ (act (lambda ()
                     (catch (lambda (s) (whnf t))
                            (lambda (e s)
                              (thunk-code-set! t code2)
                              (set! got (cons (cons 'a (whnf t)) got)))))))
  (set! b (prim:fork^ (act (lambda () (set! got (cons (cons 'b (whnf t)) got))))))
  (prim:yield^)
  (check-equal! "again: one waiter" 1 (waiters-on t))
  (prim:putMVar^ gate 0)
  (prim:yield^)
  (prim:yield^)
  (check-equal! "again: B blocked again, status 2" status-blocked-on-black-hole
                (thread-status b))
  (check-equal! "again: one waiter on the new claim" 1 (waiters-on t))
  (prim:putMVar^ gate2 0)
  (check! "again: join" (join!))
  (check-equal! "again: both got the new value" '((a . 7) (b . 7)) (reverse got))
  (check-clean! "again"))

;;; 9. Orphans: nobody will update the thunk

(let* ([done (prim:fork^ (act (lambda () 0)))]
       [joined (join!)]
       [t1 (make-thunk1 (lambda (self fv1) 1) 0)]
       [t2 (make-thunk1 (lambda (self fv1) 1) 0)]
       [t3 (make-thunk1 (lambda (self fv1) 1) 0)])
  (check! "orphan: join" joined)
  (check-equal! "orphan: the owner finished" status-finished (thread-status done))
  (thunk-code-set! t1 (thread-blackhole done))
  (thunk-code-set! t2 (make-blackhole #f))
  (thunk-code-set! t3 (thread-blackhole done))
  (check-equal! "orphan: finished owner" 'NonTermination
                (payload-of (lambda () (whnf t1))))
  (check-equal! "orphan: no owner" 'NonTermination (payload-of (lambda () (whnf t2))))
  (thread-status-set! done status-died)
  (check-equal! "orphan: dead owner" 'NonTermination (payload-of (lambda () (whnf t3))))
  (check! "orphan: interrupts on" (interrupts-on?))
  (check-clean! "orphan"))

;;; 10. The S02 hook: remove-from-blackhole-queue!

(let* ([gate (prim:newMVar^)]
       [runs (list 0)]
       [t (gated runs gate (lambda () 42))]
       [got #f]
       [a (prim:fork^ (act (lambda () (whnf t))))]
       [b (prim:fork^ (act (lambda () (set! got (whnf t)))))])
  (prim:yield^)
  (check-equal! "hook: one waiter" 1 (waiters-on t))
  (check-equal! "hook: B removed" #t (unqueue! b))
  (check-equal! "hook: no waiter" 0 (waiters-on t))
  (check-equal! "hook: B still blocked" status-blocked-on-black-hole (thread-status b))
  (check-equal! "hook: twice gives #f" #f (unqueue! b))
  (check-equal! "hook: a thread not blocked gives #f" #f (unqueue! me))
  (check-equal! "hook: a thread blocked on an MVar gives #f" #f (unqueue! a))
  (wake! b 0)
  (prim:yield^)
  (check-equal! "hook: B re-forced and blocked again" 1 (waiters-on t))
  (check-equal! "hook: B's status" status-blocked-on-black-hole (thread-status b))
  (prim:putMVar^ gate 0)
  (check! "hook: join" (join!))
  (check-equal! "hook: B got the value" 42 got)
  (check-equal! "hook: the code ran once" 1 (car runs)))

;; Removing the middle and the head of three waiters.
(let* ([gate (prim:newMVar^)]
       [runs (list 0)]
       [t (gated runs gate (lambda () 42))]
       [order '()])
  (prim:fork^ (act (lambda () (whnf t))))
  (let ([ws (map (lambda (tag)
                   (prim:fork^ (act (lambda () (whnf t) (set! order (cons tag order))))))
                 '(b c d))])
    (prim:yield^)
    (check-equal! "hook three: three waiters" 3 (waiters-on t))
    (check-equal! "hook three: remove the middle" #t (unqueue! (cadr ws)))
    (check-equal! "hook three: remove the head" #t (unqueue! (caddr ws)))
    (check-equal! "hook three: one left" 1 (waiters-on t))
    (prim:putMVar^ gate 0)
    ;; Not join!: C and D stay blocked. The owner runs, then B.
    (prim:yield^)
    (prim:yield^)
    (check-equal! "hook three: only B woken" '(b) order)
    (check-equal! "hook three: C and D still blocked"
                  (list status-blocked-on-black-hole status-blocked-on-black-hole)
                  (map thread-status (cdr ws)))
    (wake! (cadr ws) 0)
    (wake! (caddr ws) 0)
    (check! "hook three: join the removed" (join!))
    (check-equal! "hook three: they re-forced" '(b c d) (reverse order))))

;;; 11. Errors before blocking

(let* ([gate (prim:newMVar^)]
       [runs (list 0)]
       [t (gated runs gate (lambda () 42))])
  (prim:fork^ (act (lambda () (whnf t))))
  (prim:yield^)
  (check-equal! "errors: t claimed" 'evaluating (thunk-state t))
  (set-current-thread! #f)
  (let ([r (chez-error? (lambda () (whnf t)))])
    (set-current-thread! me)
    (check! "errors: no current thread is a Chez error" r))
  (check! "errors: no current thread: interrupts on" (interrupts-on?))
  (check! "errors: an open window is a Chez error"
          (chez-error? (lambda () (disable-interrupts) (whnf t))))
  (check! "errors: open window: interrupts on" (interrupts-on?))
  (check-equal! "errors: nobody queued" 0 (waiters-on t))
  (prim:putMVar^ gate 0)
  (check! "errors: join" (join!))
  (check-equal! "errors: the value" 42 (whnf t))
  (check-clean! "errors"))

;;; 12. Each thread its own blackhole

(let ([seen '()])
  (define (child tag)
    (act (lambda ()
           (let ([bh (current-blackhole)])
             (set! seen (cons (list tag
                                    (eq? bh (thread-blackhole (current-thread)))
                                    (eq? (current-thread) (blackhole-owner bh))
                                    (eq? bh (thread-blackhole me)))
                              seen))))))
  (prim:fork^ (child 'a))
  (prim:fork^ (child 'b))
  (check! "own: join" (join!))
  (check-equal! "own: each child's" '((a #t #t #f) (b #t #t #f)) (reverse seen))
  (check! "own: main's after the join" (eq? (current-blackhole) (thread-blackhole me)))
  (reset!)
  (check! "own: main's after a reset" (eq? (current-blackhole) (thread-blackhole me))))

;;; 13. D103: a thread blocked on a thunk nothing holds is collected

;; A owns t and blocks on an MVar nobody else holds; B blocks on t.
;; Only weak pairs hold them after this returns.
(define (blocked-on-thunk)
  (let* ([gate (prim:newMVar^)]
         [t (gated (list 0) gate (lambda () 0))])
    (cons (weak-cons (prim:fork^ (act (lambda () (whnf t)))) '())
          (weak-cons (prim:fork^ (act (lambda () (whnf t)))) '()))))

(let ([ws (blocked-on-thunk)])
  (prim:yield^)
  (check-equal! "D103: B blocked on the thunk" status-blocked-on-black-hole
                (thread-status (car (cdr ws))))
  (gc!)
  (check! "D103: B is collected" (bwp-object? (car (cdr ws))))
  (check! "D103: A is collected" (bwp-object? (car (car ws))))
  (reset!)
  (check-equal! "D103: live 1 after the reset" 1 (live-thread-count)))

;;; The end

(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no Chez error in a forked thread" '() child-errors)
