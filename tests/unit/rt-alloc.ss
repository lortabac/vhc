;;; Tests for the allocation limit in (vhc runtime sched) (Note [The
;;; allocation limit]): the check at the timer's expiries and at
;;; restore-mask! to 0, the grace, kill and the flags, masks,
;;; atomically#, a resumer, fairness, the check after a collection
;;; (D294). GHC's allocLimit1-3 shapes. An rt- test: make test runs
;;; it against both variants (the limit works in both).
;;;
;;; This file's thread is the main thread, which never has a limit:
;;; every limited loop runs in a forked thread. Every loop that
;;; allocates stops at a cap (1 GB), so a broken check fails a test
;;; instead of hanging or eating the memory. Main waits with join!
;;; (it yields, so with quantum 0 a child's slices are 1000 ticks) or
;;; on an MVar (long slices). The file restores the flags, the
;;; quantum, the collect-request-handler and base-exception-handler.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime sched)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime mvar)
        (vhc runtime thunk)
        (vhc runtime thread)
        (only (vhc runtime rts) rts:setAllocLimitKill)
        (only (vhc runtime stm) prim:atomically^)
        (only (vhc runtime gc) gc-request-handler rts:performGC rts:performMajorGC)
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
                       ;; The limit off in the handler: else the
                       ;; check at its unmask can raise again, out of
                       ;; the catch#, if the grace is used up by then.
                       (lambda (e) (limit-off!) e))])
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

;; Allocates, 10 KiB at a time, until an AllocationLimitExceeded is
;; queued, or the cap. So the counter is about the grace after it.
(define (alloc-until-entry)
  (let loop ([i 0])
    (when (and (null? (alloc-entries (current-thread))) (< i cap-kb))
      (alloc-kb 10)
      (loop (+ i 10)))))

;; Under mask_: allocate until one entry is queued, then (before-end),
;; then the mask ends. Gives (notes after? committed e).
(define (alloc-in-tx-masked before-end)
  (let* ([notes #f]
         [after? #f]
         [r (alloc-in-tx (lambda ()
                           (mask2 (lambda ()
                                    (alloc-until-entry)
                                    (set! notes (length (alloc-entries (current-thread))))
                                    (before-end)))
                           (set! after? #t)
                           'ok))])
    (cons* notes after? r)))

(check-equal! "atomically#, mask_: one entry, raised at its end, aborted"
              (list 1 #f #f payload) (alloc-in-tx-masked void))
(clean! "atomically# mask_")

;; The grace about used up when the mask ends: the handler's own
;; unmask would raise again, out of the catch#, if the handler did
;; not turn the limit off.
(check-equal! "atomically#, mask_, the counter near 0 at its end: still caught"
              (list 1 #f #f payload)
              (alloc-in-tx-masked (lambda () (prim:setThreadAllocationCounter^ 64))))
(clean! "atomically# mask_ near 0")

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

;;; After a collection (D294): gc-request-handler's
;;; bring-check-forward! gives a thread over its limit a check-only
;;; expiry at the next tick. So the overshoot is about one
;;; collect-trip-bytes (8 MiB), not a slice's allocation. Long slices
;;; first (10 s, main blocked): only the handler can raise inside
;;; them.

(define old-collect-handler (collect-request-handler))

;; Runs f with gc-request-handler as the collect-request-handler.
(define (with-gc-handler f)
  (collect-request-handler gc-request-handler)
  (let ([v (f)])
    (collect-request-handler old-collect-handler)
    v))

;; 16 MiB: two trips.
(define two-trips (* 16 1024 1024))

;; Allocates n KiB in 1000-byte bytevectors.
(define (alloc-bv-kb n)
  (let loop ([i 0])
    (when (fx< i n)
      (set! sink (make-bytevector 1000))
      (loop (fx+ i 1))))
  n)

;; In a child, main blocked, with gc-request-handler: the limit on
;; at 10240, then (wrap thunk), where thunk runs (body), all under a
;; catch#. Gives a list of five:
;; - what the catch# handler got, or 'not-raised;
;; - the bytes past the limit when the catch# handler ran (or #f);
;; - the slice ends and the check-only expiries meanwhile (or #f);
;; - what body gave.
(define (over-run wrap body)
  (with-gc-handler
   (lambda ()
     (in-child-blocked
      (lambda ()
        (let* ([notes #f]
               [e0 (real-expiries)]
               [c0 (check-expiry-count)]
               [a0 (allocated)])
          (limit-on! 10240)
          (let* ([r (hcatch (lambda () (wrap (lambda () (set! notes (body))))
                              'not-raised)
                            (lambda (e)
                              (let ([v (list e (- (allocated) a0 10240))])
                                (limit-off!)
                                v)))])
            (limit-off!)
            (if (pair? r)
                (list (car r) (cadr r) (- (real-expiries) e0)
                      (- (check-expiry-count) c0) notes)
                (list r #f #f #f notes)))))))))

(set-scheduler-quantum! long-quantum)

;; Unmasked: raised at a check-only expiry, no slice end.
(let ([r (over-run (lambda (f) (f)) (lambda () (alloc-kb 64000)))])
  (check-equal! "handler: raised, no slice end, one check"
                (list payload 0 1) (list (car r) (caddr r) (cadddr r)))
  (check! (format "handler: at most two trips over (~a)" (cadr r))
          (and (cadr r) (<= (cadr r) two-trips))))
(clean! "handler")

;; Masked: the check queues it, raised at the unmask.
(let ([r (over-run mask2
                   (lambda ()
                     (alloc-kb 64000)
                     (list (length (alloc-entries (current-thread))) (real-expiries))))])
  (check-equal! "handler, mask 2: one entry inside, raised at the unmask"
                (list payload 1) (list (car r) (and (list-ref r 4) (car (list-ref r 4)))))
  (check-equal! "handler, mask 2: no slice end" 0 (caddr r)))
(clean! "handler mask")

;; Inside atomically# at mask 0: raised there, the transaction
;; aborted (D290).
(let* ([committed #f]
       [r (over-run (lambda (f) (set! committed (prim:atomically^ (lambda (s) (f)))))
                    (lambda () (alloc-kb 64000) 'ok))])
  (check-equal! "handler, atomically#: raised inside, aborted, no slice end"
                (list payload #f 0) (list (car r) committed (caddr r)))
  (check! (format "handler, atomically#: at most two trips over (~a)" (cadr r))
          (and (cadr r) (<= (cadr r) two-trips))))
(clean! "handler atomically#")

;; No limit: no check-only expiry, however many collections.
(let ([r (with-gc-handler
          (lambda ()
            (in-child-blocked
             (lambda ()
               (let ([c0 (check-expiry-count)] [e0 (real-expiries)])
                 (alloc-kb 64000)
                 (list (- (check-expiry-count) c0) (- (real-expiries) e0)))))))])
  (check-equal! "handler, no limit: no expiry" '(0 0) r))
(clean! "handler no limit")

;;; The guards: the timer is put back. In a window, so nothing ticks
;;; it.

;; The timer after (set-timer n) then (f), in one window. The timer
;; is put back after.
(define (timer-after n f)
  (disable-interrupts)
  (let* ([old (set-timer n)]
         [_ (f)]
         [now (set-timer old)])
    (enable-interrupts)
    now))

(check-equal! "guard: main, no limit" 5000 (timer-after 5000 bring-check-forward!))
(let* ([outcome 'ok]
       [n (timer-after 5000
                       (lambda ()
                         (set-current-thread! #f)
                         (guard (c [else (set! outcome 'error)])
                           (bring-check-forward!))
                         (set-current-thread! me)))])
  (check-equal! "guard: no current thread" '(5000 ok) (list n outcome)))
(check-equal! "guard: the limit off, the counter below 0" 5000
              (timer-after 5000
                           (lambda ()
                             (let ([c (counter)])
                               (prim:setThreadAllocationCounter^ -1)
                               (bring-check-forward!)
                               (prim:setThreadAllocationCounter^ c)))))
(check-equal! "guard: the limit on, the counter at 0" 5000
              (timer-after 5000
                           (lambda ()
                             (let ([c (counter)])
                               (limit-on! 0)
                               (bring-check-forward!)
                               (limit-off!)
                               (prim:setThreadAllocationCounter^ c)))))
;; The limit on and the counter below 0, but the timer at 1 or off.
(define (over-limit-timer n)
  (timer-after n
               (lambda ()
                 (let ([c (counter)])
                   (limit-on! -1)
                   (bring-check-forward!)
                   (limit-off!)
                   (prim:setThreadAllocationCounter^ c)))))
(check-equal! "guard: the timer at 1" 1 (over-limit-timer 1))
(check-equal! "guard: the timer off" 0 (over-limit-timer 0))
(clean! "guards")

;;; The credit itself: the timer at 1, left - 1 more ticks in
;;; slice-left, the slice's ticks, its start and its fork# flag kept.
;;; So the slice keeps its ticks, and its end takes a normal sample.

;; In a window: the timer set to 5000, then bring-check-forward! with
;; the limit on and the counter at -1. Gives the timer after it, the
;; slice state (slice-state) before and after. Puts the timer back;
;; slice-left keeps the credit, so the slice gets 4999 more ticks.
(define (credit-run)
  (disable-interrupts)
  (let* ([c (counter)]
         [old (set-timer 5000)]
         [before (slice-state)])
    (limit-on! -1)
    (bring-check-forward!)
    (limit-off!)
    (prim:setThreadAllocationCounter^ c)
    (let* ([after (slice-state)]
           [now (set-timer old)])
      (enable-interrupts)
      (list now before after))))

;; Checks credit-run's result r: label, and whether slice-left had
;; ticks before (a -K part).
(define (check-credit! label r parts?)
  (let ([now (car r)] [before (cadr r)] [after (caddr r)])
    (check-equal! (string-append label ": the timer at 1") 1 now)
    (check-equal! (string-append label ": 4999 ticks credited")
                  4999 (- (cadr after) (cadr before)))
    (check-equal! (string-append label ": the ticks, the fork# flag, the start kept")
                  (list (car before) (caddr before) (cadddr before))
                  (list (car after) (caddr after) (cadddr after)))
    (check-equal! (string-append label ": slice-left had ticks before")
                  parts? (> (cadr before) 0))))

(check-credit! "credit" (credit-run) #f)
(clean! "credit")

;; With a -K limit the slice is armed in parts (internal variant
;; only): the credit adds to what slice-left holds. A child, so its
;; slice is armed with the limit set. 100000 words: far above the
;; child's stack, far below a long slice's ticks.
(set-stack-limit-words! 100000)
(let ([r (in-child-blocked credit-run)])
  (set-stack-limit-words! 0)
  (check-credit! "credit, -K" r (eq? prims-variant 'internal)))
(clean! "credit -K")

;;; The perform*GC entries don't bring the check forward: they run in
;;; the thread's window (D294). Masked, so a check would queue an
;;; entry and count a check-only expiry.

(let ([r (in-child-blocked
          (lambda ()
            (limit-on! -1)
            (let ([v (mask2
                      (lambda ()
                        (let ([c0 (check-expiry-count)])
                          (rts:performGC)
                          (rts:performMajorGC)
                          (let spin ([i 0]) (when (fx< i 100) (spin (fx+ i 1))))
                          (let ([v (list (- (check-expiry-count) c0)
                                         (length (alloc-entries (current-thread))))])
                            ;; Off before the unmask, whose check would raise.
                            (limit-off!)
                            (thread-pending-set! (current-thread) '())
                            v))))])
              v)))])
  (check-equal! "performGC: no check-only expiry, nothing queued" '(0 0) r))
(clean! "performGC")

;;; After quick-switch! (fork#): the credit works as usual. The next
;;; tick is a check-only expiry (masked: queued), then the slice ends
;;; at the fork's quick-switch-ticks, with no rate sample, and B runs.

(let* ([r (in-child-blocked
           (lambda ()
             (limit-on! -1)
             (mask2
              (lambda ()
                (let* ([b-ran? #f]
                       [r0 (scheduler-tick-rate)]
                       [c0 (check-expiry-count)]
                       [e0 (real-expiries)])
                  (disable-interrupts)
                  (spawn (lambda () (set! b-ran? #t)))
                  (bring-check-forward!)
                  (enable-interrupts)
                  ;; A few ticks: the check.
                  (let spin ([i 0]) (when (fx< i 10) (spin (fx+ i 1))))
                  (let ([at-check (list (- (check-expiry-count) c0)
                                        (- (real-expiries) e0)
                                        (length (alloc-entries (current-thread)))
                                        b-ran?)])
                    ;; Ticks until B ran (the slice's end), at most 10^7.
                    (let wait-for-b ([i 0])
                      (when (and (not b-ran?) (fx< i 10000000))
                        (wait-for-b (fx+ i 1))))
                    (let ([v (list at-check b-ran? (- (real-expiries) e0)
                                   (= r0 (scheduler-tick-rate)))])
                      (limit-off!)
                      ;; The queued entry: dropped with the mask's end below.
                      (thread-pending-set! (current-thread) '())
                      v)))))))])
  (check-equal! "quick-switch!: a check-only expiry first, queued, B not run"
                '(1 0 1 #f) (car r))
  (check-equal! "quick-switch!: then the slice's end, B ran, no rate sample"
                '(#t 1 #t) (cdr r)))
(clean! "quick-switch")

;;; The bound with 20 ms slices and a high tick rate: pairs and
;;; 1000-byte bytevectors, main blocked. Without the handler's check
;;; a slice here allocates 50 MB to 1 GB (D283).

(set-scheduler-quantum! 20000000)
;; Push the tick rate up: bytevectors with collections, no limit.
(with-gc-handler
 (lambda ()
   (in-child-blocked
    (lambda ()
      (let ([e0 (real-expiries)])
        (let loop ([i 0])
          (when (and (< (- (real-expiries) e0) 30) (< i cap-kb))
            (alloc-bv-kb 1000)
            (loop (+ i 1000)))))))))
(for-each
 (lambda (kind body)
   (let ([r (over-run (lambda (f) (f)) body)])
     (check-equal! (format "bound, ~a: raised" kind) payload (car r))
     (check! (format "bound, ~a: at most two trips over (~a)" kind (cadr r))
             (and (cadr r) (<= (cadr r) two-trips)))))
 '("bytevectors" "pairs")
 (list (lambda () (alloc-bv-kb cap-kb)) (lambda () (alloc-kb cap-kb))))
(set-scheduler-quantum! 0)
(clean! "bound")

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
