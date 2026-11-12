(import (vhc rt))
(define |main:Main.main|
  (lambda (s) (display (|base:GHC.Internal.List.$wlenAcc| (|base:GHC.Internal.Enum.eftInt| 1 20000000) 0)) (newline)))
(vhc-start |main:Main.main|)
