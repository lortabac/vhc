;;; The driver of the sample compiler: text in, code and diagnostics
;;; out. Also the command line of run.ss: options, files, exit status.
(library (tests sample driver)
  (export
    ;; Options
    current-werror? current-max-diags
    ;; Compiling
    result? result-code result-diags compile-string run-phases
    ;; Printing and the command line
    print-result run-main)
  (import (chezscheme)
          (vhc match)
          (vhc std)
          (prefix (ychr ground-types sample_core) core:)
          (tests sample util)
          (tests sample reader)
          (tests sample codegen)
          (only (tests sample rename) new-session rename-program!))

  #| Note [The edge]
  A bug in a phase (error, assert) and bad text both become an error at
  form 0, not a crash; other conditions are raised again. Code with
  errors never runs, and a runtime error, as in (+ "a" 1), is caught.
  |#

  ;;; Options

  ;; Turn warnings into errors.
  (define current-werror? (make-parameter #f))

  ;; How many diagnostics to print. 20, as in number-defaults.
  (define current-max-diags (make-parameter 20))

  ;;; Compiling

  ;; What a compile gives. code is empty if any diag is an error.
  (define-record-type result
    (fields code diags)
    (sealed #t))

  (define (error-diag? d) (core:error? (core:diag-severity d)))

  ;; d, as an error if it's a warning and werror is on.
  (define (promote d)
    (if (and (current-werror?) (core:warning? (core:diag-severity d)))
        (core:diag-with-severity d core:error)
        d))

  ;; The top-level data in text. A read error raises. In #!r6rs mode a
  ;; cycle (#0=...) is a read error, so no phase loops on it.
  (define (read-data text)
    (let ([p (open-string-input-port (string-append "#!r6rs " text))])
      (let loop ([acc '()])
        (let ([d (get-datum/eof p)])
          (if (eof-datum? d)
              (reverse acc)
              (loop (cons d acc)))))))

  ;; No renaming after reader errors: a dropped define would be unbound.
  (define (compile-data data)
    (let*-values ([(prog read-diags) (read-program data)]
                  [(renamed rename-diags)
                   (if (null? read-diags)
                       (rename-program! (new-session) prog)
                       (values prog '()))])
      (let ([diags (map promote (append read-diags rename-diags))])
        (make-result (if (exists error-diag? diags)
                         core:empty
                         (core:make-full (program->datum renamed)))
                     diags))))

  ;; No code, and one error about the whole program.
  (define (message->result message)
    (make-result core:empty (list (core:make-diag core:error 0 message))))

  (define (condition->string c)
    (call-with-string-output-port (lambda (p) (display-condition c p))))

  ;; Calls thunk, which compiles. A read error or a bug in it gives a
  ;; result with one error. See Note [The edge].
  (define (run-phases thunk)
    (guard (c [(lexical-violation? c)
               (message->result
                (string-append "can't read the text: " (condition->string c)))]
              ;; Not condition-message: a ~ in it would crash format.
              [(message-condition? c)
               (message->result
                (string-append "internal error: " (condition->string c)))])
      (thunk)))

  ;; Compiles the text of a mini program.
  (define (compile-string text)
    (run-phases (lambda () (compile-data (read-data text)))))

  ;;; Printing

  (define (diag->string d)
    (let ([word (match (core:diag-severity d)
                  [(core:error) "error"]
                  [(core:warning) "warning"])])
      (if (= (core:diag-form d) 0)
          (format "~a: ~a" word (core:diag-message d))
          (format "~a in form ~a: ~a" word (core:diag-form d) (core:diag-message d)))))

  ;; Prints r to port: the code if any, the first (current-max-diags)
  ;; diagnostics, and how many there are of each kind.
  (define (print-result r port)
    (let ([ds (result-diags r)])
      (match (result-code r)
        [(core:empty) (void)]
        [(core:full code)
         (put-string port "code: ")
         (write code port)
         (newline port)])
      (for-each (lambda (d) (put-string port (string-append (diag->string d) "\n")))
                (list-head ds (min (length ds) (current-max-diags))))
      (unless (null? ds)
        (let* ([errors (count-if error-diag? ds)] [warnings (- (length ds) errors)])
          (put-string port (format "errors: ~a, warnings: ~a\n" errors warnings))))))

  ;;; The command line

  (define flag-help
    '(("--werror" . "warnings are errors")
      ("--run" . "run the code and print its value")))

  ;; The options that take a number, with their defaults.
  (define number-defaults '(("--max-diags" . 20)))

  ;; The parsed command line. numbers has the newest first, then the
  ;; defaults. problems are what's wrong with it.
  (define-record-type options
    (fields flags numbers files problems)
    (sealed #t))

  ;; The entry for key in alist, if any.
  (define (lookup-option key alist)
    (assp (lambda (k) (string=? k key)) alist))

  (define (flag? o flag)
    (some? (memp (lambda (f) (string=? f flag)) (options-flags o))))

  (define (option-number o flag)
    (snd (or (lookup-option flag (options-numbers o))
             (error 'option-number "not a number option" flag))))

  ;; Options can come anywhere. Unknown options are problems, the rest
  ;; are files.
  (define (parse-args args)
    (cond
      [(null? args) (make-options '() number-defaults '() '("no files"))]
      [else
       ;; Internal defines would do: letrec is here so the sample has one.
       (letrec ([next
                 (lambda (args flags numbers files problems)
                   (cond
                     [(null? args)
                      (make-options (reverse flags) numbers (reverse files)
                                    (reverse problems))]
                     [(lookup-option (car args) flag-help)
                      (next (cdr args) (cons (car args) flags) numbers files problems)]
                     [(lookup-option (car args) number-defaults)
                      (number-after (car args) (cdr args) flags numbers files problems)]
                     [(and (> (string-length (car args)) 1)
                           (char=? (string-ref (car args) 0) #\-))
                      (next (cdr args) flags numbers files
                            (cons (format "unknown option ~a" (car args)) problems))]
                     [else
                      (next (cdr args) flags numbers (cons (car args) files) problems)]))]
                [number-after
                 (lambda (flag args flags numbers files problems)
                   (let ([n (and (pair? args) (string->number (car args)))])
                     (if (and n (exact? n) (integer? n) (>= n 0))
                         (next (cdr args) flags (cons (pair flag n) numbers) files
                               problems)
                         (next (if (pair? args) (cdr args) args) flags numbers files
                               (cons (format "~a wants a count" flag) problems)))))])
         (next args '() number-defaults '() '()))]))

  (define (print-usage problems)
    (for-each (lambda (p) (printf "~a\n" p)) problems)
    (printf "usage: run.ss [--werror] [--run] [--max-diags N] FILE...\n")
    (for-each display (map (lambda (h) (format "  ~a: ~a\n" (fst h) (snd h))) flag-help)))

  ;; Prints the value of code, or the error it raised. Gives the status.
  (define (run-code code evaluate)
    (guard (c [(message-condition? c)
               (printf "runtime error: ~a\n" (condition->string c))
               1])
      (printf "value: ~s\n" (evaluate code))
      0))

  ;; The text of the file at path, if it can be read.
  (define (read-text path)
    (guard (c [(i/o-error? c) none])
      (some (read-file->string path))))

  ;; Compiles the file at path, prints the result and maybe runs it.
  ;; Gives the status: 1 for errors, else 0.
  (define (run-file o path evaluate)
    (printf "file: ~a\n" path)
    (let ([text (read-text path)])
      (cond
        [(not text)
         (printf "error: ~a\n"
                 (if (file-exists? path) "can't read the file" "no such file"))
         1]
        [else
         (let ([r (compile-string text)])
           (print-result r (current-output-port))
           (match (result-code r)
             [(core:full code) (if (flag? o "--run") (run-code code evaluate) 0)]
             [(core:empty) 1]))])))

  ;; The main of run.ss. args has no program name. evaluate runs the
  ;; generated code. Gives the exit status: 0 if all is well, 1 if a
  ;; file has errors, is missing or fails when it runs, 2 for bad usage.
  (define (run-main args evaluate)
    (let ([o (parse-args args)])
      (if (pair? (options-problems o))
          (begin (print-usage (options-problems o)) 2)
          (parameterize ([current-werror? (flag? o "--werror")]
                         [current-max-diags (option-number o "--max-diags")])
            ;; fold-left runs the files in order, so the output is too.
            (fold-left (lambda (status path) (max status (run-file o path evaluate)))
                       0 (options-files o)))))))
