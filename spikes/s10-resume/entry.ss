;;; Spike S10: is there an interrupt check between force-thunk's read
;;; of code and the claim? (T01b's finding; plan §B9.)
;;; Usage: scheme --script entry.ss ROOT HERE MODE OLD
;;;   OLD: thunk.sls before D277 (run.sh writes it from git, commit
;;;        3143177). "HEAD's thunk" below means that file: H1 fixed the
;;;        race on master, so ROOT's thunk.sls has the reread now.
;;;   MODE window: the check, on two renamed copies (below). stdout: H
;;;        rows, then X COPY FORCES FIRES BAD.
;;;   MODE race-head, race-reread: the race on the real runtime (end of
;;;        the file), with HEAD's thunk (OLD) or with OLD whose
;;;        force-thunk reads code again in the calling arm. stdout: H
;;;        rows, then X race-COPY THUNKS FORCES RUN-TWICE WRONG ERRORS.
;;;
;;; Mode window:
;;; rt-window.ss's method, on renamed copies of thunk.sls with
;;; window-debug? on: a timer at every check, a handler that only
;;; counts and re-arms. Fresh thunks only, so every force takes the
;;; arm that calls the code. in-window? is set right after the read
;;; that decides the claim (rt-window's markers start at the claim):
;;;   head    HEAD's thunk.sls
;;;   reread  the thunk patches of the reread copy (patches.ss): the
;;;           calling arm reads code again, then claims
;;; BAD = FORCES: a check on every force between the read and the
;;; claim. A switch there makes two threads claim the same thunk.

(define args (command-line-arguments))
(define root (car args))
(define here (cadr args))
(define mode (string->symbol (caddr args)))
(define old (cadddr args))
(load (string-append here "/patches.ss"))
(load (string-append here "/load.ss"))

(define source (with-input-from-file old read))

(define flag-off '(define window-debug? #f))
(define flag-on '(define window-debug? #t))

;; HEAD's force-thunk, with the marker moved right after the read.
(define head-entry
  '(let ([code (thunk-code t)])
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
       [else (force-slow t)])))

(define head-entry-marked
  '(let ([code (thunk-code t)])
     (when window-debug? (set! in-window? #t))
     (cond
       [(procedure? code)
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
       [(not code) (when window-debug? (set! in-window? #f)) (thunk-s1 t)]
       [else (when window-debug? (set! in-window? #f)) (force-slow t)])))

;; HEAD's force-thunk with the read done again inside the calling arm,
;; after its check: the smallest fix on HEAD (the race's reread copy).
(define head-entry-reread
  '(let ([code (thunk-code t)])
     (cond
       [(procedure? code)
        (let ([code (thunk-code t)])
          (if (procedure? code)
              (begin
                (thunk-code-set! t the-blackhole)
                (let ([fv1 (thunk-s1 t)])
                  (thunk-s1-set! t head)
                  (set! head t)
                  (let ([v (code t fv1)])
                    (let ([state (thunk-code t)])
                      (set! head (thunk-s1 t))
                      (thunk-s1-set! t v)
                      (thunk-code-set! t #f)
                      (if (eq? state the-blackhole) v (update-slow t state v))))))
              (force-thunk t)))]
       [(not code) (thunk-s1 t)]
       [else (force-slow t)])))

(when (eq? mode 'window)
(let ()

;; The copies: (name . library form).
(define copies
  (list
   (cons 'head
         (apply-patches source
                             `((replace window-debug ,flag-off ,flag-on)
                               (replace entry ,head-entry ,head-entry-marked))))
   (cons 'reread
         (apply-patches source
                             (append (thunk-patches 'reread)
                                     `((replace window-debug ,flag-off ,flag-on)))))))

(define n 100000)

(when bad-patch? (printf "H\terror\tpatch\tnot hit once\n") (exit 2))

(for-each
 (lambda (c)
   (let ([name (list 's10 'entry (car c))])
     (parameterize ([optimize-level 2] [generate-inspector-information #f])
       (eval (cons* 'library name (cddr (cdr c)))))
     (let* ([env (environment name)]
            [force (eval 'force-thunk env)]
            [mk (eval 'make-thunk1 env)]
            [open? (eval 'window-open? env)]
            [fires 0] [bad 0] [old (timer-interrupt-handler)])
       (timer-interrupt-handler
        (lambda ()
          (set! fires (+ fires 1))
          (when (open?) (set! bad (+ bad 1)))
          (set-timer 1)))
       (set-timer 1)
       (let loop ([i 0] [acc 0])
         (if (= i n)
             (begin
               (set-timer 0)
               (timer-interrupt-handler old)
               (unless (= acc (quotient (* n (- n 1)) 2))
                 (printf "H\terror\tentry\twrong sum\n")
                 (exit 1))
               (printf "X\t~a\t~a\t~a\t~a\n" (car c) n fires bad))
             (loop (+ i 1) (+ acc (force (mk (lambda (t fv1) fv1) i)))))))))
 copies)
(exit 0)))

;;; The race. Evaluate OLD (race-head) or OLD patched (race-reread)
;;; under thunk's own name first, so the runtime binds to it (as
;;; load.ss's load-runtime!), not to ROOT's thunk.sls.

(let ([lib (if (eq? mode 'race-reread)
               (apply-patches source `((replace entry ,head-entry ,head-entry-reread)))
               source)])
  (when bad-patch? (printf "H\terror\tpatch\tnot hit once\n") (exit 2))
  (parameterize ([optimize-level 2] [generate-inspector-information #f])
    (eval lib)))

;;; 4 threads force the same fresh thunks, with the quantum 0 (sched's
;;; slices of quick-switch-ticks while another thread is runnable). A
;;; body that runs twice for one thunk is the double claim; a force
;;; that gives anything but i + 1 is a wrong value (the late claimer
;;; reads the value as its free variable and stores a new one over it).

(import (vhc runtime thunk) (vhc runtime thread) (vhc runtime sched)
        (vhc runtime control))

(define race-thunks 2000)
(define race-rounds 50)
(define runs (make-fxvector race-thunks 0))
(define batch (make-vector race-thunks #f))
(define race-errors 0)
(define race-forces 0)
(define race-wrong 0)

(define (add a b) (+ a b))

(define (new-batch!)
  (fxvector-fill! runs 0)
  (let loop ([i 0])
    (when (< i race-thunks)
      (vector-set! batch i
                   (make-thunk1 (lambda (t fv1)
                                  (fxvector-set! runs fv1 (fx+ 1 (fxvector-ref runs fv1)))
                                  (add fv1 1))
                                i))
      (loop (+ i 1)))))

(define twice 0)

(define (racer)
  (let loop ([i 0])
    (when (< i race-thunks)
      (set! race-forces (+ race-forces 1))
      (guard (e [#t (set! race-errors (+ race-errors 1))])
        (unless (eqv? (force-thunk (vector-ref batch i)) (+ i 1))
          (set! race-wrong (+ race-wrong 1))))
      (loop (+ i 1)))))

(define (race-done? t) (let ([s (thread-status t)]) (or (= s status-finished) (= s status-died))))

(set-scheduler-quantum! 10000000000)
(let ([t (prim:fork^ (lambda (s) 0))])
  (let loop () (unless (race-done? t) (prim:yield^) (loop))))
(set-scheduler-quantum! 0)
(let round ([r 0])
  (when (< r race-rounds)
    (new-batch!)
    (let ([ts (map (lambda (k) (prim:fork^ (lambda (s) (racer) 0))) '(1 2 3 4))])
      (let loop ([n 0])
        (unless (or (for-all race-done? ts) (> n 10000000))
          (prim:yield^)
          (loop (+ n 1)))))
    (let loop ([i 0])
      (when (< i race-thunks)
        (when (> (fxvector-ref runs i) 1) (set! twice (+ twice 1)))
        ;; The value left in the thunk.
        (unless (eqv? (force-thunk (vector-ref batch i)) (+ i 1))
          (set! race-wrong (+ race-wrong 1)))
        (loop (+ i 1))))
    (round (+ r 1))))
(set-scheduler-quantum! 10000000000)
(printf "X\t~a\t~a\t~a\t~a\t~a\t~a\n" mode (* race-thunks race-rounds) race-forces twice
        race-wrong race-errors)
