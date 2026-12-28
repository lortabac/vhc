;;; Tests for (vhc runtime control): catch#, raise#, raiseIO#, the
;;; handler stack, the re-raise update and the mask primops. An rt-
;;; test: make test runs it against both variants (apply is fine in
;;; both).
;;;
;;; Every test ends with no frame and the head as it found it
;;; (check-clean!). A test that breaks that on purpose resets.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime thunk)
        (vhc runtime thread))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime control))))

(check-equal! "exports"
              (sort-symbols '(prim:catch^ prim:raise^ prim:raiseIO^ reset-haskell-state!
                              re-raise-update! re-raise-update-in-window! restore-mask!
                              display-exception-text
                              handle-uncaught!
                              prim:maskAsyncExceptions^ prim:maskUninterruptible^
                              prim:unmaskAsyncExceptions^ prim:getMaskingState^))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;;; Helpers

;; A thunk whose code raises payload with raise#.
(define (boom-thunk payload)
  (make-thunk1 (lambda (self fv1) (prim:raise^ payload)) 0))

(check-equal! "start: no frame" '() (thread-handlers me))
(check-equal! "start: unmasked" 0 (thread-mask me))

;;; Normal return

(let* ([ran? #f]
       [h (lambda (e s) (set! ran? #t) 0)]
       [frames-inside #f]
       [r (call-with-values
           (lambda ()
             (catch (lambda (s) (set! frames-inside (length (thread-handlers me))) 42) h))
           list)])
  (check-equal! "normal: one value" '(42) r)
  (check-equal! "normal: one frame inside" 1 frames-inside)
  (check! "normal: handler never ran" (not ran?))
  (check-clean! "normal"))

;; io as a thunk: forced after the push.
(let ([io (make-thunk1 (lambda (self fv1) (lambda (s) 43)) 0)])
  (check-equal! "normal: io a thunk" 43 (catch io (lambda (e s) 0)))
  (check-clean! "normal: io a thunk"))

;; io a thunk that raises while forced: caught by this frame.
(let ([io (make-thunk1 (lambda (self fv1) (prim:raise^ 'while-forcing)) 0)])
  (check-equal! "io raises while forced" 'while-forcing (catch io (lambda (e s) e)))
  (check-clean! "io raises while forced"))

;;; raise#, raiseIO#

(let* ([args #f]
       [r (catch (lambda (s) (prim:raise^ 'p))
                 (lambda (e s) (set! args (list e s)) 'handled))])
  (check-equal! "raise#: handler result is catch#'s" 'handled r)
  (check-equal! "raise#: handler args (payload, dummy)" '(p 0) args)
  (check-clean! "raise#"))

(let* ([p (list 'payload)]
       [r (catch (lambda (s) (prim:raiseIO^ p)) (lambda (e s) e))])
  (check! "raiseIO#: payload eq?" (eq? p r))
  (check-clean! "raiseIO#"))

(let* ([bv (make-bytevector 3 7)]
       [r (catch (lambda (s) (prim:raise^ bv)) (lambda (e s) e))])
  (check! "raise#: an unlifted payload passes as is" (eq? bv r))
  (check-clean! "raise#: unlifted"))

;; The handler as a thunk: forced at the landing.
(let ([h (make-thunk1 (lambda (self fv1) (lambda (e s) (list 'h e))) 0)])
  (check-equal! "handler a thunk" '(h q) (catch (lambda (s) (prim:raise^ 'q)) h))
  (check-clean! "handler a thunk"))

;;; Nested

(check-equal! "nested: inner catches its own" '(outer-io (inner q))
              (catch (lambda (s)
                       (list 'outer-io
                             (catch (lambda (s) (prim:raise^ 'q))
                                    (lambda (e s) (list 'inner e)))))
                     (lambda (e s) (list 'outer e))))
(check-clean! "nested: inner")

(check-equal! "nested: a raise in the inner handler goes out" '(outer r)
              (catch (lambda (s)
                       (catch (lambda (s) (prim:raise^ 'q))
                              (lambda (e s) (prim:raise^ 'r))))
                     (lambda (e s) (list 'outer e))))
(check-clean! "nested: inner handler")

(check-equal! "nested: rethrow with raiseIO#" '(outer q)
              (catch (lambda (s)
                       (catch (lambda (s) (prim:raise^ 'q))
                              (lambda (e s) (prim:raiseIO^ e))))
                     (lambda (e s) (list 'outer e))))
(check-clean! "nested: rethrow")

;; A raise in the outermost handler: no frame left, a Scheme raise.
(let ([c (raised (lambda ()
                   (catch (lambda (s) (prim:raise^ 'q))
                          (lambda (e s) (prim:raise^ 'last)))))])
  (check! "outermost handler raises: haskell-exception?" (haskell-exception? c))
  (check-equal! "outermost handler raises: payload" 'last (haskell-exception-payload c))
  (check-equal! "outermost handler raises: message" "Haskell exception"
                (condition-message c))
  ;; The handler ran masked and the raise skipped the unmask: a
  ;; Scheme-level escape leaves the mask too (the tool rule), and the
  ;; handler's mask-0 frame (D302).
  (check-equal! "outermost handler raises: left masked" 2 (thread-mask me))
  (check-equal! "outermost handler raises: the stale mask frame" '(#t)
                (map mask-frame? (thread-handlers me)))
  (reset!))

;;; The re-raise update

;; inner raises P; outer forces inner and adds 1.
(let* ([p (list 'P)]
       [inner (make-thunk1 (lambda (self fv1) (prim:raise^ p)) 0)]
       [outer (make-thunk1 (lambda (self fv1) (+ 1 (force-thunk inner))) 0)]
       [seen #f]
       [h (lambda (e s) (set! seen e) 'h)])
  (check-equal! "re-raise: handler ran" 'h
                (catch (lambda (s) (force-thunk outer)) h))
  (check! "re-raise: payload" (eq? p seen))
  (check-equal! "re-raise: both unevaluated" '(unevaluated unevaluated)
                (list (thunk-state inner) (thunk-state outer)))
  (check-equal! "re-raise: s1 cleared" '(0 0) (list (thunk-s1 inner) (thunk-s1 outer)))
  (check! "re-raise: one shared code" (eq? (thunk-code inner) (thunk-code outer)))
  (check-clean! "re-raise")
  ;; Forced again: the same exception, not <<loop>>.
  (set! seen #f)
  (catch (lambda (s) (force-thunk outer)) h)
  (check! "re-raise: outer again gives P" (eq? p seen))
  (set! seen #f)
  (catch (lambda (s) (force-thunk inner)) h)
  (check! "re-raise: inner alone gives P" (eq? p seen))
  (check-clean! "re-raise: again")
  ;; Outside every frame: a Scheme raise with P and the message.
  (let ([c (raised (lambda () (force-thunk outer)))])
    (check! "re-raise: no frame: haskell-exception?" (haskell-exception? c))
    (check! "re-raise: no frame: payload P" (eq? p (haskell-exception-payload c)))
    (check-equal! "re-raise: no frame: message" "Haskell exception"
                  (condition-message c)))
  ;; A raise with no frame leaves the head where it was (tool rule).
  (reset!))

;; A thunk shared by two catches in sequence, as GHC's
;; `let t = raise# x in (catch t, catch t)`.
(let* ([t (boom-thunk 'shared)]
       [h (lambda (e s) (list 'caught e))])
  (check-equal! "shared: twice the same"
                '((caught shared) (caught shared))
                (list (catch (lambda (s) (force-thunk t)) h)
                      (catch (lambda (s) (force-thunk t)) h)))
  (check-clean! "shared"))

;;; Runtime raises are caught

(let ([t (make-thunk1 (lambda (self fv1) (raise-div-zero)) 0)])
  (check-equal! "divZero: caught, placeholder payload" 'divZero
                (catch (lambda (s) (force-thunk t)) (lambda (e s) e)))
  (check-clean! "divZero")
  (let ([c (raised (lambda () (force-thunk t)))])
    (check-equal! "divZero: re-raise keeps the message" "divide by zero"
                  (condition-message c))
    (check-equal! "divZero: re-raise payload" 'divZero (haskell-exception-payload c)))
  (reset!))

(let ([t (make-thunk1 (lambda (self fv1) (force-thunk self)) 0)])
  (check-equal! "<<loop>>: caught" 'NonTermination
                (catch (lambda (s) (force-thunk t)) (lambda (e s) e)))
  (check-equal! "<<loop>>: unevaluated after" 'unevaluated (thunk-state t))
  (check-equal! "<<loop>>: caught again" 'NonTermination
                (catch (lambda (s) (force-thunk t)) (lambda (e s) e)))
  (check-clean! "<<loop>>"))

;;; catch# inside a thunk

(let* ([inside (box #f)]
       [boom (boom-thunk 'p)]
       [t (make-thunk1
           (lambda (self fv1)
             (catch (lambda (s) (force-thunk boom))
                    (lambda (e s) (set-box! inside (update-list-head)) 7)))
           0)])
  (check-equal! "inside a thunk: value" 7 (force-thunk t))
  (check-equal! "inside a thunk: evaluated" 'evaluated (thunk-state t))
  (check! "inside a thunk: head in the handler is the thunk" (eq? t (unbox inside)))
  (check-equal! "inside a thunk: boom unevaluated" 'unevaluated (thunk-state boom))
  (check-clean! "inside a thunk"))

;;; Through let-values

(check-equal! "let-values: caught" 'q
              (catch (lambda (s)
                       (let-values ([(a b) (values (prim:raise^ 'q) 2)]) a))
                     (lambda (e s) e)))
(check-clean! "let-values")

;;; A Chez error passes through

(let* ([ran? #f]
       [r (guard (c [(error? c) 'chez])
            (catch (lambda (s) (error 'x "boom")) (lambda (e s) (set! ran? #t) 'h)))])
  (check-equal! "Chez error: passes" 'chez r)
  (check! "Chez error: handler never ran" (not ran?))
  ;; The tool rule: the frame it crossed is still there.
  (check-equal! "Chez error: a stale frame" 1 (length (thread-handlers me)))
  (reset!))

;; reset-haskell-state! drops a stale frame: the next raise no longer
;; resumes the dead catch#. Without it, the stale handler would run
;; and the code after the guard below would run again.
(let ([stale-ran 0]
      [after 0])
  (guard (c [(error? c) 'chez])
    (catch (lambda (s) (error 'x "boom"))
           (lambda (e s) (set! stale-ran (+ stale-ran 1)) 'h)))
  (set! after (+ after 1))
  (thread-mask-set! me 2)
  (thread-trec-set! me 'in-a-transaction)
  (reset-haskell-state!)
  (check-equal! "reset: no frame" '() (thread-handlers me))
  (check-equal! "reset: head #f" #f (update-list-head))
  (check-equal! "reset: unmasked" 0 (thread-mask me))
  (check-equal! "reset: no transaction" #f (thread-trec me))
  (let ([c (raised (lambda () (prim:raise^ 'again)))])
    (check! "reset: the next raise is a Scheme raise" (haskell-exception? c))
    (check-equal! "reset: its payload" 'again (haskell-exception-payload c)))
  (check-equal! "reset: the stale handler never ran" 0 stale-ran)
  (check-equal! "reset: the code after ran once" 1 after)
  (reset!))

;;; A panic passes through

(let* ([ran? #f]
       [c (guard (c [(haskell-panic? c) c])
            (catch (lambda (s) (raise-haskell-panic "p"))
                   (lambda (e s) (set! ran? #t) 'h)))])
  (check! "panic: passes" (haskell-panic? c))
  (check! "panic: not a haskell exception" (not (haskell-exception? c)))
  (check-equal! "panic: message" "p" (haskell-panic-message c))
  (check! "panic: handler never ran" (not ran?))
  (reset!))

;;; A raise no catch# caught: the tool's re-raise update

;; vhc-run catches it at the Scheme level, calls re-raise-update!
;; with stop #f, then reset-haskell-state!. A later force raises the
;; same again. tests/run.ss resets before each file, so the head is #f
;; here.
(check-equal! "tool update: the head starts at #f" #f base-head)

(let* ([p (list 'P)]
       [inner (make-thunk1 (lambda (self fv1) (prim:raise^ p)) 0)]
       [outer (make-thunk1 (lambda (self fv1) (+ 1 (force-thunk inner))) 0)]
       [c (raised (lambda () (force-thunk outer)))])
  (check! "tool update: raised P" (eq? p (haskell-exception-payload c)))
  (check-equal! "tool update: both left evaluating" '(evaluating evaluating)
                (list (thunk-state inner) (thunk-state outer)))
  (re-raise-update! #f p "msg")
  (reset-haskell-state!)
  (check-equal! "tool update: both unevaluated" '(unevaluated unevaluated)
                (list (thunk-state inner) (thunk-state outer)))
  (let ([c2 (raised (lambda () (force-thunk outer)))])
    (check! "tool update: outer again gives P" (eq? p (haskell-exception-payload c2)))
    (check-equal! "tool update: the message given" "msg" (condition-message c2)))
  (reset!)
  (let ([c3 (raised (lambda () (force-thunk inner)))])
    (check! "tool update: inner again gives P" (eq? p (haskell-exception-payload c3))))
  (reset!))

;;; display-exception-text

;; base's two names are looked up in the interaction environment. A
;; fresh one per test, so no other test sees them bound. A payload is
;; a list or a string here: a symbol is a placeholder.

(define (fresh-env) (copy-environment (scheme-environment) #t))

;; A Haskell String: a list of code points.
(define (hs-string s) (map char->integer (string->list s)))

(define display-name 'ghc-internal:GHC.Internal.Exception.Type.displayException)
(define dict-name 'ghc-internal:GHC.Internal.Exception.Type.$fExceptionSomeException)

;; Binds base's two names: the selector picks the method from the
;; dictionary, a list (method).
(define (bind-base! method)
  (define-top-level-value display-name (lambda (d) (car d)))
  (define-top-level-value dict-name (list method)))

(check-equal! "display: the names are exception's"
              (list display-name dict-name)
              (list display-exception-name some-exception-dict-name))

(parameterize ([interaction-environment (fresh-env)])
  (check-equal! "display: no base gives #f" #f (display-exception-text '(p)))
  (define-top-level-value display-name (lambda (d) (car d)))
  (check-equal! "display: no dictionary gives #f" #f (display-exception-text '(p))))

(parameterize ([interaction-environment (fresh-env)])
  (bind-base! (lambda (e) (hs-string (string-append "shown " e))))
  (check-equal! "display: the method's text" "shown boom" (display-exception-text "boom"))
  (check-equal! "display: a placeholder (a symbol) gives #f" #f
                (display-exception-text 'divZero))
  (check-clean! "display"))

;; Thunks: the method, its result and a cdr.
(parameterize ([interaction-environment (fresh-env)])
  (let ([tail (make-thunk1 (lambda (self fv1) (hs-string "cd")) 0)])
    (bind-base! (make-thunk1 (lambda (self fv1)
                               (lambda (e)
                                 (make-thunk1 (lambda (self fv1) (cons 97 (cons 98 tail)))
                                              0)))
                             0))
    (check-equal! "display: thunks forced" "abcd" (display-exception-text '(p)))
    (check-clean! "display: thunks")))

(parameterize ([interaction-environment (fresh-env)])
  (bind-base! (lambda (e) (list 97 #xD800 98 #x10FFFF)))
  (check-equal! "display: a surrogate is U+FFFD" "a\xFFFD;b\x10FFFF;"
                (display-exception-text '(p))))

;; An infinite String stops at 10000 chars. set-cdr! makes a cyclic
;; list: the simplest infinite String.
(parameterize ([interaction-environment (fresh-env)])
  (let ([cyc (list 120)])
    (set-cdr! cyc cyc)
    (bind-base! (lambda (e) cyc))
    (let ([t (display-exception-text '(p))])
      (check-equal! "display: capped" 10003 (string-length t))
      (check-equal! "display: ends with ..." "x..."
                    (substring t 9999 10003)))))

;; A raise while displaying is the caller's: here a Scheme raise.
(parameterize ([interaction-environment (fresh-env)])
  (bind-base! (lambda (e) (prim:raise^ 'inner)))
  (let ([c (raised (lambda () (display-exception-text '(p))))])
    (check-equal! "display: a raise inside goes out" 'inner
                  (haskell-exception-payload c)))
  (reset!))

;;; The mask (GHC's stg_raisezh: the handler runs masked)

;; Saved 0: masked interruptible in the handler, unmasked after.
(let* ([in-h #f]
       [r (catch (lambda (s) (prim:raise^ 'q))
                 (lambda (e s) (set! in-h (thread-mask me)) 'h))])
  (check-equal! "mask 0: result" 'h r)
  (check-equal! "mask 0: handler sees 2" 2 in-h)
  (check-equal! "mask 0: 0 after" 0 (thread-mask me))
  (check-clean! "mask 0"))

;; Saved 2: io sets 1 then raises. The landing sets 2 back.
(let ([in-h #f])
  (thread-mask-set! me 2)
  (catch (lambda (s) (thread-mask-set! me 1) (prim:raise^ 'q))
         (lambda (e s) (set! in-h (thread-mask me)) 'h))
  (check-equal! "mask 2: handler sees 2" 2 in-h)
  (check-equal! "mask 2: 2 after" 2 (thread-mask me))
  (thread-mask-set! me 0)
  (check-clean! "mask 2"))

;; Saved 1: uninterruptible stays.
(let ([in-h #f])
  (thread-mask-set! me 1)
  (catch (lambda (s) (thread-mask-set! me 0) (prim:raise^ 'q))
         (lambda (e s) (set! in-h (thread-mask me)) 'h))
  (check-equal! "mask 1: handler sees 1" 1 in-h)
  (check-equal! "mask 1: 1 after" 1 (thread-mask me))
  (thread-mask-set! me 0)
  (check-clean! "mask 1"))

;; The handler is forced masked, as GHC enters it.
(let* ([forced-in #f]
       [h (make-thunk1 (lambda (self fv1)
                         (set! forced-in (thread-mask me))
                         (lambda (e s) 'h))
                       0)])
  (catch (lambda (s) (prim:raise^ 'q)) h)
  (check-equal! "handler thunk: forced with mask 2" 2 forced-in)
  (check-clean! "handler thunk mask"))

;; A normal return never touches the mask.
(begin
  (catch (lambda (s) (thread-mask-set! me 2) 'ok) (lambda (e s) 'h))
  (check-equal! "normal return: mask as io left it" 2 (thread-mask me))
  (thread-mask-set! me 0)
  (check-clean! "normal return mask"))

;; A raise out of a handler: the outer landing sets the outer mask.
(let ([after #f])
  (catch (lambda (s)
           (catch (lambda (s) (prim:raise^ 'q))
                  (lambda (e s) (prim:raise^ 'r))))
         (lambda (e s) (set! after (thread-mask me)) 'h))
  (check-equal! "handler raises: outer handler sees 2" 2 after)
  (check-equal! "handler raises: 0 after" 0 (thread-mask me))
  (check-clean! "handler raises: mask"))

;;; Depth

;; 10000 nested catches, a raise at the bottom. Each handler raises
;; again, so the top one gets it.
(define depth 10000)

(check-equal! "deep: the top gets it" '(top bottom)
              (let loop ([n depth])
                (if (= n 0)
                    (prim:raise^ 'bottom)
                    (catch (lambda (s) (loop (- n 1)))
                           (if (= n depth)
                               (lambda (e s) (list 'top e))
                               (lambda (e s) (prim:raiseIO^ e)))))))
(check-clean! "deep")

;; 10000 catches in a row.
(check-equal! "in a row: all caught" depth
              (let loop ([n 0] [count 0])
                (if (= n depth)
                    count
                    (loop (+ n 1)
                          (+ count (catch (lambda (s) (prim:raise^ 1))
                                          (lambda (e s) e)))))))
(check-clean! "in a row")

;;; The mask primops

(define (mask io) (prim:maskAsyncExceptions^ io))
(define (umask io) (prim:maskUninterruptible^ io))
(define (unmask io) (prim:unmaskAsyncExceptions^ io))
(define (get) (prim:getMaskingState^))

;; getMaskingState#: the field, one value.
(begin
  (check-equal! "get: 0 at start" 0 (get))
  (thread-mask-set! me 1)
  (check-equal! "get: 1" 1 (get))
  (thread-mask-set! me 2)
  (check-equal! "get: 2" 2 (get))
  (check-equal! "get: one value" '(2) (call-with-values get list))
  (thread-mask-set! me 0)
  (check-clean! "get"))

;; Every old state and every primop: io sees new, the result is io's
;; (one value), the mask is old after.
(for-each
 (lambda (old)
   (for-each
    (lambda (prim+new)
      (let* ([prim (car prim+new)]
             [new (cdr prim+new)]
             [label (format "table old ~a new ~a" old new)]
             [seen #f]
             [obj (list 'r)])
        (thread-mask-set! me old)
        (let ([r (call-with-values
                  (lambda () (prim (lambda (s) (set! seen (get)) obj)))
                  list)])
          (check-equal! (string-append label ": io sees new") new seen)
          (check! (string-append label ": one value, io's")
                  (and (= 1 (length r)) (eq? obj (car r))))
          (check-equal! (string-append label ": old after") old (get)))
        ;; io a thunk: forced after the set.
        (let* ([forced-in #f]
               [io (make-thunk1 (lambda (self fv1)
                                  (set! forced-in (get))
                                  (lambda (s) 'ok))
                                0)])
          (check-equal! (string-append label ": thunk io") 'ok (prim io))
          (check-equal! (string-append label ": thunk forced under new") new forced-in)
          (check-equal! (string-append label ": thunk: old after") old (get)))
        (thread-mask-set! me 0)
        (check-clean! label)))
    (list (cons mask 2) (cons umask 1) (cons unmask 0))))
 '(0 1 2))

;;; Nesting, as GHC

(let ([inner #f] [mid #f])
  (mask (lambda (s)
          (unmask (lambda (s) (set! inner (get)) 0))
          (set! mid (get))
          0))
  (check-equal! "nest mask/unmask: inner 0" 0 inner)
  (check-equal! "nest mask/unmask: back to 2" 2 mid)
  (check-clean! "nest mask/unmask"))

;; The raw primop sets 2 even from 1, as GHC.
(let ([inner #f] [mid #f])
  (umask (lambda (s)
           (mask (lambda (s) (set! inner (get)) 0))
           (set! mid (get))
           0))
  (check-equal! "nest umask/mask: inner 2" 2 inner)
  (check-equal! "nest umask/mask: back to 1" 1 mid)
  (check-clean! "nest umask/mask"))

;;; Mask frames (D302)

;; Each call pushes a mask frame, also when the mask stays; the exit
;; pops it and goes back to the frame's mask.
(let ([inside #f])
  (mask (lambda (s)
          (let ([hs (thread-handlers me)])
            (set! inside (list (length hs) (mask-frame? (car hs))
                               (handler-frame-mask (car hs))
                               (handler-frame-escape (car hs)))))
          0))
  (check-equal! "mask frame: one inside mask_, saved 0, no escape" '(1 #t 0 #f) inside)
  (check-equal! "mask frame: none after, mask 0" '(() 0)
                (list (thread-handlers me) (get)))
  (check-clean! "mask frame"))

(let ([inside #f])
  (mask (lambda (s) (mask (lambda (s) (set! inside (length (thread-handlers me))) 0))))
  (check-equal! "mask frame: mask_ in mask_ sees 2 frames" 2 inside)
  (check-clean! "mask frame: mask_ in mask_"))

(let ([inside #f])
  (unmask (lambda (s)
            (unmask (lambda (s) (set! inside (length (thread-handlers me))) 0))))
  (check-equal! "mask frame: unmask in unmask sees 2 frames" 2 inside)
  (check-clean! "mask frame: unmask in unmask"))

;; A handler entered at saved mask 0 runs under a mask frame that goes
;; back to 0 (GHC's unmask frame under the handler).
(let ([inside #f])
  (catch (lambda (s) (prim:raise^ 'q))
         (lambda (e s)
           (let ([hs (thread-handlers me)])
             (set! inside (list (get) (length hs) (mask-frame? (car hs))
                                (handler-frame-mask (car hs)))))
           'h))
  (check-equal! "mask frame: a handler at 0 runs under one" '(2 1 #t 0) inside)
  (check-equal! "mask frame: none after the handler, mask 0" '(() 0)
                (list (thread-handlers me) (get)))
  (check-clean! "mask frame: handler at 0"))

;; A handler entered at saved mask 2 has none.
(let ([inside #f])
  (mask (lambda (s)
          (catch (lambda (s) (prim:raise^ 'q))
                 (lambda (e s) (set! inside (length (thread-handlers me))) 'h))))
  (check-equal! "mask frame: a handler at 2 has none (only mask_'s)" 1 inside)
  (check-clean! "mask frame: handler at 2"))

;; A Scheme-level escape out of mask_ leaves its frame (the tool rule);
;; reset-haskell-state! clears it.
(begin
  (call/1cc (lambda (k) (mask (lambda (s) (k 0)))))
  (check-equal! "mask frame: an escape leaves it" '(#t)
                (map mask-frame? (thread-handlers me)))
  (reset-haskell-state!)
  (check-equal! "mask frame: the reset clears it" '(() 0)
                (list (thread-handlers me) (get)))
  (reset!))

;; base's mask: read the state, call the primop only when unmasked;
;; restore is the primop for the old state.
(define (base-mask f)
  (case (get)
    [(0) (mask (lambda (s) (f unmask)))]
    [(1) (f umask)]
    [else (f mask)]))

(let ([in-restore #f] [in-f #f])
  (umask (lambda (s)
           (base-mask (lambda (restore)
                        (set! in-f (get))
                        (restore (lambda (s) (set! in-restore (get)) 0))))
           0))
  (check-equal! "base mask in umask: body 1" 1 in-f)
  (check-equal! "base mask in umask: restore gives 1, not 0" 1 in-restore)
  (check-clean! "base mask in umask"))

(let ([in-restore #f] [in-f #f])
  (base-mask (lambda (restore)
               (set! in-f (get))
               (restore (lambda (s) (set! in-restore (get)) 0))))
  (check-equal! "base mask: body 2" 2 in-f)
  (check-equal! "base mask: restore gives 0" 0 in-restore)
  (check-clean! "base mask"))

;;; Restore after a caught exception

;; Each case: what the handler sees, the mask after catch#, the mask
;; after the outer primop (if any).

;; catch [mask [raise]]
(let ([in-h #f])
  (catch (lambda (s) (mask (lambda (s) (prim:raise^ 'q))))
         (lambda (e s) (set! in-h (get)) 'h))
  (check-equal! "exn 1: handler 2" 2 in-h)
  (check-equal! "exn 1: 0 after" 0 (get))
  (check-clean! "exn 1"))

;; mask [catch [unmask [raise]]]
(let ([in-h #f] [after-catch #f])
  (mask (lambda (s)
          (catch (lambda (s) (unmask (lambda (s) (prim:raise^ 'q))))
                 (lambda (e s) (set! in-h (get)) 'h))
          (set! after-catch (get))
          0))
  (check-equal! "exn 2: handler 2" 2 in-h)
  (check-equal! "exn 2: 2 after catch" 2 after-catch)
  (check-equal! "exn 2: 0 after mask" 0 (get))
  (check-clean! "exn 2"))

;; catch [mask [unmask [raise]]]
(let ([in-h #f])
  (catch (lambda (s) (mask (lambda (s) (unmask (lambda (s) (prim:raise^ 'q))))))
         (lambda (e s) (set! in-h (get)) 'h))
  (check-equal! "exn 3: handler 2" 2 in-h)
  (check-equal! "exn 3: 0 after" 0 (get))
  (check-clean! "exn 3"))

;; umask [catch [unmask [raise]]]
(let ([in-h #f] [after-catch #f])
  (umask (lambda (s)
           (catch (lambda (s) (unmask (lambda (s) (prim:raise^ 'q))))
                  (lambda (e s) (set! in-h (get)) 'h))
           (set! after-catch (get))
           0))
  (check-equal! "exn 4: handler 1" 1 in-h)
  (check-equal! "exn 4: 1 after catch" 1 after-catch)
  (check-equal! "exn 4: 0 after umask" 0 (get))
  (check-clean! "exn 4"))

;; catch [umask [raise]]
(let ([in-h #f])
  (catch (lambda (s) (umask (lambda (s) (prim:raise^ 'q))))
         (lambda (e s) (set! in-h (get)) 'h))
  (check-equal! "exn 5: handler 2" 2 in-h)
  (check-equal! "exn 5: 0 after" 0 (get))
  (check-clean! "exn 5"))

;; mask [catch [unmask [mask [raise]]]]
(let ([in-h #f] [after-catch #f])
  (mask (lambda (s)
          (catch (lambda (s) (unmask (lambda (s) (mask (lambda (s) (prim:raise^ 'q))))))
                 (lambda (e s) (set! in-h (get)) 'h))
          (set! after-catch (get))
          0))
  (check-equal! "exn 6: handler 2" 2 in-h)
  (check-equal! "exn 6: 2 after catch" 2 after-catch)
  (check-equal! "exn 6: 0 after mask" 0 (get))
  (check-clean! "exn 6"))

;; mask [catch [mask (old = new) [raise]]]
(let ([in-h #f] [after-catch #f])
  (mask (lambda (s)
          (catch (lambda (s) (mask (lambda (s) (prim:raise^ 'q))))
                 (lambda (e s) (set! in-h (get)) 'h))
          (set! after-catch (get))
          0))
  (check-equal! "exn 7: handler 2" 2 in-h)
  (check-equal! "exn 7: 2 after catch" 2 after-catch)
  (check-equal! "exn 7: 0 after mask" 0 (get))
  (check-clean! "exn 7"))

;; catch [catch [raise], the handler raises]
(let ([in-h #f])
  (catch (lambda (s)
           (catch (lambda (s) (prim:raise^ 'q))
                  (lambda (e s) (prim:raise^ 'r))))
         (lambda (e s) (set! in-h (get)) 'h))
  (check-equal! "exn 8: outer handler 2" 2 in-h)
  (check-equal! "exn 8: 0 after" 0 (get))
  (check-clean! "exn 8"))

;; A raise with no frame through a mask: the mask stays at new, and
;; reset-haskell-state! sets 0 (the tool rule).
(let ([c (raised (lambda () (mask (lambda (s) (prim:raise^ 'q)))))])
  (check! "no frame: a Scheme raise" (haskell-exception? c))
  (check-equal! "no frame: left at 2" 2 (get))
  (reset-haskell-state!)
  (check-equal! "no frame: reset gives 0" 0 (get))
  (reset!))

;;; Stack depth

;; The depth of the current continuation. The let keeps a frame under
;; the call/1cc: at a segment's base (after a split) a tail call/1cc
;; makes an empty segment, and Chez counts it as a frame. The fixnum?
;; test stops cp0 from making the let a tail call again.
(define (stack-depth)
  (let ([d (call/1cc (lambda (k) ((inspect/object k) 'depth)))])
    (if (fixnum? d) d (error 'stack-depth "not a fixnum" d))))

;; n calls to prim in tail position, then the depth at the bottom.
(define (tail-loop prim n)
  (let loop ([n n])
    (if (= n 0)
        (stack-depth)
        (prim (lambda (s) (loop (- n 1)))))))

;; Main's mask, and is main current?
(define (main-state) (list (thread-mask me) (eq? me (current-thread))))

;; Old = new pushes a mask frame too, as GHC (D302): the depth grows
;; with n. GHC's same-kind pop is not ported (spec §11). Both loops
;; start at mask 0 with main current. On a failure the label shows the
;; state before, between and after the loops.
(for-each
 (lambda (name+prim)
   (let* ([name (car name+prim)]
          [prim (cdr name+prim)]
          [label (string-append "grows: " name)]
          [s1 (main-state)]
          [d1 (tail-loop prim 1000)]
          [s2 (main-state)]
          [d2 (tail-loop prim 100000)]
          [s3 (main-state)])
     (check-equal! (string-append label ": mask 0, main current before each loop")
                   '((0 #t) (0 #t)) (list s1 s2))
     (check! (if (< d1 d2)
                 label
                 (format "~a: depths ~a and ~a, (mask main-current?) ~a"
                         label d1 d2 (list s1 s2 s3)))
             (< d1 d2))
     (check-clean! label)))
 (list (cons "mask" mask) (cons "umask" umask) (cons "unmask" unmask)))

;; Alternating mask and unmask: each call restores, so the stack
;; grows (GHC pops frames here, we don't). It must still work deep.
(let ([d (let loop ([n 10000])
           (if (= n 0)
               (stack-depth)
               (mask (lambda (s) (unmask (lambda (s) (loop (- n 1))))))))])
  (printf "mask/unmask alternation: depth ~a for 10000\n" d)
  (check-clean! "alternation"))

;; A raise at the bottom of a deep tail loop: caught outside.
(let ([in-h #f])
  (check-equal! "deep tail raise: caught" 'q
                (catch (lambda (s)
                         (let loop ([n 100000])
                           (if (= n 0)
                               (prim:raise^ 'q)
                               (mask (lambda (s) (loop (- n 1)))))))
                       (lambda (e s) (set! in-h (get)) e)))
  (check-equal! "deep tail raise: handler 2" 2 in-h)
  (check-clean! "deep tail raise"))
