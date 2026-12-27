;;; Tests for (vhc runtime cont): newPromptTag#, prompt#, control0#,
;;; the metacontinuation, and the landings that cut it (D300). An rt-
;;; test: make test runs it against both variants.
;;;
;;; Most cases are spike S10 part 2's (spikes/s10-cont/cases.ss, the
;;; fixed mode and, for case 5, the mask-frames mode), with the same
;;; expected values. Case 5's are GHC's own outputs
;;; (spikes/s10-cont/ghc/expected/). Case 7 (a restart with frames
;;; inside the thunk) is in rt-stm-async.ss (D303). The records and
;;; list helpers are tested in rt-thread.ss.
;;;
;;; As rt-resume.ss: Haskell-ish code runs in forked threads, main
;;; only forks, waits (bounded) and checks. No guard or dynamic-wind
;;; sits between a prompt# and its control0#: the winders would run at
;;; each jump.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime sched)
        (vhc runtime async)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime mvar)
        (vhc runtime stm)
        (vhc runtime thunk)
        (vhc runtime thread)
        (vhc runtime cont)
        (only (vhc runtime apply) apply1 apply2)
        (only (vhc runtime prims) prims-variant current-stack-words))

;;; Chez errors in forked threads

;; As text, newest first.
(define child-errors '())

(define old-handler (base-exception-handler))

(define old-quantum (scheduler-quantum))

(define (text-of c)
  (call-with-string-output-port
   (lambda (p) (if (condition? c) (display-condition c p) (write c p)))))

;; A Chez error in a forked thread is recorded and ends the thread.
;; Inside a prompt# body there is no Chez handler of the caller: the
;; error comes here too.
(define (report c)
  (let ([t (current-thread)])
    (if (and t (not (main-thread? t)))
        (begin
          (disable-interrupts)
          (set! child-errors (cons (text-of c) child-errors))
          (enable-interrupts)
          (thread-exit! status-died))
        (old-handler c))))

(base-exception-handler (lambda (c) (handle-uncaught! c report)))

(define (has-text? s sub)
  (let ([n (string-length s)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring s i (+ i m)) sub) #t]
        [else (loop (+ i 1))]))))

;; Takes the errors that contain text out of the list. Gives how many.
(define (take-errors! text)
  (let-values ([(hit rest) (partition (lambda (e) (has-text? e text)) child-errors)])
    (set! child-errors rest)
    (length hit)))

(set-long-quantum!)

;;; Helpers

(define (spawn f) (prim:fork^ (act f)))

(define (hcatch io h) (prim:catch^ (lambda (s) (io)) (lambda (e s) (h e))))

(define (mask2 io) (prim:maskAsyncExceptions^ (lambda (s) (io))))

(define (unmask io) (prim:unmaskAsyncExceptions^ (lambda (s) (io))))

(define (mask1 io) (prim:maskUninterruptible^ (lambda (s) (io))))

(define (get-mask) (prim:getMaskingState^))

(define (mk body) (make-thunk1 (lambda (t fv1) (body)) 0))

(define (ev x) (whnf x))

(define (new-tag) (prim:newPromptTag^))

(define (prompt tag io) (prim:prompt^ tag (lambda (s) (io))))

;; f gets k. f's own arity is 2 (k, then State#).
(define (control0 tag f) (prim:control0^ tag (lambda (k s) (f k))))

;; k io: k's arity is 2 (the action, then State#).
(define (resume k io) (apply2 k (lambda (s) (io)) 0))

(define (atomically io) (prim:atomically^ (lambda (s) (io))))

(define (kill t e) (prim:killThread^ t e))

(define (cur) (current-thread))

(define (kill-self e) (kill (cur) e))

(define (metacont) (thread-metacont (current-thread)))

(define (handlers) (thread-handlers (current-thread)))

;; d non-tail frames, then (f).
(define (deep d f) (if (= d 0) (f) (+ 1 (deep (- d 1) f))))

;; Yields until (pred), at most 20000 times. #f if it never held.
(define (wait-until pred)
  (let loop ([n 0])
    (cond
      [(pred) #t]
      [(= n 20000) #f]
      [else (prim:yield^) (loop (+ n 1))])))

(define (status-is? t s) (lambda () (= (thread-status t) s)))

;; The counts of tick!, the values of note!, the log of out!. Each in a
;; window: a switch must not cut a hashtable op.
(define counts (make-eq-hashtable))
(define seen (make-eq-hashtable))
(define prints '())

(define (tick! s)
  (disable-interrupts)
  (hashtable-update! counts s (lambda (n) (+ n 1)) 0)
  (enable-interrupts))

(define (count-of s) (hashtable-ref counts s 0))

(define (note! k v)
  (disable-interrupts)
  (hashtable-set! seen k v)
  (enable-interrupts))

(define (seen-of k) (hashtable-ref seen k 'none))

(define (out! v)
  (disable-interrupts)
  (set! prints (cons v prints))
  (enable-interrupts))

(define (printed) (reverse prints))

(define (fresh!)
  (hashtable-clear! counts)
  (hashtable-clear! seen)
  (set! prints '()))

;; Runs (f) in a forked thread, waits. Gives its value, or 'none.
(define (in-thread f)
  (note! 'in-thread 'none)
  (spawn (lambda () (note! 'in-thread (f))))
  (join!)
  (seen-of 'in-thread))

;; Every child done, main clean (no frame, head, mask, trec,
;; metacont), interrupts on.
(define (clean! label)
  (check! (string-append label ": join") (join!))
  (check! (string-append label ": interrupts on") (interrupts-on?))
  (check-equal! (string-append label ": no prompt frame") '() (thread-metacont me))
  (check-clean! label))

;; One fork first: in the portable pass the first fork takes the base
;; continuation of every thread (rt-sched.ss's header).
(check! "first fork: join" (begin (spawn void) (join!)))

;;; A. Exports, tags

(check-equal! "cont's exports" '(prim:control0^ prim:newPromptTag^ prim:prompt^)
              (sort-symbols (environment-symbols (environment '(vhc runtime cont)))))

(let* ([a (new-tag)] [b (new-tag)])
  (check! "newPromptTag#: prompt tags" (and (prompt-tag? a) (prompt-tag? b)))
  (check! "newPromptTag#: fresh each call" (not (eq? a b)))
  (check! "newPromptTag#: ids from 1, up" (< 0 (prompt-tag-id a) (prompt-tag-id b))))

;;; B. Case 1: the empty continuation

(fresh!)
(check-equal! "1: the body's value, metacont back to empty" '(5 0)
              (in-thread (lambda ()
                           (let ([v (prompt (new-tag) (lambda () 5))])
                             (list v (length (metacont)))))))

;; A frame pushed by hand in the body: the body's exit takes it, not
;; the prompt's own.
(define (run-exit-through-top)
  (let* ([tag (new-tag)]
         [t (cur)]
         [v (call/cc
             (lambda (c)
               (prompt tag
                       (lambda ()
                         (disable-interrupts)
                         (push-prompt-frame!
                          t (make-prompt-frame (new-tag) c (update-list-head)
                                               (length (handlers))
                                               (+ 1 (metacont-depth t)) 0 #f))
                         (enable-interrupts)
                         7))
               'lexical))]
         [left (metacont)])
    (thread-metacont-set! t '())
    (list v (length left)
          (and (pair? left) (eq? (prompt-frame-tag (car left)) tag)))))

(check-equal! "1: the exit goes through the top frame" '(7 1 #t)
              (in-thread run-exit-through-top))

;; The top frame's head is not the body's: a Chez error, not a jump.
(let ([before (length child-errors)])
  (in-thread
   (lambda ()
     (prompt (new-tag)
             (lambda ()
               (let ([t (cur)])
                 (disable-interrupts)
                 (push-prompt-frame! t (make-prompt-frame (new-tag) values 'other 0
                                                          (+ 1 (metacont-depth t)) 0 #f))
                 (enable-interrupts)
                 7)))))
  (check-equal! "1: another head at the exit is a Chez error" 1
                (take-errors! "the top prompt frame is not this body's"))
  (check-equal! "1: no other error" before (length child-errors)))

;; Case 8: -K's walk inside a body sees only the body (internal).
(if (eq? prims-variant 'internal)
    (let ([r (in-thread
              (lambda ()
                (let* ([tag (new-tag)] [in #f] [out #f]
                       [walk-in (lambda () (set! in (current-stack-words)) 0)]
                       [walk-out (lambda () (set! out (current-stack-words)) 0)])
                  (deep 20000
                        (lambda ()
                          (deep 20000 walk-out)
                          (prompt tag (lambda () (deep 20000 walk-in)))))
                  (list in out))))])
      (check! "8: the walk in a body < 0.6 x outside"
              (and (pair? r) (< (car r) (* 0.6 (cadr r))))))
    (check-equal! "8: no walk in the portable variant" #f (current-stack-words)))
(clean! "case 1")

;;; C. Case 2: ContIO's shapes

(define (shift tag f)
  (control0 tag
            (lambda (k)
              (let ([k2 (lambda (io) (prompt tag (lambda () (resume k io))))])
                (prompt tag (lambda () (f k2)))))))

;; cont_nondet_handler, in Scheme.
(define (handle-nondet f)
  (let ([tag (new-tag)])
    (prompt tag (lambda () (list (f tag))))))

(define (send-choice tag)
  (control0 tag
            (lambda (k)
              (let ([k2 (lambda (b) (prompt tag (lambda () (resume k (lambda () b)))))])
                (let* ([a (k2 #t)] [b (k2 #f)])
                  (append a b))))))

(define (amb tag a b) (if (send-choice tag) a b))

(define (build-big tag n)
  (if (<= n 0)
      (control0 tag (lambda (k) (cons 'yield k)))
      (let ([m (build-big tag (- n 1))])
        (+ m n))))

(fresh!)
(define (run-simple-shift)
  (let* ([tag (new-tag)]
         [v (prompt tag
                    (lambda ()
                      (let ([n (shift tag
                                      (lambda (k)
                                        (let* ([a (k (lambda () 2))]
                                               [b (k (lambda () 3))])
                                          (append a b))))])
                        (list n))))])
    (list v (length (metacont)))))

(check-equal! "2: simple-shift" '((2 3) 0) (in-thread run-simple-shift))

;; The four pairs of cont_nondet_handler.
(define nondet-pairs
  '(((1 . a) (2 . a)) ((1 . a) (2 . b)) ((1 . b) (2 . a)) ((1 . b) (2 . b))))

(define (run-nondet)
  (let ([v (handle-nondet
            (lambda (tag1)
              (handle-nondet
               (lambda (tag2)
                 (let* ([x (amb tag2 1 2)] [y (amb tag1 'a 'b)])
                   (cons x y))))))])
    (list v (length (metacont)))))

(check-equal! "2: nondet" (list nondet-pairs 0) (in-thread run-nondet))

(define (run-region-6000)
  (let* ([tag (new-tag)]
         [y (prompt tag (lambda () (cons 'done (build-big tag 6000))))])
    (if (eq? (car y) 'yield)
        (let* ([k (cdr y)]
               [v (resume k (lambda () (cdr (resume k (lambda () 0)))))])
          (list v (length (metacont))))
        (list 'no-yield y))))

(check-equal! "2: a region of 6000 frames, resumed twice" '((done . 36006000) 0)
              (in-thread run-region-6000))

(define (run-k-after-prompt)
  (let* ([tag (new-tag)]
         [saved-k #f]
         [v (prompt tag
                    (lambda ()
                      (+ 1 (control0 tag (lambda (k) (set! saved-k k) 'aborted)))))]
         [mc (length (metacont))]
         [w (resume saved-k (lambda () 41))])
    (list v mc w (length (metacont)))))

(check-equal! "2: k after its prompt returned" '(aborted 0 42 0)
              (in-thread run-k-after-prompt))

;; Two live resumes of one k, nested, a catch frame in the region: the
;; inner one raises. The copies are not shared (D299 (4)).
(define (run-nested-resumes)
  (let* ([tag (new-tag)]
         [y (prompt tag
                    (lambda ()
                      (hcatch (lambda () (+ 1 (control0 tag (lambda (k) (cons 'k k)))))
                              (lambda (e) (list 'h e)))))]
         [k (cdr y)]
         [v (resume k (lambda ()
                        (let ([w (resume k (lambda () (prim:raiseIO^ 'x)))])
                          (out! (list 'inner w (length (handlers))))
                          10)))])
    (list v (length (handlers)) (length (metacont)) (printed))))

(check-equal! "2: nested resumes share no frame" '(11 0 0 ((inner (h x) 1)))
              (in-thread run-nested-resumes))

;; Resumed inside another prompt's body (deeper than at the capture);
;; a raise in the region, caught there.
(define (run-resumed-deeper)
  (let* ([tag (new-tag)] [tagx (new-tag)]
         [y (prompt tag
                    (lambda ()
                      (hcatch (lambda ()
                                (control0 tag (lambda (k) (cons 'k k)))
                                (prim:raiseIO^ 'x))
                              (lambda (e) (list 'h e (length (metacont)))))))]
         [k (cdr y)]
         [v (prompt tagx
                    (lambda ()
                      (let ([w (resume k (lambda () 0))])
                        (list w (length (metacont))))))])
    (list v (length (handlers)) (length (metacont)))))

(check-equal! "2: resumed deeper" '(((h x 2) 1) 0 0) (in-thread run-resumed-deeper))

;; control0# inside a resumed region, to a prompt pushed outside the
;; resume: the end-of-region frame is copied into the new region, and
;; its exit goes back into the first resumer: 10 * (1 + 5).
(define (run-capture-through-region)
  (let* ([tagb (new-tag)] [taga (new-tag)]
         [k1 (prompt tagb (lambda () (+ 1 (control0 tagb (lambda (k) k)))))]
         [v (prompt taga
                    (lambda ()
                      (* 10 (resume k1
                                    (lambda ()
                                      (control0 taga
                                                (lambda (k2)
                                                  (resume k2 (lambda () 5)))))))))])
    (list v (length (metacont)))))

(check-equal! "2: a capture through a resumed region" '(60 0)
              (in-thread run-capture-through-region))

;; k captured in A, applied in B: B's lists are clean after.
(fresh!)
(spawn (lambda ()
         (let ([tag (new-tag)])
           (let* ([capture (lambda () (+ 1 (control0 tag (lambda (k) (cons 'k k)))))]
                  [y (prompt tag
                             (lambda () (hcatch capture (lambda (e) (list 'h e)))))])
             (note! 'k (cdr y))))))
(check! "2: A ends" (join!))
(spawn (lambda ()
         (let* ([v1 (resume (seen-of 'k) (lambda () 41))]
                [v2 (resume (seen-of 'k) (lambda () (prim:raiseIO^ 'x)))])
           (note! 'b (list v1 v2 (length (handlers)) (length (metacont)))))))
(check-equal! "2: k from another thread" '(42 (h x) 0 0)
              (begin (join!) (seen-of 'b)))
(clean! "case 2")

;;; D. Case 3: capture failure

(define no-prompt-text
  "GHC.Internal.Exts.control0#: no matching prompt in the current continuation")

(fresh!)
(define (run-no-prompt)
  (let* ([tag (new-tag)]
         [v (hcatch (lambda () (control0 tag (lambda (k) 'no)))
                    (lambda (e) (list 'caught e (get-mask))))]
         [msg (guard (c [(message-condition? c) (condition-message c)])
                (control0 tag (lambda (k) 'no)))])
    (list v msg (length (metacont)) (length (handlers)) (get-mask))))

(check-equal! "3: no prompt"
              (list '(caught NoMatchingContinuationPrompt 2) no-prompt-text 0 0 0)
              (in-thread run-no-prompt))

(define (run-another-tag)
  (let* ([tag1 (new-tag)] [tag2 (new-tag)]
         [capture (lambda () (control0 tag2 (lambda (k) (resume k (lambda () 0)))))]
         [v (hcatch (lambda () (prompt tag1 capture))
                    (lambda (e) (list 'caught e)))])
    (list v (length (metacont)))))

(check-equal! "3: another tag" '((caught NoMatchingContinuationPrompt) 0)
              (in-thread run-another-tag))

;; A thunk under evaluation between: fails, and the thunk gets the
;; re-raise update.
(define (run-head-moved)
  (let* ([tag (new-tag)]
         [head (update-list-head)]
         [t (mk (lambda () (control0 tag (lambda (k) 'no))))]
         [v (prompt tag
                    (lambda ()
                      (let* ([a (hcatch (lambda () (ev t)) (lambda (e) (list 'caught e)))]
                             [b (hcatch (lambda () (ev t)) (lambda (e) (list 'again e)))])
                        (list a b 'done))))])
    (list v (eq? head (update-list-head)) (length (metacont)))))

(check-equal! "3: the head moved"
              '(((caught NoMatchingContinuationPrompt)
                 (again NoMatchingContinuationPrompt)
                 done)
                #t 0)
              (in-thread run-head-moved))

(define (run-atomically-between)
  (let* ([tag (new-tag)]
         [tv (prim:newTVar^ 0)]
         [v (prompt tag
                    (lambda ()
                      (hcatch (lambda ()
                                (atomically
                                 (lambda ()
                                   (prim:writeTVar^ tv 1)
                                   (control0 tag (lambda (k) 'no)))))
                              (lambda (e) (list 'caught e)))))])
    (list v (prim:readTVarIO^ tv) (length (metacont)))))

(check-equal! "3: atomically# between" '((caught NoMatchingContinuationPrompt) 0 0)
              (in-thread run-atomically-between))

(define (run-both-inside-one-transaction)
  (let* ([tag (new-tag)]
         [tv (prim:newTVar^ 0)]
         [v (atomically
             (lambda ()
               (prim:writeTVar^ tv 5)
               (prompt tag
                       (lambda ()
                         (+ 1 (control0 tag (lambda (k) (resume k (lambda () 10)))))))))])
    (list v (prim:readTVarIO^ tv) (length (metacont)))))

(check-equal! "3: both inside one transaction" '(11 5 0)
              (in-thread run-both-inside-one-transaction))

(define (run-catchstm-between)
  (let* ([tag (new-tag)]
         [v (atomically
             (lambda ()
               (prompt tag
                       (lambda ()
                         (prim:catchSTM^ (lambda (s) (control0 tag (lambda (k) 'no)))
                                         (lambda (e s) (list 'stm-caught e)))))))])
    (list v (length (metacont)))))

(check-equal! "3: catchSTM# between" '((stm-caught NoMatchingContinuationPrompt) 0)
              (in-thread run-catchstm-between))

;; A failure changes nothing: the same lists (eq?) and head after.
(define (run-failure-changes-nothing)
  (let ([tag1 (new-tag)] [tag2 (new-tag)])
    (prompt tag1
            (lambda ()
              (let* ([mc (metacont)]
                     [hs (handlers)]
                     [hd (update-list-head)]
                     [r (hcatch (lambda () (control0 tag2 (lambda (k) 'no)))
                                (lambda (e) e))])
                (list r (eq? mc (metacont)) (eq? hs (handlers))
                      (eq? hd (update-list-head))))))))

(check-equal! "3: a failure leaves everything as it was"
              '(NoMatchingContinuationPrompt #t #t #t)
              (in-thread run-failure-changes-nothing))
(clean! "case 3")

;;; E. Case 4: outers are call/cc

(fresh!)
(spawn (lambda ()
         (let* ([tag1 (new-tag)] [tag2 (new-tag)]
                [v (prompt tag1
                           (lambda ()
                             (let ([w (prompt tag2
                                              (lambda ()
                                                (+ 100 (control0 tag1
                                                                 (lambda (k)
                                                                   (note! 'k k)
                                                                   'aborted)))))])
                               (tick! 'inner-exits)
                               (+ w 1000))))])
           (note! 'v v)
           (note! 'r1 (resume (seen-of 'k) (lambda () 1)))
           (note! 'r2 (resume (seen-of 'k) (lambda () 2)))
           (note! 'mc (length (metacont))))))
(check! "4: join" (join!))
(check-equal! "4: two resumes through a copied prompt frame" '(aborted 1101 1102)
              (map seen-of '(v r1 r2)))
(check-equal! "4: no shot one-shot continuation" 0
              (take-errors! "attempt to invoke shot one-shot continuation"))
(check-equal! "4: the inner exit ran twice, metacont empty" '(2 0)
              (list (count-of 'inner-exits) (seen-of 'mc)))

;; A prompt frame copied into the region, resumed under mask_, then
;; control0# to the copy: its region, and the resumer's mask (no mask
;; frame in the region). GHC's copied_prompt.hs gives the same mask.
;; f sees one handler frame: the resumer's mask_ frame, under the
;; copy (D302).
(define (run-capture-to-copy)
  (let* ([tag1 (new-tag)] [tag2 (new-tag)] [ref #f]
         [y (prompt tag1
                    (lambda ()
                      (prompt tag2
                              (lambda ()
                                (hcatch
                                 (lambda ()
                                   (control0 tag1 (lambda (k) (set! ref k) 0))
                                   (control0
                                    tag2
                                    (lambda (k2)
                                      (list 'ab (get-mask) (length (handlers))))))
                                 (lambda (e) (list 'h e)))))))]
         [v (mask2 (lambda ()
                     (let ([w (resume ref (lambda () 0))])
                       (list w (get-mask)))))])
    (list y v (get-mask) (length (handlers)) (length (metacont)))))

(check-equal! "4: control0# to a copied prompt" '(0 ((ab 2 1) 2) 0 0 0)
              (in-thread run-capture-to-copy))
;; The resumer has one handler frame more than the capture had: the
;; copy's hdepth is re-based by it (dh). f, at the copy, still sees
;; the resumer's catch#, and a raise after is caught by it (review
;; probe P-dh).
(define (run-copy-handler-count)
  (let* ([tag1 (new-tag)] [tag2 (new-tag)] [ref #f]
         [inner (lambda ()
                  (control0 tag1 (lambda (k) (set! ref k) 0))
                  (control0 tag2
                            (lambda (k2) (list 'ab (length (handlers))))))]
         [y (prompt tag1 (lambda () (prompt tag2 inner)))]
         [v (hcatch (lambda ()
                      (let ([w (resume ref (lambda () 0))])
                        (list w (hcatch (lambda () (prim:raiseIO^ 'boom))
                                        (lambda (e) (list 'h e))))))
                    (lambda (e) (list 'outer-caught e)))])
    (list y v (length (handlers)) (length (metacont)))))

(check-equal! "4: a copy's handler count is re-based"
              '(0 ((ab 1) (h boom)) 0 0) (in-thread run-copy-handler-count))

;; Two prompt frames above the matching one: the copies keep their
;; order. m's 5 goes through tag3's exit (* 2, in tag2's body), then
;; tag2's (+ 1000, in tag1's body): 1010. The wrong order gives 2010
;; (review probe P-order).
(define (run-copy-order)
  (let* ([tag1 (new-tag)] [tag2 (new-tag)] [tag3 (new-tag)] [ref #f]
         [capture (lambda ()
                    (control0 tag1 (lambda (k) (set! ref k) 'aborted)))]
         [y (prompt tag1
                    (lambda ()
                      (+ 1000
                         (prompt tag2
                                 (lambda () (* 2 (prompt tag3 capture)))))))]
         [r1 (resume ref (lambda () 5))]
         [r2 (resume ref (lambda () 5))])
    (list y r1 r2 (length (metacont)))))

(check-equal! "4: the copies keep their order" '(aborted 1010 1010 0)
              (in-thread run-copy-order))

;; The same, with control0# to the middle copy inside the region
;; (review probe P-order2).
(define (run-capture-to-middle-copy)
  (let* ([tag1 (new-tag)] [tag2 (new-tag)] [tag3 (new-tag)] [ref #f]
         [body3 (lambda ()
                  (control0 tag1 (lambda (k) (set! ref k) 'aborted))
                  (control0 tag2 (lambda (k2) (list 'ab))))]
         [y (prompt tag1
                    (lambda ()
                      (cons 1000
                            (prompt tag2
                                    (lambda () (* 2 (prompt tag3 body3)))))))]
         [r1 (resume ref (lambda () 5))])
    (list y r1 (length (metacont)))))

(check-equal! "4: control0# to the middle copy" '(aborted (1000 ab) 0)
              (in-thread run-capture-to-middle-copy))
(clean! "case 4")

;;; F. k and f as function values

(fresh!)
(define (run-k-arity)
  (let ([tag (new-tag)])
    (procedure-arity-mask
     (prompt tag (lambda () (control0 tag (lambda (k) k)))))))

(check-equal! "k: arity 2" 4 (in-thread run-k-arity))

(define (run-k-pap)
  (let* ([tag (new-tag)]
         [k (prompt tag (lambda () (+ 1 (control0 tag (lambda (k) k)))))]
         [io (lambda (s) 41)])
    (list (apply2 k io 0) (apply1 (apply1 k io) 0) (length (metacont)))))

(check-equal! "k: a PAP and an exact call give the same" '(42 42 0)
              (in-thread run-k-pap))

(define (run-f-arity-1)
  (let* ([tag (new-tag)]
         [v (prompt tag
                    (lambda ()
                      (* 2 (prim:control0^ tag
                                           (lambda (k)
                                             (lambda (s) (resume k (lambda () 4))))))))])
    (list v (length (metacont)))))

(check-equal! "f: arity 1 giving an IO action works too" '(8 0)
              (in-thread run-f-arity-1))

(define (run-f-thunk-raises)
  (let* ([tag (new-tag)]
         [v (hcatch (lambda ()
                      (prompt tag
                              (lambda ()
                                (prim:control0^ tag (mk (lambda () (prim:raise^ 'fr)))))))
                    (lambda (e) (list 'caught e)))])
    (list v (length (metacont)))))

(check-equal! "f: a thunk that raises, caught outside the prompt" '((caught fr) 0)
              (in-thread run-f-thunk-raises))

(define (run-io-thunk-raises)
  (let* ([tag (new-tag)]
         [v (hcatch (lambda ()
                      (prim:prompt^ tag (mk (lambda () (prim:raise^ 'io)))))
                    (lambda (e) (list 'caught e)))])
    (list v (length (metacont)))))

(check-equal! "io: a thunk that raises, caught outside the prompt" '((caught io) 0)
              (in-thread run-io-thunk-raises))
(clean! "function values")

;;; G. Rule 1: at capture the mask becomes the prompt's

(fresh!)
(define (run-rule-1-at-0)
  (let ([tag (new-tag)])
    (list (prompt tag
                  (lambda ()
                    (mask2 (lambda () (control0 tag (lambda (k) (get-mask)))))))
          (get-mask))))

(check-equal! "rule 1: prompt at 0, mask_ inside: f sees 0" '(0 0)
              (in-thread run-rule-1-at-0))

(define (run-rule-1-under-mask)
  (let ([tag (new-tag)])
    (list (mask2 (lambda ()
                   (prompt tag
                           (lambda ()
                             (unmask (lambda ()
                                       (control0 tag (lambda (k) (get-mask)))))))))
          (get-mask))))

(check-equal! "rule 1: prompt under mask_, unmask inside: f sees 2" '(2 0)
              (in-thread run-rule-1-under-mask))

;; A kill pending inside mask_ when control0# drops the mask to 0: it
;; is delivered in outer, before f runs. The handler, entered at 0,
;; runs under a mask frame (D302): one frame.
(define (run-rule-1-delivery)
  (let* ([tag (new-tag)]
         [body (lambda ()
                 (mask2 (lambda ()
                          (queue-throwto! (cur) #f 'kill "kill")
                          (control0 tag (lambda (k) (note! 'f-ran #t) 0)))))])
    (hcatch (lambda () (prompt tag body))
            (lambda (e) (list 'caught e (length (metacont)) (length (handlers)))))))

(let* ([r (in-thread run-rule-1-delivery)]
       [f-ran (seen-of 'f-ran)])
  (check-equal! "rule 1: a pending kill is delivered at the capture"
                '((caught kill 0 1) none)
                (list r f-ran)))
(clean! "rule 1")

;;; G2. Case 5: the mask rules 2 and 3, with mask frames (D302)

;; The rows are GHC's programs in spikes/s10-cont/ghc/, with GHC's
;; outputs (ghc/expected/), but nogrow.

(fresh!)
(in-thread
 (lambda ()
   (let ([tag (new-tag)])
     (mask1
      (lambda ()
        (prompt tag
                (lambda ()
                  (unmask
                   (lambda ()
                     (mask2
                      (lambda ()
                        (control0 tag
                                  (lambda (k)
                                    (out! (get-mask))
                                    (unmask
                                     (lambda ()
                                       (resume k (lambda () (out! (get-mask))))
                                       (out! (get-mask)))))))))))))))))
(check-equal! "5: cont_exn_masking" '(1 2 0) (printed))

(fresh!)
(in-thread
 (lambda ()
   (let ([tag (new-tag)] [ref #f])
     (mask2 (lambda ()
              (prompt tag
                      (lambda ()
                        (hcatch (lambda () (control0 tag (lambda (k) (set! ref k) 0)))
                                (lambda (e) (out! (get-mask))))))))
     (let ([exec (lambda ()
                   (resume ref (lambda () (out! (get-mask)) (prim:raiseIO^ 'E)))
                   (out! (get-mask)))])
       (out! 'b1) (exec)
       (out! 'b2) (mask2 exec)
       (out! 'b3) (mask1 exec)))))
(check-equal! "5: T23513" '(b1 0 2 0 b2 2 2 2 b3 1 1 1) (printed))

;; The print between the outermost mask frame and the prompt runs at
;; the resumer's mask.
(fresh!)
(in-thread
 (lambda ()
   (let ([tag (new-tag)] [ref #f])
     (prompt tag
             (lambda ()
               (mask2 (lambda ()
                        (control0 tag (lambda (k) (set! ref k) 0))
                        (out! (get-mask))))
               (out! (get-mask))))
     (resume ref (lambda () 0))
     (mask1 (lambda () (resume ref (lambda () 0)))))))
(check-equal! "5: mask_between" '(2 0 2 1) (printed))

;; mask_ then uninterruptibleMask_ in a catch#, resumed with pure ()
;; and with a throw, at 0, 2 and 1.
(fresh!)
(in-thread
 (lambda ()
   (let ([tag (new-tag)] [ref #f])
     (prompt tag
             (lambda ()
               (hcatch (lambda ()
                         (mask2 (lambda ()
                                  (mask1 (lambda ()
                                           (control0 tag (lambda (k) (set! ref k) 0))
                                           (out! (get-mask))))
                                  (out! (get-mask))))
                         (out! (get-mask)))
                       (lambda (e) (out! (list 'h (get-mask)))))
               (out! (get-mask))))
     (let ([run (lambda ()
                  (out! 'pure) (resume ref (lambda () 0))
                  (out! 'throw) (resume ref (lambda () (prim:raiseIO^ 'E))))])
       (out! 'r0) (run)
       (out! 'r2) (mask2 run)
       (out! 'r1) (mask1 run)))))
(check-equal! "5: mask_two_catch"
              '(r0 pure 1 2 0 0 throw (h 2) 0
                r2 pure 1 2 2 2 throw (h 2) 2
                r1 pure 1 2 1 1 throw (h 1) 1)
              (printed))

;; control0# inside a handler entered at mask 0: its mask-0 frame is
;; in the region (GHC's unmask frame under the handler).
(fresh!)
(in-thread
 (lambda ()
   (let ([tag (new-tag)] [ref #f])
     (prompt tag
             (lambda ()
               (hcatch (lambda () (prim:raiseIO^ 'E))
                       (lambda (e)
                         (out! (list 'h-before (get-mask)))
                         (control0 tag (lambda (k) (set! ref k) 0))
                         (out! (list 'h-after (get-mask)))))
               (out! (list 'after-catch (get-mask)))))
     (out! (list 'after-abort (get-mask)))
     (out! 'r0)
     (resume ref (lambda () 0))
     (out! 'r2)
     (mask2 (lambda ()
              (resume ref (lambda () 0))
              (out! (list 'resumer-after (get-mask))))))))
(check-equal! "5: handler_cap"
              '((h-before 2) (after-abort 0) r0 (h-after 2) (after-catch 0)
                r2 (h-after 2) (after-catch 2) (resumer-after 2))
              (printed))

;; A mask primop at the mask it sets pushes a frame too.
(fresh!)
(in-thread
 (lambda ()
   (let ([tag (new-tag)] [ref #f])
     (mask2 (lambda ()
              (prompt tag
                      (lambda ()
                        (mask2 (lambda ()
                                 (control0 tag (lambda (k) (set! ref k) 0))
                                 (out! (list 'in-restore (get-mask)))))
                        (out! (list 'in-mask (get-mask)))))))
     (out! (list 'after-abort (get-mask)))
     (resume ref (lambda () 0))
     (out! (list 'after (get-mask))))))
(check-equal! "5: same_mask" '((after-abort 0) (in-restore 2) (in-mask 0) (after 0))
              (printed))

;; A known difference (spec §11): GHC's mask# at 0 pops the unmask
;; frame on top instead of pushing, so unmask (block X) leaves no frame
;; in the region and X resumes at the resumer's mask. GHC prints (x 0)
;; on the first resume. VHC keeps both frames, so rule 2 gives (x 2).
(fresh!)
(in-thread
 (lambda ()
   (let ([tag (new-tag)] [ref #f])
     (mask2 (lambda ()
              (prompt tag
                      (lambda ()
                        (unmask (lambda ()
                                  (mask2 (lambda ()
                                           (control0 tag (lambda (k) (set! ref k) 0))
                                           (out! (list 'x (get-mask)))))))))))
     (out! (list 'after-abort (get-mask)))
     (resume ref (lambda () 0))
     (out! (list 'after (get-mask)))
     (mask2 (lambda () (resume ref (lambda () 0)) (out! (list 'after2 (get-mask))))))))
(check-equal! "5: nogrow (known difference)"
              '((after-abort 0) (x 2) (after 0) (x 2) (after2 2))
              (printed))

;; A prompt pushed inside the region's outermost mask frame, then
;; control0# to its copy: the copy keeps its own mask.
(fresh!)
(in-thread
 (lambda ()
   (let ([tag1 (new-tag)] [tag2 (new-tag)] [ref #f])
     (prompt tag1
             (lambda ()
               (mask2 (lambda ()
                        (prompt tag2
                                (lambda ()
                                  (control0 tag1 (lambda (k) (set! ref k) 0))
                                  (control0 tag2
                                            (lambda (k2)
                                              (out! (list 'ab (get-mask)))
                                              0))))))))
     (resume ref (lambda () 0)))))
(check-equal! "5: prompt-above-mask" '((ab 2)) (printed))

;; Rule 2 drops the mask to 0 at a resume (the region was captured at
;; 0 under mask frames): a kill pending in the masked resumer is
;; delivered there, before m runs.
(fresh!)
(let* ([ref #f]
       [phase 'start]
       [a (spawn
           (lambda ()
             (let ([tag (new-tag)])
               (prompt tag
                       (lambda ()
                         (mask2 (lambda ()
                                  (unmask (lambda ()
                                            (control0 tag (lambda (k) (set! ref k) 0))))))
                         0))
               (hcatch
                (lambda ()
                  (mask2 (lambda ()
                           (note! 'ready #t)
                           (wait-until (lambda () (pair? (thread-pending (cur)))))
                           (set! phase 'at-resume)
                           (resume ref (lambda () (set! phase 'in-m) 0)))))
                (lambda (e) (note! 'delivered-at phase))))))])
  (check! "5: deliver-at-resume: A ready"
          (wait-until (lambda () (eq? (seen-of 'ready) #t))))
  (kill a 'kill)
  (check! "5: deliver-at-resume: join" (join!))
  (check-equal! "5: deliver-at-resume" 'at-resume (seen-of 'delivered-at)))

;; mask_between with a kill pending while the resumer is masked: the
;; region's mask frame goes back to the resumer's 2 (rule 3), so the
;; kill waits for the resumer's own unmask.
(fresh!)
(let* ([ref #f]
       [phase 'start]
       [a (spawn
           (lambda ()
             (let ([tag (new-tag)])
               (prompt tag
                       (lambda ()
                         (mask2 (lambda () (control0 tag (lambda (k) (set! ref k) 0))))
                         0))
               (hcatch
                (lambda ()
                  (mask2 (lambda ()
                           (note! 'ready #t)
                           (wait-until (lambda () (pair? (thread-pending (cur)))))
                           (set! phase 'inside-region)
                           (resume ref (lambda () 0))
                           (set! phase 'after-unmask)))
                  (note! 'end 'not-killed))
                (lambda (e) (note! 'delivered-at (list phase e)))))))])
  (check! "5: mask_between delivery: A ready"
          (wait-until (lambda () (eq? (seen-of 'ready) #t))))
  (kill a 'kill)
  (check! "5: mask_between delivery: join" (join!))
  (check-equal! "5: mask_between delivery" '(after-unmask kill) (seen-of 'delivered-at)))

;; A catch# in the region, its copy at the resumer's mask 0 (rule 3):
;; its handler re-raises past its mask-0 frame to the resumer.
(define (run-region-catch-reraise)
  (let* ([tag (new-tag)] [ref #f])
    (prompt tag
            (lambda ()
              (hcatch (lambda () (control0 tag (lambda (k) (set! ref k) 0)))
                      (lambda (e) (prim:raiseIO^ (list 're e))))))
    (let ([v (hcatch (lambda () (resume ref (lambda () (prim:raiseIO^ 'E))))
                     (lambda (e) e))])
      (list v (length (handlers)) (length (metacont))))))

(fresh!)
(check-equal! "5: a region catch# re-raises to the resumer" '((re E) 0 0)
              (in-thread run-region-catch-reraise))

;; The same region, the handler returns with a kill queued: the pop of
;; its mask-0 frame delivers it to the resumer's catch#.
(define (run-region-catch-unmask)
  (let* ([tag (new-tag)] [ref #f])
    (prompt tag
            (lambda ()
              (hcatch (lambda () (control0 tag (lambda (k) (set! ref k) 0)))
                      (lambda (e)
                        (out! (list 'h (get-mask)))
                        (queue-throwto! (cur) #f 'late "late")
                        'h))))
    (let ([v (hcatch (lambda () (resume ref (lambda () (prim:raiseIO^ 'E))))
                     (lambda (e) e))])
      (list v (length (handlers)) (length (metacont))))))

(fresh!)
(check-equal! "5: a region catch# handler returns, its unmask delivers" '(late 0 0)
              (in-thread run-region-catch-unmask))
(check-equal! "5: ... the handler ran at 2" '((h 2)) (printed))

(define (run-mask-frame-on-list)
  (list (mask2 (lambda () (list (length (handlers)) (mask-frame? (car (handlers))))))
        (length (handlers))))

(check-equal! "5: a mask frame is on the list inside mask_" '((1 #t) 0)
              (in-thread run-mask-frame-on-list))
(clean! "case 5")

;;; H. Landings, depths, the restart

(fresh!)
(define (run-raise-inside-body)
  (prompt (new-tag)
          (lambda ()
            (let* ([mc (metacont)]
                   [r (hcatch (lambda () (prim:raiseIO^ 'x)) (lambda (e) e))])
              (list r (eq? mc (metacont)))))))

(check-equal! "landing: a raise caught inside the body keeps the frame" '(x #t)
              (in-thread run-raise-inside-body))

(define (run-raise-out-of-body)
  (let ([v (hcatch (lambda ()
                     (prompt (new-tag)
                             (lambda () (prim:raiseIO^ 'x) (tick! 'exit-ran) 0)))
                   (lambda (e) (list 'caught e)))])
    (list v (length (metacont)) (count-of 'exit-ran))))

(check-equal! "landing: a raise out of the body, caught outside" '((caught x) 0 0)
              (in-thread run-raise-out-of-body))

(define (run-catch-between-prompts)
  (prompt (new-tag)
          (lambda ()
            (hcatch (lambda () (prompt (new-tag) (lambda () (prim:raiseIO^ 'x))))
                    (lambda (e) (length (metacont)))))))

(check-equal! "landing: a catch between two prompts cuts to 1" 1
              (in-thread run-catch-between-prompts))

;; The region holds a prompt frame above the matching one, so a
;; resume pushes an end-of-region frame and a copy. A raise out of it
;; is caught by the resumer: both go, the resumer's frames stay.
(define (run-raise-out-of-region)
  (let* ([tag (new-tag)] [tag2 (new-tag)]
         [k (prompt tag
                    (lambda ()
                      (prompt tag2
                              (lambda () (+ 1 (control0 tag (lambda (k) k)))))))])
    (prompt (new-tag)
            (lambda ()
              (let* ([hs (handlers)]
                     [mc (metacont)]
                     [r (hcatch (lambda () (resume k (lambda () (prim:raiseIO^ 'out))))
                                (lambda (e) e))])
                (list r (eq? hs (handlers)) (eq? mc (metacont))
                      (length hs)))))))

(check-equal! "landing: a raise out of a resumed region" '(out #t #t 0)
              (in-thread run-raise-out-of-region))

(define (run-depths)
  (let ([top-depth (lambda () (handler-frame-depth (car (handlers))))])
    (list (prompt (new-tag) (lambda () (hcatch top-depth (lambda (e) 'no))))
          (prompt (new-tag)
                  (lambda ()
                    (prompt (new-tag) (lambda () (hcatch top-depth (lambda (e) 'no))))))
          (prompt (new-tag) (lambda () (atomically top-depth))))))

(check-equal! "depth: catch# in one body, in two, atomically# in one" '(1 2 1)
              (in-thread run-depths))

;; killThread# to a thread looping in a body under a catch# outside the
;; prompt. The handler runs under its mask-0 frame (D302).
(define (run-killed-in-body)
  (hcatch (lambda ()
            (prompt (new-tag)
                    (lambda ()
                      (note! 'in #t)
                      (let loop ([i 0])
                        (when (< i 1000000) (prim:yield^) (loop (+ i 1))))
                      'not-killed)))
          (lambda (e)
            (note! 'r (list e (length (metacont)) (length (handlers)))))))

(fresh!)
(let ([a (spawn run-killed-in-body)])
  (check! "kill: A in its body" (wait-until (lambda () (eq? (seen-of 'in) #t))))
  (kill a 'kill)
  (check! "kill: A ends" (join!))
  (check-equal! "kill: caught outside the prompt, the handler's mask frame"
                '(kill 0 1) (seen-of 'r)))

(define (run-retry-out-of-body)
  (let ([tag (new-tag)])
    (atomically
     (lambda ()
       (prim:catchRetry^ (lambda (s) (prompt tag (lambda () (prim:retry^))))
                         (lambda (s) (length (metacont))))))))

(check-equal! "retry#: out of a body to catchRetry#" 0
              (in-thread run-retry-out-of-body))

(define (run-retry-past-catchstm)
  (let ([v (atomically
            (lambda ()
              (prim:catchRetry^
               (lambda (s) (prim:catchSTM^ (lambda (s) (prim:retry^)) (lambda (e s) 'h)))
               (lambda (s) (list 'alt (length (handlers)))))))])
    (list v (length (handlers)))))

(check-equal! "retry#: past catchSTM#, the landing pops it too" '((alt 1) 0)
              (in-thread run-retry-past-catchstm))

;; The restart: run 1 pushes a prompt and yields in its body while a
;; child commits. Run 2's body must see one prompt frame, not two.
(fresh!)
(define (run-restart n)
  (let* ([tv (prim:newTVar^ 0)]
         [runs 0]
         [commit (lambda () (atomically (lambda () (prim:writeTVar^ tv 1))))]
         [v (atomically
             (lambda ()
               (set! runs (+ runs 1))
               (prompt (new-tag)
                       (lambda ()
                         (let ([x (prim:readTVar^ tv)])
                           (when (= runs 1)
                             (spawn commit)
                             (prim:yield^))
                           (list x (length (metacont))))))))])
    (list v runs (- (restart-count) n) (length (metacont)))))

(let ([n (restart-count)])
  (check-equal! "restart: run 2 sees one frame" '((1 1) 2 1 0)
                (in-thread (lambda () (run-restart n)))))

;; control0# inside a transaction (the prompt inside it too, C1)
;; that restarts. Run 2 resumes k inside the transaction; after the
;; commit k is resumed again, outside.
(fresh!)
(define (run-capture-restart n)
  (let* ([tv (prim:newTVar^ 0)] [tag (new-tag)] [runs 0] [ks '()]
         [commit (lambda () (atomically (lambda () (prim:writeTVar^ tv 1))))]
         [v (atomically
             (lambda ()
               (set! runs (+ runs 1))
               (let ([x (prim:readTVar^ tv)])
                 (when (= runs 1)
                   (note! 'f (prompt tag
                                     (lambda ()
                                       (+ 100 (control0 tag (lambda (k)
                                                              (set! ks (cons k ks))
                                                              'f))))))
                   (note! 'after-capture (list (length (metacont)) (length (handlers))))
                   (spawn commit)
                   (prim:yield^))
                 (let ([r (if (pair? ks)
                              (resume (car ks) (lambda () (prim:readTVar^ tv)))
                              'none)])
                   (list x r (length (metacont)) (length (handlers)))))))])
    (list v runs (- (restart-count) n)
          (resume (car ks) (lambda () 5))
          (length (metacont)) (length (handlers)))))

(let ([n (restart-count)])
  (check-equal! "restart: k from run 1, resumed in run 2 and after the commit"
                '((1 101 0 1) 2 1 105 0 0)
                (in-thread (lambda () (run-capture-restart n))))
  (check-equal! "restart: f's value, run 1's lists after the capture" '(f (0 1))
                (list (seen-of 'f) (seen-of 'after-capture)))
  (check-equal! "restart: k across it, no Chez error" '() child-errors))
(clean! "landings")

;;; I. Threads

;; Bodies preempted by the timer.
(fresh!)
(let* ([switches (lambda () (call-with-values timer-counts (lambda (e s) s)))]
       [before (switches)]
       [body (lambda (name)
               (spawn (lambda ()
                        (let ([v (prompt (new-tag)
                                         (lambda ()
                                           (let loop ([i 0] [acc 0])
                                             (if (fx< i 10000000)
                                                 (loop (fx+ i 1) (fx+ acc 1))
                                                 acc))))])
                          (note! name (list v (length (metacont))))))))])
  (set-scheduler-quantum! 100000)
  (body 'a)
  (body 'b)
  (check! "preempted: join" (join!))
  (set-long-quantum!)
  (check-equal! "preempted: both bodies right" '((10000000 0) (10000000 0))
                (map seen-of '(a b)))
  (check! "preempted: the timer switched" (> (switches) before)))

;; Two threads at quantum 0, each in its own body.
(fresh!)
(define (run-own-metacont)
  (let ([tag (new-tag)])
    (prompt tag
            (lambda ()
              (let loop ([i 0])
                (when (< i 200)
                  (prim:yield^)
                  (let ([mc (metacont)])
                    (unless (and (= 1 (length mc)) (eq? tag (prompt-frame-tag (car mc))))
                      (tick! 'bad)))
                  (tick! 'iter)
                  (loop (+ i 1))))))))

(let ([body (lambda () (spawn run-own-metacont))])
  (set-scheduler-quantum! 0)
  (body)
  (body)
  (check! "own metacont: join" (join!))
  (set-long-quantum!)
  (check-equal! "own metacont: each thread sees its own" '(400 0)
                (list (count-of 'iter) (count-of 'bad))))

;; thread-exit! in a body.
(fresh!)
(let ([a (spawn (lambda ()
                  (prompt (new-tag) (lambda () (thread-exit! status-finished)))))]
      [b (spawn (lambda () (note! 'b (prompt (new-tag) (lambda () 'b-done)))))])
  (check! "exit in a body: join" (join!))
  (check-equal! "exit in a body: finished, the other goes on"
                (list status-finished 'b-done)
                (list (thread-status a) (seen-of 'b))))

;; Case 6: a prompt# inside a thunk under evaluation, a kill caught
;; outside (spike S10 part 2's case 6). t2 kills itself inside prompt
;; tag1 inside t1; A catches outside prompt tag0. B forces t1: the
;; frozen run's prompt frame comes back on B as a copy (D302).
(fresh!)
(let* ([tag0 (new-tag)] [tag1 (new-tag)]
       [t2 (mk (lambda ()
                 (kill-self 'p)
                 ;; Here only in the resumer.
                 (note! 'b-mc-at-resume
                        (map (lambda (f) (eq? (prompt-frame-tag f) tag1)) (metacont)))
                 ;; The copy's depth is its place on B's metacont.
                 (note! 'b-mdepth (map prompt-frame-mdepth (metacont)))
                 ;; t2 is under evaluation between: control0# fails (the
                 ;; copy keeps its head, t1).
                 (note! 'b-control0
                        (hcatch (lambda () (control0 tag1 (lambda (k) 'captured)))
                                (lambda (e) (list 'caught e))))
                 (note! 'p0-on-b (exists (lambda (f) (eq? (prompt-frame-tag f) tag0))
                                         (metacont)))
                 10))]
       [t1 (mk (lambda ()
                 (let ([v (prompt tag1 (lambda () (ev t2)))])
                   (tick! 't1-post)
                   (+ v 1))))])
  (spawn (lambda ()
           (note! 'a-r (hcatch (lambda () (prompt tag0 (lambda () (ev t1))))
                               (lambda (e) (list 'caught e))))
           (note! 'a-mc (length (metacont)))))
  (check! "6: A ends" (join!))
  (let ([rec (thunk-code t1)])
    (check-equal! "6: A caught the kill, metacont 0 after" '((caught p) 0)
                  (map seen-of '(a-r a-mc)))
    (check-equal! "6: the record keeps the two prompt frames" 2
                  (and (frozen? rec) (length (frozen-metacont rec)))))
  (spawn (lambda ()
           (note! 'b-value (ev t1))
           (note! 'b-mc (length (metacont)))))
  (check! "6: B ends" (join!))
  (check-equal! "6: B's metacont at the resume: the copy of tag1" '(#t)
                (seen-of 'b-mc-at-resume))
  (check-equal! "6: tag0's frame never pushed on B" #f (seen-of 'p0-on-b))
  (check-equal! "6: the copy's depth" '(1) (seen-of 'b-mdepth))
  (check-equal! "6: control0# in B fails" '(caught NoMatchingContinuationPrompt)
                (seen-of 'b-control0))
  (check-equal! "6: B's value, metacont 0 after, t1's rest once" '(11 0 1)
                (list (seen-of 'b-value) (seen-of 'b-mc) (count-of 't1-post)))
  (check-equal! "6: no Chez error" '() child-errors))

;; T01's shape: B forces the thunk inside its own prompt. The body's
;; exit finds the copy, not B's frame: B's value 11 (no Chez error).
(fresh!)
(let ([t1 (mk (lambda ()
                (+ 1 (prompt (new-tag)
                             (lambda () (kill (cur) 'p) 10)))))])
  (spawn (lambda ()
           (note! 'a (hcatch (lambda () (ev t1)) (lambda (e) (list 'caught e))))))
  (check! "6 in B's prompt: A ends" (join!))
  (check-equal! "6 in B's prompt: A caught the kill" '(caught p) (seen-of 'a))
  (spawn (lambda () (note! 'b (prompt (new-tag) (lambda () (ev t1))))))
  (check! "6 in B's prompt: B ends" (join!))
  (check-equal! "6 in B's prompt: no Chez error, B's value 11" '(0 11)
                (list (take-errors! "the top prompt frame is not this body's")
                      (seen-of 'b))))

;; A kill inside a body, caught inside: the landing keeps the prompt.
(define (run-kill-caught-inside)
  (let ([v (prompt (new-tag)
                   (lambda ()
                     (hcatch (lambda () (kill-self 'k) 0)
                             (lambda (e) (list 'caught e (length (metacont)))))))])
    (list v (length (metacont)))))

(check-equal! "6: a kill inside a body, caught inside" '((caught k 1) 0)
              (in-thread run-kill-caught-inside))

;; Only an STM frame outside the prompt: the kill ends A, the
;; transaction is dropped.
(fresh!)
(let* ([tv (prim:newTVar^ 0)]
       [a (spawn (lambda ()
                   (atomically
                    (lambda ()
                      (prim:writeTVar^ tv 1)
                      (prompt (new-tag)
                              (lambda ()
                                (note! 'ready #t)
                                (wait-until (lambda () #f))
                                0))))))])
  (check! "6 STM only: A ready" (wait-until (lambda () (eq? (seen-of 'ready) #t))))
  (kill a 'kill)
  (check! "6 STM only: A died" (wait-until (status-is? a status-died)))
  (check! "6 STM only: join" (join!))
  (check-equal! "6 STM only: the TVar unchanged" 0 (prim:readTVarIO^ tv)))

;; A frozen run holding a resumed region: k resumed inside a thunk,
;; a kill inside the region caught outside the thunk. B forces the
;; thunk: the end-of-region frame comes back as a copy.
(fresh!)
(let* ([tag (new-tag)]
       [k (in-thread
           (lambda () (prompt tag (lambda () (+ 1 (control0 tag (lambda (k) k)))))))]
       [t (mk (lambda () (resume k (lambda () (kill-self 'q) 41))))])
  (spawn (lambda () (note! 'a (hcatch (lambda () (ev t)) (lambda (e) (list 'a e))))))
  (check! "frozen region: A ends" (join!))
  (check-equal! "frozen region: A caught" '(a q) (seen-of 'a))
  (let ([rec (thunk-code t)])
    (check! "frozen region: t is frozen" (frozen? rec))
    (check-equal! "frozen region: the record holds one end-of-region frame"
                  '(1 #t)
                  (list (length (frozen-metacont rec))
                        (and (pair? (frozen-metacont rec))
                             (end-of-region-frame? (car (frozen-metacont rec)))))))
  (spawn (lambda ()
           (note! 'b (list (ev t) (length (metacont)) (length (handlers)) (get-mask)))))
  (check! "frozen region: B ends" (join!))
  (check-equal! "frozen region: B gets the value, lists clean" '(42 0 0 0) (seen-of 'b))
  (check-equal! "frozen region: no Chez error" '() child-errors))

;; Rule 3 across threads, with a delivery: B resumes at mask 0 a
;; region captured at mask 2 (inside mask2). The region runs at 2
;; (rule 2); C's kill waits; the exit of the mask frame's copy goes
;; to B's 0 (rule 3) and delivers there, caught by B's catch#
;; outside the region.
(fresh!)
(let* ([tag (new-tag)]
       [k (in-thread
           (lambda ()
             (prompt tag
                     (lambda ()
                       (mask2 (lambda ()
                                (let ([v (control0 tag (lambda (k) k))])
                                  (note! 'inside-mask (get-mask))
                                  (wait-until
                                   (lambda ()
                                     (let ([c (seen-of 'c)])
                                       (and (haskell-thread? c)
                                            (= (thread-status c)
                                               status-blocked-on-msg-throw-to)))))
                                  v)))
                       (note! 'after-mask-frame (get-mask))
                       'after))))]
       [b (spawn (lambda ()
                   (note! 'b (list (hcatch (lambda () (resume k (lambda () 'm)))
                                           (lambda (e) (list 'caught e (get-mask))))
                                   (length (handlers)) (length (metacont))
                                   (get-mask)))))]
       [c (spawn (lambda ()
                   (wait-until (lambda () (eq? (seen-of 'inside-mask) 2)))
                   (kill b 'c)
                   (note! 'c-done #t)))])
  (note! 'c c)
  (check! "rule 3 exit: join" (join!))
  (check-equal! "rule 3 exit: B caught C's kill at the mask frame's exit"
                '((caught c 2) 0 0 0) (seen-of 'b))
  (check-equal! "rule 3 exit: inside at 2, the rest of the region never ran, C done"
                '(2 none #t)
                (list (seen-of 'inside-mask) (seen-of 'after-mask-frame)
                      (seen-of 'c-done)))
  (check-equal! "rule 3 exit: no Chez error" '() child-errors))
(clean! "threads")

;;; The push window (D300 (6))

;; A catch# inside a thunk. A queues a kill on itself and arms the
;; timer n ticks ahead: for some n the delivery lands just before the
;; push, inside catch#'s call/1cc (n 2 hit the bug before D300
;; (6)). The thunk is frozen there, and B resumes it: the push
;; must go on B's list, so io's raise in B lands in the inner catch#.
(define (window-run n)
  (let* ([a #f]
         [t (mk (lambda ()
                  (disable-interrupts)
                  (queue-throwto! (cur) #f 'kill "kill")
                  (set-timer n)
                  (enable-interrupts)
                  (hcatch (lambda ()
                            (if (eq? (cur) a)
                                (let loop ([i 0]) (when (< i 1000) (loop (+ i 1))))
                                (prim:raise^ 'boom))
                            'io-done)
                          (lambda (e) (list 'inner e)))))])
    (note! 'a-r 'none)
    (note! 'b-r 'none)
    (set! a (spawn (lambda ()
                     (note! 'a-r (hcatch (lambda () (ev t)) (lambda (e) (list 'outer e))))
                     (note! 'a-h (handlers)))))
    (join!)
    (spawn (lambda ()
             (note! 'b-r (hcatch (lambda () (ev t)) (lambda (e) (list 'outer e))))
             (note! 'b-h (handlers))))
    (join!)
    (map seen-of '(a-r b-r a-h b-h))))

(fresh!)
(let loop ([n 1] [bad '()] [frozen 0])
  (if (<= n 40)
      (let ([r (window-run n)])
        (loop (+ n 1)
              (if (or (member r '(((outer kill) (inner boom) () ())
                                  ((inner kill) (inner kill) () ())))
                      #f)
                  bad
                  (cons (cons n r) bad))
              (if (equal? (car r) '(outer kill)) (+ frozen 1) frozen)))
      (begin
        (check-equal! "push window: B's raise always lands in the inner catch#" '() bad)
        (check! "push window: some runs froze the thunk before the push" (> frozen 0)))))
(clean! "push window")

;;; J. The tool reset

(let ([f (make-prompt-frame (new-tag) values (update-list-head) 0 1 0 #f)])
  (disable-interrupts)
  (push-prompt-frame! me f)
  (enable-interrupts)
  (check-equal! "reset: a frame on main" 1 (length (thread-metacont me)))
  (reset!)
  (check-equal! "reset: main's metacont is empty" '() (thread-metacont me)))

(let* ([m (prim:newMVar^)]
       [b (spawn (lambda () (prompt (new-tag) (lambda () (prim:takeMVar^ m)))))])
  (check! "reset: B blocks in its body"
          (wait-until (status-is? b status-blocked-on-mvar)))
  (check-equal! "reset: B has a frame" 1 (length (thread-metacont b)))
  (reset!)
  (check-equal! "reset: B's metacont is empty (kill-stale!)" '() (thread-metacont b)))
(clean! "reset")

;;; K. The stress (D299 (5)): two threads at quantum 0, each looping
;;; prompt/control0/resume under catch#, a third killing them. The
;;; loop is masked; each iteration's work is unmasked inside catch#,
;;; so a kill lands there.

(fresh!)
(let* ([n 300]
       [worker
        (lambda (name)
          (spawn
           (lambda ()
             (hcatch
              (lambda ()
                (mask2
                 (lambda ()
                   (let ([hs (handlers)])
                     (let loop ([i 0])
                       (when (< i n)
                         (tick! 'iter)
                         (hcatch
                          (lambda ()
                            (unmask
                             (lambda ()
                               (let* ([tag (new-tag)]
                                      [again (lambda (k) (resume k (lambda () i)))]
                                      [v (prompt tag
                                                 (lambda () (+ 1 (control0 tag again))))])
                                 (unless (= v (+ i 1)) (tick! 'wrong))
                                 (tick! 'done)))))
                          (lambda (e) (tick! 'killed)))
                         (unless (and (eq? (handlers) hs) (null? (metacont)))
                           (tick! 'not-clean))
                         (loop (+ i 1)))))
                   (note! name #t))))
              ;; A kill pending at the mask's end.
              (lambda (e) (tick! 'late))))))]
       [a (worker 'a)]
       [b (worker 'b)]
       [done? (lambda (t) (memv (thread-status t) (list status-finished status-died)))]
       [c (spawn
           (lambda ()
             (let loop ([i 0])
               (unless (or (> i (* 4 n)) (and (done? a) (done? b)))
                 (kill (if (even? i) a b) 'kill)
                 (prim:yield^)
                 (loop (+ i 1))))))])
  (set-scheduler-quantum! 0)
  (let ([ok (let loop ([j 0])
              (cond
                [(join!) #t]
                [(> j 200) #f]
                [else (loop (+ j 1))]))])
    (set-long-quantum!)
    (check! "stress: join" ok)
    (check-equal! "stress: both loops ran to the end" '(#t #t) (map seen-of '(a b)))
    (check-equal! "stress: iterations, no wrong value, lists clean" (list (* 2 n) 0 0)
                  (map count-of '(iter wrong not-clean)))
    (check! "stress: some kills landed" (> (count-of 'killed) 0))))
(clean! "stress")

;;; The end

(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no other Chez error in a forked thread" '() child-errors)
