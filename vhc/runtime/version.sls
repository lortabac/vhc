;;; Placeholder for the runtime library.
;;; vhc/runtime is checked with --no-types (spec §2.3, Scope).
(library (vhc runtime version)
  (export runtime-version)
  (import (chezscheme))

  ;; Version of the runtime library.
  (define runtime-version "0"))
