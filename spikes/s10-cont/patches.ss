;;; Spike S10 part 2: the patches, as data. (patch-set mode here)
;;; gives, per library file, the edits load.ss applies before it
;;; evaluates the library. The last entry is cont.ss (the spike's
;;; library), from here. Modes:
;;;   fixed           the draft of T02/T03/T03b: prompt frames, the
;;;                   landings pop to the escape's frame and cut the
;;;                   metacont, the funnel skips mask frames, the
;;;                   thunk hook, the restart records live frames
;;;   mask-frames     fixed + a mask frame at every mask primop and
;;;                   under a handler entered at mask 0 (Q1 (a))
;;;   no-mask-frames  fixed, cont with Q1 (b)'s rules (shows the hole)
;;;   kf1-outer       fixed, prompt outers by call/1cc (case 4's
;;;                   negative)
;;; bench.ss uses the same sets (it copies control.sls itself).

;; forms when mode is m, else none.
(define (only-in mode m forms) (if (eq? mode m) forms '()))

;;; thread: prompt frames, the mask frame tag, the metacont helpers

(define thread-patches
  '((append
     ;; A prompt frame on thread-metacont (D57). tag: a prompt-tag, or
     ;; #f for an end-of-region frame (never matches). outer: the
     ;; call/cc continuation the body exits to. head, trec, mask: the
     ;; thread's at the push. hdepth: the handler list's length then.
     ;; mdepth: the metacont's length with this frame on it.
     (define-record-type prompt-frame
       (fields tag outer head hdepth mdepth mask trec)
       (nongenerative s10c:prompt-frame)
       (sealed #t))

     ;; newPromptTag#'s value: a fresh record, compared with eq?.
     (define-record-type prompt-tag
       (fields id)
       (nongenerative s10c:prompt-tag)
       (sealed #t))

     ;; The handler slot of a mask frame (with-mask, mask-frames mode).
     (define-record-type mask-frame-mark
       (fields name)
       (nongenerative s10c:mask-frame-mark)
       (sealed #t))

     (define mask-frame-tag (make-mask-frame-mark 'mask))

     (define (mask-frame? f) (eq? (handler-frame-handler f) mask-frame-tag))

     (define (metacont-depth t)
       (let ([mc (thread-metacont t)])
         (if (null? mc) 0 (prompt-frame-mdepth (car mc)))))

     ;; The helpers read then write: each in a window (D299 (5)).
     (define (push-prompt-frame! t f)
       (disable-interrupts)
       (thread-metacont-set! t (cons f (thread-metacont t)))
       (enable-interrupts))

     (define (pop-prompt-frame! t)
       (disable-interrupts)
       (let ([mc (thread-metacont t)])
         (when (null? mc)
           (all-interrupts-on!)
           (error 'pop-prompt-frame! "no prompt frame"))
         (thread-metacont-set! t (cdr mc))
         (enable-interrupts)
         (car mc)))

     ;; Drops the frames above depth.
     (define (cut-metacont! t depth)
       (disable-interrupts)
       (let loop ([mc (thread-metacont t)])
         (if (and (pair? mc) (> (prompt-frame-mdepth (car mc)) depth))
             (loop (cdr mc))
             (thread-metacont-set! t mc)))
       (enable-interrupts))

     ;; The innermost frame with tag, and the frames above it (top
     ;; first). #f and '() if none.
     (define (find-prompt-frame t tag)
       (let loop ([mc (thread-metacont t)] [above '()])
         (cond
           [(null? mc) (values #f '())]
           [(eq? (prompt-frame-tag (car mc)) tag) (values (car mc) (reverse above))]
           [else (loop (cdr mc) (cons (car mc) above))])))

     ;; Landings whose frame was not the first non-mask frame on the
     ;; list (must stay 0).
     (define landing-top-mismatch 0)
     (define (landing-top-mismatch-count) landing-top-mismatch)
     (define (reset-landing-top-mismatch!) (set! landing-top-mismatch 0))

     ;; The frame a landing pops: the thrown's frame, else the top one.
     ;; A landing pops it and the mask frames left above it (an escape
     ;; drops them). The ! is the spike's counter.
     (define (landing-frame! t r)
       (let ([hs (thread-handlers t)])
         (if (thrown? r)
             (let ([f (thrown-frame r)])
               (unless (let skip ([fs hs])
                         (and (pair? fs)
                              (or (eq? (car fs) f)
                                  (and (mask-frame? (car fs)) (skip (cdr fs))))))
                 (set! landing-top-mismatch (+ landing-top-mismatch 1)))
               f)
             (car hs))))

     ;; The landing's write: f's outer, the metacont cut to f's depth.
     (define (pop-to-frame! t f)
       (thread-handlers-set! t (handler-frame-outer f))
       (cut-metacont! t (handler-frame-depth f))))
    (exports make-prompt-frame prompt-frame? prompt-frame-tag prompt-frame-outer
             prompt-frame-head prompt-frame-hdepth
             prompt-frame-mdepth prompt-frame-mask prompt-frame-trec
             make-prompt-tag prompt-tag?
             mask-frame-tag mask-frame?
             metacont-depth push-prompt-frame! pop-prompt-frame! cut-metacont!
             find-prompt-frame
             landing-top-mismatch-count reset-landing-top-mismatch!
             landing-frame! pop-to-frame!)))

;;; exception: the funnel skips mask frames

(define exception-patches
  '((redefine raise-haskell-exception-in-window
     (define (raise-haskell-exception-in-window payload message)
       (let ([t (current-thread)])
         (let skip ([frames (thread-handlers t)])
           (cond
             [(null? frames)
              (enable-interrupts)
              (raise (condition (make-haskell-exception payload)
                                (make-message-condition message)))]
             [(mask-frame? (car frames)) (skip (cdr frames))]
             [else
              (let ([frame (car frames)])
                (unless (stm-frame? frame)
                  (thread-mask-set! t (if (= (handler-frame-mask frame) 1) 1 2)))
                ((handler-frame-escape frame) (make-thrown frame payload message)))])))))))

;;; thunk: live frames in a frozen run, the resume hook (T03, T03b)

(define thunk-patches
  '((replace frozen
             (define-record-type frozen
               (fields resume dhead (mutable stop) (mutable running) (mutable waiters)
                       metacont)
               (nongenerative vhc:frozen)
               (sealed #t))
             ;; frames: the live handler frames of the run, top first
             ;; (T03b). '() except after a restart.
             (define-record-type frozen
               (fields resume dhead (mutable stop) (mutable running) (mutable waiters)
                       metacont frames)
               (nongenerative s10c:frozen)
               (sealed #t)))
    (replace-in freeze-update-list! args
                (freeze-update-list! head stop resume metacont)
                (freeze-update-list! head stop resume metacont frames))
    (replace-in freeze-update-list! make
                (make-frozen resume x stop #f #f metacont)
                (make-frozen resume x stop #f #f metacont frames))
    ;; The re-frozen run keeps the frames still above it: the ones
    ;; whose head is a thunk of the run.
    (redefine refreeze!
     (define (refreeze! outer rec resume)
       (let ([stop (frozen-stop rec)])
         (recode-run! outer stop
                      (make-frozen resume outer stop #f #f (frozen-metacont rec)
                                   (frames-in-run (frozen-frames rec) outer stop))))))
    (redefine resume!
     (define (resume! t rec n)
       (let ([me (current-thread)])
         (unless (and me (= n 1))
           (all-interrupts-on!)
           (error 'force-thunk
                  (if me
                      "can't resume a frozen thunk inside a window"
                      "can't resume a frozen thunk with no current thread")))
         (let ([v (call/cc
                   (lambda (kf)
                     (frozen-running-set! rec me)
                     (frozen-waiters-set! rec (make-blackhole-waiters the-blackhole #f))
                     (recode-run! (frozen-dhead rec) t the-blackhole)
                     (thunk-code-set! t (make-resumed kf me rec (thunk-s1 t)))
                     (thunk-s1-set! t head)
                     (set! head (frozen-dhead rec))
                     ;; The run's frames go on me, in this window.
                     (resume-splice-hook rec me t)
                     ((frozen-resume rec))))])
           (enable-interrupts)
           v))))
    (append
     ;; Set by cont: thunk can't import it.
     (define resume-splice-hook (lambda (rec me t) (void)))
     (define (set-resume-splice-hook! f) (set! resume-splice-hook f))
     ;; The frames whose head is a thunk from x down to stop.
     (define (frames-in-run frames x stop)
       (let ([run (let loop ([y x] [acc '()])
                    (if (or (eq? y stop) (not y)) acc (loop (thunk-s1 y) (cons y acc))))])
         (filter (lambda (f) (memq (handler-frame-head f) run)) frames))))
    (exports set-resume-splice-hook! frozen-frames frozen-metacont)))

;; thunk imports thread with only: add the names it now needs.
(define thunk-import-patch
  '(replace import
            (only (vhc runtime thread)
                  make-blackhole blackhole? blackhole-owner thread-blackhole
                  current-thread thread-status thread-blocked-on
                  status-finished status-died all-interrupts-on!)
            (only (vhc runtime thread)
                  make-blackhole blackhole? blackhole-owner thread-blackhole
                  current-thread thread-status thread-blocked-on
                  status-finished status-died all-interrupts-on!
                  handler-frame-head)))

;;; sched: deliveries skip mask frames, the restart records live
;;; frames (T03b)

(define sched-patches
  '((redefine has-handler-frame?
     (define (has-handler-frame? t)
       (exists (lambda (f) (not (or (stm-frame? f) (mask-frame? f)))) (thread-handlers t))))
    (redefine deliver-pending!
     (define (deliver-pending!)
       (let ([n (disable-interrupts)])
         (enable-interrupts)
         (unless (= n 2)
           (all-interrupts-on!)
           (error 'deliver-pending! "the disable count is not 1" (- n 1))))
       (let* ([t (current-thread)]
              [entry (car (thread-pending t))]
              [source (throwto-msg-source entry)])
         (thread-pending-set! t (cdr (thread-pending t)))
         (when (and source (eq? (thread-blocked-on source) entry))
           (wake! source 0))
         (let loop ([fs (thread-handlers t)] [af #f] [n 0])
           (cond
             [(and (pair? fs) (mask-frame? (car fs))) (loop (cdr fs) af n)]
             [(and (pair? fs) (stm-frame? (car fs)))
              (if (eq? (handler-frame-handler (car fs)) atomically-frame-tag)
                  (loop (cdr fs) (car fs) n)
                  (loop (cdr fs) af (+ n 1)))]
             [else
              (when (or af (> n 0)) (stm-abort-hook t (and af #t) n))
              (deliver-to! t entry (and (pair? fs) (car fs)) af)])))))
    ;; No live frame can be in an async frozen run (D290 (6)): '().
    (replace-in deliver-to! frames
                (freeze-update-list! (update-list-head) stop (lambda () (k 'resume))
                                     (thread-metacont t))
                (freeze-update-list! (update-list-head) stop (lambda () (k 'resume))
                                     (thread-metacont t) '()))
    (replace-in freeze-transaction! run1
                (freeze-update-list! (update-list-head) ha resume mc)
                (freeze-update-list! (update-list-head) ha resume mc '()))
    (replace-in freeze-transaction! run2
                (freeze-update-list! ha stop
                                     (lambda () ((handler-frame-escape af) stm-rerun-mark))
                                     mc)
                (freeze-update-list! ha stop
                                     (lambda () ((handler-frame-escape af) stm-rerun-mark))
                                     mc '()))
    ;; T03b: no skip (the clause is never taken).
    (replace-in restart-transaction! skip
                [(frame-inside-thunk? t af) #f]
                [#f #f])
    (redefine restart-from!
     (define (restart-from! t af stop)
       (call/cc
        (lambda (k)
          ;; The frames above af pushed inside a forced thunk: the run
          ;; keeps them, a resume splices them back.
          (let ([frames (let loop ([fs (thread-handlers t)] [acc '()])
                          (if (eq? (car fs) af)
                              (reverse acc)
                              (loop (cdr fs)
                                    (if (eq? (handler-frame-head (car fs))
                                             (handler-frame-head af))
                                        acc
                                        (cons (car fs) acc)))))])
            (freeze-update-list! (update-list-head) stop (lambda () (k 'resume))
                                 (thread-metacont t) frames))
          (set-update-list-head! stop)
          (thread-trec-set! t #f)
          (thread-handlers-set! t (handler-frame-outer af))
          (cut-metacont! t (handler-frame-depth af))
          (thread-mask-set! t (handler-frame-mask af))
          (enable-interrupts)
          ((handler-frame-escape af) stm-rerun-mark)))))))

;;; control: the landing, the push depth, mask frames

(define (control-patches mode)
  `((replace-in prim:catch^ push
                (make-handler-frame handler (update-list-head) (thread-mask t) k 0 outer)
                (make-handler-frame handler (update-list-head) (thread-mask t) k
                                    (metacont-depth t) outer))
    (replace-in prim:catch^ landing
                (thread-handlers-set! t outer)
                (pop-to-frame! t (landing-frame! t r)))
    ,@(only-in mode 'mask-frames mask-frames-patches)))

;; Q1 (a): a mask frame for every mask primop call, as GHC pushes a
;; ret frame for each (rts/Exception.cmm 161-275, also when the mask
;; does not change), and one under a handler entered at mask 0 (GHC's
;; unmask frame, Exception.cmm 596-604). The frame saves the mask to
;; go back to; the exit reads it from the frame, so a splice can
;; re-base it (rule 3). The push has no window, as catch#'s: only this
;; thread writes its list, and a delivery between the read and the
;; write escapes past it.
(define mask-frame-helpers
  '((define (push-mask-frame! t m)
      (let ([hs (thread-handlers t)])
        (thread-handlers-set!
         t
         (cons (make-handler-frame mask-frame-tag (update-list-head) m #f (metacont-depth t) hs)
               hs))))
    ;; Pops the top frame (a mask frame), restores its mask. Gives v.
    (define (pop-mask-frame! v)
      (let* ([t (current-thread)]
             [m (car (thread-handlers t))])
        (unless (mask-frame? m)
          (all-interrupts-on!)
          (error 'pop-mask-frame! "the top frame is not a mask frame"))
        (thread-handlers-set! t (handler-frame-outer m))
        (restore-mask! t (handler-frame-mask m))
        v))))

(define mask-frames-with-mask
  '(define (with-mask new io)
     (let ([t (current-thread)])
       (push-mask-frame! t (thread-mask t))
       (if (= new 0) (restore-mask! t 0) (thread-mask-set! t new))
       (pop-mask-frame! (apply1 (whnf io) 0)))))

(define mask-frames-patches
  `((redefine with-mask ,mask-frames-with-mask)
    (replace-in handle unmask
                (let ([v (apply2 h payload 0)])
                  (restore-mask! (current-thread) 0)
                  v)
                (begin
                  (push-mask-frame! (current-thread) 0)
                  (pop-mask-frame! (apply2 h payload 0))))
    (append ,@mask-frame-helpers)))

;;; stm: the pushes' depth and the landings

;; The frame an STM landing pops. A retry escapes past catchSTM#
;; frames without popping them (prim:retry^), so the landing skips
;; them.
(define stm-landing-frame
  '(define (stm-landing-frame t r)
     (if (eq? r retry-mark)
         (let loop ([fs (thread-handlers t)])
           (if (eq? (handler-frame-handler (car fs)) catch-stm-frame-tag)
               (loop (cdr fs))
               (car fs)))
         (landing-frame! t r))))

(define stm-patches
  `((replace-in prim:atomically^ push
                (make-handler-frame atomically-frame-tag head mask k 0 outer)
                (make-handler-frame atomically-frame-tag head mask k (metacont-depth t) outer))
    (replace-in prim:catchRetry^ push
                (make-handler-frame catch-retry-frame-tag head mask k 0 outer)
                (make-handler-frame catch-retry-frame-tag head mask k (metacont-depth t) outer))
    (replace-in prim:catchSTM^ push
                (make-handler-frame catch-stm-frame-tag (update-list-head)
                                    (thread-mask t) k 0 outer)
                (make-handler-frame catch-stm-frame-tag (update-list-head)
                                    (thread-mask t) k (metacont-depth t) outer))
    (replace-in atomically-landing landing
                (thread-handlers-set! t outer)
                (pop-to-frame! t (stm-landing-frame t r)))
    (replace-in prim:catchRetry^ landing
                (thread-handlers-set! t outer)
                (pop-to-frame! t (stm-landing-frame t r)))
    (replace-in prim:catchSTM^ landing
                (thread-handlers-set! t outer)
                (pop-to-frame! t (stm-landing-frame t r)))
    (append ,stm-landing-frame)))

;;; cont.ss: the mode

(define (cont-patches mode)
  `((replace mode (define cont-mode 'fixed) (define cont-mode ',mode))))

;; (file . patches) per library, in load order. A file is under the
;; repo root; cont.ss is under here.
(define (patch-set mode here)
  (list (cons "vhc/runtime/thread.sls" thread-patches)
        (cons "vhc/runtime/exception.sls" exception-patches)
        (cons "vhc/runtime/thunk.sls" (cons thunk-import-patch thunk-patches))
        (cons "vhc/runtime/sched.sls" sched-patches)
        (cons "vhc/runtime/control.sls" (control-patches mode))
        (cons "vhc/runtime/stm.sls" stm-patches)
        (cons (string-append here "/cont.ss") (cont-patches mode))))
