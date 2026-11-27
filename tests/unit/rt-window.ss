;;; The D109 window test (spec §8.2): no interrupt check fires inside a
;;; force-thunk window. An rt- test: make test runs it against both
;;; variants.
;;;
;;; How: read vhc/runtime/thunk.sls, flip window-debug? to #t, rename
;;; the library and compile it in memory at the build's level. That
;;; copy sets in-window? around each window. Then force 10^6 thunks
;;; with the timer firing at every check. The handler counts the fires
;;; that see (window-open?). Three broken copies of the same source
;;; show that the test can fail, in either window. Nothing is written
;;; to disk.
;;; See Note [No interrupt check in the windows] in thunk.sls.
(import (chezscheme) (tests harness) (vhc runtime thunk))

;;; Compiler settings

;; The copies must be compiled like the build: tools/build.ss turns off
;; inspector information, and the Makefile gives --optimize-level 2.
(define build-level 2)

;; The n in each "--optimize-level n" of text.
(define (levels text)
  (let ([key "--optimize-level "] [n (string-length text)])
    (let loop ([i 0] [acc '()])
      (let ([j (+ i (string-length key))])
        (cond
          [(> j n) (reverse acc)]
          [(string=? (substring text i j) key)
           (loop j (cons (string (string-ref text j)) acc))]
          [else (loop (+ i 1) acc)])))))

;; If this fails, change build-level to match the Makefile.
(let ([found (levels (call-with-input-file "Makefile" get-string-all))])
  (check! "setup: the Makefile builds at build-level"
          (and (pair? found)
               (for-all (lambda (l) (string=? l (number->string build-level)))
                        found))))

(check! "setup: interrupt trap is on" (generate-interrupt-trap))
(check! "setup: cross-library optimization is on"
        (enable-cross-library-optimization))

;;; Rewriting the source

(define source (with-input-from-file "vhc/runtime/thunk.sls" read))

(check-equal! "source: the library" '(vhc runtime thunk) (cadr source))

;; x with each subform equal? to old replaced by new. Returns
;; (form . hits).
(define (replace x old new)
  (cond
    [(equal? x old) (cons new 1)]
    [(pair? x)
     (let ([a (replace (car x) old new)] [d (replace (cdr x) old new)])
       (cons (cons (car a) (car d)) (+ (cdr a) (cdr d))))]
    [else (cons x 0)]))

(define claim '(thunk-code-set! t the-blackhole))
(define pop '(set! head (thunk-s1 t)))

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

;; Compiles library form in memory, like the build. Returns its
;; environment.
(define (compile-copy form)
  (parameterize ([optimize-level build-level]
                  [generate-inspector-information #f])
    (eval form))
  (environment (cadr form)))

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
