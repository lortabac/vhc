;;; Used by tests/unit/scope.ss: a read error.
(library (tests unit data scope broken)
  (export x)
  (import (chezscheme))
  (define x 1)
