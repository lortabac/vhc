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
