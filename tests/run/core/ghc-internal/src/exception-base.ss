;;; The source of tests/run/core/ghc-internal/exception-base.vcore:
;;; make gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit
;;; this, not the .vcore. A small GHC.Internal.Control.Exception.Base
;;; for tests/run/core/main: the exceptions the runtime raises by name
;;; (runtime-roots).
(import (chezscheme) (tests core-src))

`((vhc-core 2)
  (header "ghc-internal" "GHC.Internal.Control.Exception.Base" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Exception.Type")) () #t)
  ,@(ghc-extids '("ErrorMsg"))
  ,@main-extdecls
  ,(top-bind `(e "ghc-internal" "GHC.Internal.Control.Exception.Base" "nonTermination")
             exc-t (error-msg "<<loop>>"))
  ,(top-bind `(e "ghc-internal" "GHC.Internal.Control.Exception.Base" "nestedAtomically")
             exc-t (error-msg "Control.Concurrent.STM.atomically was nested"))
  ,(top-bind `(e "ghc-internal" "GHC.Internal.Control.Exception.Base"
                 "noMatchingContinuationPrompt")
             exc-t (error-msg (string-append "GHC.Internal.Exts.control0#: no matching"
                                             " prompt in the current continuation"))))
