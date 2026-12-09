;;; The roots of a program (spec §9.1, D99, D247): the names besides
;;; the root module that vhc-run --main and vhc-link load. Their
;;; modules join the closure (Note [Load order] in (vhc backend load)).
(library (vhc backend roots)
  (export program-roots)
  (import (chezscheme)
          (only (vhc runtime exception) runtime-roots))

  ;; runMainIO, which :Main.main calls, then the names the runtime
  ;; looks up (runtime-roots). Mangled tops.
  (define program-roots
    (cons 'ghc-internal:GHC.Internal.TopHandler.runMainIO runtime-roots)))
