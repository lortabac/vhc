;;; Tests for preemption in (vhc runtime sched): the timer handler,
;;; the slices, the tick rate, -C0, fork#'s quick switch (Note [The
;;; timer]). An rt- test: make test runs it against both variants.
;;;
;;; This file's thread is the main thread. Children record what they
;;; see and main checks it (see rt-sched.ss's header). It sets
;;; base-exception-handler like rt-sched.ss, and restores it and the
;;; quantum at the end.
;;;
;;; Every spin has a bound: a broken timer makes a check fail, not the
;;; run hang. The checks count ticks or switches, not time, where they
;;; can. A tick is one loop turn here: Chez puts an interrupt check at
;;; the head of a loop.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime sched)
        (vhc runtime control)
        (vhc runtime thunk)
        (vhc runtime thread)
        (only (vhc runtime stm) prim:atomically^ prim:retry^ prim:catchRetry^
              prim:newTVar^ prim:readTVar^ prim:writeTVar^ prim:readTVarIO^))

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

;; fork#'s quick switch, in ticks (quick-switch-ticks in sched).
(define quick-ticks 1000)

;; The ticks left on the timer, 0 if it is off.
(define (timer-left)
  (disable-interrupts)
  (let ([n (set-timer 0)])
    (set-timer n)
    (enable-interrupts)
    n))

;; The counts as a list: expiries, switches.
(define (counts) (call-with-values timer-counts list))

;; Sets the quantum and starts a slice with it (yield# switches main
;; in again).
(define (quantum! ns)
  (set-scheduler-quantum! ns)
  (prim:yield^))

;; Forks f with the timer off after, so only a direct call of the
;; handler can switch.
(define (fork-quiet! f)
  (disable-interrupts)
  (let ([t (prim:fork^ (act f))])
    (set-timer 0)
    (enable-interrupts)
    t))

;; Spins until (done?) or n turns. Gives the turns taken, or #f.
(define (spin-until done? n)
  (let loop ([i 0])
    (cond
      [(done?) i]
      [(fx= i n) #f]
      [else (loop (fx+ i 1))])))

;; Spins n turns.
(define (spin! n)
  (let loop ([i 0])
    (when (fx< i n) (loop (fx+ i 1)))))

;;; One thread: no capture

(quantum! long-quantum)

(let* ([before (counts)]
       [after (begin (timer-expired!) (counts))])
  (check-equal! "one thread: an expiry, no switch"
                (list (+ (car before) 1) (cadr before)) after)
  (check! "one thread: main still runs" (eq? (current-thread) me))
  (check! "one thread: interrupts on" (interrupts-on?))
  (check! "one thread: the timer is armed again" (> (timer-left) 0)))

;; The real timer, 100 ms alone at a 1 ms quantum.
(quantum! 1000000)
(let* ([before (counts)]
       [start (current-time 'time-monotonic)]
       [end (add-duration start (make-time 'time-duration 100000000 0))])
  (let loop ([i 0])
    (when (and (fx< i 100000) (time<? (current-time 'time-monotonic) end))
      (spin! 1000)
      (loop (fx+ i 1))))
  (let ([after (counts)])
    (check! "alone: at least 20 expiries in 100 ms" (>= (- (car after) (car before)) 20))
    (check-equal! "alone: no switch" (cadr before) (cadr after))))
(quantum! long-quantum)

;;; A direct switch

(let* ([ran-in #f]
       [before (counts)]
       [t (fork-quiet! (lambda () (set! ran-in (current-thread))))])
  (timer-expired!)
  (let ([after (counts)])
    (check! "switch: the child ran before the handler returned" (eq? ran-in t))
    (check! "switch: main runs again" (eq? (current-thread) me))
    (check-equal! "switch: one expiry, one switch"
                  (list (+ (car before) 1) (+ (cadr before) 1)) after)
    (check! "switch: interrupts on" (interrupts-on?))
    (check! "switch: join" (join!))))
(check-clean! "switch")

;;; A loop that never allocates is preempted

(quantum! 1000000)
(let* ([started? #f]
       [stop? #f]
       [stuck? #f])
  (prim:fork^ (act (lambda ()
                     (set! started? #t)
                     (let loop ([i 0])
                       (cond
                         [stop? (void)]
                         [(fx= i 2000000000) (set! stuck? #t)]
                         [else (loop (fx+ i 1))])))))
  ;; The quick switch starts the child. From then on main runs again
  ;; only when the timer preempts it.
  (check! "spinner: the child started"
          (number? (spin-until (lambda () started?) 100000000)))
  (set! stop? #t)
  (check! "spinner: main got the CPU back" (not stuck?))
  (check! "spinner: join" (join!))
  (check! "spinner: never ran to its bound" (not stuck?)))
(quantum! long-quantum)

;;; Two threads interleave

(quantum! 1000000)
(let ([pushes '()])
  (define (worker id)
    (act (lambda ()
           (let loop ([i 0])
             (when (< i 100)
               (set! pushes (cons id pushes))
               (spin! 400000)
               (loop (+ i 1)))))))
  (prim:fork^ (worker 'a))
  (prim:fork^ (worker 'b))
  (check! "interleave: join" (join!))
  (let ([runs (let loop ([xs pushes] [prev #f] [acc '()])
                (cond
                  [(null? xs) acc]
                  [(eq? (car xs) prev) (loop (cdr xs) prev acc)]
                  [else (loop (cdr xs) (car xs) (cons (car xs) acc))]))])
    (check-equal! "interleave: every push" 200 (length pushes))
    (check! "interleave: a ran at least 10 times"
            (>= (length (filter (lambda (x) (eq? x 'a)) runs)) 10))
    (check! "interleave: b ran at least 10 times"
            (>= (length (filter (lambda (x) (eq? x 'b)) runs)) 10))))
(quantum! long-quantum)

;;; fork#'s quick switch

(let* ([ran? #f]
       [at-once? (begin (prim:fork^ (act (lambda () (set! ran? #t)))) ran?)]
       [turns (spin-until (lambda () ran?) (* 2 quick-ticks))])
  (check! "quick switch: not at once" (not at-once?))
  (check! "quick switch: the child ran within 2000 ticks" (number? turns))
  (check! "quick switch: join" (join!)))

;; forkOn# keeps the slice: the child waits for main's yield.
(let ([ran? #f])
  (prim:forkOn^ 0 (act (lambda () (set! ran? #t))))
  (check-equal! "forkOn#: not run after 10000 ticks" #f
                (spin-until (lambda () ran?) (* 10 quick-ticks)))
  (check! "forkOn#: join" (join!))
  (check! "forkOn#: ran at the yield" ran?))

;; forkOn# starts a timer that was off.
(disable-interrupts)
(set-timer 0)
(enable-interrupts)
(prim:forkOn^ 0 (act void))
(check! "forkOn#: the timer runs" (> (timer-left) 0))
(check! "forkOn#: join the second" (join!))
(check-clean! "quick switch")

;;; -C0

(quantum! 0)
(let ([before (counts)]
      [done? #f])
  (prim:fork^ (act (lambda () (spin! 10000000) (set! done? #t))))
  (spin! 10000000)
  (check! "-C0: join" (join!))
  (check! "-C0: the child is done" done?)
  (let ([after (counts)])
    (check! "-C0: a switch about every 1000 ticks"
            (>= (- (cadr after) (cadr before)) 2000))))
(let ([before (counts)])
  (spin! 10000000)
  (let ([after (counts)])
    (check! "-C0 alone: default slices" (< (- (car after) (car before)) 1000))
    (check-equal! "-C0 alone: no switch" (cadr before) (cadr after))))

;;; Thunks under switching (-C0)

;; Each child forces 5 chains of 10^4 nested thunks: thunk i forces
;; thunk i-1 and adds 1. Its head is #f before and after.
(let ([results '()])
  (define (chain n)
    (let loop ([i 0] [t (make-thunk1 (lambda (self fv1) 0) 0)])
      (if (= i n)
          t
          (loop (+ i 1) (make-thunk1 (lambda (self fv1) (+ 1 (whnf fv1))) t)))))
  (define (forcer tag)
    (act (lambda ()
           (let loop ([r 0] [acc '()])
             (if (< r 5)
                 (loop (+ r 1) (cons (whnf (chain 10000)) acc))
                 (set! results (cons (list tag acc (update-list-head)) results)))))))
  (let ([before (counts)])
    (prim:fork^ (forcer 'a))
    (prim:fork^ (forcer 'b))
    (check! "thunks: join" (join!))
    (let ([after (counts)])
      (check! "thunks: switched while forcing" (> (cadr after) (cadr before)))))
  (check-equal! "thunks: right values, heads back to #f"
                '((a (10000 10000 10000 10000 10000) #f)
                  (b (10000 10000 10000 10000 10000) #f))
                (list-sort (lambda (x y) (string<? (symbol->string (car x))
                                                   (symbol->string (car y))))
                           results)))
(check-clean! "thunks")
(quantum! long-quantum)

;;; The entry race (-C0, D277)

;; 4 children force the same fresh thunks, in the same order. A switch
;; between force-thunk's read of code and its claim lets two threads
;; claim one thunk: the late one runs the body again, on the value
;; (now in s1) instead of the free variable, and stores a wrong value.
;; Thunk k counts its runs and gives its free variable k, plus 1. A
;; timing test: the old entry (claim on the first read) failed it
;; with about 400 double runs per 10^5 thunks. About 1 s.
(let* ([n 2000]
       [rounds 3000]
       [runs (make-fxvector n 0)]
       [batch (make-vector n #f)]
       ;; Per racer: forces, wrong values, errors. Each racer writes
       ;; only its own; main sums them after the join.
       [counts-of (vector (make-vector 3 0) (make-vector 3 0)
                          (make-vector 3 0) (make-vector 3 0))]
       [twice 0]
       [left-wrong 0])
  (define (new-batch!)
    (fxvector-fill! runs 0)
    (let loop ([k 0])
      (when (fx< k n)
        (vector-set! batch k
                     (make-thunk1 (lambda (self fv1)
                                    (fxvector-set! runs k (fx+ 1 (fxvector-ref runs k)))
                                    (+ fv1 1))
                                  k))
        (loop (fx+ k 1)))))
  (define (bump! c j) (vector-set! c j (+ 1 (vector-ref c j))))
  ;; Racer i. A Chez error (the old entry can run a body on another
  ;; thunk's link) is counted.
  (define (racer i)
    (let ([c (vector-ref counts-of i)])
      (act (lambda ()
             (let loop ([k 0])
               (when (fx< k n)
                 (bump! c 0)
                 (guard (e [#t (bump! c 2)])
                   (unless (eqv? (+ k 1) (whnf (vector-ref batch k)))
                     (bump! c 1)))
                 (loop (fx+ k 1))))))))
  ;; The sum of field j over the racers.
  (define (total j)
    (fold-left (lambda (acc c) (+ acc (vector-ref c j))) 0 (vector->list counts-of)))
  ;; Counts the bodies that ran twice and the thunks left wrong.
  (define (check-batch!)
    (let loop ([k 0])
      (when (fx< k n)
        (unless (fx= 1 (fxvector-ref runs k)) (set! twice (+ twice 1)))
        (let ([t (vector-ref batch k)])
          (unless (and (not (thunk-code t)) (eqv? (+ k 1) (thunk-s1 t)))
            (set! left-wrong (+ left-wrong 1))))
        (loop (fx+ k 1)))))
  (let ([before (counts)])
    (quantum! 0)
    (let ([joined
           (let loop ([r 0])
             (cond
               [(= r rounds) #t]
               [else
                (new-batch!)
                (for-each (lambda (i) (prim:fork^ (racer i))) '(0 1 2 3))
                (and (join!) (begin (check-batch!) (loop (+ r 1))))]))])
      (quantum! long-quantum)
      ;; A stuck racer, or a Chez error inside a body, leaves the
      ;; Haskell state dirty.
      (unless (and joined (= (total 2) 0)) (reset!))
      (check! "race: join" joined))
    ;; At least one switch per round on average, so the racers did
    ;; interleave.
    (let ([after (counts)])
      (check! "race: switched while forcing"
              (>= (- (cadr after) (cadr before)) rounds))))
  (check-equal! "race: every force, no error"
                (list (* 4 n rounds) 0) (list (total 0) (total 2)))
  (check-equal! "race: every force gave its value" 0 (total 1))
  (check-equal! "race: every body ran once" 0 twice)
  (check-equal! "race: every thunk holds its value" 0 left-wrong))
(check-clean! "race")

;;; A switch inside atomically# (D288)

;; The child runs during the transaction. It touches no TVar, so the
;; switch-in validation finds the transaction valid: no restart, one
;; run, and the commit.
(let* ([ran? #f]
       [before (counts)]
       [restarts (restart-count)]
       [t (fork-quiet! (lambda () (set! ran? #t)))]
       [tv (prim:newTVar^ 0)]
       [runs 0]
       [inside #f])
  (prim:atomically^ (lambda (s)
                      (set! runs (+ runs 1))
                      (prim:writeTVar^ tv 1)
                      (timer-expired!)
                      (set! inside ran?)
                      0))
  (let ([after (counts)])
    (check-equal! "atomically#: the child ran inside" #t inside)
    (check-equal! "atomically#: an expiry, a switch"
                  (list (+ (car before) 1) (+ (cadr before) 1)) after))
  (check-equal! "atomically#: one run, no restart, committed"
                (list 1 restarts 1) (list runs (restart-count) (prim:readTVarIO^ tv)))
  (check! "atomically#: join" (join!)))
(check-clean! "atomically#")

;; No other thread sees an aborted transaction's writes, even at -C0.
;; The child runs (run fill) 200 times: fill writes 1 into tv 1000
;; times, and run aborts it, by a raise or by a retry to orElse's
;; alt. Main reads tv all along. With the log (D286) the writes never
;; reach tv, so this holds by design; it stays as a guard.
(define (abort-unseen! label run)
  (quantum! 0)
  (let ([tv (prim:newTVar^ 0)]
        [done? #f]
        [dirty 0])
    (prim:fork^
     (act (lambda ()
            (let loop ([i 0])
              (when (< i 200)
                (prim:catch^
                 (lambda (s)
                   (prim:atomically^
                    (lambda (s)
                      (run (lambda ()
                             (let fill ([j 0])
                               (when (< j 1000)
                                 (prim:writeTVar^ tv 1)
                                 (fill (+ j 1)))))))))
                 (lambda (e s) 0))
                (loop (+ i 1))))
            (set! done? #t))))
    (let loop ([n 0])
      (unless (or done? (fx= n 100000000))
        (unless (eqv? (prim:readTVarIO^ tv) 0) (set! dirty (+ dirty 1)))
        (loop (fx+ n 1))))
    (check! (string-append label ": the child is done") done?)
    (check-equal! (string-append label ": no write seen outside") 0 dirty)
    (check! (string-append label ": join") (join!)))
  (check-clean! label)
  (quantum! long-quantum))

(abort-unseen! "abort by a raise" (lambda (fill) (fill) (prim:raise^ 'abort)))
(abort-unseen! "abort by a retry"
               (lambda (fill)
                 (prim:catchRetry^ (lambda (s) (fill) (prim:retry^)) (lambda (s) 0))))

;; A slice cut short by fork# gives no rate sample: its ticks are the
;; full slice's, its time only a part.
(let ([rate (scheduler-tick-rate)])
  (fork-quiet! void)
  (timer-expired!)
  (check-equal! "rate: a fork#-cut slice gives no sample" rate (scheduler-tick-rate))
  (check! "rate: fork-cut join" (join!)))

;;; The slice after a switch-in (D313)

;; The switch-in hook runs before the slice starts, so the thread's
;; own code gets every tick of it. -C0 with a spinner that never
;; allocates: each slice is quick-ticks.

;; The ticks left are read inline, not with timer-left: a call would
;; take a tick. disable-interrupts and set-timer take none.

(define spinner-stop? #f)

(quantum! 0)
(prim:fork^ (act (lambda ()
                   (let loop ([i 0])
                     (unless (or spinner-stop? (fx= i 100000000))
                       (loop (fx+ i 1)))))))
(let* ([tvs (let loop ([i 0] [a '()])
              (if (= i 2000) a (loop (+ i 1) (cons (prim:newTVar^ 1) a))))]
       [whole (make-list 20 quick-ticks)])
  ;; 20 yields, the ticks left right after each.
  (define (yields)
    (let loop ([i 0] [a '()])
      (if (= i 20)
          a
          (begin
            (prim:yield^)
            (disable-interrupts)
            (let ([n (set-timer 0)])
              (set-timer n)
              (enable-interrupts)
              (loop (+ i 1) (cons n a)))))))
  ;; A collection in a yield's window takes a few ticks: start with
  ;; a fresh heap.
  (collect)
  (check-equal! "slice: whole after yield#" whole (yields))
  (check-equal! "slice: whole after yield# in a transaction of 2000 reads"
                whole
                (prim:atomically^ (lambda (s)
                                    (for-each prim:readTVar^ tvs)
                                    (yields))))
  ;; A timer switch inside a transaction: the handler samples the
  ;; ticks left once timer-expired! returns.
  (let ([old (timer-interrupt-handler)]
        [samples '()])
    (timer-interrupt-handler
     (lambda ()
       (timer-expired!)
       (disable-interrupts)
       (let ([n (set-timer 0)])
         (set-timer n)
         (enable-interrupts)
         (set! samples (cons n samples)))))
    (prim:atomically^ (lambda (s)
                        (for-each prim:readTVar^ tvs)
                        (spin! 200000)
                        0))
    (timer-interrupt-handler old)
    (let* ([got samples]
           [n (length got)]
           [n-whole (length (filter (lambda (x) (= x quick-ticks)) got))])
      (check! "slice: at least 100 samples after a timer switch" (>= n 100))
      ;; One collection may take a few ticks.
      (check! "slice: 90% whole after a timer switch in a transaction"
              (>= (* n-whole 10) (* n 9)))))
  (set! spinner-stop? #t)
  (check! "slice: join" (join!)))
(check-clean! "slice")
(quantum! long-quantum)

;;; The tick rate

(check! "rate: in its bounds"
        (<= 1000 (scheduler-tick-rate) 100000000))
(check-equal! "rate: a clock that did not move gives no sample" 200000
              (next-tick-rate 200000 1000000 0))
(check-equal! "rate: a slice of few ticks gives a sample" 150000
              (next-tick-rate 200000 9999 1000000000))
(check-equal! "rate: a short slice gives a sample" 300000
              (next-tick-rate 200000 1000000 99999))
(check-equal! "rate: the same rate" 200000
              (next-tick-rate 200000 2000000 10000000))
(check-equal! "rate: half way to the sample" 250000
              (next-tick-rate 200000 3000000 10000000))
(check-equal! "rate: at most x2 up" 300000
              (next-tick-rate 200000 1000000000 1000000))
(check-equal! "rate: at most x2 down" 150000
              (next-tick-rate 200000 10000 1000000000))
(check-equal! "rate: the lower bound" 1000
              (next-tick-rate 1000 10000 1000000000))
(check-equal! "rate: the upper bound" 100000000
              (next-tick-rate 100000000 1000000000000 1000000))

;; The rate always comes back. A slice at rate r for quantum q has
;; (max 1000 (q x r / 10^6)) ticks (sched's ticks-for). Each slice
;; first waits wait-ns in C (no ticks, but mutator time), then the
;; program runs at real ticks/ms with no waits. Gives the rate after
;; the waits, and the slices it then takes to reach real/2, or #f
;; after 1000.
(define (recovery q waits wait-ns real)
  (define (slice-ticks rate)
    (max 1000 (min (most-positive-fixnum) (quotient (* q rate) 1000000))))
  (define (step rate ns-for)
    (let ([ticks (slice-ticks rate)])
      (next-tick-rate rate ticks (ns-for ticks))))
  (let loop ([rate 200000] [i 0])
    (if (< i waits)
        (loop (step rate (lambda (ticks) (+ wait-ns (quotient (* ticks 1000000) real))))
              (+ i 1))
        (let back ([r rate] [n 0])
          (cond
            [(>= r (quotient real 2)) (list rate n)]
            [(= n 1000) (list rate #f)]
            [else (back (step r (lambda (ticks) (quotient (* ticks 1000000) real)))
                        (+ n 1))])))))

;; 20 slices with a 50 ms C wait each, then a tight loop at 1.2M
;; ticks/ms, at a 20 ms, 1 ms and 5 ms quantum. The waits take the
;; rate to the floor; 18 slices bring it back (x1.5 each).
(for-each
 (lambda (q)
   (let* ([r (recovery q 20 50000000 1200000)]
          [label (string-append "rate: recovers at q=" (number->string q))])
     (check! (string-append label ": the waits took it low") (< (car r) 12000))
     (check! (string-append label ": back within 40 slices")
             (and (cadr r) (<= (cadr r) 40)))))
 '(20000000 1000000 5000000))

;; A program that really is slow (20000 ticks/ms, no waits) brings
;; the rate down to within x1.1 of its own in 40 slices.
(check! "rate: a slow program goes down"
        (let loop ([rate 200000] [n 0])
          (if (= n 40)
              (<= rate 22000)
              (let ([ticks (max 1000 (quotient (* 20000000 rate) 1000000))])
                (loop (next-tick-rate rate ticks (quotient (* ticks 1000000) 20000))
                      (+ n 1))))))

;;; The reset

(quantum! 1000000)
(check! "reset: the timer runs before" (> (timer-left) 0))
(reset!)
(check-equal! "reset: the timer is off" 0 (timer-left))
(check-equal! "reset: the quantum stays" 1000000 (scheduler-quantum))
(check-clean! "reset")

;;; The end

(set-scheduler-quantum! old-quantum)
(base-exception-handler old-handler)
(check-equal! "no Chez error in a forked thread" '() child-errors)
