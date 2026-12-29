;;; Tests for (vhc runtime thread). An rt- test: make test runs it
;;; against both variants (it uses nothing from prims).
(import (chezscheme) (tests harness) (tests rt-util) (vhc runtime thread)
        (only (vhc runtime thunk) make-thunk1 thunk-code))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime thread))))

;; The list is a contract: M4 and codegen use these names.
(check-equal! "exports"
              (sort-symbols
               '(haskell-thread? thread-id
                 thread-label thread-label-set!
                 thread-status thread-status-set!
                 thread-mask thread-mask-set!
                 thread-handlers thread-handlers-set!
                 thread-saved-head thread-saved-head-set!
                 thread-errno thread-errno-set!
                 thread-alloc-counter thread-alloc-counter-set!
                 thread-trec thread-trec-set!
                 thread-alloc-limit?
                 thread-cont thread-cont-set!
                 thread-blocked-on thread-blocked-on-set!
                 thread-wake-value thread-wake-value-set!
                 thread-pending thread-pending-set!
                 thread-blackhole thread-blackhole-set!
                 thread-metacont thread-metacont-set!
                 thread-wake-at thread-wake-at-set!
                 thread-fd thread-fd-set!
                 thread-locked? thread-locked?-set!
                 new-thread! save-alloc-counter! load-alloc-counter!
                 reset-thread-registry! drain-unreachable-threads! register-thread!
                 all-interrupts-on!
                 make-blackhole blackhole? blackhole-owner
                 make-handler-frame handler-frame? handler-frame-handler
                 handler-frame-head handler-frame-mask handler-frame-escape
                 handler-frame-depth handler-frame-outer
                 make-thrown thrown? thrown-frame thrown-payload thrown-message
                 copy-handler-frames landing-frame pop-to-frame!
                 mask-frame-tag mask-frame? splice-handler-frames!
                 make-prompt-tag prompt-tag? prompt-tag-id
                 make-prompt-frame prompt-frame? prompt-frame-tag prompt-frame-outer
                 prompt-frame-head prompt-frame-hdepth prompt-frame-mdepth
                 prompt-frame-mask prompt-frame-trec
                 make-end-of-region-frame end-of-region-frame?
                 metacont-depth push-prompt-frame! pop-prompt-frame! cut-metacont!
                 find-prompt-frame copy-prompt-frame splice-prompt-frames!
                 make-throwto-msg throwto-msg? throwto-msg-source throwto-msg-target
                 throwto-msg-payload throwto-msg-message throwto-msg-raised?
                 status-running status-blocked-on-mvar status-blocked-on-black-hole
                 status-blocked-on-mvar-read status-blocked-on-read
                 status-blocked-on-write status-blocked-on-delay
                 status-blocked-on-stm status-blocked-on-msg-throw-to
                 status-blocked-on-foreign-call
                 status-blocked-on-foreign-call-interruptible
                 status-finished status-died
                 current-thread set-current-thread!
                 prim:myThreadId^ prim:threadStatus^ prim:labelThread^
                 prim:threadLabel^ prim:listThreads^ prim:isCurrentThreadBound^
                 prim:noDuplicate^
                 prim:par^ prim:spark^ prim:getSpark^ prim:numSparks^
                 prim:setThreadAllocationCounter^
                 prim:setOtherThreadAllocationCounter^
                 rts:rts_getThreadId rts:eq_thread rts:cmp_thread
                 rts:stg_getThreadAllocationCounterzh
                 rts:stg_getOtherThreadAllocationCounterzh
                 rts:rts_enableThreadAllocationLimit
                 rts:rts_disableThreadAllocationLimit))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;; fork#, forkOn#, yield# are sched's, killThread# is async's.
(check-equal! "no fork#, forkOn#, yield#, killThread#" '()
              (filter (lambda (x) (memq x exports))
                      '(prim:fork^ prim:forkOn^ prim:yield^ prim:killThread^)))

;;; Helpers

;; The main thread is not exported: it is the current thread at start.
(define main-thread (current-thread))

;; The values of thunk f, as a list.
(define (results f) (call-with-values f list))

;;; The main thread

(check! "main is a thread" (haskell-thread? main-thread))
(check! "a bytevector is not a thread" (not (haskell-thread? (make-bytevector 0))))
(check-equal! "main id" 1 (thread-id main-thread))
(check! "current is main" (eq? (current-thread) main-thread))
(check-equal! "main label" #f (thread-label main-thread))
(check-equal! "main status" status-running (thread-status main-thread))
(check-equal! "status codes" '(0 1 2 3 4 5 6 10 11 12 14 16 17)
              (list status-running status-blocked-on-mvar
                    status-blocked-on-black-hole
                    status-blocked-on-read status-blocked-on-write
                    status-blocked-on-delay status-blocked-on-stm
                    status-blocked-on-foreign-call
                    status-blocked-on-foreign-call-interruptible
                    status-blocked-on-msg-throw-to
                    status-blocked-on-mvar-read
                    status-finished status-died))
(check-equal! "main mask" 0 (thread-mask main-thread))
(check-equal! "main handlers" '() (thread-handlers main-thread))
(check-equal! "main saved head" #f (thread-saved-head main-thread))
(check-equal! "main errno" 0 (thread-errno main-thread))
;; The field is an offset while main runs. It is seeded at load, but
;; other test files in this process may have set it: so only the
;; sign of the get is checked.
(check! "main alloc counter: get is not positive"
        (<= (rts:stg_getThreadAllocationCounterzh) 0))
(check-equal! "main trec" #f (thread-trec main-thread))
(check-equal! "thread: uid" 'vhc:thread-2 (record-type-uid (record-rtd main-thread)))

;;; new-thread!

(define t2 (new-thread!))
(define t3 (new-thread!))

;; Other tests in the same process may have made threads: check the
;; order, not the numbers.
(check! "new ids count up"
        (and (> (thread-id t2) 1) (= (thread-id t3) (+ (thread-id t2) 1))))
(check! "a new thread is not main" (not (eq? t2 main-thread)))
(check! "new-thread! keeps the current thread" (eq? (current-thread) main-thread))
(check-equal! "a new thread starts clean" (list #f 0 0 '() #f 0 0 #f)
              (list (thread-label t2) (thread-status t2) (thread-mask t2)
                    (thread-handlers t2) (thread-saved-head t2) (thread-errno t2)
                    (thread-alloc-counter t2) (thread-trec t2)))
(check-equal! "a new thread: the M4 fields are empty"
              (list #f #f 0 '() '() #f #f #f)
              (list (thread-cont t2) (thread-blocked-on t2) (thread-wake-value t2)
                    (thread-pending t2) (thread-metacont t2)
                    (thread-wake-at t2) (thread-fd t2) (thread-locked? t2)))
(check! "a new thread has its own blackhole"
        (and (blackhole? (thread-blackhole t2))
             (eq? t2 (blackhole-owner (thread-blackhole t2)))
             (not (eq? (thread-blackhole t2) (thread-blackhole t3)))))
(check! "main has its own blackhole"
        (eq? main-thread (blackhole-owner (thread-blackhole main-thread))))
(check-equal! "uid: blackhole" 'vhc:blackhole
              (record-type-uid (record-rtd (thread-blackhole t2))))

;;; myThreadId# and set-current-thread!

(check-equal! "myThreadId# is main, one value" (list main-thread)
              (results prim:myThreadId^))
(set-current-thread! t2)
(check! "myThreadId# after set-current-thread!" (eq? (prim:myThreadId^) t2))
(check! "current-thread after set-current-thread!" (eq? (current-thread) t2))
(set-current-thread! main-thread)
(check! "set back to main" (eq? (prim:myThreadId^) main-thread))

;;; threadStatus#

(check-equal! "threadStatus# of main" '(0 0 0)
              (results (lambda () (prim:threadStatus^ main-thread))))
(thread-status-set! t2 status-finished)
(check-equal! "threadStatus# finished" '(16 0 0)
              (results (lambda () (prim:threadStatus^ t2))))
(thread-status-set! t2 status-died)
(check-equal! "threadStatus# died" '(17 0 0)
              (results (lambda () (prim:threadStatus^ t2))))
(thread-status-set! t2 status-running)
(thread-locked?-set! t2 #t)
(check-equal! "threadStatus# locked" '(0 0 1)
              (results (lambda () (prim:threadStatus^ t2))))
(thread-locked?-set! t2 #f)

;;; labelThread#, threadLabel#

(check-equal! "no label" '(0 0)
              (results (lambda () (prim:threadLabel^ main-thread))))
(define worker (string->utf8 "worker"))
(check-equal! "labelThread# gives one value" 1
              (length (results (lambda () (prim:labelThread^ main-thread worker)))))
(let ([r (results (lambda () (prim:threadLabel^ main-thread)))])
  (check-equal! "label: 1 and the bytes" (list 1 worker) r)
  (check! "label: the same bytevector, no copy" (eq? (cadr r) worker)))
(define other (string->utf8 "other"))
(prim:labelThread^ main-thread other)
(check! "relabel replaces"
        (eq? other (cadr (results (lambda () (prim:threadLabel^ main-thread))))))
(thread-label-set! main-thread #f)

;;; listThreads#
;; new-thread! puts every thread in the registry. rt-thread-status.ss
;; tests it with real threads.

(let ([v (prim:listThreads^)])
  (check! "listThreads# is a vector" (vector? v))
  (check! "listThreads#: newest first, t3 t2 before main"
          (let ([ts (vector->list v)])
            (and (eq? (car ts) t3) (eq? (cadr ts) t2) (memq main-thread ts) #t)))
  (check! "listThreads#: a fresh vector" (not (eq? v (prim:listThreads^)))))
(thread-metacont-set! t2 '(m))
(reset-thread-registry! main-thread)
(let ([v (prim:listThreads^)])
  (check-equal! "reset-thread-registry!: one element" 1 (vector-length v))
  (check! "reset-thread-registry!: main" (eq? (vector-ref v 0) main-thread)))
(check-equal! "reset-thread-registry!: the others are dead (the reset rule)"
              (list status-died #f #f '())
              (list (thread-status t2) (thread-cont t2) (thread-blocked-on t2)
                    (thread-metacont t2)))
(check-equal! "reset-thread-registry!: main untouched" status-running
              (thread-status main-thread))

;;; The thread guardian (D295)

;; A thread made in a helper, so nothing holds it after.
(define (dropped-thread)
  (let ([t (new-thread!)])
    (thread-label-set! t (string->utf8 "dropped"))
    (weak-cons t '())))

(let ([w (dropped-thread)])
  (gc!)
  (let ([ts (drain-unreachable-threads!)])
    (check! "guardian: the dropped thread comes back" (and (memq (car w) ts) #t))
    (check-equal! "guardian: once" '() (drain-unreachable-threads!))
    (register-thread! (car w))
    (set! ts #f)
    (gc!)
    (check! "guardian: registered again, back again"
            (and (memq (car w) (drain-unreachable-threads!)) #t))
    (gc!)
    (check! "guardian: dropped after the drain, it is gone" (bwp-object? (car w)))))

;;; The small ones

(check-equal! "isCurrentThreadBound#" '(0) (results prim:isCurrentThreadBound^))
(check-equal! "noDuplicate# gives one value" 1 (length (results prim:noDuplicate^)))
(check-equal! "noDuplicate# changes nothing"
              (list main-thread 0 0 '())
              (list (current-thread) (thread-status main-thread)
                    (thread-mask main-thread) (thread-handlers main-thread)))

;;; RTS entries

(check-equal! "rts_getThreadId main" 1 (rts:rts_getThreadId main-thread))
(check-equal! "rts_getThreadId new" (thread-id t3) (rts:rts_getThreadId t3))
(check-equal! "eq_thread same" 1 (rts:eq_thread main-thread main-thread))
(check-equal! "eq_thread different" 0 (rts:eq_thread main-thread t2))
(check-equal! "cmp_thread same" 0 (rts:cmp_thread t2 t2))
(check-equal! "cmp_thread lower id" -1 (rts:cmp_thread main-thread t2))
(check-equal! "cmp_thread higher id" 1 (rts:cmp_thread t3 t2))

;; The allocation-limit flag: kept, never enforced.
(let ([t (new-thread!)])
  (check-equal! "alloc limit: a new thread has none" #f (thread-alloc-limit? t))
  (check-equal! "alloc limit: enable gives one value" 1
                (length (results (lambda () (rts:rts_enableThreadAllocationLimit t)))))
  (check-equal! "alloc limit: enable sets it" #t (thread-alloc-limit? t))
  (rts:rts_disableThreadAllocationLimit t)
  (check-equal! "alloc limit: disable clears it" #f (thread-alloc-limit? t))
  (check-equal! "alloc limit: other threads untouched" #f
                (thread-alloc-limit? main-thread)))

;;; Sparks

;; No pool: nothing is forced, nothing is kept.
(let ([th (make-thunk1 (lambda (self fv1) 1) 0)])
  (check-equal! "par#" '(1) (results (lambda () (prim:par^ th))))
  (check! "par#: not forced" (and (thunk-code th) #t))
  (check! "spark#: the same object" (eq? th (prim:spark^ th)))
  (check-equal! "spark#: one value" 1 (length (results (lambda () (prim:spark^ th)))))
  (check! "spark#: not forced" (and (thunk-code th) #t)))
(check-equal! "getSpark#: empty pool" '(0 0) (results prim:getSpark^))
(check-equal! "numSparks#" '(0) (results prim:numSparks^))

;;; The allocation counter

(define (get) (rts:stg_getThreadAllocationCounterzh))

;; Counts down: a live 1 MB bytevector takes about 1 MB.
(let ([c 1000000000])
  (prim:setThreadAllocationCounter^ c)
  (check! "counter: just after set, close to c" (<= (- c 65536) (get) c))
  (let ([bv (make-bytevector 1000000)])
    (check! "counter: counts down"
            (<= (- c 1500000) (get) (- c 1000000)))
    (check! "keep bv" (bytevector? bv))))

;; A GC never gives bytes back.
(let ([c 1000000000])
  (prim:setThreadAllocationCounter^ c)
  (let* ([junk (let loop ([i 0] [acc '()])
                   (if (< i 10) (loop (+ i 1) (cons (make-bytevector 1000000) acc)) acc))]
         [g1 (get)])
    ;; The junk is live until here: then the GC can free it.
    (check-equal! "junk made" 10 (length junk))
    (set! junk #f)
    (gc!)
    (check! "counter: not up after a GC" (<= (get) g1))
    (check! "counter: GC garbage was counted" (<= (get) (- c 9000000)))))

;; Set and get with the Other versions.
(let ([c 1000000000])
  (prim:setOtherThreadAllocationCounter^ c main-thread)
  (check! "other on the running thread: set is the self set"
          (<= (- c 65536) (get) c))
  (check! "other on the running thread: get is the self get"
          (<= (- c 65536) (rts:stg_getOtherThreadAllocationCounterzh main-thread) c))
  (let ([bv (make-bytevector 1000000)])
    (check! "other get counts down"
            (<= (- c 1500000) (rts:stg_getOtherThreadAllocationCounterzh main-thread)
                (- c 1000000)))
    (check! "keep bv" (bytevector? bv))))

;; Not the running thread: the raw value, no offset.
(let ([t (new-thread!)])
  (prim:setOtherThreadAllocationCounter^ 12345 t)
  (check-equal! "other thread: the field is raw" 12345 (thread-alloc-counter t))
  (check-equal! "other thread: get is raw" 12345
                (rts:stg_getOtherThreadAllocationCounterzh t))
  (let ([bv (make-bytevector 1000000)])
    (check-equal! "other thread: no offset" 12345
                  (rts:stg_getOtherThreadAllocationCounterzh t))
    (check! "keep bv" (bytevector? bv)))
  (check! "other thread: the running one is untouched"
          (not (= (thread-alloc-counter t) (thread-alloc-counter main-thread)))))

;; Int64 wrap.
(prim:setThreadAllocationCounter^ (- (expt 2 63)))
(let ([bv (make-bytevector 1000)])
  (check! "counter: wraps to Int64" (<= 1 (get) (- (expt 2 63) 1)))
  (check! "keep bv" (bytevector? bv)))

(check-equal! "set gives one value" 1
              (length (results (lambda () (prim:setThreadAllocationCounter^ 0)))))
(check-equal! "set other gives one value" 1
              (length (results (lambda ()
                                 (prim:setOtherThreadAllocationCounter^ 0 main-thread)))))
(thread-alloc-counter-set! main-thread 0)

;; save and load: raw bytes left, then an offset again.
(let ([t (new-thread!)])
  (prim:setOtherThreadAllocationCounter^ 1000000000 t)
  (load-alloc-counter! t)
  (let ([bv (make-bytevector 1000000)])
    (save-alloc-counter! t)
    (check! "save after load: the bytes allocated are counted"
            (<= (- 1000000000 1500000) (thread-alloc-counter t) (- 1000000000 1000000)))
    (check! "keep bv" (bytevector? bv))))

;;; The mutable slots

(thread-mask-set! main-thread 2)
(check-equal! "mask" 2 (thread-mask main-thread))
(thread-errno-set! main-thread 11)
(check-equal! "errno" 11 (thread-errno main-thread))
(thread-alloc-counter-set! main-thread (- (expt 2 63)))
(check-equal! "alloc counter, a bignum" (- (expt 2 63))
              (thread-alloc-counter main-thread))
(thread-handlers-set! main-thread '(a b))
(check-equal! "handlers" '(a b) (thread-handlers main-thread))
(thread-saved-head-set! main-thread 'head)
(check-equal! "saved head" 'head (thread-saved-head main-thread))

;; The M4 fields, on a fresh thread.
(let ([t (new-thread!)])
  (thread-cont-set! t 'k)
  (thread-blocked-on-set! t 'delay)
  (thread-wake-value-set! t 42)
  (thread-pending-set! t '(e))
  (thread-blackhole-set! t 'bh)
  (thread-metacont-set! t '(m))
  (thread-wake-at-set! t 7)
  (thread-fd-set! t 3)
  (thread-locked?-set! t #t)
  (check-equal! "the M4 fields are mutable" '(k delay 42 (e) bh (m) 7 3 #t)
                (list (thread-cont t) (thread-blocked-on t) (thread-wake-value t)
                      (thread-pending t) (thread-blackhole t) (thread-metacont t)
                      (thread-wake-at t) (thread-fd t) (thread-locked? t))))

(thread-mask-set! main-thread 0)
(thread-errno-set! main-thread 0)
(thread-alloc-counter-set! main-thread 0)
(thread-handlers-set! main-thread '())
(thread-saved-head-set! main-thread #f)
(check-equal! "main restored" (list #f 0 0 '() #f 0 0)
              (list (thread-label main-thread) (thread-status main-thread)
                    (thread-mask main-thread) (thread-handlers main-thread)
                    (thread-saved-head main-thread) (thread-errno main-thread)
                    (thread-alloc-counter main-thread)))

;;; The handler stack's records

(let* ([k (lambda (x) x)]
       [f (make-handler-frame 'h 'head 2 k 0 '(outer))]
       [th (make-thrown f 'payload "msg")])
  (check! "handler-frame?" (handler-frame? f))
  (check-equal! "handler-frame-handler" 'h (handler-frame-handler f))
  (check-equal! "handler-frame-head" 'head (handler-frame-head f))
  (check-equal! "handler-frame-mask" 2 (handler-frame-mask f))
  (check! "handler-frame-escape" (eq? k (handler-frame-escape f)))
  (check-equal! "handler-frame-depth" 0 (handler-frame-depth f))
  (check-equal! "handler-frame-outer" '(outer) (handler-frame-outer f))
  (check! "thrown?" (thrown? th))
  (check! "thrown-frame" (eq? f (thrown-frame th)))
  (check-equal! "thrown-payload" 'payload (thrown-payload th))
  (check-equal! "thrown-message" "msg" (thrown-message th))
  (check! "a frame is not thrown?" (not (thrown? f)))
  (check! "a thrown is not handler-frame?" (not (handler-frame? th)))
  (check! "a pair is not thrown?" (not (thrown? (cons 1 2))))
  (check! "a procedure is not thrown?" (not (thrown? k)))
  (check! "handler-frame: sealed" (record-type-sealed? (record-rtd f)))
  (check! "thrown: sealed" (record-type-sealed? (record-rtd th)))
  (check-equal! "handler-frame: uid" 'vhc:handler-frame-4
                (record-type-uid (record-rtd f)))
  (check-equal! "thrown: uid" 'vhc:thrown (record-type-uid (record-rtd th)))
  (check! "handler-frame: immutable"
          (not (exists (lambda (i) (record-field-mutable? (record-rtd f) i))
                       (iota (vector-length (record-type-field-names (record-rtd f)))))))
  (check! "landing-frame: a thrown's frame" (eq? f (landing-frame main-thread th)))
  (thread-handlers-set! main-thread (list 'top f))
  (check-equal! "landing-frame: else the top one" 'top (landing-frame main-thread 7))
  (thread-handlers-set! main-thread '()))

;;; copy-handler-frames, pop-to-frame!

(let* ([k (lambda (x) x)]
       [f2 (make-handler-frame 'h2 'head2 2 k 1 '(o2))]
       [f1 (make-handler-frame 'h1 'head1 0 k 2 (list f2))]
       [hs '(base)]
       [cs (copy-handler-frames (list f1 f2) '(new1 new2) '(1 0) 3 hs)])
  (check-equal! "copy-handler-frames: two copies on hs" 3 (length cs))
  (check! "copy-handler-frames: hs is the tail" (eq? hs (cddr cs)))
  (check-equal! "copy-handler-frames: fields"
                '((h1 new1 1 5) (h2 new2 0 4))
                (map (lambda (c) (list (handler-frame-handler c) (handler-frame-head c)
                                       (handler-frame-mask c) (handler-frame-depth c)))
                     (list (car cs) (cadr cs))))
  (check! "copy-handler-frames: escapes kept"
          (for-all (lambda (c) (eq? k (handler-frame-escape c)))
                   (list (car cs) (cadr cs))))
  (check! "copy-handler-frames: outers chained"
          (and (eq? (cdr cs) (handler-frame-outer (car cs)))
               (eq? hs (handler-frame-outer (cadr cs)))))
  (check-equal! "copy-handler-frames: the originals untouched"
                '((head1 0 2) (head2 2 1))
                (map (lambda (f) (list (handler-frame-head f) (handler-frame-mask f)
                                       (handler-frame-depth f)))
                     (list f1 f2)))
  (check-equal! "copy-handler-frames: none" hs (copy-handler-frames '() '() '() 3 hs))
  ;; pop-to-frame!: handlers to the outer, the metacont cut to depth.
  (let* ([t (new-thread!)]
         [p1 (make-prompt-frame 'a 'o #f 0 1 0 #f)]
         [p2 (make-prompt-frame 'b 'o #f 0 2 0 #f)]
         [p3 (make-prompt-frame 'c 'o #f 0 3 0 #f)])
    (thread-handlers-set! t cs)
    (thread-metacont-set! t (list p3 p2 p1))
    (pop-to-frame! t (cadr cs))
    (check! "pop-to-frame!: the frame's outer" (eq? hs (thread-handlers t)))
    (check-equal! "pop-to-frame!: cut to depth 4: nothing goes" 3
                  (length (thread-metacont t)))
    (thread-handlers-set! t cs)
    (pop-to-frame! t (make-handler-frame 'h 'x 0 k 1 '()))
    (check-equal! "pop-to-frame!: cut to depth 1" (list p1) (thread-metacont t))))

;;; Mask frames and the splice helpers (D302)

(let* ([k (lambda (x) x)]
       [m (make-handler-frame mask-frame-tag 'hd 0 #f 1 '())]
       [c (make-handler-frame 'h 'hd 0 k 1 '())]
       [stm (make-handler-frame (make-prompt-tag 9) 'hd 0 k 1 '())])
  (check-equal! "mask-frame?: mask, catch, other tag" '(#t #f #f)
                (map mask-frame? (list m c stm)))
  (check-equal! "mask-frame-tag: uid" 'vhc:mask-frame-mark
                (record-type-uid (record-rtd mask-frame-tag)))
  (check! "mask-frame-tag: sealed" (record-type-sealed? (record-rtd mask-frame-tag))))

(let* ([k (lambda (x) x)]
       [t (new-thread!)]
       [base (make-handler-frame 'b 'hb 0 k 0 '())]
       [f2 (make-handler-frame 'h2 'head2 2 k 1 '(o2))]
       [f1 (make-handler-frame mask-frame-tag 'head1 0 #f 2 (list f2))])
  (thread-handlers-set! t (list base))
  (disable-interrupts)
  (splice-handler-frames! t (list f1 f2) '(n1 n2) '(1 2) 10)
  (enable-interrupts)
  (let ([hs (thread-handlers t)])
    (check-equal! "splice-handler-frames!: fields, top first"
                  '((#t n1 1 12) (#f n2 2 11) (#f hb 0 0))
                  (map (lambda (f) (list (mask-frame? f) (handler-frame-head f)
                                         (handler-frame-mask f) (handler-frame-depth f)))
                       hs))
    (check! "splice-handler-frames!: outers chained onto the list"
            (and (eq? (cdr hs) (handler-frame-outer (car hs)))
                 (eq? (cddr hs) (handler-frame-outer (cadr hs)))
                 (eq? base (caddr hs))))))

;;; The metacontinuation's records and helpers

;; The 7 fields of a prompt frame, as a list.
(define (prompt-frame-fields frame)
  (list (prompt-frame-tag frame) (prompt-frame-outer frame) (prompt-frame-head frame)
        (prompt-frame-hdepth frame) (prompt-frame-mdepth frame) (prompt-frame-mask frame)
        (prompt-frame-trec frame)))

;; splice-prompt-frames! (D302).
(let* ([k (lambda (x) x)]
       [t (new-thread!)]
       [base (make-prompt-frame (make-prompt-tag 1) k #f 0 1 0 #f)]
       [p2 (make-prompt-frame (make-prompt-tag 2) k 'o2 1 1 0 'tr)]
       [p1 (make-prompt-frame (make-prompt-tag 3) k 'o1 2 2 0 'tr)])
  (thread-metacont-set! t (list base))
  (disable-interrupts)
  (splice-prompt-frames! t (list p1 p2) '(h1 h2) '(2 1) 'trec 5 1)
  (enable-interrupts)
  (check-equal! "splice-prompt-frames!: bottom first, fields"
                '((3 h1 7 3 2 trec) (2 h2 6 2 1 trec) (1 #f 0 1 0 #f))
                (map (lambda (f)
                       (cons (prompt-tag-id (prompt-frame-tag f))
                             (cddr (prompt-frame-fields f))))
                     (thread-metacont t))))

(let* ([tag (make-prompt-tag 5)]
       [k (lambda (x) x)]
       [f (make-prompt-frame tag k 'head 2 1 0 'trec)]
       [e (make-end-of-region-frame k 'head 3 2 1 #f)])
  (check! "prompt-tag?" (prompt-tag? tag))
  (check-equal! "prompt-tag-id" 5 (prompt-tag-id tag))
  (check! "a pair is not prompt-tag?" (not (prompt-tag? (cons 1 2))))
  (check-equal! "prompt-tag: uid" 'vhc:prompt-tag (record-type-uid (record-rtd tag)))
  (check! "prompt-tag: sealed" (record-type-sealed? (record-rtd tag)))
  (check-equal! "prompt-frame: fields" (list tag k 'head 2 1 0 'trec)
                (prompt-frame-fields f))
  (check! "prompt-frame?"
          (and (prompt-frame? f) (prompt-frame? e) (not (prompt-frame? tag))))
  (check-equal! "prompt-frame: uid" 'vhc:prompt-frame (record-type-uid (record-rtd f)))
  (check! "prompt-frame: sealed" (record-type-sealed? (record-rtd f)))
  (check! "prompt-frame: immutable"
          (not (exists (lambda (i) (record-field-mutable? (record-rtd f) i))
                       (iota (vector-length (record-type-field-names (record-rtd f)))))))
  (check-equal! "end-of-region-frame?" '(#t #f) (map end-of-region-frame? (list e f)))
  (check-equal! "end-of-region frame: tag id 0" 0 (prompt-tag-id (prompt-frame-tag e)))
  (check-equal! "end-of-region frame: fields" (list k 'head 3 2 1 #f)
                (cdr (prompt-frame-fields e)))
  ;; copy-prompt-frame
  (let ([c (copy-prompt-frame f 'h2 2 'tr2 10 20)])
    (check-equal! "copy-prompt-frame: fields" (list tag k 'h2 12 21 2 'tr2)
                  (prompt-frame-fields c))
    (check-equal! "copy-prompt-frame: the original untouched"
                  (list tag k 'head 2 1 0 'trec)
                  (prompt-frame-fields f)))
  ;; The list helpers, on a fresh thread, in a window.
  (let* ([t (new-thread!)]
         [tag2 (make-prompt-tag 6)]
         [f1 (make-prompt-frame tag k #f 0 1 0 #f)]
         [f2 (make-prompt-frame tag2 k #f 0 2 0 #f)]
         [f3 (make-prompt-frame tag k #f 0 3 0 #f)])
    (check-equal! "metacont-depth: none" 0 (metacont-depth t))
    (disable-interrupts)
    (push-prompt-frame! t f1)
    (push-prompt-frame! t f2)
    (push-prompt-frame! t f3)
    (let* ([d (metacont-depth t)]
           [r1 (call-with-values (lambda () (find-prompt-frame t tag)) list)]
           [r2 (call-with-values (lambda () (find-prompt-frame t tag2)) list)]
           [r3 (call-with-values (lambda () (find-prompt-frame t (make-prompt-tag 7)))
                 list)]
           [popped (pop-prompt-frame! t)]
           [after-pop (thread-metacont t)])
      (cut-metacont! t 1)
      (let ([after-cut (thread-metacont t)])
        (cut-metacont! t 0)
        (let ([after-cut0 (thread-metacont t)])
          (enable-interrupts)
          (check-equal! "metacont-depth: the top's mdepth" 3 d)
          (check! "find-prompt-frame: the innermost, nothing above"
                  (and (eq? (car r1) f3) (null? (cadr r1))))
          (check! "find-prompt-frame: the frames above, top first"
                  (and (eq? (car r2) f2) (equal? (cadr r2) (list f3))))
          (check-equal! "find-prompt-frame: none" '(#f ()) r3)
          (check! "pop-prompt-frame!: the top" (eq? popped f3))
          (check! "pop-prompt-frame!: the rest" (equal? after-pop (list f2 f1)))
          (check! "cut-metacont!: to depth 1" (equal? after-cut (list f1)))
          (check-equal! "cut-metacont!: to 0" '() after-cut0))))
    (check! "pop-prompt-frame!: none is a Chez error"
            (chez-error? (lambda () (disable-interrupts) (pop-prompt-frame! t))))
    (check! "pop-prompt-frame!: interrupts on after the error" (interrupts-on?))))

;;; The async exception entry

(let ([m (make-throwto-msg 'src main-thread 'payload "msg" #t)])
  (check! "throwto-msg?" (throwto-msg? m))
  (check-equal! "throwto-msg-source" 'src (throwto-msg-source m))
  (check! "throwto-msg-target" (eq? main-thread (throwto-msg-target m)))
  (check-equal! "throwto-msg-payload" 'payload (throwto-msg-payload m))
  (check-equal! "throwto-msg-message" "msg" (throwto-msg-message m))
  (check-equal! "throwto-msg-raised?" #t (throwto-msg-raised? m))
  (check! "a pair is not throwto-msg?" (not (throwto-msg? (cons 1 2))))
  (check! "throwto-msg: sealed" (record-type-sealed? (record-rtd m)))
  (check-equal! "throwto-msg: uid" 'vhc:throwto-msg-2 (record-type-uid (record-rtd m)))
  (check! "throwto-msg: immutable"
          (not (exists (lambda (i) (record-field-mutable? (record-rtd m) i))
                       '(0 1 2 3 4)))))
