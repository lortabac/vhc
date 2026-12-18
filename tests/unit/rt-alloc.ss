;;; Tests for the allocation limit in (vhc runtime sched) (Note [The
;;; allocation limit]): the check at the timer's expiries and at
;;; restore-mask! to 0, the grace, kill and the flags, masks,
;;; atomically#, a resumer, fairness. GHC's allocLimit1-3 shapes. An
;;; rt- test: make test runs it against both variants (the limit
;;; works in both).
;;;
;;; This file's thread is the main thread, which never has a limit:
;;; every limited loop runs in a forked thread. Every loop that
;;; allocates stops at a cap (1 GB), so a broken check fails a test
;;; instead of hanging or eating the memory. Main waits with join!
;;; (it yields, so with quantum 0 a child's slices are 1000 ticks) or
;;; on an MVar (long slices). The file restores the flags, the
;;; quantum and base-exception-handler at the end.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime sched)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime mvar)
        (vhc runtime thunk)
        (vhc runtime thread)
        (only (vhc runtime rts) rts:setAllocLimitKill)
        (only (vhc runtime stm) prim:atomically^))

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

(define (spawn f) (prim:fork^ (act f)))

(define (hcatch io h) (catch (lambda (s) (io)) (lambda (e s) (h e))))

(define (mask2 io) (prim:maskAsyncExceptions^ (lambda (s) (io))))

(define (mask1 io) (prim:maskUninterruptible^ (lambda (s) (io))))

(define (unmask io) (prim:unmaskAsyncExceptions^ (lambda (s) (io))))

(define (get-mask) (prim:getMaskingState^))

;; A thunk whose code runs (body).
(define (mk body) (make-thunk1 (lambda (t fv1) (body)) 0))

;; The payload sched throws: base is not loaded here.
(define payload
  (if (top-level-bound? allocation-limit-exceeded-name)
      (top-level-value allocation-limit-exceeded-name)
      'AllocationLimitExceeded))

;; GHC's grace, 100 KiB.
(define grace 102400)

;; Bytes allocated so far, as thread's counter counts them.
(define (allocated) (+ (bytes-allocated) (bytes-deallocated)))

;; The current thread's counter, and its flag.
(define (counter) (rts:stg_getThreadAllocationCounterzh))
(define (limit?) (thread-alloc-limit? (current-thread)))

;; The current thread's counter set to c, and its limit on.
(define (limit-on! c)
  (prim:setThreadAllocationCounter^ c)
  (rts:rts_enableThreadAllocationLimit (current-thread)))

(define (limit-off!) (rts:rts_disableThreadAllocationLimit (current-thread)))

;; Where the allocation goes, so it is not optimized away.
(define sink #f)

;; The KiB alloc-kb has done so far.
(define kb-done 0)

;; Allocates n KiB, then gives n: a pair (16 bytes) per turn, as
;; Haskell code allocates small objects. A turn is a loop head (a
;; tick), so a slice can't allocate much more than 16 bytes a tick.
(define (alloc-kb n)
  (let kb ([i 0])
    (when (fx< i n)
      (let loop ([j 0])
        (when (fx< j 64)
          (set! sink (cons j sink))
          (set! sink (cdr sink))
          (loop (fx+ j 1))))
      (set! kb-done i)
      (kb (fx+ i 1))))
  n)

;; The cap: 1 GB.
(define cap-kb 1000000)

;; The AllocationLimitExceeded entries in t's pending.
(define (alloc-entries t)
  (filter (lambda (e) (and (not (throwto-msg-source e))
                           (equal? (throwto-msg-message e) "allocation limit exceeded")))
          (thread-pending t)))

;; The real expiries (slice ends) so far.
(define (real-expiries) (call-with-values timer-counts (lambda (e s) e)))

;; Allocates until n more slices ended, or the cap.
(define (alloc-slices n)
  (let ([e0 (real-expiries)])
    (let loop ([i 0])
      (when (and (< (- (real-expiries) e0) n) (< i cap-kb))
        (alloc-kb 10)
        (loop (+ i 10))))))

;; Allocates, 10 KiB at a time, until the counter went back up n
;; times (n hits of the limit), or the cap. Gives the hits.
(define (alloc-hits n)
  (let loop ([i 0] [hits 0] [c (counter)])
    (if (or (= hits n) (>= i cap-kb))
        hits
        (begin
          (alloc-kb 10)
          (let ([c2 (counter)])
            (loop (+ i 10) (if (> c2 c) (+ hits 1) hits) c2))))))

;; Is c near the grace: reset less than 20000 bytes ago?
(define (near-grace? c) (< (- grace 20000) c (+ grace 1)))

;; Runs f in a child and waits for it (join!: main yields). Gives
;; what f gave.
(define (in-child f)
  (let ([r #f])
    (spawn (lambda () (set! r (f))))
    (check! "child: join" (join!))
    r))

;; Runs f in a child while main waits on an MVar: main is not
;; runnable, so the child's slices are long (20 ms, or the quantum).
(define (in-child-blocked f)
  (let ([m (prim:newMVar^)] [r #f])
    (spawn (lambda () (set! r (f)) (prim:putMVar^ m 0)))
    (prim:takeMVar^ m)
    (check! "child: join" (join!))
    r))

;; check-clean!, plus nothing pending on main, main's limit off and
;; interrupts on.
(define (clean! label)
  (check-equal! (string-append label ": nothing pending") '() (thread-pending me))
  (check-equal! (string-append label ": main's limit off") #f (thread-alloc-limit? me))
  (check! (string-append label ": interrupts on") (interrupts-on?))
  (check-clean! label))

;; The two flags as a list.
(define (flags) (call-with-values alloc-limit-flags list))

(set-scheduler-quantum! 0)

;; One fork first: in the portable pass the first fork takes the base
;; continuation of every thread (rt-sched.ss's header).
(check! "first fork: join" (begin (spawn void) (join!)))

;;; The flags

(check-equal! "flags: kill on, hook off (GHC's defaults)" '(#t #f) (flags))
(set-alloc-limit-flags! 0 1)
(check-equal! "flags: set" '(#f #t) (flags))
(set-alloc-limit-flags! 1 0)
(check-equal! "flags: back" '(#t #f) (flags))

;;; Unmasked: raised, the counter back to the grace, the flag still
;;; on (allocLimit1's shape, caught)

(let ([r (in-child
          (lambda ()
            (limit-on! 10240)
            (let ([v (hcatch (lambda () (alloc-kb cap-kb) 'not-raised)
                             (lambda (e) (list e (counter) (limit?) (get-mask))))])
              (limit-off!)
              v)))])
  (check-equal! "unmasked: the payload, the flag still on, mask 2 in the handler"
                (list payload #t 2) (list (car r) (caddr r) (cadddr r)))
  (check! (format "unmasked: the counter in the handler, at most the grace (~a)" (cadr r))
          (< 0 (cadr r) (+ grace 1))))
(clean! "unmasked")

;;; The grace: a second raise needs the grace's bytes more

(let ([r (in-child
          (lambda ()
            (limit-on! 10240)
            (let* ([one (hcatch (lambda () (alloc-kb cap-kb) 'not-raised)
                                (lambda (e) (list e (counter) (allocated))))]
                   [two (hcatch (lambda () (alloc-kb cap-kb) 'not-raised)
                                (lambda (e) (list e (counter) (allocated))))])
              (limit-off!)
              (list one two))))])
  (let ([one (car r)] [two (cadr r)])
    (check-equal! "grace: raised twice" (list payload payload) (list (car one) (car two)))
    (check! (format "grace: the second needs the counter's bytes (~a >= ~a)"
                    (- (caddr two) (caddr one)) (cadr one))
            (>= (- (caddr two) (caddr one)) (cadr one)))
    (check! "grace: the counter near the grace in the first handler"
            (< (- grace 20000) (cadr one) (+ grace 1)))))
(clean! "grace")

;;; Masked: the loop finishes, one entry, raised at the unmask
;;; (allocLimit3's shape). The limit is hit three times inside the
;;; mask (main blocked, 1 ms slices): one entry all the same, and the
;;; counter reset at each hit.

;; In a child: (masker body), where body allocates until three hits
;; and notes the entries, the mask, the hits and the counter. Gives
;; (notes e).
(define (masked-run masker)
  (let* ([notes #f]
         [e (in-child-blocked
             (lambda ()
               (limit-on! 10240)
               (let ([e (hcatch
                         (lambda ()
                           (masker
                            (lambda ()
                              (let ([hits (alloc-hits 3)])
                                (set! notes
                                      (list (length (alloc-entries (current-thread)))
                                            (get-mask) hits (near-grace? (counter)))))))
                           'not-raised)
                         (lambda (e) e))])
                 (limit-off!)
                 e)))])
    (list notes e)))

(set-scheduler-quantum! 1000000)
(let ([r (masked-run mask2)])
  (check-equal! "mask 2: three hits, one entry, mask 2, the counter reset"
                (list 1 2 3 #t) (car r))
  (check-equal! "mask 2: raised at the unmask" payload (cadr r)))
(let ([r (masked-run mask1)])
  (check-equal! "mask 1: three hits, one entry, mask 1, the counter reset"
                (list 1 1 3 #t) (car r))
  (check-equal! "mask 1: raised at the unmask" payload (cadr r)))
(set-scheduler-quantum! 0)
(clean! "masked")

;;; allocLimit3, with no expiry inside the mask: the check at
;;; restore-mask! to 0 raises it

(set-scheduler-quantum! long-quantum)
(let* ([notes #f]
       [e (in-child-blocked
           (lambda ()
             (limit-on! 10240)
             (let ([e (hcatch (lambda ()
                                (mask2
                                 (lambda ()
                                   (let ([e0 (real-expiries)] [c0 (check-expiry-count)])
                                     (alloc-kb 200)
                                     (set! notes
                                           (list (length (alloc-entries (current-thread)))
                                                 (- (real-expiries) e0)
                                                 (- (check-expiry-count) c0))))))
                                'not-raised)
                              (lambda (e) e))])
               (limit-off!)
               e)))])
  (check-equal! "mask_, no expiry: nothing queued, no expiry inside" '(0 0 0) notes)
  (check-equal! "mask_, no expiry: raised at the end of mask_" payload e))
(clean! "mask_ no expiry")

;; The same through unmaskAsyncExceptions#: raised at its entry.
(let* ([inside #f]
       [e (in-child-blocked
           (lambda ()
             (limit-on! 10240)
             (let ([e (hcatch (lambda ()
                                (mask2 (lambda ()
                                         (alloc-kb 200)
                                         (unmask (lambda () (set! inside #t)))))
                                'not-raised)
                              (lambda (e) e))])
               (limit-off!)
               e)))])
  (check-equal! "unmask#, no expiry: raised at its entry"
                (list payload #f) (list e inside)))
(clean! "unmask# no expiry")
(set-scheduler-quantum! 0)

;;; Kill off: no raise, the flag cleared; reset-scheduler! puts the
;;; defaults back

(rts:setAllocLimitKill 0 0)
(check-equal! "kill off: setAllocLimitKill sets sched's flags" '(#f #f) (flags))
(let ([r (in-child
          (lambda ()
            (limit-on! 10240)
            (hcatch (lambda ()
                      (let loop ([i 0])
                        (if (and (limit?) (< i cap-kb))
                            (begin (alloc-kb 10) (loop (+ i 10)))
                            (list (limit?) (< i cap-kb) (< (counter) 0)))))
                    (lambda (e) (list 'raised e)))))])
  (check-equal! "kill off: no raise, the flag cleared, the counter not reset"
                '(#f #t #t) r))
;; Main's limit on (a huge counter: nothing raised), then the reset.
(prim:setThreadAllocationCounter^ (expt 2 50))
(rts:rts_enableThreadAllocationLimit me)
(reset!)
(check-equal! "reset: the default flags, main's limit off" '((#t #f) #f)
              (list (flags) (thread-alloc-limit? me)))
(set-scheduler-quantum! 0)
(clean! "kill off")

;;; The flag off, the counter below 0: nothing

(check-equal! "flag off: no raise, the counter below 0" '(done #t)
              (in-child
               (lambda ()
                 (prim:setThreadAllocationCounter^ 10240)
                 (hcatch (lambda () (alloc-slices 5) (list 'done (< (counter) 0)))
                         (lambda (e) (list 'raised e))))))
(clean! "flag off")

;;; The limit on with the counter never set: it starts at 0, so it
;;; is raised soon

(check-equal! "counter never set: raised" payload
              (in-child
               (lambda ()
                 (rts:rts_enableThreadAllocationLimit (current-thread))
                 (let ([v (hcatch (lambda () (alloc-kb cap-kb) 'not-raised)
                                  (lambda (e) e))])
                   (limit-off!)
                   v))))
(clean! "counter never set")

;;; No frame in a forked thread: it dies (status 17)

(let* ([reached #f]
       [c (spawn (lambda ()
                   (limit-on! 10240)
                   (alloc-kb cap-kb)
                   (set! reached #t)))])
  (check! "no frame: join" (join!))
  (check-equal! "no frame: died before the cap" (list status-died #f)
                (list (thread-status c) reached)))
(clean! "no frame")

;; allocLimit2's shape: catch# in the child, the value through an
;; MVar. Main joins first: blocked on the MVar it would leave the
;; child 20 ms slices, and a slice can allocate more than the cap
;; at a high tick rate (D283).
(let ([m (prim:newMVar^)])
  (spawn (lambda ()
           (limit-on! 10240)
           (prim:putMVar^ m (hcatch (lambda () (alloc-kb cap-kb) 'not-raised)
                                    (lambda (e) (limit-off!) e)))))
  (check! "allocLimit2: join" (join!))
  (check-equal! "allocLimit2: the exception through the MVar" payload (prim:takeMVar^ m)))
(clean! "allocLimit2")

;;; Inside atomically#: raised there, and the transaction aborts
;;; (D290). Under mask_: queued, raised at the mask's end, which is
;;; still inside: aborted there.

;; atomically# around body, in a child with the limit on, under a
;; catch#. Gives (committed e): what atomically# gave, or #f, and what
;; the handler got.
(define (alloc-in-tx body)
  (in-child
   (lambda ()
     (limit-on! 10240)
     (let* ([committed #f]
            [e (hcatch (lambda ()
                         (set! committed (prim:atomically^ (lambda (s) (body))))
                         (alloc-kb cap-kb)
                         'not-raised)
                       (lambda (e) e))])
       (limit-off!)
       (list committed e)))))

(let* ([notes #f]
       [r (alloc-in-tx (lambda ()
                         (alloc-slices 3)
                         (set! notes (length (alloc-entries (current-thread))))
                         'ok))])
  (check-equal! "atomically#: raised inside, aborted" (list #f #f payload)
                (cons notes r)))
(clean! "atomically#")

(let* ([notes #f]
       [after? #f]
       [r (alloc-in-tx (lambda ()
                         (mask2 (lambda ()
                                  (alloc-slices 3)
                                  (set! notes (length (alloc-entries (current-thread))))))
                         (set! after? #t)
                         'ok))])
  (check-equal! "atomically#, mask_: one entry, raised at its end, aborted"
                (list 1 #f #f payload) (cons* notes after? r)))
(clean! "atomically# mask_")

;;; A resumer, queued path: A gets it inside x at a slice's end with
;;; main runnable (queued, then suspend!'s return delivers it). B
;;; forces x and gets its value; B's counter is its own: its start
;;; minus its bytes. B runs alone (main waits on an MVar), so the
;;; bytes allocated meanwhile are all B's.

(let ([x (mk (lambda () (alloc-kb 20000)))])
  (let ([a (in-child
            (lambda ()
              (limit-on! 10240)
              (let ([v (hcatch (lambda () (whnf x)) (lambda (e) e))])
                (limit-off!)
                v)))])
    (check-equal! "resumer: A got it, x frozen"
                  (list payload 'frozen) (list a (thunk-state x))))
  (let ([b (in-child-blocked
            (lambda ()
              (let* ([c0 (counter)]
                     [a0 (allocated)]
                     [v (hcatch (lambda () (whnf x)) (lambda (e) (list 'raised e)))]
                     [a1 (allocated)]
                     [c1 (counter)])
                (list v (interrupts-on?) (get-mask) (limit?)
                      ;; c1 is c0 minus B's bytes, give or take.
                      (< (abs (- c1 (- c0 (- a1 a0)))) 10000)))))])
    (check-equal! (string-append "resumer: B gets x's value, interrupts on, mask 0,"
                                 " no limit, its counter")
                  (list 20000 #t 0 #f #t) b))
  (check-equal! "resumer: x evaluated" 'evaluated (thunk-state x)))
(clean! "resumer")

;;; The direct raise at a slice's end: mask 0, no transaction, no
;;; other thread to run (raise-at-slice-end! calls raise-async-self!).
;;; Main waits on an MVar or is alone; 1 ms slices.

(set-scheduler-quantum! 1000000)
;; Bring the shared tick rate to this loop's: an earlier file can
;; leave it high, and a slice would then allocate more than x below.
(in-child-blocked (lambda () (alloc-slices 20)))

(let ([r (in-child-blocked
          (lambda ()
            (limit-on! 10240)
            (let ([v (hcatch (lambda () (alloc-kb cap-kb) 'not-raised)
                             (lambda (e)
                               (list e (near-grace? (counter)) (get-mask)
                                     (interrupts-on?))))])
              (limit-off!)
              v)))])
  (check-equal! "direct: raised, the counter near the grace, mask 2, interrupts on"
                (list payload #t 2 #t) r))
(clean! "direct")

;; allocLimit1's shape: main alone with a limit.
(let ([v (begin
           (limit-on! 10240)
           (hcatch (lambda () (alloc-kb cap-kb) 'not-raised)
                   (lambda (e) (list e (near-grace? (counter)) (interrupts-on?)))))])
  (limit-off!)
  (check-equal! "direct, main alone: raised, the counter near the grace, interrupts on"
                (list payload #t #t) v))
(clean! "direct main")

;; A resumer on the direct path: raise-async-self! returns #t in B,
;; and nothing after it writes B's counter.
(let ([x (mk (lambda () (alloc-kb 100000)))])
  (let ([a (in-child-blocked
            (lambda ()
              (limit-on! 10240)
              (let ([v (hcatch (lambda () (whnf x)) (lambda (e) e))])
                (limit-off!)
                v)))])
    (check-equal! "direct resumer: A got it, x frozen"
                  (list payload 'frozen) (list a (thunk-state x))))
  (let ([b (in-child-blocked
            (lambda ()
              (let* ([c0 (counter)]
                     [a0 (allocated)]
                     [v (hcatch (lambda () (whnf x)) (lambda (e) (list 'raised e)))]
                     [a1 (allocated)]
                     [c1 (counter)])
                (list v (interrupts-on?) (get-mask)
                      ;; c1 is c0 minus B's bytes, within 4 KiB.
                      (< (abs (- c1 (- c0 (- a1 a0)))) 4096)))))])
    (check-equal! "direct resumer: B gets x's value, interrupts on, mask 0, its counter"
                  (list 100000 #t 0 #t) b)))
(set-scheduler-quantum! 0)
(clean! "direct resumer")

;;; setOtherThreadAllocationCounter#: checked only while the thread
;;; runs

(let* ([m (prim:newMVar^)]
       [got #f]
       [b (spawn (lambda ()
                   (prim:takeMVar^ m)
                   (set! got (hcatch (lambda () (alloc-kb cap-kb) 'not-raised)
                                     (lambda (e) (limit-off!) e)))))])
  (prim:yield^)
  (check-equal! "other: B blocked" status-blocked-on-mvar (thread-status b))
  (prim:setOtherThreadAllocationCounter^ -1 b)
  (rts:rts_enableThreadAllocationLimit b)
  (check-equal! "other: the raw counter" -1 (rts:stg_getOtherThreadAllocationCounterzh b))
  (let loop ([i 0])
    (when (< i 10)
      (prim:yield^)
      (alloc-kb 100)
      (loop (+ i 1))))
  (check-equal! "other: blocked, nothing pending" (list status-blocked-on-mvar '())
                (list (thread-status b) (thread-pending b)))
  (prim:putMVar^ m 0)
  (check! "other: join" (join!))
  (check-equal! "other: raised once it ran" payload got))
(clean! "other")

;;; Fairness: a thread over its limit each slice, catching and
;;; looping, does not keep the CPU: at each slice's end the entry is
;;; queued and the thread switched out

(set-scheduler-quantum! 2000000)
(prim:yield^)
(let* ([b-turns 0]
       [a-done? #f]
       [seen-by-a '()])
  ;; A: 40 rounds of an allocation caught, noting B's turns.
  (spawn (lambda ()
           (limit-on! 10240)
           (let rounds ([i 0])
             (when (< i 40)
               (hcatch (lambda () (alloc-kb cap-kb)) (lambda (e) e))
               (set! seen-by-a (cons b-turns seen-by-a))
               (rounds (+ i 1))))
           (limit-off!)
           (set! a-done? #t)))
  ;; B: counts its turns until A is done (at most 10^8).
  (spawn (lambda ()
           (let spin ([i 0])
             (when (and (not a-done?) (< i 100000000))
               (set! b-turns (+ b-turns 1))
               (spin (+ i 1))))))
  (check! "fairness: join" (join!))
  ;; The rounds after which B had run more.
  (let ([ran (let loop ([xs (reverse seen-by-a)] [prev 0] [n 0])
               (if (null? xs)
                   n
                   (loop (cdr xs) (car xs) (if (> (car xs) prev) (+ n 1) n))))])
    (check! (format "fairness: B ran between A's rounds (~a of 40)" ran)
            (>= ran 20))))
(set-scheduler-quantum! 0)
(clean! "fairness")

;;; The end

(set-alloc-limit-flags! 1 0)
(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no Chez error in a forked thread" '() child-errors)
