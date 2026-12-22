;;; Tests for (vhc runtime mvar): the MVar# primops, blocking and
;;; waking with GHC's protocol (Note [MVar queue]), the S02 hook. An
;;; rt- test: make test runs it against both variants.
;;;
;;; This file's thread is the main thread. Children record what they
;;; see and main checks it: a forked thread can't call check! (see
;;; rt-sched.ss's header). In the portable pass rt-ffi.ss captures the
;;; base continuation (its delay# runs the idle loop: Note [The empty
;;; continuation] in (vhc runtime prims)), and this is the first file
;;; that forks. It forks, so it sets base-exception-handler like
;;; rt-sched.ss, and restores it at the end.
;;;
;;; Always unblock the children before a reset: reset-scheduler! sets
;;; the live count to 1, so a child that exits later breaks join!.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime mvar)
        (vhc runtime sched)
        (vhc runtime control)
        (vhc runtime thunk)
        (vhc runtime thread))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime mvar))))

(check-equal! "exports"
              (sort-symbols '(prim:newMVar^ prim:takeMVar^ prim:readMVar^ prim:putMVar^
                              prim:tryTakeMVar^ prim:tryPutMVar^ prim:tryReadMVar^
                              prim:isEmptyMVar^ remove-from-mvar-queue!
                              mvar-queue-length))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;;; Helpers

;; Chez errors seen in forked threads, as text.
(define child-errors '())

(define old-handler (base-exception-handler))

;; The text of the condition (or other value) c.
(define (text-of c)
  (call-with-string-output-port
   (lambda (p) (if (condition? c) (display-condition c p) (write c p)))))

;; A Chez error in a forked thread is recorded and ends the thread.
;; Anything else goes to Chez's handler.
(define (report c)
  (let ([t (current-thread)])
    (if (and t (not (main-thread? t)))
        (begin
          (set! child-errors (cons (text-of c) child-errors))
          (thread-exit! status-died))
        (old-handler c))))

(base-exception-handler (lambda (c) (handle-uncaught! c report)))

;; This file tests the switch, not the timer (rt-preempt.ss does).
(define old-quantum (scheduler-quantum))
(set-scheduler-quantum! long-quantum)

;; A new MVar# holding v.
(define (full v)
  (let ([m (prim:newMVar^)])
    (prim:putMVar^ m v)
    m))

(define (empty? m) (= 1 (prim:isEmptyMVar^ m)))

;; Is t blocked on a waiter (not on the MVar itself)?
(define (on-waiter? t m)
  (let ([b (thread-blocked-on t)])
    (and (record? b) (not (eq? b m)))))

;;; newMVar#

(let ([m (prim:newMVar^)])
  (check-equal! "new: empty" 1 (prim:isEmptyMVar^ m))
  (check-equal! "new: no waiter" 0 (mvar-queue-length m))
  (check! "new: two are not eq?" (not (eq? m (prim:newMVar^)))))

;;; One thread: putMVar#, takeMVar#

(let* ([m (prim:newMVar^)]
       [p (list 'payload)])
  (check-equal! "put: one value" 1 (length (vals (lambda () (prim:putMVar^ m p)))))
  (check-equal! "put: now full" 0 (prim:isEmptyMVar^ m))
  (check-equal! "take: one value" 1 (length (vals (lambda () (prim:takeMVar^ m)))))
  (check! "take: now empty" (empty? m))
  (prim:putMVar^ m p)
  (check! "take: the same value (eq?)" (eq? p (prim:takeMVar^ m)))
  (check! "put/take: interrupts on" (interrupts-on?)))

;; A thunk payload is stored as it is, not forced.
(let* ([forced? #f]
       [t (make-thunk1 (lambda (self fv1) (set! forced? #t) 1) 0)]
       [m (full t)])
  (check! "thunk payload: the thunk back" (eq? t (prim:takeMVar^ m)))
  (check! "thunk payload: not forced" (not forced?)))

;; An unlifted payload passes as it is.
(let* ([bv (make-bytevector 3 7)]
       [m (full bv)])
  (check! "unlifted payload" (eq? bv (prim:takeMVar^ m))))

;;; One thread: readMVar#

(let* ([p (list 'r)]
       [m (full p)])
  (check! "read: the value" (eq? p (prim:readMVar^ m)))
  (check! "read: still full" (not (empty? m)))
  (check! "read: again" (eq? p (prim:readMVar^ m))))

;;; One thread: tryTakeMVar#

(let ([m (prim:newMVar^)])
  (check-equal! "tryTake empty: (0 0)" '(0 0) (vals (lambda () (prim:tryTakeMVar^ m))))
  (check! "tryTake empty: still empty" (empty? m)))

(let* ([p (list 'v)]
       [m (full p)]
       [r (vals (lambda () (prim:tryTakeMVar^ m)))])
  (check-equal! "tryTake full: two values" 2 (length r))
  (check-equal! "tryTake full: flag 1" 1 (car r))
  (check! "tryTake full: the value" (eq? p (cadr r)))
  (check! "tryTake full: now empty" (empty? m)))

;;; One thread: tryPutMVar#

(let* ([p (list 'v)]
       [m (prim:newMVar^)])
  (check-equal! "tryPut empty: 1" '(1) (vals (lambda () (prim:tryPutMVar^ m p))))
  (check! "tryPut empty: stored" (eq? p (prim:readMVar^ m)))
  (check-equal! "tryPut full: 0" '(0) (vals (lambda () (prim:tryPutMVar^ m 'new))))
  (check! "tryPut full: old value kept" (eq? p (prim:readMVar^ m))))

;;; One thread: tryReadMVar#

(let ([m (prim:newMVar^)])
  (check-equal! "tryRead empty: (0 0)" '(0 0) (vals (lambda () (prim:tryReadMVar^ m)))))

(let* ([p (list 'v)]
       [m (full p)]
       [r (vals (lambda () (prim:tryReadMVar^ m)))])
  (check-equal! "tryRead full: flag 1" 1 (car r))
  (check! "tryRead full: the value" (eq? p (cadr r)))
  (check-equal! "tryRead full: two values" 2 (length r))
  (check! "tryRead full: still full" (not (empty? m))))

;;; One thread: isEmptyMVar#

(check-equal! "isEmpty: full gives 0" 0 (prim:isEmptyMVar^ (full 1)))

;;; The try forms never block

(let ([m (prim:newMVar^)]
      [n (full 1)])
  (prim:tryTakeMVar^ m)
  (prim:tryPutMVar^ n 2)
  (prim:tryReadMVar^ m)
  (check! "try: main still runs" (eq? (current-thread) me))
  (check-equal! "try: not blocked" #f (thread-blocked-on me))
  (check-equal! "try: run queue empty" 0 (run-queue-length))
  (check-equal! "try: no waiter" '(0 0)
                (list (mvar-queue-length m) (mvar-queue-length n)))
  (check! "try: interrupts on" (interrupts-on?)))

;;; takeMVar# blocks

(let* ([m (prim:newMVar^)]
       [v (list 'v)]
       [got #f]
       [on? #f]
       [t (prim:fork^ (act (lambda ()
                             (set! got (prim:takeMVar^ m))
                             (set! on? (interrupts-on?)))))])
  (prim:yield^)
  (check-equal! "take blocks: status 1" 1 (thread-status t))
  (check-equal! "take blocks: threadStatus#" '(1 0 0)
                (vals (lambda () (prim:threadStatus^ t))))
  (check! "take blocks: blocked-on a waiter" (on-waiter? t m))
  (check-equal! "take blocks: run queue empty" 0 (run-queue-length))
  (check-equal! "take blocks: one waiter" 1 (mvar-queue-length m))
  (check! "take blocks: main runs" (eq? (current-thread) me))
  (prim:putMVar^ m v)
  (check-equal! "put wakes: queued" 1 (run-queue-length))
  (check-equal! "put wakes: status 0" status-running (thread-status t))
  (check-equal! "put wakes: not blocked" #f (thread-blocked-on t))
  (check-equal! "put wakes: no waiter" 0 (mvar-queue-length m))
  (check! "put wakes: the MVar stays empty (hand-off)" (empty? m))
  (check-equal! "put wakes: no barging" '(0 0) (vals (lambda () (prim:tryTakeMVar^ m))))
  (check! "put wakes: main still runs" (eq? (current-thread) me))
  (check! "take blocks: join" (join!))
  (check! "take blocks: the value (eq?)" (eq? v got))
  (check! "take blocks: interrupts on after" on?)
  (check-clean! "take blocks"))

;;; readMVar# blocks

(let* ([m (prim:newMVar^)]
       [v (list 'v)]
       [got #f]
       [t (prim:fork^ (act (lambda () (set! got (prim:readMVar^ m)))))])
  (prim:yield^)
  (check-equal! "read blocks: status 14" 14 (thread-status t))
  (check! "read blocks: blocked-on a waiter" (on-waiter? t m))
  (prim:putMVar^ m v)
  (check-equal! "read wakes: queued" 1 (run-queue-length))
  (check! "read wakes: the MVar stays full" (eq? v (prim:readMVar^ m)))
  (check! "read blocks: join" (join!))
  (check! "read blocks: the value (eq?)" (eq? v got))
  (check! "read blocks: still full" (eq? v (prim:takeMVar^ m))))

;;; Readers all woken, in GHC's order

;; r1, r2, r3 block on read, then t on take. One put wakes the
;; readers newest first (pushed at the front), then t.
(let* ([m (prim:newMVar^)]
       [v (list 'v)]
       [order '()]
       [got '()])
  (define (fork-waiter tag op)
    (prim:fork^ (act (lambda ()
                       (let ([x (op m)])
                         (set! order (cons tag order))
                         (set! got (cons x got)))))))
  (fork-waiter 'r1 prim:readMVar^)
  (fork-waiter 'r2 prim:readMVar^)
  (fork-waiter 'r3 prim:readMVar^)
  (fork-waiter 't prim:takeMVar^)
  (prim:yield^)
  (check-equal! "readers: four waiters" 4 (mvar-queue-length m))
  (prim:putMVar^ m v)
  (check-equal! "readers: all four woken" 4 (run-queue-length))
  (check! "readers: the taker emptied it" (empty? m))
  (check! "readers: join" (join!))
  (check-equal! "readers: GHC's order" '(r3 r2 r1 t) (reverse order))
  (check! "readers: all got the value" (for-all (lambda (x) (eq? x v)) got)))

(let* ([m (prim:newMVar^)]
       [n 0])
  (define (reader)
    (prim:fork^ (act (lambda () (prim:readMVar^ m) (set! n (+ n 1))))))
  (reader)
  (reader)
  (prim:yield^)
  (prim:putMVar^ m 'v)
  (check-equal! "readers only: full after" 'v (prim:readMVar^ m))
  (check! "readers only: join" (join!))
  (check-equal! "readers only: both ran" 2 n))

;; 1000 readers: one put wakes them all.
(let* ([m (prim:newMVar^)]
       [n 0])
  (let loop ([i 0])
    (when (< i 1000)
      (prim:fork^ (act (lambda () (prim:readMVar^ m) (set! n (+ n 1)))))
      (loop (+ i 1))))
  (prim:yield^)
  (check-equal! "1000 readers: queued on m" 1000 (mvar-queue-length m))
  (prim:putMVar^ m 'v)
  (check-equal! "1000 readers: all woken" 1000 (run-queue-length))
  (check! "1000 readers: join" (join!))
  (check-equal! "1000 readers: all ran" 1000 n))

;;; putMVar# blocks

(let* ([old (list 'old)]
       [new (list 'new)]
       [m (full old)]
       [done? #f]
       [t (prim:fork^ (act (lambda () (prim:putMVar^ m new) (set! done? #t))))])
  (prim:yield^)
  (check-equal! "put blocks: status 1" 1 (thread-status t))
  (check! "put blocks: blocked-on a waiter" (on-waiter? t m))
  (check! "put blocks: the old value kept" (eq? old (prim:readMVar^ m)))
  (check! "take: the old value" (eq? old (prim:takeMVar^ m)))
  (check! "take: the putter's value now" (eq? new (prim:readMVar^ m)))
  (check-equal! "take: the putter runnable" '(1 0)
                (list (run-queue-length) (thread-status t)))
  (check! "put blocks: not done yet" (not done?))
  (check! "put blocks: join" (join!))
  (check! "put blocks: done" done?))

;;; Many producers, one consumer

(let* ([m (prim:newMVar^)]
       [resumed '()])
  (let fork-loop ([i 1])
    (when (<= i 100)
      (prim:fork^ (act (lambda ()
                         (prim:putMVar^ m i)
                         (set! resumed (cons i resumed)))))
      (fork-loop (+ i 1))))
  (prim:yield^)
  (check-equal! "producers: 99 wait" 99 (mvar-queue-length m))
  (let ([got (let take-loop ([i 0] [acc '()])
               (if (= i 100)
                   (reverse acc)
                   (take-loop (+ i 1) (cons (prim:takeMVar^ m) acc))))])
    (check-equal! "producers: FIFO" (iota 100) (map (lambda (x) (- x 1)) got)))
  (check! "producers: empty after" (empty? m))
  (check! "producers: join" (join!))
  (check-equal! "producers: resumed in fork order" (iota 100)
                (map (lambda (x) (- x 1)) (reverse resumed))))

;;; Many consumers, one producer

(let* ([m (prim:newMVar^)]
       [got '()]
       [n 50]
       [barged '()])
  (let fork-loop ([i 1])
    (when (<= i n)
      (prim:fork^ (act (lambda () (set! got (cons (cons i (prim:takeMVar^ m)) got)))))
      (fork-loop (+ i 1))))
  (prim:yield^)
  (check-equal! "consumers: all wait" n (mvar-queue-length m))
  (let put-loop ([i 1])
    (when (<= i n)
      (prim:putMVar^ m i)
      (set! barged (cons (vals (lambda () (prim:tryTakeMVar^ m))) barged))
      (put-loop (+ i 1))))
  (check! "consumers: tryTake gets nothing between puts"
          (for-all (lambda (r) (equal? r '(0 0))) barged))
  (check! "consumers: join" (join!))
  (check! "consumers: consumer i gets i"
          (and (= n (length got)) (for-all (lambda (p) (= (car p) (cdr p))) got))))

;;; Ping-pong

(let* ([a (prim:newMVar^)]
       [b (prim:newMVar^)]
       [count 0])
  (prim:fork^ (act (lambda ()
                     (let loop ([i 0])
                       (when (< i 1000)
                         (prim:putMVar^ b (+ 1 (prim:takeMVar^ a)))
                         (set! count (+ count 1))
                         (loop (+ i 1)))))))
  (let ([final (let loop ([i 0] [x 0])
                (if (= i 1000)
                    x
                    (begin
                      (prim:putMVar^ a x)
                      (loop (+ i 1) (prim:takeMVar^ b)))))])
    (check-equal! "ping-pong: the last value" 1000 final))
  (check! "ping-pong: join" (join!))
  (check-equal! "ping-pong: count" 1000 count)
  (check-equal! "ping-pong: run queue empty" 0 (run-queue-length))
  (check-equal! "ping-pong: only main live" 1 (live-thread-count))
  (check-clean! "ping-pong"))

;;; The try forms with waiters

;; tryPutMVar# with a blocked taker: hands off, the MVar stays empty.
(let* ([m (prim:newMVar^)]
       [got #f])
  (prim:fork^ (act (lambda () (set! got (prim:takeMVar^ m)))))
  (prim:yield^)
  (check-equal! "tryPut to a taker: 1" '(1) (vals (lambda () (prim:tryPutMVar^ m 'v))))
  (check! "tryPut to a taker: still empty" (empty? m))
  (check! "tryPut to a taker: join" (join!))
  (check-equal! "tryPut to a taker: the value" 'v got))

;; tryTakeMVar# with a blocked putter: the old value, then the
;; putter's.
(let ([m (full 'old)])
  (prim:fork^ (act (lambda () (prim:putMVar^ m 'new))))
  (prim:yield^)
  (check-equal! "tryTake from a putter: the old value" '(1 old)
                (vals (lambda () (prim:tryTakeMVar^ m))))
  (check-equal! "tryTake from a putter: the new value" '(1 new)
                (vals (lambda () (prim:tryReadMVar^ m))))
  (check! "tryTake from a putter: join" (join!)))

;;; The shape of withHandle': mask (take, act, put). A re-entrant take
;;; inside act blocks for good (the thread guardian or the deadlock
;;; loop sees it: D295, D297).

(define (with-handle m use)
  (prim:maskAsyncExceptions^
   (lambda (s)
     (let* ([h (prim:takeMVar^ m)]
            [r (use h)])
       (prim:putMVar^ m h)
       r))))

(let ([m (full 'handle)])
  (check-equal! "withHandle: normal" '(used handle)
                (with-handle m (lambda (h) (list 'used h))))
  (check! "withHandle: full after" (eq? 'handle (prim:readMVar^ m)))
  (check-clean! "withHandle: normal"))

(let* ([m (full 'handle)]
       [r #f]
       [nested (lambda (h) (with-handle m (lambda (h2) (list h h2))))]
       [t (prim:fork^ (act (lambda () (set! r (with-handle m nested)))))])
  (prim:yield^)
  (check-equal! "withHandle re-entrant: BlockedOnMVar" '(1 0 0)
                (vals (lambda () (prim:threadStatus^ t))))
  ;; Cleanup: the inner take gets x, the outer put then blocks.
  (prim:putMVar^ m 'x)
  (prim:yield^)
  (check-equal! "withHandle cleanup: the outer put blocks" 1 (thread-status t))
  (check-equal! "withHandle cleanup: take" 'x (prim:takeMVar^ m))
  (check! "withHandle re-entrant: join" (join!))
  (check-equal! "withHandle re-entrant: the result" '(handle x) r)
  (check-equal! "withHandle re-entrant: the handle back" 'handle (prim:takeMVar^ m)))

;;; remove-from-mvar-queue! (throwTo's hook)

;; Removes t from its queue. The hook needs interrupts off, so this
;; opens the window.
(define (unqueue! t)
  (disable-interrupts)
  (let ([r (remove-from-mvar-queue! t)])
    (enable-interrupts)
    r))

;; A blocked taker: removed, still blocked; a put then stores.
(let* ([m (prim:newMVar^)]
       [got #f]
       [t (prim:fork^ (act (lambda () (set! got (prim:takeMVar^ m)))))])
  (prim:yield^)
  (check-equal! "hook: a taker removed" #t (unqueue! t))
  (check-equal! "hook: no waiter" 0 (mvar-queue-length m))
  (check! "hook: still blocked" (on-waiter? t m))
  (check-equal! "hook: twice gives #f" #f (unqueue! t))
  (prim:putMVar^ m 'v)
  (check-equal! "hook: the put stores" '(1 v) (vals (lambda () (prim:tryReadMVar^ m))))
  (check-equal! "hook: not woken" 0 (run-queue-length))
  (wake! t 'x)
  (check! "hook: join" (join!))
  (check-equal! "hook: the value S02 handed over" 'x got)
  (check! "hook: interrupts on" (interrupts-on?)))

;; Readers r1 r2 r3 (queue r3 r2 r1): remove r2 (middle), r1 (tail).
;; A later taker is appended after r3: the tail was fixed.
(let* ([m (prim:newMVar^)]
       [order '()]
       [got '()])
  (define (fork-waiter tag op)
    (prim:fork^ (act (lambda ()
                       (let ([x (op m)])
                         (set! order (cons tag order))
                         (set! got (cons (cons tag x) got)))))))
  (let* ([r1 (fork-waiter 'r1 prim:readMVar^)]
         [r2 (fork-waiter 'r2 prim:readMVar^)]
         [r3 (fork-waiter 'r3 prim:readMVar^)])
    (prim:yield^)
    (check-equal! "hook: remove the middle" #t (unqueue! r2))
    (check-equal! "hook: remove the tail" #t (unqueue! r1))
    (check-equal! "hook: one left" 1 (mvar-queue-length m))
    (fork-waiter 't prim:takeMVar^)
    (prim:yield^)
    (check-equal! "hook: append after the fixed tail" 2 (mvar-queue-length m))
    (prim:putMVar^ m 'v)
    (check! "hook: the taker got it" (empty? m))
    (wake! r1 'x1)
    (wake! r2 'x2)
    (check! "hook readers: join" (join!))
    (check-equal! "hook readers: order" '(r3 t r1 r2) (reverse order))
    (check-equal! "hook readers: values" '((r1 . x1) (r2 . x2) (r3 . v) (t . v))
                  (list-sort (lambda (a b) (string<? (symbol->string (car a))
                                                     (symbol->string (car b))))
                             got))))

;; Removing the head (a taker that is not the only waiter).
(let* ([m (prim:newMVar^)]
       [got '()])
  (define (taker tag)
    (prim:fork^ (act (lambda () (set! got (cons (cons tag (prim:takeMVar^ m)) got))))))
  (let* ([a (taker 'a)]
         [b (taker 'b)])
    (prim:yield^)
    (check-equal! "hook: remove the head" #t (unqueue! a))
    (prim:putMVar^ m 'v)
    (check! "hook head: b got it" (empty? m))
    (wake! a 'x)
    (check! "hook head: join" (join!))
    (check-equal! "hook head: values" '((a . x) (b . v))
                  (list-sort (lambda (p q) (string<? (symbol->string (car p))
                                                     (symbol->string (car q))))
                             got))))

;; A blocked putter: removed, its value dropped.
(let* ([m (full 'old)]
       [t (prim:fork^ (act (lambda () (prim:putMVar^ m 'new))))])
  (prim:yield^)
  (check-equal! "hook: a putter removed" #t (unqueue! t))
  (check-equal! "hook: the take leaves it empty" 'old (prim:takeMVar^ m))
  (check! "hook: the put dropped" (empty? m))
  (wake! t 0)
  (check! "hook putter: join" (join!)))

;; After commit (woken, not run yet): #f.
(let* ([m (prim:newMVar^)]
       [t (prim:fork^ (act (lambda () (prim:takeMVar^ m))))])
  (prim:yield^)
  (prim:putMVar^ m 'v)
  (check-equal! "hook: committed gives #f" #f (unqueue! t))
  (check-equal! "hook: not blocked gives #f" #f (unqueue! me))
  (check! "hook committed: join" (join!)))

;;; D103: a blocked thread only its MVar holds can be collected

;; The child blocks on an MVar it made. Only a weak pair holds the
;; thread after this returns.
(define (blocked-alone)
  (weak-cons (prim:fork^ (act (lambda () (prim:takeMVar^ (prim:newMVar^))))) '()))

(let ([w (blocked-alone)])
  (prim:yield^)
  (check-equal! "D103: blocked" 1 (thread-status (car w)))
  (check! "D103: the thread is collected" (thread-gone? w))
  ;; The live count still has it.
  (reset!)
  (check-equal! "D103: live 1 after the reset" 1 (live-thread-count)))

;;; A deadlock with no collection, and the stale waiter
;;; rt-util holds main (me), so no step would find it anyway.

;; Main takes an empty MVar with nothing to run: sched's Chez error,
;; in main's stack.
(let* ([m (prim:newMVar^)]
       [msg (guard (c [(error? c) (condition-message c)])
              (prim:takeMVar^ m)
              #f)])
  (check-equal! "deadlock: the error"
                "no threads to run: infinite loop or deadlock?" msg)
  (check! "deadlock: interrupts on" (interrupts-on?))
  (reset!)
  (check! "deadlock: main is current" (eq? (current-thread) me))
  (check-equal! "deadlock: main's status" status-running (thread-status me))
  (check-equal! "stale: main's waiter left in the queue" 1 (mvar-queue-length m))
  (prim:putMVar^ m 'v)
  (check-equal! "stale: the put stores" '(1 v) (vals (lambda () (prim:tryReadMVar^ m))))
  (check-equal! "stale: main not woken" '(#f 0)
                (list (thread-blocked-on me) (run-queue-length)))
  (check-equal! "stale: dropped by the walk" 0 (mvar-queue-length m))
  (check-clean! "deadlock"))

;;; The end

(base-exception-handler old-handler)
(set-scheduler-quantum! old-quantum)
(check-equal! "no Chez error in a forked thread" '() child-errors)
