;;; The D109 window test (spec §8.2): no interrupt check fires inside a
;;; force-thunk window. An rt- test: make test runs it against both
;;; variants.
;;;
;;; How: read vhc/runtime/thunk.sls, flip window-debug? to #t, rename
;;; the library and compile it in memory at the build's level. That
;;; copy sets in-window? around each window. Then force 10^6 thunks
;;; with the timer firing at every check. The handler counts the fires
;;; that see (window-open?). Five broken copies of the same source
;;; show that the test can fail, in either window. This part writes
;;; nothing to disk.
;;;
;;; A second section (D312) does it under the real scheduler, in a
;;; child process: the runtime libraries it imports (15), from source,
;;; with the flag on and quick-switch-ticks 1. Its handler calls timer-expired! at -C0, so
;;; threads switch at almost every check while they force shared
;;; thunks, pass MVars and run STM transfers. Copy A trips there too.
;;; See Note [No interrupt check in the windows] in thunk.sls.
(import (chezscheme) (tests harness) (tests rt-util) (vhc runtime thunk))

;;; Compiler settings

;; The copies are compiled like the build (compile-copy in (tests
;; rt-util)).
(check-build-level!)

;;; Rewriting the source

(define source (with-input-from-file "vhc/runtime/thunk.sls" read))

(check-equal! "source: the library" '(vhc runtime thunk) (cadr source))

(define claim '(thunk-code-set! t the-blackhole))
(define pop '(set! head (thunk-s1 t)))
(define read-code '([code (thunk-code t)]))
(define mark-on '(when window-debug? (set! in-window? #t)))
(define mark-off '(when window-debug? (set! in-window? #f)))

;; x with (edit rest) in place of the form rest right after the form
;; anchor, in any body. Returns (form . hits).
(define (after anchor x edit)
  (cond
    [(and (pair? x) (equal? (car x) anchor) (pair? (cdr x)))
     (let ([d (after anchor (cddr x) edit)])
       (cons (cons* anchor (edit (cadr x)) (car d)) (+ 1 (cdr d))))]
    [(pair? x)
     (let ([a (after anchor (car x) edit)] [d (after anchor (cdr x) edit)])
       (cons (cons (car a) (car d)) (+ (cdr a) (cdr d))))]
    [else (cons x 0)]))

;; x with each subform for which (pick? form) holds replaced by (edit
;; form). Returns (form . hits).
(define (edit-where pick? edit x)
  (cond
    [(pick? x) (cons (edit x) 1)]
    [(pair? x)
     (let ([a (edit-where pick? edit (car x))]
           [d (edit-where pick? edit (cdr x))])
       (cons (cons (car a) (car d)) (+ (cdr a) (cdr d))))]
    [else (cons x 0)]))

;; Is x (let ([code (thunk-code t)]) (cond clause ...)) with n
;; clauses?
(define (code-let? x n)
  (and (list? x) (= (length x) 3) (eq? (car x) 'let)
       (equal? (cadr x) read-code)
       (let ([c (caddr x)])
         (and (list? c) (= (length c) (+ n 1)) (eq? (car c) 'cond)))))

(define flag-off '(define window-debug? #f))
(define flag-on '(define window-debug? #t))

(check-equal! "source: flag is #f" 1 (cdr (replace source flag-off flag-off)))
(check-equal! "source: no flag #t" 0 (cdr (replace source flag-on flag-on)))

;; The source as library name, with the flag on and (when anchor is
;; not #f) the form after anchor edited. Each rewrite must hit once.
(define (debug-copy name anchor edit)
  (let* ([named (cons* 'library name (cddr source))]
         [on (replace named flag-off flag-on)]
         [broken (if anchor (after anchor (car on) edit) (cons (car on) 1))])
    (check-equal! (format "rewrite ~a: flag" name) 1 (cdr on))
    (check-equal! (format "rewrite ~a: anchor" name) 1 (cdr broken))
    (car broken)))

;;; Running under the timer

;; Calls (run) with the timer firing at every check. The handler
;; counts the fires, and the bad ones: those that see (open?). It
;; never raises, since a raise in a window would leave a half-done
;; thunk. Returns (fires . bad).
(define (under-timer open? run)
  (let ([fires 0] [bad 0] [old (timer-interrupt-handler)])
    (dynamic-wind
     (lambda ()
       (timer-interrupt-handler
        (lambda ()
          (set! fires (+ fires 1))
          (when (open?) (set! bad (+ bad 1)))
          (set-timer 1)))
       (set-timer 1))
     run
     (lambda ()
       (set-timer 0)
       (timer-interrupt-handler old)))
    (cons fires bad)))

;; A procedure with its own interrupt check: it calls through a
;; variable that is set!, so cp0 can't inline it into a leaf.
(define poll-runs 0)
(define poll-target #f)
(set! poll-target (lambda () (set! poll-runs (+ poll-runs 1))))
(define (poll!) (poll-target) (void))

(define (add a b) (+ a b))

;; n forces with force-thunk of env, a mix picked by i mod 4:
;;   0: a thunk1 whose code is a leaf;
;;   1: a thunk3 whose code copies and clears, then makes a call;
;;   2: a nested force: the code forces an inner unevaluated thunk;
;;   3: an evaluated thunk, forced again.
;; Odd i (and the inner force) go through env's whnf, so a copy of
;; the windows inlined into whnf would be tested too.
;; Returns the number of wrong results: a wrong value, or a thunk left
;; unevaluated.
(define (forces env n)
  (let ([force-in (eval 'force-thunk env)]
        [whnf-in (eval 'whnf env)]
        [done (make-thunk1 (lambda (t fv1) fv1) 7)])
    (force-in done)
    (let loop ([i 0] [wrong 0])
      (if (= i n)
          wrong
          (let* ([k (fxmod i 4)]
                 [t (case k
                      [(0) (make-thunk1 (lambda (t fv1) fv1) i)]
                      [(1) (make-thunk3
                            (lambda (t fv1)
                              (let ([fv2 (thunk3-s2 t)] [fv3 (thunk3-s3 t)])
                                (thunk3-s2-set! t 0)
                                (thunk3-s3-set! t 0)
                                (add fv1 (add fv2 fv3))))
                            i 1 2)]
                      [(2) (let ([inner (make-thunk1 (lambda (t fv1) fv1) i)])
                             (make-thunk1 (lambda (t fv1) (whnf-in fv1))
                                          inner))]
                      [else done])]
                 [want (case k [(1) (+ i 3)] [(3) 7] [else i])]
                 [v (if (fxodd? i) (whnf-in t) (force-in t))])
            (loop (+ i 1)
                  (if (and (eqv? want v) (not (thunk-code t)))
                      wrong
                      (+ wrong 1))))))))

;;; The debug copy: no check in a window

(define million 1000000)

(let* ([env (compile-copy
             (debug-copy '(vhc runtime thunk window debug) #f #f))]
       [open? (eval 'window-open? env)]
       [wrong #f]
       [r (under-timer open? (lambda () (set! wrong (forces env million))))])
  (check-equal! "debug: all results right" 0 wrong)
  (check-equal! "debug: no fire in a window" 0 (cdr r))
  ;; So a dead timer can't pass by doing nothing.
  (check! "debug: the timer fired at least n times"
          (>= (car r) million))
  (check-equal! "debug: window closed after" #f (open?))
  (check-equal! "debug: head is #f after" #f
                ((eval 'update-list-head env))))

;;; Broken copies: the test can fail

;; A copy with a call to poll! right after anchor, forced n times.
;; One claim per force of 0 and 1, two for 2, none for 3, and one for
;; done: so poll! must run n + 1 times, and every run must trip.
(define (check-broken-call label name anchor)
  (let* ([env (compile-copy
               (debug-copy name anchor
                           (lambda (rest) `(begin ((quote ,poll!)) ,rest))))]
         [n 10000]
         [wrong #f])
    (set! poll-runs 0)
    (let ([r (under-timer (eval 'window-open? env)
                          (lambda () (set! wrong (forces env n))))])
      (check-equal! (string-append label ": all results right") 0 wrong)
      (check-equal! (string-append label ": poll! ran once per claim")
                    (+ n 1) poll-runs)
      (check-equal! (string-append label ": trips on every claim")
                    (+ n 1) (cdr r)))))

;; (A) A call between the claim and the link (window 1).
(check-broken-call "broken call 1" '(vhc runtime thunk window poll) claim)

;; (C) A call between the pop and the last write (window 2).
(check-broken-call "broken call 2" '(vhc runtime thunk window pop) pop)

;; (B) The CAS shape (M12): an if after the claim whose one arm makes
;; no call. head is never 'never, but the compiler doesn't know.
(let* ([env (compile-copy
             (debug-copy '(vhc runtime thunk window cas) claim
                         (lambda (rest) `(if (eq? head 'never) 'nope ,rest))))]
       [n 10000]
       [wrong #f]
       [r (under-timer (eval 'window-open? env)
                       (lambda () (set! wrong (forces env n))))])
  (check-equal! "broken if: all results right" 0 wrong)
  (check-equal! "broken if: trips on every claim" (+ n 1) (cdr r)))

;; (D) HEAD's order before D277: one read of code, before the arm's
;; check, and the claim acts on it. The marker starts at that read.
;; The check at the start of the (procedure? code) arm is then in the
;; window, on every claim. Two edits of the debug copy: the second
;; read goes (its claim arm is spliced in), and the marker moves up
;; to right after the first read, closed again in the other arms.
(define (inner-read? x)
  (and (code-let? x 2)
       (equal? (caddr (caddr x)) `(else ,mark-off (force-thunk t)))))

(define (drop-inner-read x)
  (cons 'begin (cdadr (caddr x))))

(define (outer-read? x)
  (and (code-let? x 3)
       (let ([first (cadr (caddr x))])
         (and (= (length first) 3)
              (equal? (car first) '(procedure? code))
              (equal? (cadr first) mark-on)))))

(define (mark-at-read x)
  (let ([clauses (cdr (caddr x))])
    `(let ,read-code
       ,mark-on
       (cond
         [(procedure? code) ,(caddr (car clauses))]
         ,@(map (lambda (c) (cons* (car c) mark-off (cdr c)))
                (cdr clauses))))))

(let* ([copy (debug-copy '(vhc runtime thunk window head) #f #f)]
       [one (edit-where inner-read? drop-inner-read copy)]
       [two (edit-where outer-read? mark-at-read (car one))])
  (check-equal! "rewrite head: the second read" 1 (cdr one))
  (check-equal! "rewrite head: the marker" 1 (cdr two))
  (let* ([env (compile-copy (car two))]
         [n 10000]
         [wrong #f]
         [r (under-timer (eval 'window-open? env)
                         (lambda () (set! wrong (forces env n))))])
    (check-equal! "broken read: all results right" 0 wrong)
    (check-equal! "broken read: trips on every claim" (+ n 1) (cdr r))))

;; (E) A call between the update's state test and the pop. As in (A)
;; and (C), what trips is the callee's own entry check, in the window.
;; The if itself puts no check in the write arm: a leaf callee there
;; trips nothing.
(define update-test '(eq? (thunk-code t) the-blackhole))

(check-broken-call "broken update" '(vhc runtime thunk window update)
                   update-test)

;;; Production: zero cost, and no marker

;; Does x hold (set! v ...) with v named name? By name: the expander
;; renames v to a gensym.
(define (sets? x name)
  (and (pair? x)
       (or (and (eq? (car x) 'set!) (pair? (cdr x)) (symbol? (cadr x))
                (string=? (symbol->string (cadr x)) name))
           (sets? (car x) name)
           (sets? (cdr x) name))))

;; The library form as a body, run through cp0 at level 2.
(define (optimized form)
  (let ([import-form (cadddr form)] [body (cddddr form)])
    (parameterize ([optimize-level 2])
      (expand/optimize
       `(let () ,import-form ,@body (list force-thunk window-open?))))))

(check! "zero cost: no marker write when off"
        (not (sets? (optimized source) "in-window?")))
(check! "zero cost: the check sees the markers when on"
        (sets? (optimized (car (replace source flag-off flag-on)))
               "in-window?"))

(let* ([wrong #f]
       [r (under-timer window-open?
                       (lambda ()
                         (set! wrong (forces (environment '(vhc runtime thunk))
                                             100000))))])
  (check-equal! "production: all results right" 0 wrong)
  (check-equal! "production (smoke): window-open? stays #f" 0 (cdr r))
  (check! "production: the timer fired" (>= (car r) 100000))
  (check-equal! "production: head is #f after" #f (update-list-head)))

;;; Under the real scheduler (D312)

;; The child: args MODE N NOOBJ, MODE clean or broken. It loads the
;; runtime libraries it imports from source, in memory, with two edits: the flag on
;; in thunk.sls, and quick-switch-ticks 1 in sched.sls. broken adds
;; copy A's call after the claim. Every library compiles from source:
;; each source root gets the empty object dir NOOBJ. Its handler calls
;; the real timer-expired! at -C0. It prints one "key value" line per
;; result. A hit count that is not 1 exits 2.
(define window-child
  '((import (chezscheme))
    (define args (command-line-arguments))
    (define mode (string->symbol (car args)))
    (define n (string->number (cadr args)))
    (define noobj (caddr args))
    (library-directories
     (map (lambda (p) (cons (car p) noobj)) (library-directories)))
    (optimize-level 2)
    (generate-inspector-information #f)
    ;; Copies of replace in (tests rt-util) and after above:
    ;; importing (tests rt-util) would load the unedited runtime first.
    ;; Fix both copies together.
    (define (replace x old new)
      (cond
        [(equal? x old) (cons new 1)]
        [(pair? x)
         (let ([a (replace (car x) old new)] [d (replace (cdr x) old new)])
           (cons (cons (car a) (car d)) (+ (cdr a) (cdr d))))]
        [else (cons x 0)]))
    (define (after anchor x edit)
      (cond
        [(and (pair? x) (equal? (car x) anchor) (pair? (cdr x)))
         (let ([d (after anchor (cddr x) edit)])
           (cons (cons* anchor (edit (cadr x)) (car d)) (+ 1 (cdr d))))]
        [(pair? x)
         (let ([a (after anchor (car x) edit)] [d (after anchor (cdr x) edit)])
           (cons (cons (car a) (car d)) (+ (cdr a) (cdr d))))]
        [else (cons x 0)]))
    ;; poll! as above.
    (define polls 0)
    (define poll-target #f)
    (set! poll-target (lambda () (set! polls (+ polls 1))))
    (define (poll!) (poll-target) (void))
    ;; Each edit must hit once.
    (define (hit! label r)
      (printf "hit-~a ~a\n" label (cdr r))
      (unless (= 1 (cdr r)) (exit 2))
      (car r))
    (let* ([src (with-input-from-file "vhc/runtime/thunk.sls" read)]
           [on (hit! 'flag (replace src '(define window-debug? #f)
                                    '(define window-debug? #t)))])
      (eval (if (eq? mode 'broken)
                (hit! 'claim (after '(thunk-code-set! t the-blackhole) on
                                    (lambda (rest) `(begin ((quote ,poll!)) ,rest))))
                on)))
    (eval (hit! 'quick (replace (with-input-from-file "vhc/runtime/sched.sls" read)
                                '(define quick-switch-ticks 1000)
                                '(define quick-switch-ticks 1))))
    (import (vhc runtime thunk) (vhc runtime sched) (vhc runtime mvar)
            (vhc runtime stm) (vhc runtime thread) (vhc runtime exception)
            (vhc runtime control) (only (vhc runtime prims) prims-variant))
    (define (say key v) (printf "~a ~s\n" key v))
    (define runtime-libs
      (filter (lambda (l) (and (eq? (car l) 'vhc) (eq? (cadr l) 'runtime)))
              (library-list)))
    (say 'level (optimize-level))
    (say 'inspector (generate-inspector-information))
    (say 'trap (generate-interrupt-trap))
    (say 'cross (enable-cross-library-optimization))
    (say 'variant (symbol->string prims-variant))
    (say 'libs (length runtime-libs))
    (say 'core-libs
         (for-all (lambda (name) (and (member `(vhc runtime ,name) runtime-libs) #t))
                  '(thunk sched stm mvar)))
    (say 'objfiles (length (filter library-object-filename runtime-libs)))

    ;; The handler. A fire in a window only re-arms: it is bad. Since
    ;; D288 a switch returns through the switch-in hook, a call, so its
    ;; check fires on the new thread's 1-tick slice. Calling
    ;; timer-expired! there would switch forever. So a fire while the
    ;; thread is in timer-expired! only re-arms too (nested). The hook
    ;; can leave timer-expired! by a jump: an in-flight transaction
    ;; that fails validation restarts. So atomically! clears the slot
    ;; at the start of each transaction body.
    (define fires 0)
    (define bad 0)
    (define nested 0)
    (define in-switch (make-fxvector 4096 0))
    (define (handler)
      (set! fires (+ fires 1))
      (let ([t (current-thread)])
        (cond
          [(not t) (timer-expired!)]
          [(window-open?) (set! bad (+ bad 1)) (set-timer 1)]
          [(fx= 1 (fxvector-ref in-switch (thread-id t)))
           (set! nested (+ nested 1))
           (set-timer 1)]
          [else
           (fxvector-set! in-switch (thread-id t) 1)
           (timer-expired!)
           (fxvector-set! in-switch (thread-id t) 0)])))

    ;; A Chez error in a forked thread is counted and ends it.
    (define errors 0)
    (define old-handler (base-exception-handler))
    (base-exception-handler
     (lambda (c)
       (let ([t (current-thread)])
         (if (and t (not (main-thread? t)))
             (begin
               (set! errors (+ errors 1))
               (handle-uncaught! c (lambda (c) (thread-exit! status-died))))
             (old-handler c)))))
    (define (spawn f) (prim:fork^ (lambda (s) (f) 0)))
    ;; atomically#, with the thread's in-switch slot cleared at the
    ;; start of each run of the body (see the handler).
    (define (atomically! body)
      (prim:atomically^
       (lambda (s)
         (fxvector-set! in-switch (thread-id (current-thread)) 0)
         (body s))))
    (define (done? t)
      (let ([s (thread-status t)]) (or (= s status-finished) (= s status-died))))
    (define (wait-until secs pred)
      (let ([end (+ (real-time) (* secs 1000))])
        (let loop ()
          (cond
            [(pred) #t]
            [(> (real-time) end) #f]
            [else (prim:yield^) (loop)]))))
    (define (interrupts-on?)
      (let ([k (disable-interrupts)]) (enable-interrupts) (= k 1)))
    (define (add a b) (+ a b))
    (define forces 0)
    (define wrong 0)
    (define (force! t) (set! forces (+ forces 1)) (force-thunk t))
    (define (whnf! t) (set! forces (+ forces 1)) (whnf t))

    ;; rt-window's four shapes, picked by i mod 4. Odd i go through whnf.
    (define done-t (make-thunk1 (lambda (t fv1) fv1) 7))
    (force-thunk done-t)
    (define (shape! i)
      (let* ([k (fxmod i 4)]
             [t (case k
                  [(0) (make-thunk1 (lambda (t fv1) fv1) i)]
                  [(1) (make-thunk3
                        (lambda (t fv1)
                          (let ([a (thunk3-s2 t)] [b (thunk3-s3 t)])
                            (thunk3-s2-set! t 0)
                            (thunk3-s3-set! t 0)
                            (add fv1 (add a b))))
                        i 1 2)]
                  [(2) (let ([inner (make-thunk1 (lambda (t fv1) fv1) i)])
                         (make-thunk1 (lambda (t fv1) (whnf! fv1)) inner))]
                  [else done-t])]
             [want (case k [(1) (+ i 3)] [(3) 7] [else i])]
             [v (if (fxodd? i) (whnf! t) (force! t))])
        (unless (and (eqv? v want) (not (thunk-code t)))
          (set! wrong (+ wrong 1)))))

    (define workers 4)
    ;; Shared thunks, forced by the sharers in the same order. Each
    ;; body counts its runs, loops with calls, and at its end notes if
    ;; a sharer waits on a blackhole.
    (define m (max 1 (quotient n 8)))
    (define runs (make-fxvector m 0))
    (define waits-seen 0)
    (define sharers '())
    (define (others-on-blackhole?)
      (exists (lambda (t) (= (thread-status t) status-blocked-on-black-hole))
              sharers))
    (define shared
      (let ([v (make-vector m)])
        (do ([j 0 (+ j 1)]) ((= j m) v)
          (vector-set!
           v j
           (make-thunk1
            (lambda (t fv1)
              (fxvector-set! runs fv1 (fx+ 1 (fxvector-ref runs fv1)))
              (let loop ([k 0] [s 0])
                (if (= k 200)
                    (begin
                      (when (others-on-blackhole?) (set! waits-seen (+ waits-seen 1)))
                      (+ s fv1))
                    (loop (+ k 1) (add s 1)))))
            j)))))
    (define (sharer)
      (do ([j 0 (+ j 1)]) ((= j m))
        (unless (eqv? (force! (vector-ref shared j)) (+ 200 j))
          (set! wrong (+ wrong 1)))))
    ;; One MVar: the producers put distinct items, the consumer takes
    ;; them all.
    (define box (prim:newMVar^))
    (define got (make-fxvector (* workers n) 0))
    (define (producer w)
      (do ([i 0 (+ i 1)]) ((= i n)) (prim:putMVar^ box (+ (* w n) i))))
    (define (consumer)
      (do ([k 0 (+ k 1)]) ((= k (* workers n)))
        (let ([x (prim:takeMVar^ box)])
          (fxvector-set! got x (fx+ 1 (fxvector-ref got x))))))
    ;; STM: transfers of 1 between 8 TVars, with a call between the
    ;; writes. Every 8 steps a worker adds 1 to gate. The gatekeeper
    ;; takes them all, with retry# while gate is 0. It counts its
    ;; retry# calls.
    (define ntv 8)
    (define tvs
      (let ([v (make-vector ntv)])
        (do ([j 0 (+ j 1)]) ((= j ntv) v) (vector-set! v j (prim:newTVar^ 100)))))
    (define gate (prim:newTVar^ 0))
    (define retries 0)
    (define gate-takes (* workers (quotient (+ n 7) 8)))
    (define (transfer! a b)
      (atomically!
       (lambda (s)
         (let ([x (prim:readTVar^ (vector-ref tvs a))])
           (prim:writeTVar^ (vector-ref tvs a) (- x 1))
           (add 0 0)
           (prim:writeTVar^ (vector-ref tvs b)
                            (+ (prim:readTVar^ (vector-ref tvs b)) 1))))))
    (define (worker w)
      (do ([i 0 (+ i 1)]) ((= i n))
        (shape! (+ (* w n) i))
        (transfer! (fxmod (+ i w) ntv) (fxmod (+ i w w 1) ntv))
        (when (fx= 0 (fxmod i 8))
          (atomically!
           (lambda (s) (prim:writeTVar^ gate (+ 1 (prim:readTVar^ gate))))))))
    (define (gatekeeper)
      (do ([k 0 (+ k 1)]) ((= k gate-takes))
        (atomically!
         (lambda (s)
           (let ([g (prim:readTVar^ gate)])
             (if (eqv? g 0)
                 (begin (set! retries (+ retries 1)) (prim:retry^))
                 (prim:writeTVar^ gate (- g 1))))))))
    (define (spawn-each k f)
      (let loop ([w 0])
        (if (= w k) '() (let ([t (spawn (lambda () (f w)))]) (cons t (loop (+ w 1)))))))

    ;; One fork first: the portable variant takes the base continuation.
    (wait-until 10 (let ([t (spawn void)]) (lambda () (done? t))))
    (set-scheduler-quantum! 0)
    (timer-interrupt-handler handler)
    (set! polls 0)
    (define-values (e0 s0) (timer-counts))
    (define c (spawn consumer))
    (define g (spawn gatekeeper))
    (set! sharers (spawn-each 3 (lambda (w) (sharer))))
    (define ps (spawn-each workers producer))
    (define ws (spawn-each workers worker))
    (define all (cons* c g (append sharers ps ws)))
    ;; Main busy-yields here, so the run queue is never empty and
    ;; every slice is 1 tick (at -C0 an empty queue gives a long
    ;; slice). Keep it a yield loop, not a blocking wait. 45 s is under
    ;; child-run's kill, so a hang still prints its counts.
    (define finished?
      (wait-until 45 (lambda () (for-all done? all))))
    (timer-interrupt-handler timer-expired!)
    (set-scheduler-quantum! 20000000)
    (define-values (e1 s1) (timer-counts))
    (define (count-not-1 v k)
      (let loop ([j 0] [b 0])
        (if (= j k) b (loop (+ j 1) (if (= 1 (fxvector-ref v j)) b (+ b 1))))))
    (say 'ids-ok (for-all (lambda (t) (< (thread-id t) 4096))
                          (cons (current-thread) all)))
    (say 'finished finished?)
    (say 'fires fires)
    (say 'forces forces)
    (say 'bad bad)
    (say 'nested nested)
    (say 'polls polls)
    (say 'wrong wrong)
    (say 'errors errors)
    (say 'expiries (- e1 e0))
    (say 'switches (- s1 s0))
    (say 'runs-not-1 (count-not-1 runs m))
    (say 'unevaluated
         (length (filter (lambda (j) (thunk-code (vector-ref shared j))) (iota m))))
    (say 'waits-seen waits-seen)
    (say 'got-not-1 (count-not-1 got (* workers n)))
    (say 'retries retries)
    (say 'slots-set
         (let loop ([j 0] [k 0])
           (if (= j 4096) k (loop (+ j 1) (+ k (fxvector-ref in-switch j))))))
    (say 'tv-sum
         (let loop ([j 0] [s 0])
           (if (= j ntv) s (loop (+ j 1) (+ s (prim:readTVarIO^ (vector-ref tvs j)))))))
    (say 'gate (prim:readTVarIO^ gate))
    (say 'restarts (restart-count))
    (say 'ints-on (interrupts-on?))
    (say 'head (update-list-head))))

(child-start! "window" window-child)
(mkdir "build/test-window-child/noobj")

;; Runs the child in mode with n. Returns (status result stderr), with
;; result the alist of what it printed, each value read as a datum.
(define (run-window mode n)
  (let* ([r (child-run "window"
                       (format "~a ~a build/test-window-child/noobj" mode n) 60)]
         [ws (words (cadr r))])
    (list (car r)
          (let loop ([ws ws])
            (if (or (null? ws) (null? (cdr ws)))
                '()
                (cons (cons (string->symbol (car ws))
                            (read (open-string-input-port (cadr ws))))
                      (loop (cddr ws)))))
          (caddr r))))

;; The checks of both modes. check-bad checks the bad fires.
(define (check-window label mode n check-bad)
  (let* ([r (run-window mode n)]
         [res (cadr r)])
    (define (get key) (let ([p (assq key res)]) (if p (cdr p) 'missing)))
    (define (is what want key)
      (check-equal! (string-append label ": " what) want (get key)))
    (printf "~a: ~s\n" label res)
    (check-equal! (string-append label ": exit 0, no stderr") '(0 "")
                  (list (car r) (caddr r)))
    (is "the flag edit hit once" 1 'hit-flag)
    (is "the quick-switch edit hit once" 1 'hit-quick)
    (when (string=? mode "broken") (is "the claim edit hit once" 1 'hit-claim))
    (is "level 2" build-level 'level)
    (is "no inspector information" #f 'inspector)
    (is "interrupt trap on" #t 'trap)
    (is "cross-library optimization on" #t 'cross)
    (is "the variant under test" (getenv "VHC_RTS_VARIANT") 'variant)
    (check! (string-append label ": the runtime is loaded")
            (and (fixnum? (get 'libs)) (> (get 'libs) 10)))
    (is "thunk, sched, stm and mvar are among them" #t 'core-libs)
    (is "no object file" 0 'objfiles)
    (is "thread ids fit" #t 'ids-ok)
    (is "all threads finished" #t 'finished)
    (check-bad (get 'bad) (get 'polls))
    (is "all results right" 0 'wrong)
    (is "no Chez error" 0 'errors)
    (is "every shared body ran once" 0 'runs-not-1)
    (is "every shared thunk evaluated" 0 'unevaluated)
    (check! (string-append label ": a sharer waited on a blackhole")
            (and (fixnum? (get 'waits-seen)) (> (get 'waits-seen) 0)))
    (is "every item received once" 0 'got-not-1)
    (check! (string-append label ": retry# ran")
            (and (fixnum? (get 'retries)) (> (get 'retries) 0)))
    (is "gate taken to 0" 0 'gate)
    (is "the TVar sum kept" 800 'tv-sum)
    (check! (string-append label ": threads switched")
            (and (fixnum? (get 'switches)) (> (get 'switches) 0)))
    (check! (string-append label ": fires >= forces")
            (and (fixnum? (get 'fires)) (fixnum? (get 'forces))
                 (>= (get 'fires) (get 'forces))))
    (is "0 slots set at the end" 0 'slots-set)
    (is "interrupts on after" #t 'ints-on)
    (is "head is #f after" #f 'head)))

(check-window "sched" "clean" 4000
              (lambda (bad polls)
                (check-equal! "sched: no fire in a window" 0 bad)))

;; Copy A: every claim's poll! trips. polls was reset when the
;; handler was set, so done-t's claim is not counted.
(check-window "sched broken call 1" "broken" 1000
              (lambda (bad polls)
                (check! "sched broken call 1: poll! ran"
                        (and (fixnum? polls) (> polls 0)))
                (check-equal! "sched broken call 1: trips on every claim"
                              polls bad)))

(child-end! "window")
