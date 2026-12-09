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
;;; Overlays: VHC_OVERLAY_DIR/<name>/<M>.hs replaces module M of the
;;; package named name. The hook exports it, and its .vcore is compiled
;;; instead of the store's. See Note [Overlays].
;;;
;;; After the compile, trunk-build makes the package's C library,
;;; OBJ-DIR/<unit>/libvhc-<unit>.so, when the package has C (cbits
;;; sources or .capi.c stubs). It makes the seed OBJ-DIR/libvhcrts.so
;;; first. See Note [C libraries].
;;;
;;; WORK-DIR is wiped first. It must not be CORE-DIR, the store, OBJ-DIR
;;; or a dir above one of them. OBJ-DIR is never wiped. A dir of OBJ-DIR
;;; that is not a unit of the db is removed when it has a stamp from
;;; this checkout. Other such dirs stay, with a note.
;;;
;;; Environment: SCHEME, TIMEOUT (the timeout command, default
;;; "timeout -k 10"), TRUNK_COMPILE_TIMEOUT (secs for one package's
;;; compile, one export or one C library, default 7200),
;;; VHC_OVERLAY_DIR (default overlay; "" for none), VHC_OVERLAY_EXPORT
;;; (the hook, default tools/overlay-export.sh), VHC_PLUGIN (default
;;; build/plugin/libvhc-export.so), CC (for native-lib.sh). GHC goes
;;; through to the hook.
;;;
;;; stdout: the module table, the package table, then the totals.
;;; stderr: notes (compile failures, odd dirs in OBJ-DIR), after the
;;; tables.
;;; WORK-DIR/modules.tsv: unit, module, source (store, overlay), action
;;;   (compiled, reused, skipped), read, lower, codegen, chez, iface ms
;;;   (CPU), status.
;;; WORK-DIR/packages.tsv: unit, id, modules, action, CPU ms (the
;;;   timing-total sum), wall ms, peak RSS MB (empty with no
;;;   /usr/bin/time), native (none, built, reused, failed, removed,
;;;   skipped), status.
;;; WORK-DIR/<unit>.compile.out and .err: a compile's stdout, stderr.
;;; WORK-DIR/<unit>.<M>.export.log: an overlay export's output.
;;; WORK-DIR/<unit>.native.out and .err, seed.native.out and .err,
;;;   <unit>.sources.native.out and .err: native-lib.sh's stdout and
;;;   stderr (lib, seed, sources).
;;; Module status: ok, compile (no .so or .vbi after the compile),
;;; export (the store has <M>.error, no file for a module of the conf,
;;; or the overlay's export failed), skipped.
;;; Package status: ok, export (an export row), compile
;;; (vhc-backend status 1, or a module with no .so or .vbi), native
;;; (native-lib.sh status 1), error (another status, or a bad overlay
;;; export), timeout, killed (a signal before the cap), skipped (a dep
;;; is not ok).
;;; Exit status: 0 all ok, 1 a row not ok, 2 a tool problem (usage, a
;;; bad WORK-DIR, no db, a bad conf or unit name, an unknown dep, a
;;; cycle, no unit dir, a bad overlay dir, vhc-backend or native-lib.sh
;;; status 2, a hook that wrote no good .vcore, a timeout or a kill, an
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
  don't depend on the current plugin (D233). "none" for the others;
- the sha256 of each dep's stamp;
- the sha256 of each .vcore and .error of the unit. An overlay's
  line says overlay and has the sha of the .vcore its export wrote.

The output lines (output-lines) give the size and mtime of each .so,
.vbi and .capi.c. run-check writes the 11 of ghc-internal into the same dir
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

#| Note [Overlays]

VHC_OVERLAY_DIR/<name>/<M>.hs replaces module M of the package named
name (the conf's name:, not its id: no rename at a GHC upgrade). Before
any work: a dir with a .hs must name one package of the db, one with
modules, and the store must have <M>.vcore or <M>.error; else exit 2.
An overlay of a <M>.error module fixes a failed export: its .vcore is
compiled and there is no export row for it. Other files (ghc-options,
README) are not looked at here.

Each run exports every overlay of a package whose deps are ok, with

  BOOT_DIR=… VHC_PLUGIN=… sh HOOK OUTDIR UNIT NAME M SRC DEP-ID…

OUTDIR is WORK-DIR/overlay; the hook must write OUTDIR/<UNIT>/<M>.vcore,
the plugin's layout. Status 1 is an export row (the package is not
compiled, exit 1). Status 0 with no such file, or one whose header
names another unit or module, is a tool problem (exit 2). So is any
other status. Nothing reads a .vcore that sits next to the .hs.

The exported file goes into the compile in place of the store's (the
backend refuses two files of one module) and into the key, with the
plugin's sha. The export runs again on every run, so the key holds what
the hook wrote this time; a hook must write the same bytes for the same
input, or the package compiles each time.
|#

#| Note [C libraries]

After a package compiles (or is reused) and is ok, its C library is
made when it has C: a source that native-lib.sh compiles (its sources
mode lists them: BOOT/pkg/<name>/cbits/*.c minus its skip list), or a
.capi.c stub in OBJ/<unit>. native-lib.sh builds the seed OBJ/libvhcrts.so first,
once per run when stale. Both have a stamp like the package's: a key
(native-key-text, seed-key-text in (tests trunk)) and the output line
of the .so.

The library's key: the seed's sha, native-lib.sh's sha, CC, the rts
include dir, the -I dirs, and the sha of each source, each .h under
cbits/ and the -I dirs, and each .capi.c. A compile deletes the stubs
and writes them again, so the stub content is what counts, not the
files' times. The -I dirs are the conf include-dirs of the package and
of all its deps, rts left out (Cabal does the same). The first include
dir of rts goes to --rts-include. GHC's own headers there are not
hashed.

An old library with new stubs would call the wrong wrapper (K has no
hash, D239). So a package with no C loses its old library and stamp,
and so does a failed build of the library. The package's status is
then native (native-lib.sh exits 1) or error (it exits 2); a failed
native-lib.sh sources run (it lists the cbits sources) also removes
the library and makes the package error, timeout or killed. Its
dependents still compile, since their compile doesn't need the
library. A package that compiled but is not ok gets no library either:
the old one goes (native column removed).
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
;; under CORE-DIR, as in the .vcore headers), that dir, its overlays as
;; (module . .hs path), the -I dirs of its C code and the rts include
;; dir (#f when the db has none).
(define-record-type job
  (fields pkg unit dir overlays includes rts)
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
      [(overlay-dir-problem) => (lambda (problem) (values '() problem))]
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
              (setup-jobs core pkgs
                          (filter (lambda (p) (not (pkg-external? p))) order)))))))

;; The jobs of pkgs, the packages with modules in order. all is the
;; whole db.
(define (setup-jobs core all pkgs)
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
       (let-values ([(ovs problem) (read-overlays (overlay-dir) all core)])
         (if problem
             (values '() problem)
             (values (map (lambda (p)
                            (let ([dir (unit-dir core p)]
                                  [o (assp (lambda (n) (string=? n (pkg-name p))) ovs)])
                              (make-job p (path-last dir) dir (if o (cdr o) '())
                                        (include-closure all p) (rts-include all))))
                          pkgs)
                     #f)))])))

;;; Finding the overlays

;; The overlay dir: VHC_OVERLAY_DIR, else overlay. #f when it is "", or
;; when the default is not there.
(define (overlay-dir)
  (let ([d (getenv "VHC_OVERLAY_DIR")])
    (cond
      [(not d) (and (file-directory? "overlay") "overlay")]
      [(string=? d "") #f]
      [else d])))

;; The problem with VHC_OVERLAY_DIR, or #f.
(define (overlay-dir-problem)
  (let ([d (overlay-dir)])
    (and d (not (file-directory? d))
         (string-append "VHC_OVERLAY_DIR " d " is not a dir"))))

;; The overlay hook: VHC_OVERLAY_EXPORT, else tools/overlay-export.sh.
(define (overlay-hook)
  (or (getenv "VHC_OVERLAY_EXPORT") "tools/overlay-export.sh"))

;; The overlays under root, as (name . ((module . path) ...)), by name
;; and module, and #f; or '() and the problem. root #f: none. A dir
;; with no .hs is left alone.
(define (read-overlays root pkgs core)
  (define (bad dir msg)
    (values '() (string-append "overlay " dir ": " msg)))
  (let loop ([names (if root
                        (list-sort string<?
                                   (filter (lambda (f)
                                             (file-directory? (string-append root "/" f)))
                                           (directory-list root)))
                        '())]
             [acc '()])
    (cond
      [(and (null? names) (pair? acc) (not (file-exists? (overlay-hook))))
       (values '() (string-append "no overlay hook " (overlay-hook)
                                  " (VHC_OVERLAY_EXPORT)"))]
      [(null? names) (values (reverse acc) #f)]
      [else
       (let* ([name (car names)]
              [dir (string-append root "/" name)]
              [ps (filter (lambda (p) (string=? (pkg-name p) name)) pkgs)]
              [mods (names-with-ext dir ".hs")])
         ;; Not in the store: neither a .vcore nor a .error.
         (define (not-in-store? m)
           (let ([base (string-append (unit-dir core (car ps)) "/" m)])
             (not (or (file-exists? (string-append base ".vcore"))
                      (file-exists? (string-append base ".error"))))))
         (cond
           [(null? mods) (loop (cdr names) acc)]
           [(null? ps) (bad dir (string-append "no package named " name " in the db"))]
           [(pair? (cdr ps)) (bad dir (string-append "two packages named " name))]
           [(pkg-external? (car ps))
            (bad dir (string-append "package " name " has no modules"))]
           [(find not-in-store? mods)
            => (lambda (m)
                 (bad dir (string-append m ".hs: the store has no " m ".vcore or "
                                         m ".error in " (unit-dir core (car ps)))))]
           [else
            (loop (cdr names)
                  (cons (cons name (map (lambda (m)
                                          (cons m (string-append dir "/" m ".hs")))
                                        mods))
                        acc))]))])))

;;; Rows

(define-record-type mrow
  (fields unit module source action phases status)
  (sealed #t))

(define-record-type prow
  (fields unit id modules action cpu-ms wall-ms rss-kb native status)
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
                 (pad-left "native" 8) "  status\n"))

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
                 (pad-left (prow-native r) 8)
                 "  " (prow-status r) "\n"))

(define (package-tsv r)
  (string-append (join-with (list (prow-unit r) (prow-id r)
                                  (number->string (prow-modules r)) (prow-action r)
                                  (opt-ms (prow-cpu-ms r) "") (opt-ms (prow-wall-ms r) "")
                                  (opt-ms (rss-mb (prow-rss-kb r)) "") (prow-native r)
                                  (prow-status r))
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

;; What every package of a run shares: OBJ-DIR, WORK-DIR, the store's
;; absolute path (boot), the cap (secs), the common part of the key,
;; the ids of the jobs, the jobs that are ok so far, as (id . job), the
;; plugin's path, the C compiler, and the seed's (action . status), #f
;; until a package needs the seed.
(define-record-type ctx
  (fields obj work boot secs root runtime backend ids (mutable ok) plugin cc
          (mutable seed))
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

;; Is the stamp file the key followed by outputs (not #f)?
(define (stamp-matches? stamp key outputs)
  (and outputs (file-exists? stamp) (string=? (slurp stamp) (string-append key outputs))))

(define (write-stamp! stamp text)
  (call-with-output-file stamp (lambda (port) (put-string port text)) 'replace))

;; Status 0 is ok, 1 is fail1, anything else goes through
;; compile-status (error, timeout, killed). For a hook or native-lib.sh.
(define (step-status st ms secs fail1)
  (cond
    [(= st 0) "ok"]
    [(= st 1) fail1]
    [else (compile-status st ms secs)]))

;;; Where a module comes from

;; What an overlay's export gave: its module, its status (ok, export,
;; error, timeout, killed) and the .vcore it wrote (#f unless ok).
(define-record-type export-result
  (fields module status path)
  (sealed #t))

;; Where module m of j comes from: overlay or store.
(define (module-source j m)
  (if (assp (lambda (k) (string=? k m)) (job-overlays j)) "overlay" "store"))

;; The .vcore of module m of j: the exported one when m is in exported,
;; as (module . path), else the store's.
(define (vcore-path j exported m)
  (let ([x (assp (lambda (k) (string=? k m)) exported)])
    (if x (cdr x) (string-append (job-dir j) "/" m ".vcore"))))

;;; One package's run

;; Builds job j when stale, then its C library when it is ok. When it
;; compiled but is not ok, its old library goes (the stubs are new).
;; note! takes stderr text.
(define (build-job! c j note!)
  (let* ([o (build-job-objects! c j note!)]
         [r (outcome-prow o)])
    (define (with-native native status)
      (make-outcome (make-prow (prow-unit r) (prow-id r) (prow-modules r)
                               (prow-action r) (prow-cpu-ms r) (prow-wall-ms r)
                               (prow-rss-kb r) native status)
                    (outcome-mrows o) (outcome-totals o)))
    (cond
      [(string=? (prow-status r) "ok")
       (let-values ([(native status) (native-step! c j note!)])
         (with-native native status))]
      [(and (string=? (prow-action r) "compiled") (delete-library! c j))
       (with-native "removed" (prow-status r))]
      [else o])))

;; The objects of job j: skipped when a dep is not ok, else the
;; overlays are exported and the package compiles when stale.
(define (build-job-objects! c j note!)
  (let* ([p (job-pkg j)]
         [unit (job-unit j)]
         [ovs (map car (job-overlays j))]
         ;; An overlay may replace a module that the store has as .error.
         [vcores (list-sort string<?
                            (append (names-with-ext (job-dir j) ".vcore")
                                    (filter (lambda (m)
                                              (not (file-exists?
                                                    (string-append (job-dir j) "/" m
                                                                   ".vcore"))))
                                            ovs)))]
         [errors (filter (lambda (m) (not (string-in? m ovs)))
                         (names-with-ext (job-dir j) ".error"))]
         [missing (missing-modules p (append vcores errors))]
         [deps (filter (lambda (d) (string-in? d (ctx-ids c))) (pkg-depends p))])
    (cond
      [(exists (lambda (d) (not (ok-job c d))) deps)
       (note! (string-append unit ": skipped: a dep is not ok\n"))
       (make-outcome
        (make-prow unit (pkg-id p) (+ (length vcores) (length errors) (length missing))
                   "skipped" #f #f #f "skipped" "skipped")
        (sort-rows
         (map (lambda (m) (make-mrow unit m (module-source j m) "skipped" '() "skipped"))
              (append vcores errors missing)))
        #f)]
      [else
       (for-each (lambda (m)
                   (note! (string-append unit ": " m " is in the conf, but the store has"
                                         " no .vcore or .error for it\n")))
                 missing)
       (let ([results (map (lambda (o) (export-overlay! c j note! (car o) (cdr o)))
                           (job-overlays j))])
         (if (for-all (lambda (r) (string=? (export-result-status r) "ok")) results)
             (build-job-key! c j note! vcores errors
                             (map (lambda (d) (job-unit (ok-job c d))) deps)
                             (map (lambda (r) (cons (export-result-module r)
                                                    (export-result-path r)))
                                  results))
             (export-failed j vcores (append errors missing) results)))])))

;;; Overlay export

;; Exports overlay src of module m of j with the hook (Note
;; [Overlays]).
(define (export-overlay! c j note! m src)
  (let* ([p (job-pkg j)]
         [unit (job-unit j)]
         [outdir (car (real-paths (list (string-append (ctx-work c) "/overlay"))))]
         [out (string-append outdir "/" unit "/" m ".vcore")]
         [log (string-append (ctx-work c) "/" unit "." m ".export.log")]
         [t0 (current-time 'time-monotonic)]
         [st (system (string-append
                      "BOOT_DIR=" (sh-quote (ctx-boot c))
                      " VHC_PLUGIN=" (sh-quote (ctx-plugin c)) " "
                      (timeout-command) " " (number->string (ctx-secs c))
                      " sh"
                      (sh-words (list (overlay-hook) outdir unit (pkg-name p) m src))
                      (sh-words (pkg-depends p))
                      " >" (sh-quote log) " 2>&1"))]
         [status (step-status st (ms-since t0) (ctx-secs c) "export")])
    (define (fail! status msg)
      (note! (string-append unit ": overlay " src ": " msg " (" log ")\n"
                            (head-lines (if (file-exists? log) (slurp log) "") 20)))
      (make-export-result m status #f))
    (cond
      [(not (string=? status "ok"))
       (fail! status (string-append "the hook's status is " (number->string st)))]
      [(not (file-exists? out)) (fail! "error" (string-append "the hook wrote no " out))]
      [(not (equal? (vcore-header-names out) (cons unit m)))
       (fail! "error" (string-append "the header of " out " doesn't name unit " unit
                                     " and module " m))]
      [else (make-export-result m "ok" out)])))

;; The outcome of job j when an export failed. results are the
;; exports'; others are the .error and missing modules. Nothing is
;; compiled. The package's status is the first tool problem, else
;; export.
(define (export-failed j vcores others results)
  (let* ([p (job-pkg j)]
         [unit (job-unit j)]
         [bad (filter (lambda (r) (not (string=? (export-result-status r) "ok")))
                      results)]
         [status (cond
                   [(find (lambda (r) (= (status-level (export-result-status r)) 2)) bad)
                    => export-result-status]
                   [else "export"])]
         [rows (append
                (map (lambda (m)
                       (make-mrow unit m (module-source j m) "skipped" '()
                                  (if (exists (lambda (r)
                                                (string=? (export-result-module r) m))
                                              bad)
                                      "export"
                                      "skipped")))
                     vcores)
                (map (lambda (m) (make-mrow unit m "store" "skipped" '() "export"))
                     others))])
    (make-outcome (make-prow unit (pkg-id p) (length rows) "skipped" #f #f #f
                             "skipped" status)
                  (sort-rows rows)
                  #f)))

;;; The compile

;; build-job-objects! once the deps are ok and the overlays exported.
;; dep-units are the deps' units. exported is the overlays' files, as
;; (module . path).
(define (build-job-key! c j note! vcores errors dep-units exported)
  (let* ([obj (ctx-obj c)]
         [unit (job-unit j)]
         [nv (length vcores)]
         [ne (length errors)]
         [nd (length dep-units)]
         [vpaths (map (lambda (m) (vcore-path j exported m)) vcores)]
         ;; The plugin counts only for a package with an overlay.
         [plugin (and (pair? exported) (ctx-plugin c))]
         [plugin-paths (if (and plugin (file-exists? plugin)) (list plugin) '())]
         [shas (sha256-files
                (ctx-work c)
                (append vpaths (job-files j errors ".error")
                        (map (lambda (u) (stamp-path obj u)) dep-units)
                        plugin-paths))]
         [key (key-text
               (make-key-input (ctx-root c) (ctx-runtime c) (ctx-backend c)
                               (cond
                                 [(not plugin) #f]
                                 [(null? plugin-paths) "missing"]
                                 [else (list-ref shas (+ nv ne nd))])
                               (map cons dep-units
                                    (list-head (list-tail shas (+ nv ne)) nd))
                               (map (lambda (m sha) (list m (module-source j m) sha))
                                    vcores (list-head shas nv))
                               (map cons errors (list-head (list-tail shas nv) ne))))]
         [stamp (stamp-path obj unit)]
         [outputs (output-lines obj unit vcores)])
    (if (stamp-matches? stamp key outputs)
        (finish-job! c j vcores errors "reused" #f '())
        (compile-job! c j note! vcores errors key vpaths))))

;; Compiles job j from the .vcore files vpaths: the old outputs go,
;; then one vhc-backend run. The stamp (the key and the output lines)
;; is written when the run exits 0 and every module has its .so and
;; .vbi.
(define (compile-job! c j note! vcores errors key vpaths)
  (let* ([obj (ctx-obj c)]
         [unit (job-unit j)]
         [dir (string-append obj "/" unit)])
    (system (string-append "mkdir -p " (sh-quote dir)))
    (clean-unit-dir! dir)
    (let* ([r (if (null? vcores)
                  (make-compiled 0 "" "" #f #f)
                  (run-compile (ctx-work c) obj unit (ctx-secs c) vpaths))]
           [st (compiled-status r)]
           [outputs (output-lines obj unit vcores)])
      (cond
        [(and (= st 0) outputs)
         (write-stamp! (stamp-path obj unit) (string-append key outputs))]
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
;; the package is ok, it joins the ok jobs of c. Its native column
;; says skipped; build-job! fills it in when the package is ok.
(define (finish-job! c j vcores errors action r timing)
  (let* ([obj (ctx-obj c)]
         [unit (job-unit j)]
         [p (job-pkg j)]
         [vrows (map (lambda (m)
                       (make-mrow unit m (module-source j m) action
                                  (module-phases timing m)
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
                (and r (compiled-ms r)) (and r (compiled-kb r)) "skipped" status)
     (sort-rows (append vrows erows))
     t)))

;; The phases of module m in timing, as (phase . ms); '() when m has
;; no timing line.
(define (module-phases timing m)
  (if (exists (lambda (l) (string=? (timing-module l) m)) timing)
      (map (lambda (ph) (cons ph (phase-ms timing m ph))) table-phases)
      '()))

;;; The C libraries

(define native-script "tools/native-lib.sh")
(define seed-src "vhc/runtime/c/vhcrts.c")

;; The files under dir named like pattern (find -name), sorted. '()
;; when there is no dir.
(define (find-files dir pattern)
  (if (file-directory? dir)
      (let* ([p (process (string-append "find " (sh-quote dir) " -type f -name "
                                        (sh-quote pattern) " | LC_ALL=C sort"))]
             [text (get-string-all (car p))])
        (close-port (car p))
        (close-port (cadr p))
        (if (eof-object? text) '() (split-lines text)))
      '()))

;; Runs native-lib.sh with args (sh text), capped. Its stdout and
;; stderr go to WORK/<name>.native.out and .err. Returns its status
;; (as step-status) and its stderr.
(define (run-native c name args)
  (let ([out (string-append (ctx-work c) "/" name ".native.out")]
        [err (string-append (ctx-work c) "/" name ".native.err")]
        [t0 (current-time 'time-monotonic)])
    (let ([st (system (string-append (timeout-command) " " (number->string (ctx-secs c))
                                     " sh " native-script " " args
                                     " >" (sh-quote out) " 2>" (sh-quote err)))])
      (values (step-status st (ms-since t0) (ctx-secs c) "native") (slurp err)))))

(define (delete-files! files)
  (for-each (lambda (f) (when (file-exists? f) (delete-file f))) files))

;; The seed's status: ok, or why it failed. It is made at most once
;; per run, when the first package needs it.
(define (ensure-seed! c note!)
  (unless (ctx-seed c)
    (ctx-seed-set! c (make-seed! c note!)))
  (cdr (ctx-seed c)))

;; Makes OBJ/libvhcrts.so when its stamp is stale. Returns (action .
;; status): reused or built and ok, or failed and the status.
(define (make-seed! c note!)
  (let* ([obj (ctx-obj c)]
         [stamp (string-append obj "/libvhcrts.stamp")]
         [shas (sha256-files (ctx-work c) (list seed-src native-script))]
         [key (seed-key-text (car shas) (cadr shas) (ctx-cc c))])
    (define (outputs) (file-output-lines obj '("libvhcrts.so")))
    (if (stamp-matches? stamp key (outputs))
        '("reused" . "ok")
        (begin
          (delete-files! (list stamp))
          (let-values ([(status err)
                        (run-native c "seed"
                                    (string-append
                                     "seed -o "
                                     (sh-quote (string-append obj "/libvhcrts.so"))))])
            (cond
              [(and (string=? status "ok") (outputs))
               (write-stamp! stamp (string-append key (outputs)))
               '("built" . "ok")]
              [else
               (note! (string-append "the seed: native-lib.sh failed ("
                                     (ctx-work c) "/seed.native.err)\n"
                                     (head-lines err 20)))
               (cons "failed" (if (string=? status "ok") "error" status))]))))))

;; The paths of j's library and its stamp.
(define (library-files c j)
  (let ([base (string-append (ctx-obj c) "/" (job-unit j) "/libvhc-" (job-unit j))])
    (list (string-append base ".so") (string-append base ".stamp"))))

;; Deletes j's library and its stamp. Was there a library?
(define (delete-library! c j)
  (let ([had? (file-exists? (car (library-files c j)))])
    (delete-files! (library-files c j))
    had?))

;; The cbits sources of the package dir pkg-dir that native-lib.sh
;; compiles, from its sources mode (same skip list), and #f; or '() and
;; the status and stderr of a failed run.
(define (cbits-sources c unit pkg-dir)
  (if (file-directory? pkg-dir)
      (let-values ([(status err) (run-native c (string-append unit ".sources")
                                             (string-append "sources --pkg "
                                                            (sh-quote pkg-dir)))])
        (if (string=? status "ok")
            (values (split-lines (slurp (string-append (ctx-work c) "/" unit
                                                       ".sources.native.out")))
                    #f)
            (values '() (cons status err))))
      (values '() #f)))

;; Makes j's C library when it has C and its stamp is stale (Note [C
;; libraries]). Returns the native column (none, reused, built,
;; failed) and the package's status.
(define (native-step! c j note!)
  (let* ([unit (job-unit j)]
         [udir (string-append (ctx-obj c) "/" unit)]
         [pkg-dir (string-append (ctx-boot c) "/pkg/" (pkg-name (job-pkg j)))]
         [capi (map (lambda (m) (string-append m ".capi.c"))
                    (names-with-ext udir ".capi.c"))])
    (let-values ([(sources failure) (cbits-sources c unit pkg-dir)])
      (cond
        [failure
         (note! (string-append unit ": native-lib.sh sources failed\n"
                               (head-lines (cdr failure) 20)))
         (delete-library! c j)
         (values "failed" (if (string=? (car failure) "native") "error" (car failure)))]
        [(and (null? capi) (null? sources))
         (delete-library! c j)
         (values "none" "ok")]
        [else
         (let ([seed (ensure-seed! c note!)])
           (cond
             [(string=? seed "ok")
              (build-library! c j note! udir (and (pair? sources) pkg-dir) sources
                              capi)]
             [else
              (delete-library! c j)
              (values "failed" seed)]))]))))

;; native-step! once the seed is there. pkg-dir is the --pkg dir or
;; #f, sources the cbits files native-lib.sh compiles, capi the stubs'
;; names in udir.
(define (build-library! c j note! udir pkg-dir sources capi)
  (let* ([unit (job-unit j)]
         [lib (car (library-files c j))]
         [stamp (cadr (library-files c j))]
         [seed (string-append (ctx-obj c) "/libvhcrts.so")]
         [header-dirs (if pkg-dir
                          (cons (string-append pkg-dir "/cbits") (job-includes j))
                          (job-includes j))]
         [headers (apply append (map (lambda (d) (find-files d "*.h")) header-dirs))]
         [capi-paths (map (lambda (f) (string-append udir "/" f)) capi)]
         [shas (sha256-files (ctx-work c)
                             (append (list seed native-script)
                                     sources headers capi-paths))]
         [ns (length sources)]
         [nh (length headers)]
         [rest (cddr shas)]
         [key (native-key-text
               (make-native-input
                (car shas) (cadr shas) (ctx-cc c) (job-rts j) (job-includes j) pkg-dir
                (append (map (lambda (s f) (list "c" s f)) (list-head rest ns) sources)
                        (map (lambda (s f) (list "h" s f))
                             (list-head (list-tail rest ns) nh) headers)
                        (map (lambda (s f) (list "capi" s f))
                             (list-tail rest (+ ns nh)) capi))))])
    (define (outputs) (file-output-lines udir (list (path-last lib))))
    (if (stamp-matches? stamp key (outputs))
        (values "reused" "ok")
        (begin
          (delete-library! c j)
          (let-values ([(status err)
                        (run-native
                         c unit
                         (string-append
                          "lib --seed " (sh-quote seed)
                          (if pkg-dir (string-append " --pkg " (sh-quote pkg-dir)) "")
                          (apply string-append
                                 (map (lambda (d) (string-append " -I " (sh-quote d)))
                                      (job-includes j)))
                          (if (job-rts j)
                              (string-append " --rts-include " (sh-quote (job-rts j)))
                              "")
                          " -o " (sh-quote lib) " --" (sh-words capi-paths)))])
            (cond
              [(and (string=? status "ok") (outputs))
               (write-stamp! stamp (string-append key (outputs)))
               (values "built" "ok")]
              [else
               (note! (string-append unit ": native-lib.sh failed (" (ctx-work c) "/"
                                     unit ".native.err)\n" (head-lines err 20)))
               (values "failed" (if (string=? status "ok") "error" status))]))))))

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

(define (run core obj work jobs)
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
           [plugin (or (getenv "VHC_PLUGIN")
                       (string-append root "/build/plugin/libvhc-export.so"))]
           [cc (let ([s (getenv "CC")]) (if (and s (not (string=? s ""))) s "cc"))]
           [c (make-ctx obj work (car (real-paths (list (string-append core "/.."))))
                        (compile-timeout) root
                        (hash-hex (runtime-fingerprint (load-runtime-exports!)))
                        (map cons (sha256-files work backend-paths) backend-paths)
                        (map (lambda (j) (pkg-id (job-pkg j))) jobs)
                        '() (car (real-paths (list plugin))) cc #f)]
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
      (when (ctx-seed c)
        (display (string-append "seed " obj "/libvhcrts.so: " (car (ctx-seed c)) "\n")))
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
             [else (run (car args) (cadr args) (caddr args) jobs)]))]))))

(flush-output-port (current-output-port))
(exit status)
