;;; vhc-core's main: reads the command line, reads .vcore files, prints
;;; them or checks them (spec §6.1). bin/vhc-core sets the library
;;; paths and calls main.
(library (vhc core main)
  (export main)
  (import (chezscheme)
          (vhc std)
          (vhc core read)
          (vhc core print)
          (vhc core pretty)
          (only (vhc core text) diag-at diag->line))

  (define usage-line "usage: vhc-core check FILE... | vhc-core print [--pretty] FILE...")

  ;; Runs vhc-core. args: the command-line arguments. Returns the exit
  ;; status: 0 ok, 1 a diag in some file, 2 bad usage, a missing file or
  ;; a directory, a file that can't be read or isn't UTF-8 (no diag), or
  ;; an internal error (D135).
  (define (main args)
    (cond
      [(null? args) (usage! "no command given")]
      [(string=? (car args) "check") (with-files! (cdr args) check-file!)]
      [(string=? (car args) "print")
       (let ([rest (cdr args)])
         (if (and (pair? rest) (string=? (car rest) "--pretty"))
             (with-files! (cdr rest) print-pretty-file!)
             (with-files! rest print-file!)))]
      [else (usage! (string-append "unknown command " (car args)))]))

  ;; Prints the problem and the usage. Returns 2.
  (define (usage! problem)
    (say! problem)
    (display (string-append usage-line "\n") (current-error-port))
    2)

  ;; Does arg look like an option? A path -x is given as ./-x.
  (define (option-arg? arg)
    (and (> (string-length arg) 1) (char=? (string-ref arg 0) #\-)))

  ;; Checks the paths, then runs (run-file! path text) on each file in
  ;; order. run-file! gives the diags of the file. They go to stderr.
  ;; Returns the exit status.
  (define (with-files! paths run-file!)
    (cond
      [(null? paths) (usage! "no FILE given")]
      [(find option-arg? paths)
       => (lambda (opt) (usage! (string-append "unknown option " opt)))]
      [else
       (let ([bad (path-problems paths)])
         (cond
           [(pair? bad)
            (for-each say! bad)
            2]
           [else (run! paths run-file!)]))]))

  ;; "PATH: problem" for each path that is missing or a directory, in
  ;; order.
  (define (path-problems paths)
    (fold-right (lambda (path acc)
                  (cond
                    [(not (file-exists? path))
                     (cons (string-append path ": no such file or directory") acc)]
                    [(file-directory? path)
                     (cons (string-append path ": is a directory") acc)]
                    [else acc]))
                '()
                paths))

  ;; Runs run-file! on each file in order, one at a time: the text of a
  ;; file is dropped before the next one is read.
  ;;
  ;; A file that can't be read or isn't UTF-8 is no diag, it is a tool
  ;; error (exit 2, as in vhc-check), and then no diag is printed
  ;; (D135). So first each file but the first is read once and the
  ;; text dropped: a bad file stops us before any output (the first
  ;; one is read before any output anyway). Then the files are read
  ;; again and run, and stdout and stderr are written as we go,
  ;; flushed after each file, so they come in file order (nothing is
  ;; kept in memory). An internal error there still gives 2, after
  ;; what was already printed.
  ;;
  ;; Returns the exit status: 0, 1 if there was a diag, or 2. This is
  ;; the edge of the tool, so the guard is here.
  (define (run! paths run-file!)
    (guard (c [(i/o-decoding-error? c)
               (flush-output-port (current-output-port))
               (say! (format "~a: not valid UTF-8" (port-name (i/o-error-port c))))
               2]
              [(i/o-error? c)
               (flush-output-port (current-output-port))
               (say! (string-append "i/o error: " (condition->string c)))
               2]
              [else
               (flush-output-port (current-output-port))
               (say! (string-append "internal error: " (condition->string c)))
               2])
      (for-each read-file->string (cdr paths))
      (let ([bad (fold-left (lambda (bad path)
                              (let ([diags (run-file! path (read-file->string path))])
                                (print-diags! diags)
                                (flush-output-port (current-output-port))
                                (flush-output-port (current-error-port))
                                (+ bad (length diags))))
                            0
                            paths)])
        (if (> bad 0) 1 0))))

  ;;; Commands

  ;; print: the canonical text on stdout. A line at a time: put-char
  ;; on stdout is much slower than on a string port.
  (define (print-file! path text)
    (let-values ([(v diags) (read-core-text path text)])
      (when v
        (for-each-vcore-line
         (lambda (line)
           (put-string (current-output-port) line)
           (put-char (current-output-port) #\newline))
         v))
      diags))

  ;; print --pretty: each entry laid out for pretty-width.
  (define (print-pretty-file! path text)
    (let-values ([(v diags) (read-core-text path text)])
      (when v
        (for-each-vcore-line
         (lambda (line) (pretty-entry (current-output-port) line pretty-width))
         v))
      diags))

  ;; check: reads the file, prints it again, and compares every line
  ;; with the file. A difference means the reader and the printer
  ;; disagree (a bug), but it is still reported as a diag. One
  ;; exception: a leading BOM is dropped when the file is read, so a
  ;; file with a BOM is ok too (D163).
  (define (check-file! path text)
    (let-values ([(v diags) (read-core-text path text)])
      (cond
        [(pair? diags) diags]
        [v
         (let ([d (not-canonical path text v)])
           (cond
             [d (list d)]
             [else
              (display (string-append path ": ok\n") (current-output-port))
              '()]))]
        [else (error 'check-file! "no file and no diags" path)])))

  ;; The diag for the first line of the printed v that differs from
  ;; text, or none.
  (define (not-canonical path text v)
    (let ([pos (box 0)]
          [line-no (box 0)]
          [found (box none)])
      (for-each-vcore-line
       (lambda (line)
         (set-box! line-no (+ (unbox line-no) 1))
         (unless (some? (unbox found))
           (let ([n (common-prefix text (unbox pos) line)])
             (cond
               [(and (= n (string-length line))
                     (< (+ (unbox pos) n) (string-length text))
                     (char=? (string-ref text (+ (unbox pos) n)) #\newline))
                (set-box! pos (+ (unbox pos) n 1))]
               [else
                (let ([d (diag-at path (unbox line-no) (+ n 1) "not canonical")])
                  (set-box! found (some d)))]))))
       v)
      (cond
        [(some? (unbox found)) (unbox found)]
        [(< (unbox pos) (string-length text))
         (some (diag-at path (+ (unbox line-no) 1) 1 "not canonical"))]
        [else none])))

  ;; How many characters of line are also in text from index pos.
  (define (common-prefix text pos line)
    (let loop ([n 0])
      (if (and (< n (string-length line))
               (< (+ pos n) (string-length text))
               (char=? (string-ref line n) (string-ref text (+ pos n))))
          (loop (+ n 1))
          n)))

  ;;; Printing

  ;; Writes "vhc-core: msg" to stderr.
  (define (say! msg)
    (display (string-append "vhc-core: " msg "\n") (current-error-port)))

  ;; Writes the diags to stderr, one line each.
  (define (print-diags! diags)
    (for-each (lambda (d)
                (display (string-append (diag->line d) "\n") (current-error-port)))
              diags))

  ;; What Chez would print for the condition c.
  (define (condition->string c)
    (call-with-string-output-port
     (lambda (p) (display-condition c p)))))
