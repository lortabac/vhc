;;; Golden scope: nested import sets, and for.
(library (tests unit data scope sets)
  (export)
  (import (prefix (rename (only (rnrs lists) assq memq) (assq find-pair)) l:)
          (except (rnrs lists) assq assv assoc memq memv member memp partition
                  fold-left fold-right filter find exists for-all cons* assp)
          (rename (prefix (tests unit data scope dep) d:) (d:g d:value))
          (for (only (rnrs base) =) run)
          (only (chezscheme) r6rs:=)))
