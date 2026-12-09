;;; Cost of errno per foreign call (M3/S05.T03). Not in ci. Run by
;;; run.sh, from the repo root, after make build.
;;; Calls C abs N times per round: 1 warm-up round, then RUNS counted,
;;; a collect before each. Prints TSV rows: tag value min max unit
;;; runs. value is the median, in ns per call. The two delta rows are
;;; differences of medians, with no min or max.
(import (chezscheme) (vhc runtime ffi))

(define n 10000000)
(define runs 5)

;; The raw foreign procedure: no errno.
(define raw (foreign-procedure-for "abs" '(int32) 'int32))

;; raw behind a closure: a copy of the shape foreign-call had before
;; errno, not the old code itself.
(define old
  (let ([proc #f])
    (define (get)
      (or proc
          (begin (set! proc raw) raw)))
    (lambda (a) ((get) a))))

;; Chez's __errno convention alone: two values, no cache.
(define conv
  (eval '(foreign-procedure __errno "abs" (integer-32) integer-32) (scheme-environment)))

;; foreign-call today: store, __errno, set-box!.
(define vhc (foreign-call "abs" '(int32) 'int32))

;; Seconds for n calls of f (one value).
(define (round-1 f)
  (collect)
  (let ([t0 (current-time 'time-monotonic)])
    (let loop ([i 0])
      (when (fx< i n)
        (f i)
        (loop (fx+ i 1))))
    (secs (time-difference (current-time 'time-monotonic) t0))))

;; Seconds for n calls of f (two values).
(define (round-2 f)
  (collect)
  (let ([t0 (current-time 'time-monotonic)])
    (let loop ([i 0])
      (when (fx< i n)
        (let-values ([(r e) (f i)]) r)
        (loop (fx+ i 1))))
    (secs (time-difference (current-time 'time-monotonic) t0))))

(define (secs t)
  (+ (time-second t) (/ (time-nanosecond t) 1e9)))

;; ns per call of each counted round, after a warm-up round.
(define (measure run-round f)
  (run-round f)
  (map (lambda (i) (* 1e9 (/ (run-round f) n))) (iota runs)))

(define (median xs)
  (list-ref (list-sort < xs) (quotient (length xs) 2)))

(define (row tag xs)
  (printf "~a\t~,2f\t~,2f\t~,2f\tns/call\t~a\n"
          tag (median xs) (apply min xs) (apply max xs) (length xs)))

;; median(xs) - median(ys). Rounds of two rows ran at different
;; times, so per-round differences mean nothing.
(define (delta-row tag xs ys)
  (printf "~a\t~,2f\t-\t-\tns/call\t~a\n" tag (- (median xs) (median ys)) (length xs)))

(let* ([r-raw (measure round-1 raw)]
       [r-old (measure round-1 old)]
       [r-conv (measure round-2 conv)]
       [r-vhc (measure round-1 vhc)])
  (row "raw" r-raw)
  (row "old" r-old)
  (row "conv" r-conv)
  (row "vhc" r-vhc)
  (delta-row "vhc-old" r-vhc r-old)
  (delta-row "conv-raw" r-conv r-raw))
