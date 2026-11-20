;;; The nofib probe's own test (spike code: not in make test's default
;;; set). Run by hand from the repo root:
;;;   make test TESTS=spikes/bench-select/test.ss
;;; nofib-vars.awk on Makefile snippets, convert.sh on a fake nofib tree
;;; (no GHC), then probe.sh end to end on a read-only fake nofib (a git
;;; repo, with a fake make show) with four tiny GHC builds.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-bench-select")
(define abs-work (string-append (current-directory) "/" work))
(define sel "spikes/bench-select")

;; Runs a setup command. A failure is a failed check, not odd errors later.
(define (setup! cmd)
  (check! (string-append "setup: " cmd) (= 0 (system cmd))))

;; The text of a file, "" if it is not there.
(define (slurp-or-empty path)
  (if (file-exists? path) (slurp path) ""))

;; Writes text to path (no newline added), making its dir first.
(define (put! path text)
  (setup! (string-append "mkdir -p $(dirname " path ")"))
  (call-with-output-file path (lambda (p) (put-string p text)) 'replace))

;; No BENCH_* or PROBE_* from the user.
(define clean-env
  (string-append
   "env -u BENCH_HC -u BENCH_HC_OPTS -u BENCH_RUNS -u BENCH_BUILD_RUNS"
   " -u BENCH_MODE -u BENCH_TIMEOUT -u BENCH_OUT -u BENCH_ROOT -u BENCH_BUILD_DIR"
   " -u BENCH_RUN_PREFIX -u BENCH_JOBS -u GHCRTS -u PROBE_BUILD_TIMEOUT"
   " -u PROBE_RUN_TIMEOUT -u PROBE_MAKE_CHECK -u PROBE_VARS_ONLY -u PROBE_KEEP"))

;; A crash in the read-only part can leave the fake nofib read-only:
;; chmod first, so rm can remove it.
(setup! (string-append "if [ -d " work " ]; then chmod -R u+w " work "; fi"
                       " && rm -rf " work " && mkdir -p " work))

;;; nofib-vars.awk

;; The extractor's output for a Makefile text, as one string.
(define (vars-of name text)
  (let ([mk (string-append work "/vars/" name "/Makefile")])
    (put! mk text)
    (let-values ([(status out err)
                  (run-capture (string-append "awk -v prog=" name " -f " sel
                                              "/nofib-vars.awk " mk))])
      (check-equal! (string-append "vars " name ": status 0") 0 status)
      out)))

(check-equal! "vars: continuation, comment, recipe, rule, unknown"
              (string-append
               "norm_opts\t1 2 3\nslow_opts\t9\nsrc_deps\tcontainers mtl\n"
               "rules\tyes\nunknown\tFOO\n")
              (vars-of "a"
                       (string-append
                        "TOP = ../..\ninclude $(TOP)/mk/boilerplate.mk\n"
                        "-include opts.mk\n"
                        "NORM_OPTS = 1 \\\n   2 \\\n 3 # a comment\n"
                        "# SLOW_OPTS = 7 \\\n  SLOW_OPTS = 8\n"
                        "SLOW_OPTS = 9\n"
                        "SRC_DEPS = containers\nSRC_DEPS += mtl\n"
                        "FOO := x\n"
                        "a.stdout : a.template\n\tNORM_OPTS = bad\n")))

(check-equal! "vars: ?= keeps, := sets, a: in the value"
              "norm_opts\t5 .*:..*\nslow_opts\t6\n"
              (vars-of "b" "NORM_OPTS := 5 .*:..*\nNORM_OPTS ?= 7\nSLOW_OPTS ?= 6\n"))

(check-equal! "vars: PROG_ARGS += appends"
              "prog_args\t+RTS -H1m -RTS\nprog_args_how\tappend\n"
              (vars-of "c" "PROG_ARGS += +RTS -H1m -RTS\n"))

(check-equal! "vars: PROG_ARGS = sets"
              "prog_args\tx y\nprog_args_how\tset\n"
              (vars-of "d" "PROG_ARGS = x\nPROG_ARGS += y\n"))

(check-equal! "vars: runtest opts, module hc opts, conditional"
              (string-append "runtest_opts\t-stdout-binary +RTS -M1m -RTS -x 3\n"
                             "src_hc_opts\t-H80M\nmodule_hc_opts\t-H110m\n"
                             "conditional\tyes\n")
              (vars-of "e" (string-append
                            "EXTRA_RUNTEST_OPTS += -x 3\n"
                            "SRC_RUNTEST_OPTS += -stdout-binary\n"
                            "e_RUNTEST_OPTS = +RTS -M1m -RTS\n"
                            "SRC_HC_OPTS += -H80M\nMain_HC_OPTS = -H110m\n"
                            "ifeq \"$(x)\" \"y\"\nendif\n")))

;;; convert.sh on a fake tree, no GHC

(define conv (string-append work "/conv"))
(put! (string-append conv "/nofib-common/NofibUtils.hs") "module NofibUtils where\n")
(put! (string-append conv "/spectral/grp/Common.hs") "common = 1\n")

;; Makes program dir path (under conv) with these files: a list of
;; (name . text) pairs.
(define (program! path files)
  (for-each (lambda (f) (put! (string-append conv "/" path "/" (car f)) (cdr f)))
            files))

;; Runs convert.sh. Returns status, notes (stdout) and stderr.
(define (convert path dest)
  (run-capture (string-append clean-env " sh " sel "/convert.sh " conv " " path " "
                              work "/out/" dest)))

(define (out-file dest file)
  (slurp-or-empty (string-append work "/out/" dest "/" file)))

(program! "spectral/fb"
          '(("Makefile" . "NORM_OPTS = 1\nSLOW_OPTS = 2\nPROG_ARGS += +RTS -H1m -RTS\n")
            ("Main.hs" . "main = return ()\n")
            ("fb.stdout" . "norm out\n")
            ("fb.slowstdout" . "slow out\n")
            ("fb.faststdout" . "fast out\n")
            ("fb.stderr" . "err\n")
            ("fb.stdin" . "in\n")
            ("fb.slowstdin" . "slow in\n")
            ("fb.faststdin" . "fast in\n")
            ("runtime_files/x" . "data\n")))
(let-values ([(status out err) (convert "spectral/fb" "fb")])
  (check-equal! "fb: status 0" 0 status)
  (check-equal! "fb: notes" "data:runtime_files;rts:-V0 -H1m\n" out)
  (check-equal! "fb: args, no RTS words" "norm 1\nslow 2\n" (out-file "fb" "args"))
  (check-equal! "fb: norm stdout" "norm out\n" (out-file "fb" "expected/norm/stdout"))
  (check-equal! "fb: slow stdout" "slow out\n" (out-file "fb" "expected/slow/stdout"))
  (check-equal! "fb: stderr fallback" "err\n" (out-file "fb" "expected/slow/stderr"))
  (check-equal! "fb: exit" "0\n" (out-file "fb" "expected/norm/exit"))
  (check-equal! "fb: stdin" "in\n" (out-file "fb" "stdin"))
  (check-equal! "fb: stdin.slow" "slow in\n" (out-file "fb" "stdin.slow"))
  (check! "fb: no nofib files, no Makefile"
          (not (or (file-exists? (string-append work "/out/fb/fb.stdout"))
                   (file-exists? (string-append work "/out/fb/fb.faststdin"))
                   (file-exists? (string-append work "/out/fb/Makefile")))))
  (check-equal! "fb: data copied" "data\n" (out-file "fb" "runtime_files/x"))
  (check! "fb: NofibUtils" (file-exists? (string-append work "/out/fb/NofibUtils.hs")))
  (check! "fb: no hc-opts" (not (file-exists? (string-append work "/out/fb/hc-opts"))))
  (check! "fb: SOURCE names the path"
          (contains? (out-file "fb" "SOURCE") "nofib spectral/fb, commit unknown")))

;; No expected file; same stdin in both modes; same args: slow=norm.
;; -x 3 is the exit code.
(program! "spectral/noref"
          '(("Makefile" . "NORM_OPTS = 1\nSLOW_OPTS = 1\nEXTRA_RUNTEST_OPTS = -x 3\n")
            ("Main.lhs" . "> main = return ()\n")
            ("noref.stdin" . "in\n")
            ("noref.slowstdin" . "in\n")))
(let-values ([(status out err) (convert "spectral/noref" "noref")])
  (check-equal! "noref: status 0" 0 status)
  (check-equal! "noref: notes" "rts:-V0;noref;slow=norm\n" out)
  (check-equal! "noref: empty stdout" "" (out-file "noref" "expected/norm/stdout"))
  (check! "noref: stdout file there"
          (file-exists? (string-append work "/out/noref/expected/slow/stdout")))
  (check-equal! "noref: exit 3" "3\n" (out-file "noref" "expected/slow/exit"))
  (check! "noref: no stdin.slow"
          (not (file-exists? (string-append work "/out/noref/stdin.slow")))))

;; #include "../Common.hs", -package, nofib's -H flags dropped.
(program! "spectral/grp/inc"
          (list (cons "Makefile" (string-append "NORM_OPTS = 1\nSLOW_OPTS = 2\n"
                                                "SRC_DEPS = containers mtl\n"
                                                "SRC_HC_OPTS += -H80M\n"))
                (cons "Main.hs" (string-append "{-# LANGUAGE CPP #-}\n"
                                               "#include \"../Common.hs\"\n"
                                               "main = print common\n"))
                (cons "inc.stdout" "1\n")))
(let-values ([(status out err) (convert "spectral/grp/inc" "grp-inc")])
  (check-equal! "inc: status 0" 0 status)
  (check-equal! "inc: notes" "patched:include;rts:-V0\n" out)
  (check-equal! "inc: line rewritten"
                "{-# LANGUAGE CPP #-}\n#include \"Common.hs\"\nmain = print common\n"
                (out-file "grp-inc" "Main.hs"))
  (check-equal! "inc: Common.hs copied" "common = 1\n" (out-file "grp-inc" "Common.hs"))
  (check-equal! "inc: hc-opts" "-package containers -package mtl\n"
                (out-file "grp-inc" "hc-opts"))
  (check-equal! "inc: the source is untouched"
                "{-# LANGUAGE CPP #-}\n#include \"../Common.hs\"\nmain = print common\n"
                (slurp (string-append conv "/spectral/grp/inc/Main.hs"))))

;; boot.sh makes the expected stdout per mode (nofib: bash boot.sh SRC
;; OUT HC MODE), and the slow stdin.
(program! "spectral/gen"
          (list (cons "Makefile" (string-append "NORM_OPTS = 1\nSLOW_OPTS = 2\n"
                                                "gen.stdout : boot.sh\n"
                                                "\tbash boot.sh . . $(HC) $(mode)\n"))
                (cons "Main.hs" "main = return ()\n")
                (cons "boot.sh"
                      (string-append "echo \"gen $4\" > \"$2/gen.stdout\"\n"
                                     "[ $4 = norm ] || echo in > \"$2/gen.stdin\"\n"))))
(let-values ([(status out err) (convert "spectral/gen" "gen")])
  (check-equal! "gen: status 0" 0 status)
  (check-equal! "gen: notes" "generated;rts:-V0\n" out)
  (check-equal! "gen: norm stdout" "gen norm\n" (out-file "gen" "expected/norm/stdout"))
  (check-equal! "gen: slow stdout" "gen slow\n" (out-file "gen" "expected/slow/stdout"))
  (check-equal! "gen: stdin.slow" "in\n" (out-file "gen" "stdin.slow"))
  (check! "gen: no stdin" (not (file-exists? (string-append work "/out/gen/stdin"))))
  (check! "gen: temp dir gone" (not (file-exists? (string-append work "/out/.boot-gen"))))
  (check! "gen: nothing written in the source"
          (not (file-exists? (string-append conv "/spectral/gen/gen.stdout")))))

;; Refusals: no Main, a clashing name, a compressed expected file.
(for-each
 (lambda (c)
   (let ([name (car c)])
     (program! (string-append "spectral/" name)
               (cons (cons "Makefile" "NORM_OPTS = 1\n") (cdr c)))
     (let-values ([(status out err) (convert (string-append "spectral/" name) name)])
       (check-equal! (string-append name ": refused, status 1") 1 status)
       (check! (string-append name ": no dest left")
               (not (file-exists? (string-append work "/out/" name)))))))
 '(("nomain" . (("Lib.hs" . "x = 1\n")))
   ("clash" . (("Main.hs" . "main = return ()\n") ("args" . "x\n")))
   ("zed" . (("Main.hs" . "main = return ()\n") ("zed.stdout.Z" . "x\n")))))

(let-values ([(status out err) (convert "spectral/fb" "fb")])
  (check-equal! "dest exists: status 2" 2 status))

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
