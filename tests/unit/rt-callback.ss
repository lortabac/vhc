;;; Tests for callbacks: the incall levels of (vhc runtime callback)
;;; (Note [Incall levels] there), through make-callback-entry, and the
;;; adjustors of "wrapper" imports (Note [Adjustors]). An rt- test: it
;;; runs against both variants.
;;;
;;; As rt-sched.ss: main forks the callers, waits with bounded yields
;;; and checks. Every caller is a forked thread, so a broken return
;;; leaves a child stuck at 10, not main: a check fails and the reset
;;; cleans up. The C side is libc's qsort (safe and unsafe), and
;;; foreign procedures on our own entries (direct): an unsafe one
;;; starts the callable at count 1, a safe one (between sched's
;;; hooks, as ffi's wrapper) at count 2. ffi's dynamic calls of an
;;; entry's address are callers too. hs-main's cases (main's wait,
;;; the exits, runIO and runNonIO) run in a child process. Foreign
;;; exports (Note [Foreign exports]) use small C libraries built here
;;; with cc: each has slots and stubs that call through them, as a
;;; .capi.c does.
(import (chezscheme) (tests harness) (tests rt-util)
        (only (tests unit-util) run-capture)
        (vhc runtime callback)
        (vhc runtime thread)
        (vhc runtime thunk)
        (only (vhc runtime sched) prim:fork^ prim:yield^ safe-call-enter!
              safe-call-leave! set-scheduler-quantum! timer-counts set-deadlock-hooks!
              raise-in! live-thread-count finish-thread!)
        (only (vhc runtime ffi) foreign-call foreign-call-dynamic set-safe-call-hooks!
              current-errno set-current-errno!
              call-c-finalizer c-finalizer-running? make-string-literal
              string-literal-address)
        (only (vhc runtime stable) prim:makeStablePtr^ prim:deRefStablePtr^)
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
               '(rts:createAdjustor rts:freeHaskellFunctionPtr
                 register-foreign-export! fill-foreign-exports! pending-export-count
                 wait-for-incalls! set-callback-exits! incall-depth
                 make-callback-entry callback-entry-count top-incall-thread))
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
  (rts:freeHaskellFunctionPtr e)
  (check-equal! "free: not counted" n0 (callback-entry-count))
  (check! "free twice: a Chez error"
          (chez-error? (lambda () (rts:freeHaskellFunctionPtr e)))))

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

;; The same through ffi's dynamic calls, as a "dynamic" import of the
;; entry's address. A safe one goes through the hooks and enters the
;; callable at count 2, inside its window; an unsafe one takes no hook
;; and enters at count 1 (enter! raises on anything else). The hooks
;; are wrapped with counters.
(for-each
 (lambda (safety hooks)
   (let ([label (string-append "dynamic " (symbol->string safety))]
         [p (foreign-call-dynamic '(int32 int32) 'int32 safety)]
         [enters 0]
         [leaves 0])
     (set! seen #f)
     (set-safe-call-hooks! (lambda (status)
                             (set! enters (+ enters 1))
                             (safe-call-enter! status))
                           (lambda ()
                             (set! leaves (+ leaves 1))
                             (safe-call-leave!)))
     (let ([r (as-caller (lambda () (p add-entry 2 3)))])
       (set-safe-call-hooks! safe-call-enter! safe-call-leave!)
       (check-equal! (string-append label " caller: the value and the state after")
                     (cons 5 after-ok)
                     r))
     (check-equal! (string-append label " caller: the hooks") hooks (list enters leaves))
     (check-equal! (string-append label " caller: what the callback saw") seen-ok seen)
     (clean! (string-append label " caller"))))
 '(unsafe safe)
 '((0 0) (1 1)))

;;; Adjustors (Note [Adjustors]): rts:createAdjustor through
;;; foreign-call, as a "wrapper" import's binding calls it

(define create-adjustor (foreign-call "createAdjustor" '(addr addr addr) 'addr))
(define free-fun-ptr (foreign-call "freeHaskellFunctionPtr" '(addr) 'void))

;; The Addr# of a string literal of str, as codegen makes it.
(define (lit str) (string-literal-address (make-string-literal (string->utf8 str))))

;; GHC's typestring char of a token (primTyDescChar, 64-bit).
(define (desc-char tok)
  (cdr (assoc tok '(("int" . #\L) ("int64" . #\L) ("bool" . #\L) ("word" . #\l)
                    ("word64" . #\l) ("int8" . #\B) ("word8" . #\b) ("int16" . #\S)
                    ("word16" . #\s) ("int32" . #\W) ("word32" . #\w) ("addr" . #\p)
                    ("float" . #\f) ("double" . #\d)))))

;; The ARG tokens of signature string sig.
(define (arg-tokens sig)
  (let loop ([ws (cdr (words sig))] [acc '()])
    (if (string=? (car ws) ">") (reverse acc) (loop (cdr ws) (cons (car ws) acc)))))

;; An adjustor for f with signature sig: a stable pointer to f, the
;; signature, and GHC's native typestring (one char per arg).
(define (adjustor sig f)
  (create-adjustor (prim:makeStablePtr^ f) (lit sig)
                   (lit (list->string (map desc-char (arg-tokens sig))))))

;; The tokens, through a safe direct call of an entry make gives.
(define (one-call make sig f types res . args)
  (let ([p (direct (make sig f) types res 'safe)])
    (in-thread (lambda () (apply p args)))))

(for-each
 (lambda (make label)
   (define (label-of s) (string-append label s))
   (check-equal! (label-of "pure double") 3.0
                 (one-call make "pure double > double" (lambda (x) (* x 2.0))
                           '(double) 'double 1.5))
   (check-equal! (label-of "pure, no arg: f itself") 7
                 (one-call make "pure > int" 7 '() 'integer-64))
   (check-equal! (label-of "float") 1.5
                 (one-call make "io float > float" (lambda (x s) x) '(float) 'float 1.5))
   (check-equal! (label-of "word64 and int8") (- (expt 2 64) 2)
                 (one-call make "io word64 int8 > word64" (lambda (w i s) (+ w i))
                           '(unsigned-64 integer-8) 'unsigned-64 (- (expt 2 64) 1) -1))
   (check-equal! (label-of "int16 and word8") 250
                 (one-call make "io int16 word8 > int16" (lambda (i w s) (+ i w))
                           '(integer-16 unsigned-8) 'integer-16 -5 255))
   (check-equal! (label-of "int32, word16, word32") 69999
                 (one-call make "io int32 word16 word32 > word32"
                           (lambda (i w v s) (+ i w v))
                           '(integer-32 unsigned-16 unsigned-32) 'unsigned-32 -1 1 69999))
   (check-equal! (label-of "int, word, int64, addr") 10
                 (one-call make "io int word int64 addr > addr"
                           (lambda (a b c d s) (+ a b c d))
                           '(integer-64 unsigned-64 integer-64 uptr) 'uptr 1 2 3 4))
   (check-equal! (label-of "bool: nonzero is 1") 1
                 (one-call make "io bool > bool" (lambda (b s) b)
                           '(integer-64) 'integer-64 7))
   (check-equal! (label-of "bool: 0 is 0") 0
                 (one-call make "io bool > bool" (lambda (b s) b)
                           '(integer-64) 'integer-64 0))
   (let ([ran? #f])
     (one-call make "io > void" (lambda (s) (set! ran? #t) 'unit) '() 'void)
     (check! (label-of "void: ran") ran?))
   (clean! (label-of "tokens")))
 (list make-callback-entry adjustor)
 '("" "adjustor: "))

;; A stable pointer to a thunk of the function: the callback thread
;; forces it, then applies it.
(let ([th (make-thunk1 (lambda (t fv) (lambda (x s) (+ x 100))) 0)])
  (check-equal! "adjustor: a thunk of the function is forced" 105
                (one-call adjustor "io int64 > int64" th '(integer-64) 'integer-64 5))
  (check-equal! "adjustor: the thunk is evaluated" 'evaluated (thunk-state th))
  (clean! "adjustor: a thunk"))

;; Free: the entry goes, its stable pointer too, and its code can be
;; collected.
(let* ([n0 (callback-entry-count)]
       [f (lambda (x s) (+ x 1))]
       [sp (prim:makeStablePtr^ f)]
       [e (create-adjustor sp (lit "io int64 > int64") (lit "L"))]
       [code (weak-cons (foreign-callable-code-object e) '())])
  (check-equal! "adjustor: counted" (+ n0 1) (callback-entry-count))
  (check! "adjustor: the stable pointer is f's" (eq? f (prim:deRefStablePtr^ sp)))
  (check-equal! "adjustor: a call" 6 (in-thread (lambda () ((safe-call e) 5))))
  (check-equal! "adjustor: free, one value" 1
                (length (vals (lambda () (free-fun-ptr e)))))
  (check-equal! "adjustor: free, not counted" n0 (callback-entry-count))
  (check! "adjustor: free, the stable pointer is freed"
          (chez-error? (lambda () (prim:deRefStablePtr^ sp))))
  (collect (collect-maximum-generation))
  (check! "adjustor: free, the code is collected" (bwp-object? (car code)))
  (check! "adjustor: free twice is a Chez error"
          (chez-error? (lambda () (free-fun-ptr e))))
  (check! "adjustor: free of a non-entry is a Chez error"
          (chez-error? (lambda () (free-fun-ptr 4096)))))

;; Another thread frees the FunPtr and reuses its stable pointer
;; slot after the level is pushed, before the callback thread runs.
;; The entry took f already: the call still runs it.
(let* ([b-done? #f]
       [saw 'none]
       [r #f]
       [e (adjustor "io int64 > int64" (lambda (x s) (set! saw b-done?) (+ x 1)))])
  (spawn (lambda ()
           (wait-until (lambda () (= (incall-depth) 1)))
           (free-fun-ptr e)
           (prim:makeStablePtr^ (lambda (x s) 500))
           (set! b-done? #t)))
  (spawn (lambda () (set! r ((safe-call e) 5))))
  (check! "free race: joined" (join!))
  (check-equal! "free race: f runs, after the free and the reuse" '(6 #t) (list r saw))
  (clean! "free race"))

;; A callback that frees its own FunPtr (a one-shot), with full
;; collections inside and after.
(let* ([e #f]
       [f (lambda (x s) (free-fun-ptr e) (gc!) (gc!) (+ x 1))])
  (set! e (adjustor "io int64 > int64" f))
  (check-equal! "self free: the value" 6
                (in-thread (lambda () (let ([v ((safe-call e) 5)]) (gc!) v))))
  (check! "self free: freed" (chez-error? (lambda () (free-fun-ptr e))))
  (clean! "self free"))

;; Bad args are Chez errors, and make no entry.
(let* ([n0 (callback-entry-count)]
       [sp (prim:makeStablePtr^ 0)]
       [bad? (lambda (sig ts)
               (chez-error? (lambda () (create-adjustor sp (lit sig) (lit ts)))))])
  (check! "adjustor: a bad signature" (bad? "io int32 >" "W"))
  (check! "adjustor: a bad token" (bad? "io lifted > void" "W"))
  (check! "adjustor: the typestring is one char short" (bad? "io int32 int32 > void" "W"))
  (check! "adjustor: one char long, not the result's" (bad? "io > void" "W"))
  (check! "adjustor: a wrong char" (bad? "io int32 > void" "L"))
  (check! "adjustor: a wrong result char" (bad? "io int32 > void" "WW"))
  (check! "adjustor: a NULL typestring"
          (chez-error? (lambda () (create-adjustor sp (lit "io > void") 0))))
  (check! "adjustor: a signature that is not an address (a label)"
          (chez-error? (lambda () (rts:createAdjustor sp (lambda () 0) (lit "")))))
  (check! "adjustor: a NULL signature"
          (chez-error? (lambda () (rts:createAdjustor sp 0 (lit "")))))
  (check-equal! "adjustor: no entry made" n0 (callback-entry-count)))

;; The typestring: native (args only) or libffi's (the result first).
;; Char is word32, whose char GHC writes l.
(for-each
 (lambda (sig ts)
   (let ([e (create-adjustor (prim:makeStablePtr^ (lambda (a s) 1)) (lit sig) (lit ts))])
     (check! (string-append "adjustor: typestring " ts " for " sig) (integer? e))
     (free-fun-ptr e)))
 '("io int32 > word8" "io int32 > word8" "io int32 > void" "io word32 > word32"
   "io word32 > word32" "pure bool > bool")
 '("W" "bW" "vW" "w" "ll" "LL"))
(clean! "adjustor")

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
  (define live0 (live-thread-count))
  (spawn (lambda ()
           (let* ([a (call 1)] [b (call 2)])
             (set! r (list a b)))))
  (wait-until (lambda () (= (incall-depth) 1)))
  (wait-for-incalls!)
  (let ([d (incall-depth)])
    (wait-until (lambda () (and (pair? r) (<= (live-thread-count) (- live0 1)))))
    ;; Room for a second finish of main to show.
    (yields 20)
    (check-equal! "main's wait, two calls: no level after it" 0 d)
    (check-equal! "main's wait, two calls: the values" '(2 3) r)
    (check-equal! "main's wait, two calls: main finished once" (- live0 1)
                  (live-thread-count))
    ;; As when the exit flush, run in main after the wait, ends main.
    (disable-interrupts)
    (finish-thread! me status-finished)
    (enable-interrupts)
    (check-equal! "main's wait, two calls: a second finish counts nothing"
                  (- live0 1) (live-thread-count)))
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

;; A jump out of a C finalizer (as a catch# landing is) skips the
;; guard: the flag stays on, and the tool reset turns it off. The C
;; frame stays on the C stack, as an abandoned level.
(define fin-escape #f)

(define fin-jump-ptr
  (let ([c (foreign-callable (lambda (p) (fin-escape #f)) (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

(call/cc (lambda (k) (set! fin-escape k) (call-c-finalizer fin-jump-ptr 0 0 0)))
(enable-interrupts)
(check-equal! "C finalizer flag: on after a jump out" #t (c-finalizer-running?))
(reset!)
(check-equal! "C finalizer flag: off after the reset" #f (c-finalizer-running?))
(clean! "C finalizer flag")

;;; Foreign exports (Note [Foreign exports]), with cc

(define cc? (zero? (system "command -v cc >/dev/null 2>&1")))

(define export-dir "build/test-rt-callback-c")

;; Writes the C file name.c in export-dir: for each slot name of
;; slots, an int64 -> int64 slot rtcb_slot_NAME and a stub rtcb_call_NAME
;; that calls through it. Builds it to libNAME.so, which it gives (an
;; absolute path).
(define (export-lib! name slots)
  (let ([c (string-append export-dir "/" name ".c")]
        [so (string-append (current-directory) "/" export-dir "/lib" name ".so")])
    (with-output-to-file c
      (lambda ()
        (display "#include <stdint.h>\n")
        (for-each
         (lambda (x)
           (printf "int64_t (*rtcb_slot_~a)(int64_t) = 0;\n" x)
           (printf "int64_t rtcb_call_~a(int64_t x) { return rtcb_slot_~a(x); }\n" x x))
         slots))
      'replace)
    (let-values ([(st o e)
                  (run-capture (string-append "timeout -s KILL 60 cc -shared -fPIC"
                                              " -o " so " " c " 2>&1"))])
      (check-equal! (string-append "exports: cc " name) '(0 "") (list st o)))
    so))

;; The slot's value: 0 while empty, else an entry's address.
(define (slot-value x)
  (foreign-ref 'uptr (foreign-entry (string-append "rtcb_slot_" x)) 0))

;; A safe int64 -> int64 call of the stub rtcb_call_NAME, in a thread.
(define (call-stub x n)
  (in-thread
   (lambda () ((safe-call (foreign-entry (string-append "rtcb_call_" x))) n))))

(define (export-part!)
  (system (string-append "rm -rf " export-dir " && mkdir -p " export-dir))
  (let* ([lib1 (export-lib! "rtcb1" '("a"))]
         [lib2 (export-lib! "rtcb2" '("b" "c"))]
         [p0 (pending-export-count)])
    ;; The library first: register fills at once.
    (load-shared-object lib1)
    (let ([n0 (callback-entry-count)])
      (register-foreign-export! "rtcb_slot_a" "rtcb_a" "io int64 > int64"
                                (lambda (x s) (+ x 1)))
      (check-equal! "exports: loaded first: not pending" p0 (pending-export-count))
      (check-equal! "exports: loaded first: one entry" (+ n0 1) (callback-entry-count))
      (check! "exports: loaded first: the slot is filled" (not (= (slot-value "a") 0))))
    (check-equal! "exports: a call of the stub" 6 (call-stub "a" 5))
    (clean! "exports: a call of the stub")
    ;; Registered first: pending until a fill finds the library. b is
    ;; Bool -> IO Bool, c a pure Int -> Int whose binder is a CAF that
    ;; names the function (a thunk).
    (let ([b-args (new-log)]
          [caf (make-thunk1 (lambda (th fv) (lambda (x) (* x 10))) 0)])
      (register-foreign-export! "rtcb_slot_b" "rtcb_b" "io bool > bool"
                                (lambda (x s) (log! b-args x) x))
      (register-foreign-export! "rtcb_slot_c" "rtcb_c" "pure int64 > int64" caf)
      (check-equal! "exports: no library: pending" (+ p0 2) (pending-export-count))
      (fill-foreign-exports!)
      (check-equal! "exports: no library: a fill leaves them" (+ p0 2)
                    (pending-export-count))
      (load-shared-object lib2)
      (let ([n0 (callback-entry-count)])
        (fill-foreign-exports!)
        (check-equal! "exports: the fill after the load" (list p0 (+ n0 2))
                      (list (pending-export-count) (callback-entry-count)))
        (check! "exports: both slots filled"
                (and (not (= (slot-value "b") 0)) (not (= (slot-value "c") 0))))
        (let ([b (slot-value "b")] [c (slot-value "c")])
          (fill-foreign-exports!)
          (check-equal! "exports: a second fill does nothing"
                        (list p0 n0 b c)
                        (list (pending-export-count) (- (callback-entry-count) 2)
                              (slot-value "b") (slot-value "c")))))
      (let* ([r1 (call-stub "b" 2)] [r2 (call-stub "b" 0)] [r3 (call-stub "b" -7)])
        (check-equal! "exports: a bool arg is 0 or 1, the result too" '(1 0 1)
                      (list r1 r2 r3)))
      (check-equal! "exports: f got the normalised bools" '(1 0 1) (logged b-args))
      (check-equal! "exports: the CAF binder is forced, then applied" 30
                    (call-stub "c" 3))
      (check-equal! "exports: the CAF is evaluated" 'evaluated (thunk-state caf))
      (clean! "exports: pending, then filled"))
    ;; A bad signature: an error at once, nothing pending.
    (for-each (lambda (sig)
                (check! (format "exports: a bad signature: ~s" sig)
                        (chez-error? (lambda ()
                                       (register-foreign-export! "rtcb_slot_z" "z" sig
                                                                 (lambda (s) 0))))))
              (list "io int64" "io lifted > void" "run > int64" 5))
    (check-equal! "exports: a bad signature is not pending" p0 (pending-export-count))))

(if cc?
    (export-part!)
    (printf "rt-callback: no cc on PATH, foreign export tests skipped\n"))

;;; In a child process, through hs-main: main's wait, the exits,
;;; runIO and runNonIO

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
   ;; Binds stand-ins for runIO and runNonIO: each says if it got a
   ;; thunk, and its handler gives 7 or 8.
   (define (bind-roots!)
     (define-top-level-value run-io-name
       (lambda (m)
         (lambda (s)
           (say (if (thunk? m) "io-thunk " "io-value "))
           (prim:catch^ m (lambda (e s) (say "io-caught ") 7)))))
     (define-top-level-value run-non-io-name
       (lambda (x)
         (lambda (s)
           (say (if (thunk? x) "pure-thunk " "pure-value "))
           (prim:catch^ (lambda (s) (whnf x)) (lambda (e s) (say "pure-caught ") 8))))))
   ;; Runs (body) as main through hs-main, with the native libraries
   ;; natives.
   (define (run-with! natives body)
     (define-top-level-value 'cb-main (lambda (s) (body) 0))
     (hs-main natives (list "t.ss") 'cb-main "t.ss"))
   (define (run! body) (run-with! '() body))
   ;; The export test's library and its stub rtcb_call_NAME.
   (define export-lib (if (pair? (cddr (command-line))) (caddr (command-line)) ""))
   (define (stub x) (foreign-entry (string-append "rtcb_call_" x)))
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
     [(string=? mode "finalizer")
      ;; A C finalizer that calls back, run by gc's step.
      (let ([e (make-callback-entry "io addr > void" (lambda (p s) (say "ran") 0))])
        (run! (lambda ()
                (let ([w (prim:mkWeakNoFinalizer^ (make-bytevector 8) 0)])
                  (prim:addCFinalizerToWeak^ e 0 0 0 w))
                (let loop ([i 0])
                  (when (< i 5)
                    (rts:performMajorGC)
                    (loop (+ i 1))))
                (say "not reached"))))]
     [(string=? mode "finalize-weak")
      ;; The same, run by finalizeWeak#.
      ;; The key is kept alive: the weak is live when finalizeWeak# runs.
      (let* ([e (make-callback-entry "io addr > void" (lambda (p s) (say "ran") 0))]
             [k (make-bytevector 8)]
             [w (prim:mkWeakNoFinalizer^ k 0)])
        (prim:addCFinalizerToWeak^ e 0 0 0 w)
        (run! (lambda ()
                (prim:finalizeWeak^ w)
                (say "not reached")
                (prim:touch^ k))))]
     [(string=? mode "roots")
      ;; runIO and runNonIO bound: the callback runs under them, its
      ;; application a thunk, and their handlers catch.
      (bind-roots!)
      (let ([io (safe-call (make-callback-entry "io int64 > int64"
                                                (lambda (x s) (prim:raiseIO^ 'boom))))]
            [pure (safe-call ((foreign-call "createAdjustor" '(addr addr addr) 'addr)
                              (prim:makeStablePtr^ (lambda (x) (prim:raise^ 'boom)))
                              (string-literal-address
                               (make-string-literal (string->utf8 "pure int64 > int64")))
                              (string-literal-address
                               (make-string-literal (string->utf8 "L")))))])
        (run! (lambda ()
                (say (io 1))
                (say " ")
                (say (pure 1)))))]
     [(string=? mode "lazy")
      ;; The result is forced after runIO, outside its catch: a lazy 9
      ;; comes back as 9, and one that raises kills the thread.
      (bind-roots!)
      (let ([call (safe-call
                   (make-callback-entry
                    "io int64 > int64"
                    (lambda (x s)
                      (if (= x 1)
                          (make-thunk1 (lambda (th fv) 9) 0)
                          (make-thunk1 (lambda (th fv) (prim:raise^ 'boom)) 0)))))])
        (run! (lambda () (say (call 1)) (say (call 2)) (say "not reached"))))]
     [(string=? mode "export")
      ;; Two exports registered before hs-main loads their library:
      ;; its fill after the load fills both. d gives 2, then e's
      ;; callback thread dies: the message names its site, rtcb_e.
      (register-foreign-export! "rtcb_slot_d" "rtcb_d" "io int64 > int64"
                                (lambda (x s) (+ x 1)))
      (register-foreign-export! "rtcb_slot_e" "rtcb_e" "io int64 > int64"
                                (lambda (x s) (prim:raiseIO^ 'boom)))
      (say (pending-export-count))
      (run-with! (list export-lib)
                 (lambda ()
                   (say (pending-export-count))
                   (say " ")
                   (say ((safe-call (stub "d")) 1))
                   (say " ")
                   ((safe-call (stub "e")) 1)
                   (say "not reached")))]
     [(string=? mode "export-raise")
      ;; Binders that raise when forced, roots bound: runIO and
      ;; runNonIO catch it, each call (the second one re-raises).
      (bind-roots!)
      (register-foreign-export! "rtcb_slot_d" "rtcb_d" "io int64 > int64"
                                (make-thunk1 (lambda (th fv) (prim:raise^ 'boom)) 0))
      (register-foreign-export! "rtcb_slot_e" "rtcb_e" "pure int64 > int64"
                                (make-thunk1 (lambda (th fv) (prim:raise^ 'boom)) 0))
      (run-with! (list export-lib)
                 (lambda ()
                   (say ((safe-call (stub "d")) 1))
                   (say " ")
                   (say ((safe-call (stub "e")) 1))
                   (say " ")
                   (say ((safe-call (stub "d")) 1))
                   (say " ")
                   (say ((safe-call (stub "e")) 1))))]
     [(string=? mode "export-raise-io")
      ;; The same with no roots: the callback thread dies, and the
      ;; message names the export.
      (register-foreign-export! "rtcb_slot_d" "rtcb_d" "io int64 > int64"
                                (make-thunk1 (lambda (th fv) (prim:raise^ 'boom)) 0))
      (run-with! (list export-lib)
                 (lambda () (say ((safe-call (stub "d")) 1)) (say "not reached")))]
     [(string=? mode "export-raise-pure")
      (register-foreign-export! "rtcb_slot_e" "rtcb_e" "pure int64 > int64"
                                (make-thunk1 (lambda (th fv) (prim:raise^ 'boom)) 0))
      (run-with! (list export-lib)
                 (lambda () (say ((safe-call (stub "e")) 1)) (say "not reached")))]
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
(define finalizer-text
  (string-append
   "t.ss: error: a C finalizer called back into Haskell.\n"
   "   This was previously allowed, but is disallowed in GHC 6.10.2 and later.\n"
   "   To create finalizers that may call back into Haskell, use\n"
   "   Foreign.Concurrent.newForeignPtr instead of Foreign.newForeignPtr.\n"))
(check-equal! "hs-main: a C finalizer that calls back exits 1 with GHC's text"
              (list 1 "" finalizer-text)
              (child-run "callback" "finalizer" 60))
(check-equal! "hs-main: the same from finalizeWeak#" (list 1 "" finalizer-text)
              (child-run "callback" "finalize-weak" 60))
(check-equal! "hs-main: runIO and runNonIO catch, the application a thunk"
              '(0 "io-thunk io-caught 7 pure-thunk pure-caught 8" "")
              (child-run "callback" "roots" 60))
(check-equal! "hs-main: the result is forced after runIO, a raise there exits 1"
              '(1 "io-thunk 9io-thunk " "t.ss: foreign callback: uncaught exception\n")
              (child-run "callback" "lazy" 60))
(check-equal! "hs-main: a callback from an unsafe call exits 1"
              (list 1 ""
                    (string-append
                     "t.ss: schedule: re-entered unsafely.\n"
                     "   Perhaps a 'foreign import unsafe' should be 'safe'?\n"))
              (child-run "callback" "unsafe" 60))
(when cc?
  (let ([lib (export-lib! "rtcb3" '("d" "e"))])
    (check-equal! "hs-main: exports filled after the load; a death names the export"
                  '(1 "20 2 " "t.ss: rtcb_e: uncaught exception\n")
                  (child-run "callback" (string-append "export " lib) 60))
    (check-equal! "hs-main: a binder that raises when forced: runIO and runNonIO catch"
                  (list 0 (string-append "io-thunk io-caught 7 pure-thunk pure-caught 8"
                                         " io-thunk io-caught 7 pure-thunk pure-caught 8")
                        "")
                  (child-run "callback" (string-append "export-raise " lib) 60))
    (check-equal! "hs-main: an io binder that raises, no roots: a death names the export"
                  '(1 "" "t.ss: rtcb_d: uncaught exception\n")
                  (child-run "callback" (string-append "export-raise-io " lib) 60))
    (check-equal! "hs-main: a pure binder that raises, no roots: a death names the export"
                  '(1 "" "t.ss: rtcb_e: uncaught exception\n")
                  (child-run "callback" (string-append "export-raise-pure " lib) 60))))
(child-end! "callback")

;;; The end

(restore-quantum!)
(check-equal! "no Chez error in a thread at the end" '() (end-forked-errors!))
