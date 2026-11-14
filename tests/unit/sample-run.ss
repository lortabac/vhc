;;; Tests for run.ss: as a program, and run-main in this process.
(import (chezscheme) (tests harness) (tests unit-util) (tests sample driver))

;;; As a program

(define (run-ss args)
  (run-capture (string-append (scheme-command) " --program tests/sample/run.ss " args)))

(let-values ([(status out err) (run-ss "--run tests/sample/inputs/fact.mini")])
  (check-equal! "run.ss fact: status" 0 status)
  (check-equal! "run.ss fact: stdout" (slurp "tests/sample/inputs/fact.expected") out)
  (check-equal! "run.ss fact: no stderr" "" err))

(let-values ([(status out err) (run-ss "--run tests/sample/inputs/errors.mini")])
  (check-equal! "run.ss errors: status" 1 status)
  (check-equal! "run.ss errors: stdout"
                (slurp "tests/sample/inputs/errors.expected") out)
  (check-equal! "run.ss errors: no stderr" "" err))

(let-values ([(status out err)
              (run-ss "--werror --run tests/sample/inputs/closures.mini")])
  (check-equal! "run.ss --werror closures: status" 1 status)
  (check! "run.ss --werror closures: no value" (not (contains? out "value:")))
  (check! "run.ss --werror closures: error" (contains? out "error in form 3")))

(let-values ([(status out err) (run-ss "")])
  (check-equal! "run.ss with no args: status" 2 status)
  (check! "run.ss with no args: usage" (contains? out "usage")))

;;; run-main

(define (evaluate code) (eval code (environment '(chezscheme))))

;; The status and the output of run-main on args.
(define (main-of . args)
  (let* ([status #f]
         [out (with-output-to-string
               (lambda () (set! status (run-main args evaluate))))])
    (values status out)))

(let-values ([(status out) (main-of "--max-diags" "x" "tests/sample/inputs/fact.mini")])
  (check-equal! "--max-diags x: status" 2 status)
  (check! "--max-diags x: message" (contains? out "--max-diags wants a count")))

(let-values ([(status out) (main-of "--max-diags" "-1" "tests/sample/inputs/fact.mini")])
  (check-equal! "--max-diags -1: status" 2 status)
  (check! "--max-diags -1: the value is used up" (not (contains? out "unknown option"))))

(let-values ([(status out) (main-of "--max-diags")])
  (check-equal! "--max-diags at the end: status" 2 status))

(let-values ([(status out) (main-of "--bogus" "tests/sample/inputs/fact.mini")])
  (check-equal! "--bogus: status" 2 status)
  (check! "--bogus: message" (contains? out "unknown option --bogus")))

(let-values ([(status out) (main-of "--run")])
  (check-equal! "flags, no files: status" 0 status)
  (check-equal! "flags, no files: no output" "" out))

(let-values ([(status out) (main-of "tests/sample/inputs/nothing-here.mini")])
  (check-equal! "missing file: status" 1 status)
  (check! "missing file: message" (contains? out "error: no such file")))

(let-values ([(status out) (main-of "tests/sample/inputs/fact.mini")])
  (check-equal! "no --run: status" 0 status)
  (check! "no --run: no value" (not (contains? out "value:"))))

(let-values ([(status out) (main-of "--max-diags" "2" "tests/sample/inputs/errors.mini")])
  (check-equal! "--max-diags 2: status" 1 status)
  (check! "--max-diags 2: two diags"
          (and (contains? out "form 2: x is never used")
               (not (contains? out "form 3")))))

(let-values ([(status out) (main-of "--run" "tests/sample/inputs/errors.mini"
                                    "tests/sample/inputs/fact.mini")])
  (check-equal! "two files: status" 1 status)
  (check-equal! "two files: both outputs, in order"
                (string-append (slurp "tests/sample/inputs/errors.expected")
                               (slurp "tests/sample/inputs/fact.expected"))
                out))

;; Written under build/, so it is never committed.
(define boom "build/test-sample/boom.mini")
(define bad-utf-8 "build/test-sample/bad-utf-8.mini")
(unless (file-directory? "build/test-sample") (mkdir "build/test-sample"))
(when (file-exists? boom) (delete-file boom))
(call-with-output-file boom (lambda (p) (put-string p "(+ \"a\" 1)\n")))
(when (file-exists? bad-utf-8) (delete-file bad-utf-8))
(call-with-port (open-file-output-port bad-utf-8)
  (lambda (p) (put-bytevector p #vu8(#xff #xfe 49))))

(let-values ([(status out) (main-of "build/test-sample")])
  (check-equal! "a directory: status" 1 status)
  (check! "a directory: message" (contains? out "error: can't read the file")))

(let-values ([(status out) (main-of bad-utf-8)])
  (check-equal! "bad UTF-8: status" 1 status)
  (check! "bad UTF-8: message" (contains? out "error: can't read the file")))

(let-values ([(status out) (main-of "--run" boom)])
  (check-equal! "runtime error: status" 1 status)
  (check! "runtime error: message" (contains? out "runtime error:"))
  (check! "runtime error: code printed" (contains? out "code: ")))
