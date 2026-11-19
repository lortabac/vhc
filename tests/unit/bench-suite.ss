;;; tools/bench-suite.sh: usage, group and program names, reserved
;;; names, program lists and their order, settings (checked before the
;;; empty-group exit), record's refusals, the medians, empty groups,
;;; the Makefile wiring. No GHC needed: bench-smoke.ss builds and runs
;;; programs.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-bench-suite")

;; Make passes its variables to the recipe's environment: the user's
;; settings must not reach the script.
(define clean-env
  (string-append
   "env -u BENCH_HC -u BENCH_HC_OPTS -u BENCH_RUNS -u BENCH_BUILD_RUNS"
   " -u BENCH_MODE -u BENCH_TIMEOUT -u BENCH_OUT -u BENCH_CABAL_DIR"
   " -u BENCH_ROOT -u BENCH_OFFLINE -u BENCH_TIMINGS -u BENCH_RUN_PREFIX"
   " -u BENCH_REF -u BENCH_BUILD_DIR -u BENCH_TIMEOUT_CMD -u GHCRTS"
   " -u GROUP -u PROGS"))

;; Runs a setup command. A failure is a failed check, not odd errors later.
(define (setup! cmd)
  (check! (string-append "setup: " cmd) (= 0 (system cmd))))

;; Runs the script with extra env settings (a string) and arguments.
(define (bench-suite env args)
  (run-capture
   (string-append clean-env " " env " sh tools/bench-suite.sh " args)))

;; Runs make (the user's make flags must not reach this one).
(define (make args)
  (run-capture
   (string-append clean-env " -u MAKEFLAGS -u MAKELEVEL -u MFLAGS make -s " args)))

(define root (string-append "BENCH_ROOT=" work))

;; group: p1 and p2. group2: a program without SOURCE. order: names
;; that sort differently in the C locale and in en_US. A plain file and
;; a dot-dir are not programs. bad: a dir with a bad name. cabal-group:
;; a cabal project.
(define (add-prog! group prog)
  (setup! (string-append "mkdir -p " work "/" group "/" prog
                         " && echo x > " work "/" group "/" prog "/SOURCE")))

(setup! (string-append "rm -rf " work " && mkdir -p " work))
(add-prog! "group" "p1")
(add-prog! "group" "p2")
(setup! (string-append "mkdir -p " work "/group2/p"))
(for-each (lambda (p) (add-prog! "order" p)) '("p2" "p10" "a_b" "a-b"))
(setup! (string-append "echo x > " work "/order/file && mkdir -p " work "/order/.hid"))
(add-prog! "bad" "ok")
(setup! (string-append "mkdir -p " work "/bad/Bad"))
(add-prog! "cabal-group" "p")
(setup! (string-append "echo x > " work "/cabal-group/p/cabal.project"))

;;; Empty groups

(let-values ([(status out err) (bench-suite "" "build none")])
  (check-equal! "build none: status 0" 0 status)
  (check! "build none: says no programs" (contains? err "no programs")))

(for-each
 (lambda (verb)
   (let-values ([(status out err) (bench-suite "" (string-append verb " none"))])
     (check-equal! (string-append verb " none: status 0") 0 status)))
 '("list" "fetch" "run" "record" "step0" "report"))

;;; Usage errors

(let-values ([(status out err) (bench-suite "" "build")])
  (check-equal! "one argument: status 2" 2 status)
  (check! "one argument: usage" (contains? err "usage")))

(let-values ([(status out err) (bench-suite "" "frob none")])
  (check-equal! "unknown verb: status 2" 2 status)
  (check! "unknown verb: message" (contains? err "unknown verb")))

(for-each
 (lambda (group)
   (let-values ([(status out err)
                 (bench-suite "" (string-append "build '" group "'"))])
     (check-equal! (string-append "bad group '" group "': status 2") 2 status)))
 '("A" "../x" "-x" ""))

(for-each
 (lambda (group)
   (let-values ([(status out err)
                 (bench-suite "" (string-append "build " group))])
     (check-equal! (string-append "reserved " group ": status 2") 2 status)))
 '("out" "cabal" "obj" "results"))

(let-values ([(status out err) (bench-suite "" "build none foo")])
  (check-equal! "missing program: status 2" 2 status)
  (check! "missing program: message" (contains? err "no program none/foo")))

;;; Program lists

(let-values ([(status out err) (bench-suite root "list group")])
  (check-equal! "list: status 0" 0 status)
  (check-equal! "list: stdout" "p1\np2\n" out))

(let-values ([(status out err) (bench-suite root "list group p2")])
  (check-equal! "list PROGS: status 0" 0 status)
  (check-equal! "list PROGS: stdout" "p2\n" out))

(let-values ([(status out err) (bench-suite root "list group 'p2 p1'")])
  (check-equal! "list PROGS in one arg: stdout" "p2\np1\n" out))

(let-values ([(status out err) (bench-suite root "list group p3")])
  (check-equal! "program not in group: status 2" 2 status))

(for-each
 (lambda (prog)
   (let-values ([(status out err)
                 (bench-suite root (string-append "list group '" prog "'"))])
     (check-equal! (string-append "bad program '" prog "': status 2") 2 status)))
 '("P1" "../group" "-x" "p*"))

(let-values ([(status out err) (bench-suite root "list group p1 p1")])
  (check-equal! "duplicate PROGS: status 2" 2 status)
  (check! "duplicate PROGS: message" (contains? err "given twice")))

(let-values ([(status out err) (bench-suite root "list group2")])
  (check-equal! "no SOURCE: status 2" 2 status)
  (check! "no SOURCE: message" (contains? err "no SOURCE")))

(let-values ([(status out err) (bench-suite root "list bad")])
  (check-equal! "bad program dir: status 2" 2 status))

;; C order, whatever the user's locale; the file and the dot-dir are skipped.
(let-values ([(status out err)
              (bench-suite (string-append root " LC_ALL=en_US.UTF-8") "list order")])
  (check-equal! "order: C order, entries skipped" "a-b\na_b\np10\np2\n" out))

;;; Verbs not done yet

(for-each
 (lambda (verb)
   (let-values ([(status out err) (bench-suite root (string-append verb " group"))])
     (check-equal! (string-append verb " group: status 2") 2 status)
     (check! (string-append verb " group: not implemented")
             (contains? err "not implemented yet"))))
 '("fetch" "step0" "report"))

;;; Build errors

;; The script can't run here (no /usr/bin/time or C.UTF-8): skip the check.
(define (no-setup? err)
  (or (contains? err "no /usr/bin/time") (contains? err "no C.UTF-8")))

(let-values ([(status out err)
              (bench-suite (string-append root " BENCH_BUILD_DIR=" work "/build")
                           "build group")])
  (unless (no-setup? err)
    (check-equal! "build group: status 1" 1 status)
    (check! "build group: no Main.hs" (contains? err "no Main.hs"))))

(let-values ([(status out err)
              (bench-suite (string-append root " BENCH_BUILD_DIR=" work "/build")
                           "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "build cabal project: status 2" 2 status)
    (check! "build cabal project: message" (contains? err "cabal"))))

;;; Record refuses a prefix or another compiler

(let-values ([(status out err) (bench-suite "BENCH_RUN_PREFIX=env" "record none")])
  (check-equal! "record with a prefix: status 2" 2 status)
  (check! "record with a prefix: message" (contains? err "BENCH_RUN_PREFIX")))

(let-values ([(status out err) (bench-suite "GHC=ghc BENCH_HC=/bin/false" "record none")])
  (check-equal! "record with another HC: status 2" 2 status)
  (check! "record with another HC: message" (contains? err "is not GHC")))

;;; The medians (tools/bench-rows.awk, tools/bench-stats.awk)

;; Runs the awk scripts of kind on the sample lines.
(define (rows kind samples)
  (run-capture
   (string-append "printf '" samples "' | awk -v kind=" kind
                  " -f tools/bench-stats.awk -f tools/bench-rows.awk")))

;; R: init above 0.5, an even count. Two runs have wall below init,
;; so they clamp to 0, and one of them is a middle value (without the
;; clamp the median would be 0.425). rss values that would give 12500
;; if an awk compared them as strings.
(let-values ([(status out err)
              (rows "R" (string-append "2.0 0.8 900\\n1.0 0.1 10000\\n"
                                       "0.2 0.4 20000\\n0.05 0.1 5000\\n"))])
  (check-equal! "R medians" "0.600\t0.250\t0.450\t7500\n" out))

(let-values ([(status out err) (rows "B" "3.0 1.0 0.5 900\\n1.0 0.2 0.1 10000\\n")])
  (check-equal! "B medians" "2.000\t0.900\t5450\n" out))

;;; Settings are checked before the empty-group exit

(for-each
 (lambda (setting)
   (let-values ([(status out err) (bench-suite setting "build none")])
     (check-equal! (string-append setting ": status 2") 2 status)))
 '("BENCH_RUNS=0" "BENCH_BUILD_RUNS=x" "BENCH_TIMEOUT=" "BENCH_MODE=fast"
   "BENCH_OUT='a b'" "BENCH_CABAL_DIR='a b'" "BENCH_BUILD_DIR='a b'"))

;;; The Makefile wiring

(let-values ([(status out err) (make "bench-build GROUP=none")])
  (check-equal! "make bench-build GROUP=none: status 0" 0 status)
  (check! "make bench-build GROUP=none: says no programs"
          (contains? err "no programs")))

(let-values ([(status out err) (make "bench-run")])
  (check! "make bench-run without GROUP: fails" (not (= 0 status)))
  (check! "make bench-run without GROUP: message" (contains? err "GROUP is needed")))

(let-values ([(status out err) (make "bench-build GROUP=group PROGS='p*'")])
  (check-equal! "make PROGS with a glob: status 2" 2 status)
  (check! "make PROGS with a glob: message" (contains? err "bad program name")))
