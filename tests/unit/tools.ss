;;; tools/check-tools.sh reports bad setups.
(import (chezscheme) (tests harness) (tests unit-util))

;; Runs check-tools.sh with the given env assignments. Returns the exit
;; status and what it printed on stderr.
(define (run-tools env)
  (let ([status (system (string-append
                         env " sh tools/check-tools.sh >/dev/null"
                         " 2>build/tools-err.txt"))])
    (list status (slurp "build/tools-err.txt"))))

(define (failed-with? env text)
  (let ([r (run-tools env)])
    (and (not (= 0 (car r))) (contains? (cadr r) text))))

(check! "bad SCHEME fails"
  (failed-with? "SCHEME=nope" "error: 'nope' not found"))
(check! "bad YCHR fails"
  (failed-with? "YCHR=nope" "error: 'nope' not found"))
(check! "bad YCHR_DIR fails"
  (failed-with? "YCHR_DIR=/nonexistent" "error: YCHR_DIR=/nonexistent"))
(let ([r (run-tools "YCHR_COMMIT=deadbeef")])
  (check-equal! "wrong pin exits 0" 0 (car r))
  (check! "wrong pin warns"
    (contains? (cadr r) "warning: YCHR HEAD is not the pinned commit")))
