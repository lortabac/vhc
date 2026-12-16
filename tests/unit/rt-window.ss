;;; The D109 window test (spec §8.2): no interrupt check fires inside a
;;; force-thunk window. An rt- test: make test runs it against both
;;; variants.
;;;
;;; How: read vhc/runtime/thunk.sls, flip window-debug? to #t, rename
;;; the library and compile it in memory at the build's level. That
;;; copy sets in-window? around each window. Then force 10^6 thunks
;;; with the timer firing at every check. The handler counts the fires
;;; that see (window-open?). Five broken copies of the same source
;;; show that the test can fail, in either window. Nothing is written
;;; to disk.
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
