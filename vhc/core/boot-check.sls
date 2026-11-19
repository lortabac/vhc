;;; The per-file work of tools/boot-check.ss: read a .vcore file, print
;;; it and compare, lint it, with a time for each step. One row per
;;; file. The tool keeps counters only, so memory stays flat.
(library (vhc core boot-check)
  (export
    ;; Rows
    check-vcore error-row problem-row row-bytes row-lines row-read-ns
    row-print-ns row-lint-ns row-diag-lines row-error? row-problem?
    row->tsv
    ;; Files
    unit-dirs files-with-ext
    ;; Text
    ms-text)
  (import (chezscheme)
          (vhc std)
          (vhc core read)
          (vhc core lint)
          (vhc core main)
          (only (vhc core text) diag->line))

  ;; One file. diag-lines: the diags as text, one string each. error?
  ;; is #t for a .error file: its text is the one diag line. problem?
  ;; is #t for a file that can't be checked (not UTF-8, no externals):
  ;; its message is the one diag line.
  (define-record-type row
    (fields unit name bytes lines read-ns print-ns lint-ns diag-lines error?
            problem?)
    (sealed #t))

  ;; The status column: problem, error, diag or ok.
  (define (row-status r)
    (cond
      [(row-problem? r) "problem"]
      [(row-error? r) "error"]
      [(pair? (row-diag-lines r)) "diag"]
      [else "ok"]))

  ;; A row for a file that can't be checked. msg is the message.
  (define (problem-row unit name msg)
    (make-row unit name 0 0 0 0 0 (list msg) #f #t))

  ;; A row for the .error file of a module. text is the file. Its diag
  ;; line is the text without the last newline.
  (define (error-row unit name bytes text)
    (let ([n (string-length text)])
      (make-row unit name bytes (count-lines text) 0 0 0
                (list (if (and (> n 0) (char=? (string-ref text (- n 1)) #\newline))
                          (substring text 0 (- n 1))
                          text))
                #t #f)))

  ;; The number of newlines in text.
  (define (count-lines text)
    (let loop ([i 0] [n 0])
      (cond
        [(= i (string-length text)) n]
        [(char=? (string-ref text i) #\newline) (loop (+ i 1) (+ n 1))]
        [else (loop (+ i 1) n)])))

  ;; Now, in nanoseconds.
  (define (now-ns)
    (let ([t (current-time 'time-monotonic)])
      (+ (* (time-second t) 1000000000) (time-nanosecond t))))

  ;; The nanoseconds since t0.
  (define (since t0) (- (now-ns) t0))

  ;; Checks the file path (its text, and its size in bytes): read,
  ;; print+compare, lint, each timed. A file with a diag is not linted
  ;; (as check --lint). A file with no externals section is a problem
  ;; row, as in vhc-core.
  (define (check-vcore unit name path text bytes)
    (let ([t0 (now-ns)])
      (let-values ([(v read-diags) (read-core-text path text)])
        (let ([read-ns (since t0)]
              [lines (count-lines text)])
          (cond
            [(pair? read-diags)
             (make-row unit name bytes lines read-ns 0 0
                       (map diag->line read-diags) #f #f)]
            [else
             (let* ([file (or v (error 'check-vcore "no file and no diags" path))]
                    [t1 (now-ns)]
                    [d (not-canonical path text file)]
                    [print-ns (since t1)])
               (cond
                 [d
                  (make-row unit name bytes lines read-ns print-ns 0
                            (list (diag->line d)) #f #f)]
                 [(not (vcore-externals? file))
                  (make-row unit name bytes lines read-ns print-ns 0
                            (list (string-append path ": no externals section: "
                                                 "run the exporter with the "
                                                 "externals option"))
                            #f #t)]
                 [else
                  (let* ([t2 (now-ns)]
                         [lint-diags (lint-vcore path file)])
                    (make-row unit name bytes lines read-ns print-ns (since t2)
                              (map diag->line lint-diags) #f #f))]))])))))

  ;; The row as a line of modules.tsv, with a newline.
  (define (row->tsv r)
    (string-append (row-unit r) "\t" (row-name r) "\t"
                   (number->string (row-bytes r)) "\t"
                   (number->string (row-lines r)) "\t"
                   (ms-text (row-read-ns r)) "\t"
                   (ms-text (row-print-ns r)) "\t"
                   (ms-text (row-lint-ns r)) "\t"
                   (number->string (length (row-diag-lines r))) "\t"
                   (row-status r) "\n"))

  ;; Nanoseconds as milliseconds with one decimal, like "12.3".
  (define (ms-text ns)
    (let ([tenths (quotient ns 100000)])
      (string-append (number->string (quotient tenths 10)) "."
                     (number->string (remainder tenths 10)))))

  ;; The sorted names of the sub-directories of dir.
  (define (unit-dirs dir)
    (list-sort string<?
               (filter (lambda (f) (file-directory? (string-append dir "/" f)))
                       (directory-list dir))))

  ;; The sorted names in dir with the extension ext (no dot), without
  ;; the extension.
  (define (files-with-ext dir ext)
    (list-sort string<?
               (map path-root
                    (filter (lambda (f) (string=? (path-extension f) ext))
                            (directory-list dir))))))
