;;; tests/run.ss and tools/build.ss, run as separate processes.
(import (chezscheme) (tests harness) (tests unit-util))

;; Runs a command. Returns (list status output), with stdout and stderr
;; in one string.
(define (run-cmd cmd)
  (let-values ([(status out err) (run-capture cmd)])
    (list status (string-append out err))))

(let ([r (run-cmd (string-append
                   (scheme-command) " --program tests/run.ss"
                   " tests/unit/data/mixed.ss tests/unit/data/crash.ss"
                   " tests/unit/data/exit.ss"))])
  (check! "run.ss exits 1 on failures" (= 1 (car r)))
  (check! "run.ss shows the failed check" (contains? (cadr r) "bad: FAIL"))
  (check! "run.ss shows the crash" (contains? (cadr r) "crash.ss: ERROR"))
  (check! "run.ss counts exit as a crash"
          (contains? (cadr r) "exit.ss: ERROR"))
  (check! "run.ss summary"
          (contains? (cadr r) "passed 1, failed 1, crashed 2")))

(let ([r (run-cmd (string-append
                   (scheme-command) " --program tests/run.ss"
                   " tests/unit/data/mixed.ss"))])
  (check! "run.ss exits 1 on one failure" (= 1 (car r))))

(let ([r (run-cmd (string-append
                   (scheme-command) " --program tests/run.ss"
                   " tests/unit/data/stale-frame.ss tests/unit/data/after-stale.ss"))])
  (check! "run.ss: the frame's crash counts" (contains? (cadr r) "stale-frame.ss: ERROR"))
  (check! "run.ss: the next file has no stale frame"
          (contains? (cadr r) "passed 2, failed 0, crashed 1")))

(let ([r (run-cmd (string-append
                   (scheme-command)
                   " --compile-imported-libraries --program tools/build.ss"
                   " tests/unit/data/mismatch.sls"))])
  (check! "build.ss fails on a name/path mismatch" (not (= 0 (car r))))
  (check! "build.ss says why"
          (contains? (cadr r) (string-append "does not match its path, expected"
                                             " (tests unit data mismatch)"))))
