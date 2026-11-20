;;; tools/nofib-convert.sh and tools/nofib-vars.awk: the awk extractor on
;;; Makefile snippets, the converter on a fake nofib tree. No GHC, no
;;; network, no nofib checkout.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-nofib-convert")
(define tools "tools")

;; Runs a setup command. A failure is a failed check, not odd errors later.
(define (setup! cmd)
  (check! (string-append "setup: " cmd) (= 0 (system cmd))))

;; Writes text to path (no newline added), making its dir first.
(define (put! path text)
  (setup! (string-append "mkdir -p $(dirname " path ")"))
  (call-with-output-file path (lambda (p) (put-string p text)) 'replace))

;; No BENCH_* from the user, and none of the converter's own settings.
(define clean-env
  (string-append bench-clean-env " -u NOFIB_COMMIT -u BOOT_TIMEOUT -u GHC"))

(setup! (string-append "rm -rf " work " && mkdir -p " work))

;;; nofib-vars.awk

;; The extractor's output for a Makefile text, as one string.
(define (vars-of name text)
  (let ([mk (string-append work "/vars/" name "/Makefile")])
    (put! mk text)
    (let-values ([(status out err)
                  (run-capture (string-append "awk -v prog=" name " -f " tools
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

;;; nofib-convert.sh on a fake tree, no GHC

(define conv (string-append work "/conv"))
(put! (string-append conv "/nofib-common/NofibUtils.hs") "module NofibUtils where\n")
(put! (string-append conv "/spectral/grp/Common.hs") "common = 1\n")

;; Makes program dir path (under conv) with these files: a list of
;; (name . text) pairs.
(define (program! path files)
  (for-each (lambda (f) (put! (string-append conv "/" path "/" (car f)) (cdr f)))
            files))

;; Runs nofib-convert.sh. Returns status, notes (stdout) and stderr.
(define (convert path dest)
  (run-capture (string-append clean-env " sh " tools "/nofib-convert.sh "
                              conv " " path " "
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
