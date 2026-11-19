;;; boot-check CORE-DIR OUT-DIR: reads, prints+compares and lints every
;;; CORE-DIR/<unit>/*.vcore, one file at a time, and prints a table per
;;; unit. A <unit>/*.error file (from the exporter) counts as a plugin
;;; error. The per-file work is in (vhc core boot-check). Run it with
;;; make boot-check.
;;;
;;; stdout: the table. stderr: the first 50 diags, after the table.
;;; OUT-DIR/diags.txt: all diags, problem messages and .error texts.
;;; OUT-DIR/modules.tsv: one row per file, tab separated, columns:
;;;   unit, module, bytes, lines, read ms, print ms, lint ms, diag
;;;   count, status.
;;; Status: ok; diag (a read, compare or Lint diag); problem (a file
;;; that is not UTF-8, can't be read, or has no externals); error (a
;;; .error file: its bytes and lines are the .error file's, times 0).
;;; For per-line numbers use the rows with status ok or diag only.
;;; In the table, modules and diags count .vcore files (a problem file
;;; counts in both); errors counts .error files.
;;;
;;; A bad file is a row with status problem and the run goes on, as in
;;; vhc-core check --lint.
;;; Exit status: 0 all ok, 1 a diag or a .error file, 2 a problem file or
;;; a tool problem (no CORE-DIR, no OUT-DIR parent, an internal error).
(import (chezscheme)
        (vhc std)
        (vhc core boot-check))

(define max-stderr-diags 50)

(define (say! msg)
  (display (string-append "boot-check: " msg "\n") (current-error-port)))

;; Pads s with spaces on the left to n columns.
(define (pad-left s n)
  (if (< (string-length s) n)
      (string-append (make-string (- n (string-length s)) #\space) s)
      s))

;; Pads s with spaces on the right to n columns.
(define (pad-right s n)
  (if (< (string-length s) n)
      (string-append s (make-string (- n (string-length s)) #\space))
      s))

;; The size of a file in bytes.
(define (file-bytes path)
  (let ([p (open-file-input-port path)])
    (let ([n (file-length p)])
      (close-port p)
      n)))

;; The condition c as text.
(define (condition->string c)
  (call-with-string-output-port (lambda (p) (display-condition c p))))

;; Runs (make-row text bytes) on the file path. A file that is not
;; UTF-8 or can't be read gives a problem row naming the path.
(define (row-of-file unit name path make-row)
  (guard (c [(i/o-decoding-error? c)
             (problem-row unit name (string-append path ": not valid UTF-8"))]
            [(i/o-error? c)
             (problem-row unit name
                          (string-append path ": i/o error: "
                                         (condition->string c)))])
    (make-row (read-file->string path) (file-bytes path))))

;; Counters for a unit, or for the total.
(define-record-type sums
  (fields (mutable modules) (mutable bytes) (mutable lines) (mutable read-ns)
          (mutable print-ns) (mutable lint-ns) (mutable diag-files)
          (mutable errors))
  (sealed #t))

(define (new-sums) (make-sums 0 0 0 0 0 0 0 0))

(define (add-row! s r)
  (cond
    [(row-error? r) (sums-errors-set! s (+ (sums-errors s) 1))]
    [else
     (sums-modules-set! s (+ (sums-modules s) 1))
     (sums-bytes-set! s (+ (sums-bytes s) (row-bytes r)))
     (sums-lines-set! s (+ (sums-lines s) (row-lines r)))
     (sums-read-ns-set! s (+ (sums-read-ns s) (row-read-ns r)))
     (sums-print-ns-set! s (+ (sums-print-ns s) (row-print-ns r)))
     (sums-lint-ns-set! s (+ (sums-lint-ns s) (row-lint-ns r)))
     (when (pair? (row-diag-lines r))
       (sums-diag-files-set! s (+ (sums-diag-files s) 1)))]))

(define (add-sums! total s)
  (sums-modules-set! total (+ (sums-modules total) (sums-modules s)))
  (sums-bytes-set! total (+ (sums-bytes total) (sums-bytes s)))
  (sums-lines-set! total (+ (sums-lines total) (sums-lines s)))
  (sums-read-ns-set! total (+ (sums-read-ns total) (sums-read-ns s)))
  (sums-print-ns-set! total (+ (sums-print-ns total) (sums-print-ns s)))
  (sums-lint-ns-set! total (+ (sums-lint-ns total) (sums-lint-ns s)))
  (sums-diag-files-set! total (+ (sums-diag-files total) (sums-diag-files s)))
  (sums-errors-set! total (+ (sums-errors total) (sums-errors s))))

;; MB with one decimal, from bytes.
(define (mb-text bytes)
  (let ([tenths (quotient (* bytes 10) 1000000)])
    (string-append (number->string (quotient tenths 10)) "."
                   (number->string (remainder tenths 10)))))

(define (table-line name s)
  (string-append
   (pad-right name 22)
   (pad-left (number->string (sums-modules s)) 8)
   (pad-left (mb-text (sums-bytes s)) 7)
   (pad-left (number->string (sums-lines s)) 9)
   (pad-left (ms-text (sums-read-ns s)) 9)
   (pad-left (ms-text (sums-print-ns s)) 10)
   (pad-left (ms-text (sums-lint-ns s)) 9)
   (pad-left (number->string (sums-diag-files s)) 7)
   (pad-left (number->string (sums-errors s)) 8)
   "\n"))

(define header-line
  (string-append (pad-right "unit" 22) (pad-left "modules" 8) (pad-left "MB" 7)
                 (pad-left "lines" 9) (pad-left "read ms" 9)
                 (pad-left "print ms" 10) (pad-left "lint ms" 9)
                 (pad-left "diags" 7) (pad-left "errors" 8) "\n"))

;; The lines of a file.
(define (file-lines path)
  (let ([p (open-input-file path)])
    (let loop ([acc '()])
      (let ([l (get-line p)])
        (cond
          [(eof-object? l) (close-port p) (reverse acc)]
          [else (loop (cons l acc))])))))

;; Does s start with prefix?
(define (starts-with? s prefix)
  (and (>= (string-length s) (string-length prefix))
       (string=? (substring s 0 (string-length prefix)) prefix)))

;; The number in a "VmHWM:   1234 kB" line, in kB, or #f.
(define (hwm-kb line)
  (string->number
   (list->string (filter char-numeric? (string->list line)))))

;; The peak RSS in MB from /proc/self/status (VmHWM), or "?".
(define (peak-rss-mb)
  (guard (c [else "?"])
    (let ([hwm (filter (lambda (l) (starts-with? l "VmHWM:"))
                       (file-lines "/proc/self/status"))])
      (if (null? hwm)
          "?"
          (let ([kb (hwm-kb (car hwm))])
            (if kb (number->string (quotient kb 1024)) "?"))))))

;; Runs on core, writes into out. Returns the exit status.
(define (run core out)
  (unless (file-directory? core)
    (error 'boot-check "no such directory" core))
  (unless (file-directory? out)
    (mkdir out))
  (let ([tsv (open-output-file (string-append out "/modules.tsv") 'replace)]
        [diags (open-output-file (string-append out "/diags.txt") 'replace)]
        [total (new-sums)]
        [shown 0]
        [sample '()]
        [failed? #f]
        [problem? #f])
    ;; Records the row: the tsv, the diag lines, the stderr sample (kept
    ;; for after the table, newest first).
    (define (record! s r)
      (add-row! s r)
      (put-string tsv (row->tsv r))
      (for-each (lambda (line)
                  (put-string diags (string-append line "\n"))
                  (when (< shown max-stderr-diags)
                    (set! shown (+ shown 1))
                    (set! sample (cons line sample))))
                (row-diag-lines r))
      (cond
        [(row-problem? r) (set! problem? #t)]
        [(or (row-error? r) (pair? (row-diag-lines r))) (set! failed? #t)]
        [else (void)]))
    (display header-line)
    (for-each
     (lambda (unit)
       (let ([dir (string-append core "/" unit)]
             [s (new-sums)])
         (for-each
          (lambda (m)
            (let ([path (string-append dir "/" m ".vcore")])
              (record! s (row-of-file unit m path
                                      (lambda (text bytes)
                                        (check-vcore unit m path text bytes))))))
          (files-with-ext dir "vcore"))
         (for-each
          (lambda (m)
            (let ([path (string-append dir "/" m ".error")])
              (record! s (row-of-file unit m path
                                      (lambda (text bytes)
                                        (error-row unit m bytes text))))))
          (files-with-ext dir "error"))
         (add-sums! total s)
         (display (table-line unit s))))
     (unit-dirs core))
    (display (table-line "total" total))
    (close-port tsv)
    (close-port diags)
    (display (string-append "peak RSS " (peak-rss-mb) " MB (VmHWM). Rows: "
                            out "/modules.tsv. Diags: " out "/diags.txt.\n"))
    ;; stdout first, so the sample doesn't land in the table.
    (flush-output-port (current-output-port))
    (for-each (lambda (line)
                (display (string-append line "\n") (current-error-port)))
              (reverse sample))
    (cond
      [problem? 2]
      [failed? 1]
      [else 0])))

(define status
  (guard (c [else
             (flush-output-port (current-output-port))
             (say! (condition->string c))
             2])
    (let ([args (command-line-arguments)])
      (cond
        [(= (length args) 2) (run (car args) (cadr args))]
        [else (say! "usage: boot-check CORE-DIR OUT-DIR") 2]))))

(flush-output-port (current-output-port))
(exit status)
