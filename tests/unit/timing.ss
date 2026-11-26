;;; (vhc backend timing): spans, phases and lines (spec §2.2), with a
;;; fake clock that gives the times in order, in ns.
(import (chezscheme)
        (tests harness)
        (tests unit-util)
        (vhc backend timing)
        (prefix (ychr ground-types timing) timing:))

;; A timer whose clock gives the times in order.
(define (fake-timer times)
  (new-timer (lambda ()
               (let ([t (car times)])
                 (set! times (cdr times))
                 t))))

;; ms are ns / 10^6: 10 ms is 10000000.
(define (ms n) (* n 1000000))

;; Reads: span start 0; lower 1..11 (10 ms); lower 11..16 (5 ms); read
;; 16..17 (1 ms); span end 40, so the driver is 40 - 16 = 24.
(let* ([t (fake-timer (map ms '(0 1 11 11 16 16 17 40)))]
       [r (with-module! t
            (lambda ()
              (set-module! t "u" "M")
              (let ([a (with-phase! t timing:lower (lambda () 'a))])
                (with-phase! t timing:lower (lambda () 'b))
                (with-phase! t timing:read (lambda () 'c))
                a)))])
  (check-equal! "the value" 'a (cdr r))
  (check-equal! "lines: summed, in pipeline order"
                '("timing u M read 1.000" "timing u M lower 15.000"
                  "timing u M driver 24.000")
                (car r))
  (check-equal! "totals"
                '("timing-total read 1.000" "timing-total lower 15.000"
                  "timing-total driver 24.000")
                (total-lines t)))

;; The same module twice: the lines of the second span are its own, the
;; totals count both.
(let ([t (fake-timer (map ms '(0 1 3 10 10 11 13 20)))])
  (define (span!)
    (with-module! t
      (lambda ()
        (set-module! t "u" "M")
        (with-phase! t timing:iface (lambda () 'x)))))
  (check-equal! "first span" '("timing u M iface 2.000" "timing u M driver 8.000")
                (car (span!)))
  (check-equal! "second span" '("timing u M iface 2.000" "timing u M driver 8.000")
                (car (span!)))
  (check-equal! "totals count both"
                '("timing-total iface 4.000" "timing-total driver 16.000")
                (total-lines t)))

;; A span with no name: no lines, but the totals have its time.
(let ([t (fake-timer (map ms '(0 1 3 5)))])
  (check-equal! "no name: no lines" '()
                (car (with-module! t (lambda ()
                                       (with-phase! t timing:read (lambda () 1))))))
  (check-equal! "no name: totals"
                '("timing-total read 2.000" "timing-total driver 3.000")
                (total-lines t)))

;; Rounding to 3 decimals.
(let ([t (fake-timer '(0 0 1234567 1234567))])
  (check-equal! "rounded"
                '("timing u M read 1.235" "timing u M driver 0.000")
                (car (with-module! t
                       (lambda ()
                         (set-module! t "u" "M")
                         (with-phase! t timing:read (lambda () 1)))))))

;; Phases don't nest, and a phase needs a span.
(let ([t (fake-timer (map ms '(0 1 2 3 4 5 6 7)))])
  (check-error! "nested phases"
                (lambda ()
                  (with-module! t
                    (lambda ()
                      (with-phase! t timing:codegen
                        (lambda () (with-phase! t timing:chez (lambda () 1))))))))
  (check-error! "phase with no span"
                (lambda () (with-phase! t timing:chez (lambda () 1)))))

;; An exception inside a phase drops its row, and the timer works again.
(let ([t (fake-timer (map ms '(0 1 2 3 4 5 6 7 8 9 10)))])
  (check-error! "exception in a phase"
                (lambda ()
                  (with-module! t
                    (lambda ()
                      (with-phase! t timing:lower (lambda () (error 'test "boom")))))))
  (check-equal! "after the exception"
                '("timing u M iface 1.000")
                (list-head
                 (car (with-module! t
                        (lambda ()
                          (set-module! t "u" "M")
                          (with-phase! t timing:iface (lambda () 1)))))
                 1))
  (check-equal! "the dropped row is not in the totals"
                '()
                (filter (lambda (l) (contains? l "lower")) (total-lines t))))

;; The condition that comes out is the original one.
(let ([t (fake-timer (map ms '(0 1)))])
  (check-equal! "same condition" "boom"
                (guard (c [else (condition-message c)])
                  (with-module! t
                    (lambda ()
                      (with-phase! t timing:lower (lambda () (error 'test "boom"))))))))

;; An exception caught inside the span: the failed phase is dropped, its
;; time is in the driver, and later phases work. Reads: span 0; failed
;; phase 1; iface 2..3; end 10.
(let ([t (fake-timer (map ms '(0 1 2 3 10)))])
  (check-equal! "caught inside the span"
                '("timing u M iface 1.000" "timing u M driver 9.000")
                (car (with-module! t
                       (lambda ()
                         (set-module! t "u" "M")
                         (guard (c [else 'caught])
                           (with-phase! t timing:lower (lambda () (error 'test "boom"))))
                         (with-phase! t timing:iface (lambda () 1)))))))

;; A phase with a clock that goes back, and a driver time below 0, are
;; errors.
(check-error! "negative phase"
              (lambda ()
                (let ([t (fake-timer (map ms '(0 5 3 10)))])
                  (with-module! t
                    (lambda () (with-phase! t timing:chez (lambda () 1)))))))

;; A driver time below 0 is an error.
(check-error! "negative driver"
              (lambda ()
                (let ([t (fake-timer (map ms '(0 5 20 10)))])
                  (with-module! t
                    (lambda () (with-phase! t timing:chez (lambda () 1)))))))

;; The real timer: lines are there, ms look like N.NNN.
(define (line-ms line)
  (let loop ([i (- (string-length line) 1)])
    (if (char=? (string-ref line i) #\space)
        (string->number (substring line (+ i 1) (string-length line)))
        (loop (- i 1)))))

(let* ([t (make-cpu-timer)]
       [r (with-module! t
            (lambda ()
              (set-module! t "u" "A")
              (with-phase! t timing:iface (lambda () 1))))])
  (check-equal! "real: two lines" 2 (length (car r)))
  (check! "real: values >= 0"
          (for-all (lambda (l) (>= (line-ms l) 0)) (append (car r) (total-lines t)))))
