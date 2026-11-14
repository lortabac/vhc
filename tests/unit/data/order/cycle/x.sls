;;; Used by tests/unit/order.ss: x imports y, y imports x.
(library (x) (export) (import (chezscheme) (y)))
