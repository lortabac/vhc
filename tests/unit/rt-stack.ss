;;; Tests for -K: the stack walk of (vhc runtime prims) (Note [Stack
;;; words]) and the stack limit in (vhc runtime sched) (Note [The
;;; stack limit]). An rt- test: make test runs it against both
;;; variants. The portable one has no walk: nothing is raised there.
;;;
;;; This file's thread is the main thread. Every deep recursion runs
;;; in a forked thread (its stack starts empty), and has a depth cap,
;;; so a broken check fails a test instead of eating the memory. Main
;;; waits with join!, which yields: so a child's slices are
;;; quick-switch-ticks (1000) long, with quantum 0 (Note [The timer]),
;;; and the overshoot is at most 1000 frames. The file restores the
;;; stack limit, the quantum and base-exception-handler at the end.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime prims)
        (vhc runtime sched)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime mvar)
        (vhc runtime thunk)
        (vhc runtime thread)
        (only (vhc runtime stm) prim:atomically^))

;;; Helpers

(define internal? (eq? prims-variant 'internal))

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

(define (spawn f) (prim:fork^ (act f)))

(define (hcatch io h) (catch (lambda (s) (io)) (lambda (e s) (h e))))

(define (mask2 io) (prim:maskAsyncExceptions^ (lambda (s) (io))))

(define (mask1 io) (prim:maskUninterruptible^ (lambda (s) (io))))

(define (get-mask) (prim:getMaskingState^))

;; A thunk whose code runs (body).
(define (mk body) (make-thunk1 (lambda (t fv1) (body)) 0))

;; The payload sched throws: base is not loaded here.
(define so-payload
  (if (top-level-bound? stack-overflow-name)
      (top-level-value stack-overflow-name)
      'StackOverflow))

;; The ticks left on the timer, 0 if it is off.
(define (timer-left)
  (disable-interrupts)
  (let ([n (set-timer 0)])
    (set-timer n)
    (enable-interrupts)
    n))

;; The switches the timer made so far.
(define (switches) (call-with-values timer-counts (lambda (e s) s)))

;; The StackOverflow entries in t's pending.
(define (so-entries t)
  (filter (lambda (e) (and (not (throwto-msg-source e))
                           (equal? (throwto-msg-message e) "stack overflow")))
          (thread-pending t)))

;; The depth the recursion reached last.
(define depth 0)

;; A non-tail recursion from i up to cap: each frame is a call (one
;; tick). At cap it runs (bottom). Gives (bottom)'s value plus the
;; frames.
(define (down i cap bottom)
  (set! depth i)
  (if (fx= i cap)
      (bottom)
      (fx+ 1 (down (fx+ i 1) cap bottom))))

;; Runs f in a child and waits for it. Gives what f gave.
(define (in-child f)
  (let ([r #f])
    (spawn (lambda () (set! r (f))))
    (check! "child: join" (join!))
    r))

;; A limit, set, then quantum 0 (slices of 1000 ticks while main
;; waits).
(define (limit! words)
  (set-stack-limit-words! words)
  (set-scheduler-quantum! 0)
  (prim:yield^))

;; No limit and the long quantum again.
(define (unlimit!)
  (set-stack-limit-words! 0)
  (set-scheduler-quantum! long-quantum)
  (prim:yield^))

;; check-clean!, plus nothing pending on main and interrupts on.
(define (clean! label)
  (check-equal! (string-append label ": nothing pending") '() (thread-pending me))
  (check! (string-append label ": interrupts on") (interrupts-on?))
  (check-clean! label))

(set-scheduler-quantum! long-quantum)

;; One fork first: in the portable pass the first fork takes the base
;; continuation of every thread (rt-sched.ss's header).
(check! "first fork: join" (begin (spawn void) (join!)))

;;; The setter

(check-equal! "stack limit: 0 at the start" 0 (stack-limit-words))
(check! "set-stack-limit-words!: not a negative"
        (chez-error? (lambda () (set-stack-limit-words! -1))))
(check! "set-stack-limit-words!: not a flonum"
        (chez-error? (lambda () (set-stack-limit-words! 1.0))))
(check-equal! "stack limit: a bad value keeps the old" 0 (stack-limit-words))

;;; The walk (Note [Stack words])

(define walks
  (in-child
   (lambda ()
     (map (lambda (n)
            (let ([r #f])
              (down 0 n (lambda ()
                          (set! r (list (current-stack-words) (exact-stack-words)))
                          0))
              r))
          '(10 10000 100000)))))

(cond
  [internal?
   (for-each
    (lambda (n w)
      (let ([walk (car w)] [exact (cadr w)])
        (check! (format "walk at ~a: <= exact, short by at most a segment (~a ~a)"
                        n walk exact)
                (and (<= walk exact) (<= (- exact walk) 8192)))))
    '(10 10000 100000) walks)]
  [else
   (check-equal! "portable: no walk" '((#f #f) (#f #f) (#f #f)) walks)
   (check-equal! "portable: stack-words-reach? is #f" #f (stack-words-reach? 1))])

;; Words per frame of down: from the exact counts at 10^4 and 10^5.
(define words-per-frame
  (if internal?
      (/ (- (cadr (caddr walks)) (cadr (cadr walks))) 90000)
      ;; No walk: a guess, for the cap only (2 measured internal).
      3))

(when internal?
  (check! (format "words per frame of down: small (~a)" (inexact words-per-frame))
          (<= 1 words-per-frame 16))
  ;; At 10^5 frames: the walk has 196k words or so (above).
  (check-equal! "stack-words-reach?: 1 and 10^5 yes, 2^40 no" '(#t #t #f)
                (in-child
                 (lambda ()
                   (let ([r #f])
                     (down 0 100000
                           (lambda ()
                             (set! r (map stack-words-reach?
                                          (list 1 100000 (expt 2 40))))
                             0))
                     r)))))

;;; Overflow raised: an unbounded recursion (capped) under catch#

;; 1M words, 8 MB.
(define limit (expt 2 20))

;; Frames to reach the limit, and the cap: three times that.
(define limit-frames (exact (ceiling (/ limit words-per-frame))))
(define cap (* 3 limit-frames))

;; Is d frames of down past the limit, and by at most one slice (1000
;; frames) and one segment (the walk's miss)? 64 words of slack for
;; the frames under down.
(define (depth-ok? d)
  (let ([w (* d words-per-frame)])
    (and (>= w (- limit 64))
         (<= w (+ limit 8192 (* 1000 words-per-frame) 64)))))

(limit! limit)
(let* ([handled 0]
       [r (in-child
           (lambda ()
             (let ([v (hcatch (lambda () (down 0 cap (lambda () 0)))
                              (lambda (e)
                                (set! handled (+ handled 1))
                                (list e depth (get-mask) (interrupts-on?)
                                      (> (timer-left) 0))))])
               ;; Shallow now: many more slices, no second one.
               (let spin ([i 0])
                 (when (< i 300000) (spin (+ (down 0 3 (lambda () 1)) i))))
               (list v handled (length (so-entries (current-thread)))))))])
  (cond
    [internal?
     (let ([v (car r)])
       (check-equal! (string-append "overflow: the payload, mask 2 in the handler,"
                                    " interrupts on, timer armed")
                     (list so-payload 2 #t #t)
                     (list (car v) (caddr v) (cadddr v) (car (cddddr v))))
       (check! (format (string-append "overflow: the depth at the throw is past"
                                      " the limit, by one slice at most"
                                      " (~a, limit ~a frames)")
                       (cadr v) limit-frames)
               (depth-ok? (cadr v)))
       (check-equal! "overflow: no repeat once shallow, nothing queued" '(1 0) (cdr r)))]
    [else
     (check-equal! "portable: nothing raised, the cap reached" (list cap 0 0) r)]))
(unlimit!)
(clean! "overflow")

;;; No false positive: 10^5 frames under a limit of 4M words

(limit! (* 4 (expt 2 20)))
(check-equal! "no false positive: 10^5 frames" 100000
              (in-child (lambda ()
                          (hcatch (lambda () (down 0 100000 (lambda () 0)))
                                  (lambda (e) (list 'raised e))))))
(unlimit!)
(clean! "no false positive")

;;; Inside a thunk: the thunk is frozen, the handler lands

(when internal?
  (let ([x (mk (lambda () (down 0 cap (lambda () 0))))])
    (limit! limit)
    (let ([r (in-child (lambda ()
                         (hcatch (lambda () (whnf x)) (lambda (e) (list e depth)))))])
      (unlimit!)
      (check-equal! "thunk: the payload" so-payload (car r))
      (check! "thunk: the depth" (depth-ok? (cadr r)))
      (check-equal! "thunk: frozen" 'frozen (thunk-state x))))
  (clean! "thunk"))

;;; Masked: no raise inside, one entry, delivered at the unmask

;; In a child, under catch#: (masker body), where body recurses to
;; cap and at the bottom notes the StackOverflow entries, the mask,
;; the depth and the timer switches since the start; then (after) at
;; the bottom. Gives (bottom-notes handler-payload).
(define (masked-run masker after)
  (let ([notes #f] [s0 (switches)])
    (let ([e (in-child
              (lambda ()
                (hcatch (lambda ()
                          (masker
                           (lambda ()
                             (down 0 cap
                                   (lambda ()
                                     (set! notes
                                           (list (length (so-entries (current-thread)))
                                                 (get-mask) depth (- (switches) s0)))
                                     (after)
                                     0))))
                          'not-raised)
                        (lambda (e) e))))])
      (list notes e))))

(when internal?
  (limit! limit)
  (let ([r (masked-run mask2 void)])
    (check-equal! "mask 2: one entry at the bottom, mask 2, the cap reached"
                  (list 1 2 cap) (list-head (car r) 3))
    (check! (format "mask 2: other threads got switched to (~a)" (cadddr (car r)))
            (> (cadddr (car r)) 100))
    (check-equal! "mask 2: delivered at restore-mask! 0" so-payload (cadr r)))
  (let ([r (masked-run mask1 void)])
    (check-equal! "mask 1: one entry at the bottom, mask 1, the cap reached"
                  (list 1 1 cap) (list-head (car r) 3))
    (check-equal! "mask 1: delivered at the unmask" so-payload (cadr r)))
  ;; Mask 2, then a takeMVar# on an empty MVar: block!'s entry
  ;; delivers (interruptible).
  (let* ([m (prim:newMVar^)]
         [r (masked-run mask2 (lambda () (prim:takeMVar^ m)))])
    (check-equal! "mask 2, takeMVar#: one entry before the block" 1 (car (car r)))
    (check-equal! "mask 2, takeMVar#: delivered at the block" so-payload (cadr r)))
  (unlimit!)
  (clean! "masked"))

;;; A resumer gets the delivery back (raise-async-self! gives #t)

;; A overflows inside x, a finite deep thunk. With no limit, B forces
;; x: B goes on from the marked spot and gets x's value.
(when internal?
  (let ([x (mk (lambda () (down 0 cap (lambda () 0))))])
    (limit! limit)
    (let ([a (in-child (lambda () (hcatch (lambda () (whnf x)) (lambda (e) e))))])
      (check-equal! "resumer: A got it" so-payload a))
    (check-equal! "resumer: x frozen" 'frozen (thunk-state x))
    (set-stack-limit-words! 0)
    (let ([b (in-child (lambda ()
                         (let ([v (hcatch (lambda () (whnf x))
                                          (lambda (e) (list 'raised e)))])
                           (list v (interrupts-on?) (get-mask)))))])
      (check-equal! "resumer: B gets x's value, interrupts on, mask 0"
                    (list cap #t 0) b))
    (check-equal! "resumer: x evaluated" 'evaluated (thunk-state x))
    (unlimit!))
  (clean! "resumer"))

;;; raise-async-self!'s result: #f when queued, #t when it returns
;;; in a resumer

;; Masked: queued, #f; raised at the unmask.
(let* ([got 'none]
       [e (in-child
           (lambda ()
             (hcatch (lambda ()
                       (mask2 (lambda ()
                                (disable-interrupts)
                                (set! got (raise-async-self! 'so "so"))
                                (enable-interrupts)))
                       'not-raised)
                     (lambda (e) e))))])
  (check-equal! "raise-async-self!: masked gives #f, raised at the unmask" '(#f so)
                (list got e)))
(clean! "raise-async-self! masked")

;; A raises inside x at mask 0: x frozen inside raise-async-self!. B
;; forces x: raise-async-self! returns in B with #t, and x finishes.
(let* ([got 'none]
       [x (mk (lambda ()
                (disable-interrupts)
                (set! got (raise-async-self! 'so "so"))
                (enable-interrupts)
                5))]
       [a (in-child (lambda () (hcatch (lambda () (whnf x)) (lambda (e) e))))])
  (check-equal! "raise-async-self!: A got it, x frozen, no return yet" '(so frozen none)
                (list a (thunk-state x) got))
  (let ([b (in-child (lambda () (list (whnf x) (interrupts-on?))))])
    (check-equal! "raise-async-self!: in the resumer it gives #t, x's value"
                  '(#t (5 #t)) (list got b))))
(clean! "raise-async-self! resumed")

;;; Inside atomically#: raised there, and the transaction aborts
;;; (D290). Under mask_: queued, raised at the mask's end, which is
;;; still inside: aborted there.

;; atomically# around body, in a child under a catch#, with the
;; limit. Gives (committed e): what atomically# gave, or #f, and what
;; the handler got.
(define (so-in-tx body)
  (limit! limit)
  (let* ([committed #f]
         [e (in-child
             (lambda ()
               (hcatch (lambda ()
                         (set! committed (prim:atomically^ (lambda (s) (body))))
                         'not-raised)
                       (lambda (e) e))))])
    (unlimit!)
    (list committed e)))

(when internal?
  (let* ([notes #f]
         [note! (lambda () (set! notes (length (so-entries (current-thread)))) 0)]
         [r (so-in-tx (lambda () (down 0 cap note!)))])
    (check-equal! "atomically#: raised inside, aborted" (list #f #f so-payload)
                  (cons notes r)))
  (clean! "atomically#")
  (let* ([notes #f]
         [after? #f]
         [note! (lambda () (set! notes (length (so-entries (current-thread)))) 0)]
         [r (so-in-tx (lambda ()
                        (mask2 (lambda () (down 0 cap note!)))
                        (set! after? #t)
                        0))])
    (check-equal! "atomically#, mask_: one entry, raised at the mask's end, aborted"
                  (list 1 #f #f so-payload) (cons* notes after? r)))
  (clean! "atomically# mask_"))

;;; The dedupe clears: masked and raised at the unmask, then two more
;;; overflows, each raised

(when internal?
  (limit! limit)
  (let ([r (in-child
            (lambda ()
              (let ([one (lambda (masker)
                           (hcatch (lambda ()
                                     (masker (lambda () (down 0 cap (lambda () 0))))
                                     'not-raised)
                                   (lambda (e) e)))])
                (list (one mask2) (one (lambda (io) (io))) (one (lambda (io) (io)))
                      (length (so-entries (current-thread)))))))])
    (check-equal! "dedupe: three overflows, three raises, nothing left"
                  (list so-payload so-payload so-payload 0) r))
  (unlimit!)
  (clean! "dedupe"))

;;; A limit below one segment: no raise at a shallow depth

(limit! 1000)
(check-equal! "1000-word limit: 100 frames and many slices, no raise" 100
              (in-child
               (lambda ()
                 (hcatch (lambda ()
                           (down 0 100
                                 (lambda ()
                                   (let spin ([i 0])
                                     (when (< i 300000)
                                       (spin (+ (down 0 3 (lambda () 1)) i))))
                                   0)))
                         (lambda (e) (list 'raised e))))))
(unlimit!)
(clean! "below a segment")

;;; Check-only expiries (Note [The stack limit]): with a limit, a
;;; long slice is armed in parts of max(1000, limit) ticks, and the
;;; -K check runs at each part's end

;; Runs f in a child while main waits on an MVar: main is not
;; runnable, so the child's slices are long (20 ms, or the quantum).
(define (in-child-blocked f)
  (let ([m (prim:newMVar^)] [r #f])
    (spawn (lambda () (set! r (f)) (prim:putMVar^ m 0)))
    (prim:takeMVar^ m)
    (check! "child: join" (join!))
    r))

;; A loop of n turns, each a non-leaf call (a tick).
(define (spin-turns n)
  (let spin ([i 0])
    (when (< i n) (spin (+ (down 0 1 (lambda () 1)) i)))))

(when internal?
  ;; Long slices: the overshoot is at most one part (limit ticks, a
  ;; frame a tick), not one slice.
  (set-stack-limit-words! limit)
  (set-scheduler-quantum! long-quantum)
  (let* ([c0 (check-expiry-count)]
         [big-cap (* 5 limit-frames)]
         [d (in-child-blocked
             (lambda ()
               (hcatch (lambda () (down 0 big-cap (lambda () 0)) 'not-raised)
                       (lambda (e) (list e depth)))))])
    (check-equal! "long slices: raised" so-payload (car d))
    (check! (format (string-append "long slices: past the limit by at most one part"
                                   " (~a frames, limit ~a)")
                    (cadr d) limit-frames)
            (let ([w (* (cadr d) words-per-frame)])
              (and (>= w (- limit 64))
                   (<= w (+ limit (* limit words-per-frame) 8192 64)))))
    (check! "long slices: check-only expiries ran" (> (check-expiry-count) c0)))
  (unlimit!)
  (clean! "long slices")

  ;; A check-only expiry: no switch, no rate sample. Main is runnable,
  ;; but the child's slice (10 s) never ends here.
  (set-stack-limit-words! 2000)
  (set-scheduler-quantum! long-quantum)
  (prim:yield^)
  (let ([r (in-child
            (lambda ()
              (let ([c0 (check-expiry-count)] [s0 (switches)]
                    [r0 (scheduler-tick-rate)])
                (spin-turns 200000)
                (list (- (check-expiry-count) c0) (- (switches) s0)
                      (= r0 (scheduler-tick-rate))))))])
    (check! (format "check-only: many (~a)" (car r)) (> (car r) 50))
    (check-equal! "check-only: no switch, no rate sample" '(0 #t) (cdr r)))
  (unlimit!)
  (clean! "check-only"))

;; No limit: no check-only expiry.
(let ([c0 (check-expiry-count)])
  (in-child-blocked (lambda () (spin-turns 200000)))
  (check-equal! "no limit: no check-only expiry" c0 (check-expiry-count)))
(clean! "no limit")

;;; The walk's mark (thread-stack-words): the same count as a whole
;;; walk with no mark, at each step

(when internal?
  (let ([r (in-child
            (lambda ()
              (let* ([t (current-thread)]
                     [big (most-positive-fixnum)]
                     [steps '()])
                ;; The marked walk and a plain one, in one window.
                (define (same! label)
                  (disable-interrupts)
                  (let ([a (thread-stack-words t big)])
                    (let-values ([(b marks hops) (stack-walk big '())])
                      (enable-interrupts)
                      (set! steps (cons (list label (= a b) (> b 0)) steps)))))
                (down 0 20000
                      (lambda ()
                        (same! 'shallow)
                        (down 0 50000
                              (lambda ()
                                (same! 'deep)
                                (same! 'deep-again)
                                (prim:yield^)
                                (prim:yield^)
                                (same! 'after-switches)
                                (down 0 30000 (lambda () (same! 'deeper) 0))
                                (gc!)
                                (same! 'after-gc)
                                0))
                        ;; Back below the mark: it is off the chain.
                        (same! 'shrunk)
                        (gc!)
                        (same! 'shrunk-after-gc)
                        0))
                (reverse steps))))])
    (for-each (lambda (s)
                (check-equal! (format "mark: ~a, the same count" (car s))
                              '(#t #t) (cdr s)))
              r))
  ;; A walk stopped at the limit gives at least the limit and sets no
;; mark; whole walks after it agree.
  (check-equal! "mark: a walk stopped at the limit, then a whole one" '(#t #t)
                (in-child
                 (lambda ()
                   (let ([t (current-thread)] [r #f])
                     (down 0 50000
                           (lambda ()
                             (disable-interrupts)
                             (let* ([stopped (thread-stack-words t 1000)]
                                    [a (thread-stack-words t (most-positive-fixnum))]
                                    [b (thread-stack-words t (most-positive-fixnum))])
                               (enable-interrupts)
                               (set! r (list (and (>= stopped 1000) (< stopped a))
                                             (= a b))))
                             0))
                     r))))
  (clean! "mark"))

;;; A raise keeps the slice: a thread that overflows again and again
;;; still gives up the CPU at its slices' ends

;; The real expiries so far.
(define (real-expiries) (call-with-values timer-counts (lambda (e s) e)))

(when internal?
  (set-stack-limit-words! (expt 2 17))
  (set-scheduler-quantum! 2000000)
  (prim:yield^)
  (let* ([b-turns 0]
         [a-done? #f]
         [seen-by-a '()]
         [cap (* 5 (exact (ceiling (/ (expt 2 17) words-per-frame))))])
    ;; A: 40 rounds of an overflow caught, noting B's turns.
    (spawn (lambda ()
             (let rounds ([i 0])
               (when (< i 40)
                 (hcatch (lambda () (down 0 cap (lambda () 0))) (lambda (e) e))
                 (set! seen-by-a (cons b-turns seen-by-a))
                 (rounds (+ i 1))))
             (set! a-done? #t)))
    ;; B: counts its turns until A is done (at most 10^8).
    (spawn (lambda ()
             (let spin ([i 0])
               (when (and (not a-done?) (< i 100000000))
                 (set! b-turns (+ b-turns (down 0 1 (lambda () 1))))
                 (spin (+ i 1))))))
    (check! "fairness: join" (join!))
    (check! (format "fairness: B ran during A's rounds (~a at A's last round)"
                    (car seen-by-a))
            (> (car seen-by-a) 0)))
  (unlimit!)
  (clean! "fairness"))

;;; A StackOverflow inside atomically#, in a long slice: raised at the
;;; first part that sees the limit, not at the slice's end. The
;;; transaction aborts (D290)

(when internal?
  (set-stack-limit-words! (expt 2 17))
  (set-scheduler-quantum! long-quantum)
  (let* ([bottom? #f]
         [committed #f]
         [bottom! (lambda () (set! bottom? #t) 0)]
         [r (in-child-blocked
             (lambda ()
               (hcatch (lambda ()
                         (set! committed
                               (prim:atomically^ (lambda (s) (down 0 cap bottom!))))
                         'not-raised)
                       (lambda (e) e))))])
    (check-equal! "atomically#, long slice: raised before the bottom, aborted"
                  (list so-payload #f #f) (list r bottom? committed)))
  (unlimit!)
  (clean! "atomically# long slice"))

;;; A raise at a check-only expiry, resumed by another thread

(when internal?
  (let ([x (mk (lambda () (down 0 cap (lambda () 0))))]
        [e0 #f]
        [e1 #f])
    (set-stack-limit-words! limit)
    (set-scheduler-quantum! long-quantum)
    (let ([a (in-child-blocked
              (lambda ()
                (set! e0 (real-expiries))
                (hcatch (lambda () (whnf x))
                        (lambda (e) (set! e1 (real-expiries)) e))))])
      (check-equal! "check-only resumer: A got it, at a check-only expiry, x frozen"
                    (list so-payload 0 'frozen) (list a (- e1 e0) (thunk-state x))))
    (set-stack-limit-words! 0)
    (check-equal! "check-only resumer: B gets x's value, interrupts on"
                  (list cap #t)
                  (in-child (lambda () (list (whnf x) (interrupts-on?)))))
    (unlimit!))
  (clean! "check-only resumer"))

;;; The marks: a fresh catch# on top of a deep nest each time

(when internal?
  (let ([r (in-child
            (lambda ()
              (let ([t (current-thread)] [big (most-positive-fixnum)] [hops '()])
                (define (nest i)
                  (if (= i 0)
                      (let loop ([j 0])
                        (when (< j 5)
                          (hcatch (lambda ()
                                    (disable-interrupts)
                                    (let ([a (thread-stack-words t big)]
                                          [h (last-walk-hops)])
                                      (let-values ([(b m n) (stack-walk big '())])
                                        (enable-interrupts)
                                        (set! hops (cons (list h (= a b)) hops)))))
                                  (lambda (e) e))
                          (loop (+ j 1))))
                      (hcatch (lambda () (+ 0 (nest (- i 1)))) (lambda (e) 0)))
                  0)
                (nest 3000)
                (reverse hops))))])
    ;; The first walks go down the nest (Chez splits the segments on
    ;; the first returns, so the chain changes once); then each meets
    ;; a mark at once.
    (check! (format "marks: an early walk goes down the nest (~a hops)" (map car r))
            (>= (apply max (map car r)) 3000))
    (check! (format "marks: the last three meet a mark at once (~a)" (map car r))
            (for-all (lambda (h) (<= (car h) 3)) (list-tail r 2)))
    (check! "marks: every count is a whole walk's" (for-all cadr r)))
  (clean! "marks, fresh catch#"))

;;; The reset clears the limit (the tool rule)

(set-stack-limit-words! 12345)
(reset!)
(check-equal! "reset: no stack limit" 0 (stack-limit-words))

;;; The end

(set-stack-limit-words! 0)
(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no Chez error in a forked thread" '() child-errors)
