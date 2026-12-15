;;; Spike S10: D109 under a switching handler (plan §B6, opus §5).
;;; Usage: scheme --script stress.ss MODE CHAINS SECS ROOT HERE
;;;   MODE    stress-reread (the clean copy), stress (the plan's entry),
;;;           or a broken copy: stress-claim, stress-write,
;;;           stress-freeze, stress-wakeafter (patches.ss)
;;;   CHAINS  how many t1 > t2 > t3 chains the workers make
;;;   SECS    the bound on the wait for the threads, in s
;;; stdout: H rows, then W rows: W MODE KEY VALUE.
;;;
;;; The runtime is the fixed copy with window-debug? on (in-window?
;;; around force-thunk's two windows), in-tier2? around the tier-2
;;; windows (the freeze, a resume, update-slow's window, the
;;; re-freeze), in-us-entry? from a body's return to update-slow's
;;; window, and quick-switch-ticks 1. With the quantum 0, sched's
;;; arm-timer! then sets (set-timer 1) while another thread is
;;; runnable: the handler runs at every check while two or more
;;; threads are runnable.
;;;
;;; The handler counts the fire, and the bad ones: in a hot window
;;; (bad-hot) or in a tier-2 one (bad-t2). On a bad fire it only re-arms
;;; (a switch there would break the half-done update); else it calls
;;; sched's real timer-expired!, which switches threads (enqueue! and
;;; suspend!) and delivers at its marked spot. Chez never fires with
;;; interrupts off, so a bad fire means a window let the count go to 0.
;;;
;;; Workload: 4 workers, a killer, a feeder. A worker takes a chain id,
;;; makes the chain, swaps it into a pool slot (the old chain is
;;; forced to the end under uninterruptible mask), then, unmasked under
;;; its own catch#, forces its t1 and one random pooled thunk. Bodies
;;; loop with calls (checks), and t3 takes an MVar the feeder fills
;;; for one chain in 3. The killer throws to random workers with
;;; nothing pending. So
;;; deliveries freeze chains at random points, other workers resume
;;; them, wait on running or resumed records, and get killed inside
;;; resumed regions. At the end a checker forces every pooled chain.
;;; Checks: every value right, every body part run once, no error, no
;;; record left running, fires >= forces. stress-wakeafter must not
;;; finish (lost wakeups).

(define args (command-line-arguments))
(define mode (string->symbol (car args)))
(define total (string->number (cadr args)))
(define secs (string->number (caddr args)))
(define root (cadddr args))
(define here (car (cddddr args)))

(load (string-append here "/patches.ss"))
(load (string-append here "/load.ss"))
(load-runtime! root mode)

(import (vhc runtime thunk) (vhc runtime thread) (vhc runtime sched)
        (vhc runtime mvar) (vhc runtime control) (vhc runtime exception)
        (only (vhc runtime prims) prims-variant))

(print-load-rows! mode prims-variant)

(define (w key value) (printf "W\t~a\t~a\t~a\n" mode key value))

;;; Counts. Each update is a single store with no call in between, so
;;; no switch can cut it.

(define fires 0)
(define bad-hot 0)
(define bad-t2 0)
(define us-fires 0)
(define us-resumed 0)
(define forces 0)
(define wrong 0)
(define bad-exn 0)
(define kills 0)
(define errors '())

;;; The handler

(define (stress-handler)
  (set! fires (+ fires 1))
  (let ([hot (window-open?)] [t2 (tier2-open?)])
    (when hot (set! bad-hot (+ bad-hot 1)))
    (when t2 (set! bad-t2 (+ bad-t2 1)))
    ;; A3's gap: a body returned, its update-slow window not open yet.
    (when (us-entry?)
      (set! us-fires (+ us-fires 1))
      (let ([h (update-list-head)])
        (when (and h (resumed? (thunk-code h)))
          (set! us-resumed (+ us-resumed 1))))
      (s10-gap! (current-thread)))
    (if (or hot t2)
        (set-timer 1)
        (timer-expired!))))

;;; The broken copies' poll: a non-leaf procedure, so it has a check
;;; (s10-poll! itself is inlined into force-thunk).

(define polls 0)
(define (count-poll!) (set! polls (+ polls 1)))
(set-poll-target! (lambda () (count-poll!) 0))

;;; Records: every frozen record made, weakly, and the count per kind

(define records (make-weak-eq-hashtable))
(define kinds (make-eq-hashtable))

(set-record-hook!
 (lambda (r)
   (hashtable-set! records r #t)
   (hashtable-update! kinds (frozen-kind r) (lambda (n) (+ n 1)) 0)))

;;; Errors in forked threads: recorded, then the thread dies

(define old-handler (base-exception-handler))

(define (text-of c)
  (format "~s"
          (cond
            [(haskell-exception? c) (list 'haskell (haskell-exception-payload c))]
            [(message-condition? c) (condition-message c)]
            [else 'other])))

(base-exception-handler
 (lambda (c)
   (let ([t (current-thread)])
     (if (and t (not (main-thread? t)))
         (begin
           (disable-interrupts)
           (set! errors (cons (text-of c) errors))
           (enable-interrupts)
           (handle-uncaught! c (lambda (c) (thread-exit! status-died))))
         (old-handler c)))))

;;; Helpers (as cases.ss)

(define (spawn f) (prim:fork^ (lambda (s) (f) 0)))
(define (hcatch io h) (prim:catch^ (lambda (s) (io)) (lambda (e s) (h e))))
(define (mask1 io) (prim:maskUninterruptible^ (lambda (s) (io))))
(define (mask2 io) (prim:maskAsyncExceptions^ (lambda (s) (io))))
(define (unmask io) (prim:unmaskAsyncExceptions^ (lambda (s) (io))))

(define (ev x)
  (set! forces (+ forces 1))
  (force-thunk x))

;; An out-of-line add: each call is a check.
(define (add a b) (+ a b))

(define (done? t)
  (let ([s (thread-status t)]) (or (= s status-finished) (= s status-died))))

;; Yields until (pred) or secs pass. #f if it never held.
(define (wait-until pred)
  (let ([end (+ (real-time) (* secs 1000))])
    (let loop ()
      (cond
        [(pred) #t]
        [(> (real-time) end) #f]
        [else (prim:yield^) (loop)]))))

(define (interrupts-on?)
  (let ([n (disable-interrupts)])
    (enable-interrupts)
    (= n 1)))

;;; Chains: #(id t1 t2 t3). Part k of chain id (t1 1, t2 2, t3 3)
;;; counts its pre and post at 3 id + k - 1.

(define pre (make-fxvector (* 3 total) 0))
(define post (make-fxvector (* 3 total) 0))
(define done (make-fxvector total 0))

(define (bump! v i) (fxvector-set! v i (fx+ 1 (fxvector-ref v i))))

(define feed (prim:newMVar^))

(define (loops id) (+ 4 (mod id 7)))
(define (takes? id) (= 0 (mod id 3)))

;; The values each part must give.
(define (want3 id)
  (let ([n (loops id)]) (+ (quotient (* n (- n 1)) 2) (if (takes? id) 1 0))))
(define (want2 id) (+ (* 2 (want3 id)) id))
(define (want1 id) (+ (want2 id) 1))

(define (want id k) (case k [(1) (want1 id)] [(2) (want2 id)] [else (want3 id)]))

(define (make-chain id)
  (let* ([i (* 3 id)]
         [t3 (make-thunk1
              (lambda (t fv1)
                (bump! pre (+ i 2))
                (let loop ([j 0] [s 0])
                  (if (= j (loops id))
                      (let ([s (if (takes? id) (add s (prim:takeMVar^ feed)) s)])
                        (bump! post (+ i 2))
                        s)
                      (loop (+ j 1) (add s j)))))
              0)]
         [t2 (make-thunk1
              (lambda (t fv1)
                (bump! pre (+ i 1))
                (let ([v (ev t3)])
                  (let ([r (add (add v v) id)])
                    (bump! post (+ i 1))
                    r)))
              0)]
         [t1 (make-thunk1
              (lambda (t fv1)
                (bump! pre i)
                (let ([v (ev t2)])
                  (let ([r (add v 1)])
                    (bump! post i)
                    r)))
              0)])
    (vector id t1 t2 t3)))

(define (chain-thunk c k) (vector-ref c k))

;; Forces part k of c and checks the value.
(define (check-part! c k)
  (unless (eqv? (ev (chain-thunk c k)) (want (vector-ref c 0) k))
    (set! wrong (+ wrong 1))))

;; Forces all of c, masked: done when it returns.
(define (finish! c)
  (mask1 (lambda ()
           (check-part! c 1)
           (check-part! c 2)
           (check-part! c 3)
           (fxvector-set! done (vector-ref c 0) 1))))

;;; The pool

(define pool-size 16)
(define pool (make-vector pool-size #f))

;; Puts c in slot j; gives the chain that was there.
(define (pool-swap! j c)
  (disable-interrupts)
  (let ([o (vector-ref pool j)])
    (vector-set! pool j c)
    (enable-interrupts)
    o))

(define next-id 0)

(define (take-id!)
  (disable-interrupts)
  (let ([id next-id])
    (set! next-id (+ id 1))
    (enable-interrupts)
    id))

;;; The threads

(define (on-kill e)
  (if (eq? e 'kill)
      (set! kills (+ kills 1))
      (set! bad-exn (+ bad-exn 1))))

(define (worker)
  (mask2
   (lambda ()
     (let loop ()
       (let ([id (take-id!)])
         (when (< id total)
           (let* ([c (make-chain id)]
                  [o (pool-swap! (random pool-size) c)])
             (when o (finish! o))
             (hcatch (lambda ()
                       (unmask (lambda ()
                                 (check-part! c 1)
                                 (let ([x (vector-ref pool (random pool-size))])
                                   (when x (check-part! x (+ 1 (random 3))))))))
                     on-kill))
           (loop)))))))

(define stop? #f)

;; Throws only to a worker with nothing pending, so the kills spread
;; over deep freezes and long resumed regions instead of piling up.
(define (killer ws)
  (let ([n (length ws)])
    (let loop ()
      (unless (for-all done? ws)
        (let ([x (list-ref ws (random n))])
          (when (null? (thread-pending x))
            (s10-throw! x 'kill)))
        (let spin ([i 0]) (when (< i 40) (add i 1) (spin (+ i 1))))
        (loop)))))

(define (feeder)
  (let loop ()
    (unless stop?
      (prim:putMVar^ feed 1)
      (loop))))

;;; The run

(random-seed 10)
(set-scheduler-quantum! 10000000000)
;; One fork first: the portable variant takes the base continuation of
;; every thread here (as cases.ss).
(wait-until (let ([t (spawn void)]) (lambda () (done? t))))

(define start-ms (real-time))
(set-scheduler-quantum! 0)
(timer-interrupt-handler stress-handler)

(define fd (spawn feeder))
(define ws (list (spawn worker) (spawn worker) (spawn worker) (spawn worker)))
(define kl (spawn (lambda () (killer ws))))
(define workers-done (wait-until (lambda () (and (for-all done? ws) (done? kl)))))
(define ck (spawn (lambda ()
                    (vector-for-each (lambda (c) (when c (finish! c))) pool))))
(define checker-done (wait-until (lambda () (done? ck))))
(set! stop? #t)
;; The feeder may wait in a put: take until it ends.
(define feeder-done
  (wait-until (lambda () (prim:tryTakeMVar^ feed) (done? fd))))

(timer-interrupt-handler timer-expired!)
(set-scheduler-quantum! 10000000000)
(define elapsed (- (real-time) start-ms))

;;; The checks

(define counters-bad
  (let loop ([i 0] [bad 0])
    (if (= i (* 3 total))
        bad
        (loop (+ i 1)
              (if (and (= (fxvector-ref pre i) 1) (= (fxvector-ref post i) 1)) bad (+ bad 1))))))

(define not-done
  (let loop ([i 0] [n 0])
    (if (= i total) n (loop (+ i 1) (if (= (fxvector-ref done i) 1) n (+ n 1))))))

;; Records still running: none may be, every thread is done.
(define running-left
  (let-values ([(ks vs) (hashtable-entries records)])
    (let loop ([i 0] [n 0])
      (if (= i (vector-length ks))
          n
          (loop (+ i 1)
                (let ([r (frozen-running (vector-ref ks i))])
                  (if (or (not r) (eq? r 'retired)) n (+ n 1))))))))

(define dc (s10-delivery-counts))

(w "chains" total)
(w "elapsed-ms" elapsed)
(w "finished" (and workers-done checker-done feeder-done #t))
(w "fires" fires)
(w "forces" forces)
(w "fires-ge-forces" (>= fires forces))
(w "bad-hot" bad-hot)
(w "bad-t2" bad-t2)
(w "polls" polls)
(w "us-fires" us-fires)
(w "us-resumed" us-resumed)
(w "gap-deliveries" (cadr dc))
(w "gap-resumed" (caddr dc))
(w "updates-with-waiters" (car (s10-wake-counts)))
(w "waiters-woken" (cadr (s10-wake-counts)))
(w "deliveries" (car dc))
(w "run-rule-deliveries" (cadddr dc))
(w "kills-caught" kills)
(w "resumes" (s10-resume-count))
(for-each (lambda (k)
            (w (format "deliveries-~a" k) (hashtable-ref (list-ref dc 4) k 0)))
          '(suspend block timer unmask start))
(for-each (lambda (k) (w (format "records-~a" k) (hashtable-ref kinds k 0)))
          '(suspend block timer unmask start refreeze))
(w "wrong" wrong)
(w "bad-exn" bad-exn)
(w "errors" (length errors))
(unless (null? errors) (w "error-texts" (list-head errors (min 3 (length errors)))))
(w "not-done" not-done)
(w "counters-bad" counters-bad)
(w "running-left" running-left)
(w "interrupts-on" (interrupts-on?))
