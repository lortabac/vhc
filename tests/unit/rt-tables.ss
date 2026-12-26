;;; The interrupt windows of the runtime's shared tables (Note [RTS
;;; state windows] in vhc/runtime/rts.sls): stable pointers and names,
;;; the SPT, the ffi caches, file locks, signal actions, arenas, weak
;;; pointers, the stores, the pinned table and the thread registry. An
;;; rt- test: make test runs it against both variants.
;;;
;;; A. Interference: a timer handler stands in for another thread. It
;;;    fires every 1..53 ticks (a fixed sequence) and does its own op
;;;    on the same table. Then the invariants are checked.
;;; B. Broken copies: each library is read, renamed, has every
;;;    (disable-interrupts) and (enable-interrupts) turned into
;;;    (void), and is compiled in memory like the build. Each case
;;;    must find no violation in the real library and at least one in
;;;    its broken copy. So the test can fail.
;;; C. A -C0 stress with 8 threads on the real libraries.
;;; D. The error paths leave interrupts on.
;;; E. C finalizers in threads: the timer must not switch inside a
;;;    callback (Note [C finalizers run atomically] in
;;;    vhc/runtime/weak.sls).
;;;
;;; Every case also checks that interrupts are on after it: an
;;; unbalanced window would only show as a lack of preemption.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime sched)
        (vhc runtime control)
        (vhc runtime thread)
        (vhc runtime prims)
        (vhc runtime stable)
        (vhc runtime spt)
        (vhc runtime ffi)
        (vhc runtime weak)
        (vhc runtime rts)
        (only (vhc runtime platform) stg-sig-dfl stg-sig-ign stg-sig-han stg-sig-rst))

(check-build-level!)

;;; Interference

;; Runs (op i) for i from 0 to n-1, with the timer handler running
;; (other k), k = 0, 1, ..., every 1..span ticks. The tick sequence is
;; fixed (an LCG), so a run is repeatable up to collections. Returns
;; how many times the handler ran.
(define (interfere n span op other)
  (let ([saved (timer-interrupt-handler)] [seed 12345] [k 0])
    (define (next!)
      (set! seed (modulo (+ (* seed 1103515245) 12345) 2147483648))
      (+ 1 (modulo (quotient seed 65536) span)))
    (dynamic-wind
     (lambda ()
       (timer-interrupt-handler
        (lambda ()
          (other k)
          (set! k (+ k 1))
          (set-timer (next!))))
       (set-timer (next!)))
     (lambda ()
       (let loop ([i 0])
         (when (< i n)
           (op i)
           (loop (+ i 1)))))
     (lambda ()
       (set-timer 0)
       (timer-interrupt-handler saved)))
    k))

;; Does (f) raise? Any condition.
(define (raises? f)
  (guard (c [else #t]) (f) #f))

;;; Broken copies

;; The library at path, renamed to name, with every window turned
;; into (void), and then each (old . new) of edits replaced. The
;; numbers of disables and enables replaced must be as given, so a
;; change to the windows updates this test. Returns its environment.
(define (broken-copy path name disables enables edits)
  (let* ([source (with-input-from-file path read)]
         [named (cons* 'library name (cddr source))]
         [d (replace named '(disable-interrupts) '(void))]
         [e (replace (car d) '(enable-interrupts) '(void))]
         [edited (fold-left (lambda (form ed)
                              (let ([r (replace form (car ed) (cdr ed))])
                                (check-equal! (format "~a: edit ~s" path (car ed))
                                              1 (cdr r))
                                (car r)))
                            (car e) edits)])
    (check-equal! (format "~a: windows stripped" path)
                  (list disables enables) (list (cdr d) (cdr e)))
    (compile-copy edited)))

;; Checks count-violations (a procedure of an environment that returns the
;; violations) against the real library real and its broken copy. A
;; broken copy that is #f is skipped: the case is defensive. Gives
;; the broken copy's count, for the report.
(define (check-case! label count-violations real broken)
  (let ([v (count-violations real)])
    (check-equal! (string-append label ": real, no violation") 0 v)
    (check! (string-append label ": real, interrupts on") (interrupts-on?)))
  (if broken
      (let ([v (count-violations broken)])
        (printf "~a: broken copy, ~a violations\n" label v)
        (check! (string-append label ": broken copy fails") (> v 0))
        (check! (string-append label ": broken, interrupts on") (interrupts-on?))
        v)
      0))

(define (lib name) (environment name))

;;; Stable pointers
;; op: make a kept pointer, then make and free a temporary one. The
;; handler does the same. From 64 slots the table grows about ten
;; times. Every kept pointer must deref to its object, and be unique.

(define (stable-ptrs env)
  (let ([mk (eval 'prim:makeStablePtr^ env)]
        [deref (eval 'prim:deRefStablePtr^ env)]
        [free (eval 'rts:hs_free_stable_ptr env)]
        [kept '()]
        [bad 0])
    (define (one! tag i)
      (let* ([x (cons tag i)] [p (mk x)] [tmp (mk 'tmp)])
        (when (raises? (lambda () (free tmp)))
          (set! bad (+ bad 1)))
        (set! kept (cons (cons p x) kept))))
    (interfere 20000 53 (lambda (i) (one! 'op i)) (lambda (k) (one! 'h k)))
    (let ([seen (make-eqv-hashtable)])
      (for-each (lambda (e)
                  (let ([p (car e)])
                    (unless (guard (c [else #f]) (eq? (deref p) (cdr e)))
                      (set! bad (+ bad 1)))
                    (when (hashtable-contains? seen p)
                      (set! bad (+ bad 1)))
                    (hashtable-set! seen p #t)))
                kept)
      (for-each (lambda (e) (guard (c [else (void)]) (free (car e)))) kept)
      bad)))

(define broken-stable
  (broken-copy "vhc/runtime/stable.sls" '(tests broken stable) 3 3 '()))

(check-case! "stable pointers" stable-ptrs (lib '(vhc runtime stable)) broken-stable)

;;; Stable names
;; op: name a new object. The handler names the object op is naming.
;; Each object must have one name.

(define (stable-names env)
  (let ([name (eval 'prim:makeStableName^ env)]
        [current #f]
        [kept '()]
        [bad 0])
    (interfere 200000 53
               (lambda (i)
                 (let ([x (list i)])
                   (set! current x)
                   (let ([sn (name x)])
                     (set! kept (cons (cons x sn) kept)))))
               (lambda (k)
                 (let ([x current])
                   (when x
                     (let ([sn (name x)])
                       (set! kept (cons (cons x sn) kept)))))))
    (for-each (lambda (e)
                (unless (eq? (name (car e)) (cdr e))
                  (set! bad (+ bad 1))))
              kept)
    bad))

(check-case! "stable names" stable-names (lib '(vhc runtime stable)) broken-stable)

;;; The SPT
;; op: insert (i, 0). The handler inserts (k, 1). Every key must be
;; found through a pinned 16-byte key, and deref to its value. The
;; count and hs_spt_keys must give the total.

(define (spt env)
  (let ([insert! (eval 'spt-insert! env)]
        [lookup (eval 'rts:hs_spt_lookup env)]
        [count (eval 'rts:hs_spt_key_count env)]
        [keys (eval 'rts:hs_spt_keys env)]
        [reset! (eval 'reset-spt-for-tests! env)]
        [kept '()]
        [bad 0])
    (reset!)
    (interfere 20000 53
               (lambda (i)
                 (let ([v (vector 'op i)])
                   (insert! i 0 v)
                   (set! kept (cons (cons (cons i 0) v) kept))))
               (lambda (k)
                 (let ([v (vector 'h k)])
                   (insert! k 1 v)
                   (set! kept (cons (cons (cons k 1) v) kept)))))
    (let ([block (make-pinned-bytevector 16)] [total (length kept)])
      (for-each (lambda (e)
                  (bytevector-u64-native-set! block 0 (caar e))
                  (bytevector-u64-native-set! block 8 (cdar e))
                  (let ([sp (lookup (pinned-bytevector-address block))])
                    (unless (and (> sp 0) (eq? (prim:deRefStablePtr^ sp) (cdr e)))
                      (set! bad (+ bad 1)))))
                kept)
      (unless (= (count) total) (set! bad (+ bad 1)))
      (let* ([buf (foreign-alloc (* 8 (+ total 1)))]
             [m (keys buf (+ total 1))])
        (foreign-free buf)
        (unless (= m total) (set! bad (+ bad 1))))
      (reset!)
      bad)))

(check-case! "spt" spt (lib '(vhc runtime spt))
             (broken-copy "vhc/runtime/spt.sls" '(tests broken spt) 3 4 '()))

;;; The ffi cache
;; Signatures of a C function, never called: 2 results times 157 arg
;; lists. op asks for each in turn, and the handler asks for the one
;; op is on. Both must get the procedure the cache keeps: one
;; procedure per signature.
;; Defensive on 10.4.1: eval makes thousands of interrupt checks, but
;; a fire between the eval and the set is harmless, as cache! looks
;; again, and no fire was seen inside the generic set itself. So the
;; broken copy did not fail (0 of 156 signatures, with the timer at
;; every check). Only the real library is checked.

(define arg-reps '(int int8 int16 int32 word word8 word16 word32 addr float double
                   unlifted))

(define signatures
  (let ([args (append (list '())
                      (map list arg-reps)
                      (apply append
                             (map (lambda (a) (map (lambda (b) (list a b)) arg-reps))
                                  arg-reps)))])
    (list->vector
     (apply append (map (lambda (res) (map (lambda (a) (cons res a)) args))
                        '(int void))))))

(define (ffi-cache name)
  (lambda (env)
    (let* ([fpf (eval 'foreign-procedure-for env)]
           [n (vector-length signatures)]
           [current #f]
           [got '()]
           [bad 0])
      (define (get! j)
        (let* ([s (vector-ref signatures j)]
               [p (fpf name (cdr s) (car s))])
          (set! got (cons (cons j p) got))))
      (interfere n 53
                 (lambda (i) (set! current i) (get! i))
                 (lambda (k) (when current (get! current))))
      (for-each (lambda (e)
                  (let ([s (vector-ref signatures (car e))])
                    (unless (eq? (cdr e) (fpf name (cdr s) (car s)))
                      (set! bad (+ bad 1)))))
                got)
      bad)))

(check-case! "ffi cache" (ffi-cache "abs") (lib '(vhc runtime ffi)) #f)

;;; The broken rts copy: foreign-free is a fake that only logs, so a
;;; double free of an arena does not crash the process.

(define fake-frees 0)
(define (fake-free! a) (set! fake-frees (+ fake-frees 1)))

(define broken-rts
  (broken-copy "vhc/runtime/rts.sls" '(tests broken rts) 10 12
               (list (cons '(for-each foreign-free blocks)
                           `(for-each (quote ,fake-free!) blocks)))))

(define real-rts (lib '(vhc runtime rts)))

;;; File locks
;; op: take the writer lock with id 1, then drop it. The handler takes
;; it with id 2 and holds it until its next run. Never two writers; at
;; the end a fresh writer gets the lock.

(define (file-locks dev)
  (lambda (env)
    (let ([lock (eval 'rts:lockFile env)]
          [unlock (eval 'rts:unlockFile env)]
          [h-holds? #f]
          [bad 0])
      (interfere 100000 53
                 (lambda (i)
                   (when (= (lock 1 dev 1 1) 0)
                     (when h-holds? (set! bad (+ bad 1)))
                     (unlock 1)))
                 (lambda (k)
                   (if h-holds?
                       (begin (set! h-holds? #f) (unlock 2))
                       (when (= (lock 2 dev 1 1) 0)
                         (set! h-holds? #t)))))
      (when h-holds? (unlock 2))
      ;; Nothing left for ids 1 and 2.
      (let loop ([id 1])
        (when (<= id 2)
          (if (= (unlock id) 0)
              (begin (set! bad (+ bad 1)) (loop id))
              (loop (+ id 1)))))
      (if (= (lock 3 dev 1 1) 0)
          (unlock 3)
          (set! bad (+ bad 1)))
      bad)))

(check-case! "file locks" (file-locks -7001) real-rts broken-rts)

;;; Signal actions
;; op installs IGN for signal 10; the handler installs DFL, HAN and
;; RST in turn. Each install returns the action the one before it
;; set: so each action is returned as many times as it was set (plus
;; DFL at the start, less the last one). The broken copy loses the
;; handler's install when it lands between the ref and the set: that
;; action is set but never returned. The handler's actions differ
;; from one to the next, so a lost one never equals the one before.

(define (signals env)
  (let ([install (eval 'rts:stg_sig_install env)]
        [reset! (eval 'reset-signals-for-tests! env)]
        [returned (make-vector 5 0)]
        [set (make-vector 5 0)]
        [handler-actions (vector stg-sig-dfl stg-sig-han stg-sig-rst)])
    (define (ix v) (- -1 v))
    (define (one! spi)
      (let ([old (install 10 spi 0)])
        (vector-set! returned (ix old) (+ 1 (vector-ref returned (ix old))))
        (vector-set! set (ix spi) (+ 1 (vector-ref set (ix spi))))))
    (reset!)
    (interfere 100000 53
               (lambda (i) (one! stg-sig-ign))
               (lambda (k) (one! (vector-ref handler-actions (modulo k 3)))))
    ;; The last install reads the final action; its own action is
    ;; never returned. DFL is there at the start.
    (one! stg-sig-ign)
    (vector-set! set (ix stg-sig-dfl) (+ 1 (vector-ref set (ix stg-sig-dfl))))
    (vector-set! set (ix stg-sig-ign) (- (vector-ref set (ix stg-sig-ign)) 1))
    (reset!)
    (let loop ([j 0] [bad 0])
      (if (= j 5)
          bad
          (loop (+ j 1) (+ bad (abs (- (vector-ref returned j) (vector-ref set j)))))))))

(check-case! "signals" signals real-rts broken-rts)

;;; Arenas
;; op: a new arena, 8 bytes from it, then it is shared and freed. The
;; handler frees the shared one, or does the same as op on its own.
;; Both take 24 bytes from a long-lived arena too. Handles are unique,
;; each arena is freed once, and the 24-byte pieces don't overlap.

(define (arenas env)
  (let ([new (eval 'rts:newArena env)]
        [alloc (eval 'rts:arenaAlloc env)]
        [free (eval 'rts:arenaFree env)]
        [handles (make-eqv-hashtable)]
        [frees (make-eqv-hashtable)]
        [pieces '()]
        [shared #f]
        [bad 0])
    (let ([long-lived (new)])
      (define (free! h)
        (unless (raises? (lambda () (free h)))
          (hashtable-update! frees h (lambda (n) (+ n 1)) 0)))
      (define (one!)
        (let ([h (new)])
          (when (hashtable-contains? handles h) (set! bad (+ bad 1)))
          (hashtable-set! handles h #t)
          (alloc h 8)
          (let ([p (alloc long-lived 24)])
            (set! pieces (cons p pieces)))
          h))
      (interfere 30000 53
                 (lambda (i)
                   (let ([h (one!)])
                     (set! shared h)
                     (free! h)))
                 (lambda (k)
                   (if (even? k)
                       (let ([h shared])
                         (when h
                           (set! shared #f)
                           (free! h)))
                       (free! (one!)))))
      (free long-lived)
      (let-values ([(ks vs) (hashtable-entries frees)])
        (vector-for-each (lambda (n) (unless (= n 1) (set! bad (+ bad 1)))) vs))
      (let loop ([ps (list-sort < pieces)])
        (when (and (pair? ps) (pair? (cdr ps)))
          (when (< (cadr ps) (+ (car ps) 24)) (set! bad (+ bad 1)))
          (loop (cdr ps))))
      bad)))

(check-case! "arenas" arenas real-rts broken-rts)
(printf "arenas: fake frees ~a\n" fake-frees)

;;; Weak pointers
;; op: a weak on a kept key, half with no finalizer, set as the
;; latest. Then, by i mod 4: a finalizeWeak#; a C finalizer and a
;; deRefWeak#; a C finalizer and a finalizeWeak#; a deRefWeak#. The
;; handler adds a C finalizer to the latest weak, or finalizes it. At
;; the end every weak is finalized. Each Haskell finalizer is handed
;; out at most once, each C finalizer added with result 1 runs
;; exactly once, and no other runs. The broken copy fails when an add
;; lands inside the unlink of a finalizeWeak# of a weak with no cell:
;; the add makes a new cell, the finalize misses it, and the C
;; finalizer never runs.

;; Counts of runs by ptr, for the C entry point below.
(define c-runs (make-vector 1 0))

;; A C entry point that counts its arg. Locked for good.
(define c-count
  (let ([c (foreign-callable
            (lambda (p) (vector-set! c-runs p (+ 1 (vector-ref c-runs p))))
            (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

(define (weaks env)
  (let* ([mk (eval 'prim:mkWeak^ env)]
         [mk-no (eval 'prim:mkWeakNoFinalizer^ env)]
         [add-c (eval 'prim:addCFinalizerToWeak^ env)]
         [deref (eval 'prim:deRefWeak^ env)]
         [finalize (eval 'prim:finalizeWeak^ env)]
         [n 20000]
         [keys '()]
         [weaks '()]
         [latest #f]
         [handed (make-eq-hashtable)]
         [expected (make-vector (+ (* 2 n) 2) 0)]
         [bad 0])
    (define (fin! w)
      (let-values ([(flag f) (finalize w)])
        (when (= flag 1)
          (hashtable-update! handed f (lambda (c) (+ c 1)) 0))))
    (define (add! w p)
      (when (= (add-c c-count p 0 0 w) 1)
        (vector-set! expected p (+ 1 (vector-ref expected p)))))
    (define (deref! w)
      (when (raises? (lambda () (deref w))) (set! bad (+ bad 1))))
    (set! c-runs (make-vector (+ (* 2 n) 2) 0))
    (interfere n 53
               (lambda (i)
                 (let* ([k (list i)]
                        [w (if (< (modulo i 4) 2) (mk-no k 'v) (mk k 'v (list 'f i)))])
                   (set! keys (cons k keys))
                   (set! weaks (cons w weaks))
                   (set! latest w)
                   (case (modulo i 4)
                     [(0) (fin! w)]
                     [(1) (add! w (+ (* 2 i) 1)) (deref! w)]
                     [(2) (add! w (+ (* 2 i) 1)) (fin! w)]
                     [else (deref! w)])))
               (lambda (k)
                 (let ([w latest])
                   (when (and w (< k n))
                     (if (even? k)
                         (add! w (+ (* 2 k) 2))
                         (fin! w))
                     (deref! w)))))
    (for-each fin! weaks)
    (let-values ([(ks vs) (hashtable-entries handed)])
      (vector-for-each (lambda (c) (unless (= c 1) (set! bad (+ bad 1)))) vs))
    (let loop ([p 0])
      (when (< p (vector-length expected))
        (unless (= (vector-ref expected p) (vector-ref c-runs p))
          (set! bad (+ bad 1)))
        (loop (+ p 1))))
    (keep-live keys)
    bad))

(define broken-weak
  (broken-copy "vhc/runtime/weak.sls" '(tests broken weak) 9 12 '()))

(check-case! "weak" weaks (lib '(vhc runtime weak)) broken-weak)

;;; The value lives through the C finalizers
;; finalizeWeak# runs the C finalizers after its window. The value,
;; held only by the cell's keep, must still be alive in them (GHC
;; #10904). The C finalizer collects and looks at a Chez weak pair on
;; the value.

(define value-pair #f)
(define value-alive-in-c #f)

(define c-check
  (let ([c (foreign-callable
            (lambda (p)
              (gc!)
              (set! value-alive-in-c (not (bwp-object? (car value-pair)))))
            (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

;; A weak on k whose value only the weak holds, with c-check as its C
;; finalizer.
(define (weak-with-lone-value k)
  (let* ([v (list 'value)]
         [w (prim:mkWeak^ k v #f)])
    (set! value-pair (weak-cons v '()))
    (prim:addCFinalizerToWeak^ c-check 0 0 0 w)
    w))

(let* ([k (list 'key)]
       [w (weak-with-lone-value k)])
  (prim:finalizeWeak^ w)
  (check! "keep: the value is alive in the C finalizer" value-alive-in-c)
  (gc!)
  (check! "keep: the value dies after" (bwp-object? (car value-pair)))
  (keep-live k))

;;; Weak pointers and the poll
;; op: a weak on a dropped key, and every 500 a collection and a poll.
;; The handler polls. At the end, collect and poll once more. Each
;; finalizer is handed out exactly once.
;; Defensive on 10.4.1: the guardian hands each cell out once, and
;; detach-cell! reads and clears the finalizer with no interrupt check
;; in between, so the broken copy can't hand one out twice. Only the
;; real library is checked.

(define (weak-poll env)
  (let ([mk (eval 'prim:mkWeak^ env)]
        [poll (eval 'take-dead-weaks! env)]
        [n 20000]
        [handed (make-eqv-hashtable)]
        [bad 0])
    (define (take!)
      (for-each (lambda (f) (hashtable-update! handed (cadr f) (lambda (c) (+ c 1)) 0))
                (poll)))
    (interfere n 53
               (lambda (i)
                 (mk (list i) 'v (list 'f i))
                 (when (= (modulo i 500) 499)
                   (collect)
                   (take!)))
               (lambda (k) (take!)))
    (gc!)
    (take!)
    (let loop ([i 0])
      (when (< i n)
        (unless (= (hashtable-ref handed i 0) 1) (set! bad (+ bad 1)))
        (loop (+ i 1))))
    bad))

(check-case! "weak poll" weak-poll (lib '(vhc runtime weak)) #f)

;;; Stores
;; op: getOrSet of slot 0, emptied every 50 ops (an epoch). The
;; handler does the same. Everyone in an epoch gets the same value.
;; Defensive on 10.4.1: the vector ops are inline, with no check
;; between them. Only the real library is checked.

(define (stores env)
  (let ([get-or-set (eval 'rts:getOrSetGHCConcSignalSignalHandlerStore env)]
        [reset! (eval 'reset-stores-for-tests! env)]
        [epoch 0]
        [got '()]
        [bad 0])
    (interfere 100000 53
               (lambda (i)
                 (when (= (modulo i 50) 0)
                   ;; The test's own window: the epoch and the slot
                   ;; change together.
                   (disable-interrupts)
                   (reset!)
                   (set! epoch (+ epoch 1))
                   (enable-interrupts))
                 (let ([r (get-or-set (+ i 1))])
                   (set! got (cons (cons epoch r) got))))
               (lambda (k)
                 (let ([r (get-or-set (+ k 1000000))])
                   (set! got (cons (cons epoch r) got)))))
    (reset!)
    (let ([first (make-eqv-hashtable)])
      (for-each (lambda (e)
                  (let ([v (hashtable-ref first (car e) #f)])
                    (cond
                      [(not v) (hashtable-set! first (car e) (cdr e))]
                      [(not (= v (cdr e))) (set! bad (+ bad 1))]
                      [else (void)])))
                got))
    bad))

(check-case! "stores" stores real-rts #f)

;;; The pinned table
;; op and the handler make pinned bytevectors. Each must be pinned.
;; Defensive: eq-hashtable-set! makes no check on 10.4.1. Only the
;; portable variant has a table.

(define (pinned env)
  (let ([make (eval 'make-pinned-bytevector env)]
        [pinned? (eval 'pinned-bytevector? env)]
        [kept '()]
        [bad 0])
    (interfere 100000 53
               (lambda (i) (set! kept (cons (make 8) kept)))
               (lambda (k) (set! kept (cons (make 16) kept))))
    (for-each (lambda (bv) (unless (pinned? bv) (set! bad (+ bad 1)))) kept)
    (when (pinned? (make-bytevector 8)) (set! bad (+ bad 1)))
    bad))

(check-case! "pinned table" pinned (lib '(vhc runtime prims)) #f)

;;; The thread registry
;; op: make a thread. The handler makes one too, and lists the threads
;; at every 8th run. Every thread must have its own id, and the last
;; listThreads# must give them all.
;; Defensive on 10.4.1: the eq hashtable ops make no check, and the
;; write of next-id comes right after its read.

(define (thread-registry env)
  (let ([new (eval 'new-thread! env)]
        [list-threads (eval 'prim:listThreads^ env)]
        [id-of (eval 'thread-id env)]
        [kept '()])
    (interfere 20000 53
               (lambda (i) (let ([t (new)]) (set! kept (cons t kept))))
               (lambda (k)
                 (let ([t (new)]) (set! kept (cons t kept)))
                 (when (= 0 (modulo k 8)) (list-threads))))
    (let ([listed (make-eq-hashtable)] [ids (make-eqv-hashtable)] [bad 0])
      (vector-for-each (lambda (t) (hashtable-set! listed t #t)) (list-threads))
      (for-each (lambda (t)
                  (unless (hashtable-contains? listed t) (set! bad (+ bad 1)))
                  (when (hashtable-contains? ids (id-of t)) (set! bad (+ bad 1)))
                  (hashtable-set! ids (id-of t) #t))
                kept)
      bad)))

(check-case! "thread registry" thread-registry (lib '(vhc runtime thread)) #f)
;; The real registry now holds the threads made above, until they are
;; collected: back to main only.
(reset!)

;;; D. The error paths leave interrupts on

(define (error-path! label f)
  (check! (string-append label ": raises") (raises? f))
  (check! (string-append label ": interrupts on") (interrupts-on?)))

(error-path! "deRefStablePtr# of 0" (lambda () (prim:deRefStablePtr^ 0)))
(let ([p (prim:makeStablePtr^ 'x)])
  (rts:hs_free_stable_ptr p)
  (error-path! "deRefStablePtr# of a freed slot" (lambda () (prim:deRefStablePtr^ p)))
  (error-path! "hs_free_stable_ptr twice" (lambda () (rts:hs_free_stable_ptr p))))
(error-path! "arenaAlloc of an unknown handle" (lambda () (rts:arenaAlloc -1 8)))
(error-path! "arenaFree of an unknown handle" (lambda () (rts:arenaFree -1)))
(error-path! "stg_sig_install with a bad spi" (lambda () (rts:stg_sig_install 10 99 0)))
(reset-signals-for-tests!)
(error-path! "foreign-procedure-for of a missing symbol"
             (lambda () (foreign-procedure-for "vhc_no_such_symbol" '() 'int)))

;;; C. A -C0 stress
;; 8 threads, each 2000 mixed ops on every table, at -C0: slices of
;; 1000 ticks. Then the same invariants. It is probabilistic: the
;; broken copies above are the proof that the tests can fail. Errors
;; in a thread are recorded, as in rt-preempt.ss.

(define child-errors '())

(define old-handler (base-exception-handler))

(define (text-of c)
  (call-with-string-output-port
   (lambda (p) (if (condition? c) (display-condition c p) (write c p)))))

(define (report c)
  (let ([t (current-thread)])
    (if (and t (not (main-thread? t)))
        (begin
          (set! child-errors (cons (text-of c) child-errors))
          (thread-exit! status-died))
        (old-handler c))))

(base-exception-handler (lambda (c) (handle-uncaught! c report)))

(define threads 8)
(define ops 2000)

;; Checks of the stress's records.

;; e is (object . name): does the object now have another name?
(define (name-changed? e)
  (not (eq? (prim:makeStableName^ (car e)) (cdr e))))

;; e is (k1 . value), the key (k1, 7): is it missing, or another value?
(define (spt-key-lost? e)
  (let ([block (make-pinned-bytevector 16)])
    (bytevector-u64-native-set! block 0 (car e))
    (bytevector-u64-native-set! block 8 7)
    (let ([sp (rts:hs_spt_lookup (pinned-bytevector-address block))])
      (not (and (> sp 0) (eq? (prim:deRefStablePtr^ sp) (cdr e)))))))

;; e is (signature index . procedure): does labs now give another?
(define (proc-changed? e)
  (let ([s (vector-ref signatures (car e))])
    (not (eq? (cdr e) (foreign-procedure-for "labs" (cdr s) (car s))))))

(let ([pool (list->vector (map list (iota 64)))]
      [names '()]
      [spt-keys '()]
      [procs '()]
      [holder #f]
      [lock-bad 0]
      [returned (make-vector 5 0)]
      [set (make-vector 5 0)]
      [long-lived (rts:newArena)]
      [pieces '()]
      [expected (make-vector (+ (* threads ops) 1) 0)]
      [bad 0]
      [done 0]
      [old-quantum (scheduler-quantum)]
      [switches (lambda () (call-with-values timer-counts (lambda (e s) s)))]
      [before 0])
  (define (bad!) (set! bad (+ bad 1)))
  (define (ix v) (- -1 v))
  (define (one! t j)
    (let ([x (cons t j)] [n (+ (* t ops) j)])
      (case (modulo j 8)
        [(0) (let ([p (prim:makeStablePtr^ x)])
               (unless (eq? (prim:deRefStablePtr^ p) x) (bad!))
               (rts:hs_free_stable_ptr p))]
        [(1) (let* ([o (vector-ref pool (modulo n 64))]
                    [sn (prim:makeStableName^ o)])
               (set! names (cons (cons o sn) names)))]
        [(2) (spt-insert! n 7 x)
             (set! spt-keys (cons (cons n x) spt-keys))]
        [(3) (let* ([k (modulo (quotient n 8) (vector-length signatures))]
                    [s (vector-ref signatures k)]
                    [p (foreign-procedure-for "labs" (cdr s) (car s))])
               (set! procs (cons (cons k p) procs)))]
        [(4) (when (= (rts:lockFile t -7002 1 1) 0)
               (when holder (set! lock-bad (+ lock-bad 1)))
               (set! holder t)
               (let loop ([i 0]) (when (< i 200) (loop (+ i 1))))
               (unless (eqv? holder t) (set! lock-bad (+ lock-bad 1)))
               (set! holder #f)
               (rts:unlockFile t))]
        [(5) (let* ([spi (if (even? n) stg-sig-ign stg-sig-han)]
                    [old (rts:stg_sig_install 12 spi 0)])
               (vector-set! returned (ix old) (+ 1 (vector-ref returned (ix old))))
               (vector-set! set (ix spi) (+ 1 (vector-ref set (ix spi)))))]
        [(6) (let ([h (rts:newArena)])
               (rts:arenaAlloc h 16)
               (rts:arenaAlloc h 5000)
               (let ([p (rts:arenaAlloc long-lived 24)])
                 (set! pieces (cons p pieces)))
               (rts:arenaFree h))]
        [else
         (let ([w (prim:mkWeakNoFinalizer^ x 'v)])
           (when (= (prim:addCFinalizerToWeak^ c-count n 0 0 w) 1)
             (vector-set! expected n (+ 1 (vector-ref expected n))))
           (let-values ([(flag v) (prim:deRefWeak^ w)])
             (unless (= flag 1) (bad!)))
           (prim:finalizeWeak^ w)
           (let ([bv (make-pinned-bytevector 8)])
             (unless (pinned-bytevector? bv) (bad!)))
           (keep-live x))])))
  (reset-spt-for-tests!)
  (reset-signals-for-tests!)
  (set! c-runs (make-vector (+ (* threads ops) 1) 0))
  (set-scheduler-quantum! 0)
  (set! before (switches))
  (let fork-all ([t 0])
    (when (< t threads)
      (prim:fork^ (act (lambda ()
                         (let run-ops ([j 0])
                           (when (< j ops)
                             (one! t j)
                             (run-ops (+ j 1))))
                         (set! done (+ done 1)))))
      (fork-all (+ t 1))))
  (check! "stress: join" (join!))
  (let ([n (- (switches) before)])
    (printf "stress: ~a timer switches\n" n)
    (check! "stress: the timer switched threads" (> n 100)))
  (set-scheduler-quantum! old-quantum)
  (prim:yield^)
  (check-equal! "stress: every thread done" threads done)
  (check-equal! "stress: no error in a thread" '() child-errors)
  (check-equal! "stress: stable pointers and the rest" 0 bad)
  (check-equal! "stress: never two writers" 0 lock-bad)
  (check-equal! "stress: one name per object" 0
                (length (filter name-changed? names)))
  (check-equal! "stress: every spt key found" 0 (length (filter spt-key-lost? spt-keys)))
  (check-equal! "stress: spt count" (length spt-keys) (rts:hs_spt_key_count))
  (check-equal! "stress: one procedure per signature" 0
                (length (filter proc-changed? procs)))
  (let ([old (rts:stg_sig_install 12 stg-sig-rst 0)])
    (vector-set! returned (ix old) (+ 1 (vector-ref returned (ix old))))
    (vector-set! set (ix stg-sig-dfl) (+ 1 (vector-ref set (ix stg-sig-dfl))))
    (check-equal! "stress: signal actions chain"
                  (vector->list set) (vector->list returned)))
  (let count-overlaps ([ps (list-sort < pieces)] [overlaps 0])
    (if (and (pair? ps) (pair? (cdr ps)))
        (count-overlaps (cdr ps)
                        (if (< (cadr ps) (+ (car ps) 24)) (+ overlaps 1) overlaps))
        (check-equal! "stress: arena pieces don't overlap" 0 overlaps)))
  (check-equal! "stress: each C finalizer ran once" (vector->list expected)
                (vector->list c-runs))
  (check! "stress: lock free at the end" (= (rts:lockFile 99 -7002 1 1) 0))
  (rts:unlockFile 99)
  (rts:arenaFree long-lived)
  (reset-spt-for-tests!)
  (reset-signals-for-tests!)
  (check! "stress: interrupts on" (interrupts-on?)))

;;; E. C finalizers in threads
;; At -C0, two threads each call a C finalizer that calls back into
;; Scheme. If the timer switches both out inside their callbacks, the
;; first to resume returns past the other's C frame, and the other
;; dies with "attempt to return to stale foreign context". The C call
;; runs with interrupts off, so it can't happen. Errors in a thread
;; go to child-errors, as in C.

;; Counts callback runs.
(define cb-runs 0)

;; Two C entry points. c-burn's body burns p ticks: longer than a
;; slice, so without the window both threads are switched out in it.
;; c-leaf's body has no check, but Chez's wrapper has one at entry.
;; Locked for good.
(define c-burn
  (let ([c (foreign-callable
            (lambda (p)
              (let burn ([i p]) (unless (= i 0) (burn (- i 1))))
              (set! cb-runs (+ cb-runs 1)))
            (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

(define c-leaf
  (let ([c (foreign-callable (lambda (p) (set! cb-runs (+ cb-runs 1)))
                             (uptr) void)])
    (lock-object c)
    (foreign-callable-entry-point c)))

;; Forks two threads that each burn off ticks, then call the C
;; finalizer fptr with ptr, and joins them. Returns how many finished.
(define (two-callers fptr ptr off)
  (let ([done 0])
    (define (caller)
      (let burn ([i off]) (unless (= i 0) (burn (- i 1))))
      (call-c-finalizer fptr ptr 0 0)
      (set! done (+ done 1)))
    (prim:fork^ (act caller))
    (prim:fork^ (act caller))
    (join!)
    done))

(let ([old-quantum (scheduler-quantum)])
  (set-scheduler-quantum! 0)
  (set! child-errors '())
  (set! cb-runs 0)
  (check-equal! "C finalizers: two callbacks longer than a slice" 2
                (two-callers c-burn 5000 0))
  (check-equal! "C finalizers: both callbacks ran" 2 cb-runs)
  (check-equal! "C finalizers: no error in a thread" '() child-errors)
  ;; The reporter's probe shifted the stress by some ticks per thread.
  ;; Here each thread gets a fresh 1000-tick slice, so some offset in
  ;; 0..999 makes the slice end at the wrapper's check, in both
  ;; threads. The pattern repeats every 1000 ticks, so the sweep
  ;; finds it however the path to the check shifts.
  (set! child-errors '())
  (set! cb-runs 0)
  (let ([short (let sweep ([off 0] [short 0])
                 (if (= off 1000)
                     short
                     (sweep (+ off 1)
                            (if (= (two-callers c-leaf 0 off) 2) short (+ short 1)))))])
    (check-equal! "C finalizers: leaf callbacks, every offset: all finished" 0 short)
    (check-equal! "C finalizers: leaf callbacks, every offset: all ran" 2000 cb-runs)
    (check-equal! "C finalizers: leaf callbacks: no error in a thread" '() child-errors))
  (set-scheduler-quantum! old-quantum)
  (prim:yield^)
  (check! "C finalizers: interrupts on" (interrupts-on?)))

(base-exception-handler old-handler)
