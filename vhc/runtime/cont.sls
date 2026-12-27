;;; newPromptTag#, prompt#, control0#: delimited continuations (spec
;;; §8.6, D57, D300, docs/runtime.md). See Note [Delimited
;;; continuations].
;;;
;;; The records and the list helpers are in (vhc runtime thread)
;;; (Note [The metacontinuation] there): control, stm and sched use
;;; them too. Nothing imports this library but the umbrella.
;;;
;;; Not here yet: mask frames and GHC's mask rules 2 and 3 at a
;;; resume, a prompt# inside a thunk frozen by a delivery (S05's next
;;; tasks).
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - call/cc and call-in-continuation: the model is built on them;
;;; - a top-level variable that is set! (next-tag-id), in a window.
;;;   M12 needs a lock;
;;; - names with `:` and `^` (Note [Primop names] in (vhc backend
;;;   names)).
;;; The source is the same in both variants.
(library (vhc runtime cont)
  (export prim:newPromptTag^ prim:prompt^ prim:control0^)
  (import (chezscheme)
          (vhc runtime thread)
          (only (vhc runtime exception) raise-base-exception
                no-matching-continuation-prompt-name)
          (only (vhc runtime thunk) update-list-head whnf)
          (only (vhc runtime control) restore-mask!)
          (only (vhc runtime prims) run-in-empty-continuation)
          (only (vhc runtime apply) apply1 apply2))

  #| Note [Delimited continuations]

  The model is spike S10's (spikes/s10-cont/, D299), and D300.

  - prompt# tag io: push a prompt frame (Note [The metacontinuation]
    in (vhc runtime thread)) whose outer is prompt#'s own
    continuation (call/cc), then run io in the empty continuation
    (run-in-empty-continuation). So a call/cc in the body reaches
    only the body. The body's exit (exit-region!) pops the top frame
    and goes to its outer with the value.
  - control0# tag f: find the innermost frame with tag. It fails
    with NoMatchingContinuationPrompt, and changes nothing, when
    there is none, when a thunk is under evaluation between (the
    head moved), or when the trec is not the one at the push (an
    atomically# or catchSTM# between, D300 (3)). GHC's Note [When
    capturing the continuation fails] in rts/Continuation.c. Else take the
    body's continuation kb (call/cc), keep the handler frames and
    prompt frames above the matching frame, cut both lists to it, and
    drop the matching frame too (GHC). Then call f with k in the
    frame's outer.
  - k is a function value of arity 2 (m, then State#), as GHC's
    stg_CONTINUATION. k m pushes an end-of-region frame (outer: the
    resumer's continuation), then copies of the region's prompt
    frames, then copies of its handler frames, then runs m in kb. The
    copies are placed by counts: dh and dm are how much deeper the
    resumer is than the capture. Copies get the resumer's head, mask
    and trec. Nothing captured is ever changed, so k can run many
    times, in any thread.
  - The mask: GHC's rule 1. At capture the mask becomes the prompt's.
    When that drops it to 0, a pending async exception is delivered
    in outer, before f runs (not on kb's stack: kb would hold the
    region). At a resume the thread keeps the resumer's mask: with no
    mask frame in the region, GHC's rules 2 and 3 give that too.
    captured keeps the mask at the capture: rule 2 (S05's mask-frame
    task) reads it.
  - Windows: every write of handlers or metacont, and the jump that
    goes with it, is one window that starts before the read of
    (current-thread). The capture, the resume and the exit end their
    window in the target continuation (the first form of the
    call-in-continuation thunk). So no delivery sees a half-done
    state, and no resumer of a frozen thunk finishes a write on
    another thread (D300 (6)). Only catch#'s window has a test (a
    delivery just before its push, rt-cont.ss); the others hold by
    reading.
  - Two newPromptTag# calls must never be merged: each gives a fresh
    tag. State# is erased, so only the IR's effect (read_write) and
    the lack of a CSE pass keep two calls apart.
  - Winders: call-in-continuation runs the dynamic-wind thunks
    between two continuations. Haskell code has none (D46).
  |#

  ;;; newPromptTag#

  ;; The id of the next tag. 0 is the end-of-region tag's (thread).
  (define next-tag-id 1)

  ;; newPromptTag# s. State# is erased. A fresh tag, its id taken in a
  ;; window.
  (define (prim:newPromptTag^)
    (disable-interrupts)
    (let ([id next-tag-id])
      (set! next-tag-id (+ id 1))
      (enable-interrupts)
      (make-prompt-tag id)))

  ;;; prompt#

  ;; prompt# tag io s. State# is erased. io may be a thunk: it is
  ;; forced after the push, inside the body, as catch# does. Gives
  ;; io's value, or f's value from a control0#. Every way back into
  ;; outer comes at count 0.
  (define (prim:prompt^ tag io)
    (call/cc
     (lambda (outer)
       (disable-interrupts)
       (let ([t (current-thread)])
         (push-prompt-frame!
          t
          (make-prompt-frame tag outer (update-list-head)
                             (length (thread-handlers t)) (+ 1 (metacont-depth t))
                             (thread-mask t) (thread-trec t))))
       (run-in-empty-continuation
        (lambda ()
          (enable-interrupts)
          (exit-region! (apply1 (whnf io) 0)))))))

  ;; The body's exit, at count 0: pop the top frame (this prompt's, a
  ;; copy, or an end-of-region frame) and go to its outer with v. Its
  ;; head must be the current head. It always is by nesting. A prompt#
  ;; inside a thunk frozen by a delivery and resumed in another thread
  ;; breaks it (S05's next tasks): a Chez error, not a jump to a wrong
  ;; outer. The check comes before the pop, so the error changes
  ;; nothing. No frame at all is pop-prompt-frame!'s error.
  (define (exit-region! v)
    (disable-interrupts)
    (let* ([t (current-thread)]
           [mc (thread-metacont t)])
      (when (and (pair? mc)
                 (not (eq? (prompt-frame-head (car mc)) (update-list-head))))
        (all-interrupts-on!)
        (error 'prim:prompt^ "the top prompt frame is not this body's"))
      (let ([frame (pop-prompt-frame! t)])
        (call-in-continuation (prompt-frame-outer frame)
                              (lambda () (enable-interrupts) v)))))

  ;;; control0#

  (define no-prompt-message
    "GHC.Internal.Exts.control0#: no matching prompt in the current continuation")

  ;; control0# tag f s. State# is erased. Gives m's value when k m
  ;; resumes here. See Note [Delimited continuations].
  (define (prim:control0^ tag f)
    (disable-interrupts)
    (let ([t (current-thread)])
      (let-values ([(frame above) (find-prompt-frame t tag)])
        (if (capturable? t frame)
            (call/cc (lambda (kb) (capture! t frame above kb f)))
            (begin
              (enable-interrupts)
              (raise-base-exception no-matching-continuation-prompt-name
                                    'NoMatchingContinuationPrompt
                                    no-prompt-message))))))

  ;; Can control0# capture to frame (#f: none found)? The head and the
  ;; trec must be the ones at the push.
  (define (capturable? t frame)
    (and frame
         (eq? (update-list-head) (prompt-frame-head frame))
         (eq? (thread-trec t) (prompt-frame-trec frame))))

  ;; What control0# keeps (k's data). kb: the body's continuation at
  ;; control0#. above: the prompt frames above the matching one, top
  ;; first. hframes: the handler frames of the region, top first.
  ;; mask: the mask at the capture (rule 2 reads it, S05's mask-frame
  ;; task). hdepth, mdepth: the matching frame's.
  (define-record-type captured
    (fields kb above hframes mask hdepth mdepth)
    (nongenerative vhc:captured)
    (sealed #t))

  ;; The capture, count 1 at entry. Never returns: f's value goes to
  ;; the frame's outer.
  (define (capture! t frame above kb f)
    (let* ([hs (thread-handlers t)]
           [n (- (length hs) (prompt-frame-hdepth frame))])
      (when (< n 0)
        (all-interrupts-on!)
        (error 'prim:control0^ "fewer handler frames than at the prompt" n))
      (let* ([capture-mask (thread-mask t)]
             [prompt-mask (prompt-frame-mask frame)]
             [cap (make-captured kb above (list-head hs n) capture-mask
                                 (prompt-frame-hdepth frame)
                                 (prompt-frame-mdepth frame))])
        (thread-handlers-set! t (list-tail hs n))
        ;; The matching frame goes too (GHC).
        (cut-metacont! t (- (prompt-frame-mdepth frame) 1))
        ;; Rule 1.
        (thread-mask-set! t prompt-mask)
        (call-in-continuation
         (prompt-frame-outer frame)
         (lambda ()
           (enable-interrupts)
           ;; Back to 0: deliver here, in outer.
           (when (and (= prompt-mask 0) (not (= capture-mask 0)))
             (restore-mask! (current-thread) 0))
           (apply2 (whnf f) (lambda (m s) (resume-region! cap m)) 0))))))

  ;;; The resume

  ;; k m, count 0 at entry: run m in the region, with an end-of-region
  ;; frame and copies of the region's frames pushed (D300 (4)). Gives
  ;; the region's value, through r.
  (define (resume-region! cap m)
    (call/cc
     (lambda (r)
       (disable-interrupts)
       (let* ([t (current-thread)]
              [hs (thread-handlers t)]
              [len (length hs)]
              [mask (thread-mask t)]
              [head (update-list-head)]
              [trec (thread-trec t)]
              [end-depth (+ 1 (metacont-depth t))]
              ;; The end-of-region frame takes the matching frame's
              ;; place: dm and dh re-base the region's counts.
              [dm (- end-depth (captured-mdepth cap))]
              [dh (- len (captured-hdepth cap))])
         (push-prompt-frame!
          t (make-end-of-region-frame r head len end-depth mask trec))
         ;; Every copy gets the resumer's mask (rule 3 with no mask
         ;; frame in the region).
         (for-each (lambda (frame)
                     (push-prompt-frame!
                      t (copy-prompt-frame frame head mask trec dh dm)))
                   (reverse (captured-above cap)))
         (thread-handlers-set!
          t (copy-handler-frames (captured-hframes cap) head mask dm hs))
         ;; The thread keeps the resumer's mask (rule 2 does nothing
         ;; with no mask frame in the region).
         (call-in-continuation (captured-kb cap)
                               (lambda ()
                                 (enable-interrupts)
                                 (apply1 (whnf m) 0))))))))
