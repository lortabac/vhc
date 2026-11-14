;;; Used by tests/unit/run.ss: one pass and one failure.
(import (chezscheme) (tests harness))
(check! "good" #t)
(check! "bad" #f)
