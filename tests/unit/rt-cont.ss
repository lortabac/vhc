;;; Tests for (vhc runtime cont): newPromptTag#, prompt#, control0#,
;;; the metacontinuation, and the landings that cut it (D300). An rt-
;;; test: make test runs it against both variants.
;;;
;;; Most cases are spike S10 part 2's (spikes/s10-cont/cases.ss, the
;;; fixed mode), with the same expected values. Not here: case 5 (the
;;; mask rules 2 and 3, with mask frames), case 6's splice and case
;;; 7's restart with a catch# inside the thunk (S05's next tasks).
;;; The records and list helpers are tested in rt-thread.ss.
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

(check-equal! "4: control0# to a copied prompt" '(0 ((ab 2 0) 2) 0 0 0)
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
;; is delivered in outer, before f runs.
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
                '((caught kill 0 0) none)
                (list r f-ran)))
(clean! "rule 1")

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
;; prompt.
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
  (check-equal! "kill: caught outside the prompt, lists empty" '(kill 0 0) (seen-of 'r)))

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

;; The known gap until S05's next tasks (T01's case 6 shape): A's
;; prompt# inside a thunk, frozen by a kill caught outside; B forces
;; the thunk inside its own prompt. The body's exit finds B's frame,
;; with another head: a Chez error, not a jump into B's outer. The
;; frozen-run splice flips this to B's value 11.
(fresh!)
(let ([t1 (mk (lambda ()
                (+ 1 (prompt (new-tag)
                             (lambda () (kill (cur) 'p) 10)))))])
  (spawn (lambda ()
           (note! 'a (hcatch (lambda () (ev t1)) (lambda (e) (list 'caught e))))))
  (check! "gap: A ends" (join!))
  (check-equal! "gap: A caught the kill" '(caught p) (seen-of 'a))
  (spawn (lambda () (note! 'b (prompt (new-tag) (lambda () (ev t1))))))
  (check! "gap: B ends" (join!))
  (check-equal! "gap: B's exit is a Chez error (S05's splice flips this)" '(1 none)
                (list (take-errors! "the top prompt frame is not this body's")
                      (seen-of 'b))))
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
