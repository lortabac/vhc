;;; Spike S10 part 2: the cases (plan §4). One runtime and one mode
;;; per process.
;;; Usage: scheme --script cases.ss MODE ROOT HERE [STRESS]
;;;   MODE    fixed, mask-frames, no-mask-frames or kf1-outer
;;;   ROOT    the repo root, HERE this dir
;;;   STRESS  the stress's iterations (default 2000)
;;; stdout: H rows, then K rows: K CASE NAME ok|FAIL VALUES.
;;;
;;; As part 1's cases.ss: every Haskell-ish thread is forked, main
;;; only forks, waits with bounded yields and checks. Case 5 runs in
;;; mask-frames and no-mask-frames only: without mask frames the mask
;;; rules have nothing to work on (T03 adds them).

(define args (command-line-arguments))
(define mode (string->symbol (car args)))
(define root (cadr args))
(define here (caddr args))
(define stress-n (if (> (length args) 3) (string->number (cadddr args)) 2000))

(load (string-append here "/patches.ss"))
(load (string-append here "/load.ss"))
(load-runtime! root mode here)

(import (vhc runtime thunk) (vhc runtime thread) (vhc runtime sched)
        (vhc runtime control) (vhc runtime exception) (vhc runtime stm)
        (vhc runtime async)
        (only (vhc runtime prims) prims-variant current-stack-words)
        (s10c cont))

(print-load-rows! mode prims-variant)

;;; Rows

;; v for a row: a thread as thread-N, any other record as its type
;; name.
(define (shown v)
  (cond
    [(pair? v) (cons (shown (car v)) (shown (cdr v)))]
    [(haskell-thread? v) (string->symbol (format "thread-~a" (thread-id v)))]
    [(record? v) (record-type-name (record-rtd v))]
    [(procedure? v) 'procedure]
    [else v]))

(define (row c name ok? . vals)
  (printf "K\t~a\t~a\t~a\t~s\n" c name (if ok? "ok" "FAIL") (shown vals)))

;;; Counters, seen values, the print log
;;; Each in a window: a switch must not cut a hashtable op.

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

;; As print in the GHC programs.
(define (out! v)
  (disable-interrupts)
  (set! prints (cons v prints))
  (enable-interrupts))

(define (printed) (reverse prints))

;;; Haskell-ish helpers

(define (spawn f) (prim:fork^ (lambda (s) (f) 0)))

(define (hcatch io h) (prim:catch^ (lambda (s) (io)) (lambda (e s) (h e))))

(define (mask2 io) (prim:maskAsyncExceptions^ (lambda (s) (io))))

(define (mask1 io) (prim:maskUninterruptible^ (lambda (s) (io))))

(define (unmask io) (prim:unmaskAsyncExceptions^ (lambda (s) (io))))

(define (get-mask) (prim:getMaskingState^))

(define (mk body) (make-thunk1 (lambda (t fv1) (body)) 0))

(define (ev x) (force-thunk x))

(define (new-tag) (prim:newPromptTag^))

(define (prompt tag io) (prim:prompt^ tag (lambda (s) (io))))

(define (control0 tag f) (prim:control0^ tag (lambda (k) (lambda (s) (f k)))))

(define (resume k io) ((k (lambda (s) (io))) 0))

(define (kill-self e) (prim:killThread^ (current-thread) e))

(define (atomically io) (prim:atomically^ (lambda (s) (io))))

(define (me) (current-thread))

(define (metacont) (thread-metacont (current-thread)))

(define (handlers) (thread-handlers (current-thread)))

;; d non-tail frames, then (f).
(define (deep d f) (if (= d 0) (f) (+ 1 (deep (- d 1) f))))

;;; Waiting, bounded

(define wait-limit 20000)

(define (wait-until pred)
  (let loop ([n 0])
    (cond
      [(pred) #t]
      [(= n wait-limit) #f]
      [else (prim:yield^) (loop (+ n 1))])))

(define (done? t)
  (let ([s (thread-status t)]) (or (= s status-finished) (= s status-died))))

(define (join . ts) (wait-until (lambda () (for-all done? ts))))

(define (interrupts-on?)
  (let ([n (disable-interrupts)])
    (enable-interrupts)
    (= n 1)))

;; Runs (f) in a forked thread, waits. Gives its value, or 'none.
(define (in-thread f)
  (note! 'in-thread 'none)
  (let ([t (spawn (lambda () (note! 'in-thread (f))))])
    (join t)
    (seen-of 'in-thread)))

;;; Errors in forked threads
;;; Recorded, then the thread dies (handle-uncaught!). Inside a
;;; prompt body there is no Chez handler: errors come here (plan §1).

(define errors '())

(define (text-of c)
  (format "~s"
          (cond
            [(haskell-exception? c) (list 'haskell (shown (haskell-exception-payload c)))]
            [(message-condition? c)
             (cons (condition-message c)
                   (if (irritants-condition? c) (shown (condition-irritants c)) '()))]
            [else (shown c)])))

(define old-handler (base-exception-handler))

(base-exception-handler
 (lambda (c)
   (let ([t (current-thread)])
     (if (and t (not (main-thread? t)))
         (begin
           (disable-interrupts)
           (set! errors (cons (text-of c) errors))
           (enable-interrupts)
           (handle-uncaught! c (lambda (c) (thread-exit! status-died))))
         (old-handler c)))))

;; Takes the errors that contain text out of the list. Gives them.
(define (take-errors! text)
  (let-values ([(hit rest) (partition (lambda (e) (string-search e text)) errors)])
    (set! errors rest)
    hit))

(define (string-search s sub)
  (let ([n (string-length s)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring s i (+ i m)) sub) #t]
        [else (loop (+ i 1))]))))

;;; Running a case

(define (reset-case!)
  (set! errors '())
  (set! prints '())
  (hashtable-clear! counts)
  (hashtable-clear! seen)
  (reset-cont-counters!))

;; Runs case c: (f) prints its rows. Then the rows every case has:
;; main's state clean, no errors, interrupts on. Then the reset.
(define (run-case c f)
  (reset-case!)
  (guard (e [#t
             (let loop () (unless (= 0 (enable-interrupts)) (loop)))
             (row c "crash" #f (text-of e))])
    (f))
  (row c "clean"
       (and (null? (handlers)) (null? (metacont)) (not (update-list-head))
            (= (get-mask) 0))
       (length (handlers)) (length (metacont)) (get-mask))
  (row c "no-errors" (null? errors) errors)
  (row c "interrupts-on" (interrupts-on?))
  (reset-case!)
  (reset-haskell-state!))

(define (mask-mode?) (memq mode '(mask-frames no-mask-frames)))

;; One fork at the top level first: the portable variant takes the
;; base continuation here.
(set-scheduler-quantum! 10000000000)
(join (spawn void))

;;; The link walk (the S4 spike's cont.ss): segments and words from k
;;; down. Ends at $null-continuation in both variants (portable: the
;;; base is the first fork's, under main).

(define (walk k)
  (let loop ([k k] [w 0] [s 0])
    (if (eq? k #%$null-continuation)
        (list s w)
        (loop (#%$continuation-link k)
              (fx+ w (#%$continuation-stack-clength k))
              (fx+ s 1)))))

(define (here-k) (call/cc (lambda (k) k)))

;;; Case 1: the empty continuation, the body-only capture

(run-case "1"
  (lambda ()
    (let ([r (in-thread
              (lambda ()
                (let* ([tag (new-tag)]
                       [v (prompt tag (lambda () 5))])
                  (list v (cont-counter 'prompt-pushes) (length (metacont))))))])
      (row "1" "body-returns" (equal? r '(5 1 0)) r))
    ;; 10^4 frames under the prompt: a call/cc in the body must not
    ;; see them.
    (let ([r (in-thread
              (lambda ()
                (let ([tag (new-tag)] [out #f] [in #f])
                  (deep 10000
                        (lambda ()
                          (set! out (walk (here-k)))
                          (prompt tag (lambda () (set! in (walk (here-k))) 0))))
                  (list in out))))])
      (row "1" "links-body"
           (and (pair? r) (< (cadar r) (quotient (cadadr r) 10)))
           prims-variant r))
    (let ([r (in-thread
              (lambda ()
                (let ([tag (new-tag)] [in #f])
                  (deep 10000
                        (lambda ()
                          (prompt tag (lambda () (deep 100 (lambda () (set! in (walk (here-k))) 0))))))
                  (list in))))])
      (row "1" "nested-depth" (and (pair? r) (< (cadar r) 5000)) r))
    ;; A frame pushed by hand: the body's exit takes it, not the
    ;; prompt's own.
    (let ([r (in-thread
              (lambda ()
                (let* ([tag (new-tag)]
                       [t (me)]
                       [v (call/cc
                           (lambda (c)
                             (prompt tag
                                     (lambda ()
                                       (push-prompt-frame!
                                        t
                                        (make-prompt-frame #f c (update-list-head)
                                                           (length (handlers))
                                                           (+ 1 (metacont-depth t)) 0 #f))
                                       7))
                             'lexical))]
                       [left (metacont)])
                  (let ([own (and (pair? left) (eq? (prompt-frame-tag (car left)) tag))])
                    (thread-metacont-set! t '())
                    (list v (length left) own)))))])
      (row "1" "exit-through-frame" (equal? r '(7 1 #t)) r))))

;;; Case 2: ContIO's shapes

(define (shift tag f)
  (control0 tag
            (lambda (k)
              (prompt tag (lambda () (f (lambda (io) (prompt tag (lambda () (resume k io))))))))))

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

(run-case "2"
  (lambda ()
    (let ([r (in-thread
              (lambda ()
                (let ([tag (new-tag)])
                  (let ([v (prompt tag
                                   (lambda ()
                                     (let ([n (shift tag
                                                     (lambda (k)
                                                       (let* ([a (k (lambda () 2))]
                                                              [b (k (lambda () 3))])
                                                         (append a b))))])
                                       (list n))))])
                    (list v (length (metacont)))))))])
      (row "2" "simple-shift" (equal? r '((2 3) 0)) r))
    (let ([r (in-thread
              (lambda ()
                (let ([v (handle-nondet
                          (lambda (tag1)
                            (handle-nondet
                             (lambda (tag2)
                               (let* ([x (amb tag2 1 2)] [y (amb tag1 'a 'b)])
                                 (cons x y))))))])
                  (list v (length (metacont))))))])
      (row "2" "nondet"
           (equal? r '((((1 . a) (2 . a)) ((1 . a) (2 . b)) ((1 . b) (2 . a)) ((1 . b) (2 . b))) 0))
           r))
    (let ([r (in-thread
              (lambda ()
                (reset-cont-counters!)
                (let* ([tag (new-tag)]
                       [y (prompt tag (lambda () (cons 'done (build-big tag 6000))))])
                  (if (eq? (car y) 'yield)
                      (let* ([k (cdr y)]
                             [v (resume k (lambda () (cdr (resume k (lambda () 0)))))])
                        (list v (length (metacont)) (cont-counter 'end-frames-pushed)
                              (cont-counter 'copies-made)))
                      (list 'no-yield y)))))])
      (row "2" "stack-6000" (equal? r '((done . 36006000) 0 2 0)) r))
    (let ([r (in-thread
              (lambda ()
                (let* ([tag (new-tag)]
                       [box #f]
                       [v (prompt tag
                                  (lambda ()
                                    (+ 1 (control0 tag (lambda (k) (set! box k) 'aborted)))))]
                       [mc (length (metacont))]
                       [w (resume box (lambda () 41))])
                  (list v mc w (length (metacont))))))])
      (row "2" "k-after-prompt-returned" (equal? r '(aborted 0 42 0)) r))
    ;; Two live resumes of one k, nested, a catch frame in the region:
    ;; the inner one raises. Copies must not be shared (D299 (4)).
    (set! prints '())
    (let ([r (in-thread
              (lambda ()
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
                  (list v (length (handlers)) (length (metacont)) (printed)))))])
      (row "2" "nested-share" (equal? r '(11 0 0 ((inner (h x) 1)))) r))
    ;; Resumed inside another prompt's body (the metacont is deeper
    ;; than at the capture); a raise in the region, caught there.
    (let ([r (in-thread
              (lambda ()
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
                  (list v (length (handlers)) (length (metacont))))))])
      (row "2" "resume-deeper" (equal? r '(((h x 2) 1) 0 0)) r))))

;;; Case 3: capture failure

(define no-prompt-text
  "GHC.Internal.Exts.control0#: no matching prompt in the current continuation")

(run-case "3"
  (lambda ()
    (let ([r (in-thread
              (lambda ()
                (let* ([tag (new-tag)]
                       [v (hcatch (lambda () (control0 tag (lambda (k) 'no)))
                                  (lambda (e) (list 'caught e (get-mask))))]
                       [msg (guard (c [(message-condition? c) (condition-message c)])
                              (control0 tag (lambda (k) 'no)))])
                  (list v msg (length (metacont)) (length (handlers)) (get-mask)))))])
      (row "3" "no-prompt"
           (equal? r (list '(caught NoMatchingContinuationPrompt 2) no-prompt-text 0 0 0))
           r))
    (let ([r (in-thread
              (lambda ()
                (let* ([tag1 (new-tag)] [tag2 (new-tag)]
                       [v (hcatch (lambda ()
                                    (prompt tag1 (lambda () (control0 tag2 (lambda (k) (resume k (lambda () 0)))))))
                                  (lambda (e) (list 'caught e)))])
                  (list v (length (metacont))))))])
      (row "3" "other-tag" (equal? r '((caught NoMatchingContinuationPrompt) 0)) r))
    ;; A thunk under evaluation between: fails. The thunk gets the
    ;; re-raise update.
    (let ([r (in-thread
              (lambda ()
                (let* ([tag (new-tag)]
                       [t (mk (lambda () (control0 tag (lambda (k) 'no))))]
                       [v (prompt tag
                                  (lambda ()
                                    (let* ([a (hcatch (lambda () (ev t)) (lambda (e) (list 'caught e)))]
                                           [b (hcatch (lambda () (ev t)) (lambda (e) (list 'again e)))])
                                      (list a b 'done))))])
                  (list v (update-list-head) (length (metacont))))))])
      (row "3" "head-moved"
           (equal? r '(((caught NoMatchingContinuationPrompt) (again NoMatchingContinuationPrompt) done)
                       #f 0))
           r))
    ;; atomically between: the trec differs.
    (let ([r (in-thread
              (lambda ()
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
                  (list v (prim:readTVarIO^ tv) (length (metacont))))))])
      (row "3" "stm-between" (equal? r '((caught NoMatchingContinuationPrompt) 0 0)) r))
    ;; Both inside one transaction: works (C1, GHC agrees: stm_inside).
    (let ([r (in-thread
              (lambda ()
                (let* ([tag (new-tag)]
                       [tv (prim:newTVar^ 0)]
                       [v (atomically
                           (lambda ()
                             (prim:writeTVar^ tv 5)
                             (prompt tag
                                     (lambda ()
                                       (+ 1 (control0 tag (lambda (k) (resume k (lambda () 10)))))))))])
                  (list v (prim:readTVarIO^ tv) (length (metacont))))))])
      (row "3" "both-inside-one-transaction" (equal? r '(11 5 0)) r))
    ;; catchSTM# between: a new trec level, fails; catchSTM# catches.
    (let ([r (in-thread
              (lambda ()
                (let* ([tag (new-tag)]
                       [v (atomically
                           (lambda ()
                             (prompt tag
                                     (lambda ()
                                       (prim:catchSTM^ (lambda (s) (control0 tag (lambda (k) 'no)))
                                                       (lambda (e s) (list 'stm-caught e)))))))])
                  (list v (length (metacont))))))])
      (row "3" "catchSTM-between" (equal? r '((stm-caught NoMatchingContinuationPrompt) 0)) r))))

;;; Case 4: outers are call/cc

(run-case "4"
  (lambda ()
    (let* ([box #f]
           [t (spawn
               (lambda ()
                 (let* ([tag1 (new-tag)] [tag2 (new-tag)]
                        [v (prompt tag1
                                   (lambda ()
                                     (let ([w (prompt tag2
                                                      (lambda ()
                                                        (+ 100 (control0 tag1
                                                                         (lambda (k)
                                                                           (set! box k)
                                                                           'aborted)))))])
                                       (tick! 'inner-exits)
                                       (+ w 1000))))])
                   (note! 'v v)
                   (note! 'r1 (resume box (lambda () 1)))
                   (note! 'r2 (resume box (lambda () 2)))
                   (note! 'mc (length (metacont))))))])
      (join t)
      (let ([shot (take-errors! "attempt to invoke shot one-shot continuation")])
        (row "4" "resume-1" (and (eq? (seen-of 'v) 'aborted) (eqv? (seen-of 'r1) 1101))
             (seen-of 'v) (seen-of 'r1))
        (row "4" "resume-2" (eqv? (seen-of 'r2) 1102) (seen-of 'r2) shot)
        (row "4" "one-shot-error"
             (if (eq? mode 'kf1-outer) (= (length shot) 1) (null? shot))
             mode shot)
        (row "4" "inner-exits"
             (and (= (count-of 'inner-exits) 2) (eqv? (seen-of 'mc) 0))
             (count-of 'inner-exits) (seen-of 'mc))))
    ;; A prompt frame copied into the region, resumed under mask_ (one
    ;; more handler frame in mask-frames mode), then control0 to the
    ;; copy: its region and its mask (GHC: copied_prompt.hs, 2).
    (let* ([hc (if (eq? mode 'mask-frames) 1 0)]
           [r (in-thread
               (lambda ()
                 (let* ([tag1 (new-tag)] [tag2 (new-tag)] [ref #f]
                        [y (prompt tag1
                                   (lambda ()
                                     (prompt tag2
                                             (lambda ()
                                               (hcatch
                                                (lambda ()
                                                  (control0 tag1 (lambda (k) (set! ref k) 0))
                                                  (control0 tag2
                                                            (lambda (k2)
                                                              (list 'ab (get-mask) (length (handlers))))))
                                                (lambda (e) (list 'h e)))))))]
                        [v (mask2 (lambda ()
                                    (let ([w (resume ref (lambda () 0))]) (list w (get-mask)))))])
                   (list y v (get-mask) (length (handlers)) (length (metacont))))))])
      (row "4" "copied-prompt" (equal? r (list 0 (list (list 'ab 2 hc) 2) 0 0 0)) r))))

;;; Case 5: the mask rules (mask-frames and no-mask-frames)

(when (mask-mode?)
  (run-case "5"
    (lambda ()
      ;; cont_exn_masking.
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
      (row "5" "exn-masking" (equal? (printed) '(1 2 0)) (printed))
      ;; T23513.
      (set! prints '())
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
      (row "5" "T23513" (equal? (printed) '(b1 0 2 0 b2 2 2 2 b3 1 1 1)) (printed))
      ;; mask_between: the print between the outermost mask frame and
      ;; the prompt runs at the resumer's mask.
      (set! prints '())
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
      (let ([p (printed)])
        (row "5" "mask-between-1" (and (= (length p) 4) (equal? (list-head p 2) '(2 0))) p)
        (row "5" "mask-between-2" (and (= (length p) 4) (equal? (list-tail p 2) '(2 1))) p))
      ;; The same, with a kill pending while the resumer is masked:
      ;; delivered at the resumer's unmask, not inside the region.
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
                        (mask2
                         (lambda ()
                           (note! 'ready #t)
                           (wait-until (lambda () (pair? (thread-pending (me)))))
                           (set! phase 'inside-region)
                           (resume ref (lambda () 0))
                           (set! phase 'after-unmask)))
                        (note! 'end 'not-killed))
                      (lambda (e) (note! 'delivered-at phase) (note! 'payload e))))))]
             [b (begin
                  (wait-until (lambda () (eq? (seen-of 'ready) #t)))
                  (spawn (lambda () (prim:killThread^ a 'kill))))])
        (join a b)
        (row "5" "mask-between-delivery"
             (and (eq? (seen-of 'delivered-at) 'after-unmask) (eq? (seen-of 'payload) 'kill))
             (seen-of 'delivered-at) (seen-of 'payload) (seen-of 'end)))
      ;; mask_two_catch: mask_ then uninterruptibleMask_ in a catch#,
      ;; resumed with pure () and with a throw, at 0, 2, 1.
      (set! prints '())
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
      (row "5" "two-masks-catch"
           (equal? (printed)
                   '(r0 pure 1 2 0 0 throw (h 2) 0
                     r2 pure 1 2 2 2 throw (h 2) 2
                     r1 pure 1 2 1 1 throw (h 1) 1))
           (printed))
      ;; handler_cap.hs: control0 inside a handler entered at mask 0.
      ;; GHC pushes an unmask frame under the handler (Exception.cmm
      ;; 596-604): it is in the region.
      (set! prints '())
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
      (row "5" "handler-cap"
           (equal? (printed) '((h-before 2) (after-abort 0) r0 (h-after 2) (after-catch 0)
                               r2 (h-after 2) (after-catch 2) (resumer-after 2)))
           (printed))
      ;; same_mask.hs: a mask primop at the mask it sets (restore =
      ;; block under mask_). GHC pushes a frame anyway.
      (set! prints '())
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
      (row "5" "same-mask"
           (equal? (printed) '((after-abort 0) (in-restore 2) (in-mask 0) (after 0)))
           (printed))
      ;; nogrow.hs: a known difference. GHC's mask# at 0 pops the mask
      ;; frame on top instead of pushing (Exception.cmm 166-172), so
      ;; unmask (block X) leaves no frame in the region and X resumes at
      ;; the resumer's mask: GHC prints (x 0) at 0. VHC keeps both
      ;; frames (it can't see tail position), so rule 2 gives (x 2). The
      ;; row checks VHC's value; GHC's is shown next to it.
      (set! prints '())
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
      (row "5" "no-grow-known-diff"
           (equal? (printed) '((after-abort 0) (x 2) (after 0) (x 2) (after2 2)))
           (printed) 'ghc '((after-abort 0) (x 0) (after 0) (x 2) (after2 2)))
      ;; A prompt pushed inside the region's outermost mask frame, then
      ;; control0 to its copy: the copy keeps its own mask (GHC: ab
      ;; MaskedInterruptible).
      (set! prints '())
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
                                                  (lambda (k2) (out! (list 'ab (get-mask))) 0))))))))
           (resume ref (lambda () 0)))))
      (row "5" "prompt-above-mask" (equal? (printed) '((ab 2))) (printed))
      ;; A kill pending inside the region when control0 drops the mask
      ;; to 0 (rule 1): delivered there, before f runs.
      (note! 'ready #f)
      (note! 'delivered-at 'none)
      (let* ([phase 'start]
             [a (spawn
                 (lambda ()
                   (let ([tag (new-tag)])
                     (hcatch
                      (lambda ()
                        (prompt tag
                                (lambda ()
                                  (mask2 (lambda ()
                                           (note! 'ready #t)
                                           (wait-until (lambda () (pair? (thread-pending (me)))))
                                           (set! phase 'at-capture)
                                           (control0 tag (lambda (k) (set! phase 'in-f) 0)))))))
                      (lambda (e) (note! 'delivered-at phase))))))]
             [b (begin
                  (wait-until (lambda () (eq? (seen-of 'ready) #t)))
                  (spawn (lambda () (prim:killThread^ a 'kill))))])
        (join a b)
        (row "5" "deliver-at-capture" (eq? (seen-of 'delivered-at) 'at-capture)
             (seen-of 'delivered-at)))
      ;; The same at a resume where rule 2 drops the mask to 0 (the
      ;; region was captured at 0 under mask frames).
      (note! 'ready #f)
      (note! 'delivered-at 'none)
      (let* ([ref #f]
             [phase 'start]
             [a (spawn
                 (lambda ()
                   (let ([tag (new-tag)])
                     (prompt tag
                             (lambda ()
                               (mask2 (lambda ()
                                        (unmask (lambda () (control0 tag (lambda (k) (set! ref k) 0))))))
                               0))
                     (hcatch
                      (lambda ()
                        (mask2 (lambda ()
                                 (note! 'ready #t)
                                 (wait-until (lambda () (pair? (thread-pending (me)))))
                                 (set! phase 'at-resume)
                                 (resume ref (lambda () (set! phase 'in-m) 0)))))
                      (lambda (e) (note! 'delivered-at phase))))))]
             [b (begin
                  (wait-until (lambda () (eq? (seen-of 'ready) #t)))
                  (spawn (lambda () (prim:killThread^ a 'kill))))])
        (join a b)
        (row "5" "deliver-at-resume" (eq? (seen-of 'delivered-at) 'at-resume)
             (seen-of 'delivered-at))))))

;;; Case 6: a prompt inside a thunk under evaluation, an async
;;; delivery caught outside (the frozen-run rule)

(run-case "6"
  (lambda ()
    (let* ([tag0 (new-tag)] [tag1 (new-tag)]
           [t2 (mk (lambda ()
                     (kill-self 'p)
                     ;; Here only in the resumer.
                     (note! 'b-mc-at-resume
                            (map (lambda (f) (eq? (prompt-frame-tag f) tag1)) (metacont)))
                     ;; The copy's depth is its place on B's metacont.
                     (note! 'b-mdepth (map prompt-frame-mdepth (metacont)))
                     ;; t2 is under evaluation between: control0 fails
                     ;; (the copy keeps its head, t1).
                     (note! 'b-control0
                            (hcatch (lambda () (control0 tag1 (lambda (k) 'captured)))
                                    (lambda (e) (list 'caught e))))
                     (note! 'p0-on-b (exists (lambda (f) (eq? (prompt-frame-tag f) tag0))
                                             (metacont)))
                     10))]
           [t1 (mk (lambda ()
                     (let ([v (prompt tag1 (lambda () (ev t2)))])
                       (tick! 't1-post)
                       (+ v 1))))]
           [a (spawn
               (lambda ()
                 (note! 'a-r (hcatch (lambda () (prompt tag0 (lambda () (ev t1))))
                                     (lambda (e) (list 'caught e))))
                 (note! 'a-mc (length (metacont)))))])
      (join a)
      (let ([rec (thunk-code t1)])
        (row "6" "a-caught" (equal? (seen-of 'a-r) '(caught p)) (seen-of 'a-r))
        (row "6" "a-metacont-after" (eqv? (seen-of 'a-mc) 0) (seen-of 'a-mc))
        (row "6" "record-metacont"
             (and (frozen? rec) (= (length (frozen-metacont rec)) 2))
             (and (frozen? rec) (length (frozen-metacont rec)))))
      (let ([b (spawn (lambda ()
                        (note! 'b-value (ev t1))
                        (note! 'b-mc (length (metacont)))))])
        (join b)
        (row "6" "b-metacont-at-resume" (equal? (seen-of 'b-mc-at-resume) '(#t))
             (seen-of 'b-mc-at-resume))
        (row "6" "p0-never-pushed-on-b" (eq? (seen-of 'p0-on-b) #f) (seen-of 'p0-on-b))
        (row "6" "b-copy-depth" (equal? (seen-of 'b-mdepth) '(1)) (seen-of 'b-mdepth))
        (row "6" "b-control0-fails"
             (equal? (seen-of 'b-control0) '(caught NoMatchingContinuationPrompt))
             (seen-of 'b-control0))
        (row "6" "b-value" (eqv? (seen-of 'b-value) 11) (seen-of 'b-value))
        (row "6" "b-metacont-after" (eqv? (seen-of 'b-mc) 0) (seen-of 'b-mc))
        (row "6" "t1-post-once" (= (count-of 't1-post) 1) (count-of 't1-post))))
    ;; A raise out of a body, caught outside: the landing cuts.
    (let ([r (in-thread
              (lambda ()
                (let* ([tag (new-tag)]
                       [v (hcatch (lambda ()
                                    (prompt tag (lambda () (prim:raiseIO^ 'x) (tick! 'exit-ran) 0)))
                                  (lambda (e) (list 'caught e)))])
                  (list v (length (metacont)) (count-of 'exit-ran)))))])
      (row "6" "raise-out-of-body" (equal? r '((caught x) 0 0)) r))))

;;; Case 7: the restart case (D288 (10), T03b). p's code runs a
;;; catch# whose body yields while a child commits to tv: the switch-in
;;; hook restarts the transaction. The catch# frame (head p) is
;;; recorded and spliced back when run 2 forces p.

;; Gives (result runs restarts handled mask handlers trec). inner: p raises after the
;; resume (caught inside p). masked: a mask_ around the yield.
(define (restart-case inner masked)
  (let ([tv (prim:newTVar^ 0)] [runs 0] [n (restart-count)] [handled #f])
    (let* ([p (mk (lambda ()
                    (hcatch (lambda ()
                              (let ([body (lambda ()
                                            (spawn (lambda () (atomically (lambda () (prim:writeTVar^ tv 1)))))
                                            (prim:yield^))])
                                (if masked (mask2 body) (body)))
                              (when (and inner (= runs 2)) (prim:raiseIO^ 'inner))
                              'body)
                            (lambda (e) (set! handled e) 'handled))))]
           [r (hcatch (lambda ()
                        (atomically
                         (lambda ()
                           (set! runs (+ runs 1))
                           (let* ([x (prim:readTVar^ tv)]
                                  [v (ev p)])
                             (when (= runs 2) (prim:raiseIO^ 'after))
                             (list x v)))))
                      (lambda (e) (list 'caught e (get-mask))))])
      (list r runs (- (restart-count) n) handled (get-mask) (length (handlers))
            (thread-trec (me))))))

(run-case "7"
  (lambda ()
    (let ([r (in-thread (lambda () (restart-case #f #f)))])
      (row "7" "restart" (equal? r '((caught after 2) 2 1 #f 0 0 #f)) r)
      (row "7" "landing-top-mismatch" (= (landing-top-mismatch-count) 0)
           (landing-top-mismatch-count)))
    (let ([r (in-thread (lambda () (restart-case #t #f)))])
      (row "7" "raise-inside-p" (equal? r '((caught after 2) 2 1 inner 0 0 #f)) r))
    (when (eq? mode 'mask-frames)
      (let ([r (in-thread (lambda () (restart-case #f #t)))])
        (row "7" "mask-frame-in-p" (equal? r '((caught after 2) 2 1 #f 0 0 #f)) r)))
    (row "7" "copies-made" (> (cont-counter 'copies-made) 0) (cont-counter 'copies-made))
    ;; A retry escapes past a catchSTM# frame: the catchRetry# landing
    ;; pops it too.
    (let ([r (in-thread
              (lambda ()
                (let ([v (atomically
                          (lambda ()
                            (prim:catchRetry^
                             (lambda (s) (prim:catchSTM^ (lambda (s) (prim:retry^)) (lambda (e s) 'h)))
                             (lambda (s) (list 'alt (length (handlers)))))))])
                  (list v (length (handlers))))))])
      (row "7" "retry-past-catchSTM" (equal? r '((alt 1) 0)) r))))

;;; Case 8: -K under a prompt body (internal only)

(run-case "8"
  (lambda ()
    (if (eq? prims-variant 'internal)
        (let ([r (in-thread
                  (lambda ()
                    (let ([tag (new-tag)] [in #f] [out #f])
                      (deep 20000
                            (lambda ()
                              (deep 20000 (lambda () (set! out (current-stack-words)) 0))
                              (prompt tag
                                      (lambda ()
                                        (deep 20000 (lambda () (set! in (current-stack-words)) 0))))))
                      (list in out))))])
          (row "8" "words-inside<0.6*outside" (and (pair? r) (< (car r) (* 0.6 (cadr r)))) r))
        (row "8" "words-inside<0.6*outside" #t 'n/a))))

;;; The stress (D299 (5)): two threads, quantum 0, each looping
;;; prompt/control0/resume under catch#, a third killing them. The
;;; loop is masked; each iteration's work is unmasked inside catch#,
;;; so a kill lands there.

(run-case "S"
  (lambda ()
    (set-scheduler-quantum! 0)
    (let* ([n stress-n]
           [worker
            (lambda (name)
              (spawn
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
                                       [v (prompt tag
                                                  (lambda ()
                                                    (+ 1 (control0 tag
                                                                   (lambda (k)
                                                                     (resume k (lambda () i)))))))])
                                  (unless (= v (+ i 1)) (tick! 'wrong))
                                  (tick! 'done)))))
                           (lambda (e) (tick! 'killed)))
                          (unless (and (eq? (handlers) hs) (null? (metacont)))
                            (tick! 'not-clean))
                          (loop (+ i 1)))))))
                 (note! name #t))))]
           [a (worker 'a)]
           [b (worker 'b)]
           [c (spawn
               (lambda ()
                 (let loop ([i 0])
                   (unless (or (> i (* 4 n)) (and (done? a) (done? b)))
                     (prim:killThread^ (if (even? i) a b) 'kill)
                     (prim:yield^)
                     (loop (+ i 1))))))])
      (let ([ok (let loop ([j 0])
                  (cond
                    [(and (done? a) (done? b) (done? c)) #t]
                    [(> j 200) #f]
                    [else (join a b c) (loop (+ j 1))]))])
        (set-scheduler-quantum! 10000000000)
        (row "S" "stress"
             (and ok (eq? (seen-of 'a) #t) (eq? (seen-of 'b) #t)
                  (= (count-of 'iter) (* 2 n))
                  (= (count-of 'wrong) 0) (= (count-of 'not-clean) 0))
             n (count-of 'iter) (count-of 'done) (count-of 'killed) (count-of 'wrong)
             (count-of 'not-clean))))))
