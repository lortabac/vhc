;;; Spike S10 part 2: prompt#, control0# and the resume, on the
;;; patched runtime (patches.ss). The draft of (vhc runtime cont)
;;; (T02) and of the splice (T03, T03b). load.ss evals it after the
;;; runtime, with cont-mode set by patches.ss.
;;;
;;; The model (README "Method"):
;;; - prompt# pushes a prompt frame on thread-metacont and runs its
;;;   body in the empty continuation. The body's exit pops the top
;;;   frame and calls its outer (a call/cc continuation).
;;; - control0# finds the innermost frame with the tag, takes the
;;;   region (call/cc in the body: it reaches only the body), cuts both
;;;   lists to the frame, drops the frame (GHC) and calls f in the
;;;   frame's outer.
;;; - k m pushes an end-of-region frame (tag #f, outer: the resumer's
;;;   continuation), then copies of the region's prompt frames and
;;;   handler frames, re-based by counts, then runs m in the region.
;;; - The mask rules are GHC's (Note [Continuations and async
;;;   exception masking] in rts/Continuation.c): 1 at capture, 2 and 3
;;;   at the resume.
(library (s10c cont)
  (export prim:newPromptTag^ prim:prompt^ prim:control0^
          cont-mode cont-counter reset-cont-counters!)
  (import (chezscheme)
          (vhc runtime thread)
          (vhc runtime exception)
          (vhc runtime thunk)
          (only (vhc runtime control) restore-mask!)
          (only (vhc runtime prims) run-in-empty-continuation)
          (vhc runtime apply))

  ;; fixed, mask-frames, no-mask-frames or kf1-outer (patches.ss).
  (define cont-mode 'fixed)

  ;;; Counters, for the rows

  (define counters (make-eq-hashtable))

  (define (tick! s)
    (disable-interrupts)
    (hashtable-update! counters s (lambda (n) (+ n 1)) 0)
    (enable-interrupts))

  (define (cont-counter s) (hashtable-ref counters s 0))

  (define (reset-cont-counters!)
    (hashtable-clear! counters)
    (reset-landing-top-mismatch!))

  ;;; The captured continuation

  ;; kb: the body's continuation at control0#. above: the prompt
  ;; frames above the matching one, top first. hframes: the handler
  ;; frames of the region, top first. mask: the mask at the capture.
  ;; masked?: a mask frame in hframes. hdepth, mdepth, pmask: the
  ;; matching frame's.
  (define-record-type captured
    (fields kb above hframes mask masked? hdepth mdepth pmask)
    (nongenerative s10c:captured)
    (sealed #t))

  ;;; newPromptTag#

  (define tag-ids 0)

  (define (prim:newPromptTag^)
    (disable-interrupts)
    (set! tag-ids (+ tag-ids 1))
    (let ([tag (make-prompt-tag tag-ids)])
      (enable-interrupts)
      tag))

  ;;; prompt#

  ;; prompt# tag io s. State# is erased. Gives io's value. The outer
  ;; is call/cc: a frame copied into a region exits through it once
  ;; per resume (D299 (2)). kf1-outer takes it by call/1cc.
  (define (prim:prompt^ tag io)
    ((if (eq? cont-mode 'kf1-outer) call/1cc call/cc)
     (lambda (outer)
       (let ([t (current-thread)])
         (disable-interrupts)
         (push-prompt-frame!
          t
          (make-prompt-frame tag outer (update-list-head) (length (thread-handlers t))
                             (+ 1 (metacont-depth t)) (thread-mask t) (thread-trec t)))
         (enable-interrupts)
         (tick! 'prompt-pushes)
         (run-in-empty-continuation
          (lambda ()
            (exit-region! (apply1 (whnf io) 0))))))))

  ;; The body's exit: pop the top frame (this prompt's, a copy, or an
  ;; end-of-region frame) and go to its outer with v. no-mask-frames:
  ;; an end-of-region frame sets the resumer's mask (Q1 (b)'s rule 3).
  (define (exit-region! v)
    (let* ([t (current-thread)]
           [f (pop-prompt-frame! t)])
      (when (and (eq? cont-mode 'no-mask-frames) (not (prompt-frame-tag f)))
        (restore-mask! t (prompt-frame-mask f)))
      ((prompt-frame-outer f) v)))

  ;;; control0#

  (define no-prompt-message
    "GHC.Internal.Exts.control0#: no matching prompt in the current continuation")

  ;; control0# tag f s. Fails (NoMatchingContinuationPrompt, nothing
  ;; changed) with no frame, with a thunk under evaluation between
  ;; (the head moved) or an STM level between (the trec differs: C1).
  (define (prim:control0^ tag f)
    (disable-interrupts)
    (let ([t (current-thread)])
      (let-values ([(frame above) (find-prompt-frame t tag)])
        (if (not (and frame
                      (eq? (update-list-head) (prompt-frame-head frame))
                      (eq? (thread-trec t) (prompt-frame-trec frame))))
            (begin
              (enable-interrupts)
              (raise-base-exception no-matching-continuation-prompt-name
                                    'NoMatchingContinuationPrompt no-prompt-message))
            (call/cc
             (lambda (kb)
               (let* ([hs (thread-handlers t)]
                      [n (- (length hs) (prompt-frame-hdepth frame))]
                      [hframes (list-head hs n)]
                      [cap-mask (thread-mask t)]
                      [pmask (prompt-frame-mask frame)]
                      [k (make-captured kb above hframes cap-mask (exists mask-frame? hframes)
                                        (prompt-frame-hdepth frame)
                                        (prompt-frame-mdepth frame) pmask)])
                 ;; Rule 1: the prompt's mask.
                 (thread-mask-set! t pmask)
                 (thread-handlers-set! t (list-tail hs n))
                 ;; The matching frame goes too (GHC).
                 (cut-metacont! t (- (prompt-frame-mdepth frame) 1))
                 (enable-interrupts)
                 (call-in-continuation
                  (prompt-frame-outer frame)
                  (lambda ()
                    ;; Back to 0: a pending entry is delivered here, as
                    ;; GHC's unmask return frame does.
                    (when (and (= pmask 0) (not (= cap-mask 0)))
                      (restore-mask! (current-thread) 0))
                    (apply1 (apply1 (whnf f) (lambda (m) (lambda (s) (apply-k k m)))) 0))))))))))

  ;;; The resume

  ;; k m: run m in the region, with its frames copied (D299 (4)).
  (define (apply-k k m)
    (call/cc
     (lambda (r)
       (disable-interrupts)
       (let* ([me (current-thread)]
              [hs (thread-handlers me)]
              [rmask (thread-mask me)]
              [head (update-list-head)]
              [trec (thread-trec me)]
              [d-end (+ 1 (metacont-depth me))]
              ;; The end-of-region frame takes the matching frame's
              ;; place: dm, dh re-base the region's counts.
              [dm (- d-end (captured-mdepth k))]
              [dh (- (length hs) (captured-hdepth k))]
              [hframes (captured-hframes k)]
              [masked? (captured-masked? k)]
              [masks (region-masks k rmask)])
         (thread-metacont-set!
          me
          (cons (make-prompt-frame #f r head (length hs) d-end rmask trec)
                (thread-metacont me)))
         (tick! 'end-frames-pushed)
         (for-each
          (lambda (f)
            (thread-metacont-set!
             me
             (cons (make-prompt-frame (prompt-frame-tag f) (prompt-frame-outer f) head
                                      (+ (prompt-frame-hdepth f) dh)
                                      (+ (prompt-frame-mdepth f) dm)
                                      (above-mask k f rmask) trec)
                   (thread-metacont me)))
            (tick! 'copies-made))
          (reverse (captured-above k)))
         (thread-handlers-set!
          me
          (splice-frames! hframes masks (map (lambda (f) head) hframes) hs dm))
         ;; Rule 2, only with a mask frame in the region (GHC's
         ;; apply_mask_frame). no-mask-frames: when the capture mask
         ;; is not the prompt's.
         (let ([cap (captured-mask k)])
           (when (if (eq? cont-mode 'no-mask-frames) (not (= cap (captured-pmask k))) masked?)
             (thread-mask-set! me cap))
           (enable-interrupts)
           (call-in-continuation
            (captured-kb k)
            (lambda ()
              (when (and (= (thread-mask (current-thread)) 0) (not (= rmask 0)))
                (restore-mask! (current-thread) 0))
              (apply1 (whnf m) 0))))))))

  ;; The saved masks of the region's handler frames after the resume,
  ;; top first (rule 3): the outermost mask frame and every frame
  ;; below it take the resumer's mask, frames above it keep theirs.
  ;; No mask frame: all take it (T23513: the catch frame). So in
  ;; no-mask-frames mode all do.
  (define (region-masks k rmask)
    (let* ([fs (captured-hframes k)]
           [below? (below-outermost-mask fs)])
      (map (lambda (f b?) (if b? rmask (handler-frame-mask f))) fs below?)))

  ;; For frames top first: #t for the outermost mask frame and the
  ;; frames below it, #t for all when there is none.
  (define (below-outermost-mask fs)
    (let loop ([rev (reverse fs)] [acc '()] [seen? #f])
      ;; rev: bottom first. Before the first mask frame: #t.
      (if (null? rev)
          acc
          (let ([f (car rev)])
            (loop (cdr rev) (cons (not seen?) acc) (or seen? (mask-frame? f)))))))

  ;; A copied prompt frame's mask: the resumer's when no mask frame
  ;; of the region is below it (the same rule as for catch frames),
  ;; else its own.
  (define (above-mask k f rmask)
    (let ([pos (prompt-frame-hdepth f)]
          [base (captured-hdepth k)])
      ;; The outermost mask frame's position, from the bottom (1 is
      ;; the first frame above the prompt).
      (let loop ([rev (reverse (captured-hframes k))] [i 1])
        (cond
          [(null? rev) rmask]
          [(mask-frame? (car rev))
           (if (< (- pos base) i) rmask (prompt-frame-mask f))]
          [else (loop (cdr rev) (+ i 1))]))))

  ;; Copies of frames (top first) on hs: outer re-linked, depth + dm,
  ;; the given masks and heads. Gives the new list.
  (define (splice-frames! frames masks heads hs dm)
    (let loop ([fs (reverse frames)] [ms (reverse masks)] [hd (reverse heads)] [outer hs])
      (if (null? fs)
          outer
          (let ([f (car fs)])
            (tick! 'copies-made)
            (loop (cdr fs) (cdr ms) (cdr hd)
                  (cons (make-handler-frame (handler-frame-handler f) (car hd) (car ms)
                                            (handler-frame-escape f)
                                            (+ dm (handler-frame-depth f)) outer)
                        outer))))))

  ;;; Frozen runs (T03, T03b)

  ;; The thunks from x down to t, t too.
  (define (run-thunks x t)
    (let loop ([y x] [acc '()])
      (cond
        [(eq? y t) (cons t acc)]
        [(not y) acc]
        [else (loop (thunk-s1 y) (cons y acc))])))

  ;; resume!'s hook, in its window, after the head write: me resumes
  ;; rec at t. The frames pushed inside the part of the run that runs
  ;; again (their head is a thunk from rec's dhead down to t) go on me,
  ;; re-based by counts. Masks stay (the run runs at the forcer's
  ;; mask, D278 (5)); heads stay (the thunks are on me's list now).
  (define (frozen-splice! rec me t)
    (let* ([run (run-thunks (frozen-dhead rec) t)]
           [pfs (filter (lambda (f) (memq (prompt-frame-head f) run)) (frozen-metacont rec))]
           [hfs (filter (lambda (f) (memq (handler-frame-head f) run)) (frozen-frames rec))])
      (tick! 'frozen-resumes)
      (unless (and (null? pfs) (null? hfs))
        (let* ([low (and (pair? pfs) (car (last-pair pfs)))]
               [base-m (if low
                           (- (prompt-frame-mdepth low) 1)
                           (handler-frame-depth (car (last-pair hfs))))]
               [base-h (if low
                           (- (prompt-frame-hdepth low)
                              (length (filter (lambda (f)
                                                (< (handler-frame-depth f)
                                                   (prompt-frame-mdepth low)))
                                              hfs)))
                           0)]
               [hs (thread-handlers me)]
               [dm (- (metacont-depth me) base-m)]
               [dh (- (length hs) base-h)])
          (thread-handlers-set!
           me
           (splice-frames! hfs (map handler-frame-mask hfs) (map handler-frame-head hfs) hs dm))
          (for-each
           (lambda (f)
             (tick! 'copies-made)
             (thread-metacont-set!
              me
              (cons (make-prompt-frame (prompt-frame-tag f) (prompt-frame-outer f)
                                       (prompt-frame-head f)
                                       (+ (prompt-frame-hdepth f) dh)
                                       (+ (prompt-frame-mdepth f) dm)
                                       (prompt-frame-mask f) (thread-trec me))
                    (thread-metacont me))))
           (reverse pfs))))))

  ;; At load: thunk can't import cont, so cont hands thunk its splice.
  ;; T02/T03 need another way (a library under both, or the splice in
  ;; thread).
  (set-resume-splice-hook! frozen-splice!))
