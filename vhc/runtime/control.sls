;;; catch#, raise#, raiseIO#: the handler stack (spec §8.2, §8.6,
;;; docs/runtime.md).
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
;;; A Chez error or a &haskell-panic is a plain Scheme raise: it never
;;; looks at the frames, so catch# lets it through. So is a Haskell
;;; raise with no frame left. It leaves the frames it crossed on
;;; thread-handlers, the head where it was, and the mask. A crossed
;;; frame's escape is still live: the next Haskell raise resumes the
;;; dead catch#'s continuation. Its handler runs and whatever followed
;;; that catch# runs again, silently. A landing restores the list seen
;;; at entry, so frames left inside a live catch# go when it lands:
;;; only frames above the outermost Scheme catcher stay stale.
;;;
;;; The tool rule: code that catches at the Scheme level must call
;;; (reset-haskell-state!) before it runs more Haskell code.
;;;
;;; M4: the landing writes the handler stack and thunks outside any
;;; interrupt guard. M3 has one thread and no delivery, so nothing can
;;; hurt it. M4's tier 2 (D109) needs a guard there. But
;;; with-interrupts-disabled is a dynamic-wind, so use
;;; disable-interrupts and enable-interrupts, or decide then.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - a value that is a thrown record or any Haskell value (r in
;;;   catch#): the record test tells them apart;
;;; - a test on a value that is a thunk or #f (x in re-raise-update!);
;;; - names with `:` and `^` (Note [Primop names] in (vhc backend
;;;   names)).
;;; The source is the same in both variants.
(library (vhc runtime control)
  (export prim:catch^ prim:raise^ prim:raiseIO^ reset-haskell-state!)
  (import (chezscheme)
          (vhc runtime exception)
          (vhc runtime thunk)
          (vhc runtime thread)
          (vhc runtime apply))

  ;;; catch#

  ;; catch# io handler s: runs (io s) with a handler frame pushed.
  ;; State# is erased. io and handler may be thunks: lowering never
  ;; forces a primop's lifted args. io is forced after the push, as
  ;; GHC does, so a raise while forcing it is caught here. Tools call
  ;; it too, with Scheme lambdas: (lambda (s) ...) and
  ;; (lambda (e s) ...).
  (define (prim:catch^ io handler)
    (let* ([t (current-thread)]
           [outer (thread-handlers t)]
           [r (call/1cc
               (lambda (k)
                 (thread-handlers-set!
                  t
                  (cons (make-handler-frame handler (update-list-head) (thread-mask t) k)
                        outer))
                 (apply1 (whnf io) 0)))])
      ;; The landing. Pop first: in M4 an async exception during the
      ;; rest must not aim at this frame again (its escape is shot).
      (thread-handlers-set! t outer)
      (if (thrown? r) (handle t r) r)))

  ;; An escape landed in catch#: the frame is popped. Order: the
  ;; re-raise update, the head, the mask, the handler (forced masked,
  ;; as GHC enters it).
  ;;
  ;; The mask, as GHC's stg_raisezh: the handler runs masked,
  ;; interruptible unless the saved state is uninterruptible (1 stays
  ;; 1, else 2). If the saved state was unmasked, it is unmasked again
  ;; after the handler returns: then the handler call is not in tail
  ;; position (GHC pushes a return frame too). A raise out of the
  ;; handler lands at an outer frame, which sets its own mask.
  (define (handle t th)
    (let* ([frame (thrown-frame th)]
           [payload (thrown-payload th)]
           [stop (handler-frame-head frame)])
      (re-raise-update! stop payload (thrown-message th))
      (set-update-list-head! stop)
      (let ([saved (handler-frame-mask frame)])
        (thread-mask-set! t (if (= saved 1) 1 2))
        (let ([h (whnf (handler-frame-handler frame))])
          (if (= saved 0)
              (let ([v (apply2 h payload 0)])
                (thread-mask-set! t 0)
                v)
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
  - A #f before stop means the list and the frame disagree: an
    invariant break, a Chez error. With proper nesting it can't
    happen: every thunk linked after the push sits above stop.
  - A code that is not the blackhole (frozen or resumed, M4) is a
    Chez error for now, like force-slow.
  - The message rides along: a re-raised divZero that ends uncaught
    still prints "divide by zero".
  |#

  ;; See Note [The re-raise update].
  (define (re-raise-update! stop payload message)
    (let ([head (update-list-head)])
      (unless (eq? head stop)
        (let ([code (lambda (t fv1) (raise-haskell-exception payload message))])
          (let loop ([x head])
            (unless (eq? x stop)
              (unless x
                (error 'prim:catch^ "update list does not reach the frame's head" stop))
              (let ([state (thunk-code x)])
                (unless (blackhole? state)
                  (error 'prim:catch^ "unsupported thunk state at re-raise (M4)" state)))
              (let ([link (thunk-s1 x)])
                (thunk-code-set! x code)
                (thunk-s1-set! x 0)
                (loop link))))))))

  ;;; The tool rule

  ;; No frame, the head #f, unmasked: the state after a Scheme-level
  ;; catch. A tool must call it before it runs more Haskell code (see
  ;; the header).
  (define (reset-haskell-state!)
    (let ([t (current-thread)])
      (thread-handlers-set! t '())
      (set-update-list-head! #f)
      (thread-mask-set! t 0)))

  ;;; raise#, raiseIO#

  ;; The text a Scheme-level catcher prints when nothing catches it.
  ;; T07 prints the payload through displayException when base is
  ;; loaded.
  (define raise-message "Haskell exception")

  ;; raise# e: never returns.
  (define (prim:raise^ e) (raise-haskell-exception e raise-message))

  ;; raiseIO# e s: as raise# (GHC's stg_raiseIOzh jumps to
  ;; stg_raisezh). State# is erased.
  (define (prim:raiseIO^ e) (raise-haskell-exception e raise-message)))
