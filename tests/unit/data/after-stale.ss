;;; Used by tests/unit/run.ss after stale-frame.ss: run.ss reset the
;;; frame, so a raise here is a plain Scheme raise.
(import (chezscheme) (tests harness)
        (vhc runtime control) (vhc runtime exception) (vhc runtime thread))
(check-equal! "after a crash: no frame" '() (thread-handlers (current-thread)))
(check! "after a crash: a raise is not caught"
        (guard (c [(haskell-exception? c) #t])
          (prim:raise^ 'x)
          #f))
