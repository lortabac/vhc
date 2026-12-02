;;; The shared Scheme part of the M2 spikes (S06): timed loops, rows,
;;; compile and load helpers. Ported from spikes/chez-pin/micro.ss.
;;;
;;; Not compiled to a file: a script loads it in memory, then imports
;;; it (as bin/launch.ss does):
;;;   (load (string-append (getenv "M2_BENCH") "/harness.ss"))
;;;   (import (m2-bench harness))
;;; M2_BENCH is set by common.sh. See README.md for the API.
;;;
;;; Exit codes, through fail: 1 wrong result, 2 bad setup.
;;; Numbers are sandbox numbers, relative only (D117).
(library (m2-bench harness)
  (export
    ;; Setup
    fail run-main env-count chez-version opaque-int
    ;; Output
    print-h print-row fixed3 show-count show-num config-tag
    ;; Samples
    sample-thunk sample-value sample-wall-ns sample-cpu-ns sample-bytes
    sample-gc-count sample-gc-cpu-ns sample-gc-real-ns
    ;; Stats
    median smallest largest check!
    ;; Timed loops
    make-bench run-group
    ;; Objects
    load-runtime! load-so! top-proc file-bytes condition-text
    ;; Reading and merging rows
    read-rows make-row row? row-tag row-chez row-value row-lo row-hi row-unit
    row-runs row-note prefix? merge-rows)
  (import (chezscheme))

  ;;; Setup

  ;; Prints msg on stderr and exits with code.
  (define (fail code msg)
    (display msg (current-error-port))
    (newline (current-error-port))
    (exit code))

  ;; Calls (main args), args the script's arguments. An error raised
  ;; out of it is exit 2, with name and the error on stderr. fail and
  ;; check! exit by themselves.
  (define (run-main name main)
    (guard (c [else
               (display name (current-error-port))
               (display ": " (current-error-port))
               (display (condition-text c) (current-error-port))
               (newline (current-error-port))
               (exit 2)])
      (main (cdr (command-line)))))

  ;; The env var name as a fixnum > 0, or default if unset. Exit 2 if
  ;; bad. A value from the env is opaque to cp0.
  (define (env-count name default)
    (let ([s (getenv name)])
      (if (and s (> (string-length s) 0))
          (let ([n (string->number s)])
            (if (and n (fixnum? n) (> n 0))
                n
                (fail 2 (format #f "m2-bench: bad ~a: ~a" name s))))
          default)))

  ;; "a.b.c", for the chez column.
  (define (chez-version)
    (call-with-values scheme-version-number
      (lambda (a b c) (format #f "~a.~a.~a" a b c))))

  ;; The exact integer in s. s comes from the command line or the env,
  ;; so cp0 can't see it. Exit 2 if s is not an integer. what is the
  ;; name used in the error message.
  (define (opaque-int what s)
    (let ([n (string->number s)])
      (if (and n (exact? n) (integer? n))
          n
          (fail 2 (format #f "m2-bench: ~a is not an integer: ~a" what s)))))

  ;;; Output

  ;; An H (header) row: key and value.
  (define (print-h key value)
    (display "H\t") (display key) (display "\t") (display value) (newline))

  ;; A non-negative real with 3 decimals.
  (define (fixed3 x)
    (let* ([m (exact (round (* x 1000)))]
           [r (remainder m 1000)])
      (string-append (number->string (quotient m 1000))
                     (cond [(< r 10) ".00"] [(< r 100) ".0"] [else "."])
                     (number->string r))))

  ;; A count: an integer as it is, a half (even median) with 3 decimals.
  (define (show-count x)
    (if (integer? x) (number->string x) (fixed3 x)))

  ;; An exact integer as it is, anything else with 3 decimals. For
  ;; numbers read back from rows. A negative non-integer keeps its sign.
  (define (show-num x)
    (cond
      [(and (exact? x) (integer? x)) (number->string x)]
      [(< x 0) (string-append "-" (fixed3 (- x)))]
      [else (fixed3 x)]))

  ;; The tags printed so far by this process.
  (define printed-tags (make-hashtable string-hash string=?))

  ;; One row: tag chez value min max unit runs note, tab separated.
  ;; Exit 2 if this process already printed the tag.
  (define (print-row tag chez value lo hi unit runs note)
    (when (hashtable-contains? printed-tags tag)
      (fail 2 (string-append "m2-bench: tag printed twice: " tag)))
    (hashtable-set! printed-tags tag #t)
    (for-each (lambda (s) (display s) (display "\t"))
              (list tag chez value lo hi unit (number->string runs)))
    (display note)
    (newline))

  ;; The config part of a tag, e.g. "l3.cp0off.trip64.rtl2".
  ;; A tag is SPIKE.GROUP.KERNEL.VARIANT.CONFIG, then -METRIC.
  ;; The parts, in this order:
  ;;   level: 2 or 3, gives l2 or l3;
  ;;   cp0: "off", "once" or "default", gives cp0off, cp0once, cp0def;
  ;;   trip: "default" or the MB count, gives tripdef or trip64 (say);
  ;;   rt: 2 or 3, gives rtl2 or rtl3. Optional.
  ;; #f leaves a part out: put only the axes a spike varies in its
  ;; tags, and the fixed ones in one H row (H config ...).
  ;; cp0 and trip are strings, as they come from the command line: a
  ;; spike, not worth a type.
  (define config-tag
    (case-lambda
      [(level cp0 trip) (config-tag level cp0 trip #f)]
      [(level cp0 trip rt)
       (let ([parts
              (append
               (if level (list (string-append "l" (number->string level))) '())
               (if cp0
                   (list (string-append "cp0" (if (string=? cp0 "default") "def" cp0)))
                   '())
               (if trip
                   (list (string-append "trip" (if (string=? trip "default") "def" trip)))
                   '())
               (if rt (list (string-append "rtl" (number->string rt))) '()))])
         (if (null? parts)
             ""
             (fold-left (lambda (acc p) (string-append acc "." p))
                        (car parts) (cdr parts))))]))

  ;;; Samples

  ;; One timed call: wall and CPU time (ns), bytes allocated, GC count,
  ;; GC CPU and real time (ns), and the value the thunk gave.
  (define-record-type sample
    (fields value wall-ns cpu-ns bytes gc-count gc-cpu-ns gc-real-ns)
    (sealed #t))

  (define (time->ns t)
    (+ (* (time-second t) 1000000000) (time-nanosecond t)))

  (define (now-ns) (time->ns (current-time 'time-monotonic)))

  ;; Calls thunk once and measures it. No collect here: callers choose.
  (define (sample-thunk thunk)
    (let* ([s0 (statistics)]
           [t0 (now-ns)]
           [v (thunk)]
           [t1 (now-ns)]
           [d (sstats-difference (statistics) s0)])
      (make-sample v (- t1 t0) (time->ns (sstats-cpu d)) (sstats-bytes d)
                   (sstats-gc-count d) (time->ns (sstats-gc-cpu d))
                   (time->ns (sstats-gc-real d)))))

  ;;; Stats

  ;; The median of the numbers xs (the mean of the two middle ones if
  ;; even).
  (define (median xs)
    (let* ([v (list->vector (sort < xs))]
           [len (vector-length v)]
           [mid (quotient len 2)])
      (if (odd? len)
          (vector-ref v mid)
          (/ (+ (vector-ref v (- mid 1)) (vector-ref v mid)) 2))))

  ;; The smallest of the numbers xs (not empty).
  (define (smallest xs) (fold-left min (car xs) (cdr xs)))

  ;; The largest of the numbers xs (not empty).
  (define (largest xs) (fold-left max (car xs) (cdr xs)))

  ;; Exit 1 unless got = expected.
  (define (check! tag got expected)
    (unless (and (number? got) (= got expected))
      (fail 1 (format #f "m2-bench: ~a: got ~s, expected ~s" tag got expected))))

  ;;; Timed loops (micro.ss)

  ;; A timed loop. copies is a list of thunks, the same loop at
  ;; different places in the code (Note [Loop copies] in micro.ss);
  ;; each returns the loop's result, which must equal expected. The
  ;; unit is ns per iteration.
  (define-record-type bench
    (fields tag note expected copies)
    (sealed #t))

  ;; Times one call of run, a copy of b. Exit 1 on a wrong result, or
  ;; if run raises: that is the kernel's fault, not the setup's.
  (define (time-one b run)
    (collect)
    (let ([s (guard (c [else
                        (fail 1 (string-append "m2-bench: " (bench-tag b) ": raised: "
                                               (condition-text c)))])
               (sample-thunk run))])
      (check! (bench-tag b) (sample-value s) (bench-expected b))
      s))

  ;; (bench-index . thunk) for every copy of every bench, copy-major:
  ;; copy 1 of each bench, then copy 2, ... So drift is spread.
  (define (run-order benches)
    (let* ([copies (list->vector (map (lambda (b) (list->vector (bench-copies b)))
                                      benches))]
           [nb (vector-length copies)]
           [most (fold-left (lambda (m v) (max m (vector-length v))) 0
                            (vector->list copies))])
      (let copy-loop ([j 0] [acc '()])
        (if (= j most)
            (reverse acc)
            (copy-loop (+ j 1)
                       (let bench-loop ([i 0] [acc acc])
                         (if (= i nb)
                             acc
                             (let ([v (vector-ref copies i)])
                               (bench-loop (+ i 1)
                                           (if (< j (vector-length v))
                                               (cons (cons i (vector-ref v j)) acc)
                                               acc))))))))))

  ;; Runs every copy of the benches in turn: one warm-up round, then
  ;; runs counted rounds. n is the iteration count of every loop.
  ;; Prints per bench the median, min and max over all copies and
  ;; counted rounds:
  ;;   TAG           ns per iteration;
  ;;   TAG-bytes     bytes allocated per iteration;
  ;;   TAG-gc        GC real time, ns per iteration;
  ;;   TAG-gc-count  collections per run.
  (define (run-group benches n runs chez)
    (let ([order (run-order benches)]
          [bv (list->vector benches)]
          [samples (make-vector (length benches) '())])
      (define (one-round counted?)
        (for-each
         (lambda (p)
           (let ([s (time-one (vector-ref bv (car p)) (cdr p))])
             (when counted?
               (vector-set! samples (car p)
                            (cons s (vector-ref samples (car p)))))))
         order))
      (define (out-row show tag unit note runs xs)
        (print-row tag chez (show (median xs)) (show (smallest xs))
                   (show (largest xs)) unit runs note))
      (one-round #f)
      (let rounds ([r 0])
        (when (< r runs)
          (one-round #t)
          (rounds (+ r 1))))
      (let print-rows ([bs benches] [j 0])
        (unless (null? bs)
          (let* ([b (car bs)]
                 [ss (vector-ref samples j)]
                 [count (length ss)]
                 [tag (bench-tag b)])
            (out-row fixed3 tag "ns" (bench-note b) count
                     (map (lambda (s) (/ (sample-wall-ns s) n)) ss))
            (out-row fixed3 (string-append tag "-bytes") "bytes"
                     "bytes allocated per iteration" count
                     (map (lambda (s) (/ (sample-bytes s) n)) ss))
            (out-row fixed3 (string-append tag "-gc") "ns"
                     "GC real time per iteration, part of the time row" count
                     (map (lambda (s) (/ (sample-gc-real-ns s) n)) ss))
            (out-row show-count (string-append tag "-gc-count") "count"
                     "collections per run" count
                     (map sample-gc-count ss)))
          (print-rows (cdr bs) (+ j 1))))))

  ;;; Objects

  ;; Is s a prefix of t?
  (define (prefix? s t)
    (and (<= (string-length s) (string-length t))
         (string=? s (substring t 0 (string-length s)))))

  ;; Loads (vhc runtime) and runs the code of all its libraries, so
  ;; that a timed compile or load after it only times its own work.
  ;; Exit 2 if the runtime was not loaded from the object root of the
  ;; libdirs: Chez loads a stale .so's source instead, at the process
  ;; level, with no warning.
  (define (load-runtime!)
    (environment '(vhc runtime))
    (let ([so (library-object-filename '(vhc runtime thunk))]
          [objs (map cdr (filter (lambda (d) (not (string=? (car d) (cdr d))))
                                 (library-directories)))])
      (unless (and so (exists (lambda (o) (prefix? (string-append o "/") so)) objs))
        (fail 2 "m2-bench: stale runtime root: run runtime-obj.sh")))
    (for-each invoke-library
              (library-requirements '(vhc runtime)
                                    (library-requirements-options import))))

  ;; The text of condition c, as Chez prints it.
  (define (condition-text c)
    (call-with-string-output-port (lambda (p) (display-condition c p))))

  (define instance-hint
    (string-append "\n(the runtime root changed since the compile:"
                   " build it again, then compile again)"))

  ;; Loads the object file path into the interaction environment, and
  ;; gives its sample (wall, bytes, ...). Exit 2 if it fails.
  (define (load-so! path)
    (unless (file-exists? path)
      (fail 2 (string-append "m2-bench: no such file: " path)))
    (guard (c [else
               (let ([msg (condition-text c)])
                 (fail 2 (string-append
                          "m2-bench: " path ": load failed: " msg
                          (if (string-search msg "different compilation instance")
                              instance-hint
                              ""))))])
      (sample-thunk (lambda () (load path)))))

  ;; Is sub in s?
  (define (string-search s sub)
    (let ([n (string-length s)] [m (string-length sub)])
      (let loop ([i 0])
        (cond
          [(> (+ i m) n) #f]
          [(string=? (substring s i (+ i m)) sub) #t]
          [else (loop (+ i 1))]))))

  ;; The procedure bound to the top-level symbol sym. Exit 2 if none.
  (define (top-proc sym)
    (if (top-level-bound? sym)
        (let ([v (top-level-value sym)])
          (if (procedure? v)
              v
              (fail 2 (format #f "m2-bench: ~s is not a procedure" sym))))
        (fail 2 (format #f "m2-bench: ~s is not bound" sym))))

  ;; The size of the file path in bytes. Exit 2 if it is missing.
  (define (file-bytes path)
    (if (file-exists? path)
        (call-with-port (open-file-input-port path) port-length)
        (fail 2 (string-append "m2-bench: no such file: " path))))

  ;;; Reading and merging rows

  ;; One row read back: the numbers are exact (integers) or flonums.
  (define-record-type row
    (fields tag chez value lo hi unit runs note)
    (sealed #t))

  ;; s split at tabs.
  (define (split-tabs s)
    (let loop ([i 0] [start 0] [acc '()])
      (cond
        [(= i (string-length s))
         (reverse (cons (substring s start i) acc))]
        [(char=? (string-ref s i) #\tab)
         (loop (+ i 1) (+ i 1) (cons (substring s start i) acc))]
        [else (loop (+ i 1) start acc)])))

  (define (row-number file s)
    (or (string->number s)
        (fail 2 (format #f "m2-bench: ~a: not a number: ~a" file s))))

  ;; The rows of file, H rows and blank lines skipped. Exit 2 on a bad
  ;; line, or on a tag seen twice in the file.
  (define (read-rows file)
    (unless (file-exists? file)
      (fail 2 (string-append "m2-bench: no such file: " file)))
    (let ([seen (make-hashtable string-hash string=?)])
      (call-with-input-file file
        (lambda (p)
          (let loop ([acc '()])
            (let ([line (get-line p)])
              (cond
                [(eof-object? line) (reverse acc)]
                [(or (= (string-length line) 0) (prefix? "H\t" line))
                 (loop acc)]
                [else
                 (let ([fs (split-tabs line)])
                   (unless (= (length fs) 8)
                     (fail 2 (format #f "m2-bench: ~a: bad row: ~a" file line)))
                   (when (hashtable-contains? seen (car fs))
                     (fail 2 (format #f "m2-bench: ~a: tag twice: ~a" file (car fs))))
                   (hashtable-set! seen (car fs) #t)
                   (loop (cons (make-row (list-ref fs 0) (list-ref fs 1)
                                         (row-number file (list-ref fs 2))
                                         (row-number file (list-ref fs 3))
                                         (row-number file (list-ref fs 4))
                                         (list-ref fs 5)
                                         (row-number file (list-ref fs 6))
                                         (list-ref fs 7))
                               acc)))])))))))

  ;; Reads the rows of files (one per process, say) and prints one row
  ;; per tag, in first-seen order: the median of the values, the
  ;; smallest min, the largest max, runs = the number of rows. Exit 2
  ;; if a tag has two units or two Chez versions.
  (define (merge-rows files)
    (let ([by-tag (make-hashtable string-hash string=?)]
          [tags '()])
      ;; by-tag: tag -> its rows, newest first. tags: newest first.
      (for-each
       (lambda (file)
         (for-each
          (lambda (r)
            (let ([old (hashtable-ref by-tag (row-tag r) '())])
              (when (null? old) (set! tags (cons (row-tag r) tags)))
              (hashtable-set! by-tag (row-tag r) (cons r old))))
          (read-rows file)))
       files)
      (for-each
       (lambda (tag)
         (let* ([rs (reverse (hashtable-ref by-tag tag '()))]
                [r0 (car rs)])
           (for-each
            (lambda (r)
              (unless (and (string=? (row-unit r) (row-unit r0))
                           (string=? (row-chez r) (row-chez r0)))
                (fail 2 (format #f "m2-bench: ~a: rows differ in unit or chez" tag))))
            rs)
           (print-row tag (row-chez r0)
                      (show-num (median (map row-value rs)))
                      (show-num (smallest (map row-lo rs)))
                      (show-num (largest (map row-hi rs)))
                      (row-unit r0) (length rs)
                      (string-append (row-note r0) " (median of "
                                     (number->string (length rs)) " processes)"))))
       (reverse tags)))))
