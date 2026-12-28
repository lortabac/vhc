;;; Tests for resumption: forcing a frozen thunk again (Note
;;; [Resuming] and Note [Freezing] in (vhc runtime thunk), control's
;;; re-raise update). An rt- test: make test runs it against both
;;; variants.
;;;
;;; The cases are spike S10's (spikes/s10-resume/cases.ss, same
;;; numbers), with the real killThread# in place of the spike's hooks.
;;; Not here: 8 and 14 (an MVar op retried, or kept) are rt-async.ss's
;;; 11 and 12; 5b, 13, 15 and 16 are rt-async.ss's too; 12 needs a
;;; hook at update-slow's entry that the runtime does not have.
;;;
;;; Main only forks, waits with bounded yields, kills and checks, as
;;; in rt-async.ss. Children note what they see. Thunk bodies count
;;; their parts (tick!), so "no work done twice" is "every count is
;;; 1". Main never gets an entry.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime sched)
        (vhc runtime async)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime mvar)
        (vhc runtime thunk)
        (vhc runtime thread)
        (only (vhc runtime cont) prim:newPromptTag^ prim:prompt^ prim:control0^))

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

(set-scheduler-quantum! long-quantum)
(prim:yield^)

(define (spawn f) (prim:fork^ (act f)))

(define (hcatch io h) (catch (lambda (s) (io)) (lambda (e s) (h e))))

(define (mask2 io) (prim:maskAsyncExceptions^ (lambda (s) (io))))

(define (mask1 io) (prim:maskUninterruptible^ (lambda (s) (io))))

(define (unmask io) (prim:unmaskAsyncExceptions^ (lambda (s) (io))))

(define (get-mask) (prim:getMaskingState^))

;; A thunk whose code runs (body).
(define (mk body) (make-thunk1 (lambda (t fv1) (body)) 0))

(define (kill t e) (prim:killThread^ t e))

(define (kill-self! e) (kill (current-thread) e))

;; Yields until (pred), at most 20000 times. #f if it never held.
(define (wait-until pred)
  (let loop ([n 0])
    (cond
      [(pred) #t]
      [(= n 20000) #f]
      [else (prim:yield^) (loop (+ n 1))])))

(define (status-is? t s) (lambda () (= (thread-status t) s)))

;; Checks that t gets status s, waiting a bounded time.
(define (check-status! label t s) (check! label (wait-until (status-is? t s))))

;; Forks a thread that runs (io) under catch# and notes the exception
;; under k.
(define (spawn-caught k io) (spawn (lambda () (hcatch io (lambda (e) (note! k e))))))

;; Forces x, then reads the mask.
(define (force-and-mask x) (let ([s (whnf x)]) (list s (get-mask))))

;; Catches what (whnf x) raises: the payload.
(define (payload-of x) (hcatch (lambda () (whnf x)) (lambda (e) e)))

;; All of ts blocked (status 1 or 2).
(define (all-blocked? ts)
  (lambda ()
    (for-all (lambda (t) (memv (thread-status t) (list status-blocked-on-mvar
                                                       status-blocked-on-black-hole)))
             ts)))

;; The counts and the log of tick!, the values of note!. Each in a
;; window: a switch must not cut a hashtable op.
(define counts (make-eq-hashtable))
(define seen (make-eq-hashtable))
(define tick-log '())

(define (tick! s)
  (disable-interrupts)
  (hashtable-update! counts s (lambda (n) (+ n 1)) 0)
  (set! tick-log (cons s tick-log))
  (enable-interrupts))

(define (count-of s) (hashtable-ref counts s 0))

(define (counts-of ss) (map count-of ss))

(define (note! k v)
  (disable-interrupts)
  (hashtable-set! seen k v)
  (enable-interrupts))

(define (seen-of k) (hashtable-ref seen k 'none))

(define (fresh!)
  (hashtable-clear! counts)
  (hashtable-clear! seen)
  (set! tick-log '()))

;; check-clean!, plus every child done, nothing pending on main and
;; interrupts on.
(define (clean! label)
  (check! (string-append label ": join") (join!))
  (check-equal! (string-append label ": nothing pending") '() (thread-pending me))
  (check! (string-append label ": interrupts on") (interrupts-on?))
  (check-clean! label))

;; One fork first: in the portable pass the first fork takes the base
;; continuation of every thread (rt-sched.ss's header).
(check! "first fork: join" (begin (spawn void) (join!)))

;;; Shared setups

;; t1 > t2, frozen by A's self-throw inside t2. t2's rest is (rest2),
;; its value; t1 gives t2's value + 1. Gives t1, t2 and A, once A
;; ended.
(define (frozen-pair label rest2)
  (let* ([t2 (mk (lambda ()
                   (tick! 't2-pre)
                   (kill-self! 'p)
                   (tick! 't2-post)
                   (rest2)))]
         [t1 (mk (lambda ()
                   (tick! 't1-pre)
                   (let ([v (whnf t2)])
                     (tick! 't1-post)
                     (+ v 1))))]
         [a (spawn (lambda ()
                     (note! 'a-r (hcatch (lambda () (whnf t1))
                                         (lambda (e)
                                           (note! 'a-payload e)
                                           (note! 'a-mask-in (get-mask))
                                           'caught)))
                     (note! 'a-mask-after (get-mask))
                     (note! 'a-head (update-list-head))))])
    (check! (string-append label ": A ends") (join!))
    (values t1 t2 a)))

;; Forks A running (body) under catch#, waits until it blocks with
;; status, kills it and waits for it. Gives A.
(define (killed-in label body status)
  (let ([a (spawn (lambda () (hcatch body (lambda (e) (note! 'killed e)))))])
    (check! (string-append label ": A blocks") (wait-until (status-is? a status)))
    (kill a 'kill)
    (check! (string-append label ": A ends") (join!))
    (check-equal! (string-append label ": A killed") 'kill (seen-of 'killed))
    a))

;;; Case 1: two nested thunks frozen with one record

(fresh!)
(let-values ([(t1 t2 a) (frozen-pair "case 1" (lambda () 10))])
  (let ([r (thunk-code t1)])
    (check-equal! "case 1: A's handler, masked, then unmasked; head #f"
                  '(caught p 2 0 #f)
                  (map seen-of '(a-r a-payload a-mask-in a-mask-after a-head)))
    (check-equal! "case 1: one record, not running" '(#t #t #f #f)
                  (list (frozen? r) (eq? r (thunk-code t2)) (frozen-running r)
                        (frozen-waiters r)))
    (check-equal! "case 1: links, dhead, stop" '(#t #f #t #f)
                  (list (eq? (thunk-s1 t2) t1) (thunk-s1 t1) (eq? (frozen-dhead r) t2)
                        (frozen-stop r)))
    (check-equal! "case 1: states" '(frozen frozen) (map thunk-state (list t1 t2)))
    (check-equal! "case 1: counters" '(1 1 0 0)
                  (counts-of '(t1-pre t2-pre t1-post t2-post)))))
(clean! "case 1")

;;; Case 2: B resumes the inner thunk; the outer one gets a fresh
;;; record; then C forces it

(fresh!)
(let-values ([(t1 t2 a) (frozen-pair "case 2" (lambda () 10))])
  (let* ([r (thunk-code t1)]
         [b (spawn (lambda () (note! 'b (whnf t2)) (note! 'b-on (interrupts-on?))))])
    (check! "case 2: B ends" (join!))
    (check-equal! "case 2: B's value, interrupts on" '(10 #t) (map seen-of '(b b-on)))
    (check-equal! "case 2: t2 evaluated" 'evaluated (thunk-state t2))
    (let ([r2 (thunk-code t1)])
      (check-equal! "case 2: t1 re-frozen with a fresh record, the old one retired"
                    '(#t #f retired #t #f #f)
                    (list (frozen? r2) (eq? r2 r) (frozen-running r)
                          (eq? (frozen-dhead r2) t1) (frozen-stop r2)
                          (frozen-running r2)))
      ;; A thunk with a retired record as code is an invariant break.
      (let ([x (mk (lambda () 0))])
        (thunk-code-set! x r)
        (check! "case 2: a retired record in code: a Chez error"
                (chez-error? (lambda () (whnf x))))
        (check! "case 2: a retired record in code: interrupts on" (interrupts-on?))))
    (let ([c (spawn (lambda () (note! 'c (whnf t1))))])
      (check! "case 2: C ends" (join!))
      (check-equal! "case 2: C's value" 11 (seen-of 'c))
      ;; Without the fresh record, t2's rest would run twice.
      (check-equal! "case 2: counters" '(1 1 1 1)
                    (counts-of '(t1-pre t2-pre t2-post t1-post))))))
(clean! "case 2")

;;; Case 3: C forces the resumed thunk: it waits, then gets the value

(fresh!)
(let ([m (prim:newMVar^)])
  (let-values ([(t1 t2 a) (frozen-pair "case 3" (lambda () (prim:takeMVar^ m)))])
    (let ([b (spawn (lambda () (note! 'b (whnf t2))))])
      (check-status! "case 3: B blocks in the take" b status-blocked-on-mvar)
      (let ([code (thunk-code t2)])
        (check-equal! "case 3: t2 resumed by B, its record running" '(resumed #t #t)
                      (list (thunk-state t2) (eq? (resumed-owner code) b)
                            (eq? (frozen-running (resumed-rec code)) b))))
      (let ([c (spawn (lambda () (note! 'c (whnf t2))))])
        (check-status! "case 3: C waits" c status-blocked-on-black-hole)
        (check-equal! "case 3: C on the record's queue" 1
                      (blackhole-waiters-length
                       (frozen-waiters (resumed-rec (thunk-code t2)))))
        (prim:putMVar^ m 20)
        (check! "case 3: B and C end" (join!))
        (check-equal! "case 3: values" '(20 20) (map seen-of '(b c)))
        (let ([d (spawn (lambda () (note! 'd (whnf t1))))])
          (check! "case 3: D ends" (join!))
          (check-equal! "case 3: D's value" 21 (seen-of 'd)))
        (check-equal! "case 3: counters" '(1 1 1 1)
                      (counts-of '(t1-pre t2-pre t2-post t1-post)))))))
(clean! "case 3")

;;; Case 4: C forces the outer thunk and D the resumed one while B runs
;;; the record: both wait for the retire

(fresh!)
(let ([m (prim:newMVar^)])
  (let-values ([(t1 t2 a) (frozen-pair "case 4" (lambda () (prim:takeMVar^ m)))])
    (let ([b (spawn (lambda () (note! 'b (whnf t2))))])
      (check-status! "case 4: B blocks in the take" b status-blocked-on-mvar)
      (let* ([c (spawn (lambda () (note! 'c (whnf t1))))]
             [d (spawn (lambda () (note! 'd (whnf t2))))])
        (check! "case 4: C and D wait"
                (wait-until (lambda ()
                              (and ((status-is? c status-blocked-on-black-hole))
                                   ((status-is? d status-blocked-on-black-hole))))))
        (let ([code (thunk-code t1)])
          (check-equal! "case 4: t1 frozen, its record run by B, two waiters" '(#t #t 2)
                        (list (frozen? code) (eq? (frozen-running code) b)
                              (blackhole-waiters-length (frozen-waiters code)))))
        (prim:putMVar^ m 20)
        (check! "case 4: all end" (join!))
        (check-equal! "case 4: values" '(20 21 20) (map seen-of '(b c d)))
        (check-equal! "case 4: counters" '(1 1 1 1)
                      (counts-of '(t1-pre t2-pre t2-post t1-post)))))))
(clean! "case 4")

;;; Case 4b: the resumed thunk is the outermost of its run, so its
;;; update retires the record with no re-freeze. C and D wait on the
;;; record's queue; C is killed there.

(fresh!)
(let ([m (prim:newMVar^)])
  (let-values ([(t1 t2 a) (frozen-pair "case 4b" (lambda () (prim:takeMVar^ m)))])
    (let* ([rec (thunk-code t1)]
           [b (spawn (lambda () (note! 'b (whnf t1))))])
      (check-status! "case 4b: B blocks in the take" b status-blocked-on-mvar)
      (let* ([c (spawn-caught 'c (lambda () (note! 'c-value (whnf t1))))]
             [d (spawn (lambda () (note! 'd (whnf t1))))]
             [q (frozen-waiters rec)])
        (check-status! "case 4b: C waits" c status-blocked-on-black-hole)
        (check-status! "case 4b: D waits" d status-blocked-on-black-hole)
        (check-equal! "case 4b: t1 resumed by B, two on the queue" '(resumed #t 2)
                      (list (thunk-state t1) (eq? (frozen-running rec) b)
                            (blackhole-waiters-length q)))
        ;; Killed while it waits: off the queue (T03's hook), handler run.
        (kill c 'kill)
        (check! "case 4b: C's handler runs"
                (wait-until (lambda () (eq? (seen-of 'c) 'kill))))
        (check-equal! "case 4b: one left on the queue" 1 (blackhole-waiters-length q))
        (prim:putMVar^ m 20)
        (check! "case 4b: all end" (join!))
        (check-equal! "case 4b: values, C never got one" '(21 21 kill none)
                      (map seen-of '(b d c c-value)))
        (check-equal! "case 4b: the record retired, the queue empty" '(retired 0)
                      (list (frozen-running rec) (blackhole-waiters-length q)))
        (check-equal! "case 4b: C finished, D too" (list status-finished status-finished)
                      (list (thread-status c) (thread-status d)))
        (check-equal! "case 4b: counters" '(1 1 1 1)
                      (counts-of '(t1-pre t2-pre t2-post t1-post)))))))
(clean! "case 4b")

;;; Case 7: the inner thunks belong to the resumer of the outer one

(fresh!)
(let ([m (prim:newMVar^)])
  (let-values ([(t1 t2 a) (frozen-pair "case 7" (lambda () (prim:takeMVar^ m)))])
    (let ([b (spawn (lambda () (note! 'b (whnf t1))))])
      (check-status! "case 7: B blocks in the take" b status-blocked-on-mvar)
      (let ([c (spawn (lambda () (note! 'c (whnf t2))))])
        (check-status! "case 7: C waits" c status-blocked-on-black-hole)
        (let ([code (thunk-code t2)])
          (check-equal! "case 7: t2 is B's, C waits on a blackhole" '(evaluating #t #t)
                        (list (thunk-state t2) (blackhole-waiters? code)
                              (eq? (blackhole-owner (blackhole-waiters-blackhole code))
                                   b))))
        (prim:putMVar^ m 20)
        (check! "case 7: B and C end" (join!))
        (check-equal! "case 7: values" '(21 20) (map seen-of '(b c)))
        (check-equal! "case 7: counters" '(1 1 1 1)
                      (counts-of '(t1-pre t2-pre t2-post t1-post)))))))
(clean! "case 7")

;;; Case 5a: a handler's tail inside the region, then a raise after
;;; the resume

(fresh!)
(let* ([m (prim:newMVar^)]
       [t (mk (lambda ()
                (hcatch (lambda () (prim:raise^ 'p1))
                        (lambda (e)
                          (tick! 'h-pre)
                          (kill-self! 'pk)
                          (tick! 'h-post)
                          1))
                (tick! 't-post)
                (note! 't-mask (get-mask))
                (prim:takeMVar^ m)
                (prim:raise^ 'p2)))]
       [t1 (mk (lambda ()
                 (tick! 't1-pre)
                 (let ([v (whnf t)])
                   (tick! 't1-post)
                   v)))]
       [a (spawn (lambda () (hcatch (lambda () (whnf t1)) (lambda (e) (note! 'a e)))))])
  (check! "case 5a: A ends" (join!))
  ;; A sentinel: a landing that wrote the old thread would change it.
  (thread-mask-set! a 1)
  (let ([b (spawn (lambda ()
                    (hcatch (lambda () (mask2 (lambda () (whnf t))))
                            (lambda (e) (note! 'b e) (note! 'b-mask (get-mask))))))])
    (check-status! "case 5a: B blocks in the take" b status-blocked-on-mvar)
    (let ([c (spawn-caught 'c (lambda () (whnf t1)))])
      (check-status! "case 5a: C waits" c status-blocked-on-black-hole)
      (prim:putMVar^ m 0)
      (check! "case 5a: B and C end" (join!))
      (check-equal! "case 5a: A's frame got the self-throw" 'pk (seen-of 'a))
      ;; The handler's end restored the mask saved in A (0), on B.
      (check-equal! "case 5a: the tail's mask in B; A's untouched" '(0 1)
                    (list (seen-of 't-mask) (thread-mask a)))
      (check-equal! "case 5a: the raise lands in B's frame, masked" '(p2 2)
                    (map seen-of '(b b-mask)))
      (check-equal! "case 5a: C gets the re-raise" 'p2 (seen-of 'c))
      (check-equal! "case 5a: states" '(unevaluated unevaluated)
                    (map thunk-state (list t t1)))
      (check-equal! "case 5a: counters" '(1 1 1 1 0)
                    (counts-of '(h-pre h-post t-post t1-pre t1-post))))))
(clean! "case 5a")

;;; Case 6: the mask across a resume (D278 (5)), and an unmask inside
;;; the region with an entry pending

;; x reads the mask after a take; y has a mask_ inside.
(define (mask-x m) (mk (lambda () (prim:takeMVar^ m) (get-mask))))

(define (mask-y m)
  (mk (lambda ()
        (let* ([s0 (mask2 (lambda () (prim:takeMVar^ m) (get-mask)))]
               [s1 (get-mask)])
          (cons s0 s1)))))

;; A runs (a-body x) and is killed in the take; then the MVar is full
;; and B runs (b-body x). Gives B's value.
(define (mask-row label make a-body b-body)
  (fresh!)
  (let* ([m (prim:newMVar^)]
         [x (make m)])
    (killed-in label (lambda () (a-body x)) status-blocked-on-mvar)
    (prim:putMVar^ m 0)
    (spawn (lambda () (note! 'row (b-body x))))
    (check! (string-append label ": B ends") (join!))
    (seen-of 'row)))

(check-equal! "case 6 A0-B2" '(2 2 0)
              (mask-row "case 6 A0-B2" mask-x
                        (lambda (x) (whnf x))
                        (lambda (x)
                          (let ([r (mask2 (lambda () (force-and-mask x)))])
                            (append r (list (get-mask)))))))
(check-equal! "case 6 A2-B0" '(0 0)
              (mask-row "case 6 A2-B0" mask-x
                        (lambda (x) (mask2 (lambda () (whnf x))))
                        (lambda (x) (force-and-mask x))))
;; y's mask_ was entered in A at 0: its end writes 0 on B.
(check-equal! "case 6 A0m-B1" '((1 . 0) 0 0)
              (mask-row "case 6 A0m-B1" mask-y
                        (lambda (y) (whnf y))
                        (lambda (y)
                          (let ([r (mask1 (lambda () (force-and-mask y)))])
                            (append r (list (get-mask)))))))
(check-equal! "case 6 A0m-B0" '((0 . 0) 0)
              (mask-row "case 6 A0m-B0" mask-y
                        (lambda (y) (whnf y))
                        (lambda (y) (force-and-mask y))))
(clean! "case 6 rows")

;; The end of y's mask_ (restore-mask! 0) is a safe point: B's entry
;; is delivered inside the region. y is frozen again (the run rule),
;; and E finishes it without a second take.
(fresh!)
(let* ([m (prim:newMVar^)]
       [y (mask-y m)])
  (killed-in "case 6 unmask" (lambda () (whnf y)) status-blocked-on-mvar)
  (prim:putMVar^ m 0)
  (let ([b (spawn (lambda ()
                    (hcatch (lambda ()
                              (mask2 (lambda ()
                                       (queue-throwto! (current-thread) #f 'late "late")
                                       (note! 'b-r (whnf y)))))
                            (lambda (e) (note! 'b e)))))])
    (check! "case 6 unmask: B ends" (join!))
    (check-equal! "case 6 unmask: delivered inside the region" '(late none frozen)
                  (list (seen-of 'b) (seen-of 'b-r) (thunk-state y)))
    (let ([e (spawn (lambda () (note! 'e (whnf y))))])
      (check! "case 6 unmask: E ends" (join!))
      (check-equal! "case 6 unmask: E's value, the MVar empty" '((2 . 0) (0 0))
                    (list (seen-of 'e)
                          (call-with-values (lambda () (prim:tryTakeMVar^ m)) list))))))
(clean! "case 6 unmask")

;; The delivery keeps y's mask frame in the record (D302), and B's
;; resume puts a copy on B's list: inside, B sees its own frames and
;; the copy. z notes the frame count after the take.
(fresh!)
(let* ([m (prim:newMVar^)]
       [y (mask-y m)])
  (killed-in "case 6 frames" (lambda () (whnf y)) status-blocked-on-mvar)
  (let ([fs (frozen-frames (thunk-code y))])
    (check-equal! "case 6 frames: the record keeps y's mask frame, saved 0"
                  '((#t 0))
                  (map (lambda (f) (list (mask-frame? f) (handler-frame-mask f))) fs)))
  (prim:putMVar^ m 0)
  (spawn (lambda () (note! 'b (whnf y))))
  (check! "case 6 frames: B ends" (join!))
  (check-equal! "case 6 frames: B's value" '(0 . 0) (seen-of 'b)))

(define (mask-z m)
  (mk (lambda ()
        (mask2 (lambda ()
                 (prim:takeMVar^ m)
                 (length (thread-handlers (current-thread))))))))

(check-equal! "case 6 frames: under mask1, B's frame and the copy" '(2 0)
              (mask-row "case 6 frames B1" mask-z
                        (lambda (z) (whnf z))
                        (lambda (z)
                          (list (mask1 (lambda () (whnf z)))
                                (length (thread-handlers (current-thread)))))))
(check-equal! "case 6 frames: at 0, the copy only" '(1 0)
              (mask-row "case 6 frames B0" mask-z
                        (lambda (z) (whnf z))
                        (lambda (z)
                          (list (whnf z) (length (thread-handlers (current-thread)))))))
(clean! "case 6 frames")

;; A prompt# and a mask_ inside the thunk, A killed in the take at 0,
;; B forces it under uninterruptibleMask_: the prompt frame and the
;; mask frame come back as copies. The run runs at B's mask (1); the
;; mask_'s exit writes A's 0 on B (D278 (5)).
(define (metacont-length) (length (thread-metacont (current-thread))))

(define (prompt-mask-x m)
  (let ([tag (prim:newPromptTag^)])
    (mk (lambda ()
          (prim:prompt^
           tag
           (lambda (s)
             (mask2 (lambda ()
                      (prim:takeMVar^ m)
                      (list (get-mask) (metacont-length))))))))))

(check-equal! "case 6 prompt+mask" '((1 1) 0 0 0)
              (mask-row "case 6 prompt+mask" prompt-mask-x
                        (lambda (x) (whnf x))
                        (lambda (x)
                          (let ([r (mask1 (lambda ()
                                            (let ([v (whnf x)]) (list v (get-mask)))))])
                            (append r (list (get-mask) (metacont-length)))))))
(clean! "case 6 prompt+mask")

;;; Case 9: T3279's steps

;; u's handler throws to its own thread (delivered at once, masked or
;; not); main's catch# takes it, and u and f are frozen at point X. A
;; masked child resumes f and is killed at u's unmask, inside the
;; region: it dies with no frame, f is frozen again. Main forces f:
;; 2, unmasked.
(fresh!)
(let* ([u (mk (lambda ()
                (hcatch (lambda () (prim:raise^ 'foo))
                        (lambda (e)
                          (tick! 'h-pre)
                          (kill-self! e)
                          ;; point X
                          (tick! 'h-post)
                          (unmask (lambda () 1))))))]
       [f (mk (lambda ()
                (tick! 'f-pre)
                (let ([v (whnf u)])
                  (tick! 'f-post)
                  (+ 1 v))))]
       [m (spawn (lambda ()
                   (note! 'first (hcatch (lambda () (whnf f)) (lambda (e) 0)))
                   (let ([child (mask2 (lambda ()
                                         (spawn (lambda ()
                                                  (whnf f)
                                                  (note! 'child-done #t)))))])
                     (note! 'child child)
                     (note! 'kill (kill child 'kill))
                     (prim:yield^)
                     (note! 'f (whnf f))
                     (note! 'mask (get-mask)))))])
  (check! "case 9: join" (join!))
  (let ([child (seen-of 'child)])
    (check-equal! "case 9: 0, then 2" '(0 2) (map seen-of '(first f)))
    (check-equal! "case 9: the child died at the unmask" (list status-died 'none 0)
                  (list (thread-status child) (seen-of 'child-done) (seen-of 'kill)))
    (check-equal! "case 9: unmasked at the end" 0 (seen-of 'mask))
    (check-equal! "case 9: counters" '(1 1 1 1)
                  (counts-of '(h-pre h-post f-pre f-post)))))
(clean! "case 9")

;;; Case 10: a delivery at the timer's marked spot, resumed by another
;;; thread (T02b's review, finding 2)

;; t's loop queues an entry to its own thread and sets the timer: the
;; expiry delivers it at the marked spot (safe point v). B forces t:
;; the K taken in the timer handler goes on in B, and the loop ends
;; there.
(fresh!)
(let* ([n 1000]
       [k 300]
       [t (mk (lambda ()
                (let loop ([i 0] [sum 0])
                  (if (= i n)
                      sum
                      (begin
                        (tick! 'iter)
                        (when (= i k)
                          (queue-throwto! (current-thread) #f 'tick "tick")
                          (set-timer 1))
                        (loop (+ i 1) (+ sum i)))))))]
       [a (spawn (lambda () (hcatch (lambda () (whnf t)) (lambda (e) (note! 'a e)))))])
  (check! "case 10: A ends" (join!))
  (let ([iters (count-of 'iter)])
    (check-equal! "case 10: delivered in the loop" '(tick frozen #t)
                  (list (seen-of 'a) (thunk-state t) (< k iters n))))
  (let ([b (spawn (lambda ()
                    (note! 'b (whnf t))
                    (note! 'b-on (interrupts-on?))
                    (note! 'b-queue (run-queue-length))))])
    (check! "case 10: B ends" (join!))
    (check-equal! "case 10: the loop ends in B" (list (quotient (* n (- n 1)) 2) n)
                  (list (seen-of 'b) (count-of 'iter)))
    ;; The run queue holds main only: A is not in it twice.
    (check-equal! "case 10: interrupts on in B; A finished, queued once"
                  (list #t status-finished 1)
                  (list (seen-of 'b-on) (thread-status a) (seen-of 'b-queue)))))
(clean! "case 10")

;;; Case 11: a delivery inside a resumed region (the run rule; GHC's
;;; nested.hs)

;; A is killed in r's take inside t1. B forces b1, which forces r: B
;; resumes A's record and is killed in the take again. Two records:
;; r and t1 go on in B's K, b1 goes on in B's kf. order: CD or DC (C
;; forces t1 and D forces b1 after B's kill, in that order), or W (C
;; forces t1 while B runs the record: it waits, then D).
(define (case-11 label order)
  (fresh!)
  (let* ([m (prim:newMVar^)]
         [r (mk (lambda ()
                  (tick! 'r-pre)
                  (let ([v (prim:takeMVar^ m)])
                    (tick! 'r-post)
                    v)))]
         [t1 (mk (lambda ()
                   (tick! 't1-pre)
                   (let ([v (whnf r)])
                     (tick! 't1-post)
                     (note! 't1-post-by (current-thread))
                     (+ v 1))))]
         [b1 (mk (lambda ()
                   (tick! 'b1-pre)
                   (let ([v (whnf r)])
                     (tick! 'b1-post)
                     (+ v 10))))])
    (killed-in label (lambda () (whnf t1)) status-blocked-on-mvar)
    (let* ([big-r (thunk-code t1)]
           [b (spawn-caught 'b (lambda () (whnf b1)))])
      (check-status! (string-append label ": B blocks") b status-blocked-on-mvar)
      (let ([w (and (eq? order 'W) (spawn (lambda () (note! 'c (whnf t1)))))])
        (when w
          (check! (string-append label ": W waits")
                  (wait-until (status-is? w status-blocked-on-black-hole))))
        (kill b 'kill)
        (check! (string-append label ": B ends")
                (wait-until (lambda () (not (eq? (seen-of 'b) 'none)))))
        ;; W wakes at the retire and resumes the new top record at
        ;; once: it blocks in the take again.
        (when w
          (check-status! (string-append label ": W resumes the top record")
                         w status-blocked-on-mvar))
        (let* ([code (thunk-code t1)]
               [top (if w (resumed-rec code) code)]
               [rb (thunk-code b1)])
          (check-equal! (string-append label ": two records, the old one retired")
                        (list 'kill #t (or w #f) #t #f #t #t #f 'retired)
                        (list (seen-of 'b)
                              (if w (eq? (resumed-owner code) w) (frozen? code))
                              (frozen-running top)
                              (frozen? rb) (frozen-running rb)
                              (eq? (frozen-dhead rb) b1)
                              (eq? (frozen-dhead top) r)
                              (frozen-stop top)
                              (frozen-running big-r))))
        (let* ([fc (lambda () (spawn (lambda () (note! 'c (whnf t1)))))]
               [fd (lambda () (spawn (lambda () (note! 'd (whnf b1)))))]
               [ts (case order
                     [(CD) (let* ([x (fc)] [y (fd)]) (list x y))]
                     [(DC) (let* ([y (fd)] [x (fc)]) (list x y))]
                     [else (list w (fd))])])
          (check! (string-append label ": C and D block") (wait-until (all-blocked? ts)))
          (prim:putMVar^ m 5)
          (check! (string-append label ": C and D end") (join!))
          (check-equal! (string-append label ": values") '(6 15) (map seen-of '(c d)))
          ;; t1's rest runs in C, never in D: D must not run A's frames.
          (check! (string-append label ": t1's rest in C")
                  (eq? (seen-of 't1-post-by) (car ts)))
          (check-equal! (string-append label ": log")
                        (if (eq? order 'DC)
                            '(t1-pre r-pre b1-pre r-post b1-post t1-post)
                            '(t1-pre r-pre b1-pre r-post t1-post b1-post))
                        (reverse tick-log))
          (check-equal! (string-append label ": counters") '(1 1 1 1 1 1)
                        (counts-of '(r-pre r-post t1-pre t1-post b1-pre b1-post))))))))

(case-11 "case 11 CD" 'CD)
(case-11 "case 11 DC" 'DC)
(case-11 "case 11 W" 'W)
(clean! "case 11")

;; The same with a mask frame or a prompt frame pushed inside t1
;; (D302). B's resume runs only r, so t1's frame is never put on B; the
;; run rule must keep it in the new record (from A's record), and C's
;; resume of t1 puts it back. order: CD, or W (C waits while B runs).
(define (case-11-frame label kind order)
  (fresh!)
  (set! child-errors '())
  (let* ([m (prim:newMVar^)]
         [tag (prim:newPromptTag^)]
         [r (mk (lambda () (prim:takeMVar^ m)))]
         [inside (lambda (io)
                   (if (eq? kind 'mask)
                       (mask2 io)
                       (prim:prompt^ tag (lambda (s) (io)))))]
         [t1 (mk (lambda ()
                   (let ([v (inside (lambda () (whnf r)))])
                     (tick! 't1-post)
                     (note! 't1-post-by (current-thread))
                     (+ v 1))))]
         [b1 (mk (lambda () (+ (whnf r) 10)))]
         [frames-of (lambda ()
                      (let ([rec (thunk-code t1)])
                        (if (eq? kind 'mask)
                            (length (frozen-frames rec))
                            (length (frozen-metacont rec)))))])
    (killed-in label (lambda () (whnf t1)) status-blocked-on-mvar)
    (let* ([before (frames-of)]
           [b (spawn-caught 'b (lambda () (whnf b1)))])
      (check-status! (string-append label ": B blocks") b status-blocked-on-mvar)
      (let ([w (and (eq? order 'W) (spawn (lambda () (note! 'c (whnf t1)))))])
        (when w
          (check! (string-append label ": W waits")
                  (wait-until (status-is? w status-blocked-on-black-hole))))
        (kill b 'kill)
        (check! (string-append label ": B ends")
                (wait-until (lambda () (not (eq? (seen-of 'b) 'none)))))
        (when w
          (check-status! (string-append label ": W resumes the top record")
                         w status-blocked-on-mvar))
        (unless w
          (check-equal! (string-append label ": the record's frames before and after B")
                        '(1 1) (list before (frames-of))))
        (let* ([c (or w (spawn (lambda () (note! 'c (whnf t1)))))]
               [d (spawn (lambda () (note! 'd (whnf b1))))])
          (check! (string-append label ": C and D block")
                  (wait-until (all-blocked? (list c d))))
          (prim:putMVar^ m 5)
          (check! (string-append label ": C and D end") (join!))
          (check-equal! (string-append label ": no Chez error") '() child-errors)
          (check-equal! (string-append label ": values, t1's rest once") '(6 15 1)
                        (list (seen-of 'c) (seen-of 'd) (count-of 't1-post)))
          (check! (string-append label ": t1's rest in C")
                  (eq? (seen-of 't1-post-by) c)))))))

(case-11-frame "case 11 mask frame CD" 'mask 'CD)
(case-11-frame "case 11 mask frame W" 'mask 'W)
(case-11-frame "case 11 prompt frame CD" 'prompt 'CD)
(case-11-frame "case 11 prompt frame W" 'prompt 'W)
(clean! "case 11 frames")

;; The run's own segment has frames too: r pushes one inside, and so
;; does t1 (the review's X and Y). Two segments with frames in C's run:
;; the old one cut to t1's frames, spliced first, each by its own
;; counts. X: r's mask frame saved 1, t1's saved 0; after r returns C
;; reads 1 in t1. Y: the depths read in r. Gives nothing: it checks.
(define (case-11-two-segments label make-r make-t1 expect-record expect-in)
  (fresh!)
  (set! child-errors '())
  (let* ([m (prim:newMVar^)]
         [r (make-r m)]
         [t1 (make-t1 r)]
         [b1 (mk (lambda () (+ (whnf r) 10)))])
    (killed-in label (lambda () (whnf t1)) status-blocked-on-mvar)
    (let ([b (spawn-caught 'b (lambda () (whnf b1)))])
      (check-status! (string-append label ": B blocks") b status-blocked-on-mvar)
      (kill b 'kill)
      (check! (string-append label ": B ends")
              (wait-until (lambda () (not (eq? (seen-of 'b) 'none))))))
    (let ([rec (thunk-code t1)])
      (check-equal! (string-append label ": the record's prompt, mask frames")
                    expect-record
                    (list (length (frozen-metacont rec)) (length (frozen-frames rec)))))
    (let* ([c (spawn (lambda ()
                       (note! 'c (whnf t1))
                       (note! 'c-after (list (get-mask)
                                             (length (thread-handlers (current-thread)))
                                             (metacont-length)))))]
           [d (spawn (lambda () (note! 'd (whnf b1))))])
      (check! (string-append label ": C and D block")
              (wait-until (all-blocked? (list c d))))
      (prim:putMVar^ m 5)
      (check! (string-append label ": C and D end") (join!))
      (check-equal! (string-append label ": no Chez error") '() child-errors)
      (check-equal! (string-append label ": values") '(6 15) (map seen-of '(c d)))
      (check-equal! (string-append label ": seen inside, by C") expect-in (seen-of 'in))
      (check-equal! (string-append label ": C's lists after") '(0 0 0)
                    (seen-of 'c-after)))))

(case-11-two-segments
 "case 11 X: a mask frame in r and in t1"
 (lambda (m) (mk (lambda () (mask2 (lambda () (prim:takeMVar^ m))))))
 (lambda (r)
   (mk (lambda ()
         (mask1 (lambda ()
                  (let ([v (whnf r)])
                    (note! 'in (list (get-mask)
                                     (length (thread-handlers (current-thread)))))
                    (+ v 1)))))))
 '(0 2) '(1 1))
(case-11-two-segments
 "case 11 Y: a prompt frame in r and in t1"
 (lambda (m)
   (let ([tag (prim:newPromptTag^)])
     (mk (lambda ()
           (prim:prompt^ tag
                         (lambda (s)
                           (let ([v (prim:takeMVar^ m)])
                             (note! 'in (map prompt-frame-mdepth
                                             (thread-metacont (current-thread))))
                             v)))))))
 (lambda (r)
   (let ([tag (prim:newPromptTag^)])
     (mk (lambda () (+ 1 (prim:prompt^ tag (lambda (s) (whnf r))))))))
 '(2 0) '(2 1))
(clean! "case 11 two segments")

;; control0# inside a resumed region: the copies' hdepth (dh, base-h)
;; must match the forcer's list. f gives the handler count after the
;; capture and the mask (rule 1). B forces x at 0 (the review's P and
;; Q).
(define (resumed-capture label make-x)
  (fresh!)
  (set! child-errors '())
  (let* ([m (prim:newMVar^)]
         [x (make-x m)])
    (killed-in label (lambda () (whnf x)) status-blocked-on-mvar)
    (prim:putMVar^ m 0)
    (spawn (lambda ()
             (note! 'b (whnf x))
             (note! 'b-after (list (length (thread-handlers (current-thread))) (get-mask)
                                   (metacont-length)))))
    (check! (string-append label ": B ends") (join!))
    (check-equal! (string-append label ": no Chez error") '() child-errors)
    (list (seen-of 'b) (seen-of 'b-after))))

(define (capture-here tag)
  (prim:control0^ tag (lambda (k s)
                        (list (length (thread-handlers (current-thread))) (get-mask)))))

(check-equal! "resumed capture: prompt over mask_" '((0 0) (0 0 0))
              (resumed-capture
               "resumed capture: prompt over mask_"
               (lambda (m)
                 (let ([tag (prim:newPromptTag^)])
                   (mk (lambda ()
                         (prim:prompt^ tag
                                       (lambda (s)
                                         (mask2 (lambda ()
                                                  (prim:takeMVar^ m)
                                                  (capture-here tag)))))))))))
(check-equal! "resumed capture: mask_ over prompt" '((1 2) (0 0 0))
              (resumed-capture
               "resumed capture: mask_ over prompt"
               (lambda (m)
                 (let ([tag (prim:newPromptTag^)])
                   (mk (lambda ()
                         (mask2 (lambda ()
                                  (prim:prompt^ tag
                                                (lambda (s)
                                                  (prim:takeMVar^ m)
                                                  (capture-here tag)))))))))))
(clean! "resumed capture")

;;; async001: the catch# inside the thunk lands first

;; The child is killed in a delay inside x's catch#, whose handler
;; throws the exception again (onException). x is never frozen: its
;; re-raise update gives it the raise code, and main's force raises.
(fresh!)
(let* ([x (mk (lambda ()
                (hcatch (lambda () (prim:delay^ 10000000) 42)
                        (lambda (e) (tick! 'on-exception) (prim:raiseIO^ e)))))]
       [c (spawn-caught 'child (lambda () (whnf x)))])
  (check-status! "async001: the child sleeps" c status-blocked-on-delay)
  (kill c 'killed)
  (check! "async001: the child ends" (join!))
  (check-equal! "async001: the child's handler, x not frozen" '(killed unevaluated 1)
                (list (seen-of 'child) (thunk-state x) (count-of 'on-exception)))
  (check-equal! "async001: main caught" '(caught killed)
                (hcatch (lambda () (whnf x)) (lambda (e) (list 'caught e)))))
(clean! "async001")

;;; conc014: an exception thrown during a handler waits for its end

;; The handler (masked) lets S run: S's throw blocks (status 12) until
;; the handler ends.
(fresh!)
(let* ([m (prim:newMVar^)]
       [s-box (box #f)]
       [s-blocked? (lambda ()
                     (let ([s (unbox s-box)])
                       (and s (= (thread-status s) status-blocked-on-msg-throw-to))))]
       [a (spawn (lambda ()
                   (note! 'r (hcatch (lambda ()
                                       (hcatch (lambda () (prim:raise^ 'wibble))
                                               (lambda (e)
                                                 (prim:putMVar^ m 0)
                                                 (let ([b? (wait-until s-blocked?)])
                                                   (note! 'thrower-blocked b?))
                                                 (tick! 'done)))
                                       (prim:delay^ 500000)
                                       'not-here)
                                     (lambda (e) (tick! 'caught) (list 'caught e))))))])
  (set-box! s-box (spawn (lambda () (prim:takeMVar^ m) (kill a 'foo))))
  (check! "conc014: join" (join!))
  (check-equal! "conc014: done, then caught foo" '((done caught) (caught foo) #t)
                (list (reverse tick-log) (seen-of 'r) (seen-of 'thrower-blocked))))
(clean! "conc014")

;;; conc015: block and unblock

;; foo comes at the restore, inside mask (caught1); bar at mask's end
;; (caught2, masked).
(fresh!)
(let* ([m (prim:newMVar^)]
       [m2 (prim:newMVar^)]
       [a (spawn (lambda ()
                   (note! 'mask0 (get-mask))
                   (hcatch (lambda ()
                             (mask2 (lambda ()
                                      (prim:putMVar^ m 0)
                                      (note! 'mask1 (get-mask))
                                      (prim:yield^)
                                      (let ([sleep (lambda () (prim:delay^ 500000))])
                                        (hcatch (lambda () (unmask sleep))
                                                (lambda (e) (note! 'caught1 e))))))
                             (prim:delay^ 10000)
                             (prim:takeMVar^ m2))
                           (lambda (e) (note! 'caught2 (list e (get-mask)))))))])
  (spawn (lambda ()
           (prim:takeMVar^ m)
           (kill a 'foo)
           (kill a 'bar)
           (prim:putMVar^ m2 0)))
  (check! "conc015: join" (join!))
  (check-equal! "conc015: the masks and the two handlers" '(0 2 foo (bar 2))
                (map seen-of '(mask0 mask1 caught1 caught2))))
(clean! "conc015")

;; The same thread forces the thunk again: a sum-like loop is killed
;; at a yield (safe point i) under catch#, and the next force finishes
;; it. Each iteration runs once.
(fresh!)
(let* ([n 1000]
       [k 300]
       [s (mk (lambda ()
                (let loop ([i 0] [sum 0])
                  (if (= i n)
                      sum
                      (begin
                        (tick! 'iter)
                        (when (= i k)
                          (queue-throwto! (current-thread) #f 'stop "stop")
                          (prim:yield^))
                        (loop (+ i 1) (+ sum i)))))))]
       [a (spawn (lambda ()
                   (note! 'first (hcatch (lambda () (whnf s)) (lambda (e) e)))
                   (note! 'iters (count-of 'iter))
                   (note! 'second (whnf s))))])
  (check! "forced again: join" (join!))
  (check-equal! "forced again: killed, then the value; each iteration once"
                (list 'stop (+ k 1) (quotient (* n (- n 1)) 2) n)
                (append (map seen-of '(first iters second)) (list (count-of 'iter)))))
(clean! "forced again")

;;; A re-raise through a resumed thunk

;; B resumes t2; t2's rest raises, and B's catch# below t2 takes it.
;; t2 and t1 get the raise code, and the record retires: W, waiting
;; on t1, wakes and raises too. So does a later force.
(fresh!)
(let ([m (prim:newMVar^)])
  (let-values ([(t1 t2 a) (frozen-pair "re-raise"
                                       (lambda ()
                                         (prim:takeMVar^ m)
                                         (prim:raise^ 'boom)))])
    (let ([rec (thunk-code t1)]
          [b (spawn-caught 'b (lambda () (whnf t2)))])
      (check! "re-raise: B blocks" (wait-until (status-is? b status-blocked-on-mvar)))
      (let ([w (spawn-caught 'w (lambda () (whnf t1)))])
        (check-status! "re-raise: W waits" w status-blocked-on-black-hole)
        (prim:putMVar^ m 0)
        (check! "re-raise: B and W end" (join!))
        (check-equal! "re-raise: B and W" '(boom boom) (map seen-of '(b w)))
        (check-equal! "re-raise: states, the record retired"
                      '(unevaluated unevaluated retired)
                      (list (thunk-state t1) (thunk-state t2) (frozen-running rec)))
        (check-equal! "re-raise: a later force raises" 'boom (payload-of t1))
        (check-equal! "re-raise: counters" '(1 1 1 0)
                      (counts-of '(t1-pre t2-pre t2-post t1-post)))))))
(clean! "re-raise")

;;; <<loop>>: the runner forces a thunk of its own running record

(define (self-loop label pick)
  (fresh!)
  (let* ([cell (box #f)])
    (let-values ([(t1 t2 a) (frozen-pair label (lambda () (whnf ((unbox cell)))))])
      (set-box! cell (lambda () (pick t1 t2)))
      (spawn (lambda () (hcatch (lambda () (whnf t2)) (lambda (e) (note! 'b e)))))
      (check! (string-append label ": B ends") (join!))
      (check-equal! (string-append label ": NonTermination; both re-raise")
                    '(NonTermination unevaluated unevaluated)
                    (list (seen-of 'b) (thunk-state t1) (thunk-state t2))))))

(self-loop "loop, the outer thunk" (lambda (t1 t2) t1))
(self-loop "loop, the resumed thunk" (lambda (t1 t2) t2))
(clean! "loop")

;; A dead runner: B resumes t2 and dies by a Chez error inside it
;; (report records it; no catch# is crossed). The record stays run by
;; B: forcing t2 or t1 raises NonTermination (the orphan rule).
(fresh!)
(let ([errors-before (length child-errors)])
  (let-values ([(t1 t2 a) (frozen-pair "dead runner"
                                       (lambda () (error 'rt-resume "runner dies")))])
    (let ([b (spawn (lambda () (whnf t2)))])
      (check! "dead runner: B ends" (join!))
      (check-equal! "dead runner: B died by its error"
                    (list status-died (+ errors-before 1))
                    (list (thread-status b) (length child-errors)))
      (check-equal! "dead runner: t2 resumed, t1 frozen" '(resumed frozen)
                    (map thunk-state (list t2 t1)))
      (check-equal! "dead runner: NonTermination for both"
                    '(NonTermination NonTermination)
                    (map payload-of (list t2 t1)))))
  ;; The error is expected: drop it, so the end's check stays.
  (set! child-errors (list-tail child-errors 1)))
(clean! "dead runner")

;;; handle-uncaught! through a resumed region

;; B resumes t2 with no catch#; t2's rest raises after a take. B dies
;; (status 17), and its re-raise update gives t2 and t1 the raise
;; code: W, waiting on t1, wakes and raises.
(fresh!)
(let ([m (prim:newMVar^)]
      [errors-before (length child-errors)])
  (let-values ([(t1 t2 a) (frozen-pair "uncaught"
                                       (lambda ()
                                         (prim:takeMVar^ m)
                                         (prim:raise^ 'boom)))])
    (let ([rec (thunk-code t1)]
          [b (spawn (lambda () (whnf t2)))])
      (check! "uncaught: B blocks" (wait-until (status-is? b status-blocked-on-mvar)))
      (let ([w (spawn-caught 'w (lambda () (whnf t1)))])
        (check-status! "uncaught: W waits" w status-blocked-on-black-hole)
        (prim:putMVar^ m 0)
        (check! "uncaught: B and W end" (join!))
        (check-equal! "uncaught: B died, no Chez error" (list status-died errors-before)
                      (list (thread-status b) (length child-errors)))
        (check-equal! "uncaught: W, the states, the record"
                      '(boom unevaluated unevaluated retired)
                      (list (seen-of 'w) (thunk-state t1) (thunk-state t2)
                            (frozen-running rec)))))))
(clean! "uncaught")

;;; The end

(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no Chez error in a forked thread" '() child-errors)
