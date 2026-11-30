;;; vhc-backend's main: reads the command line, compiles .vcore files
;;; and prints .vbi files (spec §9.1, §9.2, D191 (2), D195).
;;; bin/vhc-backend sets the library paths and calls main.
;;;
;;; compile reads the .vbi of each import and cross-checks the Core
;;; against them (Note [Imports in compile]), lowers each module to
;;; the IR, lints it, makes its Scheme code, compiles that to the .so
;;; and writes the .vbi, built from the IR (Note [Interface from the
;;; IR] in (vhc backend ir-iface)). See Note [Lowering in compile] and
;;; Note [Compiling the code].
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
          (vhc match)
          (only (vhc core text) diag->line diag-at)
          (only (vhc core lint) vcore-externals? binds-first-line)
          (only (vhc core pretty) pretty-entry pretty-width)
          (vhc backend iface)
          (vhc backend names)
          (only (vhc backend imports) build-finder finder-add! load-imports
                import-result-imports import-result-problem)
          (only (vhc backend cross-check) cross-check)
          (only (vhc backend ir-iface) ir->iface)
          (only (vhc backend lower) try-lower-vcore)
          (only (vhc backend ir-lint) vcore->lint-env lint-ir lint-problem->string)
          (only (vhc backend ir-print) for-each-ir-line)
          (only (vhc backend codegen) module->forms)
          (prefix (vhc backend timing) tm:)
          (prefix (ychr ground-types timing) timing:)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types lower) lower:))

  (define usage-line
    (string-append "usage: vhc-backend compile [--out DIR] [--iface-dir DIR]..."
                   " [--level 2|3] [--dump-ir] [--dump-scheme] [--timings] FILE..."
                   " | vhc-backend iface FILE.vbi"))

  ;; Runs vhc-backend. args: the command-line arguments. Returns the
  ;; exit status: 0 ok, 1 a diag in some file (including a construct M2
  ;; doesn't lower), 2 bad usage, a missing file or a directory, a file
  ;; that can't be read or isn't UTF-8, a file with no externals
  ;; section, an import with no .vbi or a bad one, an interface
  ;; mismatch (Note [Imports in compile]), a bad .vbi given to iface,
  ;; or an internal error (including an IR lint problem) (D135).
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
  ;; existing dir, searched after out in order (Note [Interface
  ;; search] in (vhc backend imports)). level: Chez's optimize-level
  ;; for the generated code, 2 or 3 (§9.1), not the Core header level
  ;; the iface records. timings?: print the timing lines
  ;; (--timings). dump-ir?: print the IR (--dump-ir). dump-scheme?:
  ;; print the Scheme code (--dump-scheme).
  (define-record-type options
    (fields out iface-dirs level timings? dump-ir? dump-scheme?)
    (sealed #t))

  ;; compile [OPTION…] FILE…: the options come first. --timings prints
  ;; "timing UNIT MODULE PHASE MS" lines on stdout after each module and
  ;; "timing-total PHASE MS" lines at the end (CPU ms, 3 decimals).
  ;; --dump-ir prints each module's IR on stdout (Note [Lowering in
  ;; compile]), --dump-scheme its Scheme code (Note [Compiling the
  ;; code]).
  (define (compile-command! args)
    (let loop ([args args] [out "."] [dirs '()] [level 3] [timings? #f] [dump-ir? #f]
               [dump-scheme? #f])
      (cond
        [(null? args) (usage! "no FILE given")]
        [(string=? (car args) "--out")
         (if (dir-arg? (cdr args))
             (loop (cddr args) (cadr args) dirs level timings? dump-ir? dump-scheme?)
             (usage! "--out needs a DIR"))]
        [(string=? (car args) "--iface-dir")
         (if (dir-arg? (cdr args))
             (loop (cddr args) out (cons (cadr args) dirs) level timings? dump-ir?
                   dump-scheme?)
             (usage! "--iface-dir needs a DIR"))]
        [(string=? (car args) "--level")
         (let ([n (and (pair? (cdr args)) (string->number (cadr args)))])
           (if (and n (or (= n 2) (= n 3)) (exact? n))
               (loop (cddr args) out dirs n timings? dump-ir? dump-scheme?)
               (usage! "--level needs 2 or 3")))]
        [(string=? (car args) "--timings")
         (loop (cdr args) out dirs level #t dump-ir? dump-scheme?)]
        [(string=? (car args) "--dump-ir")
         (loop (cdr args) out dirs level timings? #t dump-scheme?)]
        [(string=? (car args) "--dump-scheme")
         (loop (cdr args) out dirs level timings? dump-ir? #t)]
        [(option-arg? (car args)) (usage! (string-append "unknown option " (car args)))]
        [else
         (compile-files! (make-options out (reverse dirs) level timings? dump-ir?
                                       dump-scheme?)
                         args)])))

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
              (let ([runtime (guard (c [else
                                        (say! (string-append "internal error: "
                                                             (condition->string c)))
                                        none])
                               (some (load-runtime-exports!)))])
                (if runtime
                    (compile-run! opts runtime paths)
                    2))]))])))

  ;; Compiles each file of paths, in order. runtime: the names (vhc
  ;; runtime) exports (load-runtime-exports!). Their hash goes in each
  ;; .vbi (Note [Runtime hash] in iface.chr). One finder for the run:
  ;; its cache keeps each iface read or written.
  (define (compile-run! opts runtime paths)
    (let* ([timer (tm:make-cpu-timer)]
           [rhash (runtime-fingerprint runtime)]
           [finder (build-finder (cons (options-out opts) (options-iface-dirs opts)))]
           [status (run! paths
                         (lambda (path)
                           (compile-file! opts timer runtime rhash finder path)))])
      (when (and (options-timings? opts) (not (= status 2)))
        (print-lines! (tm:total-lines timer)))
      status))

  ;; The names (vhc runtime) exports. library-exports needs the library
  ;; loaded, so this loads it first (Note [Compiling the code]).
  (define (load-runtime-exports!)
    (environment '(vhc runtime))
    (library-exports '(vhc runtime)))

  ;; What compile-file! gives for one file: its diags, and a problem
  ;; that is no diag (an opt string, "PATH: …", for exit 2).
  (define-record-type outcome
    (fields diags problem)
    (sealed #t))

  ;; Compiles the file path: read, lower and lint (Note [Lowering in
  ;; compile]), make the code and compile it to <out>/<unit>/<Module>.so
  ;; (Note [Compiling the code]), then write <out>/<unit>/<Module>.vbi.
  ;; Both are named by the header, not by path. A file with no
  ;; externals is a problem: lowering needs the extids. The whole file
  ;; is one module span of the timer (Note [Timer clock] in (vhc
  ;; backend timing)); its lines are printed at the end with --timings,
  ;; unless the file has diags (spec §2.2).
  (define (compile-file! opts timer runtime rhash finder path)
    (let* ([r (tm:with-module! timer
                               (lambda ()
                                 (compile-body! opts timer runtime rhash finder path)))]
           [outcome (snd r)])
      (when (and (options-timings? opts) (null? (outcome-diags outcome)))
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

  (define (compile-body! opts timer runtime rhash finder path)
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
           ;; The file's own guard: Note [Lowering in compile].
           (guard (c [(i/o-error? c)
                      (file-problem diags path (string-append "i/o error: "
                                                              (condition->string c)))]
                     [else
                      (file-problem diags path (string-append "internal error: "
                                                              (condition->string c)))])
             (let ([r (tm:with-phase! timer timing:iface
                                      (lambda () (load-imports v finder)))])
               (cond
                 [(import-result-problem r) => (lambda (p) (file-problem diags path p))]
                 [(import-result-imports r)
                  => (lambda (imports)
                       (let ([ps (tm:with-phase! timer timing:iface
                                                 (lambda () (cross-check v imports)))])
                         (if (pair? ps)
                             (file-problem diags path (car ps))
                             (compile-imported! opts timer runtime rhash finder path v
                                                (input-hash in) diags imports))))]
                 [else (error 'compile-body! "no imports and no problem" path)]))))])))

  ;; Lowers, lints and compiles v, read from path with diags, against
  ;; imports, then writes its .vbi and puts it in finder's cache. hash:
  ;; the hash of the file (core_hash).
  (define (compile-imported! opts timer runtime rhash finder path v hash diags imports)
    (let* ([h (cf:vcore-header v)]
           [unit (core:header-unit h)]
           [mname (core:header-module h)])
      (let-values ([(m problem) (lower-and-lint! opts timer path v imports)])
        (cond
          [problem
           => (lambda (o)
                (make-outcome (append diags (outcome-diags o)) (outcome-problem o)))]
          [m
           => (lambda (ir)
                (compile-module! opts timer runtime ir imports unit mname)
                (tm:with-phase!
                 timer timing:iface
                 (lambda ()
                   (let ([x (ir->iface ir hash rhash)])
                     (finder-add! finder (write-module-iface! opts x unit mname) x))))
                (make-outcome diags none))]
          [else (error 'compile-imported! "no IR and no problem" path)]))))

  ;; Lowers v, read from path, prints its IR with --dump-ir, and lints
  ;; it. Gives the IR module and none if all went well, else none and
  ;; what to report (Note [Lowering in compile]). Lowering and the lint
  ;; are timed as lower, the dump is not.
  (define (lower-and-lint! opts timer path v imports)
    (match (tm:with-phase! timer timing:lower (lambda () (try-lower-vcore v imports)))
      [(lower:lowered m)
       (when (options-dump-ir? opts)
         (dump-ir! m))
       (let ([ps (tm:with-phase! timer timing:lower
                                 (lambda () (lint-ir (vcore->lint-env v imports) m)))])
         (if (null? ps)
             (values (some m) none)
             (values none
                     (some (file-problem '() path
                                         (string-append
                                          "internal error: "
                                          (lint-problem->string (car ps))))))))]
      [(lower:unsupported k message)
       (let ([d (diag-at path (+ (binds-first-line v) k) 1 message)])
         (values none (some (make-outcome (list d) none))))]))

  ;; Makes the code of the IR module m, prints it with --dump-scheme,
  ;; and compiles it to the .so (Note [Compiling the code]). imports:
  ;; the ifaces it is compiled against; runtime: the runtime's exports
  ;; (module->forms).
  (define (compile-module! opts timer runtime m imports unit mname)
    (let ([forms (tm:with-phase! timer timing:codegen
                                 (lambda () (module->forms m imports runtime)))])
      (when (options-dump-scheme? opts)
        (dump-scheme! forms))
      (tm:with-phase! timer timing:chez
                      (lambda () (write-object! opts forms unit mname)))))

  ;; Prints the forms on stdout, each laid out by pretty-print.
  (define (dump-scheme! forms)
    (for-each (lambda (f) (pretty-print f (current-output-port))) forms))

  ;; Compiles the forms into <out>/<unit>/<Module>.so: first into
  ;; PATH.tmp, then renamed. A raise deletes the .tmp, so a failed
  ;; compile leaves no partial object.
  (define (write-object! opts forms unit mname)
    (let* ([path (object-path (options-out opts) unit mname)]
           [tmp (string-append path ".tmp")])
      (ensure-directory! (unit-dir (options-out opts) unit))
      (guard (c [else
                 (when (file-exists? tmp)
                   (delete-file tmp))
                 (raise c)])
        (parameterize ([optimize-level (options-level opts)]
                       [generate-inspector-information #f]
                       [generate-procedure-source-information #f])
          (call-with-binary-output-file tmp (lambda (port) (compile-to-port forms port))))
        (rename-file tmp path))))

  ;; The outcome of the file path with diags and the problem "PATH:
  ;; message".
  (define (file-problem diags path message)
    (make-outcome diags (some (string-append path ": " message))))

  ;; Prints the IR module m on stdout, each line laid out by
  ;; pretty-entry.
  (define (dump-ir! m)
    (for-each-ir-line (lambda (line)
                        (pretty-entry (current-output-port) line pretty-width))
                      m))

  ;; Writes x, the iface of unit:mname, as its .vbi. Returns its path.
  ;; The path comes first, so a raise there leaves no empty dir.
  (define (write-module-iface! opts x unit mname)
    (let* ([path (iface-path (options-out opts) unit mname)]
           [dir (unit-dir (options-out opts) unit)])
      (ensure-directory! dir)
      (write-iface! path x)
      path))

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

  #| Note [Imports in compile]

  Before it lowers a file, compile reads the .vbi of each module the
  Core takes facts from (load-imports: Note [Interface search] and
  Note [Built-in Prim interface] in (vhc backend imports)), then
  cross-checks the extids and extdecls against them (Note
  [Cross-check] in (vhc backend cross-check)). Both are timed as the
  iface phase. What can go wrong, each exit 2, the file gets no .so
  or .vbi and the run goes on:

  - no .vbi in --out or any --iface-dir: "PATH: no interface for
    UNIT:MODULE (needed by NAME)", the first such module only;
  - a bad .vbi: "PATH: " then the reader's message, which names the
    .vbi;
  - a mismatch: "PATH: interface mismatch with VBI: WHAT", the first
    one only.

  Lowering, the lint and codegen get the imports. Codegen takes the
  facts of imported cons from them (imports-tycons). Once the .vbi is
  written it goes in the run's cache: a later file finds it there.
  |#

  #| Note [Lowering in compile]

  compile lowers each module (try-lower-vcore, with join points) and
  runs the IR lint on it, both timed as the lower phase. The .so and
  the .vbi are written only if both went well. What can go wrong:

  - a construct M2 does not lower (Note [Unsupported in M2] in (vhc
    backend lower)): a diag "unsupported in M2: …" at line LINE,
    column 1, LINE the line of the entry it is in (a rec entry is one
    line). Exit 1. Only the first one of a module is reported.
  - a lint problem: "PATH: internal error: IR lint: …", only the first
    one. Exit 2.
  - any other raise while the file is lowered, its code made and
    compiled (Note [Compiling the code]: a form codegen can't do yet
    is one), or its .vbi written: "PATH: internal error: TEXT" ("PATH:
    i/o error: TEXT" for an i/o error). Exit 2. compile-body!'s guard
    catches it.

  In each case the file gets no new .so or .vbi, and the run goes on
  with the next file: the message names the file, and the files are
  independent. An older .so or .vbi at its path stays, as GHC keeps an
  old .hi. Only a file that can't be read or isn't UTF-8 stops the run
  (Note [One read per file]): that raise is in the read phase, outside
  the file's guard.

  --dump-ir prints the module's IR on stdout once it is lowered,
  before the lint, so a lint problem still shows the IR. The dump is
  not timed as lower: it is in the driver row. The text is ir-print's
  (Note [IR text] in (vhc backend ir-print)), each line laid out by
  (vhc core pretty). The layout is quadratic in the nesting (Note
  [Pretty layout] there): fine for test-sized files. A file with a
  diag prints no IR. Dumping doesn't stop the .vbi, as with GHC's
  -ddump-* flags. With --timings the dump of a module comes before its
  timing lines.
  |#

  #| Note [Compiling the code]

  Once the IR lints clean, codegen makes the module's forms (timed as
  codegen; Note [Module forms] in (vhc backend codegen)), and Chez's
  compile-to-port compiles them as one top-level program into the .so
  (timed as chez), with optimize-level from --level (3 by default, 2
  for a checked build) and no inspector or source information (§9.1).
  compile-to-port, not compile-file: there is no source file to write.
  The object goes to PATH.tmp and is renamed to PATH at the end.

  (import (vhc runtime)) is resolved at compile time through
  library-directories, which bin/vhc-backend sets; the runtime must
  be built (make build), as compile-imported-libraries is off.

  Codegen needs the names the runtime exports: a primop or an RTS
  entry it lacks is a stub (Note [Prims] in (vhc backend codegen)).
  library-exports only works on a loaded library, so compile loads
  (vhc runtime) once, with environment, before the first file, and
  passes the names on. The load is before the timer starts, so it is
  not timed. If the load fails (no runtime built), it is "internal
  error: …", exit 2, and no file is compiled.

  A Chez error here (a bad form: a codegen bug) raises a serious
  condition, not a warning, so the file's guard catches it like any
  other internal error. Chez gives no warning for what codegen emits:
  an unbound variable or a wrong arg count only fails when it runs.

  --dump-scheme prints the forms on stdout with pretty-print once they
  are made, before the Chez compile: in the driver row, like
  --dump-ir. It is not a stable format. Symbols that are not plain
  identifiers print escaped (u:M.\x5B;\x5D; for []) and read back the
  same.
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
              [(bad-iface-error? c)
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
