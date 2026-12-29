;;; Tests for callbacks: the incall levels of (vhc runtime callback)
;;; (Note [Incall levels] there), through make-callback-entry. An rt-
;;; test: it runs against both variants.
;;;
;;; As rt-sched.ss: main forks the callers, waits with bounded yields
;;; and checks. Every caller is a forked thread, so a broken return
;;; leaves a child stuck at 10, not main: a check fails and the reset
;;; cleans up. The C side is libc's qsort (safe and unsafe), and
;;; foreign procedures on our own entries (direct): an unsafe one
;;; starts the callable at count 1, a safe one (between sched's
;;; hooks, as ffi's wrapper) at count 2. hs-main's cases (main's
;;; wait, the death exit) run in a child process.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime callback)
        (vhc runtime thread)
        (vhc runtime thunk)
        (only (vhc runtime sched) prim:fork^ prim:yield^ safe-call-enter!
              safe-call-leave! set-scheduler-quantum! timer-counts set-deadlock-hooks!
              raise-in!)
        (only (vhc runtime ffi) foreign-call current-errno set-current-errno!
              call-c-finalizer c-finalizer-running?)
        (only (vhc runtime mvar) prim:newMVar^ prim:takeMVar^ prim:putMVar^)
        (only (vhc runtime async) prim:killThread^)
        (only (vhc runtime control) prim:maskAsyncExceptions^ prim:getMaskingState^)
        (only (vhc runtime cont) prim:newPromptTag^ prim:prompt^ prim:control0^)
        (only (vhc runtime exception) blocked-on-mvar-value blocked-on-mvar-message)
        (only (vhc runtime gc) deadlock-step!)
        (only (vhc runtime prims) make-pinned-bytevector))

;;; Helpers

(catch-forked-errors!)
(set-long-quantum!)

(define (spawn f) (prim:fork^ (act f)))

;; Yields until (pred), at most 20000 times. #f if it never held.
(define (wait-until pred)
  (let loop ([n 0])
    (cond
      [(pred) #t]
      [(= n 20000) #f]
      [else (prim:yield^) (loop (+ n 1))])))

;; Yields n times.
(define (yields n)
  (unless (= n 0)
    (prim:yield^)
    (yields (- n 1))))

;; Runs (f) in a forked thread, joins. Its value, or 'none.
(define (in-thread f)
  (let ([b (box 'none)])
    (spawn (lambda () (set-box! b (f))))
    (join!)
    (unbox b)))

;; Burns about n ticks.
(define (burn n) (let loop ([i n]) (unless (= i 0) (loop (- i 1)))))

(define (mask2 io) (prim:maskAsyncExceptions^ (lambda (s) (io))))

(define (hcatch io h) (catch (lambda (s) (io)) (lambda (e s) (h e))))

;; A log: log! adds, logged gives it in order.
(define (new-log) (box '()))
(define (log! b x) (set-box! b (cons x (unbox b))))
(define (logged b) (reverse (unbox b)))

;; threadStatus#'s first value.
(define (status-of t) (car (vals (lambda () (prim:threadStatus^ t)))))

;; A procedure that calls the C entry addr: types and res are Chez
;; types. 'unsafe: a plain foreign procedure. 'safe: between sched's
;; hooks, as ffi's safe wrapper.
(define (direct addr types res safety)
  (let ([p ((eval `(lambda (a) (foreign-procedure a ,types ,res)) (scheme-environment))
            addr)])
    (if (eq? safety 'safe)
        (lambda args
          (safe-call-enter! status-blocked-on-foreign-call)
          (let ([r (apply p args)])
            (safe-call-leave!)
            r))
        p)))

;; An int64 -> int64 entry: body, then x + n.
(define (plus-entry n body)
  (make-callback-entry "io int64 > int64" (lambda (x s) (body) (+ x n))))

;; A safe int64 -> int64 call of addr.
(define (safe-call addr) (direct addr '(integer-64) 'integer-64 'safe))

;; No level, interrupts on, no Chez error in a forked thread, main
;; clean.
(define (clean! label)
  (check-equal! (string-append label ": no level") 0 (incall-depth))
  (check! (string-append label ": interrupts on") (interrupts-on?))
  (check-equal! (string-append label ": no Chez error in a thread") '()
                (end-forked-errors!))
  (catch-forked-errors!)
  (check-clean! label))

;; One fork first: in the portable pass the first fork takes the base
;; continuation of every thread (rt-sched.ss's header).
(check! "first fork: join" (begin (spawn void) (join!)))

;;; Exports

(check-equal! "callback exports"
              (sort-symbols
               '(wait-for-incalls! set-callback-exits! incall-depth
                 make-callback-entry free-callback-entry! callback-entry-count
                 top-incall-thread))
              (sort-symbols (environment-symbols (environment '(vhc runtime callback)))))

;;; Signatures and entries (Note [Signatures])

(for-each (lambda (sig)
            (check! (format "a bad signature: ~s" sig)
                    (chez-error? (lambda () (make-callback-entry sig (lambda (s) 0))))))
          (list "" "io" "io int32" "run > int32" "io int32 > int32 int32" "io > "
                "io unlifted > void" "io void > int32" "io > zero" "io > lifted" 5))

(let* ([n0 (callback-entry-count)]
       [e (make-callback-entry "io > void" (lambda (s) 0))])
  (check-equal! "an entry is counted" (+ n0 1) (callback-entry-count))
  (free-callback-entry! e)
  (check-equal! "free: not counted" n0 (callback-entry-count))
  (check! "free twice: a Chez error" (chez-error? (lambda () (free-callback-entry! e)))))

;;; One call: both caller kinds, the fresh context, the state after

;; The caller of the current case, and what the callback saw: not
;; the caller?, mask, no handler?, no prompt?, interrupts on?, errno,
;; the caller's status, blocked-on and threadStatus#.
(define the-caller #f)
(define seen #f)

(define (look!)
  (let ([t (current-thread)] [c the-caller])
    (set! seen (list (not (eq? t c)) (thread-mask t) (null? (thread-handlers t))
                     (null? (thread-metacont t)) (interrupts-on?) (current-errno)
                     (thread-status c) (thread-blocked-on c) (status-of c)))))

(define add-entry
  (make-callback-entry "io int32 int32 > int32"
                       (lambda (a b s) (look!) (set-current-errno! 99) (+ a b))))

;; Runs (call) in a forked thread, inside a thunk (so the head is not
;; #f), with errno 42 and mask 2. Gives call's value, then what the
;; caller found after it: still current?, the same head?, errno,
;; status, blocked-on, mask, interrupts on?
(define (as-caller call)
  (in-thread
   (lambda ()
     (force-thunk
      (make-thunk1
       (lambda (th fv)
         (mask2
          (lambda ()
            (let ([t (current-thread)] [h (update-list-head)])
              (set! the-caller t)
              (set-current-errno! 42)
              (let ([r (call)])
                (list r (eq? (current-thread) t) (eq? (update-list-head) h)
                      (current-errno) (thread-status t) (thread-blocked-on t)
                      (thread-mask t) (interrupts-on?)))))))
       0)))))

(define after-ok (list #t #t 42 status-running #f 2 #t))

(define seen-ok
  (list #t 0 #t #t #t 0 status-blocked-on-foreign-call 'foreign
        status-blocked-on-foreign-call))

(for-each
 (lambda (safety)
   (let ([label (symbol->string safety)]
         [p (direct add-entry '(integer-32 integer-32) 'integer-32 safety)])
     (set! seen #f)
     (check-equal! (string-append label " caller: the value and the state after")
                   (cons 5 after-ok)
                   (as-caller (lambda () (p 2 3))))
     (check-equal! (string-append label " caller: what the callback saw") seen-ok seen)
     (clean! (string-append label " caller"))))
 '(unsafe safe))

;; The other tokens, through a safe direct call.
(define (one-call sig f types res . args)
  (let ([p (direct (make-callback-entry sig f) types res 'safe)])
    (in-thread (lambda () (apply p args)))))

(check-equal! "pure double" 3.0
              (one-call "pure double > double" (lambda (x) (* x 2.0))
                        '(double) 'double 1.5))
(check-equal! "pure, no arg: f itself" 7
              (one-call "pure > int" 7 '() 'integer-64))
(check-equal! "float" 1.5
              (one-call "io float > float" (lambda (x s) x) '(float) 'float 1.5))
(check-equal! "word64 and int8" (- (expt 2 64) 2)
              (one-call "io word64 int8 > word64" (lambda (w i s) (+ w i))
                        '(unsigned-64 integer-8) 'unsigned-64 (- (expt 2 64) 1) -1))
(check-equal! "bool: nonzero is 1" 1
              (one-call "io bool > bool" (lambda (b s) b) '(integer-64) 'integer-64 7))
(check-equal! "bool: 0 is 0" 0
              (one-call "io bool > bool" (lambda (b s) b) '(integer-64) 'integer-64 0))
(let ([ran? #f])
  (one-call "io > void" (lambda (s) (set! ran? #t) 'unit) '() 'void)
  (check! "void: ran" ran?))
(clean! "tokens")

;;; qsort: every comparison is a fresh thread at the back of the queue

;; n int32s, unsorted, in a pinned bytevector.
(define (unsorted n)
  (let ([bv (make-pinned-bytevector (* 4 n) 0)])
    (let loop ([i 0])
      (when (< i n)
        (bytevector-s32-native-set! bv (* 4 i) (- (mod (* i 7919) 1009) 500))
        (loop (+ i 1))))
    bv))

(define (sorted? bv n)
  (let loop ([i 1])
    (or (>= i n)
        (and (<= (bytevector-s32-native-ref bv (* 4 (- i 1)))
                 (bytevector-s32-native-ref bv (* 4 i)))
             (loop (+ i 1))))))

(define (qsort-of safety) (foreign-call "qsort" '(unlifted word word addr) 'void safety))

;; Per comparison: the callback thread's id and the burner's count.
(define cmp-ids '())
(define cmp-counts '())
(define burner-count 0)
(define burner-stop? #f)

(define cmp-entry
  (make-callback-entry
   "io addr addr > int32"
   (lambda (pa pb s)
     (set! cmp-ids (cons (thread-id (current-thread)) cmp-ids))
     (set! cmp-counts (cons burner-count cmp-counts))
     (- (foreign-ref 'integer-32 pa 0) (foreign-ref 'integer-32 pb 0)))))

;; Is xs strictly increasing?
(define (increasing? xs)
  (or (null? xs) (null? (cdr xs))
      (and (< (car xs) (cadr xs)) (increasing? (cdr xs)))))

(for-each
 (lambda (safety)
   (let ([label (string-append (symbol->string safety) " qsort")]
         [n 64]
         [bv (unsorted 64)]
         [q (qsort-of safety)])
     (set! cmp-ids '())
     (set! cmp-counts '())
     (set! burner-stop? #f)
     (spawn (lambda ()
              (let loop ()
                (unless burner-stop?
                  (set! burner-count (+ burner-count 1))
                  (prim:yield^)
                  (loop)))))
     (let ([caller-id (in-thread (lambda ()
                                   (q bv n 4 cmp-entry)
                                   (set! burner-stop? #t)
                                   (thread-id (current-thread))))])
       (check! (string-append label ": sorted") (sorted? bv n))
       (check! (string-append label ": comparisons") (> (length cmp-ids) n))
       (check-equal! (string-append label ": a fresh thread each")
                     (length cmp-ids)
                     (length (fold-left (lambda (acc x)
                                          (if (memv x acc) acc (cons x acc)))
                                        '() cmp-ids)))
       (check! (string-append label ": never the caller") (not (memv caller-id cmp-ids)))
       (check! (string-append label ": at the back (the burner ran before each)")
               (increasing? (reverse cmp-counts))))
     (clean! label)))
 '(safe unsafe))

;; At -C0 the timer switches inside the comparisons too.
(let ([switched 0] [bv (unsorted 64)])
  (define entry
    (make-callback-entry
     "io addr addr > int32"
     (lambda (pa pb s)
       (let-values ([(e0 s0) (timer-counts)])
         (burn 2000)
         (let-values ([(e1 s1) (timer-counts)])
           (unless (= s0 s1) (set! switched (+ switched 1)))))
       (- (foreign-ref 'integer-32 pa 0) (foreign-ref 'integer-32 pb 0)))))
  (set! burner-stop? #f)
  (spawn (lambda () (let loop () (unless burner-stop? (prim:yield^) (loop)))))
  (set-scheduler-quantum! 0)
  (in-thread (lambda () ((qsort-of 'safe) bv 64 4 entry) (set! burner-stop? #t)))
  (set-scheduler-quantum! long-quantum)
  (prim:yield^)
  (check! "-C0 qsort: sorted" (sorted? bv 64))
  (check! "-C0 qsort: a switch inside a callback" (> switched 0))
  (clean! "-C0 qsort"))

;;; Nested levels: a callback that calls C that calls back

(let* ([depths '()]
       [inner (make-callback-entry "io int64 > int64"
                                   (lambda (x s)
                                     (set! depths (cons (incall-depth) depths))
                                     (* 2 x)))]
       [call-inner (safe-call inner)]
       [outer (make-callback-entry "io int64 > int64"
                                   (lambda (x s) (+ 1 (call-inner (+ x 10)))))])
  (check-equal! "nested: 1 + 2 * 11" 23 (in-thread (lambda () ((safe-call outer) 1))))
  (check-equal! "nested: depth 2 inside" '(2) depths)
  (clean! "nested"))

(let ([deepest 0])
  (define call #f)
  (define entry
    (make-callback-entry "io int64 > int64"
                         (lambda (x s)
                           (set! deepest (max deepest (incall-depth)))
                           (if (= x 0) 0 (+ 1 (call (- x 1)))))))
  (set! call (direct entry '(integer-64) 'integer-64 'unsafe))
  (check-equal! "50 levels: the value" 50 (in-thread (lambda () (call 50))))
  (check-equal! "50 levels: the deepest" 51 deepest)
  (clean! "50 levels"))

;;; LIFO: a result that comes early parks

;; A's callback ends while B's level is above it: it parks. Its
;; thread is finished (16), and killThread# on it is a no-op. B
;; returns first; A's result goes back through a work item, after B.
(let* ([a-cb #f]
       [a-value #f]
       [order (new-log)]
       [b-saw #f]
       [park-saw #f]
       [fa (plus-entry 100 (lambda ()
                             (set! a-cb (current-thread))
                             (wait-until (lambda () (= (incall-depth) 2)))))]
       [fb (plus-entry 200 (lambda ()
                             (wait-until (lambda ()
                                           (and a-cb (= (thread-status a-cb)
                                                        status-finished))))
                             (set! park-saw
                               (and a-cb (list (thread-status a-cb) (status-of a-cb)
                                               (prim:killThread^ a-cb 'kill)
                                               (incall-depth))))))]
       [call-a (safe-call fa)]
       [call-b (safe-call fb)])
  (spawn (lambda ()
           (set! a-value (call-a 1))
           (log! order 'A)))
  (spawn (lambda ()
           (wait-until (lambda () (= (incall-depth) 1)))
           (let ([v (call-b 2)])
             (set! b-saw (list v a-value))
             (log! order 'B))))
  (check! "park: joined" (join!))
  (check-equal! "park: A's thread finished, killThread# 0, both levels on"
                (list status-finished status-finished 0 2) park-saw)
  (check-equal! "park: B's value, A not back yet" '(202 #f) b-saw)
  (check-equal! "park: A's value" 101 a-value)
  (check-equal! "park: B returns first" '(B A) (logged order))
  (clean! "park"))

;; The same, but B calls back again right after its return, before
;; A's work item runs: the item finds a new level on top and does
;; nothing. A returns after B's second call.
(let* ([a-cb #f]
       [a-value #f]
       [b-value #f]
       [c-saw 'none]
       [fa (plus-entry 100 (lambda ()
                             (set! a-cb (current-thread))
                             (wait-until (lambda () (= (incall-depth) 2)))))]
       [fb (plus-entry 200 (lambda ()
                             (wait-until (lambda ()
                                           (and a-cb (= (thread-status a-cb)
                                                        status-finished))))))]
       [fc (plus-entry 300 (lambda ()
                             (yields 50)
                             (set! c-saw (list a-value (incall-depth)))))]
       [call-a (safe-call fa)]
       [call-b (safe-call fb)]
       [call-c (safe-call fc)])
  (spawn (lambda () (set! a-value (call-a 1))))
  (spawn (lambda ()
           (wait-until (lambda () (= (incall-depth) 1)))
           (let* ([x (call-b 2)] [y (call-c 3)])
             (set! b-value (list x y)))))
  (check! "re-park: joined" (join!))
  (check-equal! "re-park: A not back while C's level is on" '(#f 2) c-saw)
  (check-equal! "re-park: the values" '(101 (202 303)) (list a-value b-value))
  (clean! "re-park"))

;; Two callers at -C0, each burning off ticks first, then a callback
;; that burns 2000: the levels end in any order.
(let* ([entry (plus-entry 1 (lambda () (burn 2000)))]
       [call (safe-call entry)])
  (set-scheduler-quantum! 0)
  (let loop ([off 0] [runs 0] [short 0])
    (cond
      [(< off 200)
       (let* ([done 0]
              [caller (lambda (k)
                        (spawn (lambda ()
                                 (burn off)
                                 (when (= (call k) (+ k 1))
                                   (disable-interrupts)
                                   (set! done (+ done 1))
                                   (enable-interrupts)))))])
         (caller 1)
         (caller 2)
         (join!)
         (loop (+ off 7) (+ runs 1) (if (= done 2) short (+ short 1))))]
      [else
       (set-scheduler-quantum! long-quantum)
       (prim:yield^)
       (check-equal! "sweep: every caller got its value" '(29 0) (list runs short))]))
  (clean! "sweep"))

;;; A callback that blocks; a thunk the caller evaluates

;; The callback takes an MVar. The filler puts once the caller is in
;; C (10) and a third thread waits on the caller's thunk (2).
(let* ([m (prim:newMVar^)]
       [caller #f]
       [third #f]
       [filler-saw #f]
       [call (safe-call (make-callback-entry "io int64 > int64"
                                             (lambda (x s) (prim:takeMVar^ m))))]
       [th (make-thunk1 (lambda (t fv)
                          (set! caller (current-thread))
                          (+ 1 (call 1)))
                        0)]
       [caller-v #f]
       [third-v #f])
  (spawn (lambda ()
           (wait-until (lambda ()
                         (and caller third
                              (= (thread-status caller) status-blocked-on-foreign-call)
                              (= (thread-status third) status-blocked-on-black-hole))))
           (set! filler-saw (and caller third
                                 (list (thread-status caller) (thread-status third))))
           (prim:putMVar^ m 7)))
  (spawn (lambda () (set! caller-v (force-thunk th))))
  (wait-until (lambda ()
                (and caller (= (thread-status caller) status-blocked-on-foreign-call))))
  (set! third (spawn (lambda () (set! third-v (force-thunk th)))))
  (check! "block: joined" (join!))
  (check-equal! "block: the filler saw 10 and 2"
                (list status-blocked-on-foreign-call status-blocked-on-black-hole)
                filler-saw)
  (check-equal! "block: the values" '(8 8) (list caller-v third-v))
  (clean! "block"))

;; A child forked in the callback outlives it.
(let* ([m (prim:newMVar^)]
       [progress 0]
       [call (safe-call (make-callback-entry
                         "io int64 > int64"
                         (lambda (x s)
                           (spawn (lambda ()
                                    (let loop ([i 0])
                                      (when (< i 50)
                                        (set! progress (+ i 1))
                                        (prim:yield^)
                                        (loop (+ i 1))))
                                    (prim:putMVar^ m 42)))
                           x)))])
  (check-equal! "child: the caller returns first, then the child fills"
                '(1 #t 42)
                (in-thread (lambda ()
                             (let* ([v (call 1)] [early? (< progress 50)])
                               (list v early? (prim:takeMVar^ m))))))
  (clean! "child"))

;;; The fresh context

;; A prompt# outside the C call is not seen by a control0# inside: it
;; fails (NoMatchingContinuationPrompt, the placeholder) and changes
;; nothing.
(let* ([tag (prim:newPromptTag^)]
       [caught #f]
       [call (safe-call (make-callback-entry
                         "io int64 > int64"
                         (lambda (x s)
                           (hcatch (lambda ()
                                     (prim:control0^ tag (lambda (k s) 0))
                                     1)
                                   (lambda (e) (set! caught e) 2)))))])
  (check-equal! "control0#: the callback's handler ran, the prompt is kept" '(2 #t)
                (in-thread
                 (lambda ()
                   (prim:prompt^ tag
                                 (lambda (s)
                                   (let* ([me2 (current-thread)]
                                          [mc0 (thread-metacont me2)]
                                          [v (call 1)])
                                     (list v (eq? mc0 (thread-metacont me2)))))))))
  (check-equal! "control0#: NoMatchingContinuationPrompt" 'NoMatchingContinuationPrompt
                caught)
  (clean! "control0#"))

;; mask_ inside a callback pops cleanly; the caller's frames stay.
(let ([call (safe-call (make-callback-entry
                        "io int64 > int64"
                        (lambda (x s) (mask2 (lambda () (prim:getMaskingState^))))))])
  (check-equal! "mask_ inside: its mask, the caller's frames kept" '(2 #t)
                (in-thread
                 (lambda ()
                   (hcatch (lambda ()
                             (let* ([h0 (thread-handlers (current-thread))]
                                    [v (call 1)])
                               (list v (eq? h0 (thread-handlers (current-thread))))))
                           (lambda (e) 'caught)))))
  (clean! "mask_ inside"))

;;; throwTo the caller while its callback runs

;; The callback waits until main blocks in throwTo (12), then
;; returns. Gives the caller's log, what the callback saw (main's
;; status, the caller's) and killThread#'s value.
(define (throw-case safety body)
  (let* ([log (new-log)]
         [saw (box #f)]
         [p (direct (make-callback-entry
                     "io int64 > int64"
                     (lambda (x s)
                       (wait-until
                        (lambda () (= (thread-status me) status-blocked-on-msg-throw-to)))
                       (set-box! saw (list (thread-status me) (status-of the-caller)))
                       x))
                    '(integer-64) 'integer-64 safety)]
         [t (spawn (lambda ()
                     (set! the-caller (current-thread))
                     (hcatch (lambda () (body log (lambda () (p 1))))
                             (lambda (e) (log! log (list 'caught e))))))])
    (wait-until (lambda () (= (thread-status t) status-blocked-on-foreign-call)))
    (let ([r (prim:killThread^ t 'boom)])
      (join!)
      (list (logged log) (unbox saw) r))))

(define throw-saw (list status-blocked-on-msg-throw-to status-blocked-on-foreign-call))

(check-equal! "throwTo, safe: delivered by the leave hook"
              (list '((caught boom)) throw-saw 0)
              (throw-case 'safe (lambda (log call) (log! log (call)))))
(clean! "throwTo, safe")

;; Masked: not delivered at the return; the mask's end delivers.
(check-equal! "throwTo, safe, masked: delivered at the mask's end"
              (list (list (list 'ret 1 status-blocked-on-msg-throw-to) '(caught boom))
                    throw-saw 0)
              (throw-case 'safe
                          (lambda (log call)
                            (mask2 (lambda ()
                                     (log! log (list 'ret (call) (thread-status me))))))))
(clean! "throwTo, safe, masked")

;; Unsafe: no leave hook; the next safe point (a yield) delivers.
(check-equal! "throwTo, unsafe: delivered at the next yield"
              (list (list (list 'ret 1 status-blocked-on-msg-throw-to) '(caught boom))
                    throw-saw 0)
              (throw-case 'unsafe
                          (lambda (log call)
                            (log! log (list 'ret (call) (thread-status me)))
                            (prim:yield^)
                            (log! log 'not-here))))
(clean! "throwTo, unsafe")

;;; The tool reset while a callback blocks for good

(let* ([cb #f]
       [t (spawn (lambda ()
                   ((safe-call (make-callback-entry
                                "io int64 > int64"
                                (lambda (x s)
                                  (set! cb (current-thread))
                                  (prim:takeMVar^ (prim:newMVar^)))))
                    1)))])
  (wait-until (lambda () (and cb (= (thread-status cb) status-blocked-on-mvar))))
  (check-equal! "reset: one level, its thread, the caller at 10"
                (list 1 #t status-blocked-on-foreign-call)
                (list (incall-depth) (eq? (top-incall-thread) cb) (thread-status t)))
  (reset!)
  (check-equal! "reset: no level" (list 0 #f)
                (list (incall-depth) (haskell-thread? (top-incall-thread))))
  (check-equal! "reset: a new callback works" 5
                (in-thread (lambda ()
                             (let ([p (direct add-entry '(integer-32 integer-32)
                                              'integer-32 'safe)])
                               (p 2 3)))))
  (clean! "reset"))

;;; A callback thread killed before it runs (the exit flag is off)

(let* ([ran? #f]
       [call (safe-call (plus-entry 0 (lambda () (set! ran? #t))))]
       [t (spawn (lambda () (call 1)))])
  (wait-until (lambda () (= (incall-depth) 1)))
  (let ([cb (top-incall-thread)])
    (check-equal! "death: not started" status-running (and cb (thread-status cb)))
    (check-equal! "death: killThread# gives 0" 0 (and cb (prim:killThread^ cb 'kill)))
    (check-equal! "death: dead, the level stays, the caller at 10"
                  (list status-died 1 status-blocked-on-foreign-call #f)
                  (list (and cb (thread-status cb)) (incall-depth) (thread-status t)
                        ran?)))
  (reset!)
  (clean! "death"))

;;; The holds: the deadlock step resurrects a blocked callback thread

;; Its MVar is held by nothing else, the record holds it weakly: it
;; gets BlockedIndefinitelyOnMVar. give-up must not run; if it does,
;; it unblocks the thread.
(let* ([done (prim:newMVar^)]
       [gave-up? #f]
       [caught #f]
       [call (safe-call (make-callback-entry
                         "io int64 > int64"
                         (lambda (x s)
                           (hcatch (lambda () (prim:takeMVar^ (prim:newMVar^)) 1)
                                   (lambda (e) (set! caught e) 9)))))]
       [r #f])
  (set-deadlock-hooks!
   deadlock-step!
   (lambda ()
     (set! gave-up? #t)
     (let ([t (top-incall-thread)])
       (when t (raise-in! t #f (blocked-on-mvar-value) blocked-on-mvar-message)))))
  (spawn (lambda ()
           (set! r (call 1))
           (prim:putMVar^ done 0)))
  (prim:takeMVar^ done)
  (set-deadlock-hooks! #f #f)
  (check-equal! "holds: resurrected, the value"
                (list (blocked-on-mvar-value) 9) (list caught r))
  (check! "holds: no give-up" (not gave-up?))
  (check! "holds: joined" (join!))
  (clean! "holds"))

;; The record holds the caller strongly (GHC's suspended_ccalls).
;; Nothing else does, so with a weak hold the thread guardian would
;; hand it back after full collections. (A weak pair to it can't
;; tell: the guardian keeps every thread it hands back.) The threads
;; it gives are registered again, but the finished ones.
(let* ([m (prim:newMVar^)]
       [call (safe-call (plus-entry 0 (lambda () (prim:takeMVar^ m))))]
       [caller-w (weak-cons (spawn (lambda () (call 1))) '())])
  (wait-until (lambda ()
                (let ([t (top-incall-thread)])
                  (and t (= (thread-status t) status-blocked-on-mvar)))))
  (gc!)
  (let ([back (drain-unreachable-threads!)])
    (for-each (lambda (t)
                (unless (memv (thread-status t) (list status-finished status-died))
                  (register-thread! t)))
              back)
    (check-equal! "holds: the caller is in C" status-blocked-on-foreign-call
                  (thread-status (car caller-w)))
    (check! "holds: the guardian never gives the caller back"
            (not (memq (car caller-w) back))))
  (prim:putMVar^ m 0)
  (check! "holds, the caller: joined" (join!))
  (clean! "holds, the caller"))

;;; wait-for-incalls! (hs-main's, here from main itself)

;; main waits as a finished thread; the pop that empties the stack
;; queues it again.
(let* ([saw #f]
       [r #f]
       [main-done? (lambda () (= (thread-status me) status-finished))]
       [call (safe-call (plus-entry 1 (lambda ()
                                        (wait-until main-done?)
                                        (set! saw (thread-status me)))))])
  (spawn (lambda () (set! r (call 1))))
  (wait-until (lambda () (= (incall-depth) 1)))
  (wait-for-incalls!)
  (let ([after (list (incall-depth) (thread-status me) saw)])
    (wait-until (lambda () r))
    (check-equal! "main's wait: no level, main finished (16) meanwhile"
                  (list 0 status-finished status-finished) after)
    (check-equal! "main's wait: the value" 2 r))
  (reset!)
  (check-equal! "main's wait: no wait without a level" 0
                (begin (wait-for-incalls!) (thread-status me)))
  (clean! "main's wait"))

;; The pop that wakes main switches the caller in first, and it calls
;; back again before main runs: main must wait again.
(let* ([r '()]
       [call (safe-call (plus-entry 1 (lambda ()
                                        (wait-until (lambda ()
                                                      (= (thread-status me)
                                                         status-finished))))))])
  (spawn (lambda ()
           (let* ([a (call 1)] [b (call 2)])
             (set! r (list a b)))))
  (wait-until (lambda () (= (incall-depth) 1)))
  (wait-for-incalls!)
  (let ([d (incall-depth)])
    (wait-until (lambda () (pair? r)))
    (check-equal! "main's wait, two calls: no level after it" 0 d)
    (check-equal! "main's wait, two calls: the values" '(2 3) r))
  (reset!)
  (clean! "main's wait, two calls"))

;;; Entry errors and the C finalizer flag

(let ([p (direct (plus-entry 0 void) '(integer-64) 'integer-64 'unsafe)])
  (check! "entry errors: a callback inside a window is a Chez error"
          (chez-error? (lambda () (disable-interrupts) (p 1))))
  (check! "entry errors: interrupts on after it" (interrupts-on?))
  (check! "entry errors: a callback with no current thread is a Chez error"
          (chez-error? (lambda () (set-current-thread! #f) (p 1))))
  (set-current-thread! me)
  (check-equal! "entry errors: no level" 0 (incall-depth)))

(define fin-saw 'none)

(define fin-ptr
  (let ([c (foreign-callable (lambda (p) (set! fin-saw (c-finalizer-running?)))
                             (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

(define fin-raise-ptr
  (let ([c (foreign-callable (lambda (p) (error 'fin "raised")) (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

(check-equal! "C finalizer flag: off" #f (c-finalizer-running?))
(call-c-finalizer fin-ptr 0 0 0)
(check-equal! "C finalizer flag: on while a C finalizer runs, off after" '(#t #f)
              (list fin-saw (c-finalizer-running?)))
(check! "C finalizer flag: a raising C finalizer raises"
        (chez-error? (lambda () (call-c-finalizer fin-raise-ptr 0 0 0))))
;; The raise left the window open (the catch site fixes that), but
;; not the flag.
(enable-interrupts)
(check-equal! "C finalizer flag: off after the raise" #f (c-finalizer-running?))
(clean! "C finalizer flag")

;;; In a child process, through hs-main: main's wait, the exits

(child-start!
 "callback"
 '((import (chezscheme) (vhc runtime))
   (define mode (cadr (command-line)))
   (define (say x) (display x) (flush-output-port))
   (define (wait-until pred)
     (let loop ([n 0])
       (cond
         [(pred) #t]
         [(= n 20000) #f]
         [else (prim:yield^) (loop (+ n 1))])))
   ;; A safe int64 -> int64 call of the entry addr.
   (define (safe-call addr)
     (let ([p ((eval '(lambda (a) (foreign-procedure a (integer-64) integer-64))
                     (scheme-environment))
               addr)])
       (lambda (x)
         (safe-call-enter! 10)
         (let ([r (p x)])
           (safe-call-leave!)
           r))))
   (define main-t (current-thread))
   ;; Runs (body) as main through hs-main.
   (define (run! body)
     (define-top-level-value 'cb-main (lambda (s) (body) 0))
     (hs-main '() (list "t.ss") 'cb-main "t.ss"))
   (cond
     [(string=? mode "wait")
      ;; main returns while a level is on: it waits for it.
      (let ([call (safe-call
                   (make-callback-entry
                    "io int64 > int64"
                    (lambda (x s)
                      (wait-until (lambda () (= (thread-status main-t) 16)))
                      (say "cb ")
                      (+ x 1))))])
        (run! (lambda ()
                (prim:fork^ (lambda (s) (say (call 1)) 0))
                (wait-until (lambda () (= (incall-depth) 1))))))]
     [(string=? mode "death")
      ;; The callback thread is killed before it runs.
      (let ([call (safe-call (make-callback-entry "io int64 > int64"
                                                  (lambda (x s) (say "ran") x)))])
        (run! (lambda ()
                (prim:fork^ (lambda (s) (call 1) (say "returned") 0))
                (wait-until (lambda () (= (incall-depth) 1)))
                (prim:killThread^ (top-incall-thread) 'kill)
                (say "not reached"))))]
     [(string=? mode "death-below")
      ;; A's callback thread dies of an uncaught exception while B's
      ;; level is above it. B returns first; the exit comes when A's
      ;; level is the top.
      (let* ([a-cb #f]
             [call-a (safe-call
                      (make-callback-entry
                       "io int64 > int64"
                       (lambda (x s)
                         (set! a-cb (current-thread))
                         (wait-until (lambda () (= (incall-depth) 2)))
                         (prim:raiseIO^ 'boom))))]
             [call-b (safe-call
                      (make-callback-entry
                       "io int64 > int64"
                       (lambda (x s)
                         (wait-until (lambda () (and a-cb (= (thread-status a-cb) 17))))
                         (say "B ")
                         x)))])
        (run! (lambda ()
                (prim:fork^ (lambda (s) (call-a 1) (say "A returned") 0))
                (prim:fork^ (lambda (s)
                              (wait-until (lambda () (= (incall-depth) 1)))
                              (call-b 2)
                              (say "B returned")
                              0))
                (wait-until (lambda () (= (incall-depth) 2))))))]
     [(string=? mode "unsafe")
      ;; main calls back from an unsafe call.
      (let ([p ((eval '(lambda (a) (foreign-procedure a (integer-64) integer-64))
                      (scheme-environment))
                (make-callback-entry "io int64 > int64" (lambda (x s) (say "ran") x)))])
        (run! (lambda () (say (p 1)) (say "returned"))))])))

(check-equal! "hs-main: main waits for the level, then exits 0" '(0 "cb 2" "")
              (child-run "callback" "wait" 60))
(check-equal! "hs-main: a dead callback thread exits 1"
              '(1 "" "t.ss: foreign callback: uncaught exception\n")
              (child-run "callback" "death" 60))
(check-equal! "hs-main: a death below the top exits when its level is the top"
              '(1 "B B returned" "t.ss: foreign callback: uncaught exception\n")
              (child-run "callback" "death-below" 60))
(check-equal! "hs-main: a callback from an unsafe call exits 1"
              (list 1 ""
                    (string-append
                     "t.ss: schedule: re-entered unsafely.\n"
                     "   Perhaps a 'foreign import unsafe' should be 'safe'?\n"))
              (child-run "callback" "unsafe" 60))
(child-end! "callback")

;;; The end

(restore-quantum!)
(check-equal! "no Chez error in a thread at the end" '() (end-forked-errors!))
