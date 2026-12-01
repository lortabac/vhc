;;; Broken on purpose: the library opened here never closes, so its page
;;; carries the banner (spec §3, D22).
(library (x) (import (chezscheme))
