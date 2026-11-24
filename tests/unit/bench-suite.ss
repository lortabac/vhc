;;; tools/bench-suite.sh: usage, group and program names, reserved
;;; names, program lists and their order, settings (checked before the
;;; empty-group exit), record's refusals, fetch's refusal, the cabal
;;; commands (a stub cabal), the medians, the BS rows and build_affinity,
;;; empty groups, the Makefile wiring, compile-only programs (a stub hc). No GHC needed: bench-smoke.ss builds and runs programs.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-bench-suite")

;; Runs a setup command. A failure is a failed check, not odd errors later.
(define (setup! cmd)
  (check! (string-append "setup: " cmd) (= 0 (system cmd))))

;; Runs the script with extra env settings (a string) and arguments.
(define (bench-suite env args)
  (run-capture
   (string-append bench-clean-env " " env " sh tools/bench-suite.sh " args)))

;; Runs make (the user's make flags must not reach this one).
(define (make args)
  (run-capture
   (string-append bench-clean-env " -u MAKEFLAGS -u MAKELEVEL -u MFLAGS make -s " args)))

(define root (string-append "BENCH_ROOT=" work))

;; group: p1 and p2. group2: a program without SOURCE. order: names
;; that sort differently in the C locale and in en_US. A plain file and
;; a dot-dir are not programs. bad: a dir with a bad name. cabal-group:
;; a cabal project. cabal-two: two of them. cabal-opts: a cabal project
;; with hc-opts. cabal-srp: one with a source-repository-package.
;; cabal-imp: one with an import: line.
;; reserved: a program named dist.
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
(add-prog! "cabal-opts" "p")
(setup! (string-append "echo x > " work "/cabal-opts/p/cabal.project"
                       " && echo -O2 > " work "/cabal-opts/p/hc-opts"))
(add-prog! "cabal-two" "p")
(add-prog! "cabal-two" "q")
(setup! (string-append "echo x > " work "/cabal-two/p/cabal.project"
                       " && echo x > " work "/cabal-two/q/cabal.project"))
(add-prog! "cabal-srp" "p")
(setup! (string-append "printf 'packages: .\\n\\nsource-repository-package\\n"
                       "  type: git\\n' > " work "/cabal-srp/p/cabal.project"))
(add-prog! "cabal-imp" "p")
(setup! (string-append "printf 'packages: .\\n  import: other.config\\n' > "
                       work "/cabal-imp/p/cabal.project"))
(add-prog! "reserved" "dist")

;;; Empty groups

(let-values ([(status out err) (bench-suite "" "build none")])
  (check-equal! "build none: status 0" 0 status)
  (check! "build none: says no programs" (contains? err "no programs")))

(for-each
 (lambda (verb)
   (let-values ([(status out err) (bench-suite "" (string-append verb " none"))])
     (check-equal! (string-append verb " none: status 0") 0 status)))
 '("list" "fetch" "run" "record" "step0"))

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
 '("out" "cabal" "obj" "results" "nofib" "import" "step0"))

(let-values ([(status out err) (bench-suite "" "list nofib")])
  (check-equal! "list nofib: status 2" 2 status)
  (check! "list nofib: message" (contains? err "nofib is not a group name")))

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

(let-values ([(status out err) (bench-suite root "list reserved")])
  (check-equal! "program dist: status 2" 2 status)
  (check! "program dist: message" (contains? err "not a program name")))

(let-values ([(status out err) (bench-suite root "list group run")])
  (check-equal! "PROGS run: status 2" 2 status)
  (check! "PROGS run: message" (contains? err "not a program name")))

;; C order, whatever the user's locale; the file and the dot-dir are skipped.
(let-values ([(status out err)
              (bench-suite (string-append root " LC_ALL=en_US.UTF-8") "list order")])
  (check-equal! "order: C order, entries skipped" "a-b\na_b\np10\np2\n" out))

;;; step0 refusals. BENCH_TIMINGS is gone: the runner ignores it.

(let-values ([(status out err) (bench-suite "BENCH_HC=/bin/true" "step0 none")])
  (check-equal! "step0, BENCH_HC not GHC: status 2" 2 status)
  (check! "step0, BENCH_HC not GHC: message"
          (contains? err "step0: BENCH_HC (/bin/true) is not GHC")))

(let-values ([(status out err) (bench-suite "" "step0 step0")])
  (check-equal! "step0 step0: status 2" 2 status)
  (check! "step0 step0: message" (contains? err "step0 is not a group name")))

(let-values ([(status out err) (bench-suite "BENCH_TIMINGS=1" "build none")])
  (check-equal! "BENCH_TIMINGS=1: status 0" 0 status))

;; GROUP=all is for report only.
(for-each
 (lambda (verb)
   (let-values ([(status out err) (bench-suite root (string-append verb " all"))])
     (check-equal! (string-append verb " all: status 2") 2 status)
     (check! (string-append verb " all: says so") (contains? err "all is for report only"))))
 '("list" "fetch" "build" "run" "record" "step0"))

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

;;; Fetch

(for-each
 (lambda (group)
   (let-values ([(status out err)
                 (bench-suite (string-append root " BENCH_OFFLINE=1")
                              (string-append "fetch " group))])
     (check-equal! (string-append "BENCH_OFFLINE=1 fetch " group ": status 2") 2 status)
     (check! (string-append "BENCH_OFFLINE=1 fetch " group ": message")
             (contains? err "the coordinator runs bench-fetch"))))
 '("none" "group"))

(let-values ([(status out err) (bench-suite (string-append root " BENCH_HC=/bin/true")
                                            "fetch group")])
  (unless (no-setup? err)
    (check-equal! "fetch ghc programs: status 0" 0 status)
    (check! "fetch ghc programs: nothing to fetch"
            (contains? err "group/p1: nothing to fetch"))))

;;; Cabal projects, with a stub cabal

;; The stub logs its env and args. A build (not deps, not dry run)
;; makes an executable in the build dir, and list-bin prints it. The
;; env asks for failures: STUB_DEPS=fail (the offline deps step fails)
;; or sleep (it hangs), STUB_GROW (a build adds to the store), STUB_DB
;; (a build makes the store's package.db and incoming),
;; STUB_OUTSIDE (list-bin prints a path outside the build dir). fetch
;; copies each PKG-VER's tarball from STUB_TARS into the cache, unless
;; STUB_FETCH=none. The deps step logs if upstream/foo-1.0 is there.
;; STUB_ONLINE=update: the online deps step fails until an update ran
;; (update touches work/updated); fail: it always fails; sleep: it hangs.
;; A build with -ddump-timings in its args writes dumps in cabal's
;; layout under the build dir: a lib and an exe component. STUB_DUMP=orphan:
;; also one outside them.
;; STUB_TOOLS: each call logs `command -v gcc` in cabal-tools.log, and a
;; build runs gcc -c (a probe of cabal's: not GHC's) and ar.
;; STUB_HC: a build sleeps 0.2 s itself, then runs the --with-compiler
;; hc: --numeric-version, @x.rsp (two at once with STUB_PAR), and the
;; ghc-pkg next to it, if there. Without STUB_HC a build makes one cheap
;; call, hc --numeric-version, unless STUB_NOHC (the shim bypassed).
(define cabal-log (string-append work "/cabal.log"))
(define stub (string-append (current-directory) "/" work "/stub-cabal"))
(define abs-work (string-append (current-directory) "/" work))
(define stub-env
  (string-append root " BENCH_BUILD_DIR=" work "/build BENCH_HC=/bin/true"
                 " BENCH_CABAL_DIR=" work "/cabal CABAL_DIR=" work "/elsewhere"
                 " CABAL_CONFIG=x CABAL=" stub))
(call-with-output-file stub
  (lambda (p)
    (put-string
     p
     (string-append
      "#!/bin/sh\n"
      "echo \"$CABAL_DIR ${CABAL_CONFIG-unset} $*\" >> " abs-work "/cabal.log\n"
      "deps= offline= dry= bd= dump= hc=\n"
      "for a; do\n"
      "  case $a in\n"
      "    --only-dependencies) deps=1 ;;\n"
      "    --offline) offline=1 ;;\n"
      "    --dry-run) dry=1 ;;\n"
      "    --builddir=*) bd=${a#--builddir=} ;;\n"
      "    --with-compiler=*) hc=${a#--with-compiler=} ;;\n"
      "    *-ddump-timings*) dump=1 ;;\n"
      "  esac\n"
      "done\n"
      "[ -z \"${STUB_TOOLS-}\" ] ||\n"
      "  echo \"$1 deps=$deps gcc=$(command -v gcc)\" >> " abs-work "/cabal-tools.log\n"
      "case $1 in\n"
      "  list-bin)\n"
      "    if [ -n \"${STUB_OUTSIDE-}\" ]; then echo /bin/true\n"
      "    else echo \"$bd/x/exe\"; fi ;;\n"
      "  build)\n"
      "    if [ -n \"$deps\" ]; then\n"
      "      [ ! -d upstream/foo-1.0 ] || echo \"deps with upstream/foo-1.0\" >> " abs-work "/cabal.log\n"
      "      if [ -n \"$offline\" ]; then\n"
      "        case ${STUB_DEPS-} in\n"
      "          fail) exit 1 ;;\n"
      "          sleep) exec sleep 30 ;;\n"
      "        esac\n"
      "      else\n"
      "        case ${STUB_ONLINE-} in\n"
      "          update) [ -f " abs-work "/updated ] || exit 1 ;;\n"
      "          fail) exit 1 ;;\n"
      "          sleep) exec sleep 30 ;;\n"
      "        esac\n"
      "      fi\n"
      "    elif [ -z \"$dry\" ]; then\n"
      "      mkdir -p \"$bd/x\" && cp /bin/true \"$bd/x/exe\" || exit 1\n"
      "      [ -z \"${STUB_TOOLS-}\" ] || { gcc -c y.c -o y.o && ar -r libx.a y.o; } || exit 1\n"
      "      if [ -z \"${STUB_HC-}\" ]; then\n"
      "        [ -n \"${STUB_NOHC-}\" ] || \"$hc\" --numeric-version > /dev/null || exit 1\n"
      "      else\n"
      "        sleep 0.2\n"
      "        \"$hc\" --numeric-version > /dev/null || exit 1\n"
      "        if [ -n \"${STUB_PAR-}\" ]; then\n"
      "          \"$hc\" @x.rsp & \"$hc\" @x.rsp & wait\n"
      "        else\n"
      "          \"$hc\" @x.rsp || exit 1\n"
      "        fi\n"
      "        p=$(dirname \"$hc\")/ghc-pkg\n"
      "        [ ! -x \"$p\" ] || \"$p\" || exit 1\n"
      "      fi\n"
      "      [ -z \"${STUB_GROW-}\" ] || mkdir -p \"$CABAL_DIR/store/ghc-x/new$$\"\n"
      "      [ -z \"${STUB_DB-}\" ] ||\n"
      "        mkdir -p \"$CABAL_DIR/store/ghc-x/package.db\" \"$CABAL_DIR/store/ghc-x/incoming\"\n"
      "      if [ -n \"$dump\" ]; then\n"
      "        u=$bd/build/x86_64-linux/ghc-9.14.1/p-0.1\n"
      "        e=$u/x/p/build/p/p-tmp\n"
      "        mkdir -p \"$u/build/src\" \"$e/app\" || exit 1\n"
      "        echo 'Chasing dependencies: alloc=1 time=0.100'"
      " > \"$u/build/non-module.dump-timings\"\n"
      "        echo 'Parser [Lib]: alloc=1 time=0.200' > \"$u/build/src/Lib.dump-timings\"\n"
      "        echo 'systool:as: alloc=1 time=0.300' > \"$e/non-module.dump-timings\"\n"
      "        echo 'Parser [Main]: alloc=1 time=0.400' > \"$e/app/Main.dump-timings\"\n"
      "        [ \"${STUB_DUMP-}\" != orphan ] ||\n"
      "          echo 'Parser [X]: alloc=1 time=0.500' > \"$bd/x.dump-timings\"\n"
      "      fi\n"
      "    fi ;;\n"
      "  update) : > " abs-work "/updated ;;\n"
      "  fetch)\n"
      "    [ \"${STUB_FETCH-}\" != none ] || exit 0\n"
      "    shift\n"
      "    for a; do\n"
      "      case $a in -*) continue ;; esac\n"
      "      c=$CABAL_DIR/packages/hackage.haskell.org/${a%-*}/${a##*-}\n"
      "      mkdir -p \"$c\" && cp \"$STUB_TARS/$a.tar.gz\" \"$c/\" || exit 1\n"
      "    done ;;\n"
      "esac\n"
      "exit 0\n")))
  'replace)
(setup! (string-append "chmod +x " stub))

;; The lines of the stub's log, each with a space added (so a word at
;; the end is " word "). '() if there is no log.
(define (log-lines)
  (if (file-exists? cabal-log)
      (map (lambda (l) (string-append l " ")) (split-lines (slurp cabal-log)))
      '()))

;; The logged lines for cabal subcommand sub.
(define (cabal-calls sub)
  (filter (lambda (l) (contains? l (string-append " unset " sub " "))) (log-lines)))

;; The logged builds that are not the deps step or a dry run.
(define (timed-builds)
  (filter (lambda (l) (not (or (contains? l " --only-dependencies ")
                               (contains? l " --dry-run "))))
          (cabal-calls "build")))

;; Runs the script with stub-env, env and args, on a fresh log.
(define (stub-run env args)
  (setup! (string-append "rm -f " cabal-log " " work "/updated"))
  (bench-suite (string-append stub-env " " env) args))

;; The B row of out as fields, '() if out is not one line.
(define (b-fields out)
  (let ([lines (split-lines out)])
    (if (= 1 (length lines)) (split-tabs (car lines)) '())))

;; fetch: the deps step fails offline, then passes online: no update.
(let-values ([(status out err) (stub-run "STUB_DEPS=fail" "fetch cabal-group")])
  (unless (no-setup? err)
    (check-equal! "fetch cabal: status 0" 0 status)
    (check! "fetch cabal: fetched" (contains? err "cabal-group/p: fetched"))
    (let ([prefix (string-append abs-work "/cabal unset ")]
          [online (filter (lambda (l) (not (contains? l " --offline ")))
                          (cabal-calls "build"))])
      (check! "fetch cabal: CABAL_DIR absolute, CABAL_CONFIG unset"
              (and (pair? (log-lines))
                   (for-all (lambda (l) (starts-with? l prefix)) (log-lines))))
      (check-equal! "fetch cabal: no update" 0 (length (cabal-calls "update")))
      (check-equal! "fetch cabal: one online build" 1 (length online))
      (when (= 1 (length online))
        (check! "fetch cabal: build flags"
                (for-all (lambda (f) (contains? (car online) f))
                         '(" build --only-dependencies all -j " " --disable-shared "
                           " --disable-executable-dynamic ")))
        (check! "fetch cabal: deps of all, not exe:p"
                (not (contains? (car online) " exe:p ")))))))

;; The first online deps step fails: update, then the deps online again.
(let-values ([(status out err) (stub-run "STUB_DEPS=fail STUB_ONLINE=update"
                                         "fetch cabal-group")])
  (unless (no-setup? err)
    (check-equal! "fetch needs update: status 0" 0 status)
    (check! "fetch needs update: fetched" (contains? err "cabal-group/p: fetched"))
    (check-equal! "fetch needs update: offline, online, update, online"
                  '(offline online update online)
                  (filter (lambda (x) x)
                          (map (lambda (l)
                                 (cond [(contains? l " unset update ") 'update]
                                       [(not (contains? l " unset build ")) #f]
                                       [(contains? l " --offline ") 'offline]
                                       [else 'online]))
                               (log-lines))))))

(let-values ([(status out err) (stub-run "STUB_DEPS=fail" "fetch cabal-two")])
  (unless (no-setup? err)
    (check-equal! "fetch two cabal: status 0" 0 status)
    (check-equal! "fetch two cabal: no update" 0 (length (cabal-calls "update")))
    (check! "fetch two cabal: both fetched"
            (and (contains? err "cabal-two/p: fetched")
                 (contains? err "cabal-two/q: fetched")))))

(let-values ([(status out err) (stub-run "STUB_DEPS=fail STUB_ONLINE=update"
                                         "fetch cabal-two")])
  (unless (no-setup? err)
    (check-equal! "fetch two cabal, needs update: status 0" 0 status)
    (check-equal! "fetch two cabal, needs update: one update" 1
                  (length (cabal-calls "update")))
    (check! "fetch two cabal, needs update: both fetched"
            (and (contains? err "cabal-two/p: fetched")
                 (contains? err "cabal-two/q: fetched")))))

(let-values ([(status out err) (stub-run "" "fetch cabal-group")])
  (unless (no-setup? err)
    (check-equal! "fetch up to date: status 0" 0 status)
    (check! "fetch up to date: says so" (contains? err "up to date offline"))
    (check-equal! "fetch up to date: no update" 0 (length (cabal-calls "update")))
    (check! "fetch up to date: offline only"
            (for-all (lambda (l) (contains? l " --offline ")) (cabal-calls "build")))))

(let-values ([(status out err) (stub-run "BENCH_OFFLINE=1" "fetch cabal-group")])
  (check-equal! "offline fetch cabal: status 2" 2 status)
  (check! "offline fetch cabal: cabal not run" (not (file-exists? cabal-log))))

;; build, one round: the deps step, the dry run, the build, the no-op.
;; Each cabal call gets the hc shim (D190), whose real is BENCH_HC.
(define stub-build (string-append abs-work "/build/cabal-group/p"))
(define stub-shim (string-append abs-work "/build/cabal-group/.hc/ghc"))
(let-values ([(status out err) (stub-run "BENCH_BUILD_RUNS=1" "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "build cabal stub: status 0" 0 status)
    (unless (= 0 status) (printf "build cabal stub stderr:\n~a" err))
    (let ([fields (b-fields out)])
      (check-equal! "build cabal stub: a B row" 12 (length fields))
      (when (= 12 (length fields))
        (check! "build cabal stub: noop_s and plan_s are numbers"
                (and (number? (string->number (list-ref fields 6)))
                     (number? (string->number (list-ref fields 7)))))
        (check-equal! "build cabal stub: no compile_jn_s" "-" (list-ref fields 8))))
    (let ([builds (cabal-calls "build")] [timed (timed-builds)])
      (check-equal! "build cabal stub: four builds" 4 (length builds))
      (check! "build cabal stub: all offline"
              (for-all (lambda (b) (contains? b " --offline ")) builds))
      (check! "build cabal stub: compiler and build dir"
              (for-all (lambda (b)
                         (and (contains? b (string-append " --with-compiler=" stub-shim " "))
                              (contains? b (string-append " --builddir=" stub-build
                                                          "/dist "))))
                       builds))
      (check-equal! "build cabal stub: list-bin too" 1 (length (cabal-calls "list-bin")))
      (let ([calls (append builds (cabal-calls "list-bin"))])
        (check! "build cabal stub: the shim in every call"
                (and (= 5 (length calls))
                     (for-all (lambda (l)
                                (contains? l (string-append " --with-compiler=" stub-shim " ")))
                              calls))))
      (check! "build cabal stub: the shim's real is BENCH_HC"
              (contains? (slurp-or-empty stub-shim) "real='/bin/true'"))
      ;; The deps step targets all, so local libs are left out.
      (let ([deps (filter (lambda (b) (contains? b " --only-dependencies ")) builds)])
        (check-equal! "build cabal stub: one deps step" 1 (length deps))
        (when (= 1 (length deps))
          (check! "build cabal stub: deps step args"
                  (contains? (car deps) " build --offline --only-dependencies all -j "))
          (check! "build cabal stub: deps step not exe:p"
                  (not (contains? (car deps) " exe:p ")))))
      (check-equal! "build cabal stub: build and no-op" 2 (length timed))
      (when (= 2 (length timed))
        (check! "build cabal stub: -j1" (contains? (car timed) " -j1 --ghc-options=-j1 "))
        (check-equal! "build cabal stub: the no-op has the build's flags"
                      (car timed) (cadr timed))))
    (check! "build cabal stub: executable copied"
            (file-exists? (string-append stub-build "/p")))
    (let ([tsv (slurp-or-empty (string-append stub-build "/build.tsv"))])
      (check! "build cabal stub: I cabal"
              (contains? tsv (string-append "\tcabal\t" stub "\n")))
      (check! "build cabal stub: I shape" (contains? tsv "\tshape\tcabal\n"))
      (check! "build cabal stub: I jobs" (contains? tsv "\tjobs\t-\n")))))

(let-values ([(status out err)
              (stub-run "BENCH_BUILD_RUNS=1 BENCH_JOBS=2" "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "cabal BENCH_JOBS: status 0" 0 status)
    (let ([fields (b-fields out)])
      (check! "cabal BENCH_JOBS: compile_jn_s is a number"
              (and (= 12 (length fields)) (number? (string->number (list-ref fields 8))))))
    (check! "cabal BENCH_JOBS: a -j2 build"
            (exists (lambda (b) (contains? b " -j2 --ghc-options=-j2 "))
                    (timed-builds)))))

(let-values ([(status out err)
              (stub-run "BENCH_BUILD_RUNS=1 STUB_OUTSIDE=1" "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "list-bin outside: status 1" 1 status)
    (check! "list-bin outside: refused"
            (contains? err "no executable from cabal list-bin"))))

(let-values ([(status out err)
              (stub-run "BENCH_BUILD_RUNS=1 STUB_GROW=1" "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "store grows: status 1" 1 status)
    (check! "store grows: says so" (contains? err "added to the store"))))
(setup! (string-append "rm -rf " work "/cabal/store"))

;; A first build makes the store's package.db and incoming (the deps
;; step had nothing to build): not a package, the build passes.
(let-values ([(status out err)
              (stub-run "BENCH_BUILD_RUNS=1 STUB_DB=1" "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "store gets package.db: status 0" 0 status)
    (check! "store gets package.db: not a store package"
            (not (contains? err "added to the store")))))
(setup! (string-append "rm -rf " work "/cabal/store"))

(let-values ([(status out err) (stub-run "STUB_DEPS=fail" "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "deps fail: status 1" 1 status)
    (check! "deps fail: says so" (contains? err "dependencies not in the store"))
    (check! "deps fail: bench-fetch" (contains? err "make bench-fetch"))))

(let-values ([(status out err)
              (stub-run (string-append "STUB_DEPS=sleep BENCH_FETCH_TIMEOUT=1"
                                       " BENCH_TIMEOUT_CMD='timeout -k 1'")
                        "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "deps timeout: status 1" 1 status)
    (check! "deps timeout: says so" (contains? err "dependencies: timed out"))))

(let-values ([(status out err) (stub-run "" "build cabal-opts")])
  (unless (no-setup? err)
    (check-equal! "cabal project with hc-opts: status 1" 1 status)
    (check! "cabal project with hc-opts: message" (contains? err "hc-opts"))))

;; Refused before cabal runs, by build and by fetch.
(for-each
 (lambda (entry)
   (let ([group (car entry)] [message (cadr entry)])
     (for-each
      (lambda (verb)
        (let-values ([(status out err)
                      (stub-run "" (string-append verb " " group))])
          (unless (no-setup? err)
            (let ([name (string-append verb " " group)])
              (check-equal! (string-append name ": status 1") 1 status)
              (check! (string-append name ": message") (contains? err message))
              (check! (string-append name ": cabal not run")
                      (null? (cabal-calls "build")))))))
      '("build" "fetch"))))
 '(("cabal-srp" "no source-repository-package") ("cabal-imp" "no import:")))

;; fetch: an offline deps step that times out fails, and goes no further.
(let-values ([(status out err)
              (stub-run (string-append "STUB_DEPS=sleep BENCH_FETCH_TIMEOUT=1"
                                       " BENCH_TIMEOUT_CMD='timeout -k 1'")
                        "fetch cabal-group")])
  (unless (no-setup? err)
    (check-equal! "fetch deps timeout: status 1" 1 status)
    (check! "fetch deps timeout: says so" (contains? err "offline deps step timed out"))
    (check-equal! "fetch deps timeout: no update" 0 (length (cabal-calls "update")))))

;; fetch: the online deps step always fails. p: online, update, online
;; again. q: the update is done, so no retry. One update in all.
(let-values ([(status out err) (stub-run "STUB_DEPS=fail STUB_ONLINE=fail"
                                         "fetch cabal-two")])
  (unless (no-setup? err)
    (check-equal! "fetch online fails: status 1" 1 status)
    (check-equal! "fetch online fails: one update" 1 (length (cabal-calls "update")))
    (check-equal! "fetch online fails: three online builds" 3
                  (length (filter (lambda (l) (not (contains? l " --offline ")))
                                  (cabal-calls "build"))))
    (check! "fetch online fails: both fail"
            (and (contains? err "cabal-two/p: FAIL (fetch failed)")
                 (contains? err "cabal-two/q: FAIL (fetch failed)")))))

;; fetch: an online deps step that times out fails, with no update.
(let-values ([(status out err)
              (stub-run (string-append "STUB_DEPS=fail STUB_ONLINE=sleep"
                                       " BENCH_FETCH_TIMEOUT=1"
                                       " BENCH_TIMEOUT_CMD='timeout -k 1'")
                        "fetch cabal-group")])
  (unless (no-setup? err)
    (check-equal! "fetch online timeout: status 1" 1 status)
    (check! "fetch online timeout: says so" (contains? err "fetch timed out"))
    (check-equal! "fetch online timeout: no update" 0 (length (cabal-calls "update")))))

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

(let-values ([(status out err)
              (rows "B" "3.0 1.0 0.5 900 0.2 1 2 1 2 0.5\\n1.0 0.2 0.1 10000 0.4 3 4 1 0 0.5\\n")])
  (check-equal! "B medians" "2.000\t0.900\t5450\t0.300\t2.000\t3.000\t1.000\t1.000\t0.500\n"
                out))

(let-values ([(status out err)
              (rows "B" "3.0 1.0 0.5 900 - 1 - - - -\\n1.0 0.2 0.1 10000 0.4 3 - - - -\\n")])
  (check-equal! "B medians with -" "2.000\t0.900\t5450\t-\t2.000\t-\t-\t-\t-\n" out))

;; hc, cabal and probe: each a median of the rounds' values. Rounds
;; (wall, hc, cabal): (3, 1, 2), (1, 0.8, 0.2), (2, 1.9, 0.1). cabal_s
;; is 0.2, not compile_s - hc_s (2 - 1).
(let-values ([(status out err)
              (rows "B" (string-append "3.0 1.0 0.5 900 0.2 1 - 1 2 0.5\\n"
                                       "1.0 0.2 0.1 10000 0.4 3 - 0.8 0.2 0.1\\n"
                                       "2.0 0.3 0.1 5000 0.3 2 - 1.9 0.1 0.3\\n"))])
  (check-equal! "B medians of hc, cabal, probe"
                "2.000\t0.400\t5000\t0.300\t2.000\t-\t1.000\t0.200\t0.300\n" out))

;;; The single samples: BS rows and build_affinity (stub cabal)

;; This process's Cpus_allowed_list, as the runner reads it.
(define my-affinity
  (let-values ([(status out err)
                (run-capture (string-append "sed -n 's/^Cpus_allowed_list:[[:space:]]*//p'"
                                            " /proc/self/status"))])
    (if (string=? out "") "unknown" (car (split-lines out)))))

;; Three rounds with -j2: still one B row on stdout; build.tsv has three
;; BS rows, i 1 2 3, and their medians are the B row.
(let-values ([(status out err)
              (stub-run "BENCH_BUILD_RUNS=3 BENCH_JOBS=2" "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "BS: status 0" 0 status)
    (check-equal! "BS: one B row on stdout" 12 (length (b-fields out)))
    (let* ([tsv (slurp-or-empty (string-append stub-build "/build.tsv"))]
           [bs-rows (tagged tsv "BS")]
           [b (tagged tsv "B")])
      (check-equal! "BS: three rows" 3 (length bs-rows))
      (check! "BS: 14 fields each" (for-all (lambda (f) (= 14 (length f))) bs-rows))
      (check-equal! "BS: group, prog, i"
                    '(("BS" "cabal-group" "p" "1") ("BS" "cabal-group" "p" "2")
                      ("BS" "cabal-group" "p" "3"))
                    (map (lambda (f) (list-head f 4)) bs-rows))
      (when (and (= 1 (length b)) (= 3 (length bs-rows))
                 (for-all (lambda (f) (= 14 (length f))) bs-rows))
        (let-values ([(st medians e)
                      (rows "B" (join-with (map (lambda (f) (join-with (list-tail f 4) " "))
                                                bs-rows)
                                           "\\n"))])
          (check-equal! "BS: the medians are the B row"
                        (string-append (join-with (list-tail (car b) 3) "\t") "\n") medians)))
      (check! "BS: after the B row"
              (let ([lines (split-lines tsv)])
                (and (>= (length lines) 4)
                     (starts-with? (list-ref lines (- (length lines) 4)) "B\t"))))
      (check! "BS: I build_affinity"
              (contains? tsv (string-append "\tbuild_affinity\t" my-affinity "\n"))))))

;; Under taskset -c 0 the build_affinity is 0 (if taskset can run here).
(when (= 0 (system "taskset -c 0 true >/dev/null 2>&1"))
  (setup! (string-append "rm -f " cabal-log))
  (let-values ([(status out err)
                (run-capture (string-append bench-clean-env " " stub-env
                                            " BENCH_BUILD_RUNS=1 taskset -c 0"
                                            " sh tools/bench-suite.sh build cabal-group"))])
    (unless (no-setup? err)
      (check-equal! "taskset: status 0" 0 status)
      (check! "taskset: build_affinity 0"
              (contains? (slurp-or-empty (string-append stub-build "/build.tsv"))
                         "\tbuild_affinity\t0\n")))))

;;; cabal's own cost (D190): the hc shims, hc_s, cabal_s, probe_s

;; A fake compiler: --numeric-version prints 9.9 after 0.1 s; --make
;; and @file take 0.3 s, and with STUB_NEST also run $STUB_WRAP
;; --numeric-version (that never nests: no loop). ghc-pkg takes 0.1 s.
(define hc-bin (string-append abs-work "/stub-bin"))
(define hc-fake (string-append hc-bin "/ghc"))
(define (put-exe! path text)
  (call-with-output-file path (lambda (p) (put-string p text)) 'replace)
  (setup! (string-append "chmod +x " path)))
(setup! (string-append "mkdir -p " hc-bin))
(put-exe! hc-fake
          (string-append
           "#!/bin/sh\n"
           "case $1 in\n"
           "  --numeric-version) sleep 0.1; echo 9.9 ;;\n"
           "  --make|@*)\n"
           "    sleep 0.3\n"
           "    [ -z \"${STUB_NEST-}\" ] || \"$STUB_WRAP\" --numeric-version > /dev/null ;;\n"
           "esac\n"
           "exit 0\n"))
(put-exe! (string-append hc-bin "/ghc-pkg") "#!/bin/sh\nsleep 0.1\n")

;; Runs build cabal-group, one round, with the fake compiler and STUB_HC.
(define (hc-run env)
  (stub-run (string-append "BENCH_BUILD_RUNS=1 STUB_HC=1 BENCH_HC=" hc-fake " " env)
            "build cabal-group"))

;; hc_s cabal_s probe_s of a B row as numbers (#f if not).
(define (hc-cols fields)
  (if (= 12 (length fields))
      (map string->number (list-tail fields 9))
      '(#f #f #f)))
(define (in? v lo hi) (and v (<= lo v) (<= v hi)))

;; Logged: --numeric-version 0.1 (probe), @x.rsp 0.3 (make), ghc-pkg
;; 0.1 (pkg); the stub's own 0.2 s is cabal's.
(let-values ([(status out err) (hc-run "")])
  (unless (no-setup? err)
    (check-equal! "hc shim: status 0" 0 status)
    (unless (= 0 status) (printf "hc shim stderr:\n~a" err))
    (let* ([fields (b-fields out)]
           [c (and (= 12 (length fields)) (string->number (list-ref fields 3)))])
      (apply
       (lambda (hc cabal probe)
         (check! "hc shim: hc_s in [0.5, 0.75]" (in? hc 0.5 0.75))
         (check! "hc shim: probe_s in [0.2, 0.35]" (in? probe 0.2 0.35))
         (check! "hc shim: cabal_s >= 0.15" (in? cabal 0.15 1e9))
         (check! "hc shim: compile_s = hc_s + cabal_s"
                 (and c hc cabal (<= (abs (- c hc cabal)) 0.02))))
       (hc-cols fields)))
    (let ([log (slurp-or-empty (string-append stub-build "/hc.log"))])
      (check-equal! "hc shim: hc.log roles" '("probe" "make" "pkg")
                    (map (lambda (l) (car (split-tabs l))) (split-lines log))))
    (check! "hc shim: I hc_pkg"
            (contains? (slurp-or-empty (string-append stub-build "/build.tsv"))
                       (string-append "\thc_pkg\t" hc-bin "/ghc-pkg\n")))))

;; A nested call (the compiler runs the shim) is not counted again.
(let-values ([(status out err) (hc-run (string-append "STUB_NEST=1 STUB_WRAP=" stub-shim))])
  (unless (no-setup? err)
    (check-equal! "hc nested: status 0" 0 status)
    (apply (lambda (hc cabal probe)
             (check! "hc nested: hc_s in [0.5, 0.75]" (in? hc 0.5 0.75))
             (check! "hc nested: probe_s in [0.2, 0.35]" (in? probe 0.2 0.35)))
           (hc-cols (b-fields out)))))

;; Two compiler calls at once: the program fails.
(let-values ([(status out err) (hc-run "STUB_PAR=1")])
  (unless (no-setup? err)
    (check-equal! "hc overlap: status 1" 1 status)
    (check! "hc overlap: says so"
            (and (contains? err "overlap") (contains? err "hc.log")))))

;; The caller's VHC_HC_IN and VHC_HC_LOG are dropped.
(define hc-x (string-append abs-work "/hc-x.log"))
(setup! (string-append "rm -f " hc-x))
(let-values ([(status out err) (hc-run (string-append "VHC_HC_IN=1 VHC_HC_LOG=" hc-x))])
  (unless (no-setup? err)
    (check-equal! "hc env: status 0" 0 status)
    (check! "hc env: hc_s > 0" (in? (car (hc-cols (b-fields out))) 0.01 1e9))
    (check! "hc env: the caller's log not written" (not (file-exists? hc-x)))))

;; A BENCH_HC that is a shim (a copy, outside .hc; its real is the fake
;; compiler, so no loop) is refused.
(define hc-copy (string-append abs-work "/stub-copy/ghc"))
;; A shim from .hc as BENCH_HC: refused before .hc is made again (by the
;; marker grep, before the .hc dir check). Short timeouts: without the
;; refusal the shim's real would be itself.
(let-values ([(status out err)
              (stub-run (string-append "BENCH_BUILD_RUNS=1 BENCH_TIMEOUT=10"
                                       " BENCH_FETCH_TIMEOUT=10 BENCH_HC=" stub-shim)
                        "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "hc shim in .hc as BENCH_HC: status 2" 2 status)
    (check! "hc shim in .hc as BENCH_HC: says so"
            (contains? err (string-append "build: " stub-shim " is an hc wrapper")))))
(setup! (string-append "mkdir -p " abs-work "/stub-copy && cp " stub-shim " " hc-copy))
(let-values ([(status out err)
              (stub-run (string-append "BENCH_BUILD_RUNS=1 BENCH_HC=" hc-copy)
                        "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "hc shim as BENCH_HC: status 2" 2 status)
    (check! "hc shim as BENCH_HC: says so" (contains? err "hc wrapper"))))
;; The same for step0 and run: refused right after the setup. The
;; copy's real is the fake compiler, so even without the refusal no
;; loop.
(for-each
 (lambda (verb)
   (let-values ([(status out err)
                 (stub-run (string-append "BENCH_BUILD_RUNS=1 BENCH_TIMEOUT=10 BENCH_FETCH_TIMEOUT=10"
                                          " BENCH_HC=" hc-copy " GHC=" hc-copy)
                           (string-append verb " cabal-group"))])
     (unless (no-setup? err)
       (check-equal! (string-append "hc shim as BENCH_HC, " verb ": status 2") 2 status)
       (check! (string-append "hc shim as BENCH_HC, " verb ": says so")
               (contains? err (string-append verb ": " hc-copy " is an hc wrapper"))))))
 '("step0" "run"))

;; No compiler call logged (the shim bypassed): the program fails.
(let-values ([(status out err) (stub-run "BENCH_BUILD_RUNS=1 STUB_NOHC=1" "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "hc log empty: status 1" 1 status)
    (check! "hc log empty: says so" (contains? err "no compiler call in"))))

;; A ' in BENCH_HC's path is refused (the shim quotes it).
(define hc-quote-dir (string-append abs-work "/stub-q'x"))
(setup! (string-append "rm -rf \"" hc-quote-dir "\" && mkdir -p \"" hc-quote-dir
                       "\" && cp " hc-fake " \"" hc-quote-dir "/ghc\""))
(let-values ([(status out err)
              (stub-run (string-append "BENCH_BUILD_RUNS=1 BENCH_HC=\"" hc-quote-dir "/ghc\"")
                        "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "hc quote: status 2" 2 status)
    (check! "hc quote: says so" (contains? err "build: a ' in "))))

;; cabal's guess near the compiler: the canonical dir first. stub-bin2/ghc
;; links to stub-real/ghc-9.9: stub-real/ghc-pkg-9.9 wins over
;; stub-bin2/ghc-pkg.
(define hc-real (string-append abs-work "/stub-real"))
(define hc-bin2 (string-append abs-work "/stub-bin2"))
(setup! (string-append "rm -rf " hc-real " " hc-bin2 " && mkdir -p " hc-real " " hc-bin2
                       " && cp " hc-fake " " hc-real "/ghc-9.9"
                       " && ln -s " hc-real "/ghc-9.9 " hc-bin2 "/ghc"))
(put-exe! (string-append hc-real "/ghc-pkg-9.9") "#!/bin/sh\nsleep 0.1\n")
(put-exe! (string-append hc-bin2 "/ghc-pkg") "#!/bin/sh\nsleep 0.1\n")
(let-values ([(status out err)
              (stub-run (string-append "BENCH_BUILD_RUNS=1 STUB_HC=1 BENCH_HC=" hc-bin2 "/ghc")
                        "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "hc guess: status 0" 0 status)
    (check! "hc guess: ghc-pkg from the canonical dir"
            (contains? (slurp-or-empty (string-append abs-work "/build/cabal-group/.hc/ghc-pkg"))
                       (string-append "real='" hc-real "/ghc-pkg-9.9'")))
    (check! "hc guess: the ghc shim's real is BENCH_HC"
            (contains? (slurp-or-empty stub-shim) (string-append "real='" hc-bin2 "/ghc'")))
    (check! "hc guess: I hc_pkg"
            (contains? (slurp-or-empty (string-append stub-build "/build.tsv"))
                       (string-append "\thc_pkg\t" hc-real "/ghc-pkg-9.9\n")))))

;;; Settings are checked before the empty-group exit

(for-each
 (lambda (setting)
   (let-values ([(status out err) (bench-suite setting "build none")])
     (check-equal! (string-append setting ": status 2") 2 status)))
 '("BENCH_RUNS=0" "BENCH_BUILD_RUNS=x" "BENCH_TIMEOUT=" "BENCH_MODE=fast"
   "BENCH_OUT='a b'" "BENCH_CABAL_DIR='a b'" "BENCH_BUILD_DIR='a b'"
   "BENCH_OFFLINE=x" "BENCH_JOBS=0" "BENCH_FETCH_TIMEOUT=x"))

;;; The Makefile wiring

(let-values ([(status out err) (make "bench-build GROUP=none")])
  (check-equal! "make bench-build GROUP=none: status 0" 0 status)
  (check! "make bench-build GROUP=none: says no programs"
          (contains? err "no programs")))

(let-values ([(status out err) (make "bench-step0 GROUP=none")])
  (check-equal! "make bench-step0 GROUP=none: status 0" 0 status)
  (check! "make bench-step0 GROUP=none: says no programs" (contains? err "no programs")))

(let-values ([(status out err) (make "bench-run")])
  (check! "make bench-run without GROUP: fails" (not (= 0 status)))
  (check! "make bench-run without GROUP: message" (contains? err "GROUP is needed")))

(let-values ([(status out err) (make "bench-build GROUP=group PROGS='p*'")])
  (check-equal! "make PROGS with a glob: status 2" 2 status)
  (check! "make PROGS with a glob: message" (contains? err "bad program name")))

;;; Group b: the pins (check_b), the markers, the I rows, the upstream
;;; fetch. b/ok has upstream foo-1.0, b/plain has none, b/bad has no
;;; cabal.project.

(define bdir (string-append work "/b"))
(define bok (string-append bdir "/ok"))
(define b-tars (string-append abs-work "/b-tars"))
(define foo-cache (string-append work "/cabal/packages/hackage.haskell.org/foo/1.0"))
(define bs "2026-11-04T00:00:00Z")
(define bt "2026-11-03T23:49:00Z")

;; Writes text to path, making its dir.
(define (put! path text)
  (setup! (string-append "mkdir -p $(dirname " path ")"))
  (call-with-output-file path (lambda (p) (put-string p text)) 'replace))

(setup! (string-append "mkdir -p " work "/b-src/foo-1.0 " b-tars
                       " && echo 'name: foo' > " work "/b-src/foo-1.0/foo.cabal"
                       " && tar -czf " b-tars "/foo-1.0.tar.gz -C " work "/b-src foo-1.0"))
(define foo-sha
  (let-values ([(status out err)
                (run-capture (string-append "sha256sum " b-tars "/foo-1.0.tar.gz"))])
    (substring out 0 64)))
(define ok-tsv (string-append "hackage\tfoo\t1.0\t" foo-sha "\n"))
(define project
  (string-append "packages: .\n          upstream/foo-1.0/\nindex-state: " bs
                 "\ntests: False\n"))
(define (freeze t)
  (string-append "constraints: any.base ==4.22.0.0\nindex-state: hackage.haskell.org "
                 t "\n"))
(define benv (string-append root " BENCH_BUILD_DIR=" work "/build BENCH_CABAL_DIR="
                            work "/cabal"))

;; The good b group, ok imported, foo in the cache.
(define (b-reset!)
  (setup! (string-append "rm -rf " bok "/upstream " bok "/cabal.project.local"
                         " && mkdir -p " foo-cache " " bdir "/bad"
                         " && cp " b-tars "/foo-1.0.tar.gz " foo-cache))
  (put! (string-append bdir "/index-state") (string-append bs "\n"))
  (for-each (lambda (p)
              (put! (string-append bdir "/" p "/SOURCE") "x\n")
              (put! (string-append bdir "/" p "/args") "norm\n")
              (put! (string-append bdir "/" p "/cabal.project") project)
              (put! (string-append bdir "/" p "/cabal.project.freeze") (freeze bt)))
            '("ok" "plain"))
  (put! (string-append bdir "/bad/SOURCE") "x\n")
  (put! (string-append bok "/upstream.tsv") ok-tsv)
  (let-values ([(status out err)
                (run-capture (string-append bench-clean-env " " benv
                                            " sh tools/bench-import.sh import b ok"))])
    (check-equal! "b setup: import" 0 status)))
(b-reset!)

(define (b-digest)
  (let-values ([(status out err)
                (run-capture (string-append bench-clean-env " " root
                                            " sh tools/bench-import.sh digest b ok"))])
    out))
(define (marker) (slurp-or-empty (string-append bok "/upstream/.import")))
(define ok-tsv5 (string-append "hackage\tfoo\t1.0\t" foo-sha "\t-\n"))
(define b-env (string-append "GHC=/bin/true STUB_TARS=" b-tars))

;; build: the I rows.
(let-values ([(status out err) (stub-run (string-append b-env " BENCH_BUILD_RUNS=1")
                                         "build b ok")])
  (unless (no-setup? err)
    (check-equal! "b build: status 0" 0 status)
    (unless (= 0 status) (printf "b build stderr:\n~a" err))
    (check-equal! "b build: a B row" 12 (length (b-fields out)))
    (let ([tsv (slurp-or-empty (string-append work "/build/b/ok/build.tsv"))])
      (check! "b build: I index_state" (contains? tsv (string-append "\tindex_state\t" bs "\n")))
      (check! "b build: I freeze_index_state"
              (contains? tsv (string-append "\tfreeze_index_state\t" bt "\n")))
      (check! "b build: I upstream" (contains? tsv "\tupstream\tfoo-1.0\n"))
      (check! "b build: I upstream_digest"
              (contains? tsv (string-append "\tupstream_digest\t" (b-digest)))))))

;; run: a build with other pins is refused. Each entry: what, then a
;; setup command (on a good build of ok).
(define ok-stamp (string-append work "/build/b/ok/build.tsv"))
(setup! (string-append "cp " ok-stamp " " work "/ok-stamp"))
(for-each
 (lambda (e)
   (setup! (string-append "cp " work "/ok-stamp " ok-stamp))
   (setup! (cadr e))
   (let-values ([(status out err) (stub-run b-env "run b ok")])
     (unless (no-setup? err)
       (check-equal! (string-append "b run, " (car e) ": status 1") 1 status)
       (check! (string-append "b run, " (car e) ": message")
               (contains? err "built with other upstream or index-state: make bench-build"))))
   (b-reset!))
 (list
  (list "other freeze T"
        (string-append "sed -i 's/23:49:00Z/23:50:00Z/' " bok "/cabal.project.freeze"))
  (list "other upstream"
        (string-append "sed -i 's/\tupstream\tfoo-1.0$/\tupstream\tfoo-0.9/' " ok-stamp))
  (list "other index_state"
        (string-append "sed -i 's/\tindex_state\t.*$/\tindex_state\tx/' " ok-stamp))
  (list "other upstream files"
        (string-append "printf 'hackage\\tfoo\\t1.0\\t" foo-sha "\\t-\\n' > "
                       bok "/upstream.tsv && " bench-clean-env " " benv
                       " sh tools/bench-import.sh import b ok >/dev/null"))))

;; A freeze with T = S is fine. plain has no upstream.
(put! (string-append bok "/cabal.project.freeze") (freeze bs))
(let-values ([(status out err) (stub-run (string-append b-env " BENCH_BUILD_RUNS=1")
                                         "build b ok plain")])
  (unless (no-setup? err)
    (check-equal! "b T = S: status 0" 0 status)
    (let ([tsv (slurp-or-empty (string-append work "/build/b/plain/build.tsv"))])
      (check! "b plain: I upstream -" (contains? tsv "\tupstream\t-\n"))
      (check! "b plain: I upstream_digest -" (contains? tsv "\tupstream_digest\t-\n")))))
(b-reset!)

;; Each refusal: status 2, the message, cabal not run, for build, run
;; and record. Each entry: what, a setup command, the program, the message.
(define in-ok (lambda (f) (string-append bok "/" f)))
(for-each
 (lambda (e)
   (let ([what (car e)] [cmd (cadr e)] [prog (caddr e)] [msg (cadddr e)])
     (setup! cmd)
     (for-each
      (lambda (verb)
        (let-values ([(status out err)
                      (stub-run b-env (string-append verb " b " prog))])
          (let ([name (string-append "b " verb ", " what)])
            (check-equal! (string-append name ": status 2") 2 status)
            (check! (string-append name ": message") (contains? err msg))
            (check! (string-append name ": cabal not run") (null? (log-lines))))))
      '("build" "run" "record"))
     (b-reset!)))
 (list
  (list "no index-state" (string-append "sed -i '/index-state/d' " (in-ok "cabal.project"))
        "ok" (string-append "/b/ok/cabal.project: want one line 'index-state: " bs
                            "' (from " work "/b/index-state)"))
  (list "other index-state"
        (string-append "sed -i 's/2026-11-04/2026-11-05/' " (in-ok "cabal.project"))
        "ok" "/b/ok/cabal.project: want one line 'index-state: ")
  (list "two index-states"
        (string-append "echo 'index-state: " bs "' >> " (in-ok "cabal.project"))
        "ok" "/b/ok/cabal.project: want one line 'index-state: ")
  (list "a per-repo index-state"
        (string-append "sed -i 's/^index-state: /index-state: hackage.haskell.org /' "
                       (in-ok "cabal.project"))
        "ok" "/b/ok/cabal.project: want one line 'index-state: ")
  (list "no freeze" (string-append "rm " (in-ok "cabal.project.freeze"))
        "ok" "/b/ok/cabal.project.freeze is missing: run cabal freeze (bench/b/README.md)")
  (list "freeze after S"
        (string-append "sed -i 's/23:49:00Z/00:00:01Z/; s/11-03/11-04/' "
                       (in-ok "cabal.project.freeze"))
        "ok" (string-append "/b/ok/cabal.project.freeze: index-state is 'index-state:"
                            " hackage.haskell.org 2026-11-04T00:00:01Z', want"
                            " 'hackage.haskell.org T' with T at most " bs
                            " and less than a day before it: run cabal freeze again"))
  (list "freeze a day before S"
        (string-append "sed -i 's/23:49:00Z/00:00:00Z/' " (in-ok "cabal.project.freeze"))
        "ok" "index-state is 'index-state: hackage.haskell.org 2026-11-03T00:00:00Z'")
  (list "no freeze index-state"
        (string-append "sed -i '/index-state/d' " (in-ok "cabal.project.freeze"))
        "ok" "/b/ok/cabal.project.freeze: index-state is 'none'")
  (list "a bare freeze index-state"
        (string-append "sed -i 's/hackage.haskell.org //' " (in-ok "cabal.project.freeze"))
        "ok" (string-append "index-state is 'index-state: " bt "'"))
  (list "two freeze index-states"
        (string-append "echo 'index-state: hackage.haskell.org " bt "' >> "
                       (in-ok "cabal.project.freeze"))
        "ok" "/b/ok/cabal.project.freeze: 2 index-state lines, want one: run cabal freeze again")
  (list "cabal.project.local" (string-append "echo x > " (in-ok "cabal.project.local"))
        "ok" "/b/ok/cabal.project.local: not allowed in group b (it overrides the freeze)")
  (list "no cabal.project" "true"
        "bad" "/b/bad: no cabal.project: group b programs are cabal projects")
  (list "no index-state file" (string-append "rm " bdir "/index-state")
        "ok" "/b/index-state: want one line YYYY-MM-DDTHH:MM:SSZ")
  (list "a short index-state" (string-append "echo 2026-11-04 > " bdir "/index-state")
        "ok" "/b/index-state: want one line YYYY-MM-DDTHH:MM:SSZ")
  (list "a bad date" (string-append "echo 2026-02-30T00:00:00Z > " bdir "/index-state")
        "ok" "/b/index-state: want one line YYYY-MM-DDTHH:MM:SSZ")
  (list "no marker" (string-append "rm " (in-ok "upstream/.import"))
        "ok" "/b/ok/upstream/.import is missing: make bench-import GROUP=b")
  (list "no upstream/" (string-append "rm -r " (in-ok "upstream"))
        "ok" "/b/ok/upstream/.import is missing: make bench-import GROUP=b")
  (list "upstream.tsv edited" (string-append "echo >> " (in-ok "upstream.tsv"))
        "ok" "/b/ok/upstream is stale: make bench-import GROUP=b")))

;; PROGS: only the given programs are checked; list is not checked.
(let-values ([(status out err) (stub-run b-env "list b")])
  (check-equal! "list b, bad there: status 0" 0 status)
  (check-equal! "list b: programs" "bad\nok\nplain\n" out))

;; fetch.
(define (calls)
  (filter (lambda (x) x)
          (map (lambda (l)
                 (cond [(contains? l " unset update ") 'update]
                       [(contains? l " unset fetch --no-dependencies foo-1.0 ") 'fetch]
                       [(contains? l " unset fetch ") 'other-fetch]
                       [(contains? l " unset build ") 'build]
                       [(contains? l "deps with upstream/foo-1.0") 'upstream]
                       [else #f]))
               (log-lines))))
(let ([before (marker)])
  (let-values ([(status out err) (stub-run (string-append b-env " BENCH_OFFLINE=1")
                                           "fetch b ok")])
    (check-equal! "b fetch offline: status 2" 2 status)
    (check! "b fetch offline: cabal not run" (null? (log-lines)))
    (check-equal! "b fetch offline: upstream/ kept" before (marker))))

(setup! (string-append "rm -rf " foo-cache " " bok "/upstream"))
(let-values ([(status out err) (stub-run b-env "fetch b ok")])
  (unless (no-setup? err)
    (check-equal! "b fetch: status 0" 0 status)
    (unless (= 0 status) (printf "b fetch stderr:\n~a" err))
    (check-equal! "b fetch: update, fetch, import, deps" '(update fetch build upstream)
                  (calls))
    (check-equal! "b fetch: imported" (string-append "digest " (b-digest)) (marker))))

(put! (string-append bok "/upstream/sentinel") "s\n")
(let-values ([(status out err) (stub-run b-env "fetch b ok")])
  (unless (no-setup? err)
    (check-equal! "b fetch, all there: status 0" 0 status)
    (check-equal! "b fetch, all there: deps only" '(build upstream) (calls))
    (check! "b fetch, all there: no re-import"
            (file-exists? (string-append bok "/upstream/sentinel")))))

(put! (string-append bok "/upstream.tsv") ok-tsv5)
(let-values ([(status out err) (stub-run b-env "fetch b ok")])
  (unless (no-setup? err)
    (check-equal! "b fetch, stale: status 0" 0 status)
    (check-equal! "b fetch, stale: no cabal fetch" '(build upstream) (calls))
    (check! "b fetch, stale: re-imported"
            (not (file-exists? (string-append bok "/upstream/sentinel"))))
    (check-equal! "b fetch, stale: new marker" (string-append "digest " (b-digest)) (marker))))
(b-reset!)

(setup! (string-append "rm -rf " foo-cache " " bok "/upstream"))
(let-values ([(status out err) (stub-run (string-append b-env " STUB_FETCH=none")
                                         "fetch b ok")])
  (unless (no-setup? err)
    (check-equal! "b fetch, no tarball: status 1" 1 status)
    (check! "b fetch, no tarball: message"
            (and (contains? err "no ") (contains? err "/foo/1.0/foo-1.0.tar.gz")))
    (check-equal! "b fetch, no tarball: no deps step" '(update fetch) (calls))))
(b-reset!)

(setup! (string-append "sed -i '/index-state/d' " (in-ok "cabal.project")))
(let-values ([(status out err) (stub-run b-env "fetch b ok")])
  (check-equal! "b fetch, bad pin: status 2" 2 status)
  (check! "b fetch, bad pin: message" (contains? err "/b/ok/cabal.project: want one line"))
  (check! "b fetch, bad pin: cabal not run" (null? (log-lines))))
(b-reset!)

;; Through make: BENCH_ROOT reaches the runner, the checks run.
(let-values ([(status out err) (make (string-append root " bench-build GROUP=b"))])
  (check-equal! "make bench-build GROUP=b, bad: status 2" 2 status)
  (check! "make bench-build GROUP=b, bad: message"
          (contains? err "/b/bad: no cabal.project")))

;;; lint b: the pins and the rows only. No markers, no cabal.

(setup! (string-append "rm -r " bok "/upstream"))
(let-values ([(status out err) (stub-run b-env "lint b ok plain")])
  (check-equal! "lint b, no marker: status 0" 0 status)
  (check! "lint b: cabal not run" (null? (log-lines))))
(let-values ([(status out err) (stub-run b-env "lint b")])
  (check-equal! "lint b, bad there: status 2" 2 status)
  (check! "lint b, bad there: message" (contains? err "/b/bad: no cabal.project")))
(let-values ([(status out err) (stub-run b-env "lint group")])
  (check-equal! "lint group: status 2" 2 status)
  (check! "lint group: message" (contains? err "lint: group b only")))
(put! (string-append bok "/upstream.tsv") "hackage foo 1.0 x\n")
(let-values ([(status out err) (stub-run b-env "lint b ok")])
  (check-equal! "lint b, bad row: status 2" 2 status)
  (check! "lint b, bad row: message" (contains? err "upstream.tsv:1: unknown kind")))

;; fetch checks the rows first: no cabal update, fetch or build for a
;; bad row. Without the check, this hackage row with no tarball in the
;; cache would give an update and a cabal fetch.
(setup! (string-append "rm -rf " foo-cache))
(put! (string-append bok "/upstream.tsv") "hackage\tfoo\t1.0\tzz\n")
(let-values ([(status out err) (stub-run b-env "fetch b ok")])
  (unless (no-setup? err)
    (check-equal! "b fetch, bad row: status 1" 1 status)
    (check! "b fetch, bad row: message" (contains? err "upstream.tsv:1: bad sha256: zz"))
    (check-equal! "b fetch, bad row: no update, fetch or build" '() (calls))))
(b-reset!)

;;; fetch of a git row: a fake YCHR repo, no tarball, so no network.
;;; The deps step is the stub's.

(define gb (string-append work "/g-root/b"))
(define gychr (string-append work "/g-ychr"))
(define gygit
  (string-append "env -u GIT_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE"
                 " GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 git"
                 " -c user.name=t -c user.email=t@t -c commit.gpgsign=false"
                 " -c init.defaultBranch=main -C " gychr))
(put! (string-append gychr "/src/A.hs") "a1\n")
(setup! (string-append gygit " init -q && " gygit " add -A && " gygit " commit -q -m c1"))
(define gy1
  (let-values ([(status out err) (run-capture (string-append gygit " rev-parse HEAD"))])
    (substring out 0 40)))
(put! (string-append gb "/index-state") (string-append bs "\n"))
(put! (string-append gb "/g/SOURCE") "x\n")
(put! (string-append gb "/g/cabal.project")
      (string-append "packages: .\n          upstream/ychr/\nindex-state: " bs "\n"))
(put! (string-append gb "/g/cabal.project.freeze") (freeze bt))
(put! (string-append gb "/g/upstream.tsv") (string-append "git\tYCHR_DIR\t" gy1 "\tychr\n"))
(let-values ([(status out err)
              (stub-run (string-append b-env " BENCH_ROOT=" work "/g-root YCHR_DIR="
                                       abs-work "/g-ychr")
                        "fetch b g")])
  (unless (no-setup? err)
    (check-equal! "b fetch git row: status 0" 0 status)
    (unless (= 0 status) (printf "b fetch git row stderr:\n~a" err))
    (check-equal! "b fetch git row: imported" "a1\n"
                  (slurp-or-empty (string-append gb "/g/upstream/ychr/src/A.hs")))
    (check! "b fetch git row: marker"
            (file-exists? (string-append gb "/g/upstream/.import")))
    (check! "b fetch git row: no update or cabal fetch"
            (null? (append (cabal-calls "update") (cabal-calls "fetch"))))))

;;; Compile-only programs, with a stub hc. c/ok: a root in its dir;
;;; c/gen: gen.sh makes the sources; c/badgen: gen.sh fails. One group
;;; per refusal. root2/c/nomark: group c without the marker.

(define co (string-append work "/co"))
(define co-build (string-append abs-work "/co-build"))
(define co-out (string-append work "/co-out"))
(define hc-log (string-append work "/hc.log"))
(define hc-stub (string-append abs-work "/stub/ghc"))
(define co-env
  (string-append "BENCH_ROOT=" co " BENCH_BUILD_DIR=" co-build " BENCH_OUT=" co-out
                 " BENCH_HC=" hc-stub " GHC=" hc-stub " BENCH_BUILD_RUNS=1"))
;; With -ddump-timings and -outputdir D, the stub writes D/Main and
;; D/non-module dumps, and a probe dump in $TMPDIR (as cabal's configure
;; probe does). Root Bad.hs: also a dump with a bad line 2. Root
;; Leak.hs: also a dump in its cwd. Root Fail.hs: then exit 1. Root
;; Slow.hs: then sleep 3 s. It is named ghc: the tool wrapper counts
;; only the tool calls of a parent named ghc*. STUB_TOOLS=1 (with -outputdir
;; D): it first runs gcc and ld as GHC would (cc; as from D/a.rsp; link;
;; merge from D/b.rsp; cpp; a cc with -o in $TMPDIR; a link-time stub
;; in $TMPDIR/ghc1_2; cabal's probe right in $TMPDIR; a plain ld -o;
;; TH's .so link, gcc -shared), logs `command -v gcc` and each status in
;; hc-tools.log, and fails if one failed. Its dump has systool:linker.
;; STUB_TOOLS=log: it writes fixed lines into $VHC_STEP0_LOG instead (one
;; with decimal commas); badlog: a bad line; linker: no tool call, but
;; systool:linker in the dump; shared: only the .so link, and
;; systool:linker; mystery: a label the table doesn't know.
(define hc-tools-log (string-append abs-work "/hc-tools.log"))
(put! hc-stub
      (string-append
       "#!/bin/sh\necho \"$PWD|$*\" >> " abs-work "/hc.log\n"
       "[ \"$1\" != --numeric-version ] || echo 9.14.1\n"
       "dump= od= root= prev=\n"
       "for a; do\n"
       "  case $prev in -outputdir) od=$a ;; --make) root=$a ;; esac\n"
       "  [ \"$a\" != -ddump-timings ] || dump=1\n"
       "  prev=$a\n"
       "done\n"
       "tl=" hc-tools-log "\n"
       "t() { \"$@\"; s=$?; echo \"status $s\" >> \"$tl\"; [ $s -eq 0 ] || bad=1; }\n"
       "case ${od:+${STUB_TOOLS-}} in\n"
       "  1)\n"
       "    echo \"gcc=$(command -v gcc)\" >> \"$tl\"\n"
       "    mkdir -p \"$od\" || exit 1\n"
       "    printf '\"-x\"\\n\"assembler\"\\n\"-c\"\\n\"x.s\"\\n' > \"$od/a.rsp\"\n"
       "    printf '\"-r\"\\n\"-o\"\\n\"m.o\"\\n\"x.o\"\\n' > \"$od/b.rsp\"\n"
       "    bad=0\n"
       "    t gcc -c 'a b.c' -o x.o\n"
       "    t gcc \"@$od/a.rsp\"\n"
       "    t gcc -o prog x.o\n"
       "    t ld \"@$od/b.rsp\"\n"
       "    t gcc -E -x assembler-with-cpp in -o out\n"
       "    t gcc -c z.c -o \"$TMPDIR/z.o\"\n"
       "    t gcc -c \"$TMPDIR/ghc1_2/ghc_3.c\" -o \"$TMPDIR/ghc1_2/ghc_4.o\"\n"
       "    t gcc -x c -c \"$TMPDIR/9-7.c\" -o \"$TMPDIR/9-8.o\"\n"
       "    t ld -o y x.o\n"
       "    t gcc -shared -o \"$TMPDIR/ghc1_2/lib.so\" x.dyn_o\n"
       "    [ $bad -eq 0 ] || exit 1 ;;\n"
       "  shared) bad=0; t gcc -shared -o \"$TMPDIR/ghc1_2/lib.so\" x.dyn_o\n"
       "    [ $bad -eq 0 ] || exit 1 ;;\n"
       "  log)\n"
       "    printf 'cpp\\t10.000\\t10.500\\t0m0.000s 0m0.000s\\t0m0.250s 0m0.125s\\n'"
       " >> \"$VHC_STEP0_LOG\"\n"
       "    printf 'cpp\\t1,000\\t1,250\\t0m1,000s 0m0,000s\\t1m1,500s 0m0,000s\\n'"
       " >> \"$VHC_STEP0_LOG\" ;;\n"
       "  badlog) printf 'zz\\t1\\t2\\t0m0.000s 0m0.000s\\t0m0.000s 0m0.000s\\n'"
       " >> \"$VHC_STEP0_LOG\" ;;\n"
       "esac\n"
       "[ -n \"$dump\" ] && [ -n \"$od\" ] || exit 0\n"
       "mkdir -p \"$od\" || exit 1\n"
       "printf 'Parser [Main]: alloc=100 time=1.500\\nCodeGen [Main]: alloc=200 time=2.250\\n'"
       " > \"$od/Main.dump-timings\"\n"
       "echo 'Chasing dependencies: alloc=10 time=0.100' > \"$od/non-module.dump-timings\"\n"
       "case ${STUB_TOOLS-} in\n"
       "  1 | linker | shared)\n"
       "    echo 'systool:linker: alloc=1 time=0.010' >> \"$od/non-module.dump-timings\" ;;\n"
       "  mystery) echo 'Mystery pass [Main]: alloc=1 time=0.500' >> \"$od/Main.dump-timings\" ;;\n"
       "esac\n"
       "echo 'systool:cc: alloc=1 time=0.001' > \"$TMPDIR/probe.dump-timings\"\n"
       "case $root in\n"
       "  Bad.hs) printf 'Parser [Bad]: alloc=1 time=1.000\\nnot a timing line\\n'"
       " > \"$od/Bad.dump-timings\" ;;\n"
       "  Leak.hs) echo 'Parser [Leak]: alloc=1 time=1.000' > Leak.dump-timings ;;\n"
       "  Fail.hs) exit 1 ;;\n"
       "  Slow.hs) sleep 3 ;;\n"
       "esac\n"
       "exit 0\n"))
(setup! (string-append "chmod +x " hc-stub))

;; A compile-only program dir: SOURCE, the marker with root, then the
;; other files, (name . text) pairs.
(define (co-prog! dir root files)
  (put! (string-append dir "/SOURCE") "x\n")
  (put! (string-append dir "/compile-only") (string-append root "\n"))
  (for-each (lambda (f) (put! (string-append dir "/" (car f)) (cdr f))) files))

(define top-hs "module Top (top) where\ntop :: Int\ntop = 1\n")
(define gen-sh
  (string-append "printf 'import GenA\\nmain = pure ()\\n' > Gen.hs\n"
                 "printf 'module GenA where\\n' > GenA.hs\n"))
(co-prog! (string-append co "/c/ok") "Top.hs" (list (cons "Top.hs" top-hs)
                                                    (cons "hc-opts" "-O0\n")))
(co-prog! (string-append co "/c/gen") "Gen.hs" (list (cons "gen.sh" gen-sh)))
(co-prog! (string-append co "/c/badgen") "X.hs" (list (cons "gen.sh" "exit 3\n")))
(co-prog! (string-append co "/co-slow/p") "X.hs" (list (cons "gen.sh" "sleep 30\n")))
(co-prog! (string-append co "/co-nondet/p") "X.hs"
          (list (cons "gen.sh" "echo \"-- $$\" > X.hs\n")))
(put! (string-append abs-work "/root2/c/nomark/SOURCE") "x\n")
(put! (string-append abs-work "/root2/c/nomark/Main.hs") "main = pure ()\n")

;; The refusals: group, what is wrong, the named file (under co/<group>/p).
(define co-refusals
  (list (list "co-cabal" "cabal.project" "p/cabal.project")
        (list "co-args" "args" "p/args")
        (list "co-exp" "expected/" "p/expected")
        (list "co-two" "a two-line marker" "p/compile-only")
        (list "co-slash" "a / in the marker" "p/compile-only")
        (list "co-noroot" "no root" "p/compile-only: no Top.hs")
        (list "co-gennomark" "gen.sh without the marker" "p/gen.sh")
        (list "co-genhs" "gen.sh and a .hs" "p/Top.hs")))
(co-prog! (string-append co "/co-cabal/p") "Top.hs"
          (list (cons "Top.hs" top-hs) (cons "cabal.project" "x\n")))
(co-prog! (string-append co "/co-args/p") "Top.hs"
          (list (cons "Top.hs" top-hs) (cons "args" "norm\n")))
(co-prog! (string-append co "/co-exp/p") "Top.hs"
          (list (cons "Top.hs" top-hs) (cons "expected/norm/exit" "0\n")))
(co-prog! (string-append co "/co-two/p") "Top.hs\nOther.hs" (list (cons "Top.hs" top-hs)))
(co-prog! (string-append co "/co-slash/p") "sub/Top.hs" (list (cons "sub/Top.hs" top-hs)))
(co-prog! (string-append co "/co-noroot/p") "Top.hs" '())
(put! (string-append co "/co-gennomark/p/SOURCE") "x\n")
(put! (string-append co "/co-gennomark/p/Main.hs") "main = pure ()\n")
(put! (string-append co "/co-gennomark/p/gen.sh") gen-sh)
(co-prog! (string-append co "/co-genhs/p") "Top.hs"
          (list (cons "Top.hs" top-hs) (cons "gen.sh" gen-sh)))

;; Runs the script with co-env and env, on a fresh hc log.
(define (co-run env args)
  (setup! (string-append "rm -f " hc-log))
  (bench-suite (string-append co-env " " env) args))

;; The logged hc calls that are not --numeric-version, each with a
;; space added.
(define (hc-builds)
  (if (file-exists? hc-log)
      (filter (lambda (l) (not (contains? l "|--numeric-version")))
              (map (lambda (l) (string-append l " ")) (split-lines (slurp-or-empty hc-log))))
      '()))

;; sha256 of the sha256sum lines of files (./ names) in dir.
(define (co-sum dir files)
  (let-values ([(status out err)
                (run-capture (string-append "cd " dir " && sha256sum " files " | sha256sum"))])
    (if (>= (string-length out) 64) (substring out 0 64) "none")))

(for-each
 (lambda (e)
   (for-each
    (lambda (verb)
      (let-values ([(status out err) (co-run "" (string-append verb " " (car e)))])
        (let ([name (string-append "compile-only " verb ", " (cadr e))])
          (check-equal! (string-append name ": status 2") 2 status)
          (check! (string-append name ": names the file")
                  (contains? err (string-append co "/" (car e) "/" (caddr e))))
          (check! (string-append name ": hc not run") (null? (hc-builds))))))
    '("build" "run" "record" "fetch")))
 co-refusals)

(let-values ([(status out err)
              (co-run (string-append "BENCH_ROOT=" abs-work "/root2") "build c")])
  (check-equal! "group c without marker: status 2" 2 status)
  (check! "group c without marker: message"
          (contains? err "/c/nomark: no compile-only marker: group c programs are compile only")))

(define co-ok-bd (string-append co-build "/c/ok"))
(define co-ok-file (string-append co-out "/c/ok.build.tsv"))
(define co-group-file (string-append co-out "/c.tsv"))
(let-values ([(status out err) (co-run "" "build c ok")])
  (unless (no-setup? err)
    (check-equal! "co build: status 0" 0 status)
    (unless (= 0 status) (printf "co build stderr:\n~a" err))
    (let ([fields (b-fields out)])
      (check-equal! "co build: one B row" 12 (length fields))
      (when (= 12 (length fields))
        (check-equal! "co build: B c ok" '("B" "c" "ok") (list-head fields 3))))
    (let ([builds (hc-builds)])
      (check-equal! "co build: one hc call" 1 (length builds))
      (when (= 1 (length builds))
        (let ([b (car builds)])
          (check! "co build: in the program dir"
                  (starts-with? b (string-append abs-work "/co/c/ok|")))
          (check! "co build: -no-link" (contains? b " -no-link "))
          (check! "co build: -outputdir"
                  (contains? b (string-append " -outputdir " co-ok-bd "/obj ")))
          (check! "co build: --make the root" (contains? b " --make Top.hs "))
          (check! "co build: no -o" (not (contains? b " -o ")))
          (check! "co build: no -rtsopts" (not (contains? b "-rtsopts")))
          (check! "co build: opts, -j1, hc-opts" (contains? b " -O1 -j1 -O0 ")))))
    (check! "co build: program file" (file-exists? co-ok-file))
    (let ([tsv (slurp-or-empty co-group-file)])
      (check! "co build: group file B" (= 1 (length (tagged tsv "B"))))
      (check! "co build: group file BS" (= 1 (length (tagged tsv "BS"))))
      (check! "co build: no R" (null? (tagged tsv "R")))
      (for-each
       (lambda (kv)
         (check! (string-append "co build: I " (car kv))
                 (contains? tsv (string-append "I\tc\tok\t" (car kv) "\t" (cdr kv)))))
       (list (cons "shape" "compile-only\n") (cons "root" "Top.hs\n") (cons "gen" "no\n")
             (cons "rts_way" "-\n")
             (cons "inputs_sha256" (string-append (co-sum (string-append co "/c/ok")
                                                          "./Top.hs")
                                                  "\n"))
             (cons "date" "") (cons "git" "") (cons "host" "") (cons "cpus_all" "")
             (cons "build_affinity" ""))))))

(let-values ([(status out err) (co-run "BENCH_JOBS=2" "build c ok")])
  (unless (no-setup? err)
    (check-equal! "co BENCH_JOBS: status 0" 0 status)
    (let ([fields (b-fields out)])
      (check! "co BENCH_JOBS: compile_jn_s is a number"
              (and (= 12 (length fields)) (number? (string->number (list-ref fields 8))))))
    (check! "co BENCH_JOBS: a -j2 call"
            (exists (lambda (b) (contains? b " -O1 -j2 -O0 ")) (hc-builds)))))

(define co-gen-src (string-append co-build "/c/gen/src"))
(let-values ([(status out err) (co-run "" "build c gen")])
  (unless (no-setup? err)
    (check-equal! "co gen: status 0" 0 status)
    (unless (= 0 status) (printf "co gen stderr:\n~a" err))
    (let ([builds (hc-builds)])
      (check! "co gen: in <build>/src"
              (and (= 1 (length builds))
                   (starts-with? (car builds) (string-append co-gen-src "|"))
                   (contains? (car builds) " --make Gen.hs "))))
    (let ([tsv (slurp-or-empty (string-append co-out "/c/gen.build.tsv"))])
      (check! "co gen: I gen yes" (contains? tsv "I\tc\tgen\tgen\tyes\n"))
      (check! "co gen: I inputs_sha256"
              (contains? tsv (string-append "I\tc\tgen\tinputs_sha256\t"
                                            (co-sum co-gen-src "./Gen.hs ./GenA.hs") "\n"))))
    (let-values ([(st ls e) (run-capture (string-append "LC_ALL=C ls -A " co "/c/gen"))])
      (check-equal! "co gen: program dir unchanged" "SOURCE\ncompile-only\ngen.sh\n" ls))))

(let-values ([(status out err) (co-run "" "build c")])
  (unless (no-setup? err)
    (check-equal! "co build c: status 1" 1 status)
    (check! "co build c: badgen fails" (contains? err "c/badgen: FAIL (generator failed"))
    (check! "co build c: ok's B row" (contains? out "B\tc\tok\t"))
    (let ([tsv (slurp-or-empty co-group-file)])
      (check! "co build c: ok and gen in the group file"
              (and (contains? tsv "B\tc\tok\t") (contains? tsv "B\tc\tgen\t")))
      (check! "co build c: not badgen" (not (contains? tsv "\tbadgen\t"))))))

(let ([before (slurp-or-empty co-group-file)])
  (for-each
   (lambda (e)
     (let-values ([(status out err) (co-run (car e) (cadr e))])
       (unless (no-setup? err)
         (let ([name (string-append "co " (car e) " " (cadr e))])
           (check-equal! (string-append name ": status 0") 0 status)
           (check! (string-append name ": says so")
                   (and (contains? err "c/ok: compile only, nothing to run")
                        (contains? err "c/gen: compile only, nothing to run")))
           (check! (string-append name ": badgen not built")
                   (contains? err (string-append "c/badgen: compile only, nothing to run"
                                                 " (not built: make bench-build)\n")))
           (check! (string-append name ": ok built")
                   (not (contains? err "c/ok: compile only, nothing to run (")))
           (check! (string-append name ": program file kept") (file-exists? co-ok-file))
           (check! (string-append name ": group file as it was")
                   (and (not (string=? before ""))
                        (string=? before (slurp-or-empty co-group-file))))
           (check! (string-append name ": no c.norm.tsv")
                   (not (file-exists? (string-append co-out "/c.norm.tsv"))))))))
   '(("" "run c") ("" "record c") ("BENCH_MODE=norm" "run c"))))

(let-values ([(status out err)
              (co-run "BENCH_TIMEOUT=1 BENCH_TIMEOUT_CMD='timeout -k 1'" "build co-slow")])
  (unless (no-setup? err)
    (check-equal! "co gen timeout: status 1" 1 status)
    (check! "co gen timeout: says so" (contains? err "co-slow/p: FAIL (generator timed out"))))

(let-values ([(status out err) (co-run "BENCH_BUILD_RUNS=2" "build co-nondet")])
  (unless (no-setup? err)
    (check-equal! "co gen differs: status 1" 1 status)
    (check! "co gen differs: says so" (contains? err "gen.sh output differs between rounds"))))

;;; The dump parser (tools/bench-dump.awk) on tests/unit/data/bench-step0/:
;;; the label shapes, a non-module file, a bad line, an empty label, a
;;; missing file.

(define s0-data (string-append (current-directory) "/tests/unit/data/bench-step0"))

;; Runs the parser on a list file with these lines.
(define (dump-parse lines)
  (let ([lst (string-append work "/dumps.tsv")])
    (put! lst (apply string-append (map (lambda (l) (string-append l "\n")) lines)))
    (run-capture (string-append "awk -v g=g -v p=p -v i=2 -f tools/bench-dump.awk " lst))))

(let-values ([(status out err)
              (dump-parse (list (string-append "-\tMain\t" s0-data "/obj/Main.dump-timings")
                                (string-append "u/x\tnon-module\t" s0-data
                                               "/obj/non-module.dump-timings")))])
  (check-equal! "bench-dump: status 0" 0 status)
  (check-equal! "bench-dump: golden" (slurp (string-append s0-data "/expected.tsv")) out))

(let-values ([(status out err)
              (dump-parse (list (string-append "-\tbad\t" s0-data "/bad.dump-timings")))])
  (check-equal! "bench-dump, bad line: status 1" 1 status)
  (check! "bench-dump, bad line: file and line"
          (contains? err (string-append "bench-dump: " s0-data "/bad.dump-timings:2: bad line: "
                                        "Parser [Bad] alloc=1 time=1.000"))))

(let-values ([(status out err)
              (dump-parse (list (string-append "-\tx\t" s0-data "/empty-label.dump-timings")))])
  (check-equal! "bench-dump, empty label: status 1" 1 status)
  (check! "bench-dump, empty label: file and line"
          (contains? err "/empty-label.dump-timings:1: bad line: : alloc=1 time=1.000")))

(let-values ([(status out err)
              (dump-parse (list (string-append "-\tx\t" s0-data "/none.dump-timings")))])
  (check-equal! "bench-dump, no file: status 1" 1 status)
  (check! "bench-dump, no file: says so" (contains? err "/none.dump-timings: cannot read")))

;;; The aggregator (tools/bench-step0.awk) with the real label table, on
;;; tests/unit/data/bench-step0/agg/: g.tsv is hand-made, and so are its
;;; goldens (expected.out, Markdown; expected.phases.tsv). p: cabal-like,
;;; two units, 3 rounds; q: unit -. They check the prefix match, nested
;;; labels not summed, medians per phase and of the per-round %, the
;;; units, tools in the phases and in Uncovered, and both group rows.
;;; Then the errors (nothing printed, no TSV), a negative Uncovered (a
;;; warning) and a 0 CPU (% cells -).

(define agg-data (string-append s0-data "/agg"))
(define agg-tsv (string-append work "/agg.phases.tsv"))

;; Runs the aggregator on file (in agg-data) with table, on a fresh TSV.
(define (agg file table)
  (setup! (string-append "rm -f " agg-tsv))
  (run-capture (string-append "LC_ALL=C.UTF-8 timeout 60 awk -v table=" table " -v tsv=" agg-tsv
                              " -f tools/bench-stats.awk -f tools/bench-step0.awk "
                              agg-data "/" file)))

(let-values ([(status out err) (agg "g.tsv" "tools/bench-phases.tsv")])
  (check-equal! "bench-step0 awk: status 0" 0 status)
  (check-equal! "bench-step0 awk: stderr empty" "" err)
  (check-equal! "bench-step0 awk: Markdown golden" (slurp (string-append agg-data "/expected.out")) out)
  (check-equal! "bench-step0 awk: TSV golden" (slurp (string-append agg-data "/expected.phases.tsv"))
                (slurp-or-empty agg-tsv)))

;; Each: file, table, what stderr has.
(for-each
 (lambda (c)
   (let-values ([(status out err) (agg (car c) (cadr c))])
     (check-equal! (string-append "bench-step0 awk, " (car c) ": status 1") 1 status)
     (check! (string-append "bench-step0 awk, " (car c) ": says so") (contains? err (caddr c)))
     (check-equal! (string-append "bench-step0 awk, " (car c) ": nothing on stdout") "" out)
     (check! (string-append "bench-step0 awk, " (car c) ": no TSV") (not (file-exists? agg-tsv)))))
 (list (list "unknown-label.tsv" "tools/bench-phases.tsv"
             (string-append "bench-step0: " agg-data "/unknown-label.tsv:5: unknown label"
                            " \"Mystery pass\" (g/p, unit -, file Main): add it to"
                            " tools/bench-phases.tsv\n"))
       (list "unknown-role.tsv" "tools/bench-phases.tsv"
             (string-append "bench-step0: " agg-data "/unknown-role.tsv:5: unknown role"
                            " \"mystery\" (g/p): add it to tools/bench-phases.tsv\n"))
       (list "silent-label.tsv" "tools/bench-phases.tsv"
             (string-append "bench-step0: " agg-data "/silent-label.tsv:5: label \"NCG\" is"
                            " \"never printed\" in tools/bench-phases.tsv:"))
       (list "g.tsv" (string-append agg-data "/bad-table.tsv")
             (string-append "bench-step0: " agg-data "/bad-table.tsv:4: bad phase \"Desugaring\"\n"))))

;; A table that isn't there.
(let-values ([(status out err) (agg "g.tsv" "/nonexistent/bench-phases.tsv")])
  (check-equal! "bench-step0 awk, no table: status 1" 1 status)
  (check-equal! "bench-step0 awk, no table: says so"
                "bench-step0: /nonexistent/bench-phases.tsv:0: cannot read\n" err)
  (check-equal! "bench-step0 awk, no table: nothing on stdout" "" out)
  (check! "bench-step0 awk, no table: no TSV" (not (file-exists? agg-tsv))))

;; bad-table.tsv: only the table's error, no row read.
(let-values ([(status out err) (agg "g.tsv" (string-append agg-data "/bad-table.tsv"))])
  (check-equal! "bench-step0 awk, bad table: one message" 1 (length (split-lines err))))

(let-values ([(status out err) (agg "negative.tsv" "tools/bench-phases.tsv")])
  (check-equal! "bench-step0 awk, negative: status 0" 0 status)
  (check-equal! "bench-step0 awk, negative: a warning"
                (string-append "bench-step0: g/n: round 1: uncovered -0.100 s: labels and tools"
                               " over the build's CPU (a nested label marked no?)\n")
                err)
  (check! "bench-step0 awk, negative: shown in the table"
          (and (contains? out "| n | 0.100 | 0.200 | 150.0 | 0.0 | 0.0 | 0.0 | 0.0 | 50.0 | 0.0 | 0.0 | -100.0 |\n")
               (contains? out " | -0.100 |\n"))))

;; roles.tsv: PT rows, the median over rounds per role. other is
;; missing in round 3, so 0 there: median of 0.120, 0.400, 0.
(let-values ([(status out err) (agg "roles.tsv" "tools/bench-phases.tsv")])
  (check-equal! "bench-step0 awk, roles: status 0" 0 status)
  (check-equal! "bench-step0 awk, roles: PT rows"
                '(("PT" "g" "r" "other" "0.120") ("PT" "g" "r" "as" "0.020"))
                (tagged (slurp-or-empty agg-tsv) "PT")))

(let-values ([(status out err) (agg "zero-cpu.tsv" "tools/bench-phases.tsv")])
  (check-equal! "bench-step0 awk, zero cpu: status 0" 0 status)
  (check-equal! "bench-step0 awk, zero cpu: stderr empty" "" err)
  (check! "bench-step0 awk, zero cpu: % cells are -"
          (for-all (lambda (r)
                     (contains? out (string-append "| " r " | 0.000 | 0.000 | - | - | - | - | - | - | - | - | - |\n")))
                   '("z" "all, time-weighted" "all, mean of programs")))
  (check! "bench-step0 awk, zero cpu: seconds still there"
          (contains? out "| z | 0.000 | 0.000 | 0.002 | 0.000 | ")))

;; fake-bin holds "real" gcc, ld and ar for step0: they log their args
;; in fake.log, one per line, then --, and their PATH in fake-path.log,
;; and exit $FAKE_EXIT (ar: 0). gcc with -o first (a link) also runs ld
;; --version, as gcc runs collect2 and ld, and $FAKE_LD --version if set
;; (a tool that finds the wrapper anyway). Then it burns 0.1 s of CPU
;; (its own user time from `times`; at most 5000 steps). On PATH for
;; every step0 test: the runner wraps them.
(define fake-bin (string-append abs-work "/fake-bin"))
(define fake-log (string-append abs-work "/fake.log"))
(define fake-path-log (string-append abs-work "/fake-path.log"))
(define fake-burn
  (string-append
   "  f=" abs-work "/fake-times.$$ n=0\n"
   "  while [ $n -lt 5000 ]; do\n"
   "    times > \"$f\"; read -r u x < \"$f\"\n"
   "    case $u in 0m0[.,]0*) ;; *) break ;; esac\n"
   "    i=0; while [ $i -lt 1000 ]; do i=$((i + 1)); done\n"
   "    n=$((n + 1))\n"
   "  done\n"
   "  rm -f \"$f\"\n"))
(for-each
 (lambda (t)
   (put! (string-append fake-bin "/" t)
         (string-append "#!/bin/sh\n{ echo " t "; printf '%s\\n' \"$@\"; echo --; } >> "
                        fake-log "\necho \"$PATH\" >> " fake-path-log "\n"
                        (if (string=? t "gcc")
                            (string-append
                             "if [ \"${1-}\" = -o ]; then\n"
                             "  ld --version > /dev/null\n"
                             "  [ -z \"${FAKE_LD-}\" ] || \"$FAKE_LD\" --version > /dev/null\n"
                             fake-burn "fi\n")
                            "")
                        (if (string=? t "ar") "exit 0\n" "exit ${FAKE_EXIT:-0}\n"))))
 '("gcc" "ld" "ar"))
(setup! (string-append "chmod +x " fake-bin "/gcc " fake-bin "/ld " fake-bin "/ar"))
(define tools-path (string-append "PATH=" fake-bin ":$PATH"))

;;; step0 with the stub hc: rounds, TB and TL rows, the TMPDIR scratch,
;;; and the normal build files left alone. s0/bad writes a bad dump
;;; line, s0/leak a dump in its program dir.

(define s0-out (string-append co-out "/step0"))
(define s0-tmp (string-append abs-work "/tmp"))
(setup! (string-append "rm -rf " s0-tmp " && mkdir -p " s0-tmp))

;; co-run with TMPDIR set to s0-tmp and fake-bin on PATH.
(define (s0-run env args)
  (co-run (string-append "TMPDIR=" s0-tmp " " tools-path " " env) args))

;; LC_ALL=C ls -A of dir.
(define (listing dir)
  (let-values ([(status out err) (run-capture (string-append "LC_ALL=C ls -A " dir))])
    out))

;; The non-I tags of tsv, in order.
(define (row-tags tsv)
  (filter (lambda (t) (not (string=? t "I")))
          (map (lambda (l) (car (split-tabs l))) (split-lines tsv))))

;; Normal build files of c/ok. Sentinels, so any rewrite shows.
(define co-normal (list co-group-file co-ok-file (string-append co-ok-bd "/build.tsv")))
(for-each (lambda (f) (put! f (string-append "sentinel " f "\n"))) co-normal)

(let-values ([(status out err) (s0-run "BENCH_BUILD_RUNS=2" "step0 c ok")])
  (unless (no-setup? err)
    (check-equal! "step0 c ok: status 0" 0 status)
    (unless (= 0 status) (printf "step0 c ok stderr:\n~a" err))
    (check! "step0 c ok: stdout is the phase table, with an ok row"
            (and (starts-with? out "### Step 0, group c\n") (contains? out "\n| ok | ")))
    (check! "step0 c ok: no TB row on stdout"
            (not (exists (lambda (l) (starts-with? l "TB\t")) (split-lines out))))
    (check! "step0 c ok: progress on stderr" (contains? err "c/ok: step0 ok (2 rounds)\n"))
    (let ([pm (tagged (slurp-or-empty (string-append s0-out "/c.phases.tsv")) "PM")])
      (check-equal! "step0 c ok: c.phases.tsv has the PM rows"
                    '(("PM" "c" "ok" "-" "Main" "Parse") ("PM" "c" "ok" "-" "Main" "Code generation")
                      ("PM" "c" "ok" "-" "non-module" "Other (driver)"))
                    (map (lambda (f) (list-head f 6)) pm)))
    (check! "step0 c ok: normal build files as they were"
            (for-all (lambda (f)
                       (string=? (string-append "sentinel " f "\n") (slurp-or-empty f)))
                     co-normal))
    (check! "step0 c ok: no mode file"
            (not (file-exists? (string-append co-out "/c.norm.tsv"))))
    (let ([builds (hc-builds)])
      (check-equal! "step0 c ok: two hc calls" 2 (length builds))
      (check! "step0 c ok: dump flags after the program's"
              (for-all (lambda (b)
                         (contains? b (string-append " -O1 -j1 -O0 -ddump-timings -ddump-to-file"
                                                     " --make Top.hs ")))
                       builds)))
    (check-equal! "step0 c ok: caller's TMPDIR left empty" "" (listing s0-tmp))
    (let ([tsv (slurp-or-empty (string-append s0-out "/c.tsv"))])
      (check! "step0 c ok: program file" (file-exists? (string-append s0-out "/c/ok.tsv")))
      (check-equal! "step0 c ok: group file is the program file" tsv
                    (slurp-or-empty (string-append s0-out "/c/ok.tsv")))
      (for-each
       (lambda (kv)
         (check! (string-append "step0 c ok: I " (car kv))
                 (contains? tsv (string-append "I\tc\tok\t" (car kv) "\t" (cdr kv)))))
       (list (cons "step0" "yes\n") (cons "jobs" "-\n") (cons "rts_way" "-\n")
             (cons "shape" "compile-only\n") (cons "build_runs" "2\n")
             (cons "date" "") (cons "git" "") (cons "host" "") (cons "cpus_all" "")
             (cons "build_affinity" "")))
      (check-equal! "step0 c ok: TB then its TL rows, per round"
                    '("TB" "TL" "TL" "TL" "TB" "TL" "TL" "TL") (row-tags tsv))
      (check! "step0 c ok: TB has 8 fields, numbers"
              (for-all (lambda (f)
                         (and (= 8 (length f))
                              (for-all (lambda (x) (number? (string->number x)))
                                       (list-tail f 4))))
                       (tagged tsv "TB")))
      (check-equal! "step0 c ok: TL rows"
                    (apply append
                           (map (lambda (i)
                                  (list (list "TL" "c" "ok" i "-" "Main" "Parser" "100" "1.500")
                                        (list "TL" "c" "ok" i "-" "Main" "CodeGen" "200" "2.250")
                                        (list "TL" "c" "ok" i "-" "non-module"
                                              "Chasing dependencies" "10" "0.100")))
                                '("1" "2")))
                    (tagged tsv "TL")))))

;; The step0 group file takes only the files of this hc_opts: ok's
;; (-O1) is left out after gen's step0 with -O2.
(let-values ([(status out err) (s0-run "BENCH_HC_OPTS=-O2" "step0 c gen")])
  (unless (no-setup? err)
    (check-equal! "step0 c gen -O2: status 0" 0 status)
    (let ([tsv (slurp-or-empty (string-append s0-out "/c.tsv"))])
      (check! "step0 c gen -O2: gen in the group file" (contains? tsv "TB\tc\tgen\t"))
      (check! "step0 c gen -O2: ok left out" (not (contains? tsv "\tok\t"))))
    (check! "step0 c gen -O2: says so"
            (contains? err (string-append s0-out "/c/ok.tsv: another hc, hc_version or hc_opts")))))

(co-prog! (string-append co "/s0/ok") "Top.hs" (list (cons "Top.hs" top-hs)))
(co-prog! (string-append co "/s0/bad") "Bad.hs" (list (cons "Bad.hs" top-hs)))
(co-prog! (string-append co "/s0/leak") "Leak.hs" (list (cons "Leak.hs" top-hs)))
(co-prog! (string-append co "/s0/leak-gen") "Leak.hs"
          (list (cons "gen.sh" (string-append "printf 'module Leak where\\n' > Leak.hs\n"))))
(co-prog! (string-append co "/s0/fail") "Fail.hs" (list (cons "Fail.hs" top-hs)))
(let-values ([(status out err) (s0-run "" "step0 s0")])
  (unless (no-setup? err)
    (check-equal! "step0 s0: status 1" 1 status)
    (check! "step0 s0: bad fails, names the line"
            (and (contains? err "s0/bad: FAIL (bad dump line")
                 (contains? err "/Bad.dump-timings:2: bad line: not a timing line")))
    (check! "step0 s0: leak fails" (contains? err "s0/leak: FAIL (dump files in "))
    (check! "step0 s0: leak-gen fails"
            (contains? err "s0/leak-gen: FAIL (dump outside the dump dirs: "))
    (check! "step0 s0: fail fails" (contains? err "s0/fail: FAIL (timing build failed"))
    (check-equal! "step0 s0: caller's TMPDIR left empty" "" (listing s0-tmp))
    (check-equal! "step0 s0: no rows files left" ""
                  (listing (string-append co-build "/step0/s0/*.rows 2>/dev/null")))
    (check! "step0 s0: ok's row in the phase table" (contains? out "\n| ok | "))
    (check! "step0 s0: only ok in the phase table"
            (not (exists (lambda (p) (contains? out (string-append "\n| " p " | ")))
                         '("bad" "leak" "leak-gen" "fail"))))
    (let ([tsv (slurp-or-empty (string-append s0-out "/s0.tsv"))])
      (check! "step0 s0: ok in the group file" (contains? tsv "TB\ts0\tok\t"))
      (check! "step0 s0: not the failed ones"
              (not (exists (lambda (p) (contains? tsv (string-append "\t" p "\t")))
                           '("bad" "leak" "leak-gen" "fail")))))
    (check! "step0 s0: no program file for bad"
            (not (file-exists? (string-append s0-out "/s0/bad.tsv"))))))

;; A TERM to the runner during the timed build: the trap removes the
;; scratch dir (after the build's child exits), then the runner dies of
;; TERM (143).
(co-prog! (string-append co "/s0-slow/p") "Slow.hs" (list (cons "Slow.hs" top-hs)))
(setup! (string-append "rm -f " hc-log))
(let-values ([(status out err)
              (run-capture
               (string-append
                bench-clean-env " " co-env " TMPDIR=" s0-tmp " " tools-path
                " sh tools/bench-suite.sh step0 s0-slow & pid=$!; n=0;"
                " until ls " s0-tmp "/vhc-step0.*/probe.dump-timings >/dev/null 2>&1"
                " || [ $n -ge 100 ]; do sleep 0.1; n=$((n + 1)); done;"
                " kill -TERM $pid; wait $pid; echo \"status $?\""))])
  (check! "step0 TERM: runner killed by TERM" (contains? out "status 143"))
  (check-equal! "step0 TERM: caller's TMPDIR left empty" "" (listing s0-tmp)))
(setup! (string-append "rm -rf " s0-tmp "/*"))

;;; step0 with the stub cabal: units and files from cabal's layout.

(define s0c-out (string-append work "/s0-cabal-out"))
(define s0c-env (string-append "GHC=/bin/true BENCH_BUILD_RUNS=1 BENCH_OUT=" s0c-out
                               " " tools-path))
(let-values ([(status out err) (stub-run s0c-env "step0 cabal-group")])
  (unless (no-setup? err)
    (check-equal! "step0 cabal: status 0" 0 status)
    (unless (= 0 status) (printf "step0 cabal stderr:\n~a" err))
    (let ([builds (cabal-calls "build")] [timed (timed-builds)])
      (check-equal! "step0 cabal: deps step and one build" 2 (length builds))
      (check-equal! "step0 cabal: one timed build" 1 (length timed))
      (when (= 1 (length timed))
        (check! "step0 cabal: dump flags in the timed build"
                (contains? (car timed) " --ghc-options=-ddump-timings -ddump-to-file exe:p ")))
      (check! "step0 cabal: no dump flags in the deps step"
              (for-all (lambda (b) (not (contains? b "-ddump-timings")))
                       (filter (lambda (b) (contains? b " --only-dependencies ")) builds))))
    (let ([tsv (slurp-or-empty (string-append s0c-out "/step0/cabal-group.tsv"))])
      (check-equal! "step0 cabal: TL units and files"
                    '(("p-0.1/build" "non-module") ("p-0.1/build" "src/Lib")
                      ("p-0.1/x/p/build/p/p-tmp" "app/Main")
                      ("p-0.1/x/p/build/p/p-tmp" "non-module"))
                    (map (lambda (f) (list (list-ref f 4) (list-ref f 5))) (tagged tsv "TL")))
      (check! "step0 cabal: I cabal" (contains? tsv (string-append "\tcabal\t" stub "\n"))))))

(let-values ([(status out err) (stub-run (string-append s0c-env " STUB_DUMP=orphan")
                                         "step0 cabal-group")])
  (unless (no-setup? err)
    (check-equal! "step0 cabal orphan: status 1" 1 status)
    (check! "step0 cabal orphan: says so" (contains? err "dump outside the dump dirs"))))
;;; step0's tool wrapper (tools/bench-wrap.sh), with fake-bin's tools
;;; and the stub hc's STUB_TOOLS. tt/ok: the stub hc runs cc, as (from
;;; an @file), a link (gcc runs ld --version in it, and the ld wrapper
;;; by its path) and a merge (ld, from an @file), and the other calls
;;; of STUB_TOOLS=1.

(co-prog! (string-append co "/tt/ok") "Top.hs" (list (cons "Top.hs" top-hs)))
(define tt-wrap (string-append co-build "/step0/tt/.wrap"))
(define tt-file (string-append s0-out "/tt.tsv"))
(define tt-ok-bd (string-append co-build "/step0/tt/ok"))

;; The TT rows of tsv as (role calls).
(define (tt-roles tsv)
  (map (lambda (f) (if (> (length f) 5) (list (list-ref f 4) (list-ref f 5)) f))
       (tagged tsv "TT")))

;; Do the TT rows have 9 fields, with numbers >= 0 from calls on?
(define (tt-numbers? tsv)
  (for-all (lambda (f)
             (and (= 9 (length f))
                  (for-all (lambda (x) (let ([n (string->number x)]) (and n (>= n 0))))
                           (list-tail f 5))))
           (tagged tsv "TT")))

;; The TT row of role in tsv as numbers (calls wall user sys), #f if
;; none.
(define (tt-row tsv role)
  (let ([r (find (lambda (f) (and (= 9 (length f)) (string=? role (list-ref f 4))))
                 (tagged tsv "TT"))])
    (and r (map string->number (list-tail r 5)))))

;; s0-run with STUB_TOOLS=1 and env, on fresh tool logs.
(define (tt-run env args)
  (setup! (string-append "rm -f " fake-log " " hc-tools-log " " fake-path-log))
  (s0-run (string-append "STUB_TOOLS=1 FAKE_LD=" tt-wrap "/ld " env) args))

(let-values ([(status out err) (tt-run "" "step0 tt ok")])
  (unless (no-setup? err)
    (check-equal! "step0 tt: status 0" 0 status)
    (unless (= 0 status) (printf "step0 tt stderr:\n~a" err))
    (let ([fake (slurp-or-empty fake-log)] [hc-tools (slurp-or-empty hc-tools-log)])
      (check! "step0 tt: args pass through, the space too"
              (contains? fake "gcc\n-c\na b.c\n-o\nx.o\n--\n"))
      (check! "step0 tt: @file passed as it is"
              (contains? fake (string-append "gcc\n@" co-build "/step0/tt/ok/obj/a.rsp\n--\n")))
      (check! "step0 tt: the nested ld ran" (contains? fake "ld\n--version\n--\n"))
      (check-equal! "step0 tt: the hc saw the wrapper, and status 0 each"
                    (apply string-append "gcc=" tt-wrap "/gcc\n"
                           (map (lambda (k) "status 0\n") (iota 10)))
                    hc-tools))
    (let ([paths (split-lines (slurp-or-empty fake-path-log))])
      (check-equal! "step0 tt: each real tool call logged its PATH" 12 (length paths))
      (check! "step0 tt: no real tool saw the wrap dir on PATH"
              (for-all (lambda (l) (not (contains? l "/.wrap"))) paths)))
    (check! "step0 tt: no times file left"
            (for-all (lambda (f) (not (starts-with? f "tools.log.times")))
                     (split-lines (listing tt-ok-bd))))
    (let ([tsv (slurp-or-empty tt-file)])
      (check-equal! "step0 tt: TT roles and calls, nested ld not counted"
                    '(("cpp" "1") ("as" "1") ("cc" "2") ("link-cc" "1") ("ld" "2") ("ld-shared" "1")
                      ("merge" "1") ("other" "1"))
                    (tt-roles tsv))
      (check! "step0 tt: TT times are numbers" (tt-numbers? tsv))
      (let ([ld (tt-row tsv "ld")])
        (check! "step0 tt: ld user_s >= 0.05 (the link burns 0.1 s)"
                (and ld (>= (caddr ld) 0.05)))
        (check! "step0 tt: ld wall_s >= user_s" (and ld (>= (cadr ld) (caddr ld))))
        (unless (and ld (>= (caddr ld) 0.05)) (printf "step0 tt TT rows:\n~s\n" (tagged tsv "TT"))))
      (check-equal! "step0 tt: TB, TL then TT rows"
                    '("TB" "TL" "TL" "TL" "TL" "TT" "TT" "TT" "TT" "TT" "TT" "TT" "TT")
                    (row-tags tsv))
      (check! "step0 tt: every role is in the table: a phase table on stdout"
              (contains? out "\n| ok | "))
      (check! "step0 tt: I tools"
              (contains? tsv (string-append "I\ttt\tok\ttools\tgcc=" fake-bin "/gcc ld="
                                            fake-bin "/ld ar=" fake-bin "/ar\n"))))))

(let-values ([(status out err) (tt-run "FAKE_EXIT=3" "step0 tt ok")])
  (unless (no-setup? err)
    (check-equal! "step0 tt FAKE_EXIT=3: status 1" 1 status)
    (check! "step0 tt FAKE_EXIT=3: the hc got 3"
            (contains? (slurp-or-empty hc-tools-log) "\nstatus 3\n"))
    (check! "step0 tt FAKE_EXIT=3: the program fails"
            (contains? err "tt/ok: FAIL (timing build failed"))))

;; A normal build sees no wrapper.
(setup! (string-append "rm -f " hc-tools-log))
(let-values ([(status out err) (co-run (string-append tools-path " STUB_TOOLS=1") "build tt ok")])
  (unless (no-setup? err)
    (check-equal! "build tt: status 0" 0 status)
    (check! "build tt: the hc saw the real gcc"
            (starts-with? (slurp-or-empty hc-tools-log) (string-append "gcc=" fake-bin "/gcc\n")))))

;; A wrapper first on PATH (from a stale dir): exit 2, before any build.
(define stale (string-append abs-work "/stale"))
(put! (string-append stale "/gcc") "#!/bin/sh\n. '/x/tools/bench-wrap.sh'\n")
(setup! (string-append "chmod +x " stale "/gcc"))
(let-values ([(status out err) (tt-run (string-append "PATH=" stale ":" fake-bin ":$PATH")
                                       "step0 tt ok")])
  (check-equal! "step0 stale wrapper: status 2" 2 status)
  (check! "step0 stale wrapper: says so"
          (contains? err (string-append stale "/gcc is a step0 tool wrapper")))
  (check! "step0 stale wrapper: hc not run" (null? (hc-builds))))

;; The log to TT rows: sums, a decimal comma, minutes in `times`.
(let-values ([(status out err) (s0-run "STUB_TOOLS=log" "step0 tt ok")])
  (unless (no-setup? err)
    (check-equal! "step0 tt log: status 0" 0 status)
    (check-equal! "step0 tt log: the TT row"
                  '(("TT" "tt" "ok" "1" "cpp" "2" "0.750" "60.750" "0.125"))
                  (tagged (slurp-or-empty tt-file) "TT"))))

(let-values ([(status out err) (s0-run "STUB_TOOLS=badlog" "step0 tt ok")])
  (unless (no-setup? err)
    (check-equal! "step0 tt badlog: status 1" 1 status)
    (check! "step0 tt badlog: says so"
            (contains? err "tt/ok: FAIL (bad tool log line"))))

;; TH's .so link only (a compile-only TH build): systool:linker with
;; ld-shared and no ld is fine.
(let-values ([(status out err) (s0-run "STUB_TOOLS=shared" "step0 tt ok")])
  (unless (no-setup? err)
    (check-equal! "step0 tt shared: status 0" 0 status)
    (unless (= 0 status) (printf "step0 tt shared stderr:\n~a" err))
    (check-equal! "step0 tt shared: TT ld-shared" '(("ld-shared" "1"))
                  (tt-roles (slurp-or-empty tt-file)))))

;; A label the table doesn't know: the aggregator fails, exit 1, and the
;; group file stays for a re-run by hand.
(let-values ([(status out err) (s0-run "STUB_TOOLS=mystery" "step0 tt ok")])
  (unless (no-setup? err)
    (check-equal! "step0 tt mystery: status 1" 1 status)
    (check! "step0 tt mystery: names the label"
            (contains? err "unknown label \"Mystery pass\" (tt/ok, unit -, file Main)"))
    (check! "step0 tt mystery: says how to re-run"
            (contains? err (string-append "bench-suite: step0: no phase table (see above); the rows"
                                          " are kept in " (current-directory) "/" tt-file ";")))
    (check! "step0 tt mystery: group file kept"
            (contains? (slurp-or-empty tt-file) "\tMystery pass\t"))
    (check! "step0 tt mystery: no phases file, no tmp"
            (not (or (file-exists? (string-append s0-out "/tt.phases.tsv"))
                     (file-exists? (string-append s0-out "/tt.phases.tsv.tmp")))))
    (check-equal! "step0 tt mystery: nothing on stdout" "" out)))

;; systool:linker in the dump, but no ld logged (GHC ran a linker we
;; didn't wrap): the program fails.
(let-values ([(status out err) (s0-run "STUB_TOOLS=linker" "step0 tt ok")])
  (unless (no-setup? err)
    (check-equal! "step0 tt linker: status 1" 1 status)
    (check! "step0 tt linker: says so"
            (contains? err "tt/ok: FAIL (systool:linker in the dumps, but no ld call logged"))))

;; A gcc that `command -v` doesn't give as an absolute path: exit 2,
;; before any build. bash gives relative PATH entries as absolute paths,
;; so this uses an exported bash function. Skipped if sh doesn't take it.
(define fn-env "'BASH_FUNC_gcc%%=() { :; }'")
(let-values ([(st o e) (run-capture (string-append "env " fn-env " sh -c 'command -v gcc'"))])
  (when (string=? o "gcc\n")
    (let-values ([(status out err) (tt-run fn-env "step0 tt ok")])
      (check-equal! "step0 non-absolute real: status 2" 2 status)
      (check! "step0 non-absolute real: says so"
              (contains? err "step0: gcc is gcc, not an absolute path"))
      (check! "step0 non-absolute real: hc not run" (null? (hc-builds))))))

;; A : in the wrap dir (from the repo root's path; BENCH_BUILD_DIR
;; can't have one) would split PATH: exit 2. colon/c:o/tools links to
;; tools.
(define colon-root (string-append abs-work "/colon/c:o"))
(setup! (string-append "rm -rf " abs-work "/colon && mkdir -p '" colon-root "' && ln -s "
                       (current-directory) "/tools '" colon-root "/tools'"))
(setup! (string-append "rm -f " hc-log))
(let-values ([(status out err)
              (run-capture
               (string-append bench-clean-env " " co-env " " tools-path " STUB_TOOLS=1"
                              " BENCH_ROOT=" abs-work "/co BENCH_OUT=" abs-work "/colon-out"
                              " BENCH_BUILD_DIR=b BENCH_CABAL_DIR=" abs-work "/colon-cabal"
                              " sh '" colon-root "/tools/bench-suite.sh' step0 tt ok"))])
  (check-equal! "step0 colon: status 2" 2 status)
  (check! "step0 colon: says so"
          (contains? err (string-append "step0: a ' or : in " colon-root "/b/step0/tt/.wrap")))
  (check! "step0 colon: hc not run" (null? (hc-builds))))

;; The wrapper's guards: real is the wrapper itself, no log, or no wrap
;; dir: 127. A good one runs (parent sh: role other).
;; The first line is the one the runner writes. It also keeps this test
;; safe if the self guard is gone: the wrapper's child then execs
;; itself in a loop (one process, killed by the timeout below) instead
;; of starting a new process each time (that took the machine down).
(define (wrapper! dir real wrap)
  (put! (string-append dir "/gcc")
        (string-append "#!/bin/sh\n[ -z \"${VHC_STEP0_IN-}\" ] || exec '" real "' \"$@\"\n"
                       "tool=gcc real='" real "' wrap='" wrap "'\n. '" (current-directory)
                       "/tools/bench-wrap.sh'\n"))
  (setup! (string-append "chmod +x " dir "/gcc")))
(define w-log (string-append abs-work "/w.log"))
(wrapper! (string-append abs-work "/selfwrap") (string-append abs-work "/selfwrap/gcc")
          (string-append abs-work "/selfwrap"))
(wrapper! (string-append abs-work "/okwrap") (string-append fake-bin "/gcc")
          (string-append abs-work "/okwrap"))
(wrapper! (string-append abs-work "/nowrap") (string-append fake-bin "/gcc") "")
(setup! (string-append "rm -f " w-log))
(let-values ([(status out err)
              (run-capture (string-append "VHC_STEP0_LOG=" w-log " timeout 10 " abs-work "/selfwrap/gcc -c x.c"))])
  (check-equal! "wrapper, real is itself: status 127" 127 status)
  (check! "wrapper, real is itself: says so" (contains? err "bench-wrap: gcc: "))
  (check! "wrapper, real is itself: no log" (not (file-exists? w-log))))
(let-values ([(status out err)
              (run-capture (string-append "env -u VHC_STEP0_LOG " abs-work "/okwrap/gcc -c x.c"))])
  (check-equal! "wrapper, no log: status 127" 127 status))
(let-values ([(status out err)
              (run-capture (string-append "VHC_STEP0_LOG=" w-log " " abs-work "/nowrap/gcc -c x.c"))])
  (check-equal! "wrapper, no wrap dir: status 127" 127 status)
  (check! "wrapper, no wrap dir: no log" (not (file-exists? w-log))))
(let-values ([(status out err)
              (run-capture (string-append "VHC_STEP0_LOG=" w-log " " abs-work "/okwrap/gcc -c x.c"))])
  (check-equal! "wrapper, good: status 0" 0 status)
  (let ([lines (split-lines (slurp-or-empty w-log))])
    (check! "wrapper, good: one other line, 5 fields"
            (and (= 1 (length lines))
                 (= 5 (length (split-tabs (car lines))))
                 (string=? "other" (car (split-tabs (car lines))))))))

;; With the stub cabal: its own gcc call is other, ar is ar, and the
;; deps step sees no wrapper.
(define cabal-tools-log (string-append abs-work "/cabal-tools.log"))
(setup! (string-append "rm -f " cabal-tools-log))
(let-values ([(status out err) (stub-run (string-append s0c-env " STUB_TOOLS=1")
                                         "step0 cabal-group")])
  (unless (no-setup? err)
    (check-equal! "step0 cabal tools: status 0" 0 status)
    (unless (= 0 status) (printf "step0 cabal tools stderr:\n~a" err))
    (check-equal! "step0 cabal tools: TT roles"
                  '(("ar" "1") ("other" "1"))
                  (tt-roles (slurp-or-empty (string-append s0c-out "/step0/cabal-group.tsv"))))
    (let ([lines (split-lines (slurp-or-empty cabal-tools-log))])
      (check! "step0 cabal tools: the deps step saw the real gcc"
              (and (member (string-append "build deps=1 gcc=" fake-bin "/gcc") lines) #t))
      (check! "step0 cabal tools: the timed build saw the wrapper"
              (and (member (string-append "build deps= gcc=" abs-work
                                          "/build/step0/cabal-group/.wrap/gcc")
                           lines)
                   #t)))
    ;; step0 gets no hc shim: its cabal calls get the real hc.
    (let ([calls (append (cabal-calls "build") (cabal-calls "list-bin"))])
      (check! "step0 cabal tools: cabal gets the real hc, not a shim"
              (and (pair? calls)
                   (for-all (lambda (l)
                              (and (contains? l " --with-compiler=/bin/true ")
                                   (not (contains? l "/.hc/"))))
                            calls))))))

;; And build never sees the step0 wrappers, though .wrap is still there
;; from the run above.
(setup! (string-append "rm -f " cabal-tools-log))
(let-values ([(status out err)
              (stub-run (string-append "BENCH_BUILD_RUNS=1 STUB_TOOLS=1 " tools-path)
                        "build cabal-group")])
  (unless (no-setup? err)
    (check-equal! "build cabal tools: status 0" 0 status)
    (let ([lines (split-lines (slurp-or-empty cabal-tools-log))])
      (check! "build cabal tools: no call saw .wrap"
              (and (pair? lines)
                   (file-exists? (string-append abs-work "/build/step0/cabal-group/.wrap/gcc"))
                   (for-all (lambda (l)
                              (and (contains? l (string-append " gcc=" fake-bin "/gcc"))
                                   (not (contains? l "/.wrap/"))))
                            lines))))))
