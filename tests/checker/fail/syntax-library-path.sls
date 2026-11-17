;;; The library name must follow the file's path. It is still checked.
(library (tests checker fail wrong-path)
  (export f)
  (import (chezscheme))

  (define (f) (if 1)))
