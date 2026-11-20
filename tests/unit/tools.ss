;;; tools/check-tools.sh and tools/install-chez.sh refuse bad setups.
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

;;; Chez version

(define good-tools
  (string-append "GHC=" (fake-ghc! "ghc-good2" "9.14.1" good-info)
                 " CABAL=" (fake-cabal! "cabal-good2" "3.16.1.0")))
(define chez-pin (car (split-lines (slurp "tools/chez-version"))))
(define old-scheme (fake-tool! "scheme-old" "echo 10.3.0"))
(define pin-scheme
  (fake-tool! "scheme-pin"
              (string-append "case $1 in --version) echo " chez-pin
                             " ;; *) echo 'ta6le threaded' ;; esac")))
(define single-scheme
  (fake-tool! "scheme-single"
              (string-append "case $1 in --version) echo " chez-pin
                             " ;; *) echo 'ta6le unthreaded' ;; esac")))

(check! "old Chez fails"
        (failed-with? (string-append good-tools " SCHEME=" old-scheme)
                      (string-append "is Chez 10.3.0, need " chez-pin ": set SCHEME")))
(let-values ([(status out err)
              (run-capture (string-append good-tools " SCHEME=" old-scheme
                                          " sh tools/check-tools.sh --stamp"))])
  (check! "old Chez fails with --stamp"
          (and (not (= 0 status))
               (contains? err (string-append "is Chez 10.3.0, need " chez-pin
                                             ": set SCHEME")))))
(check! "unthreaded Chez fails"
        (failed-with? (string-append good-tools " SCHEME=" single-scheme)
                      "is not a threaded Chez: rebuild with --threads"))
(let-values ([(status err)
              (run-tools (string-append good-tools " SCHEME=" pin-scheme))])
  (check-equal! "pinned Chez exits 0" 0 status))
(let-values ([(status out err)
              (run-capture (string-append good-tools " SCHEME=" pin-scheme
                                          " sh tools/check-tools.sh --stamp"))])
  (check-equal! "stamp exits 0" 0 status)
  (check! "stamp has the Chez version"
          (contains? out (string-append "chez: " chez-pin " ta6le threaded"))))

;;; tools/install-chez.sh (never for real: it downloads)

;; Runs install-chez.sh with args. Returns status, stdout, stderr.
(define (run-install args)
  (run-capture (string-append "sh tools/install-chez.sh " args)))

(let-values ([(status out err)
              (run-install (string-append chez-pin " /opt/x --dry-run"))])
  (check-equal! "dry run exits 0" 0 status)
  (check! "dry run shows the configure line"
          (contains? out "./configure --threads --installprefix='/opt/x'"))
  (check! "dry run shows the url"
          (contains? out (string-append "v" chez-pin "/csv" chez-pin ".tar.gz")))
  (check! "dry run shows the pin"
          (contains? out (car (split-lines (slurp "tools/chez-sha256"))))))
(let-values ([(status out err) (run-install "10.3.0 /opt/x --dry-run")])
  (check! "wrong version refused"
          (and (= 1 status) (contains? err "tools/chez-version says"))))
(let-values ([(status out err)
              (run-install (string-append chez-pin " rel/dir --dry-run"))])
  (check! "relative prefix refused"
          (and (= 1 status) (contains? err "must be absolute"))))
(let-values ([(status out err) (run-install chez-pin)])
  (check-equal! "missing prefix is a usage error" 2 status))
