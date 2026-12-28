;;; catch#, raise#, raiseIO#, the mask primops: the handler stack and
;;; the mask state (spec §8.2, §8.6, docs/runtime.md).
;;;
;;; One mechanism for every Haskell exception: the current thread's
;;; handler stack (thread-handlers, a list of handler-frame records,
;;; innermost first) and a call/1cc escape per frame. No guard, no
;;; with-exception-handler: Chez builds them on dynamic-wind, which
;;; the runtime keeps out (D46), and M4's switches would have to wind.
;;;
;;; catch# pushes a frame and runs io inside call/1cc. Every raise
;;; goes through raise-haskell-exception (exception.sls): it jumps to
;;; the innermost frame's escape with a thrown record. The code after
;;; call/1cc is the one landing for a normal return and an escape:
;;; pop the frame; on a thrown, update each thunk under evaluation
;;; above the frame to raise again (GHC's raiseExceptionHelper), cut
;;; the update list back, set the mask, run the handler.
;;;
;;; catch# returns one value. GHC says the result of catch# fits one
;;; word (primops.txt, "RuntimeRep polymorphism in continuation-style
;;; primops"). Several values back to the landing is an error or
;;; undefined.
;;;
;;; The mask primops return one value too, for the same reason (GHC
;;; #21868). See Note [Mask frames].
;;;
;;; A Chez error or a &haskell-panic is a plain Scheme raise: it never
;;; looks at the frames, so catch# lets it through. So is a Haskell
;;; raise with no frame left. It leaves the frames it crossed on
;;; thread-handlers, the head where it was, and the mask. A crossed
;;; frame's escape is still live: the next Haskell raise resumes the
;;; dead catch#'s continuation. Its handler runs and whatever followed
;;; that catch# runs again, silently. A landing pops to its frame's
;;; outer, and on a normal return its frame is the top one (D300). So
;;; after such an escape inside a live catch#, its normal return pops
;;; a stale frame and its own stays. Frames stay stale until the
;;; reset.
;;;
;;; The tool rule: code that catches at the Scheme level must call
;;; (reset-haskell-state!) before it runs more Haskell code. It resets
;;; the scheduler first (reset-scheduler!: the main thread is current
;;; again, the run queue is emptied, its threads are dropped, main's
;;; pending async exceptions are dropped, the timer is off). Then it
;;; clears the handlers, the head, the mask and the transaction
;;; (thread-trec). It just drops the transaction: no write of it
;;; reached the TVars (Note [The log] in (vhc runtime stm)). Thunks
;;; frozen by an async exception stay frozen: they are garbage once
;;; nothing holds them.
;;;
;;; stm.sls uses re-raise-update-in-window! and restore-mask! for its
;;; own landings, so they are exported. They are not primops. vhc-run
;;; and handle-uncaught! use re-raise-update!, for an exception no
;;; catch# caught.
;;;
;;; display-exception-text is for tools: the text of an uncaught
;;; exception, through base's displayException.
;;;
;;; handle-uncaught! is for a base-exception-handler: hs-main's,
;;; and a tool's that forks. It lives here, not in sched, because it
;;; needs re-raise-update! (sched can't import control).
;;;
;;; The push reads the thread and its list in a window (D300 (6)). The
;;; landing's pop, re-raise update of all the thunks and head cut are
;;; one window (take-landing-window!, Note [The re-raise update]). An
;;; async exception (sched's deliver-pending!) lands here too, through
;;; the same escape: then the thunks above the frame are frozen
;;; already and the walk is empty. restore-mask! is a safe point:
;;; with the mask back at 0 it delivers a pending async exception
;;; (Note [Delivery] in (vhc runtime sched)). with-interrupts-disabled
;;; is a dynamic-wind, so use disable-interrupts and
;;; enable-interrupts.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - a value that is a thrown record or any Haskell value (r in
;;;   catch#): the record test tells them apart;
;;; - a test on a value that is a thunk or #f (x in
;;;   re-raise-update-in-window!);
;;; - guard with else, in handle-uncaught!: a base handler must
;;;   not raise;
;;; - a handler-frame whose handler is the mask tag and whose escape
;;;   is #f (push-mask-frame!, Note [Mask frames]);
;;; - names with `:` and `^` (Note [Primop names] in (vhc backend
;;;   names)).
;;; The source is the same in both variants.
(library (vhc runtime control)
  (export prim:catch^ prim:raise^ prim:raiseIO^ reset-haskell-state!
          re-raise-update! re-raise-update-in-window! restore-mask!
          display-exception-text
          handle-uncaught! prim:maskAsyncExceptions^ prim:maskUninterruptible^
          prim:unmaskAsyncExceptions^ prim:getMaskingState^)
  (import (chezscheme)
          (vhc runtime exception)
          (vhc runtime thunk)
          (vhc runtime thread)
          (vhc runtime apply)
          (only (vhc runtime data) data->tag force-car! force-cdr!)
          (only (vhc runtime sched) reset-scheduler! thread-exit! main-thread?
                deliver-pending! check-alloc-limit!))

  ;;; catch#

  ;; catch# io handler s: runs (io s) with a handler frame pushed.
  ;; State# is erased. io and handler may be thunks: lowering never
  ;; forces a primop's lifted args. io is forced after the push, as
  ;; GHC does, so a raise while forcing it is caught here. Tools call
  ;; it too, with Scheme lambdas: (lambda (s) ...) and
  ;; (lambda (e s) ...).
  ;;
  ;; The push reads the thread and its list in a window (D300 (6)).
  ;; Inside a thunk, a delivery can come just before it (the lambda's
  ;; check). A resumer of that thunk then runs the rest, and the push
  ;; must go on the resumer's list, not on the thread read at entry.
  (define (prim:catch^ io handler)
    (let ([r (call/1cc
              (lambda (k)
                (disable-interrupts)
                (let* ([t (current-thread)]
                       [hs (thread-handlers t)])
                  (thread-handlers-set!
                   t
                   (cons (make-handler-frame handler (update-list-head) (thread-mask t)
                                             k (metacont-depth t) hs)
                         hs)))
                (enable-interrupts)
                (apply1 (whnf io) 0)))])
      ;; The landing. One window from the pop through the re-raise
      ;; walk and the head cut (take-landing-window! in (vhc runtime
      ;; exception)), so no restart (D288) or delivery lands between
      ;; the raise and the walk. Pop first: an async exception during
      ;; the rest must not aim at this frame again (its escape is
      ;; shot). The thread is read again: a resumed computation can
      ;; land in another thread than the one that pushed (D278 (2)).
      ;; The pop goes to the frame's outer and cuts the
      ;; metacontinuation to its depth (pop-to-frame!, D300).
      (take-landing-window!)
      (let ([t (current-thread)])
        (pop-to-frame! t (landing-frame t r))
        (if (thrown? r)
            (handle r)
            (begin (enable-interrupts) r)))))

  ;; An escape landed in catch#: the frame is popped. Count 1 at
  ;; entry, the landing's window. Order: the re-raise update and the
  ;; head, the mask, all in that window, then the handler (forced
  ;; masked, as GHC enters it).
  ;;
  ;; The mask, as GHC's stg_raisezh: the handler runs masked,
  ;; interruptible unless the saved state is uninterruptible (1 stays
  ;; 1, else 2). If the saved state was unmasked, the handler runs
  ;; under a mask frame that goes back to 0 (GHC pushes
  ;; stg_unmaskAsyncExceptionszh_ret, Exception.cmm 596-604): then the
  ;; handler call is not in tail position. The frame is pushed in the
  ;; landing's window. A raise out of the handler lands at an outer
  ;; frame, which sets its own mask. The raise funnel wrote the same
  ;; mask before the escape (raise-haskell-exception): the write here
  ;; does nothing new. The mask is the current thread's (D278 (2)).
  (define (handle th)
    (let* ([frame (thrown-frame th)]
           [payload (thrown-payload th)]
           [stop (handler-frame-head frame)])
      (re-raise-update-in-window! stop payload (thrown-message th))
      (let ([saved (handler-frame-mask frame)]
            [t (current-thread)])
        (thread-mask-set! t (if (= saved 1) 1 2))
        (when (= saved 0) (push-mask-frame! t 0))
        (enable-interrupts)
        (let ([h (whnf (handler-frame-handler frame))])
          (if (= saved 0)
              (pop-mask-frame! (apply2 h payload 0))
              (apply2 h payload 0))))))

  #| Note [The re-raise update]

  When an exception escapes to a catch# frame, every thunk on the
  update list above the frame's recorded head (stop) was under
  evaluation. GHC updates each to a thunk that raises the same
  exception again (raiseExceptionHelper, the stg_raise closure). So
  does this: each gets one shared code procedure that calls
  raise-haskell-exception with the same payload and message, and a 0
  in s1 (the code contract passes fv1; the code ignores it). Slots
  2...K were cleared by the thunk's own code at entry, before any
  call, so before any raise. thunk-state then says unevaluated. A
  later force claims, links and raises again: the same payload (eq?),
  never <<loop>>.

  - The procedure is made only when the walk meets a thunk, and is
    shared by all of them.
  - stop itself is not touched: it is a thunk still under evaluation
    whose code holds the catch# (the handler's result becomes its
    value), or #f for a catch# outside every thunk.
  - After an async exception the walk is empty: deliver-pending!
    froze the thunks above the frame and cut the head to stop. A
    frozen thunk on the walk is a Chez error, as below: a landing
    never cuts across a frozen run.
  - A #f before stop means the list and the frame disagree: an
    invariant break, a Chez error. With proper nesting it can't
    happen: every thunk linked after the push sits above stop.
  - code is the thread's own blackhole, or a waiters record that
    holds it, when other threads wait for the thunk (Note [Blackholes
    and waiters] in (vhc runtime thunk)). Then the waiters are woken
    after the write, in the same window: they re-force and raise the
    same exception. A wake after the window could be lost: a delivery
    at its enable's check would come first.
  - code is a resumed record of ours (Note [Resuming] in (vhc runtime
    thunk)): the raise came out of a resumed region and is caught
    below it. The thunk and the outer thunks of its run (the
    record's outer down to its stop) all get the raise code, and the
    record retires: its waiters wake and raise too. GHC leaves the
    outer thunks as AP_STACKs, which raise when entered: no handler
    can sit between two thunks of one run, so nobody sees the
    difference. The forcer is the raising thread, so the exception
    just goes on. Ported from spike S10's re-raise update
    (spikes/s10-resume/patches.ss).
  - Anything else (frozen, another thread's blackhole or resumed
    record) is a Chez error, raised before the write.
  - The whole walk and the head cut are one window (D109 tier 2), as
    GHC's raiseExceptionHelper is atomic in the RTS. Per thunk: the
    timer could switch threads between the read and the write, and
    another thread could install waiters that the write then drops:
    they would hang. Across thunks: a switch mid-walk lets the
    switch-in hook restart the transaction (Note [In-flight
    validation] in (vhc runtime sched)), and an async delivery would
    freeze too; both freeze from the head, and a thunk that already
    has the raise code is a Chez error there. So no thread switch and
    no delivery can see a half-walked list.
  - The count protocol: re-raise-update-in-window! runs in the
    caller's window (count 1 or more) and leaves the count as it
    found it. The calls inside (wake-thunk-waiters!, retire-record!,
    and sched's wake! through the thunk hook) open and close their
    own nested windows and never block, so they are fine at count 2.
    Its Chez errors turn interrupts fully on first. re-raise-update!
    is the same with a window of its own (count 0 at entry and at
    exit): for handle-uncaught! and the tools. The landings (catch#
    here, atomically# and catchSTM# in stm.sls) call the window form
    in their own window, which starts at the escape for a raise.
  - The window is as long as the walk: a 10^5-thunk walk is one
    window of about 0.25 ms here (D288).
  - The message rides along: a re-raised divZero that ends uncaught
    still prints "divide by zero".
  |#

  ;; The re-raise update of every thunk from the head down to stop,
  ;; then the head cut to stop. Count 1 or more at entry (the
  ;; caller's window), the same at the exit. See Note [The re-raise
  ;; update]. stm.sls's landings use it. stop #f (a tool, an exception
  ;; no catch# caught): every thunk on the update list.
  (define (re-raise-update-in-window! stop payload message)
    (let ([head (update-list-head)])
      (unless (eq? head stop)
        (let ([code (lambda (t fv1) (raise-haskell-exception payload message))])
          (let loop ([x head])
            (unless (eq? x stop)
              (unless x
                (all-interrupts-on!)
                (error 'prim:catch^ "update list does not reach the frame's head" stop))
              (let ([state (thunk-code x)]
                    [link (thunk-s1 x)])
                (cond
                  [(eq? state (current-blackhole))
                   (thunk-code-set! x code)
                   (thunk-s1-set! x 0)]
                  [(and (blackhole-waiters? state)
                        (eq? (blackhole-waiters-blackhole state) (current-blackhole)))
                   (thunk-code-set! x code)
                   (thunk-s1-set! x 0)
                   (wake-thunk-waiters! state)]
                  [(and (resumed? state) (eq? (resumed-owner state) (current-thread)))
                   (let ([rec (resumed-rec state)])
                     (thunk-code-set! x code)
                     (thunk-s1-set! x 0)
                     (let tag ([y (resumed-outer state)])
                       (unless (eq? y (frozen-stop rec))
                         (unless y
                           (all-interrupts-on!)
                           (error 'prim:catch^ "a frozen run ends before its stop" rec))
                         (let ([next (thunk-s1 y)])
                           (thunk-code-set! y code)
                           (thunk-s1-set! y 0)
                           (tag next))))
                     (retire-record! rec))]
                  [else
                   (all-interrupts-on!)
                   (error 'prim:catch^ "unsupported thunk state at re-raise" state)])
                (loop link)))))
        (set-update-list-head! stop))))

  ;; re-raise-update-in-window! in a window of its own. Count 0 at
  ;; entry and exit.
  (define (re-raise-update! stop payload message)
    (disable-interrupts)
    (re-raise-update-in-window! stop payload message)
    (enable-interrupts))

  ;;; The mask primops

  #| Note [Mask frames]

  The mask state is thread-mask: 0 unmasked, 1 masked
  uninterruptible, 2 masked interruptible (getMaskingState#'s
  numbers). maskAsyncExceptions# sets 2, maskUninterruptible# 1,
  unmaskAsyncExceptions# 0, whatever the old state was (as GHC).

  - Every call pushes a mask frame (D302): a handler-frame with the
    mask tag (mask-frame? in (vhc runtime thread)), escape #f, and the
    mask to go back to (the mask before the call). GHC pushes a
    return frame (stg_*_ret) at every call too, also when the mask
    stays (Exception.cmm 161-275). handle pushes one with mask 0
    under a handler entered at saved mask 0.
  - The push and the new mask are one window: inside a thunk a
    delivery between them would let a resumer write the old thread's
    mask (D300 (6)). Then io is forced and run: GHC applies io under
    the new state, so a thunk io is evaluated there too.
  - Normal return: pop-mask-frame! pops the top frame and goes back
    to the mask read from the frame, not from a closure. So a
    control0# resume can re-base it (rules 2 and 3 in (vhc runtime
    cont)), and a frozen thunk's resume puts a copy back on the
    forcer (Note [Resuming] in (vhc runtime thunk)). When the frame's
    mask is the current one there is no write and no look at the
    pending list: an entry pending at 0 -> 0 waits for the next safe
    point.
  - Every walker of the handler list passes mask frames: the raise
    funnel, deliver-pending!, has-handler-frame?, retry#, the STM
    landings on a retry. A restart records the ones pushed inside a
    forced thunk (sched's frames-in-thunks, D303). A landing pops to
    its frame's outer, so the mask frames above it go (GHC's unwind).
  - An exception passing through: nothing to do here. The catch#
    frame saved the mask when it was pushed, and its landing restores
    it. GHC 9.14 instead replays the mask frames it crosses
    (raiseExceptionHelper; older GHCs saved the mask in the catch
    frame, as we do). Both give the same state because of one
    invariant: every IO action returns normally with the mask it was
    entered with. So the mask at the raise, unwound through the
    crossed frames, is the mask at the catch# push. Every writer of
    the mask must keep this: the mask primops restore it, handle ends
    at the saved state, reset-haskell-state! is for tools only. A new
    writer (STM's catch, a resume) must save and restore the mask
    like catch# (stm.sls does).
  - GHC also avoids growing the stack: when the frame on top is the
    return frame that would set the state being set now (mask from
    unmasked with a mask_ret on top, unmask with an unmask_ret on
    top), it pops it and pushes nothing. Not ported (spec §11, D302):
    a Chez procedure can't see its caller's frame through documented
    Chez. So a mask primop loop in tail position grows the Chez stack
    (heap memory, not a crash), and inside a control0# region
    unmask (block X) resumes X at block's mask, not the resumer's.
  - Several values: outside the contract, as GHC.
  - with-mask has no `!`: on a normal return it puts the old mask
    back, so the call leaves no change. An exception leaves the new
    mask, and the catch# landing restores it.
  - A Scheme-level escape out of a mask primop leaves its mask frame
    on the list, as a catch# frame (the tool rule, the header).
  - Pending async exceptions are delivered when the mask goes to 0:
    at unmaskAsyncExceptions#'s entry, and in pop-mask-frame! and
    restore-mask! when they write 0 (the end of mask_, a handler
    that ran unmasked before). Both write the mask first, then look,
    in one window: GHC's stg_unmaskAsyncExceptionszh and
    stg_unmaskAsyncExceptionszh_ret. GHC looks at unmask only when
    the thread was masked; ours looks at mask 0 too, so a pending
    exception there is raised a few steps earlier. Not observable.
  - The same window checks the allocation limit first (sched's
    check-alloc-limit!), so a thread over it gets
    AllocationLimitExceeded there (D283).
  |#

  ;; Writes the mask on a return to an older state. t is the current
  ;; thread. With m 0 the allocation limit is checked (Note [The
  ;; allocation limit] in (vhc runtime sched)), and a pending async
  ;; exception is raised here (Note [Delivery]): inside a transaction
  ;; that aborts it. stm.sls's landings use it too: atomically# calls
  ;; it with the trec cleared, so a delivery there goes to the frame
  ;; outside; catchRetry# and catchSTM# with the trec at the parent.
  (define (restore-mask! t m)
    (disable-interrupts)
    (thread-mask-set! t m)
    (when (= m 0)
      (check-alloc-limit! t)
      (when (pair? (thread-pending t))
        (deliver-pending!)))
    (enable-interrupts))

  ;; Pushes a mask frame that goes back to mask m. In the caller's
  ;; window. See Note [Mask frames].
  (define (push-mask-frame! t m)
    (let ([hs (thread-handlers t)])
      (thread-handlers-set!
       t (cons (make-handler-frame mask-frame-tag (update-list-head) m #f
                                   (metacont-depth t) hs)
               hs))))

  ;; The exit of a mask primop, or of a handler entered at 0: pops the
  ;; top frame (a mask frame, else a Chez error) and goes back to its
  ;; mask. Count 0 at entry and exit. Gives v.
  (define (pop-mask-frame! v)
    (disable-interrupts)
    (let* ([t (current-thread)]
           [hs (thread-handlers t)])
      (unless (and (pair? hs) (mask-frame? (car hs)))
        (all-interrupts-on!)
        (error 'pop-mask-frame! "the top frame is not a mask frame"))
      (let ([saved (handler-frame-mask (car hs))])
        (thread-handlers-set! t (handler-frame-outer (car hs)))
        (unless (= saved (thread-mask t))
          (thread-mask-set! t saved)
          ;; restore-mask!'s body, in this window.
          (when (= saved 0)
            (check-alloc-limit! t)
            (when (pair? (thread-pending t)) (deliver-pending!))))
        (enable-interrupts)
        v)))

  ;; See Note [Mask frames]. deliver-pending! returns only in a
  ;; resumer: then the resumer goes on here.
  (define (with-mask new io)
    (disable-interrupts)
    (let ([t (current-thread)])
      (push-mask-frame! t (thread-mask t))
      (thread-mask-set! t new)
      ;; restore-mask!'s body, in this window.
      (when (= new 0)
        (check-alloc-limit! t)
        (when (pair? (thread-pending t)) (deliver-pending!))))
    (enable-interrupts)
    (pop-mask-frame! (apply1 (whnf io) 0)))

  ;; maskAsyncExceptions# io s. State# is erased.
  (define (prim:maskAsyncExceptions^ io) (with-mask 2 io))

  ;; maskUninterruptible# io s.
  (define (prim:maskUninterruptible^ io) (with-mask 1 io))

  ;; unmaskAsyncExceptions# io s.
  (define (prim:unmaskAsyncExceptions^ io) (with-mask 0 io))

  ;; getMaskingState# s: 0, 1 or 2, one value.
  (define (prim:getMaskingState^) (thread-mask (current-thread)))

  ;;; The tool rule

  ;; One thread, no frame, the head #f, unmasked, no transaction: the
  ;; state after a Scheme-level catch. A tool must call it before it
  ;; runs more Haskell code (see the header).
  (define (reset-haskell-state!)
    (reset-scheduler!)
    (let ([t (current-thread)])
      (thread-handlers-set! t '())
      (set-update-list-head! #f)
      (thread-mask-set! t 0)
      (thread-trec-set! t #f)))

  ;;; An uncaught exception in a thread

  ;; For a base-exception-handler. A Haskell exception that no catch#
  ;; caught ends a forked thread with status died (base's childHandler
  ;; has already reported it). Before that, each thunk the thread left
  ;; under evaluation gets the re-raise update, as GHC's
  ;; raiseExceptionHelper does before the thread dies: no thunk stays
  ;; blackholed by a dead thread. The walk and the head cut are one
  ;; window, so no async exception is delivered in the middle. The
  ;; throwers wake when it exits. Anything else goes to (fallback c):
  ;; a Chez error, a panic, a raise in the main thread or with no
  ;; thread current, and a raise in the update. Never raises if
  ;; fallback doesn't: a raise in a base handler loops (internal) or
  ;; reaches the first forker's handlers (portable).
  (define (handle-uncaught! c fallback)
    (let ([t (current-thread)])
      (if (and t (not (main-thread? t)) (haskell-exception? c))
          ;; box: a raised #f still shows up.
          (let ([bad (guard (e [else (box e)])
                       (re-raise-update! #f (haskell-exception-payload c)
                                         (if (message-condition? c)
                                             (condition-message c)
                                             raise-message))
                       #f)])
            (cond
              [bad (fallback (unbox bad))]
              [else (thread-exit! status-died)]))
          (fallback c))))

  ;;; The text of an uncaught exception

  ;; displayException payload, as a Scheme string, when base is loaded.
  ;; Else #f. Also #f for a symbol payload: a runtime raise whose base
  ;; name is not loaded gives its placeholder, a symbol, even when
  ;; these two names are (base loaded in part). Else payload must be a
  ;; SomeException, as base's throw gives: compiled code does not
  ;; check it. Runs Haskell code, so it may raise or never return. A
  ;; tool calls it with the tool rule done, under its own catcher.
  (define (display-exception-text payload)
    (if (and (not (symbol? payload))
             (top-level-bound? display-exception-name)
             (top-level-bound? some-exception-dict-name))
        (let* ([sel (whnf (top-level-value display-exception-name))]
               [method (whnf (apply1 sel (top-level-value some-exception-dict-name)))])
          (haskell-string->string (apply1 method payload)))
        #f))

  ;; At most this many chars of a displayed exception: an infinite
  ;; String must not hang the tool.
  (define display-cap 10000)

  ;; The text of the Haskell String s, forced char by char. Past
  ;; display-cap chars, "..." ends it. A Char is its code point; one
  ;; that is no Scheme char (a surrogate) becomes U+FFFD.
  (define (haskell-string->string s)
    (let-values ([(port text) (open-string-output-port)])
      (let loop ([cell (whnf s)] [n 0])
        (cond
          [(= (data->tag cell) 0) (void)]
          [(= n display-cap) (put-string port "...")]
          [else
           (put-char port (code->char (force-car! cell)))
           (loop (force-cdr! cell) (+ n 1))]))
      (text)))

  ;; The char of code point c, or U+FFFD.
  (define (code->char c)
    (if (or (< c 0) (> c #x10FFFF) (<= #xD800 c #xDFFF))
        #\xFFFD
        (integer->char c)))

  ;;; raise#, raiseIO#

  ;; The text a Scheme-level catcher prints when nothing catches it
  ;; and base is not loaded (with base, vhc-run prints
  ;; displayException's text).
  (define raise-message "Haskell exception")

  ;; raise# e: never returns.
  (define (prim:raise^ e) (raise-haskell-exception e raise-message))

  ;; raiseIO# e s: as raise# (GHC's stg_raiseIOzh jumps to
  ;; stg_raisezh). State# is erased.
  (define (prim:raiseIO^ e) (raise-haskell-exception e raise-message)))
