;;; tools/gen-types.sh refuses bad .chr files, with a clear message.
(import (chezscheme) (tests harness) (tests unit-util))

;; Runs gen-types.sh into build/test-gen/out, with chr/ as the shared
;; dir and group as the only group. Returns the exit status and what it
;; printed on stderr.
(define (gen group)
  (let ([status (system (string-append
                         "sh tools/gen-types.sh build/test-gen/out chr "
                         group " >/dev/null 2>build/test-gen/err.txt"))])
    (values status (slurp "build/test-gen/err.txt"))))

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
;; each of specs. Returns the exit status.
(define (gen-program specs)
  (system (string-append
           "sh tools/gen-types.sh --program " program-dir
           (apply string-append
                  (map (lambda (spec) (string-append " --import '" spec "'")) specs))
           " build/test-gen/out chr " program-dir
           " >build/test-gen/out.txt 2>build/test-gen/err.txt")))

;; What the last gen-program printed on stdout.
(define (last-out) (slurp "build/test-gen/out.txt"))

(fresh!)
(system (string-append "mkdir -p " program-dir
                       " && cp tests/unit/data/chr_prog/chr_prog.chr " program-dir))
(check-equal! "--program generates" 0 (gen-program '("(x y)")))
(check! "the program has the import" (contains? (slurp program-file) "(x y)"))

(let ([before (file-modification-time program-file)])
  (check-equal! "second run: status 0" 0 (gen-program '("(x y)")))
  (check-equal! "second run: prints nothing" "" (last-out))
  (check! "second run: file not touched"
          (time=? before (file-modification-time program-file))))

(check-equal! "a new import: status 0" 0 (gen-program '("(x z)")))
(check! "a new import regenerates" (contains? (slurp program-file) "(x z)"))
(check! "a new import: the old one is gone"
        (not (contains? (slurp program-file) "(x y)")))

(check-equal! "two imports: status 0" 0 (gen-program '("(x y)" "(only (a b) c)")))
(check! "two imports: both in the program"
        (contains? (slurp program-file) "(x y) (only (a b) c))"))

(system (string-append "touch " program-dir "/chr_prog.chr"))
(check-equal! "a changed input: status 0" 0 (gen-program '("(x y)" "(only (a b) c)")))
(check! "a changed input regenerates the program"
        (contains? (last-out) "gen-types: program chr_prog"))

(let ([status (system (string-append
                       "sh tools/gen-types.sh --program tests/unit/data/chr-use"
                       " build/test-gen/out chr " program-dir
                       " >/dev/null 2>build/test-gen/err.txt"))])
  (check! "--program must be a group"
          (and (not (= 0 status))
               (contains? (slurp "build/test-gen/err.txt") "not one of the groups"))))

(let ([status (system (string-append
                       "sh tools/gen-types.sh --program tests/unit/data/chr-use"
                       " build/test-gen/out chr tests/unit/data/chr-use"
                       " >/dev/null 2>build/test-gen/err.txt"))])
  (check! "a program name with - is refused"
          (and (not (= 0 status))
               (contains? (slurp "build/test-gen/err.txt") "the dir name must be"))))

;; Without --program the program and its stamp are removed.
(system (string-append "sh tools/gen-types.sh build/test-gen/out chr "
                       program-dir " >/dev/null 2>&1"))
(check! "no --program: the program is removed" (not (file-exists? program-file)))
(check! "no --program: its stamp is removed" (not (file-exists? program-stamp)))
