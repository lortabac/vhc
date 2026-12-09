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
    ;; The options of vhc-run and vhc-link
    parse-program-options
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

  ;;; The options of vhc-run and vhc-link

  ;; The option loop of vhc-run and vhc-link. It does the options they
  ;; share: --obj DIR and --native LIB (both can repeat), -- and an
  ;; unknown option. Options come first, in any order. o is the tool's
  ;; own options, and:
  ;; - (own arg rest o next unknown) does one of the tool's options:
  ;;   arg is the option, rest the args after it. It calls (next rest
  ;;   o) to go on, or (unknown) if arg is not one of its own;
  ;; - (start! o dirs natives rest) runs once the options are done:
  ;;   dirs in order (none: "."), natives in order, rest the args after
  ;;   the options or after --;
  ;; - (usage! o problem) prints a usage problem.
  ;; Gives what start! or usage! gives: the exit status.
  (define (parse-program-options args o own start! usage!)
    (let loop ([args args] [o o] [dirs '()] [natives '()])
      (define (done rest)
        (start! o (if (null? dirs) '(".") (reverse dirs)) (reverse natives) rest))
      (cond
        [(null? args) (done '())]
        [(string=? (car args) "--obj")
         (if (dir-arg? (cdr args))
             (loop (cddr args) o (cons (cadr args) dirs) natives)
             (usage! o "--obj needs a DIR"))]
        [(string=? (car args) "--native")
         ;; dir-arg? fits a LIB too: not empty, not an option.
         (if (dir-arg? (cdr args))
             (loop (cddr args) o dirs (cons (cadr args) natives))
             (usage! o "--native needs a LIB"))]
        [(string=? (car args) "--") (done (cdr args))]
        [(option-arg? (car args))
         (own (car args) (cdr args) o
              (lambda (rest o2) (loop rest o2 dirs natives))
              (lambda () (usage! o (string-append "unknown option " (car args)))))]
        [else (done args)])))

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
