;;; trunk-build CORE-DIR OBJ-DIR WORK-DIR: compiles every package of
;;; the boot store into OBJ-DIR, deps first. Run it with make
;;; trunk-build, from the repo root (D249, docs/backend.md
;;; "trunk-build").
;;;
;;; The packages, their ids and depends come from CORE-DIR/../db/*.conf.
;;; A package's unit dir is CORE-DIR/<id>, else CORE-DIR/<name>. A
;;; package with no module of its own (rts) has nothing to compile.
;;;
;;; Each other package compiles in one vhc-backend run. The run takes
;;; every .vcore of the unit dir, hidden modules too, and writes to
;;; OBJ-DIR/<unit>. It runs only when the package is stale: see Note
;;; [Package stamp]. The old outputs are deleted first. A package whose
;;; deps are not all ok is skipped.
;;;
;;; WORK-DIR is wiped first. It must not be CORE-DIR, the store, OBJ-DIR
;;; or a dir above one of them. OBJ-DIR is never wiped. A dir of OBJ-DIR
;;; that is not a unit of the db is removed when it has a stamp from
;;; this checkout. Other such dirs stay, with a note.
;;;
;;; Environment: SCHEME, TIMEOUT (the timeout command, default
;;; "timeout -k 10"), TRUNK_COMPILE_TIMEOUT (secs for one package's
;;; compile, default 7200).
;;;
;;; stdout: the module table, the package table, then the totals.
;;; stderr: notes (compile failures, odd dirs in OBJ-DIR), after the
;;; tables.
;;; WORK-DIR/modules.tsv: unit, module, source (store), action
;;;   (compiled, reused, skipped), read, lower, codegen, chez, iface ms
;;;   (CPU), status.
;;; WORK-DIR/packages.tsv: unit, id, modules, action, CPU ms (the
;;;   timing-total sum), wall ms, peak RSS MB (empty with no
;;;   /usr/bin/time), status.
;;; WORK-DIR/<unit>.compile.out and .err: a compile's stdout, stderr.
;;; Module status: ok, compile (no .so or .vbi after the compile),
;;; export (the store has <M>.error, or no file for a module of the
;;; conf), skipped.
;;; Package status: ok, export (an export row), compile
;;; (vhc-backend status 1, or a module with no .so or .vbi), error
;;; (another status), timeout, killed (a signal before the cap),
;;; skipped (a dep is not ok).
;;; Exit status: 0 all ok, 1 a row not ok, 2 a tool problem (usage, a
;;; bad WORK-DIR, no db, a bad conf or unit name, an unknown dep, a
;;; cycle, no unit dir, vhc-backend status 2, a timeout or a kill, an
;;; internal error). 2 wins.
(import (chezscheme)
        (tests unit-util)
        (only (tests run-hs) sh-quote timing-lines timing-module timing-phase timing-ms
              phase-names worst-status timeout-command so-files)
        (tests trunk)
        (only (vhc backend iface) runtime-fingerprint load-runtime-exports! hash-hex)
        (only (vhc cli) tool-say! condition->string))

#| Note [Package stamp]

A package compiles again when OBJ/<unit>/trunk-build.stamp is
missing or is not the key followed by the output lines. The stamp is
written only after a compile with status 0 that gave every module its
.so and .vbi.

The key (key-text in (tests trunk)) holds:
- the repo root: another checkout is another Chez compilation
  instance (D220);
- the runtime hash;
- the sha256 of each .so of the build (build/obj/vhc, build/gen);
- the plugin's sha, only for a package with an overlay. Store files
  don't depend on the current plugin (D233). "none" for now;
- the sha256 of each dep's stamp;
- the sha256 of each .vcore and .error of the unit.

The output lines (output-lines) give the size and mtime of each .so
and .vbi. run-check writes the 11 of ghc-internal into the same dir
by default; if it (or anything else) rewrites one, the lines no longer
match and the package compiles again.

The dep lines chain: a rebuilt ghc-internal writes a new stamp, so
base's key changes and base compiles again. That keeps one store's
objects consistent (§14 item 41). Inputs are content hashes, not
mtimes: a touch of the store doesn't rebuild 500 modules.

The rebuild is per package, never per module, and has no interface
hash: GHC and Cabal decide per module. Good enough while the store is
rebuilt as a whole.
|#

(define (say! msg)
  (tool-say! "trunk-build" msg))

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

;; The cap of one package's compile, in seconds: TRUNK_COMPILE_TIMEOUT,
;; else 7200. #f when it is not a positive integer.
(define (compile-timeout)
  (let* ([s (or (getenv "TRUNK_COMPILE_TIMEOUT") "7200")]
         [n (string->number s)])
    (if (and n (exact? n) (integer? n) (> n 0)) n #f)))

;; The names of the files of dir that end with ext, ext dropped, sorted.
(define (names-with-ext dir ext)
  (list-sort string<?
             (map (lambda (f) (substring f 0 (- (string-length f) (string-length ext))))
                  (filter (lambda (f) (ends-with? f ext)) (directory-list dir)))))

(define (string-in? s xs)
  (if (memp (lambda (x) (string=? x s)) xs) #t #f))

;;; Checks before any work

;; A package to compile: its db entry, its unit (the name of its dir
;; under CORE-DIR, as in the .vcore headers) and that dir.
(define-record-type job
  (fields pkg unit dir)
  (sealed #t))

;; The jobs, in order, and #f; or '() and the problem.
(define (setup core obj work)
  (let ([db (string-append core "/../db")])
    (cond
      [(work-problem core obj work) => (lambda (problem) (values '() problem))]
      [(not (file-directory? core))
       (values '() (string-append "no boot store: no dir " core
                                  "; run make boot-export or pass BOOT_DIR=/abs/path"))]
      [(not (and (file-directory? db)
                 (exists (lambda (f) (ends-with? f ".conf")) (directory-list db))))
       (values '() (string-append "no package db: " db " has no .conf"))]
      [(not (compile-timeout))
       (values '() "TRUNK_COMPILE_TIMEOUT is not a positive integer")]
      [else (setup-db core db)])))

;; The problem with WORK-DIR, or #f. It is wiped, so it must not hold
;; the store or the objects.
(define (work-problem core obj work)
  (let* ([ps (real-paths (list work core (string-append core "/..") obj))]
         [w (car ps)])
    (cond
      [(exists (lambda (p) (path-within? w p)) (cdr ps))
       (string-append "WORK-DIR " work " is or holds CORE-DIR, its parent or OBJ-DIR;"
                      " it would be wiped")]
      [else #f])))

(define (setup-db core db)
  (let ([pkgs (guard (c [else (condition->string c)]) (read-db db))])
    (if (string? pkgs)
        (values '() pkgs)
        (let-values ([(order problem) (package-order pkgs)])
          (if problem
              (values '() problem)
              (setup-jobs core (filter (lambda (p) (not (pkg-external? p))) order)))))))

(define (setup-jobs core pkgs)
  (let ([bad (find (lambda (p) (not (and (unit-name-ok? (pkg-id p))
                                         (unit-name-ok? (pkg-name p)))))
                   pkgs)]
        [missing (find (lambda (p) (not (unit-dir core p))) pkgs)])
    (cond
      [bad
       (values '() (string-append (pkg-conf bad) ": the id or name can't be a unit dir: "
                                  (pkg-id bad) ", " (pkg-name bad)))]
      [missing
       (values '() (string-append (pkg-conf missing) ": no unit dir: neither "
                                  core "/" (pkg-id missing) " nor "
                                  core "/" (pkg-name missing)))]
      [else
       (values (map (lambda (p)
                      (let ([dir (unit-dir core p)])
                        (make-job p (path-last dir) dir)))
                    pkgs)
               #f)])))

;;; Rows

(define-record-type mrow
  (fields unit module source action phases status)
  (sealed #t))

(define-record-type prow
  (fields unit id modules action cpu-ms wall-ms rss-kb status)
  (sealed #t))

;; The phases in the module table.
(define table-phases '("read" "lower" "codegen" "chez" "iface"))

;; The ms of phase for module m in timing lines ("" for the totals).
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

;; The ms of phase in r, or #f when r has no timing.
(define (row-phase-ms r ph)
  (let ([x (assp (lambda (k) (string=? k ph)) (mrow-phases r))])
    (and x (cdr x))))

(define module-header
  (string-append (pad-right "unit" 22) (pad-right "module" 44) (pad-left "action" 9)
                 (pad-left "read" 8) (pad-left "lower" 7) (pad-left "codegen" 8)
                 (pad-left "chez" 7) (pad-left "iface" 6) "  status\n"))

(define (module-line r)
  (call-with-string-output-port
   (lambda (p)
     (put-string p (pad-right (mrow-unit r) 22))
     (put-string p (pad-right (mrow-module r) 44))
     (put-string p (pad-left (mrow-action r) 9))
     (for-each (lambda (ph w)
                 (put-string p (pad-left (opt-ms (row-phase-ms r ph) "-") w)))
               table-phases '(8 7 8 7 6))
     (put-string p (string-append "  " (mrow-status r) "\n")))))

(define (module-tsv r)
  (call-with-string-output-port
   (lambda (p)
     (put-string p (join-with (list (mrow-unit r) (mrow-module r) (mrow-source r)
                                    (mrow-action r))
                              "\t"))
     (for-each (lambda (ph)
                 (put-string p (string-append "\t" (opt-ms (row-phase-ms r ph) ""))))
               table-phases)
     (put-string p (string-append "\t" (mrow-status r) "\n")))))

(define package-header
  (string-append (pad-right "unit" 22) (pad-left "modules" 8) (pad-left "action" 9)
                 (pad-left "cpu ms" 10) (pad-left "wall ms" 10) (pad-left "rss MB" 8)
                 "  status\n"))

;; kB as MB, or #f.
(define (rss-mb kb)
  (and kb (quotient kb 1024)))

(define (package-line r)
  (string-append (pad-right (prow-unit r) 22)
                 (pad-left (number->string (prow-modules r)) 8)
                 (pad-left (prow-action r) 9)
                 (pad-left (opt-ms (prow-cpu-ms r) "-") 10)
                 (pad-left (opt-ms (prow-wall-ms r) "-") 10)
                 (pad-left (opt-ms (rss-mb (prow-rss-kb r)) "-") 8)
                 "  " (prow-status r) "\n"))

(define (package-tsv r)
  (string-append (join-with (list (prow-unit r) (prow-id r)
                                  (number->string (prow-modules r)) (prow-action r)
                                  (opt-ms (prow-cpu-ms r) "") (opt-ms (prow-wall-ms r) "")
                                  (opt-ms (rss-mb (prow-rss-kb r)) "") (prow-status r))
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

;; The tool's status for a package status.
(define (status-level s)
  (cond
    [(string=? s "ok") 0]
    [(string-in? s '("error" "timeout" "killed")) 2]
    [else 1]))

;;; One package

;; What every package of a run shares: the dirs, the cap (secs), the
;; common part of the key, the ids of the jobs, and the jobs that are
;; ok so far, as (id . job).
(define-record-type ctx
  (fields obj work secs root runtime backend ids (mutable ok))
  (sealed #t))

;; The job of id among the ok ones, or #f.
(define (ok-job c id)
  (let ([x (assp (lambda (k) (string=? k id)) (ctx-ok c))])
    (and x (cdr x))))

;; What one vhc-backend compile gave: its exit status, stdout, stderr,
;; wall ms and max RSS in kB (#f with no /usr/bin/time).
(define-record-type compiled
  (fields status out err ms kb)
  (sealed #t))

;; What one package gave: its row, its module rows (by module) and the
;; compile's timing-total phases (#f when it did not compile).
(define-record-type outcome
  (fields prow mrows totals)
  (sealed #t))

;; Does obj/unit hold module m's .so and .vbi?
(define (module-built? obj unit m)
  (let ([base (string-append obj "/" unit "/" m)])
    (and (file-exists? (string-append base ".so"))
         (file-exists? (string-append base ".vbi")))))

;; Deletes the stamps and the backend's outputs in dir: our stamp,
;; run-check.stamp, .so (not the package's libvhc-*.so), .vbi, .capi.c
;; and .tmp. Then a module that fails has no old pair that looks ok, a
;; module gone from the store leaves no stray .vbi (vhc-run's static
;; scan reads them all), and run-check compiles its 11 again.
(define (clean-unit-dir! dir)
  (for-each (lambda (f)
              (when (or (string=? f stamp-file-name)
                        (string=? f "run-check.stamp")
                        (and (ends-with? f ".so") (not (starts-with? f "libvhc-")))
                        (ends-with? f ".vbi") (ends-with? f ".capi.c")
                        (ends-with? f ".tmp"))
                (delete-file (string-append dir "/" f))))
            (directory-list dir)))

;; Runs vhc-backend compile on files into obj, with a cap of secs. Its
;; stdout and stderr go to work/<unit>.compile.out and .err.
(define (run-compile work obj unit secs files)
  (let ([out (string-append work "/" unit ".compile.out")]
        [err (string-append work "/" unit ".compile.err")]
        [rss (string-append work "/" unit ".rss")]
        [t0 (current-time 'time-monotonic)])
    (let ([st (system
               (string-append
                (timeout-command) " " (number->string secs) " " (rss-prefix rss)
                (sh-quote (scheme-bin)) " --script bin/vhc-backend compile --timings"
                " --out " (sh-quote obj) " --iface-dir " (sh-quote obj)
                (apply string-append
                       (map (lambda (f) (string-append " " (sh-quote f))) files))
                " >" (sh-quote out) " 2>" (sh-quote err)))])
      (make-compiled st (slurp out) (slurp err) (ms-since t0) (rss-kb rss)))))

;; The first n lines of text, and a count of the rest.
(define (head-lines text n)
  (let ([ls (split-lines text)])
    (if (<= (length ls) n)
        text
        (string-append (join-with (list-head ls n) "\n")
                       "\n... (" (number->string (- (length ls) n)) " more lines)\n"))))

;; The paths of modules ms in j's unit dir, with extension ext.
(define (job-files j ms ext)
  (map (lambda (m) (string-append (job-dir j) "/" m ext)) ms))

;; The rows sorted by module.
(define (sort-rows rows)
  (list-sort (lambda (a b) (string<? (mrow-module a) (mrow-module b))) rows))

;; Builds job j when stale. note! takes stderr text.
(define (build-job! c j note!)
  (let* ([p (job-pkg j)]
         [unit (job-unit j)]
         [vcores (names-with-ext (job-dir j) ".vcore")]
         [errors (names-with-ext (job-dir j) ".error")]
         [missing (missing-modules p (append vcores errors))]
         [deps (filter (lambda (d) (string-in? d (ctx-ids c))) (pkg-depends p))])
    (cond
      [(exists (lambda (d) (not (ok-job c d))) deps)
       (note! (string-append unit ": skipped: a dep is not ok\n"))
       (make-outcome
        (make-prow unit (pkg-id p) (+ (length vcores) (length errors) (length missing))
                   "skipped" #f #f #f "skipped")
        (sort-rows
         (map (lambda (m) (make-mrow unit m "store" "skipped" '() "skipped"))
              (append vcores errors missing)))
        #f)]
      [else
       (for-each (lambda (m)
                   (note! (string-append unit ": " m " is in the conf, but the store has"
                                         " no .vcore or .error for it\n")))
                 missing)
       (build-job-key! c j note! vcores errors
                       (map (lambda (d) (job-unit (ok-job c d))) deps))])))

;; build-job! once the deps are ok. dep-units are the deps' units.
(define (build-job-key! c j note! vcores errors dep-units)
  (let* ([obj (ctx-obj c)]
         [unit (job-unit j)]
         [nv (length vcores)]
         [ne (length errors)]
         [shas (sha256-files
                (ctx-work c)
                (append (job-files j vcores ".vcore") (job-files j errors ".error")
                        (map (lambda (u) (stamp-path obj u)) dep-units)))]
         [key (key-text (make-key-input (ctx-root c) (ctx-runtime c) (ctx-backend c) #f
                                        (map cons dep-units (list-tail shas (+ nv ne)))
                                        (map cons vcores (list-head shas nv))
                                        (map cons errors
                                             (list-head (list-tail shas nv) ne))))]
         [stamp (stamp-path obj unit)]
         [outputs (output-lines obj unit vcores)])
    (if (and outputs
             (file-exists? stamp)
             (string=? (slurp stamp) (string-append key outputs)))
        (finish-job! c j vcores errors "reused" #f '())
        (compile-job! c j note! vcores errors key))))

;; Compiles job j: the old outputs go, then one vhc-backend run. The
;; stamp (the key and the output lines) is written when the run exits
;; 0 and every module has its .so and .vbi.
(define (compile-job! c j note! vcores errors key)
  (let* ([obj (ctx-obj c)]
         [unit (job-unit j)]
         [dir (string-append obj "/" unit)])
    (system (string-append "mkdir -p " (sh-quote dir)))
    (clean-unit-dir! dir)
    (let* ([r (if (null? vcores)
                  (make-compiled 0 "" "" #f #f)
                  (run-compile (ctx-work c) obj unit (ctx-secs c)
                               (job-files j vcores ".vcore")))]
           [st (compiled-status r)]
           [outputs (output-lines obj unit vcores)])
      (cond
        [(and (= st 0) outputs)
         (call-with-output-file (stamp-path obj unit)
           (lambda (port) (put-string port (string-append key outputs)))
           'replace)]
        [(= st 0)
         (note! (string-append unit ": vhc-backend compile status 0, but a module"
                               " has no .so or .vbi (does its header name another"
                               " unit?)\n"))]
        [else
         (note! (string-append unit ": vhc-backend compile status " (number->string st)
                               " (" (ctx-work c) "/" unit ".compile.out, .err)\n"
                               (head-lines (compiled-err r) 20)))])
      (finish-job! c j vcores errors "compiled" r
                   (timing-lines (compiled-out r) "timing")))))

;; The outcome of job j. action is compiled or reused. r is the
;; compile's result, #f when reused. timing is its timing lines. When
;; the package is ok, it joins the ok jobs of c.
(define (finish-job! c j vcores errors action r timing)
  (let* ([obj (ctx-obj c)]
         [unit (job-unit j)]
         [p (job-pkg j)]
         [vrows (map (lambda (m)
                       (make-mrow unit m "store" action (module-phases timing m)
                                  (if (module-built? obj unit m) "ok" "compile")))
                     vcores)]
         ;; A module of the conf with no file is an export row, as a .error.
         [erows (map (lambda (m) (make-mrow unit m "store" action '() "export"))
                     (append errors (missing-modules p (append vcores errors))))]
         [status (cond
                   [(and r (not (= (compiled-status r) 0)))
                    (compile-status (compiled-status r) (or (compiled-ms r) 0)
                                    (ctx-secs c))]
                   [(exists (lambda (row) (not (string=? (mrow-status row) "ok"))) vrows)
                    "compile"]
                   [(pair? erows) "export"]
                   [else "ok"])]
         [total-lines (if r (timing-lines (compiled-out r) "timing-total") '())]
         [t (and (pair? total-lines) (totals total-lines))])
    (when (string=? status "ok")
      (ctx-ok-set! c (cons (cons (pkg-id p) j) (ctx-ok c))))
    (make-outcome
     (make-prow unit (pkg-id p) (+ (length vrows) (length erows)) action
                (and t (fold-left + 0 (map cdr t)))
                (and r (compiled-ms r)) (and r (compiled-kb r)) status)
     (sort-rows (append vrows erows))
     t)))

;; The phases of module m in timing, as (phase . ms); '() when m has
;; no timing line.
(define (module-phases timing m)
  (if (exists (lambda (l) (string=? (timing-module l) m)) timing)
      (map (lambda (ph) (cons ph (phase-ms timing m ph))) table-phases)
      '()))

;;; The run

;; Removes each dir of obj that is not a unit of the db and has a
;; stamp from this checkout (root): a unit whose id changed. Other
;; dirs stay, with a note. Plain files stay.
(define (clean-obj! obj units root note!)
  (for-each
   (lambda (f)
     (let ([dir (string-append obj "/" f)]
           [stamp (string-append obj "/" f "/" stamp-file-name)])
       (when (and (file-directory? dir) (not (string-in? f units)))
         (cond
           [(and (file-exists? stamp)
                 (contains? (slurp stamp) (string-append "\nroot " root "\n")))
            (system (string-append "rm -rf " (sh-quote dir)))
            (note! (string-append "removed " dir ": not a unit of the db\n"))]
           [(file-exists? stamp)
            (note! (string-append dir ": not a unit of the db, and its "
                                  stamp-file-name " is from another checkout;"
                                  " left as it is\n"))]
           [else
            (note! (string-append dir ": not a unit of the db, and no "
                                  stamp-file-name "; left as it is\n"))]))))
   (list-sort string<? (directory-list obj))))

(define (run obj work jobs)
  (let ([notes '()]        ; stderr text, newest first
        [status 0]
        [peak-kb #f]
        [phase-totals zero-totals]
        [root (current-directory)])
    (define (note! s) (set! notes (cons s notes)))
    (system (string-append "rm -rf " (sh-quote work) " && mkdir -p " (sh-quote work)
                           " " (sh-quote obj)))
    (clean-obj! obj (map job-unit jobs) root note!)
    (let* ([backend-paths (append (so-files "build/obj/vhc") (so-files "build/gen"))]
           [c (make-ctx obj work (compile-timeout) root
                        (hash-hex (runtime-fingerprint (load-runtime-exports!)))
                        (map cons (sha256-files work backend-paths) backend-paths)
                        (map (lambda (j) (pkg-id (job-pkg j))) jobs)
                        '())]
           ;; fold-left: the jobs run in order (map has none).
           [outcomes
            (reverse
             (fold-left
              (lambda (acc j)
                (let* ([o (build-job! c j note!)]
                       [r (outcome-prow o)]
                       [kb (prow-rss-kb r)])
                  (set! status (worst-status status (status-level (prow-status r))))
                  (when kb (set! peak-kb (max (or peak-kb 0) kb)))
                  (when (outcome-totals o)
                    (set! phase-totals (add-totals phase-totals (outcome-totals o))))
                  (cons o acc)))
              '()
              jobs))]
           [prows (map outcome-prow outcomes)]
           [mrows (apply append (map outcome-mrows outcomes))])
      (define (count-action a)
        (length (filter (lambda (r) (string=? (prow-action r) a)) prows)))
      (display module-header)
      (for-each (lambda (r) (display (module-line r))) mrows)
      (display "\n")
      (display package-header)
      (for-each (lambda (r) (display (package-line r))) prows)
      (call-with-output-file (string-append work "/modules.tsv")
        (lambda (p) (for-each (lambda (r) (put-string p (module-tsv r))) mrows))
        'replace)
      (call-with-output-file (string-append work "/packages.tsv")
        (lambda (p) (for-each (lambda (r) (put-string p (package-tsv r))) prows))
        'replace)
      (display "\n")
      (display (string-append
                "packages: " (number->string (count-action "compiled")) " compiled, "
                (number->string (count-action "reused")) " reused, "
                (number->string (count-action "skipped")) " skipped; modules: "
                (number->string (length mrows)) ", "
                (number->string
                 (length (filter (lambda (r) (string=? (mrow-status r) "ok")) mrows)))
                " ok\n"))
      (display (totals-line "timing-total (CPU ms, compiled packages):" phase-totals))
      (display (string-append
                "peak RSS " (if peak-kb (number->string (quotient peak-kb 1024)) "?")
                " MB (max of the compiles). Rows: " work "/modules.tsv, "
                work "/packages.tsv.\n"))
      (flush-output-port (current-output-port))
      (for-each (lambda (s) (display s (current-error-port))) (reverse notes))
      status)))

(define status
  (guard (c [else
             (flush-output-port (current-output-port))
             (say! (if (condition? c) (condition->string c) "internal error"))
             2])
    (let ([args (command-line-arguments)])
      (cond
        [(not (= (length args) 3))
         (say! "usage: trunk-build CORE-DIR OBJ-DIR WORK-DIR (the db is CORE-DIR/../db)")
         2]
        [else
         (let-values ([(jobs problem) (setup (car args) (cadr args) (caddr args))])
           (cond
             [problem (say! problem) 2]
             [else (run (cadr args) (caddr args) jobs)]))]))))

(flush-output-port (current-output-port))
(exit status)
