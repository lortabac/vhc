;;; Times and sizes for vhc-check --stats (spec §2.3, The driver).
(library (checker stats)
  (export
    ;; A run
    start-stats stats->lines
    ;; Windows
    stats-mark stats-front! stats-prep! stats-types! stats-match! stats-window!
    stats-store!)
  (import (chezscheme)
          (vhc std))

  #| Note [Stats windows]

  A window is the time and the bytes between a mark (stats-mark) and
  the call that ends it. Each step of a unit has its own windows:

  - front: read and header, then scope and AST. Both run inside
    front-end, so they count for the unit only: the total front_ms
    is the window main puts around all of front-end (stats-window!);
  - prep: groups and facts, before the session. Unit and total, in
    front_ms;
  - types: the CHR session. Unit and total;
  - match: the match checks, sort and cap. Unit and total.

  So the total front_ms holds the shared steps too (library order, the
  env) and is at least the sum of the units'. The store is counted
  after the types window, since listing it allocates.

  With no stats, stats-mark gives none and the window calls do nothing:
  no clock is read. A chased file is read inside library order: its
  read is in the total only. A library's source or schema is read once,
  by the first unit that imports it (the env caches it): its time is
  in that unit's front_ms. For (ychr generated checker) that's a 2 MB
  source, so the first unit to import it looks slow.

  In no window, so only in run_ms: the sig tables, the path walk, the
  final sort, the dump and the printing.

  With nothing typed the total says types_ms 0 and match_ms 0 (a sum
  of nothing) but store_max - (no max).

  Per-unit times are noisy: a unit may pay for a GC of the garbage of
  the one before. The totals are steady.
  |#

  ;; The stats of one unit. Times in µs, bytes allocated. typed? is #t
  ;; when its session ran: then types-us, match-us and store mean
  ;; something.
  (define-record-type unit-stats
    (fields (mutable front-us) (mutable types-us) (mutable match-us)
            (mutable store) (mutable bytes) (mutable typed?))
    (sealed #t))

  ;; The stats of a run. units: path to unit-stats. front-us and bytes:
  ;; the totals of the windows that count for the total (Note [Stats
  ;; windows]). start-*: the clocks when the run started.
  (define-record-type run-stats
    (fields units (mutable front-us) (mutable bytes) start-us start-cpu-us start-gc-us)
    (sealed #t))

  ;; A start of a window of st.
  (define-record-type mark
    (fields stats us bytes)
    (sealed #t))

  ;;; Clocks

  ;; The clock kind (a symbol for current-time) in µs.
  (define (clock-us kind)
    (let ([t (current-time kind)])
      (+ (* (time-second t) 1000000) (quotient (time-nanosecond t) 1000))))

  (define (now-us)
    (clock-us 'time-monotonic))

  ;; The bytes allocated since the start. bytes-allocated alone drops
  ;; after a GC.
  (define (bytes-now)
    (+ (bytes-allocated) (bytes-deallocated)))

  ;;; A run

  ;; New stats, with the run starting now.
  (define (start-stats)
    (make-run-stats (make-hashtable string-hash string=?) 0 0
                    (now-us) (clock-us 'time-process) (clock-us 'time-collector-real)))

  ;; The stats of the unit at path. Makes them when new.
  (define (unit-of! st path)
    (let ([u (hashtable-lookup (run-stats-units st) path)])
      (or u
          (let ([new (make-unit-stats 0 0 0 0 0 #f)])
            (hashtable-set! (run-stats-units st) path new)
            new))))

  ;; The stats of the unit at path. Every unit has some: check-all!
  ;; opens a window for each.
  (define (unit-at st path)
    (let ([u (hashtable-lookup (run-stats-units st) path)])
      (assert u)
      u))

  ;;; Windows

  ;; A mark of now, or none when st is none.
  (define (stats-mark st)
    (if st
        (some (make-mark st (now-us) (bytes-now)))
        none))

  ;; Ends the window of m for the unit at path: adds its bytes to
  ;; the unit. Returns the unit, the µs and the bytes.
  (define (end-window! m path)
    (let* ([us (- (now-us) (mark-us m))]
           [bytes (- (bytes-now) (mark-bytes m))]
           [u (unit-of! (mark-stats m) path)])
      (unit-stats-bytes-set! u (+ (unit-stats-bytes u) bytes))
      (values u us bytes)))

  ;; Ends a front window of path. Unit only.
  (define (stats-front! m path)
    (when m
      (let-values ([(u us bytes) (end-window! m path)])
        (unit-stats-front-us-set! u (+ (unit-stats-front-us u) us)))))

  ;; Ends a prep window of path (groups and facts). Unit and total.
  (define (stats-prep! m path)
    (when m
      (let-values ([(u us bytes) (end-window! m path)])
        (unit-stats-front-us-set! u (+ (unit-stats-front-us u) us))
        (add-total! (mark-stats m) us bytes))))

  ;; Ends the types window of path. Marks it typed.
  (define (stats-types! m path)
    (when m
      (let-values ([(u us bytes) (end-window! m path)])
        (unit-stats-types-us-set! u us)
        (unit-stats-typed?-set! u #t)
        (add-total! (mark-stats m) 0 bytes))))

  ;; Ends the match window of path.
  (define (stats-match! m path)
    (when m
      (let-values ([(u us bytes) (end-window! m path)])
        (unit-stats-match-us-set! u us)
        (add-total! (mark-stats m) 0 bytes))))

  ;; Ends the window around front-end. Total only.
  (define (stats-window! m)
    (when m
      (let ([us (- (now-us) (mark-us m))]
            [bytes (- (bytes-now) (mark-bytes m))])
        (add-total! (mark-stats m) us bytes))))

  ;; Adds front µs and bytes to the totals of st.
  (define (add-total! st front-us bytes)
    (run-stats-front-us-set! st (+ (run-stats-front-us st) front-us))
    (run-stats-bytes-set! st (+ (run-stats-bytes st) bytes)))

  ;; Sets the store size of path: n alive constraints.
  (define (stats-store! st path n)
    (unit-stats-store-set! (unit-of! st path) n))

  ;;; Lines

  ;; The --stats lines: one per path of paths (the units, in check
  ;; order), then the total. text-of: the text of a file, for its
  ;; lines. The run ends now, before the files are read again.
  (define (stats->lines st paths text-of)
    (let* ([run-us (- (now-us) (run-stats-start-us st))]
           [cpu-us (- (clock-us 'time-process) (run-stats-start-cpu-us st))]
           [gc-us (- (clock-us 'time-collector-real) (run-stats-start-gc-us st))]
           [us (map (lambda (p) (unit-at st p)) paths)]
           [lines (map (lambda (p) (count-lines (text-of p))) paths)]
           [typed (filter unit-stats-typed? us)])
      (append
       (map unit-line paths us lines)
       (list
        (fields->line
         "stats-total"
         (list (pair "units" (number->string (length us)))
               (pair "typed" (number->string (length typed)))
               (pair "lines" (number->string (sum lines)))
               (pair "front_ms" (ms (run-stats-front-us st)))
               (pair "types_ms" (ms (sum (map unit-stats-types-us typed))))
               (pair "match_ms" (ms (sum (map unit-stats-match-us typed))))
               (pair "store_max" (if (null? typed)
                                     "-"
                                     (number->string
                                      (fold-left (lambda (a b) (max a b)) 0
                                                 (map unit-stats-store typed)))))
               (pair "alloc_kb" (kb (run-stats-bytes st)))
               (pair "run_ms" (ms run-us))
               (pair "cpu_ms" (ms cpu-us))
               (pair "gc_ms" (ms gc-us))))))))

  ;; The line of the unit at path, with n lines.
  (define (unit-line path u n)
    (let ([typed? (unit-stats-typed? u)])
      (fields->line
       (string-append "stats " path)
       (list (pair "lines" (number->string n))
             (pair "front_ms" (ms (unit-stats-front-us u)))
             (pair "types_ms" (if typed? (ms (unit-stats-types-us u)) "-"))
             (pair "match_ms" (if typed? (ms (unit-stats-match-us u)) "-"))
             (pair "store" (if typed? (number->string (unit-stats-store u)) "-"))
             (pair "alloc_kb" (kb (unit-stats-bytes u)))))))

  ;; head, then " key value" for each pair of kvs.
  (define (fields->line head kvs)
    (call-with-string-output-port
     (lambda (port)
       (display head port)
       (for-each (lambda (f)
                   (display " " port)
                   (display (fst f) port)
                   (display " " port)
                   (display (snd f) port))
                 kvs))))

  (define (ms us)
    (number->string (quotient us 1000)))

  (define (kb bytes)
    (number->string (quotient bytes 1024)))

  (define (sum ns)
    (fold-left (lambda (a b) (+ a b)) 0 ns))

  ;; The newlines in text, as wc -l counts.
  (define (count-lines text)
    (let loop ([i 0] [n 0])
      (cond
        [(= i (string-length text)) n]
        [(char=? (string-ref text i) #\newline) (loop (+ i 1) (+ n 1))]
        [else (loop (+ i 1) n)]))))
