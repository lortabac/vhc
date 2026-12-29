;;; Callbacks: C calls back into Haskell (spec §8.7, D307). Each
;;; callback runs in a fresh thread, on a stack of incall levels, and
;;; the C frames return in LIFO order (Note [Incall levels]).
;;;
;;; A callback entry is a C function pointer: a locked Chez callable,
;;; one eval'd maker per signature (Note [Signatures]).
;;; make-callback-entry makes one from a Scheme procedure.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - top-level variables that are set! (the incall stack, the main
;;;   waiter, the exit flag) and two tables (the makers, the entries),
;;;   changed in interrupt windows;
;;; - set-car! on a level's weak pair: the callback thread goes in
;;;   once spawn-thread! made it;
;;; - work at load: the OS thread that loads it, and the two sched
;;;   hooks (Note [Work items] in (vhc runtime sched));
;;; - call/1cc, eval, lock-object;
;;; - symbols for the run kind ('io, 'pure) and the rep tokens: the
;;;   signature is a string;
;;; - a guard with else around the death message: it may run in a
;;;   window inside sched, where nothing may raise.
;;; The source is the same in both variants.
(library (vhc runtime callback)
  (export
    ;; Incall levels
    wait-for-incalls! set-callback-exits! incall-depth
    ;; For the tests
    make-callback-entry free-callback-entry! callback-entry-count top-incall-thread)
  (import (chezscheme)
          (vhc runtime thread)
          (only (vhc runtime sched) enqueue! switch-out! switch-in! run-next!
                spawn-thread! finish-thread! set-thread-died-hook! set-reset-hook!)
          (only (vhc runtime ffi) rep->arg-type rep->result-type c-finalizer-running?)
          (only (vhc runtime thunk) whnf make-thunk1)
          (only (vhc runtime apply) apply-fn apply1)
          (only (vhc runtime rts) error-belch!))

  #| Note [Incall levels]

  A port of GHC 9.14.1's incall stack (rts/Task.c, newInCall and
  endInCall) and of the bound-thread rule of
  scheduleHandleThreadFinished (rts/Schedule.c), with one capability.
  Spike S11 (D305) is the prototype.

  All green threads share one C stack, and Chez wants C frames to
  return in LIFO order (else "attempt to return to stale foreign
  context"). So each callback is a level on a stack, incalls, top
  first, and only the top level returns to C.

  The entry. A callable is __collect_safe __disable_interrupts. Its
  body (enter!) checks, in this order:
  1. a C finalizer is running (ffi's c-finalizer-running?): GHC's
     rts_lock error, then exit 1 with no flush (stg_exit);
  2. another OS thread than the one that loaded this library: a Chez
     error, interrupts fully on;
  3. the disable count n and the current thread t:
     - n = 1 and t at status 0: an unsafe caller. With the exit flag
       on (hs-main sets it), GHC's non-threaded error (schedule() in
       rts/Schedule.c): "PROG: schedule: re-entered unsafely." and
       its hint, exit 1 with no flush. With it off (tools, the
       tests), the callback runs: t gets status 10 on 'foreign, as a
       safe caller has;
     - n = 2 and t at 10 or 11 on 'foreign: a safe caller, inside
       the window of its call (Note [Safe calls] in (vhc runtime
       sched), D306). One enable-interrupts, so the rest runs at 1;
     - no t, or anything else (a callback inside a window): a Chez
       error, interrupts fully on.
  Then at count 1: take kc (call/1cc: what returns to C), switch the
  caller out, push a record, spawn the callback thread and run the
  next thread. The record holds kc and the caller strongly (GHC's
  suspended_ccalls) and the callback thread weakly (a weak pair), so
  gc's deadlock step can resurrect it.

  The callback thread is a fresh thread from spawn-thread!: mask 0,
  no handlers, an empty metacontinuation, errno 0, at the back of the
  queue. So a prompt# outside the C call is invisible inside, as in
  GHC (a fresh TSO). It runs f on the args and forces the result
  (createStrictIOThread). Then at count 1 (incall-end!):
  - its record is the top: the thread is finished, the record pops,
    and return-to-caller! switches the caller in with a cont that
    returns the result through kc. So the current thread, the head,
    errno and the alloc counter are the caller's before C returns.
    A safe caller's cont disables once first: kc then runs at count
    2, the callable's exit takes it to 1, and the leave hook reads
    the caller and shuts the window. An unsafe caller gets status 0
    back, and kc runs at count 1;
  - else park: the result goes in the record, and the thread is
    finished at once (status 16, its throwers woken: killThread# on
    it is a no-op), as GHC's finished bound thread.
  When a pop leaves a parked (or dead, below) record on top, a work
  item is queued for it (Note [Work items] in (vhc runtime sched)). It runs when
  the caller that just got its result leaves the CPU, so that C
  frame has returned. If its record is still the top and parked, it
  returns the result as above. Else a new level came first: it does
  nothing, and the next pop queues a new item. GHC re-queues the
  finished thread instead; a work item is not a thread, so
  listThreads# never shows it.

  main's wait. hs-main calls wait-for-incalls! when main returns.
  With levels left, main is marked finished (GHC's ThreadComplete:
  its throwers wake), held in main-waiter and switched out. The pop
  that empties the stack queues it again. A thread that runs before
  main may call back again, so main looks again and waits again
  until no level is left (GHC re-queues a finished bound main until
  it is the top). Then the exit.

  A callback thread that dies (an uncaught Haskell exception, a kill
  before it ran) never returns. sched calls callback-died! for every
  death. With the exit flag on, a callback thread on the stack is
  GHC's Killed status, which rts_checkSchedStatus reports when that
  level returns: "PROG: foreign callback: uncaught exception", exit
  1 with no flush. So on top it exits at once. Below the top, the
  level is marked dead, as a park, and its work item exits when it
  is the top. With the flag off (tools) the level stays, and its
  caller at 10, until the tool reset. A Chez error in a callback thread is
  an internal error in a program; in a tool it leaves the level too.

  The tool reset (reset-scheduler!) calls reset-incalls!: no level,
  no main waiter. The C frames of the dropped levels stay on the C
  stack (about 320 bytes each, D305 (8)): the next return below them
  drops them.

  The result must fit the C type of the signature. Well-typed
  Haskell code can't give one that doesn't (the reps are narrow); a
  Scheme test can, and gets a Chez error at the return.
  |#

  #| Note [Signatures]

  A signature is a string of tokens, one space apart:

    RUN ARG* > RES
    RUN := io | pure
    ARG := int | int8 | int16 | int32 | int64 | word | word8 | word16
         | word32 | word64 | addr | float | double | bool
    RES := ARG | void

  io: f takes the args and the state token (IO r). pure: the args
  only (r). The ARG tokens are foreign-call's reps (rep->arg-type in
  (vhc runtime ffi)), plus bool: C's HsBool (an int64). A bool arg is
  1 if C gives nonzero, else 0 (rts_mkBool); a bool result is the
  Bool's tag, 0 or 1. Examples: "io int32 int32 > int32", "io > void",
  "pure double > double". A bad token or shape is a Chez error.

  The maker of a signature's callable is built by eval, as Note
  [Foreign calls] in (vhc runtime ffi), and cached by its Chez types:
  the lookup and the eval are outside any window, the insert in one.
  |#

  ;;; Signatures

  ;; A parsed signature. run: 'io or 'pure. types: the Chez types of
  ;; the args. res: the Chez result type. bools: per arg, #t for a
  ;; bool. void?: the result is void.
  (define-record-type signature
    (fields run types res bools void?)
    (sealed #t))

  ;; str split at spaces, empty parts dropped.
  (define (tokens str)
    (let loop ([cs (string->list str)] [cur '()] [acc '()])
      (define (flush) (if (null? cur) acc (cons (list->string (reverse cur)) acc)))
      (cond
        [(null? cs) (reverse (flush))]
        [(char=? (car cs) #\space) (loop (cdr cs) '() (flush))]
        [else (loop (cdr cs) (cons (car cs) cur) acc)])))

  ;; The Chez type of arg token tok, or #f.
  (define (arg-token-type tok)
    (let ([r (string->symbol tok)])
      (case r
        [(bool) 'integer-64]
        [(unlifted void) #f]
        [else (rep->arg-type r)])))

  ;; The signature in str. who names the caller in the errors.
  (define (parse-signature who str)
    (define (bad) (error who "bad signature" str))
    (unless (string? str) (bad))
    (let ([toks (tokens str)])
      (when (or (null? toks)
                (not (memp (lambda (x) (string=? x (car toks))) '("io" "pure"))))
        (bad))
      (let loop ([ts (cdr toks)] [args '()])
        (cond
          [(null? ts) (bad)]
          [(string=? (car ts) ">")
           (unless (and (pair? (cdr ts)) (null? (cddr ts))) (bad))
           (let* ([res-tok (cadr ts)]
                  [void? (string=? res-tok "void")]
                  [res (if void? 'void (arg-token-type res-tok))]
                  [args (reverse args)])
             (unless res (error who "bad result token" res-tok))
             (make-signature (string->symbol (car toks))
                             (map arg-token-type args)
                             res
                             (map (lambda (a) (string=? a "bool")) args)
                             void?))]
          [(arg-token-type (car ts)) (loop (cdr ts) (cons (car ts) args))]
          [else (error who "bad arg token" (car ts))]))))

  ;;; Makers

  ;; (res . types) -> maker: (maker body) is a new callable code
  ;; object that calls (body (list a ...)).
  (define makers (make-hashtable equal-hash equal?))

  ;; The maker for sig (Note [Signatures]).
  (define (maker-for sig)
    (let ([key (cons (signature-res sig) (signature-types sig))])
      (or (hashtable-ref makers key #f)
          (let* ([args (map (lambda (i) (string->symbol (format "a~a" i)))
                            (iota (length (signature-types sig))))]
                 [m (eval `(lambda (body)
                             (foreign-callable __collect_safe __disable_interrupts
                                               (lambda ,args (body (list ,@args)))
                                               ,(signature-types sig)
                                               ,(signature-res sig)))
                          (scheme-environment))])
            (disable-interrupts)
            (let ([w (or (hashtable-ref makers key #f)
                         (begin (hashtable-set! makers key m) m))])
              (enable-interrupts)
              w)))))

  ;;; Entries

  ;; Entry address -> its locked code object.
  (define entries (make-eqv-hashtable))

  ;; A new C entry for f with signature string sig (Note
  ;; [Signatures]): io calls (f a ... s), pure (f a ...). Each call
  ;; is a callback (Note [Incall levels]). The code is locked until
  ;; free-callback-entry!. For the tests.
  (define (make-callback-entry sig f)
    (let* ([s (parse-signature 'make-callback-entry sig)]
           [code ((maker-for s) (lambda (args) (enter! s f args)))])
      (lock-object code)
      (let ([addr (foreign-callable-entry-point code)])
        (disable-interrupts)
        (hashtable-set! entries addr code)
        (enable-interrupts)
        addr)))

  ;; Unlocks the code of the entry at addr and forgets it. A Chez
  ;; error if addr is not one.
  (define (free-callback-entry! addr)
    (disable-interrupts)
    (let ([code (hashtable-ref entries addr #f)])
      (when code (hashtable-delete! entries addr))
      (enable-interrupts)
      (unless code (error 'free-callback-entry! "not a callback entry" addr))
      (unlock-object code)))

  ;; The number of entries not freed.
  (define (callback-entry-count) (hashtable-size entries))

  ;;; The incall stack
  ;;; See Note [Incall levels].

  ;; One level. kc: returns to C. caller: the thread in C, held
  ;; strongly. unsafe?: the caller made an unsafe call (status 0 at
  ;; entry). cb: a weak pair whose car is the callback thread. parked:
  ;; #f, or a box with the result of a callback thread that ended
  ;; while the level was not the top. died?: the callback thread died
  ;; below the top, with the exit flag on.
  (define-record-type incall
    (fields kc caller unsafe? cb (mutable parked) (mutable died?))
    (sealed #t))

  ;; The levels, top first.
  (define incalls '())

  ;; main, while it waits for the levels to go (wait-for-incalls!).
  ;; Held strongly here: nothing else holds it then.
  (define main-waiter #f)

  ;; Do an unsafe caller and a dead callback thread exit the process,
  ;; as GHC? hs-main sets it.
  (define exits? #f)

  ;; The OS thread that loaded this library: the only one that may
  ;; call back.
  (define loader-os-thread (get-thread-id))

  ;; The number of levels.
  (define (incall-depth) (length incalls))

  ;; The top level's callback thread, or #f (no level, or collected).
  (define (top-incall-thread)
    (and (pair? incalls)
         (let ([t (car (incall-cb (car incalls)))])
           (and (haskell-thread? t) t))))

  ;; Sets the exit flag (see Note [Incall levels]).
  (define (set-callback-exits! on?) (set! exits? on?))

  ;; The disable count now. Count 1 or more: no event runs.
  (define (disable-count)
    (let ([n (disable-interrupts)])
      (enable-interrupts)
      (- n 1)))

  ;; Is t in a safe or interruptible call?
  (define (in-safe-call? t)
    (and (memv (thread-status t) (list status-blocked-on-foreign-call
                                       status-blocked-on-foreign-call-interruptible))
         (eq? (thread-blocked-on t) 'foreign)))

  ;; GHC's rts_lock error for a callback from a C finalizer
  ;; (RtsAPI.c), then exit 1 with no flush, as stg_exit.
  (define (finalizer-callback-exit!)
    (error-belch!
     (string-append
      "error: a C finalizer called back into Haskell.\n"
      "   This was previously allowed, but is disallowed in GHC 6.10.2 and later.\n"
      "   To create finalizers that may call back into Haskell, use\n"
      "   Foreign.Concurrent.newForeignPtr instead of Foreign.newForeignPtr."))
    (exit 1))

  ;; GHC's error for a callback from an unsafe call (schedule() in
  ;; rts/Schedule.c, non-threaded), then exit 1 with no flush.
  (define (unsafe-callback-exit!)
    (error-belch!
     (string-append "schedule: re-entered unsafely.\n"
                    "   Perhaps a 'foreign import unsafe' should be 'safe'?"))
    (exit 1))

  ;; GHC's rts_checkSchedStatus for a Killed callback thread, then
  ;; exit 1 with no flush. It may run in sched's window, where nothing
  ;; may raise: hence the guard.
  (define (death-exit!)
    (guard (e [else (void)])
      (error-belch! "foreign callback: uncaught exception"))
    (exit 1))

  ;; A callable's body: C called back with args. Count 1 (an unsafe
  ;; caller) or 2 (a safe one). Gives the result for C.
  (define (enter! sig f args)
    (when (c-finalizer-running?) (finalizer-callback-exit!))
    (unless (= (get-thread-id) loader-os-thread)
      (all-interrupts-on!)
      (error 'callback "a callback from another OS thread"))
    (let ([n (disable-count)] [t (current-thread)])
      (cond
        [(not t)
         (all-interrupts-on!)
         (error 'callback "a callback with no current thread")]
        [(and (= n 1) (= (thread-status t) status-running))
         (when exits? (unsafe-callback-exit!))
         (thread-status-set! t status-blocked-on-foreign-call)
         (thread-blocked-on-set! t 'foreign)
         (push-level! sig f args t #t)]
        [(and (= n 2) (in-safe-call? t))
         (enable-interrupts)
         (push-level! sig f args t #f)]
        [else
         (all-interrupts-on!)
         (error 'callback "a callback inside a window" n)])))

  ;; Pushes a level for caller and runs the next thread. Count 1.
  ;; Gives what return-to-caller! passes to kc.
  (define (push-level! sig f args caller unsafe?)
    (call/1cc
     (lambda (kc)
       (switch-out! caller)
       (let ([rec (make-incall kc caller unsafe? (weak-cons #f '()) #f #f)])
         (set! incalls (cons rec incalls))
         (set-car! (incall-cb rec) (spawn-thread! (callback-action rec sig f args)))
         (run-next!)))))

  ;; The callback thread's action: f on args, the result forced, then
  ;; the end of the level.
  (define (callback-action rec sig f args)
    (lambda (s)
      (let* ([args (map (lambda (a bool?) (if bool? (if (= a 0) 0 1) a))
                        args (signature-bools sig))]
             [app (make-thunk1 (lambda (th fv)
                                 (if (null? args) (whnf f) (apply apply-fn f args)))
                               0)]
             [r (run-callback (signature-run sig) app)])
        (disable-interrupts)
        (incall-end! rec (if (signature-void? sig) 0 r)))))

  ;; Runs app (a thunk of f applied to the args) as run says, and
  ;; forces the result.
  (define (run-callback run app)
    (case run
      [(io) (whnf (apply1 (whnf app) 0))]
      [else (whnf app)]))

  ;; The callback thread ends with result r. Count 1. Never returns.
  (define (incall-end! rec r)
    (let ([t (current-thread)])
      (finish-thread! t status-finished)
      (switch-out! t)
      (cond
        [(and (pair? incalls) (eq? (car incalls) rec)) (return-to-caller! rec r)]
        [else
         (incall-parked-set! rec (box r))
         (run-next!)])))

  ;; Pops rec, the top, and switches its caller in: kc gets r. A
  ;; parked or dead level left on top gets a work item; an empty stack
  ;; wakes main-waiter. Count 1, no current thread. Never returns.
  (define (return-to-caller! rec r)
    (set! incalls (cdr incalls))
    (cond
      [(pair? incalls)
       (let ([top (car incalls)])
         (when (or (incall-parked top) (incall-died? top))
           (enqueue! (lambda () (return-parked! top)))))]
      [main-waiter
       (let ([m main-waiter])
         (set! main-waiter #f)
         (thread-wake-value-set! m 0)
         (enqueue! m))]
      [else (void)])
    (let ([c (incall-caller rec)] [kc (incall-kc rec)])
      (cond
        [(incall-unsafe? rec)
         (thread-status-set! c status-running)
         (thread-blocked-on-set! c #f)
         (thread-cont-set! c (lambda (v) (kc r)))]
        [else
         (thread-cont-set! c (lambda (v) (disable-interrupts) (kc r)))])
      (switch-in! c)))

  ;; The work item of a parked or dead level rec: returns its result,
  ;; or exits for its dead thread, if rec is the top. Count 1, no
  ;; current thread. Never returns.
  (define (return-parked! rec)
    (let ([b (incall-parked rec)]
          [top? (and (pair? incalls) (eq? (car incalls) rec))])
      (cond
        [(and top? (incall-died? rec)) (death-exit!)]
        [(and top? b)
         (incall-parked-set! rec #f)
         (return-to-caller! rec (unbox b))]
        [else (run-next!)])))

  ;; For hs-main, when main returns: waits until no level is left
  ;; (Note [Incall levels]). main is finished once, at the first wait.
  ;; Count 0 at entry and at the return.
  (define (wait-for-incalls!)
    (disable-interrupts)
    (let loop ()
      (when (pair? incalls)
        (let ([m (current-thread)])
          (set! main-waiter m)
          (unless (= (thread-status m) status-finished)
            (finish-thread! m status-finished))
          (call/1cc
           (lambda (k)
             (thread-cont-set! m k)
             (switch-out! m)
             (run-next!)))
          (loop))))
    (enable-interrupts))

  ;; sched's thread-died-hook: t died. With the flag on and t a
  ;; callback thread on the stack: on top, exit now; below, mark its
  ;; level dead. In sched's window.
  (define (callback-died! t)
    (when exits?
      (let ([rec (find (lambda (rec) (eq? (car (incall-cb rec)) t)) incalls)])
        (cond
          [(not rec) (void)]
          [(eq? rec (car incalls)) (death-exit!)]
          [else (incall-died?-set! rec #t)]))))

  ;; sched's reset-hook: no level, no waiter.
  (define (reset-incalls!)
    (set! incalls '())
    (set! main-waiter #f))

  ;;; At load

  (set-thread-died-hook! callback-died!)
  (set-reset-hook! reset-incalls!))
