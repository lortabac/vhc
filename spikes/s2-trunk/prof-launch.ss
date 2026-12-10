;;; Runs a --script with Chez's source profiler on. Usage:
;;;   scheme --script prof-launch.ss FILE ARG...
;;; trunk-root.sh --profile writes F/scheme, a wrapper that runs
;;; "scheme --script FILE ARG..." through this.
;;; Why: Chez counts an inlined copy of a profiled runtime procedure
;;; only when the code it is inlined into is compiled with
;;; compile-profile 'source too. The generated code has no source
;;; annotations, so it gets no counters of its own: only the runtime's
;;; inlined copies count. So vhc-backend (trunk objects, programs) and
;;; vhc-link (the trailer) run under this. FILE sees (command-line) as
;;; (FILE ARG...), as with --script FILE.
(import (chezscheme))

(let ([args (command-line-arguments)])
  (when (null? args)
    (display "prof-launch.ss: usage: scheme --script prof-launch.ss FILE ARG...\n"
             (current-error-port))
    (exit 2))
  (compile-profile 'source)
  (command-line args)
  (command-line-arguments (cdr args))
  (load (car args)))
