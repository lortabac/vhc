;;; run-check CORE-DIR OBJ-DIR WORK-DIR: compiles the 11 primitive
;;; modules from CORE-DIR/ghc-internal into OBJ-DIR/ghc-internal, loads
;;; each, then exports, compiles and runs each program of tests/run/hs
;;; at each level and compares with its .expected. Prints a table. Run
;;; it with make run-check, from the repo root (D220).
;;;
;;; The 11 compile in one vhc-backend run, only when stale: an output
;;; is missing or OBJ-DIR/ghc-internal/run-check.stamp is not the key
;;; ((tests run-hs) stamp-key). The stamp is written after a compile
;;; with status 0. The programs always compile, into WORK-DIR (wiped
;;; first; OBJ-DIR never is).
;;;
;;; Environment: SCHEME, GHC, TIMEOUT (the timeout command, default
;;; "timeout -k 10"). Caps: GHC 300 s, the 11 1200 s, a program's
;;; compile 300 s, a load or run 120 s.
;;;
;;; stdout: the table, then the summed timing-total phases (CPU ms) and
;;; the peak RSS of the vhc-backend and vhc-run runs (with
;;; /usr/bin/time, else ?).
;;; stderr: diffs and stderr samples, after the table.
;;; WORK-DIR/modules.tsv: module, action (compiled or reused), read,
;;;   lower, codegen, chez, iface ms (CPU), load ms (wall), status.
;;; WORK-DIR/programs.tsv: program, level, export, compile (CPU, the
;;;   timing-total sum), run ms (wall), status.
;;; Module status: ok, compile (no .so or .vbi after the compile), load.
;;; Program status: ok, names (a bad -- vhc-run: line), export,
;;; compile, run (status or stderr not the expected), diff (stdout),
;;; skipped (the 11 did not compile).
;;; Exit status: 0 all ok, 1 a failed row, 2 a tool problem (usage, no
;;; boot store, no GHC or plugin, vhc-backend status 2 on the 11, an
;;; internal error). 2 wins.
(import (chezscheme)
        (tests unit-util)
        (only (tests core-util) plugin-so)
        (tests run-hs))

(define (say! msg)
  (display (string-append "run-check: " msg "\n") (current-error-port)))

(define (pad-left s n)
  (if (< (string-length s) n)
      (string-append (make-string (- n (string-length s)) #\space) s)
      s))

(define (pad-right s n)
  (if (< (string-length s) n)
      (string-append s (make-string (- n (string-length s)) #\space))
      s))

(define (condition->string c)
  (call-with-string-output-port (lambda (p) (display-condition c p))))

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

(define (timeout-cmd)
  (or (getenv "TIMEOUT") "timeout -k 10"))

(define (ghc-cmd)
  (or (getenv "GHC") "ghc"))

;; A prefix that records the max RSS (kB) of a command into file, or ""
;; when there is no /usr/bin/time.
(define (rss-prefix file)
  (if (file-exists? "/usr/bin/time")
      (string-append "/usr/bin/time -f %M -o " (sh-quote file) " ")
      ""))

;; The max RSS in kB that rss-prefix wrote into file, or 0. GNU time
;; puts a "Command exited ..." line first when the status is not 0.
(define (rss-kb file)
  (let ([ls (if (file-exists? file) (split-lines (slurp file)) '())])
    (if (null? ls) 0 (or (string->number (list-ref ls (- (length ls) 1))) 0))))

;; Runs a tool of bin/ (vhc-backend, vhc-run) with a cap of secs. Returns
;; the status, stdout, stderr, wall ms and max RSS in kB.
(define (run-bin dir secs bin args)
  (let ([rss (string-append dir "/rss.txt")]
        [t0 (current-time 'time-monotonic)])
    (when (file-exists? rss) (delete-file rss))
    (let-values ([(st o e)
                  (run-capture-in
                   dir
                   (string-append (timeout-cmd) " " (number->string secs) " "
                                  (rss-prefix rss) (sh-quote (scheme-bin))
                                  " --script bin/" bin " " args))])
      (values st o e (ms-since t0) (rss-kb rss)))))

;;; Checks before any work

;; #f when the tools are there, else the problem.
(define (setup-problem core)
  (let ([missing (filter (lambda (m)
                           (not (file-exists?
                                 (string-append core "/ghc-internal/" m ".vcore"))))
                         primitive-modules)])
    (cond
      [(pair? missing)
       (string-append "no boot store: " core "/ghc-internal has no "
                      (car missing) ".vcore; run make boot-export or pass"
                      " BOOT_DIR=/abs/path")]
      [(not (file-exists? plugin-so))
       (string-append "no plugin " plugin-so ": run make plugin")]
      [(not (= 0 (system (string-append (ghc-cmd) " --numeric-version >/dev/null 2>&1"))))
       (string-append "GHC does not run: " (ghc-cmd))]
      [else #f])))

;;; The 11

;; Does obj hold module m's .so and .vbi? After a failed compile a
;; module that did not compile has neither (D217).
(define (module-built? obj m)
  (let ([base (string-append obj "/ghc-internal/" m)])
    (and (file-exists? (string-append base ".so"))
         (file-exists? (string-append base ".vbi")))))

;; One row of the modules table.
(define-record-type mrow
  (fields module action (mutable phases) (mutable load-ms) (mutable status))
  (sealed #t))

;; The ms of phase for module m in timings ("" for the totals).
(define (phase-ms lines m phase)
  (fold-left (lambda (acc l)
               (if (and (string=? (timing-module l) m) (string=? (timing-phase l) phase))
                   (+ acc (timing-ms l))
                   acc))
             0 lines))

;; Totals by phase of timing-total lines, as (phase . ms).
(define (totals lines)
  (map (lambda (ph) (cons ph (phase-ms lines "" ph))) phase-names))

(define (add-totals a b)
  (map (lambda (x y) (cons (car x) (+ (cdr x) (cdr y)))) a b))

(define zero-totals (map (lambda (ph) (cons ph 0)) phase-names))

(define module-header
  (string-append (pad-right "module" 30) (pad-left "action" 9) (pad-left "read" 8)
                 (pad-left "lower" 7) (pad-left "codegen" 8) (pad-left "chez" 7)
                 (pad-left "iface" 6) (pad-left "load" 7) "  status\n"))

;; The phases in the table.
(define table-phases '("read" "lower" "codegen" "chez" "iface"))

;; The ms of phase in row r, or none when the 11 were reused.
(define (row-phase-ms r ph)
  (and (string=? (mrow-action r) "compiled") (cdr (assoc ph (mrow-phases r)))))

(define (module-line r)
  (call-with-string-output-port
   (lambda (p)
     (put-string p (pad-right (mrow-module r) 30))
     (put-string p (pad-left (mrow-action r) 9))
     (for-each (lambda (ph w) (put-string p (pad-left (opt-ms (row-phase-ms r ph) "-") w)))
               table-phases '(8 7 8 7 6))
     (put-string p (pad-left (opt-ms (mrow-load-ms r) "-") 7))
     (put-string p (string-append "  " (mrow-status r) "\n")))))

(define (module-tsv r)
  (call-with-string-output-port
   (lambda (p)
     (put-string p (string-append (mrow-module r) "\t" (mrow-action r)))
     (for-each (lambda (ph)
                 (put-string p (string-append "\t" (opt-ms (row-phase-ms r ph) ""))))
               table-phases)
     (put-string p (string-append "\t" (opt-ms (mrow-load-ms r) "") "\t"
                                  (mrow-status r) "\n")))))

;;; Programs

(define-record-type prow
  (fields program level export-ms compile-ms run-ms status)
  (sealed #t))

(define program-header
  (string-append (pad-right "program" 30) (pad-left "level" 6) (pad-left "export" 8)
                 (pad-left "compile" 9) (pad-left "run" 7) "  status\n"))

(define (program-line r)
  (string-append (pad-right (prow-program r) 30) (pad-left (prow-level r) 6)
                 (pad-left (opt-ms (prow-export-ms r) "-") 8)
                 (pad-left (opt-ms (prow-compile-ms r) "-") 9)
                 (pad-left (opt-ms (prow-run-ms r) "-") 7)
                 "  " (prow-status r) "\n"))

(define (program-tsv r)
  (string-append (prow-program r) "\t" (prow-level r) "\t"
                 (opt-ms (prow-export-ms r) "") "\t"
                 (opt-ms (prow-compile-ms r) "") "\t"
                 (opt-ms (prow-run-ms r) "") "\t"
                 (prow-status r) "\n"))

(define (totals-line label t)
  (call-with-string-output-port
   (lambda (p)
     (put-string p (pad-right label 30))
     (for-each (lambda (x) (put-string p (string-append " " (car x) " " (ms-text (cdr x)))))
               t)
     (put-string p "\n"))))

;; Exports, compiles and runs program p at level, against the 11 in
;; obj. note! takes stderr text, rss! a max RSS in kB, add-totals! the
;; compile's timing-total phases. Returns the row.
(define (program-row p level work obj note! rss! add-totals!)
  (let* ([dir (string-append work "/" (car level))]
         [label (string-append p " " (car level))]
         [names (guard (c [else (note! (string-append label ": bad -- vhc-run: line: "
                                                      (condition->string c) "\n"))
                                #f])
                  (program-names p))])
    (if (not names)
        (make-prow p (car level) #f #f #f "names")
        (program-row-names p level work obj note! rss! add-totals! dir label names))))

;; program-row once the NAMEs are known.
(define (program-row-names p level work obj note! rss! add-totals! dir label names)
  (let*-values ([(t0) (current-time 'time-monotonic)]
                [(st e paths cmd) (export-program! p level work)])
    (let ([ex-ms (ms-since t0)])
      (define (row co ru status) (make-prow p (car level) ex-ms co ru status))
      (cond
        [(not (and (= st 0) (= (length paths) 1)))
         (note! (string-append label ": export status " (number->string st) ", "
                               (number->string (length paths)) " .vcore\n"
                               cmd "\n" e))
         (row #f #f "export")]
        [else
         (let ([vcore (car paths)] [out (string-append dir "/obj")])
           (let-values ([(st o e ms kb)
                         (run-bin dir 300 "vhc-backend"
                                  (string-append "compile --timings --out " (sh-quote out)
                                                 " --iface-dir " (sh-quote obj) " "
                                                 (sh-quote vcore)))])
             (rss! kb)
             (let* ([t (totals (timing-lines o "timing-total"))]
                    [co-ms (fold-left + 0 (map cdr t))])
               (add-totals! t)
               (cond
                 [(not (= st 0))
                  (note! (string-append label ": compile status " (number->string st)
                                        "\n" o e))
                  (row co-ms #f "compile")]
                 [else
                  (let-values ([(st o e ms kb)
                                (run-bin dir 120 "vhc-run"
                                         (string-append
                                          "--obj " (sh-quote out) " --obj " (sh-quote obj)
                                          " --core " (sh-quote vcore) " --"
                                          (apply string-append
                                                 (map (lambda (n)
                                                        (string-append " " (sh-quote n)))
                                                      names))))])
                    (rss! kb)
                    (compare-run p label dir o st e note!
                                 (lambda (status) (row co-ms ms status))))]))))]))))

;; Compares a run's stdout o, status st and stderr e with p's
;; .expected. Gives (row STATUS): ok, diff or run.
(define (compare-run p label dir o st e note! row)
  (let ([expected (string-append run-dir "/" p ".expected")]
        [got (string-append dir "/" p ".stdout")])
    (cond
      [(not (string=? o (slurp expected)))
       (call-with-output-file got (lambda (port) (display o port)) 'replace)
       (let-values ([(s d x)
                     (run-capture-in dir (string-append "diff -u " (sh-quote expected)
                                                        " " (sh-quote got)))])
         (note! (string-append label ": stdout differs\n" d e)))
       (row "diff")]
      [(not (and (= st (expected-status p)) (string=? e "")))
       (note! (string-append label ": run status " (number->string st) " (expected "
                             (number->string (expected-status p)) ")\n" e))
       (row "run")]
      [else (row "ok")])))

;;; The run

(define (run core-root obj work)
  (let ([core (string-append core-root "/ghc-internal")]
        [notes '()]        ; stderr text, newest first
        [status 0]
        [peak-kb 0]
        [module-totals #f]         ; #f: reused
        [program-totals zero-totals])
    (define (note! s) (set! notes (cons s notes)))
    (define (fail! n) (set! status (worst-status status n)))
    (define (rss! kb) (set! peak-kb (max peak-kb kb)))
    (system (string-append "rm -rf " (sh-quote work) " && mkdir -p " (sh-quote work)
                           " " (sh-quote (string-append obj "/ghc-internal"))))
    ;; The 11: compile when stale, then load each.
    (let* ([stale? (modules-stale? core obj)]
           [compiled-ok?
            (cond
              [(not stale?) #t]
              [else
               (let ([stamp (stamp-path obj)])
                 (when (file-exists? stamp) (delete-file stamp)))
               (let-values ([(st o e ms kb)
                             (run-bin work 1200 "vhc-backend"
                                      (string-append
                                       "compile --timings --out " (sh-quote obj)
                                       (apply string-append
                                              (map (lambda (m)
                                                     (string-append
                                                      " " (sh-quote (string-append
                                                                     core "/" m ".vcore"))))
                                                   primitive-modules))))])
                 (rss! kb)
                 (set! module-totals (totals (timing-lines o "timing-total")))
                 (call-with-output-file (string-append work "/modules-compile.out")
                   (lambda (p) (display o p)) 'replace)
                 (unless (string=? e "")
                   (note! (string-append "the 11, compile stderr:\n" e)))
                 (cond
                   [(= st 0) (write-stamp! core obj) #t]
                   [(= st 1) (fail! 1) #f]
                   [else (fail! 2) #f]))])]
           [timing (if stale?
                       (timing-lines (slurp-or-empty
                                      (string-append work "/modules-compile.out"))
                                     "timing")
                       '())]
           [rows
            (map (lambda (m)
                   (make-mrow m (if stale? "compiled" "reused")
                              (map (lambda (ph) (cons ph (phase-ms timing m ph)))
                                   phase-names)
                              #f
                              (if (or compiled-ok? (module-built? obj m)) "ok" "compile")))
                 primitive-modules)])
      (when compiled-ok?
        (for-each
         (lambda (r)
           (let-values ([(st o e ms kb)
                         (run-bin work 120 "vhc-run"
                                  (string-append "--obj " (sh-quote obj) " --core "
                                                 (sh-quote (string-append
                                                            core "/" (mrow-module r)
                                                            ".vcore"))))])
             (rss! kb)
             (mrow-load-ms-set! r ms)
             (unless (and (= st 0) (string=? e ""))
               (mrow-status-set! r "load")
               (fail! 1)
               (note! (string-append (mrow-module r) ": load status "
                                     (number->string st) "\n" e)))))
         rows))
      (display module-header)
      (for-each (lambda (r) (display (module-line r))) rows)
      (call-with-output-file (string-append work "/modules.tsv")
        (lambda (p) (for-each (lambda (r) (put-string p (module-tsv r))) rows))
        'replace)
      ;; The programs, at each level.
      ;; for-each and fold-left: the rows run in order (map has none).
      (let ([prows
             (reverse
              (fold-left
               (lambda (acc level)
                 (system (string-append "mkdir -p "
                                        (sh-quote (string-append work "/" (car level)))))
                 (fold-left
                  (lambda (acc p)
                    (let ([r (if compiled-ok?
                                 (program-row p level work obj note! rss!
                                              (lambda (t)
                                                (set! program-totals
                                                      (add-totals program-totals t))))
                                 (make-prow p (car level) #f #f #f "skipped"))])
                      (unless (string=? (prow-status r) "ok") (fail! 1))
                      (cons r acc)))
                  acc
                  (run-programs)))
               '()
               run-levels))])
        (display "\n")
        (display program-header)
        (for-each (lambda (r) (display (program-line r))) prows)
        (call-with-output-file (string-append work "/programs.tsv")
          (lambda (p) (for-each (lambda (r) (put-string p (program-tsv r))) prows))
          'replace)
        (display "\n")
        (display (if module-totals
                     (totals-line "timing-total, the 11:" module-totals)
                     (string-append (pad-right "timing-total, the 11:" 30)
                                    " reused, not compiled\n")))
        (display (totals-line "timing-total, programs:" program-totals))
        (display (string-append
                  "peak RSS "
                  (if (> peak-kb 0) (number->string (quotient peak-kb 1024)) "?")
                  " MB (max of vhc-backend and vhc-run). Rows: " work "/modules.tsv, "
                  work "/programs.tsv.\n"))
        (flush-output-port (current-output-port))
        (for-each (lambda (s) (display s (current-error-port))) (reverse notes))
        status))))

(define status
  (guard (c [else
             (flush-output-port (current-output-port))
             (say! (if (condition? c) (condition->string c) "internal error"))
             2])
    (let ([args (command-line-arguments)])
      (cond
        [(not (= (length args) 3)) (say! "usage: run-check CORE-DIR OBJ-DIR WORK-DIR") 2]
        [(setup-problem (car args)) => (lambda (problem) (say! problem) 2)]
        [else (run (car args) (cadr args) (caddr args))]))))

(flush-output-port (current-output-port))
(exit status)
