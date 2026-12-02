;;; Times the loops of a compiled toy module (S06.T00 self-test). Also
;;; the template of the T01/T02 drivers: load the .so files, take the
;;; loops with top-proc, run them with run-group.
;;;
;;; Run with common.sh's m2_scheme, against the runtime root the .so
;;; was compiled with:
;;;   selftest.ss PREFIX CFG TOY.so
;;; Rows: PREFIX.empty.CFG and PREFIX.sum.CFG, each with -bytes, -gc
;;; and -gc-count (see run-group in harness.ss).
;;; Env:
;;;   M2_N      iterations per loop (default 10^8)
;;;   M2_RUNS   counted rounds (default 5)
;;;   M2_WRONG  1: the sum row expects a value off by one (a negative
;;;             test)
;;; Exit 0 ok. 1 wrong result, or a loop raised. 2 bad setup or any
;;; other error.
(load (string-append (or (getenv "M2_BENCH") ".") "/harness.ss"))
(import (m2-bench harness))

;; The three copies of a loop, as thunks on n.
(define (copies names n)
  (map (lambda (name)
         (let ([f (top-proc name)])
           (lambda () (f n))))
       names))

(define (main args)
  (unless (= (length args) 3)
    (fail 2 "usage: selftest.ss PREFIX CFG TOY.so"))
  (let ([prefix (car args)]
        [cfg (cadr args)])
    (load-runtime!)
    (load-so! (caddr args))
    ;; From the env: cp0 can't see them.
    (let* ([n (env-count "M2_N" 100000000)]
           [runs (env-count "M2_RUNS" 5)]
           [w (getenv "M2_WRONG")]
           [wrong (if (and w (string=? w "1")) 1 0)])
      (run-group
       (list (make-bench (string-append prefix ".empty." cfg)
                         "counting loop, per iteration"
                         n
                         (copies '(m2:Toy.emptyA m2:Toy.emptyB m2:Toy.emptyC) n))
             (make-bench (string-append prefix ".sum." cfg)
                         "one Box per iteration, field read back"
                         (+ (quotient (* n (- n 1)) 2) wrong)
                         (copies '(m2:Toy.sumA m2:Toy.sumB m2:Toy.sumC) n)))
       n runs (chez-version)))))

;; Any other error is exit 2. fail and check! exit by themselves; a
;; raise inside a timed loop is exit 1 (run-group).
(guard (c [else
           (display "selftest.ss: " (current-error-port))
           (display (condition-text c) (current-error-port))
           (newline (current-error-port))
           (exit 2)])
  (main (cdr (command-line))))
