;;; Tests for async exceptions: killThread# on the current thread,
;;; sched's deliver-pending! and the safe points, thunk's freeze
;;; (Note [Delivery] in (vhc runtime sched), Note [Freezing] in (vhc
;;; runtime thunk)). An rt- test: make test runs it against both
;;; variants.
;;;
;;; This file's thread is the main thread. Children record what they
;;; see and main checks it (rt-sched.ss's header). It sets
;;; base-exception-handler like rt-sched.ss, and restores it and the
;;; quantum at the end. Every wait has a bound: a broken delivery
;;; makes a check fail, not the run hang.
;;;
;;; Most tests here queue entries with queue-throwto!, to reach each
;;; safe point; killThread# to another thread has its own file,
;;; rt-throwto.ss. Forcing a frozen thunk again (resuming it) has its
;;; own file too, rt-resume.ss; the retry tests here (11, 12) resume
;;; by a plain force.
;;;
;;; Main must never get an entry while it waits unmasked with no
;;; frame: its next yield would deliver it there, a Chez error. So
;;; main queues to itself only inside a catch#, or masked.
(import (chezscheme) (tests harness) (tests rt-util)
        (only (tests unit-util) contains?)
        (vhc runtime sched)
        (vhc runtime async)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime mvar)
        (vhc runtime thunk)
        (vhc runtime thread)
        (only (vhc runtime stm) prim:atomically^ prim:newTVar^ prim:writeTVar^
              prim:readTVarIO^)
        (only (vhc runtime ffi) foreign-call)
        (only (vhc runtime prims) make-pinned-bytevector))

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

;; The text of the Chez error f raises, or #f. A Haskell exception is
;; not one.
(define (error-text f)
  (guard (c [(haskell-exception? c) #f]
            [(error? c) (text-of c)]
            [else #f])
    (f)
    #f))

;; Sets the quantum and starts a slice with it (yield# switches main
;; in again).
(define (quantum! ns)
  (set-scheduler-quantum! ns)
  (prim:yield^))

(quantum! long-quantum)

(define (spawn f) (prim:fork^ (act f)))

(define (hcatch io h) (catch (lambda (s) (io)) (lambda (e s) (h e))))

(define (mask2 io) (prim:maskAsyncExceptions^ (lambda (s) (io))))

(define (mask1 io) (prim:maskUninterruptible^ (lambda (s) (io))))

(define (unmask io) (prim:unmaskAsyncExceptions^ (lambda (s) (io))))

(define (get-mask) (prim:getMaskingState^))

;; A thunk whose code runs (body).
(define (mk body) (make-thunk1 (lambda (t fv1) (body)) 0))

;; killThread# on the current thread.
(define (kill-self! e) (prim:killThread^ (current-thread) e))

;; Yields until (pred), at most 20000 times. #f if it never held.
(define (wait-until pred)
  (let loop ([n 0])
    (cond
      [(pred) #t]
      [(= n 20000) #f]
      [else (prim:yield^) (loop (+ n 1))])))

(define (status-is? t s) (lambda () (= (thread-status t) s)))

;; A log of what a thread saw: log! adds to it, logged gives it in
;; order.
(define (new-log) (box '()))
(define (log! b x) (set-box! b (cons x (unbox b))))
(define (logged b) (reverse (unbox b)))

;; check-clean!, plus nothing pending on main.
(define (clean! label)
  (check-equal! (string-append label ": nothing pending") '() (thread-pending me))
  (check! (string-append label ": interrupts on") (interrupts-on?))
  (check-clean! label))

;; One fork first: in the portable pass the first fork takes the base
;; continuation of every thread (rt-sched.ss's header).
(check! "first fork: join" (begin (spawn void) (join!)))

;;; The marker and the small parts

(check! "async-marker: a record, not a symbol"
        (and (record? async-marker) (not (symbol? async-marker))))

(let ([t (new-thread!)])
  (check-equal! "interruptible-now?: mask 0, any block" '(#t #t #t)
                (map (lambda (s) (interruptible-now? t s))
                     (list status-blocked-on-mvar status-blocked-on-black-hole
                           status-blocked-on-delay)))
  (thread-mask-set! t 2)
  (check-equal! "interruptible-now?: mask 2, GHC's interruptible()"
                '(#t #t #t #t #t #t #f)
                (map (lambda (s) (interruptible-now? t s))
                     (list status-blocked-on-mvar status-blocked-on-mvar-read
                           status-blocked-on-read status-blocked-on-write
                           status-blocked-on-delay status-blocked-on-msg-throw-to
                           status-blocked-on-black-hole)))
  (thread-mask-set! t 1)
  (check-equal! "interruptible-now?: mask 1, none" #f
                (interruptible-now? t status-blocked-on-mvar))
  (thread-mask-set! t 0)
  ;; A transaction changes nothing: the delivery aborts it (D290).
  (thread-trec-set! t 'tx)
  (check-equal! "interruptible-now?: inside atomically#, as outside" #t
                (interruptible-now? t status-blocked-on-mvar))
  (thread-trec-set! t #f)
  (disable-interrupts)
  (let ([r (remove-blocked! t)])
    (enable-interrupts)
    (check-equal! "remove-blocked!: a thread not blocked" #f r)))

(let* ([t (new-thread!)]
       [e1 (queue-throwto! t #f 'a "a")]
       [e2 (queue-throwto! t me 'b "b")])
  (check-equal! "queue-throwto!: at the front (LIFO)" (list e2 e1) (thread-pending t))
  (check-equal! "queue-throwto!: the fields" (list #f t 'a "a" #f me)
                (list (throwto-msg-source e1) (throwto-msg-target e1)
                      (throwto-msg-payload e1) (throwto-msg-message e1)
                      (throwto-msg-raised? e1) (throwto-msg-source e2))))

;; A raised first entry stays first.
(let* ([t (new-thread!)]
       [r (make-throwto-msg #f t 'r "r" #t)])
  (thread-pending-set! t (list r))
  (let* ([e1 (queue-throwto! t #f 'a "a")]
         [e2 (queue-throwto! t #f 'b "b")])
    (check-equal! "queue-throwto!: after a raised entry" (list r e2 e1)
                  (thread-pending t))))

;; deliver-pending! checks its count: at 0 a Chez error, nothing
;; popped. Main is masked so that no safe point delivers the entry.
(thread-mask-set! me 2)
(queue-throwto! me #f 'x "x")
(check! "deliver-pending! at count 0: a Chez error"
        (let ([text (error-text deliver-pending!)])
          (and text (contains? text "disable count"))))
(check-equal! "deliver-pending! at count 0: nothing popped" 1
              (length (thread-pending me)))
(check! "deliver-pending! at count 0: interrupts on" (interrupts-on?))
(reset!)
(clean! "the count check")

;; The escape comes at count 1, as the raise funnel's: the landing
;; takes the window over. A frame by hand whose escape records it.
(thread-mask-set! me 2)
(let ([r (call/1cc
          (lambda (k)
            (thread-handlers-set!
             me (list (make-handler-frame 'h (update-list-head) 0
                                          (lambda (th)
                                            (let ([on? (interrupts-on?)])
                                              (enable-interrupts)
                                              (k (list on? (thrown? th)
                                                       (thrown-payload th)))))
                                          0 '())))
            (queue-throwto! me #f 'dx "dx")
            (disable-interrupts)
            (deliver-pending!)
            'returned))])
  (thread-handlers-set! me '())
  (thread-mask-set! me 0)
  (check-equal! "deliver-pending!: the escape comes at count 1" '(#f #t dx) r)
  (check! "deliver-pending!: interrupts on after the escape" (interrupts-on?)))
(clean! "the escape's count")

;;; 1, 5: a self-throw outside any thunk

(let* ([after? #f]
       [seen #f]
       [r (hcatch (lambda () (kill-self! 'boom) (set! after? #t) 'body)
                  (lambda (e)
                    (set! seen (list e (get-mask) (eq? (current-thread) me)
                                     (length (thread-pending me))))
                    'handled))])
  (check-equal! "self-throw: the handler's value" 'handled r)
  (check-equal! "self-throw: payload, mask 2, the thread, nothing pending"
                '(boom 2 #t 0) seen)
  (check! "self-throw: killThread# did not return" (not after?))
  (check-equal! "self-throw: unmasked after the handler" 0 (get-mask))
  (clean! "self-throw"))

;; Masked: the self-throw is raised all the same (stg_killMyself).
(let ([seen '()])
  (mask2 (lambda ()
           (hcatch (lambda () (kill-self! 'm2) 'body)
                   (lambda (e) (set! seen (cons (list e (get-mask)) seen))))))
  (mask1 (lambda ()
           (hcatch (lambda () (kill-self! 'm1) 'body)
                   (lambda (e) (set! seen (cons (list e (get-mask)) seen))))))
  (check-equal! "self-throw under mask_ and uninterruptibleMask_" '((m2 2) (m1 1))
                (reverse seen))
  (clean! "self-throw masked"))

;;; 2: inside one thunk

;; A thunk3 whose code throws before it clears s2 and s3.
(let* ([th (make-thunk3 (lambda (t fv1) (kill-self! 'p) 'never) 'a 'b 'c)]
       [r (hcatch (lambda () (whnf th)) (lambda (e) e))]
       [rec (thunk-code th)])
  (check-equal! "one thunk: caught" 'p r)
  (check-equal! "one thunk: frozen" 'frozen (thunk-state th))
  (check! "one thunk: a frozen record" (frozen? rec))
  (check-equal! "one thunk: dhead, stop, running" (list #t #t #f)
                (list (eq? (frozen-dhead rec) th) (eq? (frozen-stop rec) base-head)
                      (frozen-running rec)))
  (check! "one thunk: resume is a procedure" (procedure? (frozen-resume rec)))
  (check-equal! "one thunk: the slots stay" '(b c) (list (thunk3-s2 th) (thunk3-s3 th)))
  (check! "one thunk: s1 is the link" (eq? (thunk-s1 th) base-head))
  ;; Forcing it resumes it: killThread# returns, and the code goes on.
  (check-equal! "one thunk: forcing it resumes it" 'never (force-thunk th))
  (check-equal! "one thunk: then evaluated" (list 'evaluated 'never 'retired)
                (list (thunk-state th) (whnf th) (frozen-running rec)))
  (clean! "one thunk"))

;;; 3: three nested thunks, one record

(let* ([t3 (mk (lambda () (kill-self! 'p) 'never))]
       [t2 (mk (lambda () (whnf t3)))]
       [t1 (mk (lambda () (whnf t2)))]
       [r (hcatch (lambda () (whnf t1)) (lambda (e) e))]
       [rec (thunk-code t1)])
  (check-equal! "three thunks: caught" 'p r)
  (check! "three thunks: one record"
          (and (frozen? rec) (eq? rec (thunk-code t2)) (eq? rec (thunk-code t3))))
  (check-equal! "three thunks: the links" '(#t #t #t)
                (list (eq? (thunk-s1 t3) t2) (eq? (thunk-s1 t2) t1)
                      (eq? (thunk-s1 t1) base-head)))
  (check! "three thunks: dhead is the innermost" (eq? (frozen-dhead rec) t3))
  (clean! "three thunks"))

;;; 4: a thunk under catch# inside another thunk

(let* ([inner (mk (lambda () (kill-self! 'p) 'never))]
       [seen #f]
       [outer (make-thunk1
               (lambda (self fv1)
                 (let ([r (hcatch (lambda () (whnf inner)) (lambda (e) e))])
                   (set! seen (list r
                                    (eq? (update-list-head) self)
                                    (eq? (thunk-code self) (current-blackhole))
                                    (thunk-state inner)
                                    (eq? (frozen-stop (thunk-code inner)) self)))
                   r))
               0)]
       [v (whnf outer)])
  (check-equal! "catch# in a thunk: only the inner frozen, the head cut to the outer"
                '(p #t #t frozen #t) seen)
  (check-equal! "catch# in a thunk: the outer's value" 'p v)
  (check-equal! "catch# in a thunk: the outer is evaluated" 'evaluated
                (thunk-state outer))
  (clean! "catch# in a thunk"))

;;; The freeze over a waiters record

;; A claims th, then waits until B blocks on it; then A throws to
;; itself inside th. The freeze writes the record over the waiters
;; record and wakes B. B forces th again, finds it frozen and resumes
;; it: th's code goes on in B.
(let* ([b #f]
       [q #f]
       [claimed? #f]
       [a-saw #f]
       [b-got #f]
       [code-thread #f]
       [th (make-thunk1
            (lambda (self fv1)
              (set! claimed? #t)
              (wait-until
               (lambda () (and b (= (thread-status b) status-blocked-on-black-hole))))
              (set! q (thunk-code self))
              (kill-self! 'p)
              (set! code-thread (current-thread))
              'never)
            0)])
  (spawn (lambda () (hcatch (lambda () (whnf th)) (lambda (e) (set! a-saw e)))))
  (check! "freeze over waiters: A claims" (wait-until (lambda () claimed?)))
  (set! b (spawn (lambda () (set! b-got (whnf th)))))
  (check! "freeze over waiters: join" (join!))
  (check-equal! "freeze over waiters: A's handler" 'p a-saw)
  (check! "freeze over waiters: B blocked on a waiters record" (blackhole-waiters? q))
  (check-equal! "freeze over waiters: the waiters are gone" 0
                (blackhole-waiters-length q))
  (check-equal! "freeze over waiters: B resumed it" (list 'never #t status-finished)
                (list b-got (eq? code-thread b) (thread-status b)))
  (check-equal! "freeze over waiters: evaluated" 'evaluated (thunk-state th))
  (clean! "freeze over waiters"))

;;; 6: no frame

(let* ([after? #f]
       [th (mk (lambda () (kill-self! 'p) 'never))]
       [t (prim:fork^ (lambda (s) (whnf th) (set! after? #t) 0))])
  (check! "no frame: join" (join!))
  (check-equal! "no frame: died" status-died (thread-status t))
  (check! "no frame: nothing after the throw" (not after?))
  (check-equal! "no frame: the thunk frozen" 'frozen (thunk-state th))
  (check-equal! "no frame: live 1" 1 (live-thread-count))
  (clean! "no frame"))

;; In the main thread: a Chez error (a program's main has a frame).
(check! "no frame in main: a Chez error"
        (let ([text (error-text (lambda () (kill-self! 'p)))])
          (and text (contains? text "no handler frame"))))
(check! "no frame in main: interrupts on" (interrupts-on?))
(reset!)
(clean! "no frame in main")

;; Safe point (iv): killed before it ran.
(let* ([ran? #f]
       [c (spawn (lambda () (set! ran? #t)))])
  (queue-throwto! c #f 'kill "kill")
  (check! "killed before it ran: join" (join!))
  (check-equal! "killed before it ran: died" status-died (thread-status c))
  (check! "killed before it ran: nothing ran" (not ran?))
  (check-equal! "killed before it ran: nothing pending" '() (thread-pending c)))

;; Forked masked: the start does not deliver. The child runs, and its
;; unmask does.
(let* ([seen '()]
       [c (mask2 (lambda ()
                   (spawn (lambda ()
                            (set! seen (cons 'ran seen))
                            (hcatch (lambda ()
                                      (unmask (lambda () (set! seen (cons 'io seen)))))
                                    (lambda (e) (set! seen (cons e seen))))))))])
  (queue-throwto! c #f 'kill "kill")
  (check! "killed masked before it ran: join" (join!))
  (check-equal! "killed masked before it ran: delivered at the unmask" '(ran kill)
                (reverse seen)))

;; Killed inside unmask under mask_ with no catch#: only mask frames on
;; its list, so it has no frame and dies at once, in the thrower's
;; window (D302: has-handler-frame? passes mask frames).
(let* ([in? #f]
       [a (spawn (lambda ()
                   (mask2 (lambda ()
                            (unmask (lambda ()
                                      (set! in? #t)
                                      (let loop ([i 0])
                                        (when (< i 100000)
                                          (prim:yield^)
                                          (loop (+ i 1))))))))))])
  (check! "killed inside unmask, no catch#: A runs" (wait-until (lambda () in?)))
  (check-equal! "killed inside unmask, no catch#: two mask frames" 2
                (length (thread-handlers a)))
  (prim:killThread^ a 'x)
  (check-equal! "killed inside unmask, no catch#: died at once" status-died
                (thread-status a))
  (check! "killed inside unmask, no catch#: join" (join!)))

;;; 7: the queued shape (an entry with source #f)

;; At restore-mask! to 0: mask_'s end.
(let* ([inside #f]
       [after? #f]
       [r (hcatch (lambda ()
                    (mask2 (lambda ()
                             (queue-throwto! me #f 'late "late")
                             (set! inside (length (thread-pending me)))))
                    (set! after? #t)
                    'body)
                  (lambda (e) (list e (get-mask))))])
  (check-equal! "restore-mask!: masked, it waits" 1 inside)
  (check-equal! "restore-mask!: delivered at mask_'s end" '(late 2) r)
  (check! "restore-mask!: nothing after mask_ ran" (not after?))
  (clean! "restore-mask!"))

;; At unmaskAsyncExceptions#'s entry: io never runs.
(let* ([io? #f]
       [r (hcatch (lambda ()
                    (mask2 (lambda ()
                             (queue-throwto! me #f 'late "late")
                             (unmask (lambda () (set! io? #t)))
                             'masked)))
                  (lambda (e) e))])
  (check-equal! "unmask: delivered" 'late r)
  (check! "unmask: io never ran" (not io?))
  (clean! "unmask"))

;; At block!'s entry, mask 2: takeMVar# on an empty MVar does not
;; block.
(let* ([m (prim:newMVar^)]
       [r (hcatch (lambda ()
                    (mask2 (lambda ()
                             (queue-throwto! me #f 'late "late")
                             (prim:takeMVar^ m))))
                  (lambda (e) e))])
  (check-equal! "block! entry, take: delivered" 'late r)
  (check-equal! "block! entry, take: off the queue" 0 (mvar-queue-length m))
  (check-equal! "block! entry, take: running, not blocked" (list status-running #f)
                (list (thread-status me) (thread-blocked-on me)))
  (clean! "block! entry, take"))

;; delay# too: no sleep, no sleeper left.
(let ([r (hcatch (lambda ()
                   (mask2 (lambda ()
                            (queue-throwto! me #f 'late "late")
                            (prim:delay^ 10000000))))
                 (lambda (e) e))])
  (check-equal! "block! entry, delay: delivered" 'late r)
  (check-equal! "block! entry, delay: no sleeper" 0 (sleeper-count))
  (check-equal! "block! entry, delay: no wake time" #f (thread-wake-at me))
  (clean! "block! entry, delay"))

;; Mask 1: the take blocks, completes, and the entry comes at the end
;; of the mask.
(let* ([m (prim:newMVar^)]
       [seen '()]
       [a (spawn (lambda ()
                   (hcatch (lambda ()
                             (mask1 (lambda ()
                                      (queue-throwto! (current-thread) #f 'late "late")
                                      (set! seen (cons (prim:takeMVar^ m) seen))))
                             (set! seen (cons 'after-mask seen)))
                           (lambda (e) (set! seen (cons e seen))))))])
  (check! "mask 1: blocks" (wait-until (status-is? a status-blocked-on-mvar)))
  (check-equal! "mask 1: still pending" 1 (length (thread-pending a)))
  (prim:putMVar^ m 42)
  (check! "mask 1: join" (join!))
  (check-equal! "mask 1: the take, then the entry" '(42 late) (reverse seen)))

;; A blackhole at mask 0: off the waiters, delivered.
(let* ([gate (prim:newMVar^)]
       [th (mk (lambda () (prim:takeMVar^ gate) 'value))]
       [b (spawn (lambda () (whnf th)))])
  (check! "blackhole, mask 0: the owner blocks"
          (wait-until (status-is? b status-blocked-on-mvar)))
  (let ([r (hcatch (lambda ()
                     (queue-throwto! me #f 'late "late")
                     (whnf th)
                     'not-here)
                   (lambda (e) e))])
    (check-equal! "blackhole, mask 0: delivered" 'late r)
    (check-equal! "blackhole, mask 0: off the waiters" 0
                  (blackhole-waiters-length (thunk-code th))))
  (prim:putMVar^ gate 0)
  (check! "blackhole, mask 0: join" (join!))
  (check-equal! "blackhole, mask 0: the owner's value" 'value (whnf th))
  (clean! "blackhole, mask 0"))

;; A blackhole at mask 2: not interruptible, so main blocks. C opens
;; the gate once main blocks; the entry comes at mask_'s end.
(let* ([gate (prim:newMVar^)]
       [th (mk (lambda () (prim:takeMVar^ gate) 'value))]
       [b (spawn (lambda () (whnf th)))]
       [c-saw #f])
  (check! "blackhole, mask 2: the owner blocks"
          (wait-until (status-is? b status-blocked-on-mvar)))
  (spawn (lambda ()
           (set! c-saw (wait-until (status-is? me status-blocked-on-black-hole)))
           (prim:putMVar^ gate 0)))
  (let* ([v #f]
         [r (hcatch (lambda ()
                      (mask2 (lambda ()
                               (queue-throwto! me #f 'late "late")
                               (set! v (whnf th))))
                      'not-here)
                    (lambda (e) e))])
    (check! "blackhole, mask 2: main blocked" c-saw)
    (check-equal! "blackhole, mask 2: the value, then the entry" '(value late)
                  (list v r)))
  (check! "blackhole, mask 2: join" (join!))
  (clean! "blackhole, mask 2"))

;;; The source is woken

;; S kills main, which is masked: S blocks on its entry (status 12).
;; killThread#'s value goes in got.
(define (source-body got)
  (set-box! got (prim:killThread^ me 'from-s)))

(let* ([got (box #f)]
       [s #f]
       [r (hcatch (lambda ()
                    (mask2 (lambda ()
                             (set! s (spawn (lambda () (source-body got))))
                             (check! "source: blocks on the entry"
                                     (wait-until
                                      (status-is? s status-blocked-on-msg-throw-to)))
                             'masked))
                    'not-here)
                  (lambda (e) e))])
  (check-equal! "source: delivered" 'from-s r)
  (check-equal! "source: woken" status-running (thread-status s))
  (check! "source: join" (join!))
  (check-equal! "source: killThread# gave 0" 0 (unbox got))
  (clean! "source"))

;;; 8: a self-throw with another entry pending

(let* ([h1 #f]
       [h2 #f]
       [after? #f]
       [r (hcatch (lambda ()
                    (hcatch (lambda ()
                              (mask2 (lambda ()
                                       (queue-throwto! me #f 'e2 "e2")
                                       (kill-self! 'e1))))
                            (lambda (e)
                              (set! h1 (list e (get-mask) (length (thread-pending me))))
                              'h1-done))
                    (set! after? #t)
                    'body)
                  (lambda (e)
                    (set! h2 (list e (get-mask)))
                    'h2-done))])
  (check-equal! "two entries: the self-throw first, masked, one left" '(e1 2 1) h1)
  (check-equal! "two entries: the queued one at the handler's end" '(e2 2) h2)
  (check-equal! "two entries: the outer handler's value" 'h2-done r)
  (check! "two entries: nothing after the inner catch# ran" (not after?))
  (clean! "two entries"))

;;; 9: the landing reads the thread again (spike S10, case 5b)

;; A records its catch# frame and a continuation inside it, and ends.
;; B pushes a copy of the frame on its own handlers (outer: B's list)
;; and jumps in: the raise lands in B. The landing pops to the frame's
;; outer field (D300), so B's list is back.
(let* ([a-thread #f]
       [ka #f]
       [frame #f]
       [kb #f]
       [a-r #f]
       [h #f]
       [b-before #f]
       [b-after #f]
       [b-r #f]
       [a (spawn (lambda ()
                   (set! a-thread (current-thread))
                   (let ([r (hcatch (lambda ()
                                      (let ([x (call/cc (lambda (k) (set! ka k) 'first))])
                                        (cond
                                          [(eq? x 'first)
                                           (set! frame (car (thread-handlers a-thread)))
                                           'a-done]
                                          [else (prim:raise^ 'p3)])))
                                    (lambda (e)
                                      (set! h (list e (current-thread) (get-mask)))
                                      'h3-done))])
                     (if (eq? (current-thread) a-thread)
                         (set! a-r r)
                         (kb r)))))])
  (check! "landing: A ends" (join!))
  (thread-mask-set! a 1)
  (let ([b (spawn (lambda ()
                    (set! b-r
                          (hcatch
                           (lambda ()
                             (let ([mine (thread-handlers (current-thread))])
                               (set! b-before mine)
                               (thread-handlers-set!
                                (current-thread)
                                (cons (make-handler-frame (handler-frame-handler frame)
                                                          (handler-frame-head frame)
                                                          (handler-frame-mask frame)
                                                          (handler-frame-escape frame)
                                                          (handler-frame-depth frame) mine)
                                      mine))
                               (let ([v (call/cc (lambda (k) (set! kb k) (ka 'second)))])
                                 (set! b-after (thread-handlers (current-thread)))
                                 v)))
                           (lambda (e) 'b-caught)))))])
    (check! "landing: B ends" (join!))
    (check-equal! "landing: A returned normally" 'a-done a-r)
    (check-equal! "landing: the handler ran in B, masked" (list 'p3 b 2) h)
    (check-equal! "landing: A's mask untouched" 1 (thread-mask a))
    (check! "landing: outer is the frame's (B's list)" (eq? b-before b-after))
    (check! "landing: B had its own frame" (pair? b-before))
    (check-equal! "landing: B's value" 'h3-done b-r)
    (check-equal! "landing: B unmasked after" 0 (thread-mask b))))

;;; 10: the timer

;; A loops under catch#. Main, in one window, reads A's counter and
;; queues an entry: A, preempted, delivers at suspend!'s return,
;; before its next iteration.
(quantum! 1000000)
(let* ([counter 0]
       [seen #f]
       [limit 300000000]
       [a (spawn (lambda ()
                   (hcatch (lambda ()
                             (let loop ([i 0])
                               (when (fx< i limit)
                                 (set! counter (fx+ counter 1))
                                 (loop (fx+ i 1))))
                             'not-here)
                           (lambda (e) (set! seen (list e counter))))))]
       [switches (lambda () (call-with-values timer-counts (lambda (e s) s)))]
       [before (switches)])
  (check! "preempted: A runs" (wait-until (lambda () (> counter 0))))
  (disable-interrupts)
  (let ([c counter])
    (queue-throwto! a #f 'stop "stop")
    (enable-interrupts)
    (check! "preempted: join" (join!))
    (check-equal! "preempted: delivered before the next iteration" (list 'stop c) seen)
    (check! "preempted: the timer switched" (> (switches) before))))

;; Spike S10 case 10b: A delivers at the timer's marked spot, then
;; spins in its handler. The spot armed the timer, so B runs and stops
;; the spin.
(let* ([spin-flag #f]
       [in-handler #f]
       [saw #f]
       [spins #f]
       [n 100000000]
       [a (spawn (lambda ()
                   (hcatch (lambda ()
                             (queue-throwto! (current-thread) #f 'tick "tick")
                             (set-timer 1)
                             (let loop ([i 0]) (if (fx= i 1000) i (loop (fx+ i 1)))))
                           (lambda (e)
                             (set! saw e)
                             (set! in-handler #t)
                             (set! spins (let loop ([i 0])
                                           (cond
                                             [spin-flag i]
                                             [(fx= i n) i]
                                             [else (loop (fx+ i 1))])))))))]
       [b (spawn (lambda ()
                   (wait-until (lambda () in-handler))
                   (set! spin-flag #t)))])
  (check! "marked spot: join" (join!))
  (check-equal! "marked spot: delivered" 'tick saw)
  (check! "marked spot: still preempted after" (and spins (< spins n))))

;; A slice ends with an entry pending and C runnable: A switches out
;; first, and gets the entry when it runs again (one switch decision
;; per slice, D282 (10)). C waits (yields) until A queued it.
(let* ([queued? #f]
       [c-ran? #f]
       [saw #f]
       [c (spawn (lambda ()
                   (wait-until (lambda () queued?))
                   (set! c-ran? #t)))]
       [a (spawn (lambda ()
                   (hcatch (lambda ()
                             (queue-throwto! (current-thread) #f 'tick "tick")
                             (set! queued? #t)
                             (set-timer 1)
                             (let loop ([i 0]) (if (fx= i 1000) i (loop (fx+ i 1))))
                             'not-raised)
                           (lambda (e) (set! saw (list e c-ran?))))))])
  (check! "slice end, switch due: join" (join!))
  (check-equal! "slice end, switch due: C ran before the delivery" '(tick #t) saw))
(quantum! long-quantum)

;;; 11: the retry (spike S10, case 8)

;; A forces t under catch#: t's code blocks in op on m. A is killed
;; there (entry? #f), or at block!'s entry under mask_ (entry? #t). B
;; then forces t: it resumes it, the op runs again in B, and B gets
;; t's value. The read variant is conc067's shape.
(define (retry-case label op entry?)
  (let* ([m (prim:newMVar^)]
         [runs 0]
         [body-thread #f]
         [t (mk (lambda ()
                  (set! runs (+ runs 1))
                  (let ([v (case op
                             [(take) (prim:takeMVar^ m)]
                             [(read) (prim:readMVar^ m)]
                             [else (prim:putMVar^ m 7) 'put-done])])
                    (set! body-thread (current-thread))
                    v)))]
         [status (if (eq? op 'read) status-blocked-on-mvar-read status-blocked-on-mvar)]
         [a-saw #f])
    (when (eq? op 'put) (prim:putMVar^ m 1))
    (let ([a (spawn (lambda ()
                      (hcatch (lambda ()
                                (if entry?
                                    (mask2 (lambda ()
                                             (queue-throwto! (current-thread) #f 'kill "")
                                             (whnf t)))
                                    (whnf t)))
                              (lambda (e) (set! a-saw e)))))])
      (unless entry?
        (check! (string-append label ": A blocks") (wait-until (status-is? a status)))
        (check-equal! (string-append label ": killThread# gives 0") 0
                      (prim:killThread^ a 'kill)))
      (check! (string-append label ": A ends") (join!))
      (check-equal! (string-append label ": A's handler") 'kill a-saw)
      (check-equal! (string-append label ": frozen") 'frozen (thunk-state t))
      (check-equal! (string-append label ": off the queue") 0 (mvar-queue-length m)))
    (let* ([got #f]
           [on? #f]
           [b (spawn (lambda ()
                       (set! got (whnf t))
                       (set! on? (interrupts-on?))))])
      (check! (string-append label ": the op blocks again, in B")
              (wait-until (status-is? b status)))
      (check-equal! (string-append label ": B queued") 1 (mvar-queue-length m))
      (if (eq? op 'put)
          (let* ([x1 (prim:takeMVar^ m)]
                 [joined (join!)]
                 [x2 (prim:takeMVar^ m)])
            (check! (string-append label ": join") joined)
            (check-equal! (string-append label ": the put done again") '(1 7 put-done)
                          (list x1 x2 got)))
          (begin
            (prim:putMVar^ m 42)
            (check! (string-append label ": join") (join!))
            (check-equal! (string-append label ": B got the value") 42 got)
            (when (eq? op 'read) (prim:takeMVar^ m))))
      (check-equal! (string-append label ": the code ran once, went on in B") '(1 #t #t)
                    (list runs (eq? body-thread b) on?))
      (check-equal! (string-append label ": evaluated") 'evaluated (thunk-state t))
      (check-equal! (string-append label ": MVar empty") '(0 0)
                    (call-with-values (lambda () (prim:tryTakeMVar^ m)) list)))))

(retry-case "retry take" 'take #f)
(retry-case "retry read" 'read #f)
(retry-case "retry put" 'put #f)
(retry-case "retry at block!'s entry" 'take #t)
(clean! "retry")

;;; 12: woken by its op, then killed: the value is kept (case 14)

(let* ([m (prim:newMVar^)]
       [pre 0]
       [post 0]
       [t (mk (lambda ()
                (set! pre (+ pre 1))
                (let ([v (prim:takeMVar^ m)])
                  (set! post (+ post 1))
                  v)))]
       [a-saw #f]
       [a (spawn (lambda () (hcatch (lambda () (whnf t)) (lambda (e) (set! a-saw e)))))])
  (check! "keep: A blocks" (wait-until (status-is? a status-blocked-on-mvar)))
  (prim:putMVar^ m 42)
  (let* ([st (thread-status a)]
         [r (prim:killThread^ a 'kill)])
    (check-equal! "keep: killThread# gives 0 at once" 0 r)
    (check! "keep: A ends" (join!))
    (check-equal! "keep: A was runnable, then killed" (list status-running 'kill 0)
                  (list st a-saw post))
    (check-equal! "keep: frozen" 'frozen (thunk-state t)))
  (let* ([got #f]
         [b (spawn (lambda () (set! got (whnf t))))])
    (check! "keep: B ends" (join!))
    (check-equal! "keep: B got the value, no retry" '(42 1 1 0)
                  (list got pre post (mvar-queue-length m)))
    (check-equal! "keep: MVar empty" '(0 0)
                  (call-with-values (lambda () (prim:tryTakeMVar^ m)) list))))

;;; 13: atomically#

;; A self-throw inside a transaction aborts it, and the catch# outside
;; gets it (GHC's stg_killMyself, D290).
(let* ([tv (prim:newTVar^ 0)]
       [after? #f]
       [r (hcatch (lambda ()
                    (prim:atomically^
                     (lambda (s)
                       (prim:writeTVar^ tv 1)
                       (kill-self! 'p)
                       (set! after? #t)))
                    'body)
                  (lambda (e) (list 'caught e)))])
  (check-equal! "self-throw inside atomically#: aborted, caught outside"
                '((caught p) #f 0) (list r after? (prim:readTVarIO^ tv))))
(clean! "self-throw inside atomically#")

;; Queued inside a transaction: the end of mask_ (restore-mask! to 0)
;; delivers it there, and the transaction aborts (D290).
(let* ([inside #f]
       [after-tx? #f]
       [after-restore? #f]
       [r (hcatch (lambda ()
                    (prim:atomically^
                     (lambda (s)
                       (queue-throwto! me #f 'late "late")
                       (mask2 (lambda () 'x))
                       (unmask (lambda () 'y))
                       (set! inside (length (thread-pending me)))
                       'tx))
                    (set! after-tx? #t)
                    (mask2 (lambda () 'z))
                    (set! after-restore? #t)
                    'body)
                  (lambda (e) e))])
  (check-equal! "inside atomically#: delivered at mask_'s end, aborted" '(late #f #f #f)
                (list r inside after-tx? after-restore?))
  (clean! "inside atomically#"))

;; An exception out of atomically# with an entry pending: the timer
;; fires after k checks, for each k up to 100. A fire inside the
;; transaction (k = 1) delivers there: the transaction aborts and the
;; inner catch# gets the async one, the sync raise never happens
;; (D290). Any later fire: the landing's re-raise must win, and the
;; entry comes only at the handler's end. The fork before each run
;; sets context-switch?, so the early expiry gives no tick rate
;; sample (Note [The timer]); its child is joined after.
(let loop ([k 1] [bad '()] [aborted 0])
  (if (> k 100)
      (begin
        (check-equal! "atomically# landing: the re-raise wins, or the abort" '() bad)
        (check! "atomically# landing: some fire aborted" (> aborted 0)))
      (let* ([inner #f]
             [outer (hcatch (lambda ()
                              (hcatch (lambda ()
                                        (spawn void)
                                        (queue-throwto! me #f 'async "async")
                                        (prim:atomically^
                                         (lambda (s) (set-timer k) (prim:raise^ 'sync))))
                                      (lambda (e) (set! inner e) 'inner-done))
                              'body)
                            (lambda (e) (list 'outer e)))]
             [abort? (equal? (list inner outer) '(async body))]
             [ok? (and (or abort? (equal? (list inner outer) '(sync (outer async))))
                       (null? (thread-pending me)))])
        (unless ok? (thread-pending-set! me '()))
        (join!)
        (loop (+ k 1) (if ok? bad (cons (list k inner outer) bad))
              (if abort? (+ aborted 1) aborted)))))
(quantum! long-quantum)
(clean! "atomically# landing")

;;; raise-async-self! (S02.T05, T06's)

;; Mask 0: raised at once.
(let ([r (hcatch (lambda ()
                   (disable-interrupts)
                   (raise-async-self! 'so "stack overflow")
                   (enable-interrupts)
                   'not-here)
                 (lambda (e) (list e (get-mask))))])
  (check-equal! "raise-async-self!: mask 0, raised" '(so 2) r)
  (clean! "raise-async-self! at mask 0"))

;; Masked: queued with source #f, at the front (LIFO). It comes at
;; mask_'s end, the older one at the end of its handler.
(let* ([shape #f]
       [h1 #f]
       [r (hcatch (lambda ()
                    (hcatch (lambda ()
                              (mask2 (lambda ()
                                       (queue-throwto! me #f 'first "first")
                                       (disable-interrupts)
                                       (raise-async-self! 'so "stack overflow")
                                       (enable-interrupts)
                                       (set! shape (map (lambda (e)
                                                          (list (throwto-msg-payload e)
                                                                (throwto-msg-source e)))
                                                        (thread-pending me)))))
                              'not-here)
                            (lambda (e) (set! h1 (list e (length (thread-pending me))))))
                    'not-here)
                  (lambda (e) e))])
  (check-equal! "raise-async-self!: masked, queued at the front"
                '((so #f) (first #f)) shape)
  (check-equal! "raise-async-self!: the newest at mask_'s end" '(so 1) h1)
  (check-equal! "raise-async-self!: the older at the handler's end" 'first r)
  (clean! "raise-async-self! masked"))

;;; 15: the tool reset

(thread-mask-set! me 2)
(queue-throwto! me #f 'x "x")
(check-equal! "reset: pending before" 1 (length (thread-pending me)))
(reset!)
(clean! "reset")

;;; 16: a safe C call (Note [Safe calls] in sched.sls)
;;;
;;; Child T runs, under a catch#, a safe qsort whose comparator takes
;;; T off the CPU at its first call, inside C: a minimal copy of
;;; a callback's switch (Note [Incall levels]). Main throws to T and
;;; blocks with 12. Helper H checks the statuses, queues itself and
;;; switches T back in. When qsort returns, T's leave hook delivers
;;; (or, masked, does not).
;;; Every wait is bounded: if nothing delivers, T's exit wakes main.

(define c-qsort (foreign-call "qsort" '(unlifted word word addr) 'void 'safe))

;; Does the comparator park at its next call? The thread it parked.
(define park? #f)
(define parked #f)

;; The comparator. When park? is on, its first call parks the current
;; thread (count 1: the safe call's window) until a switch-in!.
(define (park-compare a b)
  (when park?
    (set! park? #f)
    (let ([t (current-thread)])
      (set! parked t)
      (call/1cc
       (lambda (k)
         (thread-cont-set! t k)
         (switch-out! t)
         (run-next!)))))
  (- (foreign-ref 'integer-32 a 0) (foreign-ref 'integer-32 b 0)))

(define park-compare-ptr
  (let ([c (foreign-callable park-compare (uptr uptr) int)])
    (lock-object c)
    (foreign-callable-entry-point c)))

;; Sorts 2, 1 with c-qsort and park-compare. Gives the result.
(define (sort-two!)
  (let ([bv (make-pinned-bytevector 8 0)])
    (bytevector-s32-native-set! bv 0 2)
    (bytevector-s32-native-set! bv 4 1)
    (c-qsort bv 2 4 park-compare-ptr)
    (list (bytevector-s32-native-ref bv 0) (bytevector-s32-native-ref bv 4))))

;; H: waits for a parked thread and for main to block in throwTo,
;; records what it sees in saw, then queues itself and switches the
;; parked thread in. It is switched in again later, at count 1.
(define (helper saw)
  (lambda ()
    (when (wait-until (lambda () parked))
      (wait-until (status-is? me status-blocked-on-msg-throw-to))
      (let ([t parked])
        (set-box! saw (list (car (vals (lambda () (prim:threadStatus^ t))))
                            (thread-blocked-on t)
                            (thread-status me)))
        (disable-interrupts)
        (let ([h (current-thread)])
          (call/1cc
           (lambda (k)
             (thread-cont-set! h k)
             (switch-out! h)
             (enqueue! h)
             (switch-in! t))))
        (enable-interrupts)))))

;; One case: T runs (body log) under a catch#; its handler logs
;; (caught e). Gives what T logged, in order, what H saw, and
;; killThread#'s value in main.
(define (safe-call-case body)
  (let* ([log (new-log)]
         [saw (box #f)])
    (set! park? #t)
    (set! parked #f)
    (let* ([t (spawn (lambda ()
                       (hcatch (lambda () (body log))
                               (lambda (e) (log! log (list 'caught e))))))]
           [h (spawn (helper saw))])
      (wait-until (lambda () parked))
      (let ([r (if parked (prim:killThread^ t 'boom) 'never-parked)])
        (join!)
        (list (logged log) (unbox saw) r)))))

;; What H should see: T at 10 on 'foreign, main at 12.
(define h-saw
  (list status-blocked-on-foreign-call 'foreign status-blocked-on-msg-throw-to))

(check-equal! "safe call: the leave hook delivers, main wakes with 0"
              (list (list (list 'caught 'boom)) h-saw 0)
              (safe-call-case (lambda (log) (log! log (sort-two!)))))
(clean! "safe call")

;; Masked: no delivery on return, main stays blocked (12) with the
;; entry pending. The mask's end delivers it. T's log: the sort, then
;; main's status and T's pending count, then the handler's line.
(define (masked-body mask)
  (lambda (log)
    (mask (lambda ()
            (log! log (sort-two!))
            (log! log (list (thread-status me)
                            (length (thread-pending (current-thread)))))))))

(define masked-result
  (list (list '(1 2) (list status-blocked-on-msg-throw-to 1) (list 'caught 'boom))
        h-saw
        0))

(check-equal! "safe call, mask 1: delivered at the mask's end"
              masked-result (safe-call-case (masked-body mask1)))
(clean! "safe call, mask 1")
(check-equal! "safe call, mask 2: delivered at the mask's end"
              masked-result (safe-call-case (masked-body mask2)))
(clean! "safe call, mask 2")

;; The resume after the leave hook's delivery: T forces a thunk whose
;; code makes the safe call. The delivery freezes it. Main forces it
;; again: deliver-pending! returns in main (a resumer), the leave hook
;; shuts the window, and the code goes on after the call. The sort
;; runs once.
(let* ([runs 0]
       [th (mk (lambda () (set! runs (+ runs 1)) (sort-two!)))]
       [r (safe-call-case (lambda (log) (log! log (whnf th))))]
       [frozen (list runs (thunk-state th))]
       [v (whnf th)])
  (check-equal! "safe call, resumed: T caught it, the thunk frozen after one run"
                (list (list (list 'caught 'boom)) h-saw 0 (list 1 'frozen))
                (append r (list frozen)))
  (check-equal! "safe call, resumed: main gets the sort, no second run"
                (list '(1 2) 1 'evaluated)
                (list v runs (thunk-state th))))
(clean! "safe call, resumed")

;;; The end

(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no Chez error in a forked thread" '() child-errors)
