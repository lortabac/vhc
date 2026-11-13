;;; tools/gen-types.sh refuses bad .chr files, with a clear message.
(import (chezscheme) (tests harness) (tests unit-util))

;; Runs gen-types.sh into build/test-gen/out, with chr/ as the shared
;; dir and group as the only group. Returns the exit status and what it
;; printed on stderr.
(define (gen group)
  (let-values ([(status out err)
                (run-capture (string-append "sh tools/gen-types.sh build/test-gen/out chr "
                                            group))])
    (values status err)))

;; Starts with an empty build/test-gen.
(define (fresh!)
  (system "rm -rf build/test-gen && mkdir -p build/test-gen"))

(define (failed-with? group text)
  (fresh!)
  (let-values ([(status err) (gen group)])
    (and (not (= 0 status)) (contains? err text))))

(check! "a warning fails the script"
        (failed-with? "tests/unit/data/chr-warn" "YCHR-20101"))
(check! "a duplicate module name fails the script"
        (failed-with? "tests/unit/data/chr-dup" "two modules named scheme"))
(check! "a wrong module name fails the script"
        (failed-with? "tests/unit/data/chr-name" "expected ':- module(wrong"))

;; Deleting a module that another one uses must not leave the group
;; looking up to date.
(fresh!)
(system "mkdir build/test-gen/src && cp tests/unit/data/chr-use/*.chr build/test-gen/src")
(let-values ([(status err) (gen "build/test-gen/src")])
  (check-equal! "a group with two modules generates" 0 status))
(system "rm build/test-gen/src/base.chr")
(let-values ([(status err) (gen "build/test-gen/src")])
  (check! "deleting a used module fails the script"
          (not (= 0 status))))

;;; --program and --import

;; The program group, copied so a test can touch its .chr file.
(define program-dir "build/test-gen/src/chr_prog")

(define program-file "build/test-gen/out/ychr/generated/chr_prog.sls")

(define program-stamp "build/test-gen/out/.stamp-prog-chr_prog")

;; Runs gen-types.sh with chr_prog as the program and one --import for
;; each of specs. Returns the exit status and what it printed on stdout.
(define (gen-program specs)
  (let-values ([(status out err)
                (run-capture
                 (string-append
                  "sh tools/gen-types.sh --program " program-dir
                  (apply string-append
                         (map (lambda (spec) (string-append " --import '" spec "'"))
                              specs))
                  " build/test-gen/out chr " program-dir))])
    (values status out)))

;; The exit status of gen-program.
(define (gen-program-status specs)
  (let-values ([(status out) (gen-program specs)])
    status))

(fresh!)
(system (string-append "mkdir -p " program-dir
                       " && cp tests/unit/data/chr_prog/chr_prog.chr " program-dir))
(check-equal! "--program generates" 0 (gen-program-status '("(x y)")))
(check! "the program has the import" (contains? (slurp program-file) "(x y)"))

(let ([before (file-modification-time program-file)])
  (let-values ([(status out) (gen-program '("(x y)"))])
    (check-equal! "second run: status 0" 0 status)
    (check-equal! "second run: prints nothing" "" out))
  (check! "second run: file not touched"
          (time=? before (file-modification-time program-file))))

(check-equal! "a new import: status 0" 0 (gen-program-status '("(x z)")))
(check! "a new import regenerates" (contains? (slurp program-file) "(x z)"))
(check! "a new import: the old one is gone"
        (not (contains? (slurp program-file) "(x y)")))

(check-equal! "two imports: status 0"
              0 (gen-program-status '("(x y)" "(only (a b) c)")))
(check! "two imports: both in the program"
        (contains? (slurp program-file) "(x y) (only (a b) c))"))

;; A touched input regenerates, but the same text doesn't rewrite the
;; file, so Chez doesn't recompile its users.
(let ([before (file-modification-time program-file)])
  (system (string-append "touch " program-dir "/chr_prog.chr"))
  (let-values ([(status out) (gen-program '("(x y)" "(only (a b) c)"))])
    (check-equal! "a touched input: status 0" 0 status)
    (check! "a touched input regenerates the program"
            (contains? out "gen-types: program chr_prog")))
  (check! "a touched input: same text, file not touched"
          (time=? before (file-modification-time program-file))))

;; Runs gen-types.sh with chr-use as the program and group as the only
;; group. Returns whether it failed with msg on stderr.
(define (program-refused? group msg)
  (let-values ([(status out err)
                (run-capture (string-append
                              "sh tools/gen-types.sh --program tests/unit/data/chr-use"
                              " build/test-gen/out chr " group))])
    (and (not (= 0 status)) (contains? err msg))))

(check! "--program must be a group"
        (program-refused? program-dir "not one of the groups"))
(check! "a program name with - is refused"
        (program-refused? "tests/unit/data/chr-use" "the dir name must be"))

;; Without --program the program and its stamp are removed.
(run-capture (string-append "sh tools/gen-types.sh build/test-gen/out chr " program-dir))
(check! "no --program: the program is removed" (not (file-exists? program-file)))
(check! "no --program: its stamp is removed" (not (file-exists? program-stamp)))
