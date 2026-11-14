;;; Compiles mini files with the sample compiler, and maybe runs them.
;;; run.ss [--werror] [--run] [--max-diags N] FILE...
;;; Exit status: 0 if all is well, 1 if a file has errors, is missing or
;;; fails when it runs, 2 for bad usage. The work is in
;;; (tests sample driver): only eval is here, since checked code can't
;;; use it.
(import (chezscheme) (tests sample driver))

;; The code is Chez code: see Note [Generated names] in
;; (tests sample codegen).
(define (evaluate code) (eval code (environment '(chezscheme))))

(exit (run-main (cdr (command-line)) evaluate))
