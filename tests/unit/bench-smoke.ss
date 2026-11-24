;;; tools/bench-suite.sh on real programs, in a copy of the smoke group
;;; under build/: bench/smoke/hello and cabal-hello, plus lit (Main.lhs,
;;; hc-opts, odd args) and broken (does not compile). Build, run, modes,
;;; wrong expected/, BENCH_RUN_PREFIX, timeout, group files, record,
;;; BENCH_JOBS, a cabal project, the RS and BS rows and the CPU I rows,
;;; compile-only programs (bench/smoke/compile-only and a gen.sh one).
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-bench-smoke")
(define out-dir (string-append work "/out"))
(define hello (string-append work "/root/smoke/hello"))
(define lit (string-append work "/root/smoke/lit"))
(define broken (string-append work "/root/smoke/broken"))
(define original "bench/smoke/hello")
(define cabal-hello (string-append work "/root/smoke/cabal-hello"))

(define base-env
  (string-append
   "BENCH_ROOT=" work "/root BENCH_BUILD_DIR=" work "/build"
   " BENCH_OUT=" out-dir " BENCH_BUILD_RUNS=1 BENCH_RUNS=1 BENCH_TIMEOUT=120"
   " BENCH_HC=" (ghc-bin) " GHC=" (ghc-bin)
   " BENCH_CABAL_DIR=" (current-directory) "/" work "/cabal"))

;; Runs a setup command. A failure is a failed check, not odd errors later.
(define (setup! cmd)
  (check! (string-append "setup: " cmd) (= 0 (system cmd))))

;; Runs the script with extra env settings (a string) and arguments.
;; Later settings win, so env can override base-env.
(define (bench-suite env args)
  (run-capture
   (string-append bench-clean-env " " base-env " " env " sh tools/bench-suite.sh " args)))

;; The number in field i of fields. -1 if it is not a number, so the
;; checks on it fail.
(define (field-number fields i)
  (or (string->number (list-ref fields i)) -1))

;; Puts back hello's expected/ from bench/.
(define (restore-expected!)
  (setup! (string-append "rm -rf " hello "/expected && cp -R " original "/expected "
                         hello)))

;; Do both files exist with the same text?
(define (same-file? a b)
  (and (file-exists? a) (file-exists? b) (string=? (slurp a) (slurp b))))

;; Writes text to path (no newline added).
(define (write-file! path text)
  (call-with-output-file path (lambda (p) (put-string p text)) 'replace))

(define group-file (string-append out-dir "/smoke.tsv"))
(define hello-file (string-append out-dir "/smoke/hello.norm.tsv"))
(define lit-file (string-append out-dir "/smoke/lit.norm.tsv"))

(setup! (string-append "rm -rf " work " && mkdir -p " lit " " broken " " work "/bin"
                       " && cp -R " original " bench/smoke/cabal-hello " work
                       "/root/smoke/"))

;; lit: prints its args, one per line, then foo if hc-opts reached GHC.
(write-file! (string-append lit "/Main.lhs")
             (string-append
              "Prints its args, then foo if FOO is set.\n\n"
              "> module Main (main) where\n"
              "> import System.Environment (getArgs)\n"
              "> main :: IO ()\n"
              "> main = do\n"
              ">   args <- getArgs\n"
              ">   mapM_ putStrLn args\n"
              "#ifdef FOO\n"
              ">   putStrLn \"foo\"\n"
              "#endif\n"))
(write-file! (string-append lit "/hc-opts") "-cpp\n  -DFOO\n")
(write-file! (string-append lit "/args") "norm -n -e a\\cb\n")
(write-file! (string-append lit "/SOURCE") "test\n")
(write-file! (string-append broken "/Main.hs") "main = notInScope\n")
(write-file! (string-append broken "/SOURCE") "test\n")
;; A wrapper of GHC, run by a relative path.
(write-file! (string-append work "/bin/ghc")
             (string-append "#!/bin/sh\nexec " (ghc-bin) " \"$@\"\n"))
(setup! (string-append "chmod +x " work "/bin/ghc"))

;;; Build: the runner sets its own locale and drops GHCRTS

(define compile-s
  (let-values ([(status out err)
                (bench-suite "LC_ALL=C GHCRTS=-M1m" "build smoke hello")])
    (check-equal! "build: status 0" 0 status)
    (unless (= 0 status) (printf "build stderr:\n~a" err))
    (let* ([lines (split-lines out)]
           [fields (if (= 1 (length lines)) (split-tabs (car lines)) '())])
      (check-equal! "build: one B row" 12 (length fields))
      (when (= 12 (length fields))
        (check-equal! "build: B smoke hello" '("B" "smoke" "hello") (list-head fields 3))
        (check! "build: compile_s > 0" (> (field-number fields 3) 0))
        (check! "build: cpu and rss are numbers"
                (and (>= (field-number fields 4) 0) (> (field-number fields 5) 0)))
        (check-equal! "build: no noop_s, plan_s, compile_jn_s, hc_s, cabal_s, probe_s"
                      '("-" "-" "-" "-" "-" "-")
                      (list-tail fields 6)))
      (check! "build: the executable"
              (file-exists? (string-append work "/build/smoke/hello/hello")))
      (if (= 12 (length fields)) (list-ref fields 3) "none"))))

;;; Run, in the measured mode (norm, the first args line)

(let-values ([(status out err) (bench-suite "LC_ALL=C GHCRTS=-M1m" "run smoke hello")])
  (check-equal! "run: status 0" 0 status)
  (unless (= 0 status) (printf "run stderr:\n~a" err))
  (check! "run: ok" (contains? err "smoke/hello: ok"))
  (let* ([lines (split-lines out)]
         [fields (if (= 1 (length lines)) (split-tabs (car lines)) '())])
    (check-equal! "run: one R row" 9 (length fields))
    (when (= 9 (length fields))
      (check-equal! "run: R smoke hello norm" '("R" "smoke" "hello" "norm")
                    (list-head fields 4))
      (check-equal! "run: compile_s of the build" compile-s (list-ref fields 4))
      (let ([run (field-number fields 5)] [init (field-number fields 6)]
            [minus (field-number fields 7)] [rss (field-number fields 8)])
        (check! "run: 0 <= run_minus_init_s <= run_s" (and (<= 0 minus) (<= minus run)))
        (check! "run: init_s >= 0" (>= init 0))
        (check! "run: rss_kb > 0" (> rss 0))))
    (check! "run: group file has the R row"
            (and (= 1 (length lines))
                 (contains? (slurp-or-empty group-file) (car lines))))
    (check! "run: program file" (file-exists? hello-file))))

;;; The single samples: RS rows (i 0 is the warm-up), the BS row, the
;;; CPU rows

;; The first line of a command's stdout, "" if none.
(define (first-line cmd)
  (let-values ([(status out err) (run-capture cmd)])
    (if (string=? out "") "" (car (split-lines out)))))

;; The median of an odd count of numbers.
(define (median-odd xs)
  (list-ref (list-sort < xs) (quotient (length xs) 2)))

;; Are a and b within the 3 decimals of a row?
(define (close? a b)
  (< (abs (- a b)) 0.0006))

;; This process's Cpus_allowed_list, as the runner reads it.
(define my-affinity
  (let ([a (first-line "sed -n 's/^Cpus_allowed_list:[[:space:]]*//p' /proc/self/status")])
    (if (string=? a "") "unknown" a)))

;; Three counted runs (odd: R's rss_kb is one of them; with the warm-up
;; in, it would often differ).
(let-values ([(status out err) (bench-suite "BENCH_RUNS=3" "run smoke hello")])
  (check-equal! "samples: status 0" 0 status)
  (let* ([tsv (slurp-or-empty hello-file)]
         [rs (tagged tsv "RS")]
         [r (tagged tsv "R")]
         [b (tagged tsv "B")]
         [bs (tagged tsv "BS")]
         [ncpu (first-line "nproc --all || getconf _NPROCESSORS_CONF")])
    (check-equal! "samples: four RS rows" 4 (length rs))
    (check! "samples: RS has 8 fields" (for-all (lambda (f) (= 8 (length f))) rs))
    (check-equal! "samples: RS group, prog, mode, i"
                  '(("RS" "smoke" "hello" "norm" "0") ("RS" "smoke" "hello" "norm" "1")
                    ("RS" "smoke" "hello" "norm" "2") ("RS" "smoke" "hello" "norm" "3"))
                  (map (lambda (f) (list-head f 5)) rs))
    (check-equal! "samples: one BS row, i 1" '(("BS" "smoke" "hello" "1"))
                  (map (lambda (f) (list-head f 4)) bs))
    ;; R is the median of RS i 1 to 3 (the warm-up i 0 left out).
    (when (and (= 1 (length r)) (= 4 (length rs))
               (for-all (lambda (f) (= 8 (length f))) rs))
      (let ([counted (cdr rs)])
        (check! "samples: run_s is the median of RS i 1-3"
                (close? (field-number (car r) 5)
                        (median-odd (map (lambda (f) (field-number f 5)) counted))))
        (check-equal! "samples: rss_kb is the median of RS i 1-3"
                      (median-odd (map (lambda (f) (field-number f 7)) counted))
                      (field-number (car r) 8))))
    ;; One build round: B is that BS row.
    (when (and (= 1 (length b)) (= 1 (length bs)) (= 14 (length (car bs))))
      (let ([b (car b)] [bs (car bs)])
        (check! "samples: compile_s is BS wall"
                (close? (field-number b 3) (field-number bs 4)))
        (check! "samples: compile_cpu_s is BS user + sys"
                (close? (field-number b 4) (+ (field-number bs 5) (field-number bs 6))))
        (check-equal! "samples: compile_rss_kb is BS rss"
                      (field-number bs 7) (field-number b 5))
        (check! "samples: compile_jn_s is BS jn"
                (if (string=? (list-ref bs 10) "-")
                    (string=? (list-ref b 8) "-")
                    (close? (field-number b 8) (field-number bs 10))))))
    (check! "samples: I cpus_all"
            (contains? tsv (string-append "\tcpus_all\t"
                                          (if (string=? ncpu "") "unknown" ncpu) "\n")))
    (check! "samples: I run_affinity"
            (contains? tsv (string-append "\thello\trun_affinity\t" my-affinity "\n")))
    (check! "samples: I host as before"
            (contains? tsv (string-append "\thost\t" (first-line "uname -m") ", "
                                          (first-line "nproc") " cpus\n")))
    (check! "samples: the group file has the RS rows"
            (and (= 4 (length rs))
                 (contains? (slurp-or-empty group-file)
                            (string-append (join-with (cadddr rs) "\t") "\n"))))))

;;; A forced mode

(let-values ([(status out err) (bench-suite "BENCH_MODE=slow" "run smoke hello")])
  (check-equal! "slow: status 0" 0 status)
  (check! "slow: R row" (starts-with? out "R\tsmoke\thello\tslow\t"))
  (check! "slow: own group file"
          (contains? (slurp-or-empty (string-append out-dir "/smoke.slow.tsv"))
                     "R\tsmoke\thello\tslow\t"))
  (check! "slow: not in smoke.tsv" (not (contains? (slurp-or-empty group-file) "slow"))))

;;; Wrong expected/

(setup! (string-append "echo extra >> " hello "/expected/norm/stdout"))
(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check-equal! "wrong stdout: status 1" 1 status)
  (check! "wrong stdout: a diff" (and (contains? err "+++") (contains? err "---")))
  (check! "wrong stdout: says so" (contains? err "stdout differs"))
  (check-equal! "wrong stdout: no row" "" out)
  (check! "wrong stdout: program file removed" (not (file-exists? hello-file)))
  (check! "wrong stdout: no row in the group file"
          (not (contains? (slurp-or-empty group-file) "R\tsmoke\thello\t")))
  (check! "wrong stdout: no empty group file" (not (file-exists? group-file))))
(restore-expected!)

(setup! (string-append "echo 3 > " hello "/expected/norm/exit"))
(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check-equal! "wrong exit: status 1" 1 status)
  (check! "wrong exit: says exit" (contains? err "exit: expected 3, got 0")))
(restore-expected!)

(setup! (string-append "echo x > " hello "/expected/norm/stderr"))
(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check-equal! "wrong stderr: status 1" 1 status)
  (check! "wrong stderr: says so" (contains? err "stderr differs")))
(restore-expected!)

;; The prefix writes to stderr; there is no expected/norm/stderr.
(write-file! (string-append work "/err.sh") "echo oops >&2; exec \"$@\"\n")
(let-values ([(status out err)
              (bench-suite (string-append "BENCH_RUN_PREFIX='sh " work "/err.sh'")
                           "run smoke hello")])
  (check-equal! "unexpected stderr: status 1" 1 status)
  (check! "unexpected stderr: says so" (contains? err "stderr is not empty")))

;;; BENCH_RUN_PREFIX

(let-values ([(status out err) (bench-suite "BENCH_RUN_PREFIX=env" "run smoke hello")])
  (check-equal! "prefix: status 0" 0 status)
  (check! "prefix: an R row" (starts-with? out "R\tsmoke\thello\tnorm\t"))
  (check! "prefix: the I row"
          (contains? (slurp-or-empty hello-file) "I\tsmoke\thello\trun_prefix\tenv\n")))

;; True if the process in file is dead or a zombie (state Z in
;; /proc/PID/stat). In the CI job container PID 1 does not reap, so a
;; killed orphan stays a zombie and kill -0 still works on it.
(define (gone? file)
  (= 0 (system (string-append
                "s=$(sed 's/.*) //' /proc/$(cat " file ")/stat 2>/dev/null);"
                " case \"$s\" in Z*|'') exit 0;; *) exit 1;; esac"))))

;;; Timeout: the prefix ignores TERM and sleeps 30 s, the cap is 1 s.
;;; The KILL after the -k grace must reach it.

(define pid-file (string-append (current-directory) "/" work "/stub.pid"))
(write-file! (string-append work "/stub.sh")
             (string-append "echo $$ > " pid-file
                            "; trap '' TERM; sleep 30; exec \"$@\"\n"))
(let ([start (time-second (current-time))])
  (let-values ([(status out err)
                (bench-suite (string-append "BENCH_TIMEOUT=1"
                                            " BENCH_TIMEOUT_CMD='timeout -k 1'"
                                            " BENCH_RUN_PREFIX='sh " (current-directory)
                                            "/" work "/stub.sh'")
                             "run smoke hello")])
    (check-equal! "timeout: status 1" 1 status)
    (check! "timeout: says timed out" (contains? err "timed out"))
    (check! "timeout: quick" (< (- (time-second (current-time)) start) 15))
    (check! "timeout: the program is gone"
            (and (file-exists? pid-file) (gone? pid-file)))))

;; The helper itself: a zombie (parent never waits) counts as gone, a
;; live process does not. The child exits 0.3 s after the exec, so it
;; is a zombie for sure when we look.
(let ([zombie-file (string-append work "/zombie.pid")]
      [live-file (string-append work "/live.pid")])
  (system (string-append "(sh -c 'sleep 0.3 & echo $! > " zombie-file
                         "; echo $$ > " live-file "; exec sleep 5'"
                         " >/dev/null 2>&1 &) ; sleep 1"))
  (check! "gone?: the child is a zombie"
          (= 0 (system (string-append "sed 's/.*) //' /proc/$(cat " zombie-file
                                      ")/stat | grep -q '^Z'"))))
  (check! "gone?: a zombie is gone" (gone? zombie-file))
  (check! "gone?: a live process is not gone" (not (gone? live-file))))

;;; Program lit: a relative BENCH_HC, then the stamp check

(let-values ([(status out err)
              (bench-suite (string-append "BENCH_HC=" work "/bin/ghc")
                           "build smoke lit")])
  (check-equal! "relative BENCH_HC: status 0" 0 status)
  (unless (= 0 status) (printf "lit build stderr:\n~a" err))
  (check! "relative BENCH_HC: stamp has an absolute path"
          (contains? (slurp-or-empty (string-append work "/build/smoke/lit/build.tsv"))
                     (string-append "\thc\t" (current-directory) "/" work "/bin/ghc\n"))))

(let-values ([(status out err) (bench-suite "" "run smoke lit")])
  (check-equal! "other hc: status 1" 1 status)
  (check! "other hc: says built with" (contains? err "built with")))

;;; Program lit: Main.lhs, hc-opts, args that echo would eat

(let-values ([(status out err) (bench-suite "" "build smoke lit")])
  (check-equal! "lit build: status 0" 0 status)
  (check! "lit build: prog_hc_opts"
          (contains? (slurp-or-empty (string-append work "/build/smoke/lit/build.tsv"))
                     "\tprog_hc_opts\t-cpp -DFOO\n")))

(let-values ([(status out err) (bench-suite "" "run smoke lit")])
  (check-equal! "lit, no expected/: status 1" 1 status)
  (check! "lit, no expected/: says so" (contains? err "no expected/norm/")))

(let-values ([(status out err) (bench-suite "" "record smoke lit")])
  (check-equal! "lit record: status 0" 0 status)
  (check-equal! "lit record: args and FOO reach the program" "-n\n-e\na\\cb\nfoo\n"
                (slurp-or-empty (string-append lit "/expected/norm/stdout"))))

(let-values ([(status out err) (bench-suite "" "run smoke lit")])
  (check-equal! "lit run: status 0" 0 status)
  (check! "lit run: I args"
          (contains? (slurp-or-empty lit-file) "\targs\t-n -e a\\cb\n")))

(let-values ([(status out err) (bench-suite "BENCH_MODE=slow" "run smoke lit")])
  (check-equal! "lit slow: status 1" 1 status)
  (check! "lit slow: no args line" (contains? err "want one 'slow' line")))

;;; Group files

;; A PROGS= run keeps the other programs' rows.
(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check-equal! "PROGS run: status 0" 0 status)
  (check! "PROGS run: both rows"
          (let ([text (slurp-or-empty group-file)])
            (and (contains? text "R\tsmoke\thello\t")
                 (contains? text "R\tsmoke\tlit\t")))))

;; A program file with other hc_opts is left out, and named.
(setup! (string-append "sed -i 's/\thc_opts\t-O1$/\thc_opts\t-O0/' " lit-file))
(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check-equal! "other hc_opts: status 0" 0 status)
  (check! "other hc_opts: warns"
          (contains? err "lit.norm.tsv: another hc, hc_version or hc_opts"))
  (check! "other hc_opts: not in the group file"
          (not (contains? (slurp-or-empty group-file) "R\tsmoke\tlit\t"))))

;; The same with another hc.
(setup! (string-append "sed -i 's/\thc_opts\t-O0$/\thc_opts\t-O1/;"
                       " s/\thc\t\\(.*\\)$/\thc\t\\1-other/' " lit-file))
(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check! "other hc: warns"
          (contains? err "lit.norm.tsv: another hc, hc_version or hc_opts"))
  (check! "other hc: not in the group file"
          (not (contains? (slurp-or-empty group-file) "R\tsmoke\tlit\t"))))

;; The same with another hc_version.
(setup! (string-append "sed -i 's/-other$//;"
                       " s/\thc_version\t\\(.*\\)$/\thc_version\t\\1-other/' " lit-file))
(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check! "other hc_version: warns"
          (contains? err "lit.norm.tsv: another hc, hc_version or hc_opts"))
  (check! "other hc_version: not in the group file"
          (not (contains? (slurp-or-empty group-file) "R\tsmoke\tlit\t"))))

;; Back to this hc: lit is in again.
(setup! (string-append "sed -i 's/-other$//' " lit-file))
(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check! "same hc again: in the group file"
          (contains? (slurp-or-empty group-file) "R\tsmoke\tlit\t")))

;; hc_opts with a backslash still match their own files.
(define odd-opts "BENCH_HC_OPTS='-O1 -optc-DX=a\\b'")
(let-values ([(status out err) (bench-suite odd-opts "build smoke hello")])
  (check-equal! "backslash opts build: status 0" 0 status))
(let-values ([(status out err) (bench-suite odd-opts "run smoke hello")])
  (check-equal! "backslash opts run: status 0" 0 status)
  (check! "backslash opts: no warning on hello" (not (contains? err "hello.norm.tsv")))
  (check! "backslash opts: in the group file"
          (contains? (slurp-or-empty group-file) "R\tsmoke\thello\t")))

;; A run with other hc_opts than the build fails.
(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check-equal! "other opts than the build: status 1" 1 status)
  (check! "other opts than the build: says so"
          (contains? err "built with other opts/version")))

;; A build removes the program's TSV files and its rows.
(let-values ([(status out err) (bench-suite "" "build smoke hello")])
  (check-equal! "rebuild: status 0" 0 status)
  (check! "rebuild: program files gone"
          (not (or (file-exists? hello-file)
                   (file-exists? (string-append out-dir "/smoke/hello.slow.tsv")))))
  (check! "rebuild: no row in the group files"
          (not (or (contains? (slurp-or-empty group-file) "R\tsmoke\thello\t")
                   (contains? (slurp-or-empty (string-append out-dir "/smoke.slow.tsv"))
                              "R\tsmoke\thello\t")))))

;; The same with another hc_version in the stamp.
(define hello-stamp (string-append work "/build/smoke/hello/build.tsv"))
(setup! (string-append "sed -i 's/\thc_version\t\\(.*\\)$/\thc_version\t\\1-other/' "
                       hello-stamp))
(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check-equal! "other version than the build: status 1" 1 status)
  (check! "other version than the build: says so"
          (contains? err "built with other opts/version")))
(setup! (string-append "sed -i 's/-other$//' " hello-stamp))

;;; Build failures

(let-values ([(status out err) (bench-suite "" "build smoke broken")])
  (check-equal! "build error: status 1" 1 status)
  (check! "build error: says so" (contains? err "build failed"))
  (check! "build error: the log tail" (contains? err "notInScope")))

(write-file! (string-append broken "/Main.lhs") "> main = return ()\n")
(let-values ([(status out err) (bench-suite "" "build smoke broken")])
  (check-equal! "Main.hs and Main.lhs: status 1" 1 status)
  (check! "Main.hs and Main.lhs: says so" (contains? err "both Main.hs and Main.lhs")))

;;; Record

(setup! (string-append "rm " hello "/expected/norm/stdout " hello "/expected/norm/exit"
                       " && echo old > " hello "/expected/norm/stderr"))
(let-values ([(status out err) (bench-suite "" "record smoke hello")])
  (check-equal! "record: status 0" 0 status)
  (check! "record: says recorded" (contains? err "recorded norm (exit 0"))
  (check! "record: stdout" (same-file? (string-append hello "/expected/norm/stdout")
                                       (string-append original "/expected/norm/stdout")))
  (check-equal! "record: exit" "0\n"
                (slurp-or-empty (string-append hello "/expected/norm/exit")))
  (check! "record: old stderr removed"
          (not (file-exists? (string-append hello "/expected/norm/stderr"))))
  (check! "record: slow untouched"
          (same-file? (string-append hello "/expected/slow/stdout")
                      (string-append original "/expected/slow/stdout"))))

;; No N: hello fails with exit 1. record still writes, and warns.
(write-file! (string-append hello "/args") "norm\nslow 9000\n")
(let-values ([(status out err) (bench-suite "" "record smoke hello")])
  (check-equal! "record exit 1: status 0" 0 status)
  (check! "record exit 1: warns" (contains? err "warning: exit 1"))
  (check-equal! "record exit 1: exit file" "1\n"
                (slurp-or-empty (string-append hello "/expected/norm/exit")))
  (check! "record exit 1: stderr kept"
          (file-exists? (string-append hello "/expected/norm/stderr"))))
(setup! (string-append "cp " original "/args " hello "/args"))
(restore-expected!)

(setup! (string-append "echo 7 > " hello "/expected/norm/exit"))
(for-each
 (lambda (env)
   (let-values ([(status out err) (bench-suite env "record smoke hello")])
     (check-equal! (string-append "record " env ": status 2") 2 status)
     (check-equal! (string-append "record " env ": expected/ unchanged") "7\n"
                   (slurp-or-empty (string-append hello "/expected/norm/exit")))))
 '("BENCH_HC=/bin/false" "BENCH_RUN_PREFIX=env"))

;;; The measured mode is the first args line, here slow

(write-file! (string-append hello "/args") "slow 9000\nnorm 1000\n")
(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check-equal! "slow first: status 0" 0 status)
  (check! "slow first: R row says slow" (starts-with? out "R\tsmoke\thello\tslow\t"))
  (check! "slow first: in smoke.tsv"
          (contains? (slurp-or-empty group-file) "R\tsmoke\thello\tslow\t")))

(setup! (string-append "rm -r " hello "/expected/slow"))
(let-values ([(status out err) (bench-suite "" "record smoke hello")])
  (check-equal! "slow first record: status 0" 0 status)
  (check! "slow first record: writes expected/slow/"
          (same-file? (string-append hello "/expected/slow/stdout")
                      (string-append original "/expected/slow/stdout"))))
(setup! (string-append "cp " original "/args " hello "/args"))

;;; stdin.<mode>: slow reads stdin.slow, norm still reads stdin.
;;; hello counts the words of its input.

(write-file! (string-append hello "/stdin.slow") "zebra\n")
(setup! (string-append "rm -r " hello "/expected"))
(let-values ([(status out err) (bench-suite "BENCH_MODE=slow" "record smoke hello")])
  (check-equal! "stdin.slow record: status 0" 0 status)
  (let ([text (slurp-or-empty (string-append hello "/expected/slow/stdout"))])
    (check! "stdin.slow: slow reads it" (contains? text "\nzebra 1\n"))
    (check! "stdin.slow: not stdin" (not (contains? text "\nthe ")))))
(let-values ([(status out err) (bench-suite "" "record smoke hello")])
  (check-equal! "stdin.slow, norm record: status 0" 0 status)
  (check! "stdin.slow: norm reads stdin"
          (same-file? (string-append hello "/expected/norm/stdout")
                      (string-append original "/expected/norm/stdout"))))
(setup! (string-append "rm " hello "/stdin.slow"))
(restore-expected!)

;;; BENCH_JOBS: each build is timed with -jN too

(let-values ([(status out err) (bench-suite "BENCH_JOBS=2" "build smoke hello")])
  (check-equal! "BENCH_JOBS: status 0" 0 status)
  (let* ([lines (split-lines out)]
         [fields (if (= 1 (length lines)) (split-tabs (car lines)) '())])
    (check! "BENCH_JOBS: compile_jn_s > 0"
            (and (= 12 (length fields)) (> (field-number fields 8) 0))))
  (check! "BENCH_JOBS: I jobs"
          (contains? (slurp-or-empty (string-append work "/build/smoke/hello/build.tsv"))
                     "\tjobs\t2\n")))

;;; A cabal project. The caller's CABAL_DIR and CABAL_CONFIG must not
;;; reach cabal. leak.cfg is not a valid config: cabal fails if it reads it.

(define cabal-build (string-append work "/build/smoke/cabal-hello"))
(define cabal-dir (string-append work "/cabal"))
(define leak-env
  (string-append "CABAL_DIR=" (current-directory) "/" work "/leak"
                 " CABAL_CONFIG=" (current-directory) "/" work "/leak.cfg"))
(write-file! (string-append work "/leak.cfg") "this is not { a cabal config\n  :::\n")

(let-values ([(status out err) (bench-suite leak-env "build smoke cabal-hello")])
  (check-equal! "cabal build: status 0" 0 status)
  (unless (= 0 status) (printf "cabal build stderr:\n~a" err))
  (let* ([lines (split-lines out)]
         [fields (if (= 1 (length lines)) (split-tabs (car lines)) '())])
    (check-equal! "cabal build: one B row" 12 (length fields))
    (when (= 12 (length fields))
      (let ([build-s (field-number fields 3)]
            [noop-s (field-number fields 6)]
            [plan-s (field-number fields 7)]
            [hc-s (field-number fields 9)]
            [cabal-s (field-number fields 10)]
            [probe-s (field-number fields 11)])
        (check! "cabal build: compile_s > 0" (> build-s 0))
        (check! "cabal build: noop_s and plan_s" (and (>= noop-s 0) (>= plan-s 0)))
        (check! "cabal build: noop_s < compile_s" (< noop-s build-s))
        (check-equal! "cabal build: no compile_jn_s" "-" (list-ref fields 8))
        ;; D190: the compiler's part and cabal's own.
        (check! "cabal build: hc_s > 0, cabal_s > 0" (and (> hc-s 0) (> cabal-s 0)))
        (check! "cabal build: hc_s < compile_s" (< hc-s build-s))
        (check! "cabal build: 0 <= probe_s <= hc_s" (and (>= probe-s 0) (<= probe-s hc-s))))))
  (let ([roles (map (lambda (l) (car (split-tabs l)))
                    (split-lines (slurp-or-empty (string-append cabal-build "/hc.log"))))])
    (check! "cabal build: hc.log has make and pkg lines"
            (and (member "make" roles) (member "pkg" roles) #t)))
  (check! "cabal build: the executable"
          (file-exists? (string-append cabal-build "/cabal-hello")))
  (check! "cabal build: dist" (file-directory? (string-append cabal-build "/dist")))
  (check! "cabal build: no-op says up to date"
          (contains? (slurp-or-empty (string-append cabal-build "/noop.log"))
                     "Up to date"))
  (let ([tsv (slurp-or-empty (string-append cabal-build "/build.tsv"))])
    (check! "cabal build: I shape" (contains? tsv "\tshape\tcabal\n"))
    (check! "cabal build: I rts_way" (contains? tsv "\trts_way\trts_v\n"))
    (check! "cabal build: I cabal_version" (contains? tsv "\tcabal_version\t"))
    (check! "cabal build: I hc_pkg is a ghc-pkg"
            (exists (lambda (f) (and (= 5 (length f)) (string=? "hc_pkg" (list-ref f 3))
                                     (contains? (list-ref f 4) "/ghc-pkg")))
                    (tagged tsv "I"))))
  (let ([ldd-out (string-append work "/ldd.txt")])
    (check! "cabal build: ldd runs"
            (= 0 (system (string-append "ldd " cabal-build "/cabal-hello > " ldd-out))))
    (check! "cabal build: static, no libHS"
            (not (contains? (slurp-or-empty ldd-out) "libHS"))))
  (check! "cabal build: BENCH_CABAL_DIR used"
          (file-exists? (string-append cabal-dir "/config")))
  (check! "cabal build: not the caller's CABAL_DIR"
          (not (file-exists? (string-append work "/leak"))))
  (check! "cabal build: nothing in the project dir"
          (not (file-exists? (string-append cabal-hello "/dist-newstyle")))))

;; A rebuild removes the build dir only, not cabal's dir.
(write-file! (string-append cabal-dir "/marker") "x\n")
(write-file! (string-append cabal-build "/dist/marker") "x\n")
(let-values ([(status out err) (bench-suite "" "build smoke cabal-hello")])
  (check-equal! "cabal rebuild: status 0" 0 status)
  (check! "cabal rebuild: cabal's dir kept"
          (file-exists? (string-append cabal-dir "/marker")))
  (check! "cabal rebuild: build dir from clean"
          (not (file-exists? (string-append cabal-build "/dist/marker")))))

(let-values ([(status out err) (bench-suite "" "run smoke cabal-hello")])
  (check-equal! "cabal run: status 0" 0 status)
  (unless (= 0 status) (printf "cabal run stderr:\n~a" err))
  (check! "cabal run: R row" (starts-with? out "R\tsmoke\tcabal-hello\tnorm\t"))
  (check! "cabal run: ok" (contains? err "smoke/cabal-hello: ok")))

;;; Runner to report: the group file with a copy of itself as the ref.
;;; Both programs are there, with S 1.00.

(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check-equal! "report: hello run status 0" 0 status))
(setup! (string-append "rm -rf " work "/ref && cp -R " out-dir " " work "/ref"))
(let-values ([(status out err)
              (bench-suite (string-append "BENCH_REF=" work "/ref") "report smoke")])
  (check-equal! "report: status 0" 0 status)
  (unless (= 0 status) (printf "report stderr:\n~a" err))
  (check! "report: hello, S 1.00" (contains? out "| hello | norm | 1.00 |"))
  (check! "report: cabal-hello, S 1.00" (contains? out "| cabal-hello | norm | 1.00 |")))

;;; Compile-only programs: the fixture bench/smoke/compile-only, and
;;; co-gen, whose gen.sh makes a headerless Main and a module.

(define co-fixture "bench/smoke/compile-only")
(define co-dir (string-append work "/root/smoke/compile-only"))
(define co-bd (string-append work "/build/smoke/compile-only"))
(define co-gen (string-append work "/root/smoke/co-gen"))
(setup! (string-append "cp -R " co-fixture " " work "/root/smoke/ && mkdir -p " co-gen))
(write-file! (string-append co-gen "/SOURCE") "test\n")
(write-file! (string-append co-gen "/compile-only") "Gen.hs\n")
(write-file! (string-append co-gen "/gen.sh")
             (string-append "printf 'import GenA\\nmain = pure ()\\n' > Gen.hs\n"
                            "printf 'module GenA where\\n' > GenA.hs\n"))

;; Is s 64 lower-case hex digits?
(define (sha256? s)
  (and (= 64 (string-length s))
       (for-all (lambda (c) (or (char<=? #\0 c #\9) (char<=? #\a c #\f))) (string->list s))))

;; The value of I row key in the tsv text, "" if none.
(define (i-value tsv key)
  (let ([rows (filter (lambda (f) (and (= 5 (length f)) (string=? key (list-ref f 3))))
                      (tagged tsv "I"))])
    (if (= 1 (length rows)) (list-ref (car rows) 4) "")))

;; LC_ALL=C ls -A of dir.
(define (listing dir)
  (let-values ([(status out err) (run-capture (string-append "LC_ALL=C ls -A " dir))])
    out))

(let-values ([(status out err) (bench-suite "" "build smoke compile-only")])
  (check-equal! "co build: status 0" 0 status)
  (unless (= 0 status) (printf "co build stderr:\n~a" err))
  (let* ([lines (split-lines out)]
         [fields (if (= 1 (length lines)) (split-tabs (car lines)) '())])
    (check-equal! "co build: one B row" 12 (length fields))
    (check! "co build: B row in smoke.tsv"
            (and (= 1 (length lines))
                 (starts-with? (car lines) "B\tsmoke\tcompile-only\t")
                 (contains? (slurp-or-empty group-file) (car lines)))))
  (let ([tsv (slurp-or-empty (string-append co-bd "/build.tsv"))])
    (check-equal! "co build: I shape" "compile-only" (i-value tsv "shape"))
    (check! "co build: I inputs_sha256" (sha256? (i-value tsv "inputs_sha256"))))
  (check! "co build: fixture dir as it was"
          (= 0 (system (string-append "diff -r " co-fixture " " co-dir))))
  (check! "co build: Top.hi in obj/" (file-exists? (string-append co-bd "/obj/Top.hi"))))

(let-values ([(status out err) (bench-suite "" "build smoke co-gen")])
  (check-equal! "co gen build: status 0" 0 status)
  (unless (= 0 status) (printf "co gen build stderr:\n~a" err))
  (check! "co gen build: a B row" (starts-with? out "B\tsmoke\tco-gen\t"))
  (check-equal! "co gen build: program dir as it was" "SOURCE\ncompile-only\ngen.sh\n"
                (listing co-gen))
  (check-equal! "co gen build: <build>/src has the sources only" "Gen.hs\nGenA.hs\n"
                (listing (string-append work "/build/smoke/co-gen/src"))))

(let-values ([(status out err) (bench-suite "" "run smoke 'hello compile-only'")])
  (check-equal! "co run: status 0" 0 status)
  (unless (= 0 status) (printf "co run stderr:\n~a" err))
  (check! "co run: hello ok" (contains? err "smoke/hello: ok"))
  (check! "co run: compile only"
          (contains? err "smoke/compile-only: compile only, nothing to run"))
  (let ([text (slurp-or-empty group-file)])
    (check! "co run: smoke.tsv has both"
            (and (contains? text "R\tsmoke\thello\t")
                 (contains? text "B\tsmoke\tcompile-only\t")))))

;; Runner to report, compile-only: the real files (I rows, rts_way -)
;; go to the "Compile only:" table, and with a copy as the ref, S 1.00.
(let-values ([(status out err) (bench-suite "" "report smoke")])
  (check-equal! "co report: status 0" 0 status)
  (unless (= 0 status) (printf "co report stderr:\n~a" err))
  (check! "co report: hello in the run table" (contains? out "| hello | norm |"))
  (check! "co report: compile-only table"
          (and (contains? out "Compile only:\n") (contains? out "| compile-only | "))))
(setup! (string-append "rm -rf " work "/ref && cp -R " out-dir " " work "/ref"))
(let-values ([(status out err)
              (bench-suite (string-append "BENCH_REF=" work "/ref") "report smoke")])
  (check-equal! "co report ref: status 0" 0 status)
  (unless (= 0 status) (printf "co report ref stderr:\n~a" err))
  (check! "co report ref: compile-only, S 1.00" (contains? out "| compile-only | 1.00 |")))

;;; step0 on hello, compile-only, co-gen and cabal-hello: TL rows of
;;; the main phases, nothing left in the program dirs or TMPDIR, the
;;; normal build files as they were. The phase table: status 0 means
;;; every real label is in tools/bench-phases.tsv.

(define s0-tmp (string-append (current-directory) "/" work "/tmp"))
(define s0-file (string-append out-dir "/step0/smoke.tsv"))
(define s0-phases (string-append out-dir "/step0/smoke.phases.tsv"))
(setup! (string-append "rm -rf " s0-tmp " && mkdir -p " s0-tmp))

;; The TL labels of prog in tsv, and its units.
(define (tl-of tsv prog)
  (filter (lambda (f) (and (= 9 (length f)) (string=? prog (list-ref f 2)))) (tagged tsv "TL")))
(define (tl-labels tsv prog) (map (lambda (f) (list-ref f 6)) (tl-of tsv prog)))
;; The calls of role in prog's TT rows, 0 if none.
(define (tt-calls tsv prog role)
  (fold-left (lambda (acc f)
               (if (and (= 9 (length f)) (string=? prog (list-ref f 2))
                        (string=? role (list-ref f 4)))
                   (+ acc (or (string->number (list-ref f 5)) 0))
                   acc))
             0 (tagged tsv "TT")))
;; Field k (0-based) of prog's first row with tag as a number, #f if
;; none. For TT rows, only those of role.
(define (field-of tsv tag prog role k)
  (let ([r (find (lambda (f) (and (> (length f) k) (string=? prog (list-ref f 2))
                                  (or (not role) (string=? role (list-ref f 4)))))
                 (tagged tsv tag))])
    (and r (string->number (list-ref r k)))))
(define (tl-units tsv prog)
  (fold-left (lambda (acc f) (if (member (list-ref f 4) acc) acc (cons (list-ref f 4) acc)))
             '() (tl-of tsv prog)))

(let ([group-before (slurp-or-empty group-file)]
      [hello-before (slurp-or-empty hello-file)]
      [s0-progs '("hello" "compile-only" "co-gen" "cabal-hello")])
  (let-values ([(status out err)
                (bench-suite (string-append "TMPDIR=" s0-tmp)
                             "step0 smoke 'hello compile-only co-gen cabal-hello'")])
    (check-equal! "step0 smoke: status 0" 0 status)
    (unless (= 0 status) (printf "step0 smoke stderr:\n~a" err))
    (check! "step0 smoke: the phase table has the 4 programs"
            (for-all (lambda (p) (contains? out (string-append "\n| " p " | "))) s0-progs))
    (check-equal! "step0 smoke: cabal-hello has 2 rows in the unit table" 2
                  (length (filter (lambda (l) (starts-with? l "| cabal-hello | cabal-hello-0.1/"))
                                  (split-lines out))))
    (let* ([pp (tagged (slurp-or-empty s0-phases) "PP")]
           [unc (find (lambda (f) (and (= 6 (length f)) (string=? "hello" (list-ref f 2))
                                       (string=? "Uncovered" (list-ref f 3))))
                      pp)])
      (check! "step0 smoke: smoke.phases.tsv exists" (file-exists? s0-phases))
      (check! "step0 smoke: hello's Uncovered >= -0.02 s (nothing counted twice)"
              (and unc (>= (string->number (list-ref unc 4)) -0.02)))
      (unless (and unc (>= (string->number (list-ref unc 4)) -0.02))
        (printf "step0 smoke phase table:\n~a" out)))
    (let ([tsv (slurp-or-empty s0-file)])
      (for-each
       (lambda (p)
         (for-each
          (lambda (l)
            (check! (string-append "step0 smoke: " p " has " l)
                    (and (member l (tl-labels tsv p)) #t)))
          '("Parser" "Renamer/typechecker" "Desugar" "Simplifier" "CodeGen")))
       s0-progs)
      (for-each
       (lambda (p)
         (check! (string-append "step0 smoke: " p " has systool:linker")
                 (and (member "systool:linker" (tl-labels tsv p)) #t)))
       '("hello" "cabal-hello"))
      (check-equal! "step0 smoke: cabal-hello has 2 units" 2
                    (length (tl-units tsv "cabal-hello")))
      (check-equal! "step0 smoke: hello's unit is -" '("-") (tl-units tsv "hello"))
      (check! "step0 smoke: hello has as" (>= (tt-calls tsv "hello" "as") 1))
      (check-equal! "step0 smoke: hello has one ld" 1 (tt-calls tsv "hello" "ld"))
      (check-equal! "step0 smoke: cabal-hello has one ar" 1 (tt-calls tsv "cabal-hello" "ar"))
      (check-equal! "step0 smoke: cabal-hello has one ld" 1 (tt-calls tsv "cabal-hello" "ld"))
      (check! "step0 smoke: hello has link-cc" (>= (tt-calls tsv "hello" "link-cc") 1))
      (check-equal! "step0 smoke: cabal-hello has no cc (cabal's ghc -c probes are other)" 0
                    (tt-calls tsv "cabal-hello" "cc"))
      (let ([ld-user (field-of tsv "TT" "hello" "ld" 7)] [tb-user (field-of tsv "TB" "hello" #f 5)])
        (check! "step0 smoke: hello's ld user_s >= 0.05 and <= TB user"
                (and ld-user tb-user (>= ld-user 0.05) (<= ld-user tb-user))))
      (unless (and (>= (tt-calls tsv "hello" "as") 1) (= 1 (tt-calls tsv "cabal-hello" "ld"))
                   (= 0 (tt-calls tsv "cabal-hello" "cc")))
        (printf "step0 smoke TT rows:\n~s\n" (tagged tsv "TT"))))
    (check! "step0 smoke: fixture dirs as they were"
            (and (= 0 (system (string-append "diff -r " original " " hello)))
                 (= 0 (system (string-append "diff -r " co-fixture " " co-dir)))
                 (= 0 (system (string-append "diff -r bench/smoke/cabal-hello " cabal-hello)))))
    (check-equal! "step0 smoke: co-gen dir as it was" "SOURCE\ncompile-only\ngen.sh\n"
                  (listing co-gen))
    (let-values ([(st found e) (run-capture (string-append "find bench " work
                                                           "/root -name '*.dump-*'"))])
      (check-equal! "step0 smoke: no dump files in bench or the program dirs" "" found))
    (check-equal! "step0 smoke: TMPDIR left empty" "" (listing s0-tmp))
    (check! "step0 smoke: smoke.tsv as it was"
            (and (not (string=? "" group-before))
                 (string=? group-before (slurp-or-empty group-file))))
    (check! "step0 smoke: hello's program file as it was"
            (and (not (string=? "" hello-before))
                 (string=? hello-before (slurp-or-empty hello-file))))))

;; The step0 executable works.
(let-values ([(status out err)
              (run-capture (string-append "timeout 60 " work "/build/step0/smoke/hello/hello 1000 < "
                                          hello "/stdin"))])
  (check-equal! "step0 smoke: hello's step0 exe: status 0" 0 status)
  (check-equal! "step0 smoke: hello's step0 exe: stdout"
                (slurp (string-append hello "/expected/norm/stdout")) out))

(let-values ([(status out err) (bench-suite "" "run smoke hello")])
  (check-equal! "step0 smoke, then run: status 0" 0 status)
  (check! "step0 smoke, then run: ok" (contains? err "smoke/hello: ok")))

;;; A group b project: hb, with upstream foo-1.0 (a library of ours in
;;; a tarball in the cache) in packages:. Build, record, run, and
;;; upstream/ is left as it was.

(define bdir (string-append work "/root/b"))
(define hb (string-append bdir "/hb"))
(define hb-build (string-append work "/build/b/hb"))
(define foo-src (string-append work "/foo-src/foo-1.0"))
(define foo-cache (string-append work "/cabal/packages/hackage.haskell.org/foo/1.0"))
(setup! (string-append "mkdir -p " foo-src "/src " foo-cache " " hb "/workload"))
(write-file! (string-append foo-src "/foo.cabal")
             (string-append "cabal-version: 2.4\nname: foo\nversion: 1.0\n"
                            "build-type: Simple\n\nlibrary\n  exposed-modules: Foo\n"
                            "  hs-source-dirs: src\n  build-depends: base\n"
                            "  default-language: Haskell2010\n"))
(write-file! (string-append foo-src "/src/Foo.hs")
             "module Foo (foo) where\n\nfoo :: String\nfoo = \"foo\"\n")
(setup! (string-append "tar -czf " foo-cache "/foo-1.0.tar.gz -C " work "/foo-src foo-1.0"))
(define foo-sha
  (let-values ([(status out err)
                (run-capture (string-append "sha256sum " foo-cache "/foo-1.0.tar.gz"))])
    (substring out 0 64)))
(define hb-tsv (string-append "hackage\tfoo\t1.0\t" foo-sha "\n"))
(write-file! (string-append bdir "/index-state") "2026-11-04T00:00:00Z\n")
(write-file! (string-append hb "/hb.cabal")
             (string-append "cabal-version: 2.4\nname: hb\nversion: 0\n"
                            "build-type: Simple\n\nexecutable hb\n  main-is: Main.hs\n"
                            "  hs-source-dirs: workload\n  build-depends: base, foo\n"
                            "  default-language: Haskell2010\n"))
(write-file! (string-append hb "/workload/Main.hs")
             "module Main (main) where\n\nimport Foo (foo)\n\nmain :: IO ()\nmain = putStrLn foo\n")
(write-file! (string-append hb "/cabal.project")
             (string-append "packages: .\n          upstream/foo-1.0/\n"
                            "active-repositories: :none\nshared: False\ntests: False\n"
                            "index-state: 2026-11-04T00:00:00Z\n"))
(write-file! (string-append hb "/cabal.project.freeze")
             "index-state: hackage.haskell.org 2026-11-03T23:49:00Z\n")
(write-file! (string-append hb "/args") "norm\n")
(write-file! (string-append hb "/SOURCE") "test\n")
(write-file! (string-append hb "/upstream.tsv") hb-tsv)
(setup! (string-append bench-clean-env " BENCH_ROOT=" work "/root BENCH_BUILD_DIR="
                       work "/build BENCH_CABAL_DIR=" work "/cabal"
                       " sh tools/bench-import.sh import b hb > /dev/null"))

;; A listing and the sums of upstream/.
(define (upstream-state)
  (let-values ([(status out err)
                (run-capture (string-append "cd " hb "/upstream && find . | LC_ALL=C sort"
                                            " && find . -type f | LC_ALL=C sort"
                                            " | xargs sha256sum"))])
    out))
(define upstream-before (upstream-state))

(let-values ([(status out err) (bench-suite "" "build b hb")])
  (check-equal! "b build: status 0" 0 status)
  (unless (= 0 status) (printf "b build stderr:\n~a" err))
  (check! "b build: a B row" (starts-with? out "B\tb\thb\t"))
  (let ([plan (slurp-or-empty (string-append hb-build "/dist/cache/plan.json"))])
    (check! "b build: foo is a local package"
            (contains? plan (string-append "\"id\":\"foo-1.0-inplace\",\"pkg-name\":\"foo\","
                                           "\"pkg-version\":\"1.0\",\"flags\":{},"
                                           "\"style\":\"local\""))))
  (let ([tsv (slurp-or-empty (string-append hb-build "/build.tsv"))])
    (check! "b build: I index_state"
            (contains? tsv "\tindex_state\t2026-11-04T00:00:00Z\n"))
    (check! "b build: I upstream" (contains? tsv "\tupstream\tfoo-1.0\n"))))
(let-values ([(status out err) (bench-suite "" "record b hb")])
  (check-equal! "b record: status 0" 0 status)
  (check-equal! "b record: stdout" "foo\n"
                (slurp-or-empty (string-append hb "/expected/norm/stdout"))))
(let-values ([(status out err) (bench-suite "" "run b hb")])
  (check-equal! "b run: status 0" 0 status)
  (unless (= 0 status) (printf "b run stderr:\n~a" err))
  (check! "b run: ok" (contains? err "b/hb: ok")))
(check-equal! "b: upstream/ as it was" upstream-before (upstream-state))
(check! "b: no dist-newstyle"
        (not (or (file-exists? (string-append hb "/dist-newstyle"))
                 (file-exists? (string-append hb "/upstream/foo-1.0/dist-newstyle")))))

(write-file! (string-append hb "/upstream.tsv")
             (string-append "hackage\tfoo\t1.0\t" foo-sha "\t-\n"))
(let-values ([(status out err) (bench-suite "" "build b hb")])
  (check-equal! "b stale: status 2" 2 status)
  (check! "b stale: message" (contains? err "stale: make bench-import GROUP=b")))
(write-file! (string-append hb "/upstream.tsv") hb-tsv)
