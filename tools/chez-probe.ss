;; Prints the machine type and whether Chez is threaded (check-tools.sh).
(import (chezscheme))
(display (machine-type))
(display " ")
(display (if (threaded?) "threaded" "unthreaded"))
(newline)
