;;; Tests for (code-explorer file-kind): which tracked files are Scheme,
;;; which are .scm, which are YCHR, and which are text (spec §3, D18, G10).
;;; Data only: the text is an argument here, no file is read.
(import (chezscheme) (code-explorer file-kind) (code-explorer tests harness)
        (vhc match) (prefix (ychr ground-types cx_page) cx:))

;; A kind as the checks compare it.
(define (kind-view kind)
  (match kind
    [(cx:scheme_code) 'scheme]
    [(cx:scm_code) 'scm]
    [(cx:chr_code) 'chr]
    [(cx:plain_text) 'text]))

;; The kind of path, whose text is text.
(define (kind-of path text) (kind-view (file-kind path text)))

;; Chez's own script line, and three that are not it: another language's,
;; another language's that does take a --script, and a Scheme line with no
;; --script.
(define shebang "#!/usr/bin/env -S scheme --script\n(import (chezscheme))\n")
(define shell-script "#!/bin/sh\nexec true\n")
(define shell-script-with-flag "#!/bin/sh --script\n")
(define scheme-without-flag "#!/usr/bin/env scheme\n")

;;; By extension

(check-equal! "file-kind: .sls is Scheme" 'scheme (kind-of "vhc/std.sls" ""))
(check-equal! "file-kind: .ss is Scheme" 'scheme (kind-of "bin/vhc-check.ss" ""))
(check-equal! "file-kind: .scm is .scm" 'scm (kind-of "checker/prims/chez.scm" ""))
(check-equal! "file-kind: .chr is YCHR" 'chr (kind-of "vhc/chr/core.chr" ""))
(check-equal! "file-kind: .md is text" 'text (kind-of "STYLE.md" ""))
(check-equal! "file-kind: .tsv is text" 'text (kind-of "bench/step0/b/x.tsv" ""))
(check-equal! "file-kind: a dotfile's last dot is its extension" 'scm
              (kind-of "tests/unit/data/sigs/tables/.hidden.scm" ""))
;; The suffix is case-sensitive, and the text is never read for it.
(check-equal! "file-kind: .SLS is text" 'text (kind-of "a.SLS" shebang))
;; A broken .sls is still Scheme code: the extension decides, not the text.
(check-equal! "file-kind: a broken .sls is still Scheme" 'scheme
              (kind-of "tests/checker/fail/syntax-read-unbalanced.sls" "(library"))

;;; No extension

(check-equal! "file-kind: a Makefile is text" 'text (kind-of "Makefile" "all:\n"))
(check-equal! "file-kind: an extensionless name with no shebang is text" 'text
              (kind-of "tools/chez-version" "10.4.1\n"))
(check-equal! "file-kind: an extensionless script line is Scheme" 'scheme
              (kind-of "bin/vhc-check" shebang))
(check-equal! "file-kind: an extensionless /bin/sh script is text" 'text
              (kind-of "bin/vhc-check" shell-script))
(check-equal! "file-kind: a --script line that names no scheme is text" 'text
              (kind-of "bin/vhc-check" shell-script-with-flag))
(check-equal! "file-kind: a scheme line with no --script is text" 'text
              (kind-of "bin/vhc-check" scheme-without-flag))
(check-equal! "file-kind: an empty extensionless file is text" 'text
              (kind-of "ychr-commit" ""))

;;; A dot that is not the file's

;; The dot is in the directory, so the basename has no extension and its
;; text decides: this file is not Scheme however its first line reads.
(check-equal! "file-kind: a dot in a directory is no extension" 'text
              (kind-of "a.b/c" ""))
(check-equal! "file-kind: a directory named .sls is no extension" 'text
              (kind-of "x.sls/README" "plain\n"))
(check-equal! "file-kind: a directory named .sls hides no shebang" 'scheme
              (kind-of "x.sls/README" shebang))
(check-equal! "file-kind: a dot in a directory on a .sls" 'scheme
              (kind-of "code-explorer/tests/fixtures/tree/nested/lib.sls" ""))

;;; The fixtures the pages are built from

(check-equal! "file-kind: the fixture tree's kinds"
              (list 'scheme 'chr 'text 'scm 'scheme)
              (list (kind-of "nested/lib.sls" "x")
                    (kind-of "nested/deep/deep.chr" "x")
                    (kind-of "readme.txt" "x")
                    (kind-of "nested/tiny.scm" "x")
                    (kind-of "nested/script" shebang)))
