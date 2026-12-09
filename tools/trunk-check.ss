;;; trunk-check CORE-DIR OBJ-DIR WORK-DIR: runs the programs of
;;; tests/run/main as executables against the boot objects that
;;; trunk-build wrote into OBJ-DIR. Run it with make trunk-check, from
;;; the repo root (D250, docs/backend.md "trunk-check").
;;;
;;; For each level (-O0, then -O1), for each program:
;;; 1. export it with GHC and the plugin against the boot db
;;;    (CORE-DIR/../db, alone) into WORK-DIR/<lvl>/<P>/out;
;;; 2. vhc-backend compile its .vcore into WORK-DIR/<lvl>/<P>/obj, with
;;;    --iface-dir OBJ-DIR;
;;; 3. vhc-link it into WORK-DIR/<lvl>/<P>/<P>, with its obj dir first,
;;;    then OBJ-DIR, and the --native libraries of the db's units
;;;    (native-libs in (tests run-main));
;;; 4. run it as (tests run-main) run-command says, in a fresh
;;;    WORK-DIR/<lvl>/<P>/cwd, and compare stdout, the exit status and
;;;    stderr with the program's files.
;;; The executable of an ok row is deleted, unless TRUNK_CHECK_KEEP is
;;; 1 (each is about 80 MB).
;;;
;;; It does not build OBJ-DIR, it checks it: every package stamp and C
;;; library stamp must be the key trunk-build would compute now
;;; (stamp-problem and native-libs in (tests run-main)). Else exit 2:
;;; run make trunk-build.
;;;
;;; WORK-DIR is wiped after the first checks (usage, WORK-DIR, the db).
;;; It must not be or hold the current dir, CORE-DIR, CORE-DIR/.. or
;;; OBJ-DIR, and must not be inside the store (CORE-DIR/..) or OBJ-DIR.
;;;
;;; Environment: SCHEME, GHC, TIMEOUT (the timeout command, default
;;; "timeout -k 10"), TRUNK_CHECK_KEEP, CC (in the library key). Caps:
;;; an export 120 s, a compile 120 s, a link 60 s, a run 60 s.
;;;
;;; stdout: the table, a row as it is done, then the summed
;;; timing-total phases (CPU ms) and the peak RSS of the vhc-backend
;;; and vhc-link runs (with /usr/bin/time, else ?).
;;; stderr: a row's notes (diffs, stderr samples), as it is done.
;;; WORK-DIR/programs.tsv: program, level, export ms (wall), compile
;;;   ms (CPU, the timing-total sum), link ms (wall), run ms (wall),
;;;   executable size in bytes, status. A line per row, as it is done.
;;; Status: ok, export (GHC failed, not one Main.vcore, a .vcore not in
;;; unit main, or a .error), compile, link, diff (stdout), run (the
;;; exit status or stderr). A timeout is noted as such.
;;; Exit status: 0 all ok, 1 a failed row, 2 a tool problem (usage, a
;;; bad WORK-DIR, no db or a bad one, a missing or stale stamp or C
;;; library, no plugin, no GHC 9.14.1, a problem with the program
;;; files, an internal error). 2 wins.
(import (chezscheme)
        (tests unit-util)
        (only (tests core-util) plugin-so)
        (only (tests run-hs) run-capture-in timing-lines timing-phase timing-ms
              phase-names worst-status timeout-command)
        (only (tests trunk) work-problem vcore-header-names)
        (tests run-main)
        (only (vhc cli) tool-say! condition->string))

(define (say! msg)
  (tool-say! "trunk-check" msg))

;; The caps, in seconds.
(define export-secs 120)
(define compile-secs 120)
(define link-secs 60)
(define run-secs 60)

;; ms with no decimals.
(define (ms-text ms)
  (number->string (exact (round ms))))

;; ms as text, or none-text when ms is #f.
(define (opt-ms ms none-text)
  (if ms (ms-text ms) none-text))

;; Wall ms since t0 (a monotonic time).
(define (ms-since t0)
  (let ([d (time-difference (current-time 'time-monotonic) t0)])
    (+ (* (time-second d) 1000) (quotient (time-nanosecond d) 1000000))))

;; A prefix that records the max RSS (kB) of a command into file, or ""
;; when there is no /usr/bin/time, like tools/run-check.ss.
(define (rss-prefix file)
  (if (file-exists? "/usr/bin/time")
      (string-append "/usr/bin/time -f %M -o " (sh-quote file) " ")
      ""))

;; The max RSS in kB that rss-prefix wrote into file, or 0. GNU time
;; puts a "Command exited ..." line first when the status is not 0.
(define (rss-kb file)
  (let ([ls (if (file-exists? file) (split-lines (slurp file)) '())])
    (if (null? ls) 0 (or (string->number (list-ref ls (- (length ls) 1))) 0))))

;; What one run of a tool of bin/ gave: its exit status, stdout and
;; stderr, wall ms and max RSS in kB.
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
;; wiped once it is known to be safe and the db reads.
(define (setup core obj work)
  (let-values ([(units problem) (trunk-units core)])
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
              [(tools-problem work) => (lambda (p) (values '() p))]
              [else (values libs #f)]))])])))

;; The problem with the plugin, GHC or the programs' files, or #f.
;; GHC must be 9.14.1, the GHC of the boot db.
(define (tools-problem work)
  (let-values ([(st o e) (run-capture-in work (string-append (timeout-command) " 60 "
                                                             (ghc-bin)
                                                             " --numeric-version"))])
    (let ([problems (program-problems)])
      (cond
        [(not (file-exists? plugin-so))
         (string-append "no plugin " plugin-so ": run make plugin")]
        [(not (= st 0)) (string-append "GHC does not run: " (ghc-bin))]
        [(not (string=? o "9.14.1\n"))
         (string-append "GHC " (ghc-bin) " is " (first-line o) ", not 9.14.1")]
        [(pair? problems)
         (string-append "bad files in " main-dir ": " (join-with problems "; "))]
        [else #f]))))

;; The first line of text.
(define (first-line text)
  (let ([ls (split-lines text)])
    (if (null? ls) "" (car ls))))

;;; Rows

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

(define (add-totals a b)
  (map (lambda (x y) (cons (car x) (+ (cdr x) (cdr y)))) a b))

(define zero-totals (map (lambda (ph) (cons ph 0)) phase-names))

(define header
  (string-append (pad-right "program" 14) (pad-left "level" 6) (pad-left "export" 8)
                 (pad-left "compile" 9) (pad-left "link" 7) (pad-left "run" 7)
                 (pad-left "MB" 6) "  status\n"))

;; bytes as whole MB, or #f.
(define (size-mb bytes)
  (and bytes (quotient bytes (* 1024 1024))))

(define (row-line r)
  (string-append (pad-right (row-program r) 14) (pad-left (row-level r) 6)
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

(define (totals-line label t)
  (call-with-string-output-port
   (lambda (p)
     (put-string p label)
     (for-each (lambda (x)
                 (put-string p (string-append " " (car x) " " (ms-text (cdr x)))))
               t)
     (put-string p "\n"))))

;; The first n lines of text, and a count of the rest.
(define (head-lines text n)
  (let ([ls (split-lines text)])
    (if (<= (length ls) n)
        text
        (string-append (join-with (list-head ls n) "\n") "\n... ("
                       (number->string (- (length ls) n)) " more lines)\n"))))

;;; One program

;; What every row shares: CORE-DIR's db, OBJ-DIR, WORK-DIR, the
;; --native libraries, and the callbacks note! (stderr text), rss! (a
;; max RSS in kB) and add-totals! (a compile's timing-total phases).
(define-record-type ctx
  (fields db obj work libs note! rss! add-totals!)
  (sealed #t))

;; One program at one level: its name, its level (an entry of
;; main-levels), its dir WORK-DIR/<lvl>/<P> and its label in notes.
(define-record-type prog
  (fields name level dir label)
  (sealed #t))

;; A row of g with the given times, size and status.
(define (prog-row g ex-ms co-ms li-ms ru-ms size status)
  (make-row (prog-name g) (car (prog-level g)) ex-ms co-ms li-ms ru-ms size status))

;; Is path one of paths?
(define (path-in? path paths)
  (if (memp (lambda (x) (string=? x path)) paths) #t #f))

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
                 (export-main! p level (ctx-work c) (ctx-db c) export-secs)])
    (let* ([ex-ms (ms-since t0)]
           [main (string-append (prog-dir g) "/out/main/Main.vcore")]
           [has-main? (path-in? main paths)]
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

;; compile-row after the compile: the link.
(define (link-row c g ex-ms co-ms out main)
  (let* ([exe (string-append (prog-dir g) "/" (prog-name g))]
         [r (run-bin (prog-dir g) link-secs "vhc-link"
                     (string-append "--obj " (sh-quote out)
                                    " --obj " (sh-quote (ctx-obj c))
                                    (words-text " --native " (ctx-libs c))
                                    " --out " (sh-quote exe) " " (sh-quote main)))])
    ((ctx-rss! c) (bin-run-kb r))
    (cond
      [(not (and (= (bin-run-status r) 0) (file-exists? exe)))
       ((ctx-note! c)
        (string-append (prog-label g) ": link status " (number->string (bin-run-status r))
                       (timeout-note (bin-run-status r) link-secs) "\n"
                       (head-lines (string-append (bin-run-out r) (bin-run-err r)) 20)))
       (prog-row g ex-ms co-ms (bin-run-ms r) #f #f "link")]
      [else (run-row c g ex-ms co-ms (bin-run-ms r) exe)])))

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
                                 (sh-quote (string-append main-dir "/" (prog-name g)
                                                          ".stdout"))
                                 " " (sh-quote (string-append out "/stdout"))))])
    (head-lines o 40)))

;;; The run

;; The number of ok rows.
(define (ok-count rows)
  (length (filter (lambda (r) (string=? (row-status r) "ok")) rows)))

;; Runs every program at every level. Each row goes to stdout, its
;; notes to stderr and its line to programs.tsv as soon as it is done,
;; so a run that is killed keeps what it did.
(define (run core obj work libs)
  (let ([status 0]
        [peak-kb 0]
        [sums zero-totals]
        [tsv (string-append work "/programs.tsv")])
    (define (note! s)
      (display s (current-error-port))
      (flush-output-port (current-error-port)))
    (let ([c (make-ctx (string-append core "/../db") obj work libs note!
                       (lambda (kb) (set! peak-kb (max peak-kb kb)))
                       (lambda (t) (set! sums (add-totals sums t))))])
      (call-with-output-file tsv (lambda (port) (put-string port "")) 'replace)
      (display header)
      (flush-output-port (current-output-port))
      ;; fold-left: the rows run in order.
      (let ([rows
             (reverse
              (fold-left
               (lambda (acc level)
                 (fold-left
                  (lambda (acc p)
                    (let ([r (program-row c p level)])
                      (display (row-line r))
                      (flush-output-port (current-output-port))
                      (call-with-output-file tsv
                        (lambda (port) (put-string port (row-tsv r)))
                        'append)
                      (unless (string=? (row-status r) "ok")
                        (set! status (worst-status status 1)))
                      (cons r acc)))
                  acc
                  (main-programs)))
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
         (let ([core (car args)] [obj (cadr args)] [work (caddr args)])
           (let-values ([(libs problem) (setup core obj work)])
             (cond
               [problem (say! problem) 2]
               [else (run core obj work libs)])))]))))

(flush-output-port (current-output-port))
(exit status)
