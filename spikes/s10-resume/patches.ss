;;; Spike S10: the patches, as data. (patch-set mode) gives, per
;;; library file, the edits load.ss applies before it evaluates the
;;; library. mode is fixed or one of the naive copies:
;;;   naive-norefreeze  a resumed update just hands v back (no re-freeze)
;;;   naive-running     forcing a frozen thunk ignores the running owner.
;;;                     It shows no replayed work: the second resume
;;;                     fails the walk's own check (B relinked the
;;;                     inner thunk), and B's update then finds C's
;;;                     blackhole. What it shows is C not waiting.
;;;   naive-segment     one record for the whole list, kf dropped
;;;   naive-landing     the landings keep the thread seen at entry
;;;   naive-mask        spec §8.2's mask rule (A's mask in the region)
;;;   naive-shape       HEAD's update: writes, then the state test
;;;   naive-order       deliver-pending! does not set the mask before
;;;                     the escape
;;;   naive-raise       raise# does not set the mask before the escape
;;;                     (HEAD's raise-haskell-exception)
;;;   naive-start       no safe point at a thread's start
;;;   naive-noarm       the timer's marked spot does not arm the timer
;;;   reread            the fixed set, force-thunk reads code again
;;;                     inside the calling arm (T01b's finding)
;;; For stress.ss (plus markers; see stress.ss):
;;;   stress            the fixed set with window-debug? on, the tier-2
;;;                     and gap markers, quick-switch-ticks 1
;;;   stress-reread     the same on reread
;;;   stress-claim      stress-reread plus a poll right after the claim
;;;   stress-write      stress-reread plus a poll in the write arm
;;;   stress-freeze     stress-reread plus an enable/poll/disable inside
;;;                     the freeze
;;;   stress-wakeafter  stress-reread with HEAD's order in update-slow:
;;;                     the waiters woken after the enable
;;; For bench.ss:
;;;   bench-kf1         the fixed set with kf taken by call/1cc
;;; The fixed patches are the draft of T02 (sched, mvar, control,
;;; thread, exception) and T04 (thunk). See the plan, Part A and §B3.

;; forms when mode is m, else none.
(define (only-in mode m forms) (if (eq? mode m) forms '()))

;; Is mode one of stress.ss's?
(define (stress? mode)
  (and (memq mode '(stress stress-reread stress-claim stress-write stress-freeze
                    stress-wakeafter))
       #t))

;; forms in stress.ss's modes, else none.
(define (when-stress mode forms) (if (stress? mode) forms '()))

;; Closes the tier-2 marker, in thunk's forms (stress only). Goes right
;; before the enable-interrupts that ends a tier-2 window.
(define (t2-off mode) (when-stress mode '((set! in-tier2? #f))))

;;; thread: the frame's outer list (note 5)

(define thread-patches
  `((replace handler-frame
             (define-record-type handler-frame
               (fields handler head mask escape depth)
               (nongenerative vhc:handler-frame-2)
               (sealed #t))
             ;; outer: the handler list under this frame. A landing
             ;; restores it. A splice (S05) rewrites it.
             (define-record-type handler-frame
               (fields handler head mask escape depth (mutable outer))
               (nongenerative vhc:handler-frame-3)
               (sealed #t)))
    (exports handler-frame-outer handler-frame-outer-set!)))

;;; thunk: the frozen and resumed states

;; HEAD's force-thunk, for naive-shape: writes first, then the test.
(define head-force-thunk
  '(define (force-thunk t)
     (let ([code (thunk-code t)])
       (cond
         [(procedure? code)
          (when window-debug? (set! in-window? #t))
          (thunk-code-set! t the-blackhole)
          (let ([fv1 (thunk-s1 t)])
            (thunk-s1-set! t head)
            (set! head t)
            (when window-debug? (set! in-window? #f))
            (let ([v (code t fv1)])
              (when window-debug? (set! in-window? #t))
              (let ([state (thunk-code t)])
                (set! head (thunk-s1 t))
                (thunk-s1-set! t v)
                (thunk-code-set! t #f)
                (when window-debug? (set! in-window? #f))
                (if (eq? state the-blackhole) v (update-slow t state v)))))]
         [(not code) (thunk-s1 t)]
         [else (force-slow t)]))))

;; Does mode use the re-read entry (see reread-force-thunk-form)?
(define (reread? mode)
  (and (memq mode '(reread stress-reread stress-claim stress-write stress-freeze
                    stress-wakeafter))
       #t))

;; The claim, the call and the update of force-thunk, once code (a
;; procedure) was read. The plan's A3: test the state first. The write
;; arm makes no call, so a thunk stays on the list until update-slow is
;; done with it. Stress: in-us-entry? is set from the body's return to
;; update-slow's window (the gap of A3); the broken copies add a poll.
(define (claim-and-update mode)
  `((thunk-code-set! t the-blackhole)
    ,@(only-in mode 'stress-claim '((s10-poll!)))
    (let ([fv1 (thunk-s1 t)])
      (thunk-s1-set! t head)
      (set! head t)
      (when window-debug? (set! in-window? #f))
      (let ([v (code t fv1)])
        ,@(when-stress mode '((when window-debug? (set! in-us-entry? #t))))
        (if (eq? (thunk-code t) the-blackhole)
            (begin
              ,@(when-stress mode '((when window-debug? (set! in-us-entry? #f))))
              (when window-debug? (set! in-window? #t))
              (set! head (thunk-s1 t))
              ,@(only-in mode 'stress-write '((s10-poll!)))
              (thunk-s1-set! t v)
              (thunk-code-set! t #f)
              (when window-debug? (set! in-window? #f))
              v)
            (update-slow t v))))))

;; The plan's force-thunk (HEAD's entry, A3's update). In stress modes
;; the hot-window marker starts right after the read of code, not at
;; the claim: Chez puts an interrupt check at the start of the arm that
;; calls (code t fv1), so after the read. A switch there and the claim
;; acts on a stale read: two threads claim and run the same thunk.
(define (fixed-force-thunk-form mode)
  `(define (force-thunk t)
     (let ([code (thunk-code t)])
       ,@(when-stress mode '((when window-debug? (set! in-window? #t))))
       (cond
         [(procedure? code)
          (when window-debug? (set! in-window? #t))
          ,@(claim-and-update mode)]
         [(not code) ,@(when-stress mode '((when window-debug? (set! in-window? #f))))
                     (thunk-s1 t)]
         [else ,@(when-stress mode '((when window-debug? (set! in-window? #f))))
               (force-slow t)]))))

;; The same with the read done again inside the calling arm, after its
;; check: no check between that read and the claim (probe: the timer at
;; every check never fires there; same fire count, so no new check).
(define (reread-force-thunk-form mode)
  `(define (force-thunk t)
     (let ([code (thunk-code t)])
       (cond
         [(procedure? code)
          (let ([code (thunk-code t)])
            (when window-debug? (set! in-window? #t))
            (if (procedure? code)
                (begin ,@(claim-and-update mode))
                (begin
                  (when window-debug? (set! in-window? #f))
                  (force-thunk t))))]
         [(not code) (thunk-s1 t)]
         [else (force-slow t)]))))

;; The fallback (plan §B7, for the bench only): a disable/enable pair
;; around both hot windows. The read is done again inside the first
;; one (the check at the arm's start comes before it).
(define fallback-force-thunk
  '(define (force-thunk t)
     (let ([code (thunk-code t)])
       (cond
         [(procedure? code)
          (disable-interrupts)
          (let ([code (thunk-code t)])
            (if (procedure? code)
                (begin
                  (thunk-code-set! t the-blackhole)
                  (let ([fv1 (thunk-s1 t)])
                    (thunk-s1-set! t head)
                    (set! head t)
                    (enable-interrupts)
                    (let ([v (code t fv1)])
                      (disable-interrupts)
                      (if (eq? (thunk-code t) the-blackhole)
                          (begin
                            (set! head (thunk-s1 t))
                            (thunk-s1-set! t v)
                            (thunk-code-set! t #f)
                            (enable-interrupts)
                            v)
                          (begin
                            (enable-interrupts)
                            (update-slow t v))))))
                (begin
                  (enable-interrupts)
                  (force-thunk t))))]
         [(not code) (thunk-s1 t)]
         [else (force-slow t)]))))

;; Reads code again in its own window and does the writes there.
(define (fixed-update-slow-form mode)
  `(define (update-slow t v)
     (update-slow-hook)
     (disable-interrupts)
     ,@(when-stress mode '((set! in-us-entry? #f)
                           (when (eq? gap-thread (current-thread)) (set! gap-thread #f))
                           (set! in-tier2? #t)))
     (let ([code (thunk-code t)])
       (cond
         [(eq? code the-blackhole)
          (write-update! t v)
          ,@(t2-off mode)
          (enable-interrupts)
          v]
         ;; The wake is in the window (T01b): after the enable, a
         ;; delivery at the call's check would drop it, and the waiters
         ;; would wait for ever.
         [(and (blackhole-waiters? code)
               (eq? (blackhole-waiters-blackhole code) the-blackhole))
          (write-update! t v)
          ,@(when-stress mode
              '((set! updates-with-waiters (+ updates-with-waiters 1))
                (set! waiters-woken (+ waiters-woken (blackhole-waiters-length code)))))
          ,@(if (eq? mode 'stress-wakeafter)
                ;; HEAD's order: the wake after the enable.
                `(,@(t2-off mode) (enable-interrupts) (wake-thunk-waiters! code))
                `((wake-thunk-waiters! code) ,@(t2-off mode) (enable-interrupts)))
          v]
         [(and (resumed? code) (eq? (resumed-owner code) (current-thread)))
          (write-update! t v)
          (update-resumed! code v)]
         [else
          (all-interrupts-on!)
          (error 'force-thunk "unsupported thunk state at update" code)]))))

;; naive-shape: the writes are done, state is the code before them.
(define head-update-slow
  '(define (update-slow t state v)
     (update-slow-hook)
     (disable-interrupts)
     (cond
       [(blackhole-waiters? state)
        (enable-interrupts)
        (wake-thunk-waiters! state)
        v]
       [(resumed? state) (update-resumed! state v)]
       [else
        (all-interrupts-on!)
        (error 'force-thunk "unsupported thunk state at update" state)])))

(define fixed-force-slow
  '(define (force-slow t)
     (let ([n (disable-interrupts)])
       (let ([code (thunk-code t)])
         (cond
           [(procedure? code) (enable-interrupts) (force-thunk t)]
           [(not code) (enable-interrupts) (thunk-s1 t)]
           [(and (blackhole? code) (or (eq? code the-blackhole) (orphan? code)))
            (enable-interrupts)
            (raise-non-termination)]
           [(blackhole? code)
            (let ([q (make-blackhole-waiters code #f)])
              (thunk-code-set! t q)
              (wait! t q n))]
           [(and (blackhole-waiters? code)
                 (let ([bh (blackhole-waiters-blackhole code)])
                   (or (eq? bh the-blackhole) (orphan? bh))))
            (enable-interrupts)
            (raise-non-termination)]
           [(blackhole-waiters? code) (wait! t code n)]
           [(frozen? code) (force-frozen t code n)]
           [(resumed? code)
            (let ([o (resumed-owner code)])
              (if (or (eq? o (current-thread)) (dead-thread? o))
                  (begin (enable-interrupts) (raise-non-termination))
                  (wait! t (resumed-q code) n)))]
           [else
            (enable-interrupts)
            (error 'force-thunk "unsupported thunk state" code)])))))

(define fixed-thunk-state
  '(define (thunk-state t)
     (let ([code (thunk-code t)])
       (cond
         [(procedure? code) 'unevaluated]
         [(or (blackhole? code) (blackhole-waiters? code)) 'evaluating]
         [(not code) 'evaluated]
         [(frozen? code) 'frozen]
         [(resumed? code) 'resumed]
         [else (error 'thunk-state "unsupported thunk state" code)]))))

;; Forcing a frozen thunk: resume it, or wait while another thread
;; runs its record (note 6).
(define (force-frozen-form mode)
  (if (eq? mode 'naive-running)
      '(define (force-frozen t rec n) (resume! t rec n))
      '(define (force-frozen t rec n)
         (let ([r (frozen-running rec)])
           (cond
             [(not r) (resume! t rec n)]
             [(eq? r 'retired)
              (all-interrupts-on!)
              (error 'force-thunk "frozen with a retired record" t)]
             [(or (eq? r (current-thread)) (dead-thread? r))
              (enable-interrupts)
              (raise-non-termination)]
             [else (wait! t (frozen-q rec) n)])))))

;; The update of a resumed thunk, count 1, writes done: re-freeze the
;; outer thunks of its run with "go on here", then go back to the
;; forcer.
(define (update-resumed-form mode)
  (if (eq? mode 'naive-norefreeze)
      '(define (update-resumed! rr v)
         (let ([rec (resumed-rec rr)])
           (frozen-running-set! rec #f)
           (let ([q (frozen-q rec)]) (when q (wake-thunk-waiters! q)))
           (wake-thunk-waiters! (resumed-q rr))
           ((resumed-kf rr) v)))
      `(define (update-resumed! rr v)
         ,@(only-in mode 'naive-mask
             '((thread-mask-set! (current-thread) (hashtable-ref naive-masks rr 0))))
         (let ([rec (resumed-rec rr)] [outer (resumed-outer rr)])
           (if (eq? outer (frozen-stop rec))
               (begin
                 (s10-retire! rec rr)
                 ((resumed-kf rr) v))
               (let ([r (call/cc
                         (lambda (k2)
                           (refreeze! outer rec (lambda () (k2 'resume)))
                           'first))])
                 (if (eq? r 'first)
                     (begin
                       (s10-retire! rec rr)
                       ((resumed-kf rr) v))
                     (begin
                       ,@(t2-off mode)
                       (enable-interrupts)
                       v))))))))

;; The freeze at a delivery (A1's run rule). Count 1. Gives the
;; records made, top run first.
(define (freeze-form mode)
  (if (eq? mode 'naive-segment)
      '(define (freeze-update-list! x stop resume kind)
         (if (eq? x stop)
             '()
             (let ([rec (new-frozen resume x stop kind)])
               (let walk ([y x])
                 (if (eq? y stop)
                     (list rec)
                     (let ([code (thunk-code y)] [next (thunk-s1 y)])
                       (cond
                         [(eq? code the-blackhole) (thunk-code-set! y rec) (walk next)]
                         [(blackhole-waiters? code)
                          (thunk-code-set! y rec)
                          (wake-thunk-waiters! code)
                          (walk next)]
                         [(resumed? code) (thunk-code-set! y rec) (walk next)]
                         [else
                          (all-interrupts-on!)
                          (error 'freeze-update-list! "unsupported thunk state" code)])))))))
      `(define (freeze-update-list! x stop resume kind)
         (let run ([x x] [resume resume] [recs '()])
           (if (eq? x stop)
               (reverse recs)
               (let ([rec (new-frozen resume x stop kind)])
                 ,@(only-in mode 'naive-mask
                     '((hashtable-set! naive-masks rec (thread-mask (current-thread)))))
                 (let walk ([y x])
                   (if (eq? y stop)
                       (reverse (cons rec recs))
                       (let ([code (thunk-code y)] [next (thunk-s1 y)])
                         (cond
                           [(eq? code the-blackhole)
                            (thunk-code-set! y rec)
                            ,@(only-in mode 'stress-freeze
                                '((enable-interrupts) (s10-poll!) (disable-interrupts)))
                            (walk next)]
                           [(and (blackhole-waiters? code)
                                 (eq? (blackhole-waiters-blackhole code) the-blackhole))
                            (thunk-code-set! y rec)
                            (wake-thunk-waiters! code)
                            (walk next)]
                           [(and (resumed? code) (eq? (resumed-owner code) (current-thread)))
                            ;; A run ends at a resumed thunk: it and its
                            ;; old outer thunks go on in this K. The
                            ;; thunks below it go on in its forcer's kf.
                            (let ([old (resumed-rec code)] [kf (resumed-kf code)])
                              (thunk-code-set! y rec)
                              (let tag ([z (resumed-outer code)])
                                (unless (eq? z (frozen-stop old))
                                  (thunk-code-set! z rec)
                                  (tag (thunk-s1 z))))
                              (thunk-s1-set! y (resumed-outer code))
                              (frozen-stop-set! rec (frozen-stop old))
                              (s10-retire! old code)
                              (run next
                                   (lambda ()
                                     ,@(t2-off mode)
                                     (enable-interrupts)
                                     (let ([v (force-thunk y)])
                                       (disable-interrupts)
                                       (kf v)))
                                   (cons rec recs)))]
                           [else
                            (all-interrupts-on!)
                            (error 'freeze-update-list! "unsupported thunk state"
                                   code)]))))))))))

(define (thunk-extra mode)
  `(;; A frozen run of an update list. resume goes on in the run's
    ;; continuation, count 1. dhead is the run's top thunk, stop the
    ;; link under its last one. running is #f, the thread that
    ;; resumed it, or retired. q holds the threads that wait while it
    ;; runs. kind says where the delivery came from.
    (define-record-type frozen
      (fields resume dhead (mutable stop) (mutable running) (mutable q) kind id)
      (nongenerative vhc:s10-frozen)
      (sealed #t))

    ;; A thunk a thread resumed: kf is the forcer's continuation (it
    ;; takes the value), outer the thunk's old link, q its waiters.
    (define-record-type resumed
      (fields kf owner rec outer q)
      (nongenerative vhc:s10-resumed)
      (sealed #t))

    (define frozen-count 0)
    (define resume-count 0)

    ;; How many records were resumed so far. For the cases.
    (define (s10-resume-count) resume-count)

    (define (new-frozen resume dhead stop kind)
      (set! frozen-count (+ frozen-count 1))
      ,(if (stress? mode)
           '(let ([r (make-frozen resume dhead stop #f #f kind frozen-count)])
              (record-hook r)
              r)
           '(make-frozen resume dhead stop #f #f kind frozen-count)))

    ,@(when-stress mode (stress-thunk-extra))

    ;; Is the thread o done?
    (define (dead-thread? o)
      (let ([s (thread-status o)])
        (or (= s status-finished) (= s status-died))))

    ;; The spike's hook at update-slow's entry (case 12).
    (define update-slow-hook (lambda () (void)))

    (define (set-update-slow-hook! p) (set! update-slow-hook p))

    ,@(only-in mode 'naive-mask '((define naive-masks (make-weak-eq-hashtable))))

    ;; t's update writes: pop, store, clear code.
    (define (write-update! t v)
      (set! head (thunk-s1 t))
      (thunk-s1-set! t v)
      (thunk-code-set! t #f))

    ;; Resumes frozen t of record rec (not running), in force-slow's
    ;; window (n must be 1). Returns t's value, interrupts on.
    (define (resume! t rec n)
      (let ([me (current-thread)])
        (unless (and me (= n 1))
          (all-interrupts-on!)
          (error 'force-thunk "can't resume a frozen thunk here"))
        (set! resume-count (+ resume-count 1))
        (let ([v (,(if (eq? mode 'bench-kf1) 'call/1cc 'call/cc)
                  (lambda (kf)
                    ,@(when-stress mode '((set! in-tier2? #t)))
                    (frozen-running-set! rec me)
                    (frozen-q-set! rec (make-blackhole-waiters the-blackhole #f))
                    ;; The thunks above t are mine now (D122).
                    (let loop ([x (frozen-dhead rec)])
                      (unless (eq? x t)
                        ,(if (eq? mode 'naive-norefreeze)
                             ;; An inner thunk updated already has its
                             ;; value in s1: stop there, and let K run
                             ;; again (the replay this copy shows).
                             '(when (thunk? x)
                                (let ([next (thunk-s1 x)])
                                  (thunk-code-set! x the-blackhole)
                                  (loop next)))
                             '(begin
                                (unless (thunk? x)
                                  (all-interrupts-on!)
                                  (error 'force-thunk "the frozen run does not reach the thunk"
                                         t))
                                (let ([next (thunk-s1 x)])
                                  (thunk-code-set! x the-blackhole)
                                  (loop next))))))
                    (let ([rr (make-resumed kf me rec (thunk-s1 t)
                                            (make-blackhole-waiters the-blackhole #f))])
                      ,@(only-in mode 'naive-mask
                          '((hashtable-set! naive-masks rr (thread-mask me))
                            (thread-mask-set! me (hashtable-ref naive-masks rec 0))))
                      (thunk-code-set! t rr))
                    (thunk-s1-set! t head)
                    (set! head (frozen-dhead rec))
                    ((frozen-resume rec))))])
          ,@(t2-off mode)
          (enable-interrupts)
          v)))

    ;; rec is done with: its waiters and rr's wake and force again.
    (define (s10-retire! rec rr)
      (frozen-running-set! rec 'retired)
      (let ([q (frozen-q rec)]) (when q (wake-thunk-waiters! q)))
      (wake-thunk-waiters! (resumed-q rr)))

    ;; The thunks from outer to rec's stop get a new record that goes
    ;; on with resume.
    (define (refreeze! outer rec resume)
      (let ([rec2 (new-frozen resume outer (frozen-stop rec) 'refreeze)])
        ,@(only-in mode 'naive-mask
            '((hashtable-set! naive-masks rec2 (hashtable-ref naive-masks rec 0))))
        (let loop ([y outer])
          (unless (eq? y (frozen-stop rec))
            (thunk-code-set! y rec2)
            (loop (thunk-s1 y))))))

    ,(force-frozen-form mode)
    ,(update-resumed-form mode)
    ,(freeze-form mode)))

;; stress.ss's markers and hooks, in thunk. All plain set!s where they
;; are read by the handler: a call would add a check.
(define (stress-thunk-extra)
  '(;; #t inside a tier-2 window: the freeze (deliver-pending!), a
    ;; resume, update-slow's window and the re-freeze.
    (define in-tier2? #f)
    (define (tier2-open?) in-tier2?)
    (define (s10-tier2! x) (set! in-tier2? x))
    ;; #t from a body's return to update-slow's window, when the update
    ;; is not the plain one (A3's gap).
    (define in-us-entry? #f)
    (define (us-entry?) in-us-entry?)
    ;; The thread the handler found in that gap, until its update-slow
    ;; window.
    (define gap-thread #f)
    (define (s10-gap-thread) gap-thread)
    (define (s10-gap! t) (set! in-us-entry? #f) (set! gap-thread t))
    ;; The broken copies' poll: a call through a variable that is set!,
    ;; so it has its own check.
    (define poll-target (lambda () 0))
    (define (set-poll-target! p) (set! poll-target p))
    (define (s10-poll!) (poll-target) (void))
    ;; Updates that found waiters, and the waiters they woke (stale
    ;; ones too): the wake path of update-slow is taken.
    (define updates-with-waiters 0)
    (define waiters-woken 0)
    (define (s10-wake-counts) (list updates-with-waiters waiters-woken))
    ;; Called with each new frozen record.
    (define record-hook (lambda (r) (void)))
    (define (set-record-hook! p) (set! record-hook p))))

(define (thunk-patches mode)
  `((exports frozen? frozen-resume frozen-dhead frozen-stop frozen-running frozen-kind
             frozen-id resumed? resumed-owner resumed-rec resumed-outer
             freeze-update-list! s10-retire! set-update-slow-hook! s10-resume-count)
    ,@(only-in mode 'naive-mask
        '((replace thread-import
                   (only (vhc runtime thread)
                         make-blackhole blackhole? blackhole-owner thread-blackhole
                         current-thread thread-status thread-blocked-on
                         status-finished status-died all-interrupts-on!)
                   (only (vhc runtime thread)
                         make-blackhole blackhole? blackhole-owner thread-blackhole
                         current-thread thread-status thread-blocked-on
                         status-finished status-died all-interrupts-on!
                         thread-mask thread-mask-set!))))
    ,@(when-stress mode
        `((exports tier2-open? s10-tier2! us-entry? s10-gap-thread s10-gap!
                   set-poll-target! s10-poll! set-record-hook! s10-wake-counts)
          (replace window-debug (define window-debug? #f) (define window-debug? #t))))
    (redefine force-thunk ,(cond
                             [(eq? mode 'naive-shape) head-force-thunk]
                             [(reread? mode) (reread-force-thunk-form mode)]
                             [else (fixed-force-thunk-form mode)]))
    (redefine force-slow ,fixed-force-slow)
    (redefine update-slow ,(if (eq? mode 'naive-shape)
                               head-update-slow
                               (fixed-update-slow-form mode)))
    (redefine thunk-state ,fixed-thunk-state)
    (append ,@(thunk-extra mode))))

;;; sched: resume procedures, the safe points, deliver-pending!

(define (sched-redefs mode)
  `((define (suspend! resume)
      (let* ([t (current-thread)]
             [v (call/1cc
                 (lambda (k)
                   (thread-cont-set! t k)
                   (switch-out! t)
                   (run-next!)))])
        ;; Safe point (i). 'async: the op was taken off its queue, so
        ;; it runs again (resume). Count 1 here.
        (let ([me (current-thread)])
          (cond
            [(eq? v 'async)
             (when (pair? (thread-pending me)) (deliver-pending! 'suspend))
             (enable-interrupts)
             (resume)]
            [(and (pair? (thread-pending me)) (= (thread-mask me) 0))
             (deliver-pending! 'suspend)
             (enable-interrupts)
             v]
            [else (enable-interrupts) v]))))

    (define (block! reason status resume)
      (let ([t (current-thread)])
        (thread-blocked-on-set! t reason)
        (thread-status-set! t status)
        ;; Safe point (ii): deliver instead of blocking.
        (if (and (pair? (thread-pending t)) (interruptible-now? t status))
            (begin
              (remove-blocked! t)
              (thread-blocked-on-set! t #f)
              (thread-status-set! t status-running)
              (deliver-pending! 'block)
              (enable-interrupts)
              (resume))
            (suspend! resume))))

    (define (block-on-blackhole! w owner)
      (promote! owner)
      (block! w status-blocked-on-black-hole (lambda () 0)))

    (define (timer-expired!)
      (disable-interrupts)
      (let ([t (current-thread)])
        (when t
          (let ([now (monotonic-ns)]
                [gc (collector-ns)])
            (set! expiries (+ expiries 1))
            (unless context-switch?
              (set! tick-rate
                    (next-tick-rate tick-rate slice-ticks
                                    (- (- now slice-start-ns) (- gc slice-gc-ns)))))))
        (cond
          ;; The marked spot (v). Arm first: the delivery escapes, and
          ;; the timer is off in the handler. After a resume: only
          ;; enable and return (note 9).
          [(and t (pair? (thread-pending t)) (= (thread-mask t) 0) (not (thread-trec t)))
           ,@(if (eq? mode 'naive-noarm) '() '((arm-timer!)))
           (deliver-pending! 'timer)
           (enable-interrupts)]
          [(not t) (enable-interrupts)]
          [(or (thread-trec t) (and (null? run-head) (not (waiters?))))
           (arm-timer!)
           (enable-interrupts)]
          [else
           (set! timer-switches (+ timer-switches 1))
           (enqueue! t)
           (suspend! (lambda () 0))])))

    (define (prim:yield^)
      (disable-interrupts)
      (enqueue! (current-thread))
      (suspend! (lambda () 0)))

    (define (prim:delay^ us)
      (ensure-poll!)
      (let ([at (+ (monotonic-ns) (* us 1000))])
        (disable-interrupts)
        (let ([t (current-thread)])
          (thread-wake-at-set! t at)
          (insert-sleeper! t at))
        (block! 'delay status-blocked-on-delay (lambda () 0))))

    (define (wait-fd! who fd reason status)
      (unless (<= 0 fd max-fd)
        (assertion-violation who "file descriptor out of range" fd))
      (ensure-poll!)
      (disable-interrupts)
      (let ([t (current-thread)])
        (thread-fd-set! t fd)
        (append-io-waiter! t))
      (block! reason status (lambda () 0)))

    (define (start-thread! action)
      ;; Safe point (iv): killed before it ran.
      (let ([t (current-thread)])
        (when (and (pair? (thread-pending t)) (= (thread-mask t) 0))
          (deliver-pending! 'start)))
      (enable-interrupts)
      (apply1 (whnf action) 0)
      (thread-exit! status-finished))))

(define (sched-extra mode)
  `(;; One async exception for a thread (GHC's MessageThrowTo). source
    ;; is the thrower or #f.
    (define-record-type s10-entry
      (fields source payload message)
      (nongenerative vhc:s10-entry)
      (sealed #t))

    ;; mvar's remove-from-mvar-queue!, set by mvar at load (mvar
    ;; imports sched).
    (define mvar-remove-hook (lambda (t) #f))

    (define (set-mvar-remove-hook! p) (set! mvar-remove-hook p))

    ;; The last delivery: (thread kind records payload). For the cases.
    (define last-delivery #f)

    (define (s10-last-delivery) last-delivery)

    ;; Can a thread at t's mask be interrupted while it blocks with
    ;; status? GHC's interruptible().
    (define (interruptible-now? t status)
      (let ([m (thread-mask t)])
        (or (= m 0)
            (and (= m 2)
                 (and (memv status (list status-blocked-on-mvar status-blocked-on-mvar-read
                                         status-blocked-on-read status-blocked-on-write
                                         status-blocked-on-delay))
                      #t)))))

    ;; Takes blocked t off what it waits on (Note [Removing a blocked
    ;; thread]). Interrupts off.
    (define (remove-blocked! t)
      (or (remove-from-blackhole-queue! t)
          (remove-from-waiters! t)
          (mvar-remove-hook t)))

    ;; The delivery kernel. Count exactly 1. Pops the first entry,
    ;; freezes the update list down to the innermost frame's head with
    ;; one K, sets the mask and escapes to the frame (no frame: the
    ;; thread dies). Returns only in a resumer, count 1.
    (define (deliver-pending! kind)
      (let ([n (disable-interrupts)])
        (enable-interrupts)
        (unless (= n 2)
          (all-interrupts-on!)
          (error 'deliver-pending! "count not 1" (- n 1))))
      (let* ([t (current-thread)]
             [entry (car (thread-pending t))]
             [frames (thread-handlers t)]
             [f (and (pair? frames) (car frames))]
             [stop (and f (handler-frame-head f))])
        ,@(when-stress mode '((s10-tier2! #t) (note-delivery! t stop kind)))
        (thread-pending-set! t (cdr (thread-pending t)))
        ,(let ([capture
                `(call/cc
                  (lambda (k)
                    (let ([recs (freeze-update-list! (update-list-head) stop
                                                     (lambda () (k 'resume)) kind)])
                      (set! last-delivery (list t kind recs (s10-entry-payload entry)))
                      (set-update-list-head! stop)
                      (cond
                        [f
                         ,@(if (eq? mode 'naive-order)
                               '()
                               '((thread-mask-set! t (if (= (handler-frame-mask f) 1) 1 2))))
                         ,@(when-stress mode '((s10-tier2! #f)))
                         (enable-interrupts)
                         ((handler-frame-escape f)
                          (make-thrown f (s10-entry-payload entry) (s10-entry-message entry)))]
                        [else
                         ,@(when-stress mode '((s10-tier2! #f)))
                         (enable-interrupts)
                         (thread-exit! status-died)]))))])
           ;; Stress: the call/cc returns in a resumer, inside its
           ;; tier-2 window; the caller enables.
           (if (stress? mode)
               `(let ([r ,capture]) (s10-tier2! #f) r)
               capture))))

    ;; Pushes an entry with no source on t's pending, at the back.
    (define (s10-push-entry! t payload)
      (disable-interrupts)
      (thread-pending-set! t (append (thread-pending t)
                                     (list (make-s10-entry #f payload "s10"))))
      (enable-interrupts))

    ;; throwTo self: delivered now, mask or not (note 4). 0 when
    ;; resumed.
    (define (s10-self-throw! payload)
      (let ([t (current-thread)])
        (disable-interrupts)
        (thread-pending-set! t (cons (make-s10-entry t payload "s10")
                                     (thread-pending t)))
        (deliver-pending! 'self)
        (enable-interrupts)
        0))

    ;; A small throwTo (not T03's: the thrower never blocks). Blocked
    ;; and interruptible: off the queue, woken with 'async. Else the
    ;; entry waits for a safe point.
    (define (s10-throw! target payload)
      (if (eq? target (current-thread))
          (s10-self-throw! payload)
          (begin
            (disable-interrupts)
            (let ([s (thread-status target)])
              (unless (or (= s status-finished) (= s status-died))
                (thread-pending-set! target
                                     (append (thread-pending target)
                                             (list (make-s10-entry (current-thread)
                                                                   payload "s10"))))
                (when (and (not (= s status-running))
                           (interruptible-now? target s)
                           (remove-blocked! target))
                  (wake! target 'async))))
            (enable-interrupts)
            0)))

    ;; Forgets the last delivery (it holds the records). For bench.ss.
    (define (s10-clear-last-delivery!) (set! last-delivery #f))

    ,@(when-stress mode
        '(;; stress.ss's counts: deliveries; those whose list down to
          ;; stop crosses a resumed thunk (A1's run rule); those that
          ;; found the thread in A3's gap (the handler saw it there),
          ;; and of these the ones with the head resumed.
          (define deliveries 0)
          (define run-rule 0)
          (define gap-deliveries 0)
          (define gap-resumed 0)
          (define by-kind (make-eq-hashtable))
          (define (note-delivery! t stop kind)
            (hashtable-update! by-kind kind (lambda (n) (+ n 1)) 0)
            (set! deliveries (+ deliveries 1))
            (let loop ([x (update-list-head)])
              (unless (or (eq? x stop) (not (thunk? x)))
                (if (resumed? (thunk-code x))
                    (set! run-rule (+ run-rule 1))
                    (loop (thunk-s1 x)))))
            (when (eq? (s10-gap-thread) t)
              (set! gap-deliveries (+ gap-deliveries 1))
              (let ([h (update-list-head)])
                (when (and h (resumed? (thunk-code h)))
                  (set! gap-resumed (+ gap-resumed 1))))))
          (define (s10-delivery-counts) (list deliveries gap-deliveries gap-resumed run-rule by-kind))))

    ;; What the timer's marked spot does, without a switch. For case 13.
    (define (timer-spot!)
      (disable-interrupts)
      (let ([t (current-thread)])
        (when (and t (pair? (thread-pending t)) (= (thread-mask t) 0))
          (deliver-pending! 'timer)))
      (enable-interrupts))))

(define (sched-patches mode)
  `((exports deliver-pending! s10-throw! s10-push-entry! s10-self-throw! timer-spot!
             set-mvar-remove-hook! s10-last-delivery s10-clear-last-delivery!)
    ,@(when-stress mode
        '((exports s10-delivery-counts)
          (replace quick-switch-ticks
                   (define quick-switch-ticks 1000)
                   (define quick-switch-ticks 1))))
    ,@(map (lambda (d) `(redefine ,(caadr d) ,d))
           (filter (lambda (d)
                     (not (and (eq? mode 'naive-start) (eq? (caadr d) 'start-thread!))))
                   (sched-redefs mode)))
    (append ,@(sched-extra mode))))

;;; exception: the raise funnel sets the handler's mask before the
;;; escape (A6), so no delivery fits between the pop and handle's
;;; own write

(define (exception-patches mode)
  (if (eq? mode 'naive-raise)
      '()
      '((redefine raise-haskell-exception
                  (define (raise-haskell-exception payload message)
                    (let ([t (current-thread)])
                      (disable-interrupts)
                      (let ([frames (thread-handlers t)])
                        (if (null? frames)
                            (begin
                              (enable-interrupts)
                              (raise (condition (make-haskell-exception payload)
                                                (make-message-condition message))))
                            (let ([frame (car frames)])
                              (thread-mask-set! t (if (= (handler-frame-mask frame) 1) 1 2))
                              (enable-interrupts)
                              ((handler-frame-escape frame)
                               (make-thrown frame payload message)))))))))))

;;; mvar: each blocking op passes its retry (note 3)

(define mvar-patches
  '((replace sched-import
             (only (vhc runtime sched) block! wake!)
             (only (vhc runtime sched) block! wake! set-mvar-remove-hook!))
    (exports mvar-op-count)
    (redefine block-on!
              (define (block-on! m kind v status push! resume)
                (let ([w (make-waiter (current-thread) m kind v #f)])
                  (push! m w)
                  (block! w status resume))))
    (redefine prim:takeMVar^
              (define (prim:takeMVar^ m)
                (set! take-count (+ take-count 1))
                (disable-interrupts)
                (let ([v (mvar-value m)])
                  (if (eq? v empty)
                      (block-on! m 'take #f status-blocked-on-mvar push-back!
                                 (lambda () (prim:takeMVar^ m)))
                      (begin
                        (refill! m)
                        (enable-interrupts)
                        v)))))
    (redefine prim:readMVar^
              (define (prim:readMVar^ m)
                (set! read-count (+ read-count 1))
                (disable-interrupts)
                (let ([v (mvar-value m)])
                  (if (eq? v empty)
                      (block-on! m 'read #f status-blocked-on-mvar-read push-front!
                                 (lambda () (prim:readMVar^ m)))
                      (begin
                        (enable-interrupts)
                        v)))))
    (redefine prim:putMVar^
              (define (prim:putMVar^ m v)
                (set! put-count (+ put-count 1))
                (disable-interrupts)
                (if (eq? (mvar-value m) empty)
                    (begin
                      (deliver! m v)
                      (enable-interrupts)
                      0)
                    (block-on! m 'put v status-blocked-on-mvar push-back!
                               (lambda () (prim:putMVar^ m v))))))
    (append
     (define take-count 0)
     (define read-count 0)
     (define put-count 0)
     ;; The calls of takeMVar#, readMVar# or putMVar# so far.
     (define (mvar-op-count kind)
       (case kind
         [(take) take-count]
         [(read) read-count]
         [else put-count]))
     (set-mvar-remove-hook! remove-from-mvar-queue!))))

;;; control: the landings re-read the thread (note 5), the safe
;;; point (iii), re-raise over a resumed thunk

;; The landings and mask writes that differ in naive-landing: there
;; they keep the thread seen at entry, as HEAD.
(define (control-redefs mode)
  (let ([naive? (eq? mode 'naive-landing)])
    (list
     (if naive?
         '(define (prim:catch^ io handler)
            (let* ([t (current-thread)]
                   [outer (thread-handlers t)]
                   [r (call/1cc
                       (lambda (k)
                         (thread-handlers-set!
                          t
                          (cons (make-handler-frame handler (update-list-head) (thread-mask t)
                                                    k 0 outer)
                                outer))
                         (apply1 (whnf io) 0)))])
              (thread-handlers-set! t outer)
              (if (thrown? r) (handle t r) r)))
         '(define (prim:catch^ io handler)
            (let* ([frame #f]
                   [r (call/1cc
                       (lambda (k)
                         (let ([t (current-thread)])
                           (set! frame (make-handler-frame handler (update-list-head)
                                                           (thread-mask t) k 0
                                                           (thread-handlers t)))
                           (thread-handlers-set! t (cons frame (thread-handlers t)))
                           (apply1 (whnf io) 0))))])
              ;; The landing: the thread now, and the frame's outer.
              (let ([t (current-thread)])
                (thread-handlers-set! t (handler-frame-outer frame))
                (if (thrown? r) (handle t r) r)))))
     `(define (handle t th)
        (let* ([frame (thrown-frame th)]
               [payload (thrown-payload th)]
               [stop (handler-frame-head frame)])
          (landing-hook)
          (re-raise-update! stop payload (thrown-message th))
          (set-update-list-head! stop)
          (let ([saved (handler-frame-mask frame)])
            (thread-mask-set! ,(if naive? 't '(current-thread)) (if (= saved 1) 1 2))
            (let ([h (whnf (handler-frame-handler frame))])
              (if (= saved 0)
                  (let ([v (apply2 h payload 0)])
                    (restore-mask! ,(if naive? 't '(current-thread)) 0)
                    v)
                  (apply2 h payload 0))))))
     `(define (restore-mask! t m)
        ;; Safe point (iii): write, then look, in one window.
        (let ([me ,(if naive? 't '(current-thread))])
          (disable-interrupts)
          (thread-mask-set! me m)
          (when (and (= m 0) (pair? (thread-pending me)))
            (deliver-pending! 'unmask))
          (enable-interrupts)))
     `(define (with-mask new io)
        (let* ([t (current-thread)]
               [old (thread-mask t)])
          (if (= new 0)
              (restore-mask! t 0)
              (thread-mask-set! t new))
          (let ([f (whnf io)])
            (if (= old new)
                (apply1 f 0)
                (let ([v (apply1 f 0)])
                  (restore-mask! ,(if naive? 't '(current-thread)) old)
                  v)))))
     '(define (re-raise-update! stop payload message)
        (let ([head (update-list-head)])
          (unless (eq? head stop)
            (let ([code (lambda (t fv1) (raise-haskell-exception payload message))])
              (let loop ([x head])
                (unless (eq? x stop)
                  (unless x
                    (error 'prim:catch^ "update list does not reach the frame's head" stop))
                  (disable-interrupts)
                  (let ([state (thunk-code x)]
                        [link (thunk-s1 x)])
                    (cond
                      [(or (eq? state (current-blackhole)) (blackhole-waiters? state))
                       (thunk-code-set! x code)
                       (thunk-s1-set! x 0)
                       ;; The wake in the window, as update-slow's.
                       (when (blackhole-waiters? state) (wake-thunk-waiters! state))
                       (enable-interrupts)
                       (loop link)]
                      [(and (resumed? state) (eq? (resumed-owner state) (current-thread)))
                       ;; Its run's outer thunks raise again too.
                       (thunk-code-set! x code)
                       (thunk-s1-set! x 0)
                       (let ([rec (resumed-rec state)])
                         (let tag ([y (resumed-outer state)])
                           (unless (eq? y (frozen-stop rec))
                             (let ([next (thunk-s1 y)])
                               (thunk-code-set! y code)
                               (thunk-s1-set! y 0)
                               (tag next))))
                         (s10-retire! rec state))
                       (enable-interrupts)
                       (loop link)]
                      [else
                       (enable-interrupts)
                       (error 'prim:catch^ "unsupported thunk state at re-raise" state)])))))))))))

(define (control-patches mode)
  `((replace sched-import
             (only (vhc runtime sched) reset-scheduler! thread-exit! main-thread?)
             (only (vhc runtime sched) reset-scheduler! thread-exit! main-thread?
                   deliver-pending!))
    (exports set-landing-hook!)
    ,@(map (lambda (d) `(redefine ,(caadr d) ,d)) (control-redefs mode))
    (append
     ;; Called at a catch# landing, after the pop (case 13).
     (define landing-hook (lambda () (void)))
     (define (set-landing-hook! p) (set! landing-hook p)))))

;;; All of it

;; Per library file, in load order: each one before its importers.
(define (patch-set mode)
  (list (cons "vhc/runtime/thread.sls" thread-patches)
        (cons "vhc/runtime/exception.sls" (exception-patches mode))
        (cons "vhc/runtime/thunk.sls" (thunk-patches mode))
        (cons "vhc/runtime/sched.sls" (sched-patches mode))
        (cons "vhc/runtime/mvar.sls" mvar-patches)
        (cons "vhc/runtime/control.sls" (control-patches mode))))
