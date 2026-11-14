;;; Used by tests/unit/order.ss: a imports b, b imports c.
(library (a) (export) (import (chezscheme) (b)))
