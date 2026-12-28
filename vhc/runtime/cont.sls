;;; newPromptTag#, prompt#, control0#: delimited continuations (spec
;;; §8.6, D57, D300, docs/runtime.md). See Note [Delimited
;;; continuations].
;;;
;;; The records and the list helpers are in (vhc runtime thread)
;;; (Note [The metacontinuation] there): control, stm and sched use
;;; them too. Nothing imports this library but the umbrella.
;;;
;;; The mask follows GHC's three rules (D302): see Note [Delimited
;;; continuations]. A prompt# inside a thunk frozen by a delivery
;;; comes back on the resumer as a copy (Note [Resuming] in (vhc
;;; runtime thunk)).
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
    resumer is than the capture. Copies get the resumer's head and
    trec, and the masks of rule 3. Nothing captured is ever changed,
    so k can run many times, in any thread.
  - The mask: GHC's three rules (Note [Continuations and async
    exception masking] in rts/Continuation.c; D302). The region's
    handler frames include its mask frames (Note [Mask frames] in
    (vhc runtime control)).
    1. At capture the mask becomes the prompt's. When that drops it
       to 0, a pending async exception is delivered in outer, before
       f runs (not on kb's stack: kb would hold the region). A mask
       frame in the region changes nothing: GHC returns through the
       outermost one, and its saved mask is the prompt's mask (the
       invariant).
    2. At a resume the mask becomes the capture mask iff the region
       holds a mask frame (masked?), else the resumer's stays. When
       that sets 0, pending entries are looked at in kb before m
       (GHC returns through stg_unmaskAsyncExceptionszh_ret).
    3. The copies of the outermost region mask frame and of every
       handler frame below it get the resumer's mask; frames above it
       keep theirs. With no mask frame they all get it (T23513). A
       copied prompt frame gets the resumer's mask iff no region mask
       frame sits below it.
    region-masks, below-outermost-mask and above-mask are the spike's
    (spikes/s10-cont/cont.ss).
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
  ;; head must be the current head. It always is by nesting: a
  ;; prompt# inside a frozen thunk comes back on the resumer as a copy
  ;; with the same head (Note [Resuming] in (vhc runtime thunk)). Else
  ;; a Chez error, not a jump to a wrong outer. The check comes before
  ;; the pop, so the error changes nothing. No frame at all is
  ;; pop-prompt-frame!'s error.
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
  ;; mask: the mask at the capture. masked?: a mask frame in hframes
  ;; (rule 2). hdepth, mdepth: the matching frame's.
  (define-record-type captured
    (fields kb above hframes mask masked? hdepth mdepth)
    (nongenerative vhc:captured-2)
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
             [hframes (list-head hs n)]
             [cap (make-captured kb above hframes capture-mask
                                 (exists mask-frame? hframes)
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
         ;; Rule 3 for the copies.
         (let ([above (captured-above cap)]
               [hframes (captured-hframes cap)])
           (splice-prompt-frames! t above (make-list (length above) head)
                                  (map (lambda (frame) (above-mask cap frame mask)) above)
                                  trec dh dm)
           (splice-handler-frames! t hframes (make-list (length hframes) head)
                                   (region-masks cap mask) dm))
         ;; Rule 2.
         (let ([to-0? (and (captured-masked? cap) (= (captured-mask cap) 0))])
           (when (captured-masked? cap) (thread-mask-set! t (captured-mask cap)))
           (call-in-continuation (captured-kb cap)
                                 (lambda ()
                                   (enable-interrupts)
                                   (when to-0? (restore-mask! (current-thread) 0))
                                   (apply1 (whnf m) 0))))))))

  ;; The masks of the copies of the region's handler frames, top first
  ;; (rule 3): the outermost mask frame and every frame below it get
  ;; resumer-mask, the frames above it keep theirs. No mask frame: all
  ;; get it.
  (define (region-masks cap resumer-mask)
    (let ([frames (captured-hframes cap)])
      (map (lambda (frame below?) (if below? resumer-mask (handler-frame-mask frame)))
           frames (below-outermost-mask frames))))

  ;; For frames, top first: #t for the outermost mask frame and the
  ;; frames below it, #f for the others. All #t with no mask frame.
  (define (below-outermost-mask frames)
    ;; bottom: the frames bottom first. Up to and with the first mask
    ;; frame seen from the bottom: #t.
    (let loop ([bottom (reverse frames)] [acc '()] [seen? #f])
      (if (null? bottom)
          acc
          (loop (cdr bottom) (cons (not seen?) acc)
                (or seen? (mask-frame? (car bottom)))))))

  ;; A copied prompt frame's mask (rule 3): resumer-mask when no
  ;; mask frame of the region is below pf, else its own.
  (define (above-mask cap pf resumer-mask)
    (let ([pos (- (prompt-frame-hdepth pf) (captured-hdepth cap))])
      ;; i: the place of a region frame from the bottom (1 is the
      ;; first frame above the matching prompt). pf sits above the
      ;; first pos frames.
      (let loop ([bottom (reverse (captured-hframes cap))] [i 1])
        (cond
          [(null? bottom) resumer-mask]
          [(mask-frame? (car bottom))
           (if (< pos i) resumer-mask (prompt-frame-mask pf))]
          [else (loop (cdr bottom) (+ i 1))])))))
