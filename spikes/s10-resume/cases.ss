;;; Spike S10: the resumption cases (plan §B5). One runtime and one
;;; mode per process.
;;; Usage: scheme --script cases.ss MODE ROOT HERE
;;;   MODE  fixed or a naive copy (patches.ss)
;;;   ROOT  the repo root, HERE this dir
;;; stdout: H rows, then K rows: K CASE NAME ok|FAIL VALUES.
;;;
;;; Every Haskell-ish thread is forked. Main only forks, waits with
;;; bounded yields, throws and checks: so no K ever holds main's
;;; frames, and a hang is a FAIL row, not a hang. Thunk bodies count
;;; their parts (tick!), so "no replay" is "every count is 1".

(define args (command-line-arguments))
(define mode (string->symbol (car args)))
(define root (cadr args))
(define here (caddr args))

(load (string-append here "/patches.ss"))
(load (string-append here "/load.ss"))
(load-runtime! root mode)

(import (vhc runtime thunk) (vhc runtime thread) (vhc runtime sched)
        (vhc runtime mvar) (vhc runtime control) (vhc runtime exception)
        (only (vhc runtime prims) prims-variant))

(print-load-rows! mode prims-variant)

;;; Rows

;; v for a row: a thread as thread-N, any other record as its type
;; name (threads and records can be cyclic).
(define (shown v)
  (cond
    [(pair? v) (cons (shown (car v)) (shown (cdr v)))]
    [(haskell-thread? v) (string->symbol (format "thread-~a" (thread-id v)))]
    [(record? v) (record-type-name (record-rtd v))]
    [(procedure? v) 'procedure]
    [else v]))

;; Prints a K row. vals are the values seen.
(define (row c name ok? . vals)
  (printf "K\t~a\t~a\t~a\t~s\n" c name (if ok? "ok" "FAIL") (shown vals)))

;;; Counters, the log, seen values
;;; Each in a window: a switch must not cut a hashtable op.

(define counts (make-eq-hashtable))
(define seen (make-eq-hashtable))
(define log '())

(define (tick! s)
  (disable-interrupts)
  (hashtable-update! counts s (lambda (n) (+ n 1)) 0)
  (set! log (cons s log))
  (enable-interrupts))

(define (count-of s) (hashtable-ref counts s 0))

(define (counts-of ss) (map count-of ss))

(define (note! k v)
  (disable-interrupts)
  (hashtable-set! seen k v)
  (enable-interrupts))

(define (seen-of k) (hashtable-ref seen k 'none))

;;; Haskell-ish helpers

(define (spawn f) (prim:fork^ (lambda (s) (f) 0)))

(define (hcatch io h) (prim:catch^ (lambda (s) (io)) (lambda (e s) (h e))))

(define (mask2 io) (prim:maskAsyncExceptions^ (lambda (s) (io))))

(define (mask1 io) (prim:maskUninterruptible^ (lambda (s) (io))))

(define (unmask io) (prim:unmaskAsyncExceptions^ (lambda (s) (io))))

(define (get-mask) (prim:getMaskingState^))

;; A thunk whose code runs (body).
(define (mk body) (make-thunk1 (lambda (t fv1) (body)) 0))

(define (ev x) (force-thunk x))

;; A fake safe point: throwTo self, delivered at once.
(define (safe-point! payload) (s10-self-throw! payload))

;;; Waiting, bounded

(define wait-limit 20000)

;; Yields until (pred), at most wait-limit times. #f if it never held.
(define (wait-until pred)
  (let loop ([n 0])
    (cond
      [(pred) #t]
      [(= n wait-limit) #f]
      [else (prim:yield^) (loop (+ n 1))])))

(define (done? t)
  (let ([s (thread-status t)]) (or (= s status-finished) (= s status-died))))

(define (join . ts) (wait-until (lambda () (for-all done? ts))))

(define (status-is? t s) (lambda () (= (thread-status t) s)))

;; Are interrupts on? As (tests rt-util).
(define (interrupts-on?)
  (let ([n (disable-interrupts)])
    (enable-interrupts)
    (= n 1)))

;;; Errors in forked threads
;;; Recorded, then the thread dies (handle-uncaught!).

(define errors '())

;; A short text for c: no record dumps (they change from run to run).
(define (text-of c)
  (format "~s"
          (cond
            [(haskell-exception? c) (list 'haskell (shown (haskell-exception-payload c)))]
            [(message-condition? c)
             (cons (condition-message c)
                   (if (irritants-condition? c) (shown (condition-irritants c)) '()))]
            [else (shown c)])))

(define old-handler (base-exception-handler))

(base-exception-handler
 (lambda (c)
   (let ([t (current-thread)])
     (if (and t (not (main-thread? t)))
         (begin
           (set! errors (cons (text-of c) errors))
           (handle-uncaught! c (lambda (c) (thread-exit! status-died))))
         (old-handler c)))))

;;; Running a case

(define (reset-case!)
  (set! errors '())
  (hashtable-clear! counts)
  (hashtable-clear! seen)
  (set! log '())
  (set-update-slow-hook! (lambda () (void)))
  (set-landing-hook! (lambda () (void))))

;; Runs case c: (f) prints its rows. Then the rows every case has,
;; and the tool reset (threads still blocked are dropped).
(define (run-case c f)
  (reset-case!)
  (guard (e [#t
             (let loop () (unless (= 0 (enable-interrupts)) (loop)))
             (row c "crash" #f (text-of e))])
    (f))
  (row c "no-errors" (null? errors) errors)
  (row c "interrupts-on" (interrupts-on?))
  (reset-case!)
  (reset-haskell-state!))

;; One fork at the top level first: the portable variant takes the
;; base continuation of every thread here, not inside a case.
(set-scheduler-quantum! 10000000000)
(join (spawn void))

;;; The shared setups

;; t1 > t2, frozen by thread A at a fake safe point in t2. t2's rest
;; is (rest2), its value; t1 gives t2's value + 1. Gives t1, t2, A.
(define (frozen-pair rest2)
  (let* ([t2 (mk (lambda ()
                   (tick! 't2-pre)
                   (safe-point! 'p)
                   (tick! 't2-post)
                   (rest2)))]
         [t1 (mk (lambda ()
                   (tick! 't1-pre)
                   (let ([v (ev t2)])
                     (tick! 't1-post)
                     (+ v 1))))]
         [a (spawn (lambda ()
                     (note! 'a-r (hcatch (lambda () (ev t1))
                                         (lambda (e)
                                           (note! 'a-payload e)
                                           (note! 'a-mask-in (get-mask))
                                           'caught)))
                     (note! 'a-mask-after (get-mask))
                     (note! 'a-head (update-list-head))))])
    (join a)
    (values t1 t2 a)))

;; Forks A running (body) under catch#, waits until it blocks on an
;; MVar (status), kills it and waits for it. Gives A.
(define (killed-in body status)
  (let ([a (spawn (lambda () (hcatch body (lambda (e) (note! 'killed e) 0))))])
    (wait-until (status-is? a status))
    (s10-throw! a 'kill)
    (join a)
    a))

;; The records of the last delivery.
(define (last-records) (caddr (s10-last-delivery)))

(define (last-kind) (cadr (s10-last-delivery)))

;;; Case 1: two nested thunks frozen with one record

(run-case "1"
  (lambda ()
    (let-values ([(t1 t2 a) (frozen-pair (lambda () 10))])
      (let ([r1 (thunk-code t1)] [r2 (thunk-code t2)])
        (row "1" "handler"
             (and (eq? (seen-of 'a-r) 'caught) (eq? (seen-of 'a-payload) 'p)
                  (eqv? (seen-of 'a-mask-in) 2) (eqv? (seen-of 'a-mask-after) 0))
             (seen-of 'a-r) (seen-of 'a-payload) (seen-of 'a-mask-in) (seen-of 'a-mask-after))
        (row "1" "one-record"
             (and (frozen? r1) (eq? r1 r2) (equal? (last-records) (list r1))
                  (not (frozen-running r1)) (eq? (frozen-kind r1) 'self))
             (frozen? r1) (eq? r1 r2) (length (last-records)) (last-kind))
        (row "1" "links" (and (eq? (thunk-s1 t2) t1) (eq? (thunk-s1 t1) #f)
                              (eq? (frozen-dhead r1) t2) (eq? (frozen-stop r1) #f)))
        (row "1" "head" (eq? (seen-of 'a-head) #f) (seen-of 'a-head))
        (row "1" "state" (and (eq? (thunk-state t1) 'frozen) (eq? (thunk-state t2) 'frozen))
             (thunk-state t1) (thunk-state t2))
        (let ([cs (counts-of '(t1-pre t2-pre t1-post t2-post))])
          (row "1" "counters" (equal? cs '(1 1 0 0)) cs))))))

;;; Case 2: B resumes the inner thunk; the outer is re-frozen, then C
;;; forces it

(run-case "2"
  (lambda ()
    (let-values ([(t1 t2 a) (frozen-pair (lambda () 10))])
      (let* ([r (thunk-code t1)]
             [b (spawn (lambda () (note! 'b (ev t2))))])
        (join b)
        (row "2" "b-value" (eqv? (seen-of 'b) 10) (seen-of 'b))
        (let ([r2 (thunk-code t1)])
          (row "2" "refrozen"
               (and (frozen? r2) (not (eq? r2 r)) (eq? (frozen-running r) 'retired)
                    (eq? (frozen-dhead r2) t1) (eq? (frozen-kind r2) 'refreeze))
               (frozen? r2) (eq? r2 r) (frozen-running r)))
        (let ([c (spawn (lambda () (note! 'c (ev t1))))])
          (join c)
          (row "2" "c-value" (eqv? (seen-of 'c) 11) (seen-of 'c))
          ;; The replay a missing re-freeze gives: t2's rest runs twice.
          (row "2" "t2-post-once" (= (count-of 't2-post) 1) (count-of 't2-post))
          (let ([cs (counts-of '(t1-pre t2-pre t2-post t1-post))])
            (row "2" "counters" (equal? cs '(1 1 1 1)) cs)))))))

;;; Case 3: C forces a resumed thunk: it waits, then gets the value

(run-case "3"
  (lambda ()
    (let ([m (prim:newMVar^)])
      (let-values ([(t1 t2 a) (frozen-pair (lambda () (prim:takeMVar^ m)))])
        (let* ([n0 (s10-resume-count)]
               [b (spawn (lambda () (note! 'b (ev t2))))])
          (wait-until (status-is? b status-blocked-on-mvar))
          (let ([c (spawn (lambda () (note! 'c (ev t2))))])
            (wait-until (status-is? c status-blocked-on-black-hole))
            (row "3" "c-waits"
                 (and (= (thread-status c) status-blocked-on-black-hole)
                      (eq? (thunk-state t2) 'resumed))
                 (thread-status c) (thunk-state t2))
            (prim:putMVar^ m 20)
            (join b c)
            (row "3" "values" (and (eqv? (seen-of 'b) 20) (eqv? (seen-of 'c) 20))
                 (seen-of 'b) (seen-of 'c))
            (row "3" "one-resume" (= (- (s10-resume-count) n0) 1) (- (s10-resume-count) n0))
            (let ([d (spawn (lambda () (note! 'd (ev t1))))])
              (join d)
              (row "3" "outer" (eqv? (seen-of 'd) 21) (seen-of 'd)))
            (let ([cs (counts-of '(t1-pre t2-pre t2-post t1-post))])
              (row "3" "counters" (equal? cs '(1 1 1 1)) cs))))))))

;;; Case 4: C forces the outer thunk while B runs the inner one (note
;;; 6): it waits for the re-freeze

(run-case "4"
  (lambda ()
    (let ([m (prim:newMVar^)])
      (let-values ([(t1 t2 a) (frozen-pair (lambda () (prim:takeMVar^ m)))])
        (let* ([n0 (s10-resume-count)]
               [b (spawn (lambda () (note! 'b (ev t2))))])
          (wait-until (status-is? b status-blocked-on-mvar))
          (let ([c (spawn (lambda () (note! 'c (ev t1))))])
            (wait-until (status-is? c status-blocked-on-black-hole))
            (let ([code (thunk-code t1)])
              (row "4" "c-waits"
                   (and (= (thread-status c) status-blocked-on-black-hole)
                        (frozen? code) (eq? (frozen-running code) b))
                   (thread-status c) (thunk-state t1)))
            (prim:putMVar^ m 20)
            (join b c)
            (row "4" "values" (and (eqv? (seen-of 'b) 20) (eqv? (seen-of 'c) 21))
                 (seen-of 'b) (seen-of 'c))
            (row "4" "resumes" (= (- (s10-resume-count) n0) 2) (- (s10-resume-count) n0))
            (let ([cs (counts-of '(t1-pre t2-pre t2-post t1-post))])
              (row "4" "counters" (equal? cs '(1 1 1 1)) cs))))))))

;;; Case 5a: a handler tail inside the region, then a raise after the
;;; resume

(run-case "5a"
  (lambda ()
    (let* ([m (prim:newMVar^)]
           [t (mk (lambda ()
                    (hcatch (lambda () (prim:raise^ 'p1))
                            (lambda (e)
                              (tick! 'h-pre)
                              (safe-point! 'pk)
                              (tick! 'h-post)
                              1))
                    (tick! 't-post)
                    (note! 't-mask (get-mask))
                    (prim:takeMVar^ m)
                    (prim:raise^ 'p2)))]
           [t1 (mk (lambda ()
                     (tick! 't1-pre)
                     (let ([v (ev t)])
                       (tick! 't1-post)
                       v)))]
           [a (spawn (lambda () (hcatch (lambda () (ev t1)) (lambda (e) (note! 'a e) 0))))])
      (join a)
      ;; A sentinel: a stale landing would write A's mask.
      (thread-mask-set! a 1)
      (let ([b (spawn (lambda ()
                        (hcatch (lambda () (mask2 (lambda () (ev t))))
                                (lambda (e) (note! 'b e) (note! 'b-mask (get-mask)) 0))))])
        (wait-until (status-is? b status-blocked-on-mvar))
        (let ([c (spawn (lambda () (hcatch (lambda () (ev t1)) (lambda (e) (note! 'c e) 0))))])
          (wait-until (status-is? c status-blocked-on-black-hole))
          (prim:putMVar^ m 0)
          (join b c)
          (row "5a" "a-frame" (eq? (seen-of 'a) 'pk) (seen-of 'a))
          (row "5a" "tail-mask" (and (eqv? (seen-of 't-mask) 0) (= (thread-mask a) 1))
               (seen-of 't-mask) (thread-mask a))
          (row "5a" "b-frame" (and (eq? (seen-of 'b) 'p2) (eqv? (seen-of 'b-mask) 2))
               (seen-of 'b) (seen-of 'b-mask))
          (row "5a" "c-reraise" (eq? (seen-of 'c) 'p2) (seen-of 'c))
          (row "5a" "states"
               (and (eq? (thunk-state t) 'unevaluated) (eq? (thunk-state t1) 'unevaluated))
               (thunk-state t) (thunk-state t1))
          (let ([cs (counts-of '(h-pre h-post t-post t1-pre t1-post))])
            (row "5a" "counters" (equal? cs '(1 1 1 1 0)) cs)))))))

;;; Case 5b: a frame of A spliced by hand onto B (the outer field)

(run-case "5b"
  (lambda ()
    (let ([a (spawn
              (lambda ()
                (note! 'a-thread (current-thread))
                (let ([r (hcatch (lambda ()
                                   (let ([x (call/cc (lambda (k) (note! 'ka k) 'first))])
                                     (if (eq? x 'first)
                                         (begin
                                           (note! 'frame (car (thread-handlers (current-thread))))
                                           'a-done)
                                         (prim:raise^ 'p3))))
                                 (lambda (e)
                                   (note! 'h3 (list e (current-thread)))
                                   'h3-done))])
                  (if (eq? (current-thread) (seen-of 'a-thread))
                      (note! 'a-r r)
                      ((seen-of 'kb) r)))))])
      (join a)
      (let ([b (spawn
                (lambda ()
                  (note! 'b-r
                         (hcatch
                          (lambda ()
                            (let ([fa (seen-of 'frame)] [mine (thread-handlers (current-thread))])
                              (note! 'b-before mine)
                              (handler-frame-outer-set! fa mine)
                              (thread-handlers-set! (current-thread) (cons fa mine))
                              (let ([v (call/cc (lambda (kb)
                                                  (note! 'kb kb)
                                                  ((seen-of 'ka) 'second)))])
                                (note! 'b-after (thread-handlers (current-thread)))
                                v)))
                          (lambda (e) 'b-caught)))))])
        (join b)
        (row "5b" "a-normal" (eq? (seen-of 'a-r) 'a-done) (seen-of 'a-r))
        (row "5b" "h3-in-b" (equal? (seen-of 'h3) (list 'p3 b)) (seen-of 'h3))
        (row "5b" "splice"
             (and (eq? (seen-of 'b-after) (seen-of 'b-before)) (null? (thread-handlers a)))
             (eq? (seen-of 'b-after) (seen-of 'b-before)) (length (thread-handlers a)))
        (row "5b" "b-value" (eq? (seen-of 'b-r) 'h3-done) (seen-of 'b-r))))))

;;; Case 6: the mask (A4's four native rows), plus an unmask inside
;;; the region with an entry pending

;; x reads the mask after a take; y has a mask_ inside.
(define (mask-x m) (mk (lambda () (prim:takeMVar^ m) (get-mask))))

(define (mask-y m)
  (mk (lambda ()
        (let* ([s0 (mask2 (lambda () (prim:takeMVar^ m) (get-mask)))]
               [s1 (get-mask)])
          (cons s0 s1)))))

;; A runs (a-body x), is killed in the take; then the MVar is full and
;; B runs (b-body x). Gives what B noted.
(define (mask-row make a-body b-body)
  (let* ([m (prim:newMVar^)] [x (make m)])
    (killed-in (lambda () (a-body x)) status-blocked-on-mvar)
    (prim:putMVar^ m 0)
    (let ([b (spawn (lambda () (note! 'row (b-body x))))])
      (join b)
      (seen-of 'row))))

(run-case "6"
  (lambda ()
    (let ([r (mask-row mask-x
                       (lambda (x) (ev x))
                       (lambda (x)
                         (let ([r (mask2 (lambda () (let ([s (ev x)]) (list s (get-mask)))))])
                           (append r (list (get-mask))))))])
      (row "6" "A0-B2" (equal? r '(2 2 0)) r))
    (let ([r (mask-row mask-x
                       (lambda (x) (mask2 (lambda () (ev x))))
                       (lambda (x) (let ([s (ev x)]) (list s (get-mask)))))])
      (row "6" "A2-B0" (equal? r '(0 0)) r))
    (let ([r (mask-row mask-y
                       (lambda (y) (ev y))
                       (lambda (y)
                         (let ([r (mask1 (lambda () (let ([s (ev y)]) (list s (get-mask)))))])
                           (append r (list (get-mask))))))])
      (row "6" "A0m-B1" (equal? r '((1 . 0) 0 0)) r))
    (let ([r (mask-row mask-y
                       (lambda (y) (ev y))
                       (lambda (y) (let ([s (ev y)]) (list s (get-mask)))))])
      (row "6" "A0m-B0" (equal? r '((0 . 0) 0)) r))
    ;; The unmask at the end of y's mask_ is a safe point: B's entry
    ;; is delivered inside the region. Then E finishes y.
    (let* ([m (prim:newMVar^)] [y (mask-y m)] [take0 (mvar-op-count 'take)])
      (killed-in (lambda () (ev y)) status-blocked-on-mvar)
      (prim:putMVar^ m 0)
      (let ([b (spawn (lambda ()
                        (hcatch (lambda ()
                                  (mask2 (lambda ()
                                           (s10-push-entry! (current-thread) 'late)
                                           (note! 'b-r (ev y)))))
                                (lambda (e) (note! 'b e) 0))))])
        (join b)
        (let ([state (thunk-state y)] [kind (last-kind)])
          (let ([e (spawn (lambda () (note! 'e (ev y))))])
            (join e)
            (row "6" "unmask-delivers"
                 (and (eq? (seen-of 'b) 'late) (eq? (seen-of 'b-r) 'none)
                      (eq? state 'frozen) (eq? kind 'unmask))
                 (seen-of 'b) (seen-of 'b-r) state kind)
            (row "6" "unmask-then-e"
                 (and (equal? (seen-of 'e) '(2 . 0)) (= (- (mvar-op-count 'take) take0) 2))
                 (seen-of 'e) (- (mvar-op-count 'take) take0))))))))

;;; Case 7: the inner thunks belong to the resumer of the outer one

(run-case "7"
  (lambda ()
    (let ([m (prim:newMVar^)])
      (let-values ([(t1 t2 a) (frozen-pair (lambda () (prim:takeMVar^ m)))])
        (let* ([n0 (s10-resume-count)]
               [b (spawn (lambda () (note! 'b (ev t1))))])
          (wait-until (status-is? b status-blocked-on-mvar))
          (let ([c (spawn (lambda () (note! 'c (ev t2))))])
            (wait-until (status-is? c status-blocked-on-black-hole))
            (let ([code (thunk-code t2)])
              (row "7" "c-waits"
                   (and (= (thread-status c) status-blocked-on-black-hole)
                        (eq? (thunk-state t2) 'evaluating)
                        (blackhole-waiters? code)
                        (eq? (blackhole-owner (blackhole-waiters-blackhole code)) b))
                   (thread-status c) (thunk-state t2)))
            (prim:putMVar^ m 20)
            (join b c)
            (row "7" "values" (and (eqv? (seen-of 'b) 21) (eqv? (seen-of 'c) 20))
                 (seen-of 'b) (seen-of 'c))
            (row "7" "one-resume" (= (- (s10-resume-count) n0) 1) (- (s10-resume-count) n0))
            (let ([cs (counts-of '(t1-pre t2-pre t2-post t1-post))])
              (row "7" "counters" (equal? cs '(1 1 1 1)) cs))))))))

;;; Case 8: killed while blocked in an MVar op inside a thunk: the
;;; resume does the op again (note 3)

;; op is take, read or put. masked?: A is under mask_ and the entry
;; waits for block!'s entry (safe point ii).
(define (case-8 c op masked?)
  (let* ([m (prim:newMVar^)]
         [setup (when (eq? op 'put) (prim:putMVar^ m 1))]
         [t (mk (lambda ()
                  (tick! 'pre)
                  (let ([v (case op
                             [(take) (prim:takeMVar^ m)]
                             [(read) (prim:readMVar^ m)]
                             [else (prim:putMVar^ m 7) 'done])])
                    (tick! 'post)
                    v)))]
         [status (if (eq? op 'read) status-blocked-on-mvar-read status-blocked-on-mvar)]
         [ops0 (mvar-op-count op)]
         [a (spawn (lambda ()
                     (hcatch (lambda ()
                               (if masked?
                                   (mask2 (lambda ()
                                            (note! 'masked #t)
                                            (wait-until (lambda () (eq? (seen-of 'go) #t)))
                                            (ev t)))
                                   (ev t)))
                             (lambda (e) (note! 'a e) 0))))])
    (if masked?
        (begin
          (wait-until (lambda () (eq? (seen-of 'masked) #t)))
          (s10-throw! a 'kill)
          (note! 'go #t))
        (begin
          (wait-until (status-is? a status))
          (s10-throw! a 'kill)))
    (let ([n1 (mvar-queue-length m)])
      (join a)
      (row c "hook" (= n1 (mvar-queue-length m) 0) n1 (mvar-queue-length m)))
    (row c "delivered"
         (and (eq? (seen-of 'a) 'kill) (eq? (thunk-state t) 'frozen)
              (eq? (last-kind) (if masked? 'block 'suspend)))
         (seen-of 'a) (thunk-state t) (last-kind))
    (let ([b (spawn (lambda () (note! 'b (ev t))))])
      (wait-until (status-is? b status))
      (row c "retry-blocks" (= (thread-status b) status) (thread-status b))
      (if (eq? op 'put)
          (let* ([x1 (prim:takeMVar^ m)] [joined (join b)] [x2 (prim:takeMVar^ m)])
            (row c "value" (and (eq? (seen-of 'b) 'done) (eqv? x1 1) (eqv? x2 7))
                 (seen-of 'b) x1 x2))
          (begin
            (prim:putMVar^ m 42)
            (join b)
            (row c "value" (eqv? (seen-of 'b) 42) (seen-of 'b))))
      (let ([cs (list (count-of 'pre) (count-of 'post)
                      (- (mvar-op-count op) ops0))])
        (row c "counts" (equal? cs '(1 1 2)) cs)))))

(run-case "8-take" (lambda () (case-8 "8-take" 'take #f)))
(run-case "8-entry" (lambda () (case-8 "8-entry" 'take #t)))
(run-case "8-read" (lambda () (case-8 "8-read" 'read #f)))
(run-case "8-put" (lambda () (case-8 "8-put" 'put #f)))

;;; Case 9: T3279's steps

(run-case "9"
  (lambda ()
    (let* ([u (mk (lambda ()
                    (hcatch (lambda () (prim:raise^ 'foo))
                            (lambda (e)
                              (tick! 'h-pre)
                              (s10-throw! (current-thread) e)
                              ;; point X
                              (tick! 'h-post)
                              (unmask (lambda () 1))))))]
           [f (mk (lambda ()
                    (tick! 'f-pre)
                    (let ([v (ev u)])
                      (tick! 'f-post)
                      (+ 1 v))))]
           [main (spawn
                  (lambda ()
                    (note! 'first (hcatch (lambda () (ev f)) (lambda (e) 0)))
                    (let ([child (mask2 (lambda ()
                                          (spawn (lambda () (ev f) (note! 'child-done #t)))))])
                      (note! 'child child)
                      (s10-throw! child 'kill)
                      (prim:yield^)
                      (note! 'f (ev f))
                      (note! 'mask (get-mask)))))])
      (join main)
      (let ([child (seen-of 'child)])
        (join child)
        (row "9" "prints-2" (and (eqv? (seen-of 'first) 0) (eqv? (seen-of 'f) 2))
             (seen-of 'first) (seen-of 'f))
        (row "9" "child-died"
             (and (= (thread-status child) status-died) (eq? (seen-of 'child-done) 'none))
             (thread-status child))
        (row "9" "mask" (eqv? (seen-of 'mask) 0) (seen-of 'mask))
        (let ([cs (counts-of '(h-pre h-post f-pre f-post))])
          (row "9" "counters" (equal? cs '(1 1 1 1)) cs))))))

;;; Case 10: a delivery inside the timer handler (note 9)

(run-case "10"
  (lambda ()
    (let* ([n 1000]
           [k 300]
           [t (mk (lambda ()
                    (let loop ([i 0] [sum 0])
                      (if (= i n)
                          sum
                          (begin
                            (tick! 'iter)
                            (when (= i k)
                              (s10-push-entry! (current-thread) 'tick)
                              (set-timer 1))
                            (loop (+ i 1) (+ sum i)))))))]
           [a (spawn (lambda () (hcatch (lambda () (ev t)) (lambda (e) (note! 'a e) 0))))])
      (join a)
      (let ([kind (last-kind)] [iters (count-of 'iter)])
        (row "10" "delivered"
             (and (eq? (seen-of 'a) 'tick) (eq? kind 'timer) (eq? (thunk-state t) 'frozen)
                  (< iters n))
             (seen-of 'a) kind (thunk-state t) iters))
      (let ([b (spawn (lambda () (note! 'b (ev t)) (note! 'b-queue (run-queue-length))))])
        (join b)
        (row "10" "loop-done"
             (and (eqv? (seen-of 'b) (quotient (* n (- n 1)) 2)) (= (count-of 'iter) n))
             (seen-of 'b) (count-of 'iter))
        (row "10" "a-not-queued"
             (and (= (thread-status a) status-finished) (eqv? (seen-of 'b-queue) 1))
             (thread-status a) (seen-of 'b-queue))))))

;;; Case 11: a delivery inside a resumed region (A1's run rule; GHC's
;;; nested.hs)

;; order: CD or DC (C forces t1 and D forces b1 after B's kill, in
;; that order), or W (C forces t1 while B runs r: it waits on the
;; record, then D).
(define (case-11 c order)
  (let* ([m (prim:newMVar^)]
         [r (mk (lambda ()
                  (tick! 'r-pre)
                  (let ([v (prim:takeMVar^ m)])
                    (tick! 'r-post)
                    v)))]
         [t1 (mk (lambda ()
                   (tick! 't1-pre)
                   (let ([v (ev r)])
                     (tick! 't1-post)
                     (note! 't1-post-by (current-thread))
                     (+ v 1))))]
         [b1 (mk (lambda ()
                   (tick! 'b1-pre)
                   (let ([v (ev r)])
                     (tick! 'b1-post)
                     (+ v 10))))])
    (killed-in (lambda () (ev t1)) status-blocked-on-mvar)
    (let* ([big-r (thunk-code t1)]
           [b (spawn (lambda () (hcatch (lambda () (ev b1)) (lambda (e) (note! 'b e) 0))))])
      (wait-until (status-is? b status-blocked-on-mvar))
      (let ([w (and (eq? order 'W) (spawn (lambda () (note! 'c (ev t1)))))])
        (when w (wait-until (status-is? w status-blocked-on-black-hole)))
        (s10-throw! b 'kill)
        (join b)
        (let ([recs (last-records)])
          (row c "records"
               (and (= (length recs) 2)
                    (let ([rec (car recs)] [rb (cadr recs)])
                      (and (eq? (frozen-dhead rec) r) (eq? (frozen-stop rec) #f)
                           (eq? (frozen-dhead rb) b1) (eq? (frozen-stop rb) #f)))
                    (eq? (frozen-running big-r) 'retired)
                    (eq? (seen-of 'b) 'kill))
               (length recs) (frozen-running big-r) (seen-of 'b)))
        (let* ([fc (lambda () (spawn (lambda () (note! 'c (ev t1)))))]
               [fd (lambda () (spawn (lambda () (note! 'd (ev b1)))))]
               [ts (case order
                     [(CD) (let* ([x (fc)] [y (fd)]) (list x y))]
                     [(DC) (let* ([y (fd)] [x (fc)]) (list x y))]
                     [else (list w (fd))])])
          (note! 'c-thread (car ts))
          (wait-until (lambda ()
                        (for-all (lambda (t) (memv (thread-status t) '(1 2))) ts)))
          (prim:putMVar^ m 5)
          (apply join ts)
          (row c "values" (and (eqv? (seen-of 'c) 6) (eqv? (seen-of 'd) 15))
               (seen-of 'c) (seen-of 'd))
          ;; t1's rest runs in C, never in D (D must not run A's frames).
          (row c "t1-post-in-c" (eq? (seen-of 't1-post-by) (seen-of 'c-thread))
               (seen-of 't1-post-by) (seen-of 'c-thread))
          (let ([want (if (eq? order 'DC)
                          '(t1-pre r-pre b1-pre r-post b1-post t1-post)
                          '(t1-pre r-pre b1-pre r-post t1-post b1-post))])
            (row c "log" (equal? (reverse log) want) (reverse log)))
          (let ([cs (counts-of '(r-pre r-post t1-pre t1-post b1-pre b1-post))])
            (row c "counters" (equal? cs '(1 1 1 1 1 1)) cs)))))))

(run-case "11-CD" (lambda () (case-11 "11-CD" 'CD)))
(run-case "11-DC" (lambda () (case-11 "11-DC" 'DC)))
(run-case "11-W" (lambda () (case-11 "11-W" 'W)))

;;; Case 12: a delivery at update-slow's entry, while the resumed thunk
;;; is still on the list (A3)

(run-case "12"
  (lambda ()
    (let* ([m (prim:newMVar^)]
           [r (mk (lambda ()
                    (tick! 'r-pre)
                    (let ([v (prim:takeMVar^ m)])
                      (tick! 'r-post)
                      v)))]
           [t1 (mk (lambda ()
                     (tick! 't1-pre)
                     (let ([v (ev r)])
                       (tick! 't1-post)
                       (+ v 1))))]
           [take0 (mvar-op-count 'take)])
      (killed-in (lambda () (ev t1)) status-blocked-on-mvar)
      (let ([b (spawn (lambda ()
                        (hcatch (lambda () (note! 'b (ev r)))
                                (lambda (e) (note! 'b-caught e) 0))))])
        (wait-until (status-is? b status-blocked-on-mvar))
        (let ([c (spawn (lambda () (note! 'c (ev t1))))])
          (wait-until (status-is? c status-blocked-on-black-hole))
          (set-update-slow-hook!
           (lambda ()
             (when (and (eq? (current-thread) b) (eq? (seen-of 'hooked) 'none))
               (note! 'hooked #t)
               (s10-push-entry! b 'late)
               (disable-interrupts)
               (deliver-pending! 'hook)
               (enable-interrupts))))
          (prim:putMVar^ m 5)
          (join b c)
          (row "12" "hook-delivered"
               (and (eq? (seen-of 'hooked) #t) (eq? (seen-of 'b-caught) 'late)
                    (eq? (seen-of 'b) 'none))
               (seen-of 'hooked) (seen-of 'b-caught) (seen-of 'b))
          ;; The walk met r, resumed: r and t1 went back to frozen.
          (let ([recs (last-records)])
            (row "12" "r-refrozen"
                 (and (= (length recs) 1) (eq? (frozen-dhead (car recs)) r)
                      (eq? (frozen-stop (car recs)) #f) (eq? (last-kind) 'hook))
                 (length recs) (last-kind)))
          (row "12" "c-completes" (eqv? (seen-of 'c) 6) (seen-of 'c) (thread-status c))
          (let ([e (spawn (lambda () (note! 'e (ev r))))])
            (join e)
            (row "12" "r-value" (eqv? (seen-of 'e) 5) (seen-of 'e)))
          (let ([cs (append (counts-of '(r-pre r-post t1-pre t1-post))
                            (list (- (mvar-op-count 'take) take0)))])
            (row "12" "counters" (equal? cs '(1 1 1 1 2)) cs)))))))

;;; Case 13: two entries; the first one's handler runs (mask set
;;; before the escape, A6)

(run-case "13"
  (lambda ()
    (let ([b (spawn
              (lambda ()
                (note! 'r
                       (hcatch
                        (lambda ()
                          (hcatch (lambda ()
                                    (s10-push-entry! (current-thread) 'e1)
                                    (s10-push-entry! (current-thread) 'e2)
                                    (disable-interrupts)
                                    (deliver-pending! 'fake)
                                    (enable-interrupts)
                                    'not-here)
                                  (lambda (e)
                                    (note! 'h1 (list e (get-mask)
                                                     (length (thread-pending (current-thread)))))
                                    'h1-done))
                          (note! 'after-f1 #t)
                          'f2-body-done)
                        (lambda (e)
                          (note! 'h2 (list e (get-mask)))
                          'h2-done)))
                (note! 'pending (length (thread-pending (current-thread))))))])
      ;; A timer expiry at every catch# landing, between the pop and
      ;; the handler.
      (set-landing-hook! timer-spot!)
      (join b)
      (row "13" "h1-runs" (equal? (seen-of 'h1) '(e1 2 1)) (seen-of 'h1))
      (row "13" "h2-gets-e2" (equal? (seen-of 'h2) '(e2 2)) (seen-of 'h2))
      (row "13" "none-lost"
           (and (eq? (seen-of 'after-f1) 'none) (eq? (seen-of 'r) 'h2-done)
                (eqv? (seen-of 'pending) 0))
           (seen-of 'after-f1) (seen-of 'r) (seen-of 'pending)))))

;;; Case 10b: after a delivery at the timer's marked spot the thread
;;; is still preempted (the spot arms the timer before it escapes)

(define spin-flag #f)

;; Loops until spin-flag is set, at most n times. Gives the count.
(define (spin n)
  (let loop ([i 0])
    (cond
      [spin-flag i]
      [(= i n) i]
      [else (loop (+ i 1))])))

(run-case "10b"
  (lambda ()
    (let* ([n 20000000]
           [t (mk (lambda ()
                    (s10-push-entry! (current-thread) 'tick)
                    (set-timer 1)
                    (let loop ([i 0]) (if (= i 1000) i (loop (+ i 1))))))])
      (set! spin-flag #f)
      (set-scheduler-quantum! 1000000)
      (let ([a (spawn (lambda ()
                        (hcatch (lambda () (ev t))
                                (lambda (e)
                                  (note! 'a e)
                                  (note! 'in-handler #t)
                                  (note! 'spins (spin n))))))]
            ;; B stays runnable until A spins in its handler.
            [b (spawn (lambda ()
                        (wait-until (lambda () (eq? (seen-of 'in-handler) #t)))
                        (set! spin-flag #t)))])
        (join a b)
        (set-scheduler-quantum! 10000000000)
        (row "10b" "b-runs"
             (and (eq? (seen-of 'a) 'tick) (eq? (last-kind) 'timer)
                  (number? (seen-of 'spins)) (< (seen-of 'spins) n))
             (seen-of 'a) (last-kind) (seen-of 'spins))))))

;;; Case 14: woken by a put (the take is done), then killed while
;;; runnable at mask 0: the value is kept, no retry (GHC: woken.hs)

(run-case "14"
  (lambda ()
    (let* ([m (prim:newMVar^)]
           [t (mk (lambda ()
                    (tick! 'pre)
                    (let ([v (prim:takeMVar^ m)])
                      (tick! 'post)
                      v)))]
           [take0 (mvar-op-count 'take)]
           [a (spawn (lambda ()
                       (hcatch (lambda () (note! 'a-r (ev t))) (lambda (e) (note! 'a e) 0))))])
      (wait-until (status-is? a status-blocked-on-mvar))
      (prim:putMVar^ m 42)
      (let ([st (thread-status a)])
        (s10-throw! a 'kill)
        (join a)
        (row "14" "delivered"
             (and (= st status-running) (eq? (seen-of 'a) 'kill) (eq? (seen-of 'a-r) 'none)
                  (eq? (thunk-state t) 'frozen) (eq? (last-kind) 'suspend))
             st (seen-of 'a) (thunk-state t) (last-kind))
        (let ([b (spawn (lambda () (note! 'b (ev t))))])
          (join b)
          (let ([left (call-with-values (lambda () (prim:tryTakeMVar^ m)) list)]
                [cs (append (counts-of '(pre post)) (list (- (mvar-op-count 'take) take0)))])
            (row "14" "value-kept" (eqv? (seen-of 'b) 42) (seen-of 'b))
            (row "14" "no-retry" (and (equal? cs '(1 1 1)) (equal? left '(0 0)))
                 cs left)))))))

;;; Case 15: the raise funnel sets the mask before the escape (A6), so
;;; a real timer at the landing can't deliver a pending entry there

(run-case "15"
  (lambda ()
    (let ([b (spawn
              (lambda ()
                (note! 'r
                       (hcatch
                        (lambda ()
                          (hcatch (lambda ()
                                    (s10-push-entry! (current-thread) 'e2)
                                    (prim:raise^ 'e1))
                                  (lambda (e)
                                    (note! 'h1 (list e (get-mask)
                                                     (length (thread-pending (current-thread)))))
                                    'h1-done))
                          (note! 'after-f1 #t)
                          'f2-body-done)
                        (lambda (e)
                          (note! 'h2 (list e (get-mask)))
                          'h2-done)))
                (note! 'pending (length (thread-pending (current-thread))))))])
      ;; The timer fires at the first check after each landing's pop.
      (set-landing-hook! (lambda () (set-timer 1)))
      (join b)
      (row "15" "h1-runs" (equal? (seen-of 'h1) '(e1 2 1)) (seen-of 'h1))
      (row "15" "h2-gets-e2" (equal? (seen-of 'h2) '(e2 2)) (seen-of 'h2))
      (row "15" "none-lost"
           (and (eq? (seen-of 'after-f1) 'none) (eq? (seen-of 'r) 'h2-done)
                (eqv? (seen-of 'pending) 0))
           (seen-of 'after-f1) (seen-of 'r) (seen-of 'pending)))))

;;; Case 16: killed before it ran (safe point iv): status 17, nothing
;;; run

(run-case "16"
  (lambda ()
    (let ([c (spawn (lambda () (note! 'ran #t)))])
      (s10-throw! c 'kill)
      (join c)
      (row "16" "not-run"
           (and (= (thread-status c) status-died) (eq? (seen-of 'ran) 'none)
                (null? (thread-pending c)) (eq? (last-kind) 'start))
           (thread-status c) (seen-of 'ran) (length (thread-pending c)) (last-kind)))))
