;;; Per-phase timers of vhc-backend (spec §2.2, "How each side is
;;; measured"). The phases are in vhc/chr/timing.chr.
;;;
;;; A timer is made per run and passed to the code that is timed: no
;;; global state (STYLE.md). A module span (with-module!) holds the
;;; phases (with-phase!) of one file.
(library (vhc backend timing)
  (export
    ;; Making
    new-timer make-cpu-timer
    ;; Timing
    with-module! with-phase! set-module!
    ;; Output
    total-lines)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (prefix (ychr ground-types timing) timing:))

  #| Note [Timer clock]

  The clock is the process CPU time, (current-time 'time-process), in
  ns. It is the same clock as GHC's getCPUTime, which gives the PP rows
  of bench-step0 (§2.2), so the numbers are comparable, and a busy
  machine doesn't skew them. Real time is not recorded. Lines show ms
  with 3 decimals, like GHC's dump. The clock is a field of the timer,
  so a test can pass a fake one.

  A module span runs from before the file is read to the end of its
  work. The driver phase is what the phases inside it leave: the span's
  time minus their sum. The span learns its unit and module while it
  runs (set-module!, after the read). A span that never learns them
  gives no module lines. compile-file! in (vhc backend main) drops
  the lines of a file with diags (status 1). Either way the rows are
  in the totals. A file that can't be read, or has no externals, is
  status 2: no totals are printed.

  Phases don't nest: with-phase! inside another with-phase! is an
  error, and so is a driver time below 0 (the clock went back, or a
  phase was counted twice). A span's rows are kept apart until the span
  ends, then they go to the totals. compile never compiles a module
  twice (two files of one module are an error), so each module gets
  one set of lines.

  An exception inside a phase drops its row and clears the flags before
  it goes on (guard, then raise the same condition). That makes a
  continuable raise non-continuable: dynamic-wind would keep it, but the
  checker's subset leaves it out (chez.scm). Nothing needs it today:
  run! catches everything.

  compile reads each file once, inside its span: the read phase covers
  the bytes, their hash, the UTF-8 decode and the parse. A file that
  can't be read or isn't UTF-8 raises there and stops the run (status
  2, no totals); the modules before it keep their lines (Note [One
  read per file] in (vhc backend main)).

  Before the files, compile reads each header (line 2) and finds the
  order in one span with no name: a read row and a driver row, in the
  totals only. A Core-only iface built for a module needed before its
  turn (Note [Given modules] in (vhc backend imports)) is timed inside
  the importer's iface phase, its read included: phases don't nest,
  and read, iface and driver map to the same budget row. A file
  skipped because a module it needs failed has no module lines; its
  time is in the totals.
  |#

  ;; The time of one phase, in ns.
  (define-record-type row
    (fields phase ns)
    (sealed #t))

  ;; clock: gives the time in ns. span: the rows of the open span,
  ;; newest first. name: the unit and module of the open span, once
  ;; known. totals: the rows of the closed spans.
  (define-record-type timer
    (fields clock (mutable span) (mutable name) (mutable totals)
            (mutable span-open?) (mutable phase-open?))
    (sealed #t))

  ;; A timer on the given clock (a procedure with no arguments).
  (define (new-timer clock) (make-timer clock '() none '() #f #f))

  ;; A timer on the process CPU time (see Note [Timer clock]).
  (define (make-cpu-timer) (new-timer process-ns))

  (define (process-ns)
    (let ([t (current-time 'time-process)])
      (+ (* (time-second t) 1000000000) (time-nanosecond t))))

  ;; Runs thunk as the module span. Returns (lines . value): the lines
  ;; of the span, "timing UNIT MODULE PHASE MS" for each phase that
  ;; ran, and the value of thunk. The lines are empty if the span has no
  ;; name.
  (define (with-module! timer thunk)
    (when (timer-span-open? timer) (error 'with-module! "spans don't nest"))
    (timer-span-set! timer '())
    (timer-name-set! timer none)
    (timer-span-open?-set! timer #t)
    (let* ([t0 ((timer-clock timer))]
           [v (guard (c [else (close-span! timer) (raise c)])
                (thunk))]
           [t1 ((timer-clock timer))]
           [driver (- (- t1 t0) (sum-ns (timer-span timer)))])
      (when (< driver 0) (close-span! timer) (error 'with-module! "negative driver time"))
      (let* ([rows (cons (make-row timing:driver driver) (timer-span timer))]
             [lines (cond
                      [(timer-name timer)
                       => (lambda (n)
                            (phase-lines (string-append "timing " (fst n) " " (snd n))
                                         rows))]
                      [else '()])])
        (timer-totals-set! timer (append rows (timer-totals timer)))
        (close-span! timer)
        (pair lines v))))

  (define (close-span! timer)
    (timer-span-set! timer '())
    (timer-span-open?-set! timer #f)
    (timer-phase-open?-set! timer #f))

  ;; Names the open span.
  (define (set-module! timer unit module)
    (timer-name-set! timer (some (pair unit module))))

  ;; Runs thunk, adds a row for the time it took to the open span.
  ;; Returns its value.
  (define (with-phase! timer phase thunk)
    (cond
      [(not (timer-span-open? timer)) (error 'with-phase! "no module span")]
      [(timer-phase-open? timer) (error 'with-phase! "phases don't nest")]
      [else
       (timer-phase-open?-set! timer #t)
       (let* ([t0 ((timer-clock timer))]
              [v (guard (c [else (timer-phase-open?-set! timer #f) (raise c)])
                   (thunk))]
              [t1 ((timer-clock timer))])
         (timer-phase-open?-set! timer #f)
         (when (< t1 t0) (error 'with-phase! "negative phase time"))
         (timer-span-set! timer (cons (make-row phase (- t1 t0)) (timer-span timer)))
         v)]))

  (define (phase-name p)
    (match p
      [(timing:read) "read"]
      [(timing:lower) "lower"]
      [(timing:codegen) "codegen"]
      [(timing:chez) "chez"]
      [(timing:iface) "iface"]
      [(timing:driver) "driver"]))

  ;; In the order of the pipeline.
  (define all-phases
    (list timing:read timing:lower timing:codegen timing:chez timing:iface
          timing:driver))

  (define (sum-ns rows) (fold-left (lambda (acc r) (+ acc (row-ns r))) 0 rows))

  ;; ns as ms with 3 decimals, rounded: 1234567 is "1.235".
  (define (format-ms ns)
    (let* ([us (quotient (+ ns 500) 1000)]
           [frac (number->string (remainder us 1000))])
      (string-append (number->string (quotient us 1000)) "."
                     (make-string (- 3 (string-length frac)) #\0) frac)))

  ;; "PREFIX PHASE MS" for each phase that has rows, in pipeline order.
  (define (phase-lines prefix rows)
    (fold-right
     (lambda (p acc)
       (let ([ps (filter (lambda (r) (eq? (row-phase r) p)) rows)])
         (if (null? ps)
             acc
             (cons (string-append prefix " " (phase-name p) " " (format-ms (sum-ns ps)))
                   acc))))
     '()
     all-phases))

  ;; "timing-total PHASE MS" for each phase that ran, over all the spans
  ;; so far.
  (define (total-lines timer)
    (phase-lines "timing-total" (timer-totals timer))))
