;;; Spike S11: case 10, the costs (plan §5). One process per group, the
;;; fixed patches.
;;; Usage: scheme --script bench.ss ROOT HERE LIB GROUP ROUNDS N NCB
;;;   GROUP   calls (the configs that allocate nothing, and safe,
;;;           safe+hooks: one process, so their rounds pair up), one
;;;           config's name (each allocating or callback config runs
;;;           alone: what one leaves behind changes the next), or
;;;           memory (the M rows)
;;;   ROUNDS  timed rounds; N calls per getpid or abs config; NCB calls
;;;           per callback config
;;; Every config runs in one forked green thread, so the timer is
;;; armed (the default quantum, no other runnable thread); main
;;; blocks on an MVar. One untimed warm-up of each config, then ROUNDS
;;; rounds, the order rotated each round, a full collection before
;;; each timed run, the monotonic clock.
;;; stdout: H rows, B rows (B CONFIG ROUND NS GCS GC_MS: ns per call,
;;; the collections and their ms in the run), M rows (M WHAT VALUE
;;; UNIT).

(define args (command-line-arguments))
(define root (list-ref args 0))
(define here (list-ref args 1))
(define lib (list-ref args 2))
(define group (string->symbol (list-ref args 3)))
(define rounds (string->number (list-ref args 4)))
(define n (string->number (list-ref args 5)))
(define ncb (string->number (list-ref args 6)))
(define mode 'fixed)

(load (string-append here "/patches.ss"))
(load (string-append here "/load.ss"))
(load-runtime! root mode here)

(import (vhc runtime thread) (vhc runtime sched) (vhc runtime mvar)
        (only (vhc runtime ffi) foreign-call foreign-procedure-for)
        (only (vhc runtime rtsflags) default-quantum-ns)
        (only (vhc runtime prims) prims-variant)
        (s11 callback))

(print-load-rows! mode prims-variant)
(load-shared-object lib)

(define (now-ns)
  (let ([t (current-time 'time-monotonic)])
    (+ (* (time-second t) 1000000000) (time-nanosecond t))))

(define (gc-ms)
  (let ([t (current-time 'time-collector-real)])
    (+ (* (time-second t) 1000) (/ (time-nanosecond t) 1000000))))

(define (fix3 x)
  (let ([v (/ (round (* 1000 (inexact x))) 1000)]) (if (zero? v) 0.0 v)))

(define (rotate xs k)
  (let ([k (mod k (length xs))]) (append (list-tail xs k) (list-head xs k))))

(define (bad what v)
  (printf "H\terror\tbench\t~a ~s\n" what v)
  (exit 1))

;; Bytes allocated so far (bytes-allocated alone is the heap's size).
(define (bytes-so-far) (+ (bytes-deallocated) (bytes-allocated)))

(define (full-collect) (collect (collect-maximum-generation)))

;;; The configs

;; name: the B row's. calls: calls per run. run: (run k) makes k calls
;; and gives a checksum. expect: (expect k) is that checksum.
(define-record-type config
  (fields name calls run expect)
  (nongenerative s11:config)
  (sealed #t))

;; k calls of (f), the sum of its results.
(define (loop0 f)
  (lambda (k)
    (let loop ([i 0] [acc 0])
      (if (fx= i k) acc (loop (fx+ i 1) (+ acc (f)))))))

;; k calls of (f -i).
(define (loop1 f)
  (lambda (k)
    (let loop ([i 0] [acc 0])
      (if (fx= i k) acc (loop (fx+ i 1) (+ acc (f (fx- 0 i))))))))

;; getpid
(define unsafe-1 (foreign-call "getpid" '() 'int32))
(define unsafe-2 (foreign-call "getpid" '() 'int32))
(define pid (unsafe-1))
(define plain+hooks (build-call "getpid" '() 'int 'plain 'hooks))
(define safe (build-call "getpid" '() 'int 'collect-safe 'no-hooks))
(define safe+hooks (build-call "getpid" '() 'int 'collect-safe 'hooks))

;; Dynamic calls of getpid's address. percall: the foreign procedure
;; made per call (the maker per signature, C7). cached: an eqv table
;; by address, then the call.
(define getpid-addr (foreign-entry "getpid"))
(define dyn-unsafe (dynamic-maker '() 'int 'plain 'no-hooks))
(define dyn-safe (dynamic-maker '() 'int 'collect-safe 'hooks))
(define dyn-cache (make-eqv-hashtable))
(define (dyn-cached-call addr)
  (let ([p (or (hashtable-ref dyn-cache addr #f)
               (let ([p (dyn-unsafe addr)]) (hashtable-set! dyn-cache addr p) p))])
    (p)))

;; abs: the s05-errno shapes. old: the raw procedure behind a closure
;; (foreign-call before errno); vhc: foreign-call today.
(define abs-unsafe (foreign-call "abs" '(int32) 'int32))
(define abs-safe+hooks (build-call "abs" '(integer-32) 'integer-32 'collect-safe 'hooks))
(define abs-raw (foreign-procedure-for "abs" '(int32) 'int32))
(define abs-old
  (let ([proc #f])
    (define (get) (or proc (begin (set! proc abs-raw) abs-raw)))
    (lambda (a) ((get) a))))
(define abs-vhc (foreign-call "abs" '(int32) 'int32))

;; Callbacks: one round trip is s11_call1 (the outer call) and one
;; callback. raw: a Chez callable, no green threads. safe:
;; __collect_safe on both sides; plain: on neither; mixed: a plain
;; outer call and a __collect_safe callable (what Q2 (b) gives).
;; incall: the prototype, the outer a safe call (fixed) or plain +
;; hooks (Q2 (b)).
(define (locked-entry c)
  (lock-object c)
  (foreign-callable-entry-point c))
(define raw-safe-entry
  (locked-entry
   (foreign-callable __collect_safe (lambda (x f) x) (integer-64 iptr) integer-64)))
(define raw-plain-entry
  (locked-entry (foreign-callable (lambda (x f) x) (integer-64 iptr) integer-64)))
(define call1-safe
  (foreign-procedure __collect_safe "s11_call1" (uptr integer-64) integer-64))
(define call1-plain (foreign-procedure "s11_call1" (uptr integer-64) integer-64))
(define call-n-safe
  (foreign-procedure __collect_safe "s11_call_n" (uptr integer-64) integer-64))
(define incall-entry
  (make-callback/frame (lambda (x s) x) '(integer-64 iptr) 'integer-64))
(define call1-incall
  (build-call "s11_call1" '(uptr integer-64) 'integer-64 'collect-safe 'hooks))
(define call1-incall-plain
  (build-call "s11_call1" '(uptr integer-64) 'integer-64 'plain 'hooks))

;; The checksums.
(define (pid-sum k) (* k pid))
(define (abs-sum k) (/ (* k (- k 1)) 2))
(define (call1-sum k) (+ (- (abs-sum k)) k))

(define (getpid-config name f) (make-config name n (loop0 f) pid-sum))
(define (abs-config name f) (make-config name n (loop1 f) abs-sum))
(define (cb-config name f) (make-config name ncb (loop1 f) call1-sum))

(define all-configs
  (list
   (getpid-config 'unsafe-1 unsafe-1)
   (getpid-config 'unsafe-2 unsafe-2)
   (getpid-config 'plain+hooks plain+hooks)
   (getpid-config 'safe safe)
   (getpid-config 'safe+hooks safe+hooks)
   (getpid-config 'dyn-percall (lambda () ((dyn-unsafe getpid-addr))))
   (getpid-config 'dyn-cached (lambda () (dyn-cached-call getpid-addr)))
   (getpid-config 'dyn-safe+hooks (lambda () ((dyn-safe getpid-addr))))
   (abs-config 'abs-unsafe abs-unsafe)
   (abs-config 'abs-safe+hooks abs-safe+hooks)
   (abs-config 'abs-old abs-old)
   (abs-config 'abs-vhc abs-vhc)
   (cb-config 'cb-raw-safe (lambda (i) (call1-safe raw-safe-entry i)))
   (cb-config 'cb-raw-plain (lambda (i) (call1-plain raw-plain-entry i)))
   (cb-config 'cb-raw-mixed (lambda (i) (call1-plain raw-safe-entry i)))
   (make-config 'cb-raw-n ncb (lambda (k) (call-n-safe raw-safe-entry k)) abs-sum)
   (cb-config 'cb-incall (lambda (i) (call1-incall incall-entry i)))
   (cb-config 'cb-incall-plain (lambda (i) (call1-incall-plain incall-entry i)))))

;; The calls group.
(define calls-group
  '(unsafe-1 unsafe-2 plain+hooks safe safe+hooks dyn-cached abs-unsafe abs-old abs-vhc))

(define (config-named name)
  (or (find (lambda (c) (eq? (config-name c) name)) all-configs)
      (bad 'no-config name)))

;;; Timing

;; One timed run: ns per call, the collections and their ms. A wrong
;; checksum exits 1. Before it, the dead threads the guardian gave
;; back are dropped, as gc's step does in a program. A tool has no
;; step: without the drain each dead callback thread stays queued in
;; the guardian (about 260 bytes), the live heap grows 26 MB per 10^5
;; round trips, and every collection gets slower.
(define (timed c)
  (let ([k (config-calls c)])
    (full-collect)
    (drain-unreachable-threads!)
    (full-collect)
    (let* ([g0 (collections)] [m0 (gc-ms)] [t0 (now-ns)]
           [acc ((config-run c) k)]
           [t1 (now-ns)] [g1 (collections)] [m1 (gc-ms)])
      (unless (= acc ((config-expect c) k)) (bad (config-name c) acc))
      (values (/ (- t1 t0) k) (- g1 g0) (- m1 m0)))))

(define (time-group cs)
  (for-each (lambda (c) (timed c)) cs)
  (let loop ([r 1])
    (when (<= r rounds)
      (for-each (lambda (c)
                  (let-values ([(ns gcs ms) (timed c)])
                    (printf "B\t~a\t~a\t~a\t~a\t~a\n" (config-name c) r (fix3 ns) gcs
                            (fix3 ms))))
                (rotate cs (- r 1)))
      (loop (+ r 1)))))

;;; Memory

;; Bytes allocated per call (one untimed run; counted through
;; collections).
(define (alloc-per-call c)
  (let ([k (config-calls c)])
    ((config-run c) 10)
    (full-collect)
    (let* ([b0 (bytes-so-far)] [acc ((config-run c) k)] [b1 (bytes-so-far)])
      (fix3 (/ (- b1 b0) k)))))

;; A full collection, the dead threads the guardian gave back dropped
;; (gc's step does that in a program; a tool has no step), a full
;; collection again. Gives the heap's size.
(define (live-bytes)
  (full-collect)
  (drain-unreachable-threads!)
  (full-collect)
  (bytes-allocated))

;; m callback round trips.
(define (round-trips m)
  (let loop ([i 0])
    (when (< i m) (call1-incall incall-entry i) (loop (+ i 1)))))

;; Live bytes after m callback round trips, less before. m round trips
;; first, so tables that grow once are grown.
(define (retained m)
  (round-trips m)
  (let ([b0 (live-bytes)])
    (round-trips m)
    (- (live-bytes) b0)))

;; __collect_safe's lock pair (Slock_object in c/gcwrapper.c): one
;; pair per call, put in the code object's generation, so only a
;; collection of that generation frees it. The heap's growth after k
;; calls of f, after a minor collection, then after a full one.
(define (lock-growth f k)
  (live-bytes)
  (let ([b0 (live-bytes)])
    (let loop ([i 0])
      (when (< i k) (f) (loop (+ i 1))))
    (collect 0 1)
    (let ([minor (- (bytes-allocated) b0)])
      (full-collect)
      (values minor (- (bytes-allocated) b0)))))

;; Is a freed callable's code object collected?
(define (callable-freed?)
  (let* ([e (make-callback/frame (lambda (x s) x) '(integer-64 iptr) 'integer-64)]
         [w (callback-code-weak e)])
    (unless (= (call1-incall e 5) 6) (bad 'callable-freed 0))
    (free-callback! e)
    (full-collect)
    (bwp-object? (car w))))

(define (memory)
  (for-each (lambda (c)
              (printf "M\talloc-~a\t~a\tbytes/call\n" (config-name c) (alloc-per-call c)))
            all-configs)
  (for-each (lambda (name f)
              (let-values ([(minor full) (lock-growth f n)])
                (printf "M\tlock-heap-minor-~a\t~a\tbytes/call\n" name (fix3 (/ minor n)))
                (printf "M\tlock-heap-full-~a\t~a\tbytes/call\n" name (fix3 (/ full n)))))
            '(safe+hooks plain+hooks)
            (list safe+hooks plain+hooks))
  (printf "M\tretained-10^4-round-trips\t~a\tbytes\n" (retained 10000))
  (printf "M\tretained-10^5-round-trips\t~a\tbytes\n" (retained 100000))
  (printf "M\tcallable-freed\t~a\tbool\n" (if (callable-freed?) 1 0))
  (printf "M\tincall-depth-after\t~a\tlevels\n" (incall-depth))
  (printf "M\torder-violations\t~a\tcount\n" (incall-count 'order-violations)))

(define (bench)
  (printf "H\tbench\t~a\n" group)
  (printf "H\trounds\t~a\n" rounds)
  (printf "H\tcalls\t~a\n" n)
  (printf "H\tcallback-calls\t~a\n" ncb)
  (printf "H\tquantum-ns\t~a\n" (scheduler-quantum))
  (case group
    [(calls) (time-group (map config-named calls-group))]
    [(memory) (memory)]
    [else (time-group (list (config-named group)))]))

;; One fork at the top level first (portable's base continuation).
(set-scheduler-quantum! 10000000000)
(let ([m (prim:newMVar^)])
  (prim:fork^ (lambda (s) (prim:putMVar^ m 0) 0))
  (prim:takeMVar^ m))

;; The bench in a forked thread at the default quantum.
(set-scheduler-quantum! default-quantum-ns)
(let ([m (prim:newMVar^)])
  (prim:fork^ (lambda (s) (bench) (prim:putMVar^ m 0) 0))
  (prim:takeMVar^ m))
(set-scheduler-quantum! 10000000000)
(flush-output-port (current-output-port))
