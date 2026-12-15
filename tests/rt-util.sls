;;; Helpers shared by the rt- tests (tests/unit/rt-*.ss): the export
;;; check's sort, raises, the handler stack's clean state, resets, the
;;; interrupt check, and joining forked threads.
;;; All tests/unit files share one process: the state here is the
;;; main thread's.
(library (tests rt-util)
  (export sort-symbols raised catch vals gc! me base-head check-clean! reset!
          chez-error? through-catch? interrupts-on? join! act long-quantum)
  (import (chezscheme) (tests harness)
          (vhc runtime control)
          (vhc runtime exception)
          (vhc runtime thunk)
          (vhc runtime thread)
          (only (vhc runtime sched) prim:yield^ live-thread-count))

  (define (sort-symbols xs)
    (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
               xs))

  ;; The condition that thunk raises, or #f if it returns.
  (define (raised thunk)
    (call/cc
     (lambda (k)
       (with-exception-handler
        (lambda (c) (k c))
        (lambda () (thunk) #f)))))

  (define (catch io h) (prim:catch^ io h))

  ;; The values of thunk, as a list.
  (define (vals thunk) (call-with-values thunk list))

  ;; Two full collections: a dead key or object is gone after them.
  (define (gc!)
    (collect (collect-maximum-generation))
    (collect (collect-maximum-generation)))

  (define me (current-thread))

  ;; The head each test file starts with. tests/run.ss resets after
  ;; each file, so it is the head when this library loads.
  (define base-head (update-list-head))

  ;; No frame left, the head back where it was, unmasked, no
  ;; transaction.
  (define (check-clean! label)
    (check-equal! (string-append label ": no frame") '() (thread-handlers me))
    (check! (string-append label ": head restored") (eq? base-head (update-list-head)))
    (check-equal! (string-append label ": unmasked") 0 (thread-mask me))
    (check-equal! (string-append label ": no transaction") #f (thread-trec me)))

  ;; For a test that leaves stale frames, a moved head, a mask or a
  ;; transaction on purpose (a Scheme-level escape: the tool rule).
  ;; Check the stale state first: this clears it.
  (define (reset!)
    (reset-haskell-state!)
    (set-update-list-head! base-head))

  ;; Are interrupts on? disable-interrupts gives the new count: 1 if
  ;; they were on. An op that left them off would show here.
  (define (interrupts-on?)
    (let ([n (disable-interrupts)])
      (enable-interrupts)
      (= n 1)))

  ;; Does f raise a Chez error (not a Haskell exception)?
  (define (chez-error? f)
    (guard (c [(haskell-exception? c) #f]
              [(error? c) #t]
              [else #f])
      (f)
      #f))

  ;; Does f raise a Chez error that a catch# around it lets through?
  ;; The error leaves catch#'s frame stale, so this resets.
  (define (through-catch? f)
    (let ([r (chez-error? (lambda () (catch (lambda (s) (f)) (lambda (e s) 'caught))))])
      (reset!)
      r))

  ;; Yields until main is the only live thread. #f if that takes too
  ;; long (a bug: then the test fails, it does not hang).
  (define (join!)
    (let loop ([n 0])
      (cond
        [(= (live-thread-count) 1) #t]
        [(= n 1000000) #f]
        [else (prim:yield^) (loop (+ n 1))])))

  ;; An action that runs f, as a forked thread's action.
  (define (act f) (lambda (s) (f) 0))

  ;; A quantum, in ns, long enough that no slice ends during a test's
  ;; checks, even at the lowest tick rate: 10 s. The files that test
  ;; the switch, not the timer, set it with set-scheduler-quantum!.
  ;; fork#'s quick switch still runs a child after a few ticks.
  (define long-quantum 10000000000))
