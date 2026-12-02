;;; Checks a compiled gen-program module (spike S6, S06.T03):
;;;   gen-check.ss MODULE.so MODULE.EXPECT
;;; MODULE.so is module.ss of spikes/chez-pin/gen-program.ss, compiled
;;; by compile.ss. MODULE.EXPECT is its line "(fE 7) V". Loads the
;;; library and checks that (fE 7) gives V.
;;; Exit 0 ok, 1 wrong value or a raise in the call, 2 bad setup.
(load (string-append (or (getenv "M2_BENCH") ".") "/harness.ss"))
(import (m2-bench harness))

(define (main args)
  (unless (= (length args) 2)
    (fail 2 "usage: gen-check.ss MODULE.so MODULE.EXPECT"))
  (let* ([want (call-with-input-file (cadr args)
                 (lambda (p)
                   (let* ([call (read p)] [v (read p)])
                     (cons call v))))]
         [call (car want)])
    (load-so! (car args))
    (let ([got (guard (c [else
                          (fail 1 (string-append "gen-check: raised: "
                                                 (condition-text c)))])
                 (eval call (environment '(synth module))))])
      (check! (format #f "gen-check ~s" call) got (cdr want))))
  (exit 0))

(guard (c [else
           (display "gen-check.ss: " (current-error-port))
           (display-condition c (current-error-port))
           (newline (current-error-port))
           (exit 2)])
  (main (cdr (command-line))))
