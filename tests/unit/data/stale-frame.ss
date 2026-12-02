;;; Used by tests/unit/run.ss: crashes with a catch# frame up.
(import (chezscheme) (vhc runtime control))
(prim:catch^ (lambda (s) (car 1)) (lambda (e s) 'stale-handler-ran))
