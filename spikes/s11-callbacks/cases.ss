;;; Spike S11: the cases (plan §4). One runtime and one mode per
;;; process.
;;; Usage: scheme --script cases.ss MODE ROOT HERE LIB SIZE
;;;   MODE  fixed, plain-outer, no-disable, strong-hold, no-park,
;;;         exit, os-thread or os-thread-plain (patches.ss)
;;;   ROOT  the repo root, HERE this dir
;;;   LIB   the C helper (libs11.so, built by run.sh)
;;;   SIZE  quick or full (the sizes of plan §5)
;;; stdout: H rows, then K rows: K CASE NAME ok|FAIL VALUES.
;;;
;;; As s10-cont's cases.ss: every caller is a forked thread, main only
;;; forks, waits with bounded yields and checks. exit mode runs case
;;; 5a only and ends with exit 3; the os-thread modes run case 7's
;;; foreign OS thread row only.

(define args (command-line-arguments))
(define mode (string->symbol (car args)))
(define root (cadr args))
(define here (caddr args))
(define lib (cadddr args))
(define full? (string=? (list-ref args 4) "full"))

(load (string-append here "/patches.ss"))
(load (string-append here "/load.ss"))
(load-runtime! root mode here)

(import (vhc runtime thunk) (vhc runtime thread) (vhc runtime sched)
        (vhc runtime control) (vhc runtime exception) (vhc runtime mvar)
        (vhc runtime cont)
        (only (vhc runtime gc) deadlock-step!)
        (only (vhc runtime rts) rts:shutdownHaskellAndExit)
        (only (vhc runtime ffi) current-errno set-current-errno!)
        (only (vhc runtime async) prim:killThread^)
        (only (vhc runtime prims) prims-variant)
        (s11 callback))

(print-load-rows! mode prims-variant)
(load-shared-object lib)

;;; Sizes

(define qsort-n (if full? 1000 64))
(define sweep-step (if full? 1 7))
(define errno-reps (if full? 100000 10000))

;;; Rows

;; v for a row: a thread as thread-N, any other record as its type
;; name.
(define (shown v)
  (cond
    [(pair? v) (cons (shown (car v)) (shown (cdr v)))]
    [(haskell-thread? v) (string->symbol (format "thread-~a" (thread-id v)))]
    [(record? v) (record-type-name (record-rtd v))]
    [(procedure? v) 'procedure]
    [else v]))

(define (row c name ok? . vals)
  (printf "K\t~a\t~a\t~a\t~s\n" c name (if ok? "ok" "FAIL") (shown vals))
  (flush-output-port (current-output-port)))

;;; Counters, seen values

;; Each in a window: a switch must not cut a hashtable op.

(define counts (make-eq-hashtable))
(define seen (make-eq-hashtable))

(define (tick! s)
  (disable-interrupts)
  (hashtable-update! counts s (lambda (n) (+ n 1)) 0)
  (enable-interrupts))

(define (count-of s) (hashtable-ref counts s 0))

(define (note! k v)
  (disable-interrupts)
  (hashtable-set! seen k v)
  (enable-interrupts))

(define (seen-of k) (hashtable-ref seen k 'none))

;;; Haskell-ish helpers

(define (spawn f) (prim:fork^ (lambda (s) (f) 0)))

(define (catch-haskell io h) (prim:catch^ (lambda (s) (io)) (lambda (e s) (h e))))

(define (mask-async io) (prim:maskAsyncExceptions^ (lambda (s) (io))))

(define (get-mask) (prim:getMaskingState^))

;; A thunk that runs (body), and forcing it.
(define (make-lazy body) (make-thunk1 (lambda (t fv1) (body)) 0))

(define (force-lazy x) (force-thunk x))

(define (me) (current-thread))

(define (handlers) (thread-handlers (current-thread)))

(define (metacont) (thread-metacont (current-thread)))

(define (new-mvar) (prim:newMVar^))
(define (take m) (prim:takeMVar^ m))
(define (put m v) (prim:putMVar^ m v))

;; d non-tail frames, then (f).
(define (deep d f) (if (= d 0) (f) (+ 1 (deep (- d 1) f))))

;; Burns about n ticks.
(define (burn n) (let loop ([i n]) (unless (= i 0) (loop (- i 1)))))

;;; Waiting, bounded

(define wait-limit 20000)

(define (wait-until/limit pred limit)
  (let loop ([n 0])
    (cond
      [(pred) #t]
      [(= n limit) #f]
      [else (prim:yield^) (loop (+ n 1))])))

(define (wait-until pred) (wait-until/limit pred wait-limit))

(define (done? t)
  (let ([s (thread-status t)]) (or (= s status-finished) (= s status-died))))

(define (join . ts) (wait-until (lambda () (for-all done? ts))))

(define (join-long . ts)
  (wait-until/limit (lambda () (for-all done? ts)) 2000000))

(define (interrupts-on?)
  (let ([n (disable-interrupts)])
    (enable-interrupts)
    (= n 1)))

;; Runs (f) in a forked thread, waits. Gives its value, or 'none.
(define (in-thread f)
  (note! 'in-thread 'none)
  (let ([t (spawn (lambda () (note! 'in-thread (f))))])
    (join-long t)
    (seen-of 'in-thread)))

;;; Errors in forked threads

;; Recorded, then the thread dies (handle-uncaught!). A stale foreign
;; context error lands here: it goes to the handler of the context
;; that returns (plan §0).

(define errors '())

(define (text-of c)
  (format "~s"
          (cond
            [(haskell-exception? c)
             (list 'haskell (shown (haskell-exception-payload c)))]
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
           (disable-interrupts)
           (set! errors (cons (text-of c) errors))
           (enable-interrupts)
           (handle-uncaught! c (lambda (c) (thread-exit! status-died))))
         (old-handler c)))))

(define (has-substring? s sub)
  (let ([n (string-length s)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring s i (+ i m)) sub) #t]
        [else (loop (+ i 1))]))))

;; Takes the errors that contain text out of the list. Gives them.
(define (take-errors! text)
  (let-values ([(hit rest) (partition (lambda (e) (has-substring? e text)) errors)])
    (set! errors rest)
    hit))

(define (stale-errors) (filter (lambda (e) (has-substring? e "stale")) errors))

;;; The C side

;; Callbacks of the helper: (x frame) -> int64. f gets x and the
;; state token.
(define cb2-types '(integer-64 iptr))
(define (callback f) (make-callback/frame f cb2-types 'integer-64))

;; Safe calls (the mode's convention, with the hooks).
(define c-call1 (safe-call "s11_call1" '(uptr integer-64) 'integer-64))
(define c-qsort (safe-call "qsort" '(uptr size_t size_t uptr) 'void))
(define c-errno-at-entry (safe-call "s11_errno_at_entry" '() 'int))
(define c-set-errno (safe-call "s11_set_errno" '(int) 'int))
(define c-errno-around (safe-call "s11_errno_around" '(uptr int int) 'int))
(define c-in-pthread (safe-call "s11_call_in_pthread" '(uptr) 'integer-64))

;; Unsafe: no hooks.
(define c-call1-raw (raw-call "s11_call1" '(uptr integer-64) 'integer-64))
(define c-sp (raw-call "s11_sp" '() 'uptr))

;;; Running a case

(define (reset-case!)
  (set! errors '())
  (hashtable-clear! counts)
  (hashtable-clear! seen)
  (reset-incall-counts!)
  (set-entry-hook! (lambda () #f))
  (set-start-hook! void))

;; Runs case c: (f) prints its rows. Then the rows every case has:
;; main's state clean, no errors, interrupts on, the incall stack
;; empty, no order violation. Then the reset.
(define (run-case c f)
  (reset-case!)
  (guard (e [#t
             (let loop () (unless (= 0 (enable-interrupts)) (loop)))
             (row c "crash" #f (text-of e))])
    (f))
  (set-scheduler-quantum! 10000000000)
  (row c "clean"
       (and (null? (handlers)) (null? (metacont)) (not (update-list-head))
            (= (get-mask) 0))
       (length (handlers)) (length (metacont)) (get-mask))
  (row c "no-errors" (null? errors)
       (length errors) (list-head errors (min 3 (length errors))))
  (row c "interrupts-on" (interrupts-on?))
  (row c "incalls-empty" (= (incall-depth) 0) (incall-depth))
  (row c "order-violations" (= (incall-count 'order-violations) 0)
       (incall-count 'order-violations))
  (reset-case!)
  (reset-haskell-state!)
  (reset-incalls!))

;; One fork at the top level first: the portable variant takes the
;; base continuation here.
(set-scheduler-quantum! 10000000000)
(join (spawn void))

;; Main, held strongly: case 8 blocks it.
(define main-t (me))

;;; The link walk (s10-cont's)

;; Segments and words from k down.
(define (walk k)
  (let loop ([k k] [w 0] [n 0])
    (if (eq? k #%$null-continuation)
        (list n w)
        (loop (#%$continuation-link k)
              (fx+ w (#%$continuation-stack-clength k))
              (fx+ n 1)))))

;; The links from k down, $null-continuation left out.
(define (links k)
  (let loop ([k k] [acc '()])
    (if (eq? k #%$null-continuation)
        (reverse acc)
        (loop (#%$continuation-link k) (cons k acc)))))

(define (here-k) (call/cc (lambda (k) k)))

;;; csug's with-exit-proc

;; From csug (Continuations and Foreign Calls), as written there:
;; call/cc, but the continuation also resets the C stack.
(define with-exit-proc
  (lambda (p)
    (define th (lambda () (call/cc p)))
    (define-ftype ->ptr (function () ptr))
    (let ([fptr (make-ftype-pointer ->ptr th)])
      (let ([v ((ftype-ref ->ptr () fptr))])
        (unlock-object
         (foreign-callable-code-object
          (ftype-pointer-address fptr)))
        v))))

;;; The sweep (cases 3d and 7)

;; Two callers burn off ticks, then call back into entry, at -C0, for
;; off over 0..999 by sweep-step. Gives (runs short): the runs, and
;; those where a caller did not get k + 1.
(define (sweep entry)
  (set-scheduler-quantum! 0)
  (let loop ([off 0] [short 0] [runs 0])
    (if (>= off 1000)
        (begin
          (set-scheduler-quantum! 10000000000)
          (list runs short))
        (let* ([done 0]
               [caller (lambda (k)
                         (spawn (lambda ()
                                  (burn off)
                                  (when (= (c-call1 entry k) (+ k 1))
                                    (disable-interrupts)
                                    (set! done (+ done 1))
                                    (enable-interrupts)))))]
               [a (caller 1)]
               [b (caller 2)])
          (join-long a b)
          (loop (+ off sweep-step) (if (= done 2) short (+ short 1)) (+ runs 1))))))

;;; Case 1: a qsort comparator

(define (case-1)
  (run-case "1"
    (lambda ()
      (let* ([n qsort-n]
             [arr (foreign-alloc (* 8 n))]
             [busy-a 0]
             [busy-b 0]
             [stop? #f]
             [snap #f]
             [ids (make-eqv-hashtable)]
             [ncmp 0]
             [moved 0]
             [switched 0])
        (define (busy which)
          (spawn (lambda ()
                   (let spin ()
                     (unless stop?
                       (if (eq? which 'a)
                           (set! busy-a (+ busy-a 1))
                           (set! busy-b (+ busy-b 1)))
                       (spin))))))
        (define (cmp pa pb s)
          (let ([x (foreign-ref 'integer-64 pa 0)]
                [y (foreign-ref 'integer-64 pb 0)])
            (disable-interrupts)
            (when (and snap (not (= (car snap) busy-a)) (not (= (cdr snap) busy-b)))
              (set! moved (+ moved 1)))
            (hashtable-set! ids (thread-id (current-thread)) #t)
            (set! ncmp (+ ncmp 1))
            (enable-interrupts)
            (let-values ([(e0 s0) (timer-counts)])
              (burn 2000)
              (let-values ([(e1 s1) (timer-counts)])
                (unless (= s0 s1) (set! switched (+ switched 1)))))
            (cond [(< x y) -1] [(> x y) 1] [else 0])))
        (let fill ([i 0])
          (when (< i n)
            (foreign-set! 'integer-64 arr (* 8 i) (- (mod (* i 7919) 1009) 500))
            (fill (+ i 1))))
        (set-entry-hook! (lambda () (set! snap (cons busy-a busy-b)) #f))
        (set-scheduler-quantum! 0)
        (let* ([entry (make-callback cmp '(uptr uptr) 'int)]
               [a (busy 'a)]
               [b (busy 'b)]
               [r (in-thread
                   (lambda ()
                     (let ([t (me)])
                       (c-qsort arr n 8 entry)
                       (list (eq? (me) t) (thread-status t)))))])
          (set! stop? #t)
          (join a b)
          (set-scheduler-quantum! 10000000000)
          (free-callback! entry)
          (let ([sorted? (let check ([i 1])
                           (or (>= i n)
                               (and (<= (foreign-ref 'integer-64 arr (* 8 (- i 1)))
                                        (foreign-ref 'integer-64 arr (* 8 i)))
                                    (check (+ i 1)))))])
            (row "1" "sorted" sorted? n)
            (row "1" "fresh-thread-each" (and (> ncmp 0) (= (hashtable-size ids) ncmp))
                 ncmp (hashtable-size ids))
            (row "1" "back-of-queue" (and (> ncmp 0) (= moved ncmp)) moved ncmp)
            (row "1" "switch-inside" (> switched 0) switched)
            (row "1" "caller-state" (equal? r (list #t status-running)) r)
            (foreign-free arr)))))))

;;; Case 3: LIFO

;; Appends name to the order list in a window.
(define (note-order! name)
  (disable-interrupts)
  (note! 'order (cons name (let ([o (seen-of 'order)]) (if (pair? o) o '()))))
  (enable-interrupts))

;; 3a: helper -> f1 -> helper -> f2. Each level blocks on an MVar that
;; a filler fills once it saw the level's callback thread at status 1.
(define (case-3a)
  (define (blocked-level x)
    (let ([m (new-mvar)] [t (me)])
      (spawn (lambda ()
               (when (wait-until (lambda () (= (thread-status t) status-blocked-on-mvar)))
                 (tick! 'saw-blocked))
               (put m x)))
      (take m)))
  (let* ([f2 (callback (lambda (x s) (* 2 (blocked-level x))))]
         [f1 (callback (lambda (x s) (+ (blocked-level x) (c-call1 f2 (+ x 10)))))]
         [r (in-thread (lambda () (c-call1 f1 1)))])
    ;; f2(11) = 22, call1 = 23; f1(1) = 1 + 23 = 24; call1 = 25.
    (row "3" "nested-values" (eqv? r 25) r)
    (row "3" "max-depth" (= (incall-count 'max-depth) 2) (incall-count 'max-depth))
    (row "3" "blocked-each-level" (= (count-of 'saw-blocked) 2) (count-of 'saw-blocked))
    (free-callback! f1)
    (free-callback! f2)))

;; 3b: A's callback ends while B's level is above it. Its result
;; parks. A parked thread is finished: status 16, and a kill of it
;; is a no-op (GHC's finished thread).
(define (case-3b)
  (let* ([a-cb #f]
         [kill-status #f]
         [fa (callback (lambda (x s)
                         (set! a-cb (me))
                         (wait-until (lambda () (= (incall-depth) 2)))
                         100))]
         [fb (callback (lambda (x s)
                         (wait-until (lambda () (>= (incall-count 'parks) 1)))
                         (when (>= (incall-count 'parks) 1)
                           (set! kill-status (thread-status a-cb))
                           (prim:killThread^ a-cb 'kill))
                         200))]
         [a (spawn (lambda ()
                     (note! 'a (c-call1 fa 1))
                     (note-order! 'A)))]
         [b (spawn (lambda ()
                     (wait-until (lambda () (= (incall-depth) 1)))
                     (note! 'b (c-call1 fb 2))
                     (note-order! 'B)))])
    (join-long a b)
    (let ([order (let ([o (seen-of 'order)]) (if (pair? o) (reverse o) o))])
      (row "3" "parked" (>= (incall-count 'parks) 1) (incall-count 'parks))
      (row "3" "return-order" (equal? order '(B A)) order)
      (row "3" "values-b" (and (eqv? (seen-of 'a) 101) (eqv? (seen-of 'b) 201))
           (seen-of 'a) (seen-of 'b))
      (row "3" "parked-is-finished" (eqv? kill-status status-finished) kill-status))
    (free-callback! fa)
    (free-callback! fb)))

;; 3c: when B's level pops, A's returner is queued; B makes a new
;; level before it runs, so it parks again.
(define (case-3c)
  (let* ([fa (callback (lambda (x s) (wait-until (lambda () (= (incall-depth) 2))) 100))]
         [fb (callback (lambda (x s)
                         (wait-until (lambda () (>= (incall-count 'parks) 1)))
                         200))]
         [fc (callback (lambda (x s)
                         (wait-until (lambda () (>= (incall-count 'reparks) 1)))
                         300))]
         [a (spawn (lambda () (note! 'a (c-call1 fa 1))))]
         [b (spawn (lambda ()
                     (wait-until (lambda () (= (incall-depth) 1)))
                     (let* ([x (c-call1 fb 2)] [y (c-call1 fc 3)])
                       (note! 'b (list x y)))))])
    (join-long a b)
    (row "3" "reparks" (>= (incall-count 'reparks) 1) (incall-count 'reparks))
    (row "3" "values-c" (and (eqv? (seen-of 'a) 101) (equal? (seen-of 'b) '(201 301)))
         (seen-of 'a) (seen-of 'b))
    (row "3" "no-stale-c" (null? (stale-errors)) (length (stale-errors)))
    (free-callback! fa)
    (free-callback! fb)
    (free-callback! fc)))

;; 3d: the sweep with a body that burns 2000 ticks.
(define (case-3d)
  (let* ([fb (callback (lambda (x s) (burn 2000) x))]
         [r (sweep fb)])
    (row "3" "sweep-finished" (= (cadr r) 0) r)
    (row "3" "sweep-no-stale" (null? (stale-errors)) (length (stale-errors)))
    (row "3" "sweep-order" (= (incall-count 'order-violations) 0)
         (incall-count 'order-violations))
    (row "3" "sweep-parks" (> (incall-count 'parks) 0) (incall-count 'parks))
    (free-callback! fb)))

;; 3e: 50 nested levels.
(define (case-3e)
  (letrec* ([f (lambda (x s) (if (= x 0) 0 (c-call1 entry (- x 1))))]
            [entry (callback f)])
    (let ([r (in-thread (lambda () (c-call1 entry 50)))])
      (row "3" "nested-50" (and (eqv? r 51) (= (incall-count 'max-depth) 51)
                                (= (incall-count 'order-violations) 0))
           r (incall-count 'max-depth)))
    (free-callback! entry)))

(define (case-3)
  (run-case "3"
    (lambda ()
      (case-3a)
      (for-each (lambda (f)
                  (reset-incall-counts!)
                  (hashtable-clear! seen)
                  (f))
                (list case-3b case-3c case-3d case-3e)))))

;;; Case 2: a child forked in the callback outlives it

(define (case-2)
  (run-case "2"
    (lambda ()
      (let* ([k 50]
             [m (new-mvar)]
             [progress 0]
             [at-return #f]
             [f (callback (lambda (x s)
                            (spawn (lambda ()
                                     (let loop ([i 0])
                                       (when (< i k)
                                         (set! progress (+ i 1))
                                         (prim:yield^)
                                         (loop (+ i 1))))
                                     (put m 42)))
                            x))]
             [r (in-thread (lambda ()
                             (let ([v (c-call1 f 1)])
                               (set! at-return progress)
                               (list v (take m)))))])
        (row "2" "child-after-return" (and (number? at-return) (< at-return k))
             at-return k)
        (row "2" "value" (equal? r '(2 42)) r)
        (free-callback! f)))))

;;; Case 4: a callback thread blocks on an MVar another thread fills

;; What the caller saw right after the call: is it still current, is
;; the head the one before the call, the live state before C returned
;; (a return-state, or #f), the head before, errno after.
(define-record-type after-call
  (fields current? same-head? before-c head errno)
  (nongenerative s11:after-call)
  (sealed #t))

(define (case-4)
  (run-case "4"
    (lambda ()
      (let* ([m (new-mvar)]
             [caller #f]
             [third #f]
             [status-seen #f]
             [third-seen #f]
             [state #f]
             [f (callback (lambda (x s) (take m)))]
             [th (make-lazy (lambda ()
                              (set! caller (me))
                              (set-current-errno! 42)
                              (let* ([h (update-list-head)]
                                     [v (c-call1 f 1)])
                                (set! state (make-after-call (eq? (me) caller)
                                                             (eq? (update-list-head) h)
                                                             (last-return-state) h
                                                             (current-errno)))
                                v)))])
        ;; The filler: once the caller is in C (10) and the third thread
        ;; waits on the thunk (2).
        (spawn (lambda ()
                 (wait-until (lambda ()
                               (and caller third (= (thread-status caller) 10)
                                    (= (thread-status third)
                                       status-blocked-on-black-hole))))
                 (set! status-seen (and caller (thread-status caller)))
                 (set! third-seen (and third (thread-status third)))
                 (put m 7)))
        (let ([c (spawn (lambda () (note! 'caller (force-lazy th))))])
          (wait-until (lambda () (and caller (= (thread-status caller) 10))))
          (set! third (spawn (lambda () (note! 'third (force-lazy th)))))
          (join-long c third)
          (row "4" "value" (eqv? (seen-of 'caller) 8) (seen-of 'caller))
          (row "4" "caller-status-10" (eqv? status-seen 10) status-seen)
          (let* ([rs (and state (after-call-before-c state))]
                 [before-c (and rs
                                (list (eq? (return-state-thread rs) caller)
                                      (eq? (return-state-head rs) (after-call-head state))
                                      (return-state-errno rs)))])
            (row "4" "state-after"
                 (and state (after-call-current? state) (after-call-same-head? state)
                      (equal? before-c '(#t #t 42)))
                 (and state
                      (list (after-call-current? state) (after-call-same-head? state)))
                 before-c
                 (and state (after-call-errno state))))
          (row "4" "blackhole-wait" (and (eqv? (seen-of 'third) 8) (eqv? third-seen 2))
               (seen-of 'third) third-seen))
        (free-callback! f)))))

;;; Case 5: the reset by main (5a runs in exit mode)

;; A caller whose callback notes its helper frame, then blocks for
;; good. Main waits a little, then does the tool reset. Gives the
;; frame.
(define (abandon!)
  (let* ([fr #f]
         [f (make-callback (lambda (x frame s) (set! fr frame) (take (new-mvar)))
                           cb2-types 'integer-64)]
         [t (spawn (lambda () (c-call1 f 1)))]
         [ended? (wait-until/limit (lambda () (done? t)) 50)])
    (reset-haskell-state!)
    (reset-incalls!)
    (and (not ended?) fr)))

;; 100 runs of (f), in order: (value . main's C sp after it).
(define (cycles f)
  (let loop ([i 0] [acc '()])
    (if (= i 100)
        (reverse acc)
        (let* ([v (f)] [sp (c-sp)])
          (loop (+ i 1) (cons (cons v sp) acc))))))

;; Bytes per cycle the addresses went down (the C stack grows down).
(define (growth xs)
  (if (for-all number? xs)
      (inexact (/ (- (car xs) (car (last-pair xs))) (- (length xs) 1)))
      'n/a))

;; One 5d cycle: abandon! inside with-exit-proc, the escape through it.
(define (abandon-under-exit-proc!)
  (let ([fr (with-exit-proc
             (lambda (k)
               (let* ([fr #f]
                      [f (make-callback
                          (lambda (x frame s) (set! fr frame) (take (new-mvar)))
                          cb2-types 'integer-64)]
                      [t (spawn (lambda () (c-call1 f 1)))])
                 (wait-until/limit (lambda () (done? t)) 50)
                 (k fr))))])
    (reset-haskell-state!)
    (reset-incalls!)
    fr))

(define (case-5)
  (run-case "5"
    (lambda ()
      ;; 5b
      (let ([fr (abandon!)])
        (row "5" "abandoned" (number? fr) fr))
      (let* ([g (callback (lambda (x s) (* x 3)))]
             [r (in-thread (lambda () (c-call1 g 5)))])
        (row "5" "new-callback-after-reset" (eqv? r 16) r)
        (free-callback! g))
      ;; 5c: the C stack grows by the abandoned frames. Per cycle: the
      ;; helper's frame, and main's C sp after the reset.
      (let* ([frs (cycles abandon!)]
             [ok? (for-all (lambda (p) (number? (car p))) frs)])
        (row "5" "sp-growth-per-abandon" ok? (growth (map car frs)) (growth (map cdr frs))
             'bytes))
      ;; 5d: the same, each cycle under with-exit-proc.
      (let* ([frs (cycles abandon-under-exit-proc!)]
             [ok? (for-all (lambda (p) (number? (car p))) frs)]
             [g (and ok? (growth (map car frs)))])
        (row "5" "exit-proc-sp-growth" (and ok? (= g 0) (= (growth (map cdr frs)) 0))
             g (growth (map cdr frs)) 'bytes))
      (let* ([g (callback (lambda (x s) (* x 3)))]
             [r (in-thread (lambda () (c-call1 g 6)))])
        (row "5" "callback-after-exit-proc" (eqv? r 19) r)
        (free-callback! g)))))

;;; Case 6: a fresh context

;; What the callback thread saw: no link shared with kc's chain
;; (disjoint?), the link counts, the walks of its own k and of kc.
(define-record-type chains
  (fields disjoint? kc-links own-links own-walk kc-walk)
  (nongenerative s11:chains)
  (sealed #t))

(define (case-6-control0)
  (let* ([tag (prim:newPromptTag^)]
         [caught #f]
         [f (callback (lambda (x s)
                        (catch-haskell
                         (lambda () (prim:control0^ tag (lambda (k) (lambda (s) 0))) 1)
                         (lambda (e) (set! caught e) 2))))]
         [r (in-thread
             (lambda ()
               (let* ([mc0 #f] [mc1 #f]
                      [v (prim:prompt^ tag (lambda (s)
                                             (set! mc0 (metacont))
                                             (let ([v (c-call1 f 1)])
                                               (set! mc1 (metacont))
                                               v)))])
                 (list v (eq? mc0 mc1)))))])
    (row "6" "control0-no-prompt" (and (equal? r '(3 #t)) caught) r caught)
    (free-callback! f)))

;; call/cc in the callback thread: no link shared with kc's chain, but
;; the links every thread has (portable: the base continuation the
;; first fork took under main).
(define (case-6-callcc)
  (let* ([res #f]
         [base (in-thread (lambda () (links (here-k))))]
         [own? (lambda (l) (not (memq l base)))]
         [f (callback (lambda (x s)
                        (let* ([kc (top-incall-kc)] [mine (here-k)]
                               [kl (links kc)] [ml (filter own? (links mine))])
                          (set! res
                            (make-chains (not (exists (lambda (l) (memq l kl)) ml))
                                         (length kl) (length ml)
                                         (walk mine) (walk kc)))
                          0)))]
         [r (in-thread (lambda () (deep 10000 (lambda () (c-call1 f 1)))))])
    (row "6" "callcc-disjoint" (and res (chains-disjoint? res) (eqv? r 10001))
         (and res (list (chains-kc-links res) (chains-own-links res)))
         'kc-walk (and res (chains-kc-walk res)))
    (row "6" "callcc-small" (and res (< (cadr (chains-own-walk res)) 2000))
         (and res (chains-own-walk res)))
    (free-callback! f)))

;; -K, internal only (the portable walk gives no count). The walk of a
;; 10^5-deep recursion in a callback whose caller is 3 x 10^5 deep,
;; against the same in a plain thread: counting the caller's frames
;; would give about 4x. (The walk misses up to one segment, about 8000
;; words: why 10^5.) Then a real StackOverflow in a callback thread:
;; with a limit of 20000 words, a 1000-deep callback under a 3 x 10^4
;; deep caller (more words than the limit) burns ticks and gets none;
;; a 10^5-deep one gets it. Only StackOverflow counts (the placeholder:
;; base is not loaded); any other exception fails the row.
(define (case-6-k)
  (define (measure)
    (deep 100000 (lambda () (thread-stack-words (me) (most-positive-fixnum)))))
  (define (overflowed? depth)
    (catch-haskell (lambda ()
                     (set-stack-limit-words! 20000)
                     (prim:yield^)
                     (deep depth (lambda () (burn 100000) 0))
                     (set-stack-limit-words! 0)
                     #f)
                   (lambda (e)
                     (set-stack-limit-words! 0)
                     (if (eq? e 'StackOverflow) #t (list 'other e)))))
  (let* ([in-cb #f]
         [small #f]
         [big #f]
         [f (callback (lambda (x s) (set! in-cb (- (measure) 100000)) 0))]
         [g (callback (lambda (x s)
                        (set! small (overflowed? 1000))
                        (set! big (overflowed? 100000))
                        0))]
         [plain (in-thread (lambda () (- (measure) 100000)))])
    (in-thread (lambda () (deep 300000 (lambda () (c-call1 f 1)))))
    (in-thread (lambda () (deep 30000 (lambda () (c-call1 g 1)))))
    (row "6" "K-walk" (and (number? in-cb) (number? plain) (> plain 0)
                           (<= 0.5 (/ in-cb plain) 2))
         in-cb plain)
    (row "6" "K-overflow" (and (eq? small #f) (eq? big #t)) small big)
    (free-callback! f)
    (free-callback! g)))

;; The mask: fresh in the callback, the caller's back after.
(define (case-6-mask)
  (let* ([inside #f]
         [f (callback (lambda (x s) (set! inside (get-mask)) 0))]
         [r (in-thread (lambda ()
                         (mask-async (lambda ()
                                       (let* ([m0 (get-mask)] [v (c-call1 f 1)])
                                         (list m0 (get-mask)))))))])
    (row "6" "mask-fresh"
         (and (eqv? inside 0) (pair? r) (= (car r) (cadr r)) (> (car r) 0))
         inside r)
    (free-callback! f))
  (let* ([f (callback (lambda (x s) (mask-async (lambda () (get-mask)))))]
         [r (in-thread (lambda ()
                         (catch-haskell (lambda ()
                                          (let* ([h0 (handlers)] [v (c-call1 f 1)])
                                            (list (eq? h0 (handlers)) v)))
                                        (lambda (e) 'caught))))])
    (row "6" "mask-inside" (and (pair? r) (car r)) r)
    (free-callback! f)))

(define (case-6)
  (run-case "6"
    (lambda ()
      (case-6-control0)
      (case-6-callcc)
      (if (eq? prims-variant 'internal)
          (case-6-k)
          (begin
            (row "6" "K-walk" #t 'n/a)
            (row "6" "K-overflow" #t 'n/a)))
      (case-6-mask))))

;;; Case 7: the timer at callable entry

;; A yields at the entry, before the bookkeeping; B enters meanwhile.
;; In fixed the yield moves to the callback thread's start, so the
;; row can't fail there: entry-count is fixed's evidence.
(define (case-7-yield)
  (let* ([a-th #f]
         [a-yielded? #f]
         [fa (callback (lambda (x s) 10))]
         [fb (callback (lambda (x s) 20))])
    (set-entry-hook! (lambda ()
                       (and (eq? (current-thread) a-th) (not a-yielded?)
                            (begin (set! a-yielded? #t) #t))))
    (let* ([a (spawn (lambda () (set! a-th (me)) (note! 'a (c-call1 fa 1))))]
           [b (spawn (lambda ()
                       (wait-until (lambda () a-yielded?))
                       (note! 'b (c-call1 fb 2))))])
      (join-long a b)
      (set-entry-hook! (lambda () #f))
      (row "7" "yield-before-bookkeeping"
           (and (eqv? (seen-of 'a) 11) (eqv? (seen-of 'b) 21) (null? (stale-errors))
                (= (incall-count 'order-violations) 0))
           (seen-of 'a) (seen-of 'b) (length (stale-errors))
           (incall-count 'order-violations)))
    (free-callback! fa)
    (free-callback! fb)))

;; The timer itself: A arms it n ticks ahead right before its call,
;; for n in 1..60, with B runnable. Some n makes it expire at the
;; callable wrapper's check (no-disable only: with
;; __disable_interrupts that check is not there).
(define (case-7-timer)
  (let ([v0 (incall-count 'order-violations)]
        [s0 (length (stale-errors))]
        [fa (callback (lambda (x s) 10))]
        [fb (callback (lambda (x s) 20))])
    (let loop ([n 1] [short 0])
      (if (> n 60)
          (let ([v (- (incall-count 'order-violations) v0)]
                [st (- (length (stale-errors)) s0)])
            (row "7" "timer-at-entry" (and (= v 0) (= st 0) (= short 0)) v st short))
          (let* ([go? #f]
                 [a (spawn (lambda ()
                             (set! go? #t)
                             (set-timer n)
                             (note! 'a (c-call1 fa 1))))]
                 [b (spawn (lambda ()
                             (wait-until (lambda () go?))
                             (note! 'b (c-call1 fb 2))))])
            (hashtable-delete! seen 'a)
            (hashtable-delete! seen 'b)
            (join-long a b)
            (loop (+ n 1)
                  (if (and (eqv? (seen-of 'a) 11) (eqv? (seen-of 'b) 21))
                      short
                      (+ short 1))))))
    (free-callback! fa)
    (free-callback! fb)))

;; The sweep with a leaf body. Information only in no-disable.
(define (case-7-sweep)
  (let* ([v0 (incall-count 'order-violations)]
         [s0 (length (stale-errors))]
         [p0 (incall-count 'parks)]
         [fb (callback (lambda (x s) x))]
         [info? (eq? cb-mode 'no-disable)]
         [r (sweep fb)]
         [v (- (incall-count 'order-violations) v0)]
         [st (- (length (stale-errors)) s0)])
    (row "7" "sweep-order" (or info? (= v 0)) v r)
    (row "7" "sweep-parks" (or info? (> (- (incall-count 'parks) p0) 0))
         (- (incall-count 'parks) p0))
    (row "7" "sweep-stale" (or info? (= st 0)) st)
    (free-callback! fb)))

;; A callback from inside a window: refused, never runs.
(define (case-7-window)
  (let* ([ran? #f]
         [r0 (incall-count 'refused)]
         [f (callback (lambda (x s) (set! ran? #t) 5))]
         [r (in-thread (lambda ()
                         (disable-interrupts)
                         (let ([v (c-call1-raw f 1)])
                           (enable-interrupts)
                           v)))])
    (row "7" "in-window-refused"
         (and (eqv? r (+ callback-marker 1)) (not ran?)
              (= (- (incall-count 'refused) r0) 1))
         r ran?)
    (free-callback! f)))

(define (case-7)
  (run-case "7"
    (lambda ()
      (case-7-yield)
      (case-7-timer)
      (case-7-sweep)
      (row "7" "entry-count"
           (and (> (incall-count 'entries) 0) (= (incall-count 'entry-bad) 0))
           (incall-count 'entries) (incall-count 'entry-bad))
      (case-7-window))))

;;; Case 8: the holds

(define (case-8)
  (run-case "8"
    (lambda ()
      (let* ([done (new-mvar)]
             [gave-up? #f]
             [caught #f]
             [kept? #f]
             [caller-w #f]
             [f (callback (lambda (x s)
                            (catch-haskell
                             (lambda () (take (new-mvar)) 1)
                             (lambda (e)
                               (set! caught e)
                               (set! kept?
                                 (and caller-w (haskell-thread? (car caller-w))))
                               9))))])
        (set-deadlock-hooks!
         deadlock-step!
         (lambda ()
           (set! gave-up? #t)
           (let ([t (top-incall-thread)])
             (when t (raise-in! t #f (blocked-on-mvar-value) blocked-on-mvar-message)))))
        (set! caller-w
          (weak-cons (spawn (lambda () (note! 'r (c-call1 f 1)) (put done 0))) #f))
        (take done)
        (set-deadlock-hooks! #f #f)
        (row "8" "resurrected" (and caught (not gave-up?) (eqv? (seen-of 'r) 10))
             caught (seen-of 'r))
        (row "8" "caller-kept" (eq? kept? #t) kept?)
        (row "8" "no-give-up" (not gave-up?) gave-up?)
        (free-callback! f)))))

;;; Case 9: errno

(define (case-9)
  (run-case "9"
    (lambda ()
      (let ([r (in-thread
                (lambda ()
                  (let loop ([i 0] [bad 0])
                    (if (= i errno-reps)
                        bad
                        (begin
                          (set-current-errno! (mod i 1000))
                          (loop (+ i 1)
                                (if (= (c-errno-at-entry) (mod i 1000))
                                    bad
                                    (+ bad 1))))))))])
        (row "9" "reaches-c" (eqv? r 0) r errno-reps))
      (let ([r (in-thread (lambda ()
                            (set-current-errno! 0)
                            (c-set-errno 77)
                            (current-errno)))])
        (row "9" "back" (eqv? r 77) r))
      (let* ([fresh #f]
             [f (callback (lambda (x s)
                            (set! fresh (current-errno))
                            (set-current-errno! 99)
                            0))]
             [r (in-thread (lambda ()
                             (set-current-errno! 5)
                             (let ([at-c (c-errno-around f 55 66)])
                               (list at-c (current-errno)))))])
        (row "9" "after-callback" (and (pair? r) (eqv? (cadr r) 66)) r)
        (row "9" "callback-fresh" (eqv? fresh 0) fresh)
        (row "9" "seen-by-c" #t (and (pair? r) (car r)))
        ;; A thread that keeps 13 while another does safe calls and
        ;; callbacks, 10^3 switches each.
        (let* ([bad 0]
               [o (spawn (lambda ()
                           (set-current-errno! 13)
                           (let loop ([i 0])
                             (when (< i 1000)
                               (unless (= (current-errno) 13) (set! bad (+ bad 1)))
                               (prim:yield^)
                               (loop (+ i 1))))))]
               [c (spawn (lambda ()
                           (let loop ([i 0])
                             (when (< i 1000)
                               (set-current-errno! i)
                               (c-set-errno (+ i 1))
                               (c-errno-around f 1 2)
                               (prim:yield^)
                               (loop (+ i 1))))))])
          (join-long o c)
          (row "9" "other-thread" (and (= bad 0) (done? o) (done? c)) bad))
        (free-callback! f)))))

;;; Case 5a (exit mode): exit from level 2, another thread runnable

(define (case-5a)
  (row "5a" "start" #t)
  (let* ([f2 (callback (lambda (x s)
                         (row "5a" "level-2" (= (incall-depth) 2) (incall-depth))
                         (spawn (lambda () (row "5a" "other-thread-ran" #t)))
                         (rts:shutdownHaskellAndExit 3 0)
                         0))]
         [f1 (callback (lambda (x s) (c-call1 f2 x)))])
    (in-thread (lambda () (c-call1 f1 1)))
    (row "5a" "not-reached" #f)))

;;; Case 7's foreign OS thread (the os-thread modes)

(define (case-7-os)
  (run-case "7"
    (lambda ()
      (let* ([ran? #f]
             [f (callback (lambda (x s) (set! ran? #t) 5))])
        (row "7" "foreign-os-thread-start" #t cb-mode)
        (let ([r (in-thread (lambda () (c-in-pthread f)))])
          (row "7" "foreign-os-thread"
               (and (eqv? r callback-marker) (not ran?) (= (incall-count 'os-refused) 1))
               r ran? (incall-count 'os-refused)))
        (free-callback! f)))))

(case mode
  [(fixed plain-outer no-disable strong-hold no-park)
   (for-each (lambda (f) (f))
             (list case-1 case-3 case-2 case-4 case-5 case-6 case-7 case-8 case-9))]
  [(exit) (case-5a)]
  [(os-thread os-thread-plain) (case-7-os)]
  [else (printf "H\terror\tmode\t~a\n" mode) (exit 2)])

(flush-output-port (current-output-port))
