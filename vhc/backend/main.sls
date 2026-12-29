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
;;; The files go in dependency order (Note [Compile order] in (vhc
;;; backend order)).
;;;
;;; The CLI helpers are (vhc cli)'s, shared with (vhc core main). run!
;;; is like vhc-core's, but here it reads no whole file up front (Note
;;; [One read per file]), takes the files in compile order and prints
;;; notes.
(library (vhc backend main)
  (export main)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (vhc cli)
          (only (vhc core text) diag-at)
          (only (vhc core lint) vcore-externals? binds-first-line)
          (only (vhc core pretty) pretty-entry pretty-width)
          (vhc backend iface)
          (vhc backend names)
          (only (vhc backend imports) build-finder finder-given! finder-failed!
                finder-add! finder-core-only load-imports import-result-imports
                import-result-problem import-result-failed)
          (vhc backend order)
          (only (vhc backend core-iface) vcore->iface)
          (only (vhc backend cross-check) cross-check)
          (only (vhc backend statics) float-statics)
          (only (vhc backend ir-iface) ir->iface)
          (only (vhc backend lower) try-lower-vcore)
          (only (vhc backend ir-lint) vcore->lint-env lint-ir lint-problem->string)
          (only (vhc backend ir-print) for-each-ir-line)
          (only (vhc backend codegen) module->forms)
          (only (vhc backend capi) capi-stub-text)
          (prefix (vhc backend timing) tm:)
          (prefix (ychr ground-types timing) timing:)
          (prefix (ychr ground-types core) core:)
          (prefix (ychr ground-types core_file) cf:)
          (prefix (ychr ground-types iface) iface:)
          (prefix (ychr ground-types lower) lower:))

  (define usage-line
    (string-append "usage: vhc-backend compile [--out DIR] [--iface-dir DIR]..."
                   " [--level 2|3] [--dump-ir] [--dump-scheme] [--timings] FILE..."
                   " | vhc-backend iface FILE.vbi"))

  ;; Runs vhc-backend. args: the command-line arguments. Returns the
  ;; exit status: 0 ok, 1 a diag in some file (including a construct M2
  ;; doesn't lower), 2 bad usage, a missing file or a directory, a file
  ;; that can't be read or isn't UTF-8, a file with no externals
  ;; section, two files of the same module, an import with no .vbi or
  ;; a bad one, an interface mismatch (Note [Imports in compile]), a
  ;; bad .vbi given to iface, or an internal error (including an IR
  ;; lint problem) (D135). A file skipped because a module it needs
  ;; failed is a note: it sets no status (D217).
  (define (main args)
    (cond
      [(null? args) (usage! "no command given")]
      [(string=? (car args) "compile") (compile-command! (cdr args))]
      [(string=? (car args) "iface") (iface-command! (cdr args))]
      [else (usage! (string-append "unknown command " (car args)))]))

  ;; Prints the problem and the usage. Returns 2.
  (define (usage! problem)
    (tool-usage! "vhc-backend" usage-line problem))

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

  ;; Compiles each file of paths, in compile order (Note [Compile
  ;; order] in (vhc backend order)). runtime: the names (vhc runtime)
  ;; exports (load-runtime-exports!). Their hash goes in each .vbi
  ;; (Note [Runtime hash] in iface.chr). One finder for the run: its
  ;; cache keeps each iface read or written. Two files of one module
  ;; are exit 2, and nothing is compiled.
  (define (compile-run! opts runtime paths)
    (let* ([timer (tm:make-cpu-timer)]
           [rhash (runtime-fingerprint runtime)]
           [plan (snd (tm:with-module! timer (lambda () (plan-files! timer paths))))])
      (cond
        [(plan-duplicate plan)
         => (lambda (d)
              (say! (string-append (entry-path (snd d)) ": module "
                                   (entry-name (snd d)) " is also given as "
                                   (entry-path (fst d))))
              2)]
        [else
         (let ([finder (build-finder (cons (options-out opts) (options-iface-dirs opts))
                                     (lambda (path) (core-only-iface path rhash)))])
           (for-each (lambda (e)
                       (let ([h (entry-header e)])
                         (when h
                           (finder-given! finder (core:header-unit h)
                                          (core:header-module h) (entry-path e)))))
                     (plan-order plan))
           (let ([status (run! (plan-order plan)
                               (lambda (e)
                                 (compile-file! opts timer runtime rhash finder e)))])
             (when (and (options-timings? opts) (not (= status 2)))
               (print-lines! (tm:total-lines timer)))
             status))])))

  ;; What plan-files! finds: the first two files of one module, if any
  ;; (duplicate-modules), and the files in compile order.
  (define-record-type plan
    (fields duplicate order)
    (sealed #t))

  ;; Reads each file's header (line 2 only, timed as read), then finds
  ;; two files of one module and the compile order. Runs in an
  ;; unnamed span: its time is in the totals only.
  (define (plan-files! timer paths)
    (let ([entries (tm:with-phase!
                    timer timing:read
                    (lambda ()
                      (reverse (fold-left (lambda (acc path)
                                            (cons (read-entry path)
                                                  acc))
                                          '()
                                          paths))))])
      (make-plan (duplicate-modules entries) (compile-order entries))))

  ;; UNIT:MODULE of an entry with a header.
  (define (entry-name e)
    (let ([h (entry-header e)])
      (if h
          (string-append (core:header-unit h) ":" (core:header-module h))
          (error 'entry-name "no header" (entry-path e)))))

  ;; The Core-only iface of the .vcore at path (Note [Given modules] in
  ;; (vhc backend imports)), or none when the file doesn't read: a
  ;; diag, no externals, an i/o or UTF-8 error. Any other raise is an
  ;; internal error that names the file. rhash: the runtime hash.
  (define (core-only-iface path rhash)
    (let ([in (guard (c [(i/o-error? c) none])
                (some (read-core path)))])
      (cond
        [(not in) none]
        [(input-value in)
         => (lambda (v)
              (if (vcore-externals? v)
                  (guard (c [else
                             (error 'core-only-iface
                                    (string-append "Core-only interface of " path ": "
                                                   (condition->string c)))])
                    (some (vcore->iface (floated v) (input-hash in) rhash)))
                  none))]
        [else none])))

  ;; v with its static forms floated (Note [Static forms] in (vhc
  ;; backend statics)).
  (define (floated v)
    (let-values ([(fv origins) (float-statics v)])
      fv))

  ;; What compile-file! gives for one file: its diags, a problem that
  ;; is no diag (an opt string, "PATH: …", for exit 2), and a note (an
  ;; opt string, "PATH: …", printed with no status: D217). A note comes
  ;; alone; diags may come with a problem.
  (define-record-type outcome
    (fields diags problem note)
    (sealed #t))

  ;; Did the file compile with nothing to report?
  (define (clean? o)
    (and (null? (outcome-diags o)) (not (outcome-problem o)) (not (outcome-note o))))

  ;; Compiles the file path: read, lower and lint (Note [Lowering in
  ;; compile]), make the code and compile it to <out>/<unit>/<Module>.so
  ;; (Note [Compiling the code]), then write <out>/<unit>/<Module>.vbi.
  ;; Both are named by the header, not by path. A file with no
  ;; externals is a problem: lowering needs the extids. The whole file
  ;; is one module span of the timer (Note [Timer clock] in (vhc
  ;; backend timing)); its lines are printed at the end with --timings,
  ;; unless the file has diags or was skipped (spec §2.2). A file that
  ;; did not compile cleanly is failed for the finder (Note [Given
  ;; modules] in (vhc backend imports)). e: the file and its header.
  (define (compile-file! opts timer runtime rhash finder e)
    (let* ([r (tm:with-module! timer
                               (lambda ()
                                 (compile-body! opts timer runtime rhash finder
                                                (entry-path e))))]
           [outcome (snd r)]
           [h (entry-header e)])
      (when (and (options-timings? opts) (null? (outcome-diags outcome))
                 (not (outcome-note outcome)))
        (print-lines! (fst r)))
      (when (and h (not (clean? outcome)))
        (finder-failed! finder (core:header-unit h) (core:header-module h)))
      outcome))

  ;; The read phase is read-core of (vhc backend iface). Bad UTF-8
  ;; raises, with the port named path: run!'s guard prints it and
  ;; stops (Note [One read per file]). Then the static forms are
  ;; floated (Note [Lowering in compile]): every later step reads the
  ;; floated module.
  (define (compile-body! opts timer runtime rhash finder path)
    (let* ([in (tm:with-phase! timer timing:read (lambda () (read-core path)))]
           [v (input-value in)]
           [diags (input-diags in)])
      (cond
        [(not v) (make-outcome diags none none)]
        [(not (vcore-externals? v))
         (make-outcome '()
                       (some (string-append path ": no externals section: run the"
                                            " exporter with the externals option"))
                       none)]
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
             (let*-values ([(fv origins) (float-statics v)]
                           [(r) (tm:with-phase! timer timing:iface
                                                (lambda () (load-imports fv finder)))])
               (cond
                 [(import-result-problem r) => (lambda (p) (file-problem diags path p))]
                 [(import-result-failed r)
                  => (lambda (needed)
                       (make-outcome diags none
                                     (some (string-append path ": not compiled: needs "
                                                          needed
                                                          ", which did not compile"))))]
                 [(import-result-imports r)
                  => (lambda (imports)
                       (let ([ps (tm:with-phase! timer timing:iface
                                                 (lambda () (cross-check fv imports)))])
                         (if (pair? ps)
                             (file-problem diags path (car ps))
                             (compile-imported! opts timer runtime rhash finder path v fv
                                                origins (input-hash in) diags imports))))]
                 [else (error 'compile-body! "no imports and no problem" path)]))))])))

  ;; Lowers, lints and compiles v, read from path with diags, against
  ;; imports, then writes its .vbi and puts it in finder's cache. fv: v
  ;; floated; origins: the origin of each of its binds (float-statics).
  ;; hash: the hash of the file (core_hash). The iface is built before
  ;; the code, so a raise there leaves no new .so (Note [Lowering in
  ;; compile]).
  (define (compile-imported! opts timer runtime rhash finder path v fv origins hash diags
                             imports)
    (let* ([h (cf:vcore-header v)]
           [unit (core:header-unit h)]
           [mname (core:header-module h)])
      (let-values ([(m problem) (lower-and-lint! opts timer path v fv origins imports)])
        (cond
          [problem
           => (lambda (o)
                (make-outcome (append diags (outcome-diags o)) (outcome-problem o)
                              (outcome-note o)))]
          [m
           => (lambda (ir)
                (let* ([x (tm:with-phase! timer timing:iface
                                          (lambda () (ir->iface ir hash rhash)))]
                       [bad (tm:with-phase! timer timing:iface
                                            (lambda ()
                                              (core-only-mismatch finder x unit mname)))])
                  (cond
                    [bad
                     => (lambda (line)
                          (file-problem diags path
                                        (string-append "internal error: the Core-only"
                                                       " interface disagrees with the"
                                                       " IR one: " line)))]
                    [else
                     (write-module! opts timer runtime finder ir imports x unit mname)
                     (make-outcome diags none none)])))]
          [else (error 'compile-imported! "no IR and no problem" path)]))))

  ;; The first binder, tycon or static line where the Core-only iface of
  ;; unit:mname used in this run and x, its iface from the IR, differ,
  ;; or none. none too when no Core-only iface was used (Note
  ;; [Core-only check]).
  (define (core-only-mismatch finder x unit mname)
    (let ([c (finder-core-only finder unit mname)])
      (if c
          (first-difference (iface-entry-lines c) (iface-entry-lines x))
          none)))

  ;; The binder, tycon and static lines of x, as print-iface writes
  ;; them. The iface printed is x's binders, tycons and statics under
  ;; placeholder header fields ("u", "M", 0s, #f) and no refs: only
  ;; those lines are compared. print-iface writes 2 header lines first
  ;; (the format line and the iface line), which are dropped.
  (define (iface-entry-lines x)
    (let ([text (call-with-string-output-port
                 (lambda (out)
                   (print-iface out (iface:make-iface "u" "M" 0 0 0
                                                      (iface:iface-binders x)
                                                      (iface:iface-tycons x) '()
                                                      (iface:iface-statics x) #f))))])
      (list-tail (text-lines text) 2)))

  ;; The lines of text, each without its LF. (vhc core text)'s
  ;; split-lines gives positions, not strings.
  (define (text-lines text)
    (let loop ([cs (string->list text)] [cur '()] [acc '()])
      (cond
        [(null? cs)
         (reverse (if (null? cur) acc (cons (list->string (reverse cur)) acc)))]
        [(char=? (car cs) #\newline)
         (loop (cdr cs) '() (cons (list->string (reverse cur)) acc))]
        [else (loop (cdr cs) (cons (car cs) cur) acc)])))

  ;; The first line where as and bs differ: the one in as, else the
  ;; one in bs. none if they are the same.
  (define (first-difference as bs)
    (cond
      [(and (null? as) (null? bs)) none]
      [(null? as) (some (car bs))]
      [(null? bs) (some (car as))]
      [(string=? (car as) (car bs)) (first-difference (cdr as) (cdr bs))]
      [else (some (car as))]))

  ;; Writes the .so, the capi stub and the .vbi of m, x its iface, and
  ;; puts x in finder's cache. The stub text is made first.
  ;; - The .so is compiled to PATH.fasl.tmp, converted to vfasl in
  ;;   PATH.tmp (Note [Compiling the code]), then renamed.
  ;; - The stub goes through its .tmp and a rename too, unless it has
  ;;   the same bytes. With no stub (no capi entries, no foreign
  ;;   exports), a stale stub is deleted.
  ;; - The .vbi last (write-iface! has its own .tmp and rename).
  ;; A raise before a rename deletes that .tmp; a later raise deletes
  ;; the new .so and the new stub. So a module that fails gets none of
  ;; its files. The paths come first, so a raise there leaves no empty
  ;; dir. A .tmp is deleted only if it is a file: a dir in the way
  ;; stays, and the first error is the one reported.
  (define (write-module! opts timer runtime finder m imports x unit mname)
    (let* ([so (object-path (options-out opts) unit mname)]
           [vbi (iface-path (options-out opts) unit mname)]
           [stub (capi-path (options-out opts) unit mname)]
           [so-tmp (string-append so ".tmp")]
           [fasl-tmp (string-append so ".fasl.tmp")]
           [stub-tmp (string-append stub ".tmp")]
           [text (tm:with-phase! timer timing:codegen (lambda () (capi-stub-text m)))])
      (ensure-directory! (unit-dir (options-out opts) unit))
      (guard (c [else
                 (delete-if-file! fasl-tmp)
                 (delete-if-file! so-tmp)
                 (raise c)])
        (compile-module! opts timer runtime m imports fasl-tmp so-tmp)
        (rename-file so-tmp so))
      (guard (c [else
                 (delete-if-file! stub-tmp)
                 (delete-if-there! so)
                 (raise c)])
        (cond
          [text (write-stub! stub stub-tmp (string->utf8 text))]
          [else (delete-if-there! stub)]))
      (guard (c [else
                 (delete-if-there! so)
                 (when text (delete-if-there! stub))
                 (raise c)])
        (tm:with-phase! timer timing:iface (lambda () (write-iface! vbi x))))
      (finder-add! finder vbi x)))

  ;; Writes the bytes bv to the stub at path, through tmp and a
  ;; rename. A stub with the same bytes is left alone, so its mtime
  ;; stays and the C library need not be built again. equal? on two
  ;; bytevectors: the checker has no bytevector=?.
  (define (write-stub! path tmp bv)
    (unless (and (file-exists? path) (equal? (read-file->bytevector path) bv))
      (call-with-binary-output-file tmp (lambda (p) (put-bytevector p bv)))
      (rename-file tmp path)))

  (define (delete-if-there! path)
    (when (file-exists? path)
      (delete-file path)))

  (define (delete-if-file! path)
    (when (file-regular? path)
      (delete-file path)))

  ;; Lowers v, read from path, prints its IR with --dump-ir, and lints
  ;; it. Gives the IR module and none if all went well, else none and
  ;; what to report (Note [Lowering in compile]). Lowering and the lint
  ;; are timed as lower, the dump is not. fv: v floated, the module
  ;; lowered; origins: the origin of each of its binds. A diag goes at
  ;; the line of the entry of v that its bind comes from.
  (define (lower-and-lint! opts timer path v fv origins imports)
    (match (tm:with-phase! timer timing:lower
                           (lambda () (try-lower-vcore fv imports)))
      [(lower:lowered m)
       (when (options-dump-ir? opts)
         (dump-ir! m))
       (let ([ps (tm:with-phase! timer timing:lower
                                 (lambda ()
                                   (lint-ir (vcore->lint-env fv imports) m)))])
         (if (null? ps)
             (values (some m) none)
             (values none
                     (some (file-problem '() path
                                         (string-append
                                          "internal error: "
                                          (lint-problem->string (car ps))))))))]
      [(lower:unsupported k message)
       (let ([d (diag-at path (+ (binds-first-line v) (vector-ref origins k)) 1
                         message)])
         (values none (some (make-outcome (list d) none none))))]))

  ;; Makes the code of the IR module m, prints it with --dump-scheme,
  ;; and compiles it to the object file path, through tmp (Note
  ;; [Compiling the code]). imports: the ifaces it is compiled against;
  ;; runtime: the runtime's exports (module->forms).
  (define (compile-module! opts timer runtime m imports tmp path)
    (let ([forms (tm:with-phase! timer timing:codegen
                                 (lambda () (module->forms m imports runtime)))])
      (when (options-dump-scheme? opts)
        (dump-scheme! forms))
      (tm:with-phase! timer timing:chez
                      (lambda () (write-object! opts forms tmp path)))))

  ;; Prints the forms on stdout, each laid out by pretty-print.
  (define (dump-scheme! forms)
    (for-each (lambda (f) (pretty-print f (current-output-port))) forms))

  ;; Compiles the forms into the fasl file tmp, then converts it to
  ;; the vfasl object file path (a .tmp too: the caller renames it) and
  ;; deletes tmp. The dir must exist. On a raise the caller deletes
  ;; both. tmp is not compressed: the conversion reads it once. See
  ;; Note [Compiling the code].
  (define (write-object! opts forms tmp path)
    (parameterize ([optimize-level (options-level opts)]
                   [generate-inspector-information #f]
                   [generate-procedure-source-information #f]
                   [fasl-compressed #f])
      (call-with-binary-output-file tmp (lambda (port) (compile-to-port forms port))))
    (parameterize ([fasl-compressed #t])
      (vfasl-convert-file tmp path none))
    (delete-file tmp))

  ;; The outcome of the file path with diags and the problem "PATH:
  ;; message".
  (define (file-problem diags path message)
    (make-outcome diags (some (string-append path ": " message)) none))

  ;; Prints the IR module m on stdout, each line laid out by
  ;; pretty-entry.
  (define (dump-ir! m)
    (for-each-ir-line (lambda (line)
                        (pretty-entry (current-output-port) line pretty-width))
                      m))

  ;; Runs run-file! (file to outcome) on each file in order, as run!
  ;; in (vhc core main), but with no up-front read: see Note [One read
  ;; per file]. stdout and stderr are flushed after each file, so they
  ;; come in file order. Returns the exit status: 2 if some file had a
  ;; problem, else 1 if there was a diag, else 0. A note sets no
  ;; status. tool-edge! gives 2, after what was already written: this
  ;; is the tool's edge.
  (define (run! files run-file!)
    (tool-edge!
     "vhc-backend"
     (lambda ()
       (let ([diags? (box #f)]
             [problem? (box #f)])
         (for-each (lambda (file)
                     (let ([o (run-file! file)])
                       (print-diags! (outcome-diags o))
                       (when (pair? (outcome-diags o))
                         (set-box! diags? #t))
                       (cond
                         [(outcome-problem o)
                          => (lambda (p)
                               (say! p)
                               (set-box! problem? #t))]
                         [else (void)])
                       (cond
                         [(outcome-note o) => say!]
                         [else (void)])
                       (flush-output-port (current-output-port))
                       (flush-output-port (current-error-port))))
                   files)
         (cond
           [(unbox problem?) 2]
           [(unbox diags?) 1]
           [else 0])))))

  #| Note [One read per file]

  compile reads each .vcore whole once, in its read phase: the bytes,
  hashed for core_hash, then decoded and parsed. vhc-core reads files
  2..n up front too, so a bad file stops it before any output (D135).
  Here that would read every file twice, and Classes is 104 MB (§14
  item 10). So up front there are only path-problems (missing file,
  directory) and the header pre-read: line 2 of each file, for the
  order (Note [Compile order] in (vhc backend order)). A bad line 2
  is no error there: the file's own read reports it.

  One case reads a file twice: a given module needed before its turn
  is read once more for its Core-only interface (Note [Given
  modules] in (vhc backend imports)). In the boot store that is 28
  modules of the hs-boot cycles.

  The files go in compile order. A file that can't be read or isn't
  UTF-8 stops the run at its turn with exit 2: run!'s guard prints it,
  and no later file is compiled. The files before it keep their
  output: diags, .vbi, timing lines. D195 (4) narrows D135 so for
  vhc-backend.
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

  A file that needs a given module that failed (Note [Given modules]
  in (vhc backend imports)) is not compiled: "PATH: not compiled:
  needs UNIT:MODULE, which did not compile". That is a note: it sets
  no status, the failed module already did. The file then counts as
  failed too, so the files that need it are skipped as well.

  Lowering, the lint and codegen get the imports. Codegen takes the
  facts of imported cons from them (imports-tycons). Once the .vbi is
  written it goes in the run's cache: a later file finds it there.
  |#

  #| Note [Core-only check]

  A given module needed before its turn is served by its Core-only
  iface (Note [Given modules] in (vhc backend imports)). Files
  compiled against it then trust it. So when the module itself
  compiles, its iface from the IR is compared with the Core-only one,
  binder, tycon and static lines as print-iface writes them (refs left
  out: the Core-only iface has none). D216 (2) says they agree, and the
  tests check it over the fixtures.

  The capi flag is not compared. The Core-only iface says #f, the IR
  one #t when the module has a C stub (a capi entry or a foreign
  export). That is fine:
  - files compiled against a Core-only iface read only its binders,
    tycons and statics. Nothing reads the capi flag at compile time;
  - a Core-only iface is never written: the .vbi on disk always comes
    from the IR;
  - only lowering can tell: it may drop dead code (Note [String table]
    in (vhc backend lower-env)), so a scan of the Core could say #t
    where the IR says #f, and give a false internal error.

  A difference is "PATH: internal error: the Core-only interface
  disagrees with the IR one: LINE", exit 2, and the module gets no
  files. It is cheap: only modules whose Core-only iface was used.

  If the module fails instead (a diag, say), the files already
  compiled against its Core-only iface keep their output, and no
  check runs. The run exits non-zero anyway (D217 (3)).
  |#

  #| Note [Lowering in compile]

  First, before the imports are read, compile floats the module's
  static forms (float-statics, Note [Static forms] in (vhc backend
  statics)), in the driver row of --timings (a module with no static
  form costs one look at its extids). Every later step reads the floated
  module: the imports and the cross-check, lowering, the lint and both
  ifaces. A module with no makeStatic extid is left as it is.

  compile lowers each module (try-lower-vcore, with join points) and
  runs the IR lint on it, both timed as the lower phase. The .so and
  the .vbi are written only if both went well. What can go wrong:

  - a construct M2 does not lower (Note [Unsupported in M2] in (vhc
    backend lower)): a diag "unsupported in M2: …" at line LINE,
    column 1, LINE the line of the entry it is in (a rec entry is one
    line; a new $static top is at the line of the entry it came from).
    Exit 1. Only the first one of a module is reported.
  - a lint problem: "PATH: internal error: IR lint: …", only the first
    one. Exit 2.
  - any other raise while the file is floated, lowered, its code made and
    compiled (Note [Compiling the code]: a form codegen can't do yet
    is one), or its .vbi written: "PATH: internal error: TEXT" ("PATH:
    i/o error: TEXT" for an i/o error). Exit 2. compile-body!'s guard
    catches it.

  In each case the file gets no new .so or .vbi, and the run goes on
  with the next file: the message names the file. The files that need
  it are skipped (Note [Imports in compile]). An older .so or .vbi at
  its path stays, as GHC keeps an old .hi; the run doesn't read it
  (Note [Given modules] in (vhc backend imports)). Only a file that
  can't be read or isn't UTF-8 stops the run (Note [One read per
  file]): that raise is in the read phase, outside the file's guard.

  The iface is built from the IR before the code. The .so goes to
  PATH.fasl.tmp, then (as vfasl) to PATH.tmp, which is renamed, then
  the C stub (<Module>.capi.c, Notes [capi stubs] and [Export stubs]
  in (vhc backend capi)) the same way, then the .vbi is
  written (write-module!). A stub with the same bytes as the one on
  disk is not written again, so its mtime stays: the C library is
  rebuilt only when a stub changed. A module with no capi entry and no
  foreign export gets no stub: an old one at its path is deleted, so a
  stub never outlives its capi calls and exports. A raise deletes the
  .tmp files, or the new files once renamed, so a failure leaves none
  of them. A module that fails before (a diag, a lint problem) keeps
  its old .so, .vbi and stub.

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
  The static forms' table inserts are among the forms (step 7 there).

  The object is vfasl (D257): compile-to-port writes a plain,
  uncompressed fasl file to PATH.fasl.tmp, vfasl-convert-file turns
  it into PATH.tmp, compressed (fasl-compressed #t), and
  PATH.fasl.tmp is deleted. PATH.tmp is renamed to PATH at the end, before the .vbi is
  written (Note [Lowering in compile]). The conversion is timed as
  chez too, so --timings keeps its columns.

  Why vfasl: an exe loads its closure's objects at every start, and a
  vfasl object loads about 2x faster (Hello 0.58 to 0.27 s) and is
  about 3x smaller. The conversion merges a module's entries into one
  vfasl entry; load runs them in order, so the static table inserts
  and static cons keep their order. Loaded vfasl code goes to
  generation 0, like plain fasl, so it can be collected.

  A vfasl entry is a memory image of Chez's object layouts. Its
  header checks only the Chez version and the machine type, so a
  Chez of the same version built with other layout options would
  load it wrong, with no error. Safe with our Chez, pinned by sha
  (tools/install-chez.sh).

  A conversion failure is an internal error (or an i/o error, say a
  dir in the way of PATH.tmp) of the file, like any raise here: exit
  2, no new .so. No fallback to plain fasl: it would hide a slow
  start-up, and an object could then be either kind. Codegen emits
  nothing vfasl refuses (weak pairs, ephemerons, …).

  The runtime's own objects (build/obj, make build) stay plain fasl:
  Chez's library manager reads a library .so's first entry for its
  recompile-info, and in a vfasl file that is a vector. With
  compile-imported-libraries on it would quietly recompile the
  library and write a plain .so over it. Don't convert them. The gain
  would be small anyway (a few ms). An exe mixes both kinds: each
  entry records its kind.

  A vfasl file can't be stripped or converted again: strip's reader
  rejects a vfasl entry. Load it or copy its bytes, nothing else.

  The C stub's text is made before any file is written, timed as
  codegen. vhc-backend never runs cc on it: the package build does.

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
    (tool-say! "vhc-backend" msg)))
