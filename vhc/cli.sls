;;; Helpers for the command lines of the tools: messages, usage,
;;; argument and path checks, and the guard at the tool's edge. Users:
;;; (vhc core main), (vhc backend main), (vhc backend run), (vhc
;;; backend link), (vhc backend program), (vhc backend load),
;;; tools/boot-check.ss and tools/run-check.ss. tool is the name in
;;; front of a message ("vhc-core").
(library (vhc cli)
  (export
    ;; Messages
    tool-say! tool-usage! print-diags! print-lines! condition->string
    ;; Arguments
    option-arg? dir-arg? path-problems absolute-path
    ;; The edge
    tool-edge!)
  (import (chezscheme)
          (only (vhc core text) diag->line))

  ;;; Messages

  ;; Writes "TOOL: msg" to stderr.
  (define (tool-say! tool msg)
    (display (string-append tool ": " msg "\n") (current-error-port)))

  ;; Prints the problem and the usage line to stderr. Returns 2.
  (define (tool-usage! tool usage-line problem)
    (tool-say! tool problem)
    (display (string-append usage-line "\n") (current-error-port))
    2)

  ;; Writes the diags to stderr, one line each.
  (define (print-diags! diags)
    (for-each (lambda (d)
                (display (string-append (diag->line d) "\n") (current-error-port)))
              diags))

  ;; Writes the lines to stdout and flushes it.
  (define (print-lines! lines)
    (for-each (lambda (l) (display (string-append l "\n"))) lines)
    (flush-output-port (current-output-port)))

  ;; What Chez would print for the condition c.
  (define (condition->string c)
    (call-with-string-output-port
     (lambda (p) (display-condition c p))))

  ;;; Arguments

  ;; Does arg look like an option? A path -x is given as ./-x.
  (define (option-arg? arg)
    (and (> (string-length arg) 1) (char=? (string-ref arg 0) #\-)))

  ;; Do the args start with a DIR? An empty one is no DIR (--out ""
  ;; would write under /), nor an option (a dir -x is given as ./-x).
  (define (dir-arg? args)
    (and (pair? args)
         (not (string=? (car args) ""))
         (not (option-arg? (car args)))))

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

  ;; path made absolute against the current directory, so dlopen
  ;; never searches for it.
  (define (absolute-path path)
    (if (and (> (string-length path) 0) (char=? (string-ref path 0) #\/))
        path
        (string-append (current-directory) "/" path)))

  ;;; The edge

  ;; Runs (body), which gives the exit status. If it raises, flushes
  ;; stdout (so what was printed comes first), says "PATH: not valid
  ;; UTF-8", "i/o error: …" or "internal error: …", and gives 2.
  (define (tool-edge! tool body)
    (guard (c [(i/o-decoding-error? c)
               (flush-output-port (current-output-port))
               (tool-say! tool (format "~a: not valid UTF-8"
                                       (port-name (i/o-error-port c))))
               2]
              [(i/o-error? c)
               (flush-output-port (current-output-port))
               (tool-say! tool (string-append "i/o error: " (condition->string c)))
               2]
              [else
               (flush-output-port (current-output-port))
               (tool-say! tool (string-append "internal error: " (condition->string c)))
               2])
      (body))))
