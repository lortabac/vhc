;;; trunk-check CORE-DIR OBJ-DIR WORK-DIR: runs the programs of
;;; tests/run/main and tests/run/ghc as executables against the boot
;;; objects that trunk-build wrote into OBJ-DIR. Run it with make
;;; trunk-check, from the repo root (D250, D269, docs/backend.md
;;; "trunk-check").
;;;
;;; For each level (-O0, then -O1), for each program that runs at it
;;; (all, but P.levels can narrow them), tests/run/main's programs
;;; first:
;;; 1. export it with GHC, the plugin and P.ghc-opts' flags against
;;;    the boot db (CORE-DIR/../db, alone) into WORK-DIR/<lvl>/<P>/out;
;;; 2. vhc-backend compile its .vcore into WORK-DIR/<lvl>/<P>/obj, with
;;;    --iface-dir OBJ-DIR;
;;; 3. build its C stubs (obj/<unit>/*.capi.c, if any) into
;;;    WORK-DIR/<lvl>/<P>/cstub/libvhc-main.so (build-main-stubs! in
;;;    (tests run-main)), then vhc-link it into WORK-DIR/<lvl>/<P>/<P>,
;;;    with its obj dir first, then OBJ-DIR, and the --native
;;;    libraries: the stub library first, then those of the db's units
;;;    (native-libs);
;;; 4. run it as (tests run-main) run-command says, in a fresh
;;;    WORK-DIR/<lvl>/<P>/cwd, and compare stdout (not with
;;;    P.ignore-stdout), the exit status and stderr with the program's
;;;    files.
;;; The executable of an ok row is deleted, unless TRUNK_CHECK_KEEP is
;;; 1 (each is about 26 MB).
;;;
;;; It does not build OBJ-DIR, it checks it: every package stamp and C
;;; library stamp must be the key trunk-build would compute now
;;; (stamp-problem and native-libs in (tests run-main)). Else exit 2:
;;; run make trunk-build. A failed store export (a .error with no
;;; overlay) is exit 2 too: fix the export or add an overlay.
;;;
;;; WORK-DIR is wiped after the first checks (usage, WORK-DIR, the db).
;;; It must not be or hold the current dir, CORE-DIR, CORE-DIR/.. or
;;; OBJ-DIR, and must not be inside the store (CORE-DIR/..) or OBJ-DIR.
;;;
;;; Environment: SCHEME, GHC, TIMEOUT (the timeout command, default
;;; "timeout -k 10"), TRUNK_CHECK_KEEP, CC (in the library key),
;;; VHC_OVERLAY_DIR (which modules have an overlay, in the stamp check),
;;; VHC_PLUGIN (default build/plugin/libvhc-export.so), the last two as
;;; trunk-build's. Caps: an export 120 s, a compile 120 s, a link 60 s
;;; (the stub library gets up to 59 s of it, vhc-link the rest, at
;;; least 1 s), a run 60 s.
;;;
;;; stdout: the table, a row as it is done, then the summed
;;; timing-total phases (CPU ms) and the peak RSS of the vhc-backend
;;; and vhc-link runs (with /usr/bin/time, else ?).
;;; stderr: a row's notes (diffs, stderr samples), as it is done.
;;; WORK-DIR/programs.tsv: program, level, export ms (wall), compile
;;;   ms (CPU, the timing-total sum), link ms (wall), run ms (wall),
;;;   executable size in bytes, status. A line per row, as it is done.
;;; Status: ok, export (GHC failed, not one Main.vcore, a .vcore not in
;;; unit main, or a .error), compile, link (the stub library or
;;; vhc-link), diff (stdout), run (the exit status or stderr). A
;;; timeout is noted as such.
;;; Exit status: 0 all ok, 1 a failed row, 2 a tool problem (usage, a
;;; bad WORK-DIR, no db or a bad one, a failed store export, a missing
;;; or stale stamp or C library, no plugin, no GHC 9.14.1, a problem
;;; with the program files, an internal error). 2 wins.
(import (chezscheme)
        (tests unit-util)
        (only (tests run-hs) run-capture-in timing-lines timing-phase timing-ms
              phase-names worst-status timeout-command)
        (only (tests trunk) work-problem vcore-header-names real-paths trunk-plugin
              rss-prefix rss-kb ms-text opt-ms ms-since zero-totals add-totals
              totals-line head-lines first-line)
        (tests run-main)
        (only (vhc cli) tool-say! condition->string))

(define (say! msg)
  (tool-say! "trunk-check" msg))

;; The caps, in seconds.
(define export-secs 120)
(define compile-secs 120)
(define link-secs 60)
(define run-secs 60)

;; What one run of a tool of bin/ gave: its exit status, stdout and
;; stderr, wall ms and max RSS in kB (#f with no /usr/bin/time).
(define-record-type bin-run
  (fields status out err ms kb)
  (sealed #t))

;; Runs a tool of bin/ (vhc-backend, vhc-link) with a cap of secs.
(define (run-bin dir secs bin args)
  (let ([rss (string-append dir "/rss.txt")]
        [t0 (current-time 'time-monotonic)])
    (when (file-exists? rss) (delete-file rss))
    (let-values ([(st o e)
                  (run-capture-in
                   dir
                   (string-append (timeout-command) " " (number->string secs) " "
                                  (rss-prefix rss) (sh-quote (scheme-bin))
                                  " --script bin/" bin " " args))])
      (make-bin-run st o e (ms-since t0) (rss-kb rss)))))

;; Each of xs as a sh word after prefix (" " or " --native ").
(define (words-text prefix xs)
  (call-with-string-output-port
   (lambda (port)
     (for-each (lambda (x) (put-string port prefix) (put-string port (sh-quote x)))
               xs))))

;; Keep the executables of ok rows? TRUNK_CHECK_KEEP=1.
(define (keep?)
  (let ([v (getenv "TRUNK_CHECK_KEEP")])
    (and v (string=? v "1"))))

;; " (a timeout: the cap is secs s)" when st is timeout's status (124,
;; or 137 after its kill), else "".
(define (timeout-note st secs)
  (if (memv st '(124 137))
      (string-append " (a timeout: the cap is " (number->string secs) " s)")
      ""))

;;; Checks before any work

;; The --native libraries, and #f; or '() and the problem. WORK-DIR is
;; wiped once it is known to be safe and the db reads. plugin is the
;; plugin's absolute path.
(define (setup core obj work plugin)
  (let ([problem (boot-problem core)])
    (cond
      [(work-problem core obj work) => (lambda (p) (values '() p))]
      [problem (values '() problem)]
      [else
       (system (string-append "rm -rf " (sh-quote work) " && mkdir -p " (sh-quote work)))
       (cond
         [(stamp-problem core obj work) => (lambda (p) (values '() p))]
         [else
          (let-values ([(libs problem) (native-libs core obj work)])
            (cond
              [problem (values '() problem)]
              [(tools-problem work plugin) => (lambda (p) (values '() p))]
              [else (values libs #f)]))])])))

;; The problem with the plugin, GHC or the programs' files, or #f.
;; GHC must be 9.14.1, the GHC of the boot db. The plugin must be a
;; file that is not empty, as in tools/trunk-lib.sh. Its path goes into
;; GHC's -fplugin-library, where ; ends it.
(define (tools-problem work plugin)
  (let-values ([(st o e) (run-capture-in work (string-append (timeout-command) " 60 "
                                                             (ghc-bin)
                                                             " --numeric-version"))])
    (let ([problems (program-problems)])
      (cond
        [(not (and (file-regular? plugin) (> (file-length-of plugin) 0)))
         (string-append "no plugin " plugin " (or it is empty): run make plugin or set"
                        " VHC_PLUGIN")]
        [(memv #\; (string->list plugin))
         (string-append "VHC_PLUGIN must not have ;: " plugin)]
        [(not (= st 0)) (string-append "GHC does not run: " (ghc-bin))]
        [(not (string=? o "9.14.1\n"))
         (string-append "GHC " (ghc-bin) " is " (first-line o) ", not 9.14.1")]
        [(pair? problems)
         (string-append "bad program files: " (join-with problems "; "))]
        [else #f]))))

;;; Rows

;; The width of the program column: the longest name and 2 spaces,
;; at least 14.
(define (name-width)
  (fold-left (lambda (w p) (max w (+ 2 (string-length p)))) 14 (main-programs)))

(define-record-type row
  (fields program level export-ms compile-ms link-ms run-ms size status)
  (sealed #t))

;; The ms of phase in timing-total lines.
(define (phase-ms lines ph)
  (fold-left (lambda (acc l)
               (if (string=? (timing-phase l) ph) (+ acc (timing-ms l)) acc))
             0 lines))

;; Totals by phase of timing-total lines, as (phase . ms).
(define (totals lines)
  (map (lambda (ph) (cons ph (phase-ms lines ph))) phase-names))

(define (header w)
  (string-append (pad-right "program" w) (pad-left "level" 6) (pad-left "export" 8)
                 (pad-left "compile" 9) (pad-left "link" 7) (pad-left "run" 7)
                 (pad-left "MB" 6) "  status\n"))

;; bytes as whole MB, or #f.
(define (size-mb bytes)
  (and bytes (quotient bytes (* 1024 1024))))

(define (row-line r w)
  (string-append (pad-right (row-program r) w) (pad-left (row-level r) 6)
                 (pad-left (opt-ms (row-export-ms r) "-") 8)
                 (pad-left (opt-ms (row-compile-ms r) "-") 9)
                 (pad-left (opt-ms (row-link-ms r) "-") 7)
                 (pad-left (opt-ms (row-run-ms r) "-") 7)
                 (pad-left (opt-ms (size-mb (row-size r)) "-") 6)
                 "  " (row-status r) "\n"))

(define (row-tsv r)
  (string-append (join-with (list (row-program r) (row-level r)
                                  (opt-ms (row-export-ms r) "")
                                  (opt-ms (row-compile-ms r) "")
                                  (opt-ms (row-link-ms r) "")
                                  (opt-ms (row-run-ms r) "")
                                  (opt-ms (row-size r) "")
                                  (row-status r))
                            "\t")
                 "\n"))

;;; One program

;; What every row shares: CORE-DIR, its db, OBJ-DIR, WORK-DIR, the
;; --native libraries, the plugin's path, and the callbacks note!
;; (stderr text), rss! (a max RSS in kB, or #f) and add-totals! (a
;; compile's timing-total phases).
(define-record-type ctx
  (fields core db obj work libs plugin note! rss! add-totals!)
  (sealed #t))

;; One program at one level: its name, its level (an entry of
;; main-levels), its dir WORK-DIR/<lvl>/<P> and its label in notes.
(define-record-type prog
  (fields name level dir label)
  (sealed #t))

;; A row of g with the given times, size and status.
(define (prog-row g ex-ms co-ms li-ms ru-ms size status)
  (make-row (prog-name g) (car (prog-level g)) ex-ms co-ms li-ms ru-ms size status))

;; Is every .vcore of paths in unit main? A file whose header does not
;; read is not.
(define (all-main? paths)
  (for-all (lambda (path)
             (let ([um (vcore-header-names path)])
               (and um (string=? (car um) "main"))))
           paths))

;; The .error files of dir, by name.
(define (error-files dir)
  (if (file-directory? dir)
      (filter (lambda (f) (string=? (path-extension f) "error")) (directory-list dir))
      '()))

;; Exports, compiles, links and runs program p at level. Returns the
;; row.
(define (program-row c p level)
  (let*-values ([(g) (make-prog p level
                                (string-append (ctx-work c) "/" (car level) "/" p)
                                (string-append p " " (car level)))]
                [(t0) (current-time 'time-monotonic)]
                [(st e paths cmd)
                 (export-main! p level (ctx-work c) (ctx-db c) export-secs
                               (ctx-plugin c))])
    (let* ([ex-ms (ms-since t0)]
           [main (string-append (prog-dir g) "/out/main/Main.vcore")]
           [has-main? (string-in? main paths)]
           [errors (error-files (string-append (prog-dir g) "/out/main"))])
      (cond
        [(not (and (= st 0) has-main? (all-main? paths) (null? errors)))
         ((ctx-note! c)
          (string-append (prog-label g) ": export status " (number->string st)
                         (timeout-note st export-secs) ", "
                         (number->string (length paths)) " .vcore"
                         (if has-main? "" ", no out/main/Main.vcore")
                         (if (null? errors)
                             ""
                             (string-append ", " (join-with errors " ")))
                         "\n" cmd "\n" (head-lines e 20)))
         (prog-row g ex-ms #f #f #f #f "export")]
        [else (compile-row c g ex-ms paths main)]))))

;; program-row after the export: the compile.
(define (compile-row c g ex-ms paths main)
  (let* ([out (string-append (prog-dir g) "/obj")]
         [r (run-bin (prog-dir g) compile-secs "vhc-backend"
                     (string-append "compile --timings --out " (sh-quote out)
                                    " --iface-dir " (sh-quote (ctx-obj c))
                                    (words-text " " paths)))]
         [t (totals (timing-lines (bin-run-out r) "timing-total"))]
         [co-ms (fold-left + 0 (map cdr t))])
    ((ctx-rss! c) (bin-run-kb r))
    ((ctx-add-totals! c) t)
    (cond
      [(not (= (bin-run-status r) 0))
       ((ctx-note! c)
        (string-append (prog-label g) ": compile status "
                       (number->string (bin-run-status r))
                       (timeout-note (bin-run-status r) compile-secs) "\n"
                       (head-lines (string-append (bin-run-out r) (bin-run-err r)) 20)))
       (prog-row g ex-ms co-ms #f #f #f "compile")]
      [else (link-row c g ex-ms co-ms out main)])))

;; compile-row after the compile: the stub library, then the link.
;; Both share the link cap: the stubs get up to link-secs - 1, vhc-link
;; what they left (at least 1 s). The link column is the sum.
(define (link-row c g ex-ms co-ms out main)
  (let*-values ([(t0) (current-time 'time-monotonic)]
                [(stub-lib problem)
                 (build-main-stubs! (ctx-core c) (ctx-obj c) (prog-dir g) out
                                    (string-append (prog-dir g) "/cstub/libvhc-main.so")
                                    (ctx-libs c) (stub-cflags (prog-name g))
                                    (- link-secs 1))]
                [(stub-ms) (ms-since t0)])
    (cond
      [problem
       ((ctx-note! c) (string-append (prog-label g) ": " problem "\n"))
       (prog-row g ex-ms co-ms stub-ms #f #f "link")]
      [else
       (let* ([secs (max 1 (- link-secs (quotient (+ stub-ms 999) 1000)))]
              [exe (string-append (prog-dir g) "/" (prog-name g))]
              [libs (if stub-lib (cons stub-lib (ctx-libs c)) (ctx-libs c))]
              [r (run-bin (prog-dir g) secs "vhc-link"
                          (string-append "--obj " (sh-quote out)
                                         " --obj " (sh-quote (ctx-obj c))
                                         (words-text " --native " libs)
                                         " --out " (sh-quote exe) " " (sh-quote main)))]
              [li-ms (+ stub-ms (bin-run-ms r))])
         ((ctx-rss! c) (bin-run-kb r))
         (cond
           [(not (and (= (bin-run-status r) 0) (file-exists? exe)))
            ((ctx-note! c)
             (string-append (prog-label g) ": link status "
                            (number->string (bin-run-status r))
                            (timeout-note (bin-run-status r) secs) "\n"
                            (head-lines (string-append (bin-run-out r) (bin-run-err r))
                                        20)))
            (prog-row g ex-ms co-ms li-ms #f #f "link")]
           [else (run-row c g ex-ms co-ms li-ms exe)]))])))

;; The cc flags of p's stubs: as GHC, -iquote for the dirs of p's
;; modules (the program's dir, and its P/ dir when there is one).
(define (stub-cflags p)
  (let ([own (string-append (program-dir p) "/" p)])
    (cons (string-append "-iquote" (program-dir p))
          (if (file-directory? own) (list (string-append "-iquote" own)) '()))))

;; link-row after the link: the run and the compare.
(define (run-row c g ex-ms co-ms li-ms exe)
  (let ([cwd (string-append (prog-dir g) "/cwd")]
        [out (string-append (prog-dir g) "/run")]
        [size (file-length-of exe)])
    (system (string-append "mkdir -p " (sh-quote cwd) " " (sh-quote out)))
    (let* ([t0 (current-time 'time-monotonic)]
           [st (system (run-command (prog-name g) exe cwd run-secs out))]
           [ru-ms (ms-since t0)]
           [problems (run-problems (prog-name g) st out)]
           [status (cond
                     [(null? problems) "ok"]
                     [(starts-with? (car problems) "stdout differs") "diff"]
                     [else "run"])])
      (unless (null? problems)
        ((ctx-note! c)
         (string-append
          (prog-label g) ": " (join-with problems "; ") (timeout-note st run-secs) "\n"
          (if (string=? status "diff") (stdout-diff g out) "")
          (head-lines (slurp-or-empty (string-append out "/stderr")) 10))))
      (when (and (string=? status "ok") (not (keep?)))
        (delete-file exe))
      (prog-row g ex-ms co-ms li-ms ru-ms size status))))

;; The size of the file at path in bytes.
(define (file-length-of path)
  (let* ([port (open-file-input-port path)]
         [n (file-length port)])
    (close-port port)
    n))

;; The first lines of diff -u between g's .stdout and the run's.
(define (stdout-diff g out)
  (let-values ([(st o e)
                (run-capture-in (prog-dir g)
                                (string-append
                                 "diff -u "
                                 (sh-quote (program-file (prog-name g) "stdout"))
                                 " " (sh-quote (string-append out "/stdout"))))])
    (head-lines o 40)))

;;; The run

;; The number of ok rows.
(define (ok-count rows)
  (length (filter (lambda (r) (string=? (row-status r) "ok")) rows)))

;; Runs every program at each of its levels. Each row goes to stdout, its
;; notes to stderr and its line to programs.tsv as soon as it is done,
;; so a run that is killed keeps what it did.
(define (run core obj work libs plugin)
  (let ([status 0]
        [peak-kb 0]
        [sums zero-totals]
        [tsv (string-append work "/programs.tsv")]
        [w (name-width)])
    (define (note! s)
      (display s (current-error-port))
      (flush-output-port (current-error-port)))
    (let ([c (make-ctx core (string-append core "/../db") obj work libs plugin note!
                       (lambda (kb) (when kb (set! peak-kb (max peak-kb kb))))
                       (lambda (t) (set! sums (add-totals sums t))))])
      (call-with-output-file tsv (lambda (port) (put-string port "")) 'replace)
      (display (header w))
      (flush-output-port (current-output-port))
      ;; fold-left: the rows run in order.
      (let ([rows
             (reverse
              (fold-left
               (lambda (acc level)
                 (fold-left
                  (lambda (acc p)
                    (let ([r (program-row c p level)])
                      (display (row-line r w))
                      (flush-output-port (current-output-port))
                      (call-with-output-file tsv
                        (lambda (port) (put-string port (row-tsv r)))
                        'append)
                      (unless (string=? (row-status r) "ok")
                        (set! status (worst-status status 1)))
                      (cons r acc)))
                  acc
                  (filter (lambda (p) (member level (program-levels p)))
                          (main-programs))))
               '()
               main-levels))])
        (display "\n")
        (display (totals-line "timing-total, programs:" sums))
        (display (string-append
                  "peak RSS "
                  (if (> peak-kb 0) (number->string (quotient peak-kb 1024)) "?")
                  " MB (max of vhc-backend and vhc-link). "
                  (number->string (ok-count rows)) " of " (number->string (length rows))
                  " ok. Rows: " tsv ".\n"))
        (flush-output-port (current-output-port))
        status))))

(define status
  (guard (c [else
             (flush-output-port (current-output-port))
             (say! (if (condition? c) (condition->string c) "internal error"))
             2])
    (let ([args (command-line-arguments)])
      (cond
        [(not (= (length args) 3))
         (say! "usage: trunk-check CORE-DIR OBJ-DIR WORK-DIR")
         2]
        [else
         (let ([core (car args)] [obj (cadr args)] [work (caddr args)]
               [plugin (car (real-paths (list (trunk-plugin))))])
           (let-values ([(libs problem) (setup core obj work plugin)])
             (cond
               [problem (say! problem) 2]
               [else (run core obj work libs plugin)])))]))))

(flush-output-port (current-output-port))
(exit status)
