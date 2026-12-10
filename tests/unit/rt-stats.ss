;;; Tests for (vhc runtime stats): the -s report's text. An rt- test:
;;; it runs against both variants. run-core.ss runs -s end to end.
(import (chezscheme) (tests harness)
        (only (tests unit-util) run-capture slurp contains? split-lines)
        (vhc runtime stats))

(define ms 1000000)

;; A summary with every field given.
(define summary-a
  (make-stats-summary 1234567890 3 999 (+ (* 5 1024 1024) 5) 7 1234567
                      (* 100 ms) (* 123 ms) (* 500 ms) (* 600 ms) (* 10 ms) (* 20 ms)
                      (* 1 ms) (* 2 ms) (* 611 ms) (* 745 ms)))

(check-equal! "stats-text: every line"
              (string-append
               "   1,234,567,890 bytes allocated in the heap\n"
               "             999 bytes maximum residency (3 sample(s))\n"
               "               5 MiB total memory in use\n"
               "\n"
               "                                     Tot time (elapsed)  Avg pause  Max pause\n"
               "  All            7 colls,     0 par    0.010s   0.020s     0.0029s    0.0012s\n"
               "\n"
               "  INIT    time    0.100s  (  0.123s elapsed)\n"
               "  MUT     time    0.500s  (  0.600s elapsed)\n"
               "  GC      time    0.010s  (  0.020s elapsed)\n"
               "  EXIT    time    0.001s  (  0.002s elapsed)\n"
               "  Total   time    0.611s  (  0.745s elapsed)\n"
               "\n"
               "  %GC     time       1.6%  (2.7% elapsed)\n"
               "\n"
               "  Alloc rate    2,469,135,780 bytes per MUT second\n"
               "\n"
               "  Productivity  81.8% of total user, 80.5% of total elapsed\n"
               "\n")
              (stats-text summary-a))

;; snapshots->summary: three snapshots that give summary-a's numbers.
;; The text is the same, so every field is.
(define (snap cpu real count gc-cpu gc-real)
  (make-stats-snapshot (* cpu ms) (* real ms) count (* gc-cpu ms) (* gc-real ms)))

(check-equal! "snapshots->summary: the phases add up"
              (stats-text summary-a)
              (stats-text (snapshots->summary (snap 100 123 5 4 6) (snap 608 737 9 12 20)
                                              (snap 611 745 12 14 26)
                                              1234567890 3 999 (+ (* 5 1024 1024) 5)
                                              1234567)))

;; MUT cpu below 0 is 0, as GHC.
(check-equal! "snapshots->summary: MUT cpu below 0 is 0"
              "  MUT     time    0.000s  (  0.000s elapsed)"
              (let ([s (snapshots->summary (snap 100 0 0 0 0) (snap 90 0 0 0 0)
                                           (snap 100 0 0 0 0) 0 0 0 0 0)])
                (list-ref (split-lines (stats-text s)) 7)))

;; No sample, every time 0: no residency line, Totals of 1 ns, an
;; alloc rate of 0.
(define (summary-zero allocated init-cpu)
  (make-stats-summary allocated 0 0 0 0 0 init-cpu 0 0 0 0 0 0 0 0 0))

(check-equal! "stats-text: all zero"
              (string-append
               "               0 bytes allocated in the heap\n"
               "               0 MiB total memory in use\n"
               "\n"
               "                                     Tot time (elapsed)  Avg pause  Max pause\n"
               "  All            0 colls,     0 par    0.000s   0.000s     0.0000s    0.0000s\n"
               "\n"
               "  INIT    time    0.000s  (  0.000s elapsed)\n"
               "  MUT     time    0.000s  (  0.000s elapsed)\n"
               "  GC      time    0.000s  (  0.000s elapsed)\n"
               "  EXIT    time    0.000s  (  0.000s elapsed)\n"
               "  Total   time    0.000s  (  0.000s elapsed)\n"
               "\n"
               "  %GC     time       0.0%  (0.0% elapsed)\n"
               "\n"
               "  Alloc rate    0 bytes per MUT second\n"
               "\n"
               "  Productivity 100.0% of total user, 100.0% of total elapsed\n"
               "\n")
              (stats-text (summary-zero 0 0)))

(define (first-line-of s) (car (split-lines (stats-text s))))

(check-equal! "stats-text: commas"
              '("             999 bytes allocated in the heap"
                "           1,000 bytes allocated in the heap"
                "       1,000,001 bytes allocated in the heap")
              (map (lambda (n) (first-line-of (summary-zero n 0))) '(999 1000 1000001)))

;; The INIT line of a summary with init-cpu ns.
(define (init-line ns)
  (list-ref (split-lines (stats-text (summary-zero 0 ns))) 6))

(check-equal! "stats-text: rounded to nearest"
              '("  INIT    time    0.001s  (  0.000s elapsed)"
                "  INIT    time    0.002s  (  0.000s elapsed)"
                "  INIT    time   12.346s  (  0.000s elapsed)")
              (map init-line (list 1499999 1500001 12345678901)))

;;; The bench reads INIT elapsed with this awk (tools/bench-suite.sh,
;;; run_once).

(define init-awk
  (string-append "awk '/^ *INIT +time/ {\n"
                 "      s = $0; sub(/.*\\( */, \"\", s); sub(/s elapsed\\).*/, \"\", s);"
                 " print s }'"))

(check! "the bench's INIT awk is in tools/bench-suite.sh"
        (contains? (slurp "tools/bench-suite.sh") init-awk))
(system "mkdir -p build/test-stats")
(with-output-to-file "build/test-stats/st" (lambda () (display (stats-text summary-a)))
  'replace)
(let-values ([(st o e) (run-capture (string-append init-awk " build/test-stats/st"))])
  (check-equal! "the bench's INIT awk reads 0.123" '(0 "0.123\n" "") (list st o e)))
(system "rm -rf build/test-stats")
