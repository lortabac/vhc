;;; vhc-backend's main: reads the command line, compiles .vcore files
;;; and prints .vbi files (spec §9.1, §9.2, D191 (2), D195).
;;; bin/vhc-backend sets the library paths and calls main.
;;;
;;; For now compile only writes the .vbi, built from Core (Note
;;; [Provisional interface] in (vhc backend core-iface)): no .so yet.
;;;
;;; say!, print-diags!, path-problems, option-arg? and
;;; condition->string are copies of (vhc core main)'s. run! is too, but
;;; with no up-front read (Note [One read per file]). Keep them in
;;; sync. A shared CLI library is S05's.
(library (vhc backend main)
  (export main)
  (import (chezscheme)
          (vhc std)
          (vhc core read)
          (only (vhc core text) diag->line)
          (only (vhc core lint) vcore-externals?)
          (vhc backend iface)
          (vhc backend names)
          (vhc backend core-iface)
          (prefix (vhc backend timing) tm:)
          (prefix (ychr ground-types timing) timing:)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:))

  (define usage-line
    (string-append "usage: vhc-backend compile [--out DIR] [--iface-dir DIR]..."
                   " [--level 2|3] [--dump-ir] [--dump-scheme] [--timings] FILE..."
                   " | vhc-backend iface FILE.vbi"))

  ;; Runs vhc-backend. args: the command-line arguments. Returns the
  ;; exit status: 0 ok, 1 a diag in some file, 2 bad usage, a missing
  ;; file or a directory, a file that can't be read or isn't UTF-8, a
  ;; file with no externals section, a bad .vbi, or an internal error
  ;; (D135).
  (define (main args)
    (cond
      [(null? args) (usage! "no command given")]
      [(string=? (car args) "compile") (compile-command! (cdr args))]
      [(string=? (car args) "iface") (iface-command! (cdr args))]
      [else (usage! (string-append "unknown command " (car args)))]))

  ;; Prints the problem and the usage. Returns 2.
  (define (usage! problem)
    (say! problem)
    (display (string-append usage-line "\n") (current-error-port))
    2)

  ;; Does arg look like an option? A path -x is given as ./-x.
  (define (option-arg? arg)
    (and (> (string-length arg) 1) (char=? (string-ref arg 0) #\-)))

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

  ;;; compile

  ;; The options of compile. out: where the files go (made if
  ;; missing). iface-dirs: where the .vbi of imports are, each an
  ;; existing dir. level: Chez's optimize-level for the generated code,
  ;; 2 or 3 (§9.1), not the Core header level the iface records.
  ;; iface-dirs and level are not used yet. timings:
  ;; print the timing lines (--timings).
  (define-record-type options
    (fields out iface-dirs level timings?)
    (sealed #t))

  ;; compile [OPTION…] FILE…: the options come first. --dump-ir and
  ;; --dump-scheme exit 2 for now, before any work. --timings prints
  ;; "timing UNIT MODULE PHASE MS" lines on stdout after each module and
  ;; "timing-total PHASE MS" lines at the end (CPU ms, 3 decimals).
  (define (compile-command! args)
    (let loop ([args args] [out "."] [dirs '()] [level 3] [timings? #f])
      (cond
        [(null? args) (usage! "no FILE given")]
        [(string=? (car args) "--out")
         (if (dir-arg? (cdr args))
             (loop (cddr args) (cadr args) dirs level timings?)
             (usage! "--out needs a DIR"))]
        [(string=? (car args) "--iface-dir")
         (if (dir-arg? (cdr args))
             (loop (cddr args) out (cons (cadr args) dirs) level timings?)
             (usage! "--iface-dir needs a DIR"))]
        [(string=? (car args) "--level")
         (let ([n (and (pair? (cdr args)) (string->number (cadr args)))])
           (if (and n (or (= n 2) (= n 3)) (exact? n))
               (loop (cddr args) out dirs n timings?)
               (usage! "--level needs 2 or 3")))]
        [(string=? (car args) "--timings")
         (loop (cdr args) out dirs level #t)]
        [(some? (memp (lambda (o) (string=? o (car args)))
                      '("--dump-ir" "--dump-scheme")))
         (say! (string-append (car args) ": not yet"))
         2]
        [(option-arg? (car args)) (usage! (string-append "unknown option " (car args)))]
        [else (compile-files! (make-options out (reverse dirs) level timings?) args)])))

  ;; Do the args start with a DIR? An empty one is no DIR (--out ""
  ;; would write under /), nor an option (a dir -x is given as ./-x).
  (define (dir-arg? args)
    (and (pair? args)
         (not (string=? (car args) ""))
         (not (option-arg? (car args)))))

  ;; Checks the dirs and paths, then compiles each file.
  (define (compile-files! opts paths)
    (let ([bad-dirs (filter (lambda (d) (not (file-directory? d)))
                            (options-iface-dirs opts))])
      (cond
        [(pair? bad-dirs)
         (for-each (lambda (d) (say! (string-append d ": no such directory"))) bad-dirs)
         2]
        [(find option-arg? paths)
         => (lambda (opt) (usage! (string-append "unknown option " opt)))]
        [else
         (let ([bad (path-problems paths)])
           (cond
             [(pair? bad)
              (for-each say! bad)
              2]
             [else
              (let* ([timer (tm:make-cpu-timer)]
                     [status (run! paths (lambda (path) (compile-file! opts timer path)))])
                (when (and (options-timings? opts) (not (= status 2)))
                  (print-lines! (tm:total-lines timer)))
                status)]))])))

  ;; What compile-file! gives for one file: its diags, and a problem
  ;; that is no diag (an opt string, "PATH: …", for exit 2).
  (define-record-type outcome
    (fields diags problem)
    (sealed #t))

  ;; Compiles the file path. Writes <out>/<unit>/<Module>.vbi, named by
  ;; the header, not by path. A file with no externals is a problem:
  ;; lowering needs the extids. The whole file is one module span of the
  ;; timer (Note [Timer clock] in (vhc backend timing)); its lines are
  ;; printed at the end with --timings.
  (define (compile-file! opts timer path)
    (let* ([r (tm:with-module! timer (lambda () (compile-body! opts timer path)))]
           [outcome (snd r)])
      (when (options-timings? opts)
        (print-lines! (fst r)))
      outcome))

  ;; What the read phase gives for a file: the hash of its bytes
  ;; (core_hash), and the reader's value and diags.
  (define-record-type input
    (fields hash value diags)
    (sealed #t))

  ;; Reads the file once: hashes the bytes, decodes them and parses the
  ;; text. The hash comes first, so the bytes can go once decoded. Bad
  ;; UTF-8 raises, with the port named path: run!'s guard prints it
  ;; and stops (Note [One read per file]).
  (define (read-core path)
    (let* ([bv (read-file->bytevector path)]
           [hash (fnv1a-64 bv)]
           [text (bytevector->string/strict bv path)])
      (let-values ([(v diags) (read-core-text path text)])
        (make-input hash v diags))))

  (define (compile-body! opts timer path)
    (let* ([in (tm:with-phase! timer timing:read (lambda () (read-core path)))]
           [v (input-value in)]
           [diags (input-diags in)])
      (cond
        [(not v) (make-outcome diags none)]
        [(not (vcore-externals? v))
         (make-outcome '()
                       (some (string-append path ": no externals section: run the exporter"
                                            " with the externals option")))]
        [else
         (let* ([h (cf:vcore-header v)]
                [unit (core:header-unit h)]
                [mname (core:header-module h)])
           (tm:set-module! timer unit mname)
           (tm:with-phase! timer timing:iface
                           (lambda ()
                             (write-module-iface! opts (input-hash in) v unit mname)))
           (make-outcome diags none))])))

  ;; Builds the .vbi of v, whose .vcore has the hash core-hash, and
  ;; writes it.
  (define (write-module-iface! opts core-hash v unit mname)
    (let ([x (vcore->iface v core-hash)])
      (ensure-directory! (unit-dir (options-out opts) unit))
      (write-iface! (iface-path (options-out opts) unit mname) x)))

  ;; Runs run-file! (path to outcome) on each file in order, as run!
  ;; in (vhc core main), but with no up-front read: see Note [One read
  ;; per file]. stdout and stderr are flushed after each file, so they
  ;; come in file order. Returns the exit status: 2 if some file had a
  ;; problem, else 1 if there was a diag, else 0. The guard gives 2,
  ;; after what was already written: this is the tool's edge.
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
      (let ([diags? (box #f)]
            [problem? (box #f)])
        (for-each (lambda (path)
                    (let ([o (run-file! path)])
                      (print-diags! (outcome-diags o))
                      (when (pair? (outcome-diags o))
                        (set-box! diags? #t))
                      (cond
                        [(outcome-problem o)
                         => (lambda (p)
                              (say! p)
                              (set-box! problem? #t))]
                        [else (void)])
                      (flush-output-port (current-output-port))
                      (flush-output-port (current-error-port))))
                  paths)
        (cond
          [(unbox problem?) 2]
          [(unbox diags?) 1]
          [else 0]))))

  #| Note [One read per file]

  compile reads each .vcore once, in its read phase: the bytes, hashed
  for core_hash, then decoded and parsed. vhc-core reads files 2..n up
  front too, so a bad file stops it before any output (D135). Here
  that would read every file twice, and Classes is 104 MB (§14 item
  10). So the only up-front check is path-problems (missing file,
  directory). The files go in order. A file that can't be read or
  isn't UTF-8 stops the run at its turn with exit 2: run!'s guard
  prints it, and no later file is compiled. The files before it keep
  their output: diags, .vbi, timing lines. D195 (4) narrows D135 so
  for vhc-backend.
  |#

  ;;; iface

  ;; iface FILE.vbi: the .vbi as text on stdout (Note [Interface text]
  ;; in (vhc backend iface)). A bad .vbi is exit 2 with the reader's
  ;; message. The reader raises it as an error whose message is the
  ;; whole text and which has no irritants (Note [Bad interface
  ;; errors] in (vhc backend iface)); print-iface-file! tells it from
  ;; an internal error by that.
  (define (iface-command! args)
    (cond
      [(null? args) (usage! "no FILE given")]
      [(option-arg? (car args)) (usage! (string-append "unknown option " (car args)))]
      [(pair? (cdr args)) (usage! "iface takes one FILE")]
      [else
       (let ([bad (path-problems args)])
         (cond
           [(pair? bad)
            (for-each say! bad)
            2]
           [else (print-iface-file! (car args))]))]))

  ;; Prints the .vbi at path. Returns the exit status. The text is
  ;; built first, so a bad file prints nothing on stdout.
  (define (print-iface-file! path)
    (guard (c [(i/o-error? c)
               (say! (string-append "i/o error: " (condition->string c)))
               2]
              [(and (message-condition? c)
                    (not (and (irritants-condition? c) (pair? (condition-irritants c)))))
               (say! (condition-message c))
               2]
              [else
               (say! (string-append "internal error: " (condition->string c)))
               2])
      (let* ([x (read-iface-file path)]
             [text (call-with-string-output-port (lambda (out) (print-iface out x)))])
        (put-string (current-output-port) text)
        (flush-output-port (current-output-port))
        0)))

  ;;; Printing

  ;; Writes "vhc-backend: msg" to stderr.
  (define (say! msg)
    (display (string-append "vhc-backend: " msg "\n") (current-error-port)))

  ;; Writes the lines to stdout.
  (define (print-lines! lines)
    (for-each (lambda (l) (display (string-append l "\n"))) lines)
    (flush-output-port (current-output-port)))

  ;; Writes the diags to stderr, one line each.
  (define (print-diags! diags)
    (for-each (lambda (d)
                (display (string-append (diag->line d) "\n") (current-error-port)))
              diags))

  ;; What Chez would print for the condition c.
  (define (condition->string c)
    (call-with-string-output-port
     (lambda (p) (display-condition c p)))))
