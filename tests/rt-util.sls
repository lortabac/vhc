;;; Helpers shared by the rt- tests (tests/unit/rt-*.ss): the export
;;; check's sort, raises, the handler stack's clean state, resets, the
;;; interrupt check, joining forked threads, and in-memory copies of a
;;; runtime library.
;;; All tests/unit files share one process: the state here is the
;;; main thread's.
(library (tests rt-util)
  (export sort-symbols raised catch vals gc! me base-head check-clean! reset!
          thread-gone? chez-error? through-catch? interrupts-on? join! act
          long-quantum
          build-level check-build-level! replace compile-copy)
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

  ;; Is the thread in weak pair w gone? gc!, drain the thread
  ;; guardian and drop what it gives (the guardian holds it until
  ;; then, D295), gc! again. Other threads it gave are dropped too: no
  ;; gc step sees them.
  (define (thread-gone? w)
    (gc!)
    (drain-unreachable-threads!)
    (gc!)
    (bwp-object? (car w)))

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
  (define long-quantum 10000000000)

  ;;; In-memory copies of a runtime library (rt-window.ss,
  ;;; rt-tables.ss)

  ;; The copies must be compiled like the build: tools/build.ss turns
  ;; off inspector information, and the Makefile gives
  ;; --optimize-level 2.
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

  ;; Checks the build's settings the copies rely on. If the first
  ;; check fails, change build-level to match the Makefile.
  (define (check-build-level!)
    (let ([found (levels (call-with-input-file "Makefile" get-string-all))])
      (check! "setup: the Makefile builds at build-level"
              (and (pair? found)
                   (for-all (lambda (l) (string=? l (number->string build-level)))
                            found))))
    (check! "setup: interrupt trap is on" (generate-interrupt-trap))
    (check! "setup: cross-library optimization is on"
            (enable-cross-library-optimization)))

  ;; x with each subform equal? to old replaced by new. Returns
  ;; (form . hits).
  (define (replace x old new)
    (cond
      [(equal? x old) (cons new 1)]
      [(pair? x)
       (let ([a (replace (car x) old new)] [d (replace (cdr x) old new)])
         (cons (cons (car a) (car d)) (+ (cdr a) (cdr d))))]
      [else (cons x 0)]))

  ;; Compiles library form in memory, like the build. Returns its
  ;; environment.
  (define (compile-copy form)
    (parameterize ([optimize-level build-level]
                   [generate-inspector-information #f])
      (eval form))
    (environment (cadr form))))
