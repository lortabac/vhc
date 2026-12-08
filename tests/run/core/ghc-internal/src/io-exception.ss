;;; The source of tests/run/core/ghc-internal/io-exception.vcore: make
;;; gen-vcore-fixtures builds it with tools/vcore-build.ss. Edit this,
;;; not the .vcore. A small GHC.Internal.IO.Exception for
;;; tests/run/core/main: the two exceptions the runtime raises by name
;;; (runtime-roots).
(import (chezscheme) (tests core-src))

`((vhc-core 2)
  (header "ghc-internal" "GHC.Internal.IO.Exception" (flags 1 () ())
          ((dep "ghc-internal" "GHC.Internal.Exception.Type")) () #t)
  ,@(ghc-extids '("ErrorMsg"))
  ,@main-extdecls
  ,(top-bind `(e "ghc-internal" "GHC.Internal.IO.Exception" "blockedIndefinitelyOnMVar")
             exc-t (error-msg "thread blocked indefinitely in an MVar operation"))
  ,(top-bind `(e "ghc-internal" "GHC.Internal.IO.Exception" "blockedIndefinitelyOnSTM")
             exc-t (error-msg "thread blocked indefinitely in an STM transaction")))
