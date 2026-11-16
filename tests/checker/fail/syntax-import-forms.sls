;;; Imports: no version, no library wrapper, for only at the top.
(library (tests checker fail syntax-import-forms)
  (export f)
  (import (chezscheme)
          (rnrs base (6))
          (library (rnrs lists))
          (only (for (rnrs io simple) run) display))

  (define (f) 1))
