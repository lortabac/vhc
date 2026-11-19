;;; Core size spike: times the Core reader, printer and Lint on the big file
;;; from gen-big.ss. See README.md. Run it with make bench-core.
;;;
;;; run.ss [FILE]    (default build/spikes/core-size/big.vcore)
;;; Env: RUNS (rounds, default 5).
;;;
;;; Each case runs RUNS times, each time after a full collect. ms is
;;; real time, cpu is CPU time, alloc is what the case allocated
;;; (sstats-bytes: total, not peak). The text is read from the file
;;; once, before all the cases (no UTF-8 decode, no process start).
;;; Medians. Baseline: one get-datum loop over a string port on the
;;; text. baseline-lines (the text split with get-line, one string
;;; port per line) is kept as a second row. Ratios are to the first.
;;; lint is Lint on the vcore already read; check-lint is read, lint,
;;; print and compare (what check --lint does).
;;; Also: the retained heap of a read (a full collect with the vcore
;;; held, then bytes-allocated), the same after lint and check-lint,
;;; the size of the text, and the peak RSS of the run (VmHWM).
(import (chezscheme)
        (vhc std)
        (vhc core read)
        (vhc core lint)
        (vhc core print))

(define path
  (if (pair? (command-line-arguments))
      (car (command-line-arguments))
      "build/spikes/core-size/big.vcore"))
(define runs
  (let ([r (getenv "RUNS")]) (if (and r (> (string-length r) 0)) (string->number r) 5)))

;; Runs (thunk) after a collect. Gives (ms . bytes).
(define (full-collect) (collect (collect-maximum-generation)))

(define (time-ms t) (+ (* 1000 (time-second t)) (quotient (time-nanosecond t) 1000000)))

;; Runs (thunk) after a full collect. Gives (ms cpu-ms bytes).
(define (measure thunk)
  (full-collect)
  (let* ([s0 (statistics)]
         [t0 (real-time)])
    (thunk)
    (let ([t1 (real-time)]
          [d (sstats-difference (statistics) s0)])
      (list (- t1 t0) (time-ms (sstats-cpu d)) (sstats-bytes d)))))

(define (median xs)
  (list-ref (list-sort < xs) (quotient (length xs) 2)))

;; A case: (name thunk). Gives (name ms-median bytes-median).
(define (run-case name thunk)
  (let ([rs (map (lambda (i) (measure thunk)) (iota runs))])
    (list name (median (map car rs)) (median (map cadr rs)) (median (map caddr rs)))))

(define text (read-file->string path))

(define (read-text)
  (let-values ([(v diags) (read-core-text path text)])
    (unless (and v (null? diags)) (error 'run "the file does not read" diags))
    v))

;; Bytes the vcore keeps alive after a full collect, text held. The
;; vcore goes in a box, so the collect sees it alive.
(define (retained read)
  (full-collect)
  (let* ([b0 (bytes-allocated)]
         [box (make-vector 1 (read))])
    (full-collect)
    (let ([b1 (bytes-allocated)])
      (vector-set! box 0 #f)
      (- b1 b0))))

(define retained-intern (retained read-text))
(define retained-no-intern (retained (lambda () (parameterize ([current-intern-names? #f]) (read-text)))))

(define the-vcore (read-text))

;; Does line match text at pos, followed by LF? Gives the new pos, or
;; raises.
(define (match-line! line text pos)
  (let ([n (string-length line)])
    (let loop ([i 0])
      (cond
        [(= i n)
         (unless (and (< (+ pos n) (string-length text))
                      (char=? (string-ref text (+ pos n)) #\newline))
           (error 'check "line end differs" pos))
         (+ pos n 1)]
        [(and (< (+ pos i) (string-length text))
              (char=? (string-ref line i) (string-ref text (+ pos i))))
         (loop (+ i 1))]
        [else (error 'check "line differs" pos)]))))

;; What bin/vhc-core check does after the read.
(define (print-compare v)
  (let ([pos 0])
    (for-each-vcore-line
     (lambda (line) (set! pos (match-line! line text pos)))
     v)))

(define (baseline)
  (let ([in (open-string-input-port text)])
    (let loop ([n 0])
      (let ([d (get-datum in)])
        (unless (eof-object? d) (loop (+ n 1)))))))

(define (baseline-lines)
  (let ([in (open-string-input-port text)])
    (let loop ([n 0])
      (let ([line (get-line in)])
        (unless (eof-object? line)
          (let ([d (get-datum (open-string-input-port line))])
            (when (eof-object? d) (error 'baseline "empty line" n)))
          (loop (+ n 1)))))))

(define (intern-off thunk)
  (parameterize ([current-intern-names? #f]) (thunk)))

;; Lint on the vcore that is already read. Diags must be empty.
(define (lint-text)
  (let ([diags (lint-vcore path the-vcore)])
    (unless (null? diags) (error 'run "the file does not lint" (car diags)))
    diags))

;; What bin/vhc-core check --lint does: read, lint, print and compare.
(define (check-lint)
  (let ([v (read-text)])
    (let ([diags (lint-vcore path v)])
      (unless (null? diags) (error 'run "the file does not lint" (car diags))))
    (print-compare v)))

;; Heap kept after a lint, and after a check-lint (the result is held).
(define retained-lint (retained lint-text))
(define retained-check-lint (retained check-lint))

(define cases
  (list
   (cons 'baseline baseline)
   (cons 'baseline-lines baseline-lines)
   (cons 'read-intern read-text)
   (cons 'read-no-intern (lambda () (intern-off read-text)))
   (cons 'print (lambda () (vcore->string the-vcore)))
   (cons 'print-lines (lambda () (for-each-vcore-line (lambda (l) l) the-vcore)))
   (cons 'check (lambda () (print-compare (read-text))))
   (cons 'check-no-intern (lambda () (intern-off (lambda () (print-compare (read-text))))))
   (cons 'lint lint-text)
   (cons 'check-lint check-lint)))

(define results
  (map (lambda (c) (run-case (car c) (cdr c))) cases))

(define (fmt x) (number->string (/ (round (* x 100)) 100.0)))

(define (mb x) (fmt (/ x 1048576.0)))
(define (vm-hwm)
  (guard (c [#t "?"])
    (call-with-input-file "/proc/self/status"
      (lambda (p)
        (let loop ()
          (let ([l (get-line p)])
            (cond
              [(eof-object? l) "?"]
              [(and (> (string-length l) 6) (string=? (substring l 0 6) "VmHWM:"))
               (let ([kb (string->number (list-ref (let split ([cs (string->list (substring l 6 (string-length l)))] [cur '()] [acc '()])
                                                    (cond
                                                      [(null? cs) (reverse (if (null? cur) acc (cons (list->string (reverse cur)) acc)))]
                                                      [(char-whitespace? (car cs)) (split (cdr cs) '() (if (null? cur) acc (cons (list->string (reverse cur)) acc)))]
                                                      [else (split (cdr cs) (cons (car cs) cur) acc)]))
                                                  0))])
                 (if kb (mb (* kb 1024)) "?"))]
              [else (loop)])))))))

(printf "file ~a: ~a chars, ~a rounds, medians\n" path (string-length text) runs)
(printf "~18a ~8a ~8a ~9a ~8a ~8a\n" "case" "ms" "cpu ms" "alloc MB" "t/base" "mb/base")
(for-each
 (lambda (r)
   (printf "~18a ~8a ~8a ~9a ~8a ~8a\n"
           (car r) (cadr r) (caddr r) (mb (cadddr r))
           (fmt (/ (cadr r) (cadr (car results))))
           (fmt (/ (cadddr r) (cadddr (car results))))))
 results)
(let ([base (assq 'read-intern results)]
      [lint (assq 'lint results)])
  (printf "lint / read (intern on): time ~a, cpu ~a, alloc ~a\n"
          (fmt (/ (cadr lint) (cadr base)))
          (fmt (/ (caddr lint) (caddr base)))
          (fmt (/ (cadddr lint) (cadddr base)))))
(printf "text string: ~a MB (4 bytes per char)\n" (mb (* 4 (string-length text))))
(printf "retained by the vcore: ~a MB with interning, ~a MB without\n"
        (mb retained-intern) (mb retained-no-intern))
(printf "retained after lint: ~a MB, after check --lint: ~a MB\n"
        (mb retained-lint) (mb retained-check-lint))
(printf "peak RSS of this run (VmHWM): ~a MB\n" (vm-hwm))
