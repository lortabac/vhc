;;; explore.ss ROOT LIST OUT: the code explorer's launcher. The work is in
;;; (code-explorer main).
;;;
;;; make explorer runs it with $(CHEZ), which already sets the library paths
;;; (LIBDIRS in the Makefile), so unlike bin/vhc-check it has no paths to set.
;;; ROOT is argv[1], "." from the Makefile: main gets it and ignores it for
;;; now. The list file and the output dir are used as they are given.
;;;
;;; It loads the objects from build/ and compiles nothing:
;;; compile-imported-libraries is #f. A source newer than its object is
;;; loaded in memory instead, and nothing is written. So after an edit, run
;;; make explorer-build, or it may run old code.
;;;
;;; Exit status: that of (code-explorer main).
(import (chezscheme))

(compile-imported-libraries #f)

(import (code-explorer main))

(exit (main (command-line-arguments)))
