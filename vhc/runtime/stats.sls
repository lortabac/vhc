;;; The +RTS -s report (spec §8.9, D254): our rts/Stats.c, the
;;; summary part. The numbers come from Chez's statistics and clocks.
;;; See Note [The -s report].
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; STYLE rules, and does:
;;; - top-level variables that are set! (whether -s is on, the FILE*,
;;;   the snapshots, the samples). They are the RTS's own globals.
;;;   The samples change in a window (timed-collect!); the rest only
;;;   at start and exit, with one thread;
;;; - the FILE* is 0 for stderr, as GHC's NULL;
;;; - guard with else around the writes: best effort, at the edge.
;;;
;;; The collect-request-handler is a global parameter: one for every
;;; Haskell thread (and every OS thread, M12). stats-start! wraps the
;;; one installed when it runs, so the handler that polls dead weaks
;;; and finds unreachable threads (S04) must be installed before it,
;;; in hs-main, or wrap it in turn. Then the -s samples time the
;;; whole handler. (bytes-allocated) takes Chez's tc mutex, which is
;;; recursive: fine in the handler.
(library (vhc runtime stats)
  (export stats-start! stats-init-done! stats-exit-start! stats-report! stats-collect!
          make-stats-snapshot snapshots->summary make-stats-summary stats-text
          ;; Clocks, for sched and rts
          time->ns monotonic-ns)
  (import (chezscheme)
          (only (vhc runtime ffi) foreign-procedure-for write-fd!))

  #| Note [The -s report]

  GHC's report_summary (rts/Stats.c), non-threaded, with what Chez
  can tell us:

  - bytes allocated: (sstats-bytes (statistics)), since Chez started,
    so the code load counts too.
  - maximum residency: the heap without Chez's static boot heap,
    (bytes-allocated) - (bytes-allocated 'static), right after each
    collection; the max of them. Still an upper bound: Chez gives no
    live size. The line is there only after at least one collection
    (GHC: one major GC).
  - total memory in use: (maximum-memory-bytes), in MiB.
  - one GC row, "All", for every generation: the count, GC cpu and
    real time since the end of INIT (the GC line's span, so the row
    and the GC line agree, as in GHC); avg pause = real / count; max
    pause from our timing around each collection.
  - left out, as Chez has no number: bytes copied, slop,
    fragmentation.

  Times use three snapshots: the end of INIT (just before main
  runs), the exit's start (before the exit's flush) and the end
  (after it). CPU is the process clock (time-process), elapsed is
  Chez's monotonic clock, which starts in Sscheme_init, before the
  boot files load. With g(t) the GC time at snapshot t:

  - INIT = init. It holds the code load, and the collections during
    it: they show nowhere else.
  - MUT = (exit - init) - (g(exit) - g(init)).
  - GC = g(end) - g(init).
  - EXIT = (end - exit) - (g(end) - g(exit)).
  - Total = end.

  So INIT + MUT + GC + EXIT = Total, as in GHC. MUT cpu below 0 is
  0, and a Total of 0 is 1 ns, as GHC.

  Collections are seen two ways: our collect-request-handler (it
  calls the old one, then takes the sample) and stats-collect!, which
  the perform*GC entries use. The samples start again at the end of
  INIT, so they cover the same span as the row.

  Nothing is set up without -s: then every call here does nothing.
  |#

  ;;; State

  ;; Is -s on?
  (define on? #f)

  ;; The stats file's FILE*, or 0 for stderr.
  (define file 0)

  ;; One reading of the clocks, in ns: process cpu, elapsed, then
  ;; Chez's GC count, GC cpu and GC elapsed.
  (define-record-type stats-snapshot
    (fields cpu real gc-count gc-cpu gc-real)
    (sealed #t))

  (define init-snap #f)
  (define exit-snap #f)

  ;; The collections we timed: how many, the biggest residency and the
  ;; longest pause (ns).
  (define samples 0)
  (define max-residency 0)
  (define max-pause 0)

  ;; A Chez time in ns, an exact integer.
  (define (time->ns t)
    (+ (* (time-second t) 1000000000) (time-nanosecond t)))

  ;; The monotonic clock in ns: delay#'s clock and getMonotonicNSec.
  (define (monotonic-ns) (time->ns (current-time 'time-monotonic)))

  (define (take-snapshot)
    (let ([s (statistics)])
      (make-stats-snapshot (time->ns (current-time 'time-process)) (monotonic-ns)
                           (sstats-gc-count s)
                           (time->ns (sstats-gc-cpu s)) (time->ns (sstats-gc-real s)))))

  ;; Runs (thunk), a collection, and takes a sample after it.
  ;; performGC runs it from any thread, and the collect handler too.
  ;; bytes-allocated is a call, where a switch or the handler could
  ;; land, so it runs first and the three set!s are one window (Note
  ;; [RTS state windows] in (vhc runtime rts)).
  (define (timed-collect! thunk)
    (let ([t0 (monotonic-ns)])
      (thunk)
      (let* ([pause (- (monotonic-ns) t0)]
             [residency (- (bytes-allocated) (bytes-allocated 'static))])
        (disable-interrupts)
        (set! samples (+ samples 1))
        (set! max-residency (max max-residency residency))
        (set! max-pause (max max-pause pause))
        (enable-interrupts))))

  ;;; The C calls

  (define (c-fopen path mode)
    ((foreign-procedure-for "fopen" '(unlifted unlifted) 'addr) path mode))

  ;; bv and a NUL.
  (define (c-string bv)
    (let ([r (make-bytevector (+ (bytevector-length bv) 1) 0)])
      (bytevector-copy! bv 0 r 0 (bytevector-length bv))
      r))

  ;; Writes bv to the stats file, or to fd 2 (GHC's debugBelch). A
  ;; write error is dropped.
  (define (write-out! bv)
    (guard (e [else (void)])
      (if (= file 0)
          (write-fd! 2 bv)
          (begin
            ((foreign-procedure-for "fwrite" '(unlifted word64 word64 addr) 'word64)
             bv 1 (bytevector-length bv) file)
            ((foreign-procedure-for "fflush" '(addr) 'int32) file)))))

  ;;; Entries

  ;; Turns -s on. path: the file's name (a bytevector), or #f for
  ;; stderr. header: the file's first line (stats-header-line in
  ;; (vhc runtime rtsflags)), not written to stderr. #f if the file
  ;; can't be opened (GHC: fopen "w+"), else #t.
  (define (stats-start! path header)
    (let ([f (if path (c-fopen (c-string path) (c-string (string->utf8 "w+"))) 0)])
      (cond
        [(and path (= f 0)) #f]
        [else
         (set! on? #t)
         (set! file f)
         (when path
           (write-out! header))
         (let ([old (collect-request-handler)])
           (collect-request-handler (lambda () (timed-collect! old))))
         #t])))

  ;; The end of INIT: hs-main calls it just before main runs. The
  ;; samples start again here.
  (define (stats-init-done!)
    (when on?
      (set! samples 0)
      (set! max-residency 0)
      (set! max-pause 0)
      (set! init-snap (take-snapshot))))

  ;; The start of the exit, before its flush.
  (define (stats-exit-start!)
    (when on?
      (set! exit-snap (take-snapshot))))

  ;; The end: writes the report and closes the file. -s is off after
  ;; it. Without the two snapshots before (an exit before main), it
  ;; writes nothing.
  (define (stats-report!)
    (when (and on? init-snap exit-snap)
      (let* ([end (take-snapshot)]
             [summary (snapshots->summary init-snap exit-snap end
                                          (sstats-bytes (statistics)) samples
                                          max-residency (maximum-memory-bytes)
                                          max-pause)])
        (write-out! (string->utf8 (stats-text summary)))
        (unless (= file 0)
          (guard (e [else (void)])
            ((foreign-procedure-for "fclose" '(addr) 'int32) file)))
        (set! on? #f))))

  ;; (collect g), timed and sampled when -s is on.
  (define (stats-collect! g)
    (if on?
        (timed-collect! (lambda () (collect g)))
        (collect g)))

  ;;; The text

  ;; What the report shows. Exact integers: bytes, a count, ns.
  ;; samples: collections timed; max-residency: used only when
  ;; samples > 0. gc-count and max-pause: the GC row, whose times are
  ;; the GC line's. Then the phases of Note [The -s report].
  (define-record-type stats-summary
    (fields allocated samples max-residency memory gc-count max-pause
            init-cpu init-real mut-cpu mut-real gc-cpu gc-real
            exit-cpu exit-real total-cpu total-real)
    (sealed #t))

  ;; The summary from the three snapshots (Note [The -s report]) and
  ;; the other numbers. Pure.
  (define (snapshots->summary at-init at-exit at-end allocated samples max-residency
                              memory max-pause)
    (define (cpu-span a b)
      (- (- (stats-snapshot-cpu b) (stats-snapshot-cpu a))
         (- (stats-snapshot-gc-cpu b) (stats-snapshot-gc-cpu a))))
    (define (real-span a b)
      (- (- (stats-snapshot-real b) (stats-snapshot-real a))
         (- (stats-snapshot-gc-real b) (stats-snapshot-gc-real a))))
    (make-stats-summary
     allocated samples max-residency memory
     (- (stats-snapshot-gc-count at-end) (stats-snapshot-gc-count at-init)) max-pause
     (stats-snapshot-cpu at-init) (stats-snapshot-real at-init)
     (max 0 (cpu-span at-init at-exit)) (real-span at-init at-exit)
     (- (stats-snapshot-gc-cpu at-end) (stats-snapshot-gc-cpu at-init))
     (- (stats-snapshot-gc-real at-end) (stats-snapshot-gc-real at-init))
     (cpu-span at-exit at-end) (real-span at-exit at-end)
     (stats-snapshot-cpu at-end) (stats-snapshot-real at-end)))

  ;; n with commas every three digits, as GHC's showStgWord64.
  (define (commas n)
    (let ([s (number->string n)])
      (if (< n 1000)
          s
          (string-append (commas (quotient n 1000)) ","
                         (pad-left (number->string (remainder n 1000)) 3 #\0)))))

  (define (pad-left s width c)
    (if (< (string-length s) width)
        (string-append (make-string (- width (string-length s)) c) s)
        s))

  ;; The exact number x with d decimals, rounded to nearest, at least
  ;; width chars: printf's %width.df.
  (define (fixed x d width)
    (let* ([scale (expt 10 d)]
           [n (round (* (abs x) scale))]
           [int (number->string (quotient n scale))]
           [frac (pad-left (number->string (remainder n scale)) d #\0)]
           [sign (if (and (< x 0) (> n 0)) "-" "")])
      (pad-left (string-append sign int (if (> d 0) (string-append "." frac) "")) width
                #\space)))

  ;; ns as seconds: %width.df.
  (define (secs ns d width) (fixed (/ ns 1000000000) d width))

  ;; num / den as a percent: %width.1f.
  (define (percent num den width) (fixed (/ (* 100 num) den) 1 width))

  ;; The report for summary s, as GHC's report_summary prints it.
  (define (stats-text s)
    (let* ([total-cpu (max 1 (stats-summary-total-cpu s))]
           [total-real (max 1 (stats-summary-total-real s))]
           [mut-cpu (stats-summary-mut-cpu s)]
           [gc-cpu (stats-summary-gc-cpu s)]
           [gc-real (stats-summary-gc-real s)]
           [count (stats-summary-gc-count s)]
           [allocated (stats-summary-allocated s)]
           [mib (* 1024 1024)])
      (call-with-string-output-port
       (lambda (p)
         (define (line . parts)
           (for-each (lambda (x) (put-string p x)) parts)
           (newline p))
         (define (phase name cpu real)
           (line "  " name "time  " (secs cpu 3 7) "s  (" (secs real 3 7) "s elapsed)"))
         (line (pad-left (commas allocated) 16 #\space) " bytes allocated in the heap")
         (when (> (stats-summary-samples s) 0)
           (line (pad-left (commas (stats-summary-max-residency s)) 16 #\space)
                 " bytes maximum residency (" (number->string (stats-summary-samples s))
                 " sample(s))"))
         (line (pad-left (number->string (quotient (stats-summary-memory s) mib))
                         16 #\space)
               " MiB total memory in use")
         (line)
         (line "                                     "
               "Tot time (elapsed)  Avg pause  Max pause")
         (line "  All        " (pad-left (number->string count) 5 #\space) " colls, "
               (pad-left "0" 5 #\space) " par   "
               (secs gc-cpu 3 6) "s  " (secs gc-real 3 6) "s     "
               (secs (if (= count 0) 0 (quotient gc-real count)) 4 3) "s    "
               (secs (stats-summary-max-pause s) 4 3) "s")
         (line)
         (phase "INIT    " (stats-summary-init-cpu s) (stats-summary-init-real s))
         (phase "MUT     " mut-cpu (stats-summary-mut-real s))
         (phase "GC      " gc-cpu gc-real)
         (phase "EXIT    " (stats-summary-exit-cpu s) (stats-summary-exit-real s))
         (phase "Total   " total-cpu total-real)
         (line)
         (line "  %GC     time     " (percent gc-cpu total-cpu 5) "%  ("
               (percent gc-real total-real 0) "% elapsed)")
         (line)
         (line "  Alloc rate    "
               (commas (if (<= mut-cpu 0) 0 (quotient (* allocated 1000000000) mut-cpu)))
               " bytes per MUT second")
         (line)
         (line "  Productivity "
               (percent (- total-cpu gc-cpu (stats-summary-init-cpu s)
                           (stats-summary-exit-cpu s))
                        total-cpu 5)
               "% of total user, "
               (percent (- total-real gc-real (stats-summary-init-real s)
                           (stats-summary-exit-real s))
                        total-real 0)
               "% of total elapsed")
         (line))))))
