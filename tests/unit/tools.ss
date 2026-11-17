;;; tools/check-tools.sh reports bad setups.
(import (chezscheme) (tests harness) (tests unit-util))

;; Runs check-tools.sh with the given env assignments. Returns the exit
;; status and what it printed on stderr.
(define (run-tools env)
  (let-values ([(status out err)
                (run-capture (string-append env " sh tools/check-tools.sh"))])
    (values status err)))

(define (failed-with? env text)
  (let-values ([(status err) (run-tools env)])
    (and (not (= 0 status)) (contains? err text))))

(check! "bad SCHEME fails"
        (failed-with? "SCHEME=nope" "error: 'nope' not found"))
(check! "bad YCHR fails"
        (failed-with? "YCHR=nope" "error: 'nope' not found"))
(check! "bad YCHR_DIR fails"
        (failed-with? "YCHR_DIR=/nonexistent" "error: YCHR_DIR=/nonexistent"))
(let-values ([(status err) (run-tools "YCHR_COMMIT=deadbeef")])
  (check-equal! "wrong pin exits 0" 0 status)
  (check! "wrong pin warns"
          (contains? err "warning: YCHR HEAD is not the pinned commit")))

;;; GHC and cabal

;; Fake binaries are sh scripts in build/test-tools.
(define fake-dir "build/test-tools")
(system (string-append "rm -rf " fake-dir " && mkdir -p " fake-dir))

;; Writes an executable sh script fake-dir/name with body. Returns its
;; absolute path.
(define (fake-tool! name body)
  (let ([path (string-append (current-directory) "/" fake-dir "/" name)])
    (call-with-output-file
     path
     (lambda (p) (display (string-append "#!/bin/sh\n" body "\n") p)))
    (system (string-append "chmod +x " path))
    path))

;; A ghc that prints version for --numeric-version and info for --info.
(define (fake-ghc! name version info)
  (fake-tool! name (string-append "case $1 in\n"
                                  "  --numeric-version) echo " version " ;;\n"
                                  "  --info) echo '" info "' ;;\n"
                                  "esac")))

;; A cabal that prints version for --numeric-version.
(define (fake-cabal! name version)
  (fake-tool! name (string-append "echo " version)))

;; ghc --info texts: all good, no interpreter, not dynamic.
(define good-info " [(\"Have interpreter\",\"YES\")\n ,(\"GHC Dynamic\",\"YES\")]")
(define no-interp-info " [(\"Have interpreter\",\"NO\")\n ,(\"GHC Dynamic\",\"YES\")]")
(define static-info " [(\"Have interpreter\",\"YES\")\n ,(\"GHC Dynamic\",\"NO\")]")

(check! "bad GHC fails" (failed-with? "GHC=nope" "error: 'nope' not found"))
(check! "bad CABAL fails" (failed-with? "CABAL=nope" "error: 'nope' not found"))
(check! "old GHC fails"
        (failed-with? (string-append "GHC=" (fake-ghc! "ghc-old" "9.12.2" good-info))
                      "need 9.14.1"))
(check! "GHC with no interpreter fails"
        (failed-with? (string-append "GHC=" (fake-ghc! "ghc-no-interp" "9.14.1"
                                                       no-interp-info))
                      "can't load plugin libraries"))
(check! "static GHC fails"
        (failed-with? (string-append "GHC=" (fake-ghc! "ghc-static" "9.14.1"
                                                       static-info))
                      "can't load plugin libraries"))
(check! "old cabal fails"
        (failed-with? (string-append "CABAL=" (fake-cabal! "cabal-old" "3.14.2.0"))
                      "need 3.16 or newer"))
(check! "empty cabal version fails"
        (failed-with? (string-append "CABAL=" (fake-cabal! "cabal-empty" "''"))
                      "need 3.16 or newer"))
(let-values ([(status err)
              (run-tools (string-append "GHC=" (fake-ghc! "ghc-good" "9.14.1" good-info)
                                        " CABAL=" (fake-cabal! "cabal-new" "4.0.0.0")))])
  (check-equal! "good fake GHC and cabal 4.0 exit 0" 0 status))
