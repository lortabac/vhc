;;; The nofib probe's own test (spike code: not in make test's default
;;; set). Run by hand from the repo root:
;;;   make test TESTS=spikes/bench-select/test.ss
;;; probe.sh end to end on a read-only fake nofib (a git repo, with a
;;; fake make show) with four tiny GHC builds. The extractor and
;;; converter checks are in tests/unit/nofib-convert.ss.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-bench-select")
(define abs-work (string-append (current-directory) "/" work))
(define sel "spikes/bench-select")

;; Runs a setup command. A failure is a failed check, not odd errors later.
(define (setup! cmd)
  (check! (string-append "setup: " cmd) (= 0 (system cmd))))

;; Writes text to path (no newline added), making its dir first.
(define (put! path text)
  (setup! (string-append "mkdir -p $(dirname " path ")"))
  (call-with-output-file path (lambda (p) (put-string p text)) 'replace))

;; No BENCH_* or PROBE_* from the user.
(define clean-env
  (string-append
   bench-clean-env " -u PROBE_BUILD_TIMEOUT -u PROBE_RUN_TIMEOUT -u PROBE_MAKE_CHECK"
   " -u PROBE_VARS_ONLY -u PROBE_KEEP"))

;; A crash in the read-only part can leave the fake nofib read-only:
;; chmod first, so rm can remove it.
(setup! (string-append "if [ -d " work " ]; then chmod -R u+w " work "; fi"
                       " && rm -rf " work " && mkdir -p " work))

;;; probe.sh end to end, on a read-only fake nofib

(define nofib (string-append abs-work "/nofib"))
(define scratch (string-append abs-work "/scratch"))

;; Writes a file of the fake nofib (path is under it).
(define (nofib-file! path text) (put! (string-append nofib "/" path) text))

;; nofib's rules for PROG_ARGS, RUNTEST_OPTS and STDIN_FILE (mk/opts.mk,
;; mk/target.mk), cut down, and its show rule (mk/boilerplate.mk).
(nofib-file! "mk/boilerplate.mk"
             (string-append
              "NOFIB_PROG = $(notdir $(CURDIR))\n"
              "SRC_RUNTEST_OPTS += -ghc-timing +RTS -V0 -RTS\n"
              "RUNTEST_OPTS = $(SRC_RUNTEST_OPTS) $($(NOFIB_PROG)_RUNTEST_OPTS)"
              " $(EXTRA_RUNTEST_OPTS)\n"
              "ifeq \"$(mode)\" \"slow\"\nPROG_ARGS = $(SLOW_OPTS)\n"
              "else\nPROG_ARGS = $(NORM_OPTS)\nendif\n"
              "STDIN_FILE = $(firstword $(wildcard $(NOFIB_PROG).$(mode)stdin)"
              " $(wildcard $(NOFIB_PROG).stdin))\n"
              "show:\n\t@echo '$(VALUE)=\"$($(VALUE))\"'\n"))
(define include1 "include ../../mk/boilerplate.mk\n")
(define include2 "include ../../../mk/boilerplate.mk\n")
(nofib-file! "nofib-common/NofibUtils.hs" "module NofibUtils where\n")
(nofib-file! "real/Makefile" "SUBDIRS =\n")
(nofib-file! "spectral/Makefile" "SUBDIRS = ok needs bad \\\n  odd sub\n")
(define print-args
  "import System.Environment\nmain = getArgs >>= putStrLn . unwords\n")
(nofib-file! "spectral/ok/Makefile"
             (string-append include1 "NORM_OPTS = 3\nSLOW_OPTS = 5\n"))
(nofib-file! "spectral/ok/Main.hs" print-args)
(nofib-file! "spectral/ok/ok.stdout" "3\n")
(nofib-file! "spectral/ok/ok.slowstdout" "5\n")
(nofib-file! "spectral/needs/Makefile" (string-append include1
                                                      "SRC_DEPS = containers random\n"))
(nofib-file! "spectral/needs/Main.hs" print-args)
(nofib-file! "spectral/bad/Makefile"
             (string-append include1 "NORM_OPTS = 3\nSLOW_OPTS = 3\n"))
(nofib-file! "spectral/bad/Main.hs" print-args)
(nofib-file! "spectral/bad/bad.stdout" "4\n")
;; odd: exit 3 in norm, sleeps past the run cap in slow.
(nofib-file! "spectral/odd/Makefile"
             (string-append include1 "NORM_OPTS = exit\nSLOW_OPTS = sleep\n"))
(nofib-file! "spectral/odd/Main.hs"
             (string-append
              "import System.Environment\nimport System.Exit\n"
              "import Control.Concurrent\n"
              "main = do\n  [a] <- getArgs\n"
              "  if a == \"exit\" then exitWith (ExitFailure 3)\n"
              "    else threadDelay 20000000\n"))
(nofib-file! "spectral/sub/Makefile" (string-append include1 "SUBDIRS = X\n"))
(nofib-file! "spectral/sub/X/Makefile"
             (string-append include2 "NORM_OPTS = 7\nSLOW_OPTS = 8\n"))
(nofib-file! "spectral/sub/X/Main.hs" print-args)
(nofib-file! "spectral/sub/X/X.stdout" "7\n")
(nofib-file! "spectral/sub/X/X.slowstdout" "8\n")
;; Not in sub's SUBDIRS, for the vars check only. cond: make skips the
;; ifeq, we don't. nomk: no show rule.
(nofib-file! "spectral/sub/cond/Makefile"
             (string-append include2 "NORM_OPTS = 1\nSLOW_OPTS = 5\n"
                            "ifeq \"a\" \"b\"\nSLOW_OPTS = 9\nendif\n"))
(nofib-file! "spectral/sub/nomk/Makefile" "NORM_OPTS = 1\n")
(nofib-file! "spectral/extra/Makefile" (string-append include1 "SRC_DEPS = random\n"))
(setup! (string-append "cd " nofib " && git init -q && git add -A"
                       " && git -c user.name=t -c user.email=t@t commit -q -m fake"))

;; A listing of the fake nofib with checksums (.git left out: git may
;; touch its index when it reads).
(define (listing)
  (let-values ([(status out err)
                (run-capture (string-append
                              "cd " nofib " && find . -path ./.git -prune -o -print | sort"
                              " && find . -path ./.git -prune -o -type f -print | sort"
                              " | xargs md5sum"))])
    out))

;; Runs probe.sh with small caps, extra env settings and arguments.
(define (probe env args)
  (run-capture (string-append clean-env " GHC=" (ghc-bin)
                              " PROBE_BUILD_TIMEOUT=120 PROBE_RUN_TIMEOUT=3 " env
                              " sh " sel "/probe.sh " args)))

;; The row of path with tag in file, as a list of fields ('() if none).
(define (tagged-row file tag path)
  (let loop ([lines (split-lines (slurp-or-empty file))])
    (cond
      [(null? lines) '()]
      [(starts-with? (car lines) (string-append tag "\t" path "\t"))
       (split-tabs (car lines))]
      [else (loop (cdr lines))])))

;; The P row of path in the probe's TSV.
(define (row-of path)
  (tagged-row (string-append scratch "/probe.tsv") "P" path))

;; Field i (0 is the tag) of path's row, or "none".
(define (field path i)
  (let ([r (row-of path)])
    (if (> (length r) i) (list-ref r i) "none")))

;; The number of lines of the probe's TSV.
(define (tsv-lines)
  (length (split-lines (slurp-or-empty (string-append scratch "/probe.tsv")))))

;; All the probe runs, with the fake nofib read-only. dynamic-wind
;; makes it writable again even after a crash.
(define (probe-checks)
  (define before (listing))
  (let-values ([(status out err) (probe "" (string-append nofib " " scratch))])
    (check-equal! "probe: status 0" 0 status)
    (unless (= 0 status) (printf "probe stderr:\n~a" err))
    (check-equal! "probe: 16 fields" 16 (length (row-of "spectral/ok")))
    (check-equal! "probe: ok built" "y" (field "spectral/ok" 3))
    (check! "probe: ok compile_s" (number? (string->number (field "spectral/ok" 6))))
    (check-equal! "probe: ok norm ok" "ok" (field "spectral/ok" 8))
    (check-equal! "probe: ok slow ok" "ok" (field "spectral/ok" 11))
    (check-equal! "probe: ok pick (too quick)" "-" (field "spectral/ok" 13))
    (check-equal! "probe: ok vars same" "same" (field "spectral/ok" 14))
    (check-equal! "probe: sub/X vars same" "same" (field "spectral/sub/X" 14))
    (check-equal! "probe: needs excluded" "excluded" (field "spectral/needs" 3))
    (check-equal! "probe: needs reason" "needs random" (field "spectral/needs" 4))
    (check-equal! "probe: needs deps" "containers,random" (field "spectral/needs" 5))
    (check! "probe: needs not built"
            (not (file-exists? (string-append scratch "/bench/spectral/needs"))))
    (check-equal! "probe: bad norm_out" "stdout" (field "spectral/bad" 8))
    (check! "probe: bad has a time" (number? (string->number (field "spectral/bad" 7))))
    (check! "probe: bad slow=norm" (contains? (field "spectral/bad" 15) "slow=norm"))
    (check-equal! "probe: bad slow copied" "stdout" (field "spectral/bad" 11))
    (check! "probe: bad diff"
            (contains? (slurp-or-empty (string-append scratch "/logs/bad.norm.diff")) "+3"))
    (check-equal! "probe: odd norm exit 3" "exit 3" (field "spectral/odd" 8))
    (check-equal! "probe: odd slow timeout" "timeout" (field "spectral/odd" 11))
    (check! "probe: odd slow time near the cap"
            (let ([t (string->number (field "spectral/odd" 10))])
              (and (number? t) (>= t 2.5))))
    (check-equal! "probe: sub/X name" "sub-x" (field "spectral/sub/X" 2))
    (check-equal! "probe: sub/X slow ok" "ok" (field "spectral/sub/X" 11))
    (check-equal! "probe: extra found" "not-in-SUBDIRS" (field "spectral/extra" 15))
    (check! "probe: no cond row (not in SUBDIRS)" (null? (row-of "spectral/sub/cond")))
    (check! "probe: I rows"
            (contains? (slurp-or-empty (string-append scratch "/probe.tsv"))
                       "I\thc_opts\t-O1\n"))
    (check! "probe: a git commit"
            (not (contains? (slurp-or-empty (string-append scratch "/probe.tsv"))
                            "I\tnofib_commit\tunknown\n")))
    (check! "probe: obj removed"
            (not (file-exists? (string-append scratch "/build/spectral/ok/obj"))))
    (check! "probe: lock removed" (not (file-exists? (string-append scratch "/.lock")))))

  ;; 8 I rows and 6 P rows (ok needs bad odd sub/X extra), from the first run.
  (let-values ([(status out err) (probe "" (string-append nofib " " scratch))])
    (check-equal! "resume: status 0" 0 status)
    (check-equal! "resume: no new rows" 14 (tsv-lines)))

  (let-values ([(status out err)
                (probe "PROBE_RUN_TIMEOUT=4" (string-append nofib " " scratch))])
    (check-equal! "other settings: status 2" 2 status)
    (check! "other settings: says so" (contains? err "other settings")))

  ;; The lock: a live pid refuses (exec: the pid in the lock is the
  ;; probe's own), a dead one is removed.
  (let-values ([(status out err)
                (run-capture (string-append
                              "mkdir -p " scratch "/.lock && sh -c 'echo $$ > " scratch
                              "/.lock/pid && exec " clean-env " GHC=" (ghc-bin)
                              " PROBE_RUN_TIMEOUT=3 sh " sel "/probe.sh " nofib " " scratch
                              "'"))])
    (check-equal! "live lock: status 2" 2 status)
    (check! "live lock: says so" (contains? err "another probe")))
  (setup! (string-append "echo 999999999 > " scratch "/.lock/pid"))
  (let-values ([(status out err) (probe "" (string-append nofib " " scratch))])
    (check-equal! "stale lock: status 0" 0 status)
    (check! "stale lock: says so" (contains? err "stale lock of pid 999999999"))
    (check-equal! "stale lock: no new rows" 14 (tsv-lines)))

  ;; A process of an old run that still uses SCRATCH/build/. Killed by
  ;; its pid (timeout's: TERM goes on to sleep), never by pkill -f: the
  ;; pattern would match our own shell too.
  (setup! (string-append "timeout 20 sh -c 'sleep 20' " scratch "/build/x"
                         " > /dev/null 2>&1 & echo $! > " scratch "/x.pid"))
  (let-values ([(status out err) (probe "" (string-append nofib " " scratch))])
    (check-equal! "old run: status 2" 2 status)
    (check! "old run: says so" (contains? err "processes of an old run")))
  (setup! (string-append "kill $(cat " scratch "/x.pid)"))

  ;; The vars check alone, on programs that differ from make or have no
  ;; show rule.
  (let ([vs (string-append abs-work "/scratch-v")])
    (let-values ([(status out err)
                  (probe "PROBE_VARS_ONLY=1"
                         (string-append nofib " " vs " spectral/ok spectral/sub/cond"
                                        " spectral/sub/nomk"))])
      (check-equal! "vars only: status 0" 0 status)
      (let ([file (string-append vs "/vars.tsv")])
        (check-equal! "vars only: ok same" '("V" "spectral/ok" "ok" "same")
                      (tagged-row file "V" "spectral/ok"))
        (check-equal! "vars only: cond differs" "differs:PROG_ARGS.slow"
                      (let ([r (tagged-row file "V" "spectral/sub/cond")])
                        (if (= 4 (length r)) (list-ref r 3) "none")))
        (check-equal! "vars only: nomk error" "error:make"
                      (let ([r (tagged-row file "V" "spectral/sub/nomk")])
                        (if (= 4 (length r)) (list-ref r 3) "none")))
        (check! "vars only: no build" (not (file-exists? (string-append vs "/bench")))))))

  ;; Paths that would write into nofib, or are relative.
  (let-values ([(status out err) (probe "" (string-append nofib " " nofib "/scratch"))])
    (check-equal! "scratch in nofib: status 2" 2 status)
    (check! "scratch in nofib: says so" (contains? err "inside NOFIB_DIR")))
  (setup! (string-append "ln -s " nofib "/spectral " abs-work "/link"
                         " && ln -s " nofib " " abs-work "/nlink"))
  (let-values ([(status out err) (probe "" (string-append nofib " " abs-work "/link"))])
    (check-equal! "symlink scratch: status 2" 2 status)
    (check! "symlink scratch: says so" (contains? err "symlink")))
  (let-values ([(status out err)
                (probe "" (string-append nofib " " abs-work "/nlink/inside"))])
    (check-equal! "scratch under a link to nofib: status 2" 2 status)
    (check! "scratch under a link to nofib: says so" (contains? err "inside NOFIB_DIR")))
  (let-values ([(status out err) (probe "" (string-append nofib " " work "/scratch2"))])
    (check-equal! "relative scratch: status 2" 2 status)
    (check! "relative scratch: says so" (contains? err "not an absolute path")))

  (check-equal! "nofib unchanged" before (listing)))

(dynamic-wind
 (lambda () (setup! (string-append "chmod -R a-w " nofib)))
 probe-checks
 (lambda () (system (string-append "chmod -R u+w " nofib))))

;;; A nofib that is not a git tree: its old copy is never reused.

(define plain (string-append abs-work "/plain"))
(for-each (lambda (f) (put! (string-append plain "/" (car f)) (cdr f)))
          '(("mk/boilerplate.mk" . "")
            ("nofib-common/NofibUtils.hs" . "module NofibUtils where\n")
            ("spectral/Makefile" . "SUBDIRS =\n")
            ("real/Makefile" . "SUBDIRS =\n")))
(let ([ps (string-append abs-work "/scratch-plain")])
  (let-values ([(status out err) (probe "" (string-append plain " " ps))])
    (check-equal! "not git, first run: status 0" 0 status))
  (let-values ([(status out err) (probe "" (string-append plain " " ps))])
    (check-equal! "not git, resume: status 2" 2 status)
    (check! "not git, resume: says so" (contains? err "not a git tree"))))
