;;; tools/boot-source.sh on a fake release tarball (no network).
;;; Good tarball: extracted, stamp written, second run does nothing.
;;; Wrong sha: exit 1, both sums, nothing extracted, no stamp. A tree
;;; without HsBaseConfig.h.in: exit 1 naming it. A good tree: stamp only.
;;; Download from a file:// url: a bad one is removed. A damaged
;;; extracted tree is extracted again. A bad pin file is refused. A
;;; relative BOOT_DIR and a VHC_GHC_SRC with a backslash are refused.
;;; A tree stamp without VHC_GHC_SRC keeps the tree (no download, stamp
;;; unchanged); a gone or broken tree is exit 1. A sha stamp with the
;;; tarball gone is exit 1, no download; no stamp downloads.
;;; The script runs without the user's GHC_PACKAGE_PATH, BOOT_JOBS,
;;; VHC_PLUGIN and VHC_GHC_SRC.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-boot-source")

;; The user's settings must not reach the script.
(define clean-env "env -u GHC_PACKAGE_PATH -u BOOT_JOBS -u VHC_PLUGIN -u VHC_GHC_SRC")

;; The script wants an absolute BOOT_DIR.
(define (abs-path p) (string-append (current-directory) "/" p))

(define files
  '("libraries/ghc-internal/configure"
    "libraries/ghc-internal/include/HsBaseConfig.h.in"
    "utils/genprimopcode/Lexer.hs"))

;; Runs a setup command. A failure is a failed check, not odd errors later.
(define (setup! cmd)
  (check! (string-append "setup: " cmd) (= 0 (system cmd))))

;; Makes dir/ghc-9.14.1 with the three files.
(define (make-tree dir)
  (for-each
   (lambda (f)
     (let ([path (string-append dir "/ghc-9.14.1/" f)])
       (setup! (string-append "mkdir -p $(dirname " path ") && echo x > " path))))
   files))

;; Runs the script with BOOT_DIR boot (made absolute), VHC_GHC_SRC src
;; and the pin file.
(define (boot-source boot src pin)
  (run-capture (string-append clean-env " VHC_GHC_SRC=" src " GHC_SRC_SHA256_FILE=" pin
                              " sh tools/boot-source.sh " (abs-path boot))))

;; Same, but downloads from the file:// url of the fake tarball.
(define (boot-download boot pin)
  (run-capture (string-append clean-env " GHC_SRC_URL=file://"
                              (current-directory) "/" tarball
                              " GHC_SRC_SHA256_FILE=" pin
                              " sh tools/boot-source.sh " (abs-path boot))))

(setup! (string-append "rm -rf " work " && mkdir -p " work "/in"))

;; The fake release, its real sum and a wrong one.
(make-tree (string-append work "/in"))
(define tarball (string-append work "/fake.tar.xz"))
(setup! (string-append "tar -cJf " tarball " -C " work "/in ghc-9.14.1"))
(define good-pin (string-append work "/good-sha"))
(define bad-pin (string-append work "/bad-sha"))
(define zeros (make-string 64 #\0))
(setup! (string-append "sha256sum " tarball " | cut -d ' ' -f 1 > " good-pin))
(setup! (string-append "echo " zeros " > " bad-pin))
(define sum (car (split-lines (slurp good-pin))))

;;; Good tarball

(define good (string-append work "/good"))

(let-values ([(status out err) (boot-source good tarball good-pin)])
  (check-equal! "good: status 0" 0 status)
  (check-equal! "good: no stderr" "" err)
  (check! "good: extracted"
          (file-exists? (string-append good "/src/ghc-9.14.1/utils/genprimopcode/Lexer.hs")))
  (check-equal! "good: stamp" (list sum)
                (split-lines (slurp (string-append good "/src/.done"))))
  (check! "good: says extracted" (contains? out "extracted")))

;; A marker file shows the second run does not extract again.
(setup! (string-append "touch " good "/src/ghc-9.14.1/marker"))
(let-values ([(status out err) (boot-source good tarball good-pin)])
  (check-equal! "second run: status 0" 0 status)
  (check! "second run: up to date" (contains? out "up to date"))
  (check! "second run: marker still there"
          (file-exists? (string-append good "/src/ghc-9.14.1/marker"))))

;;; Wrong sha

(define bad (string-append work "/bad"))

(let-values ([(status out err) (boot-source bad tarball bad-pin)])
  (check-equal! "wrong sha: status 1" 1 status)
  (check! "wrong sha: got sum" (contains? err sum))
  (check! "wrong sha: want sum" (contains? err zeros))
  (check! "wrong sha: nothing extracted"
          (not (file-exists? (string-append bad "/src/ghc-9.14.1"))))
  (check! "wrong sha: no stamp" (not (file-exists? (string-append bad "/src/.done")))))

;;; Download (file:// url, no network)

(define dl-bad (string-append work "/dl-bad"))

;; A bad download is removed: no tarball, no .part, no stamp.
(let-values ([(status out err) (boot-download dl-bad bad-pin)])
  (check-equal! "download, wrong sha: status 1" 1 status)
  (check! "download, wrong sha: both sums" (and (contains? err sum) (contains? err zeros)))
  (check! "download, wrong sha: no tarball"
          (not (file-exists? (string-append dl-bad "/src/ghc-9.14.1-src.tar.xz"))))
  (check! "download, wrong sha: no .part"
          (not (file-exists? (string-append dl-bad "/src/ghc-9.14.1-src.tar.xz.part"))))
  (check! "download, wrong sha: no stamp"
          (not (file-exists? (string-append dl-bad "/src/.done")))))

(define dl (string-append work "/dl"))

(let-values ([(status out err) (boot-download dl good-pin)])
  (check-equal! "download: status 0" 0 status)
  (check! "download: tarball kept"
          (file-exists? (string-append dl "/src/ghc-9.14.1-src.tar.xz")))
  (check-equal! "download: stamp" (list sum)
                (split-lines (slurp (string-append dl "/src/.done")))))

;; Needed file removed: the second run extracts again.
(setup! (string-append "rm " dl "/src/ghc-9.14.1/utils/genprimopcode/Lexer.hs"))
(let-values ([(status out err) (boot-download dl good-pin)])
  (check-equal! "damaged tree: status 0" 0 status)
  (check! "damaged tree: extracted again"
          (file-exists? (string-append dl "/src/ghc-9.14.1/utils/genprimopcode/Lexer.hs"))))

;;; Bad pin file

(let-values ([(status out err) (boot-source (string-append work "/pin") tarball
                                            (string-append work "/in/ghc-9.14.1/utils/genprimopcode/Lexer.hs"))])
  (check-equal! "bad pin file: status 1" 1 status)
  (check! "bad pin file: message" (contains? err "bad pin")))

;;; Trees

(define tree (string-append work "/in/ghc-9.14.1"))

;; A tree ignores the pin, so a wrong one is fine here.
;; The path is relative: the stamp must hold the absolute one.
(let-values ([(status out err) (boot-source (string-append work "/tree") tree bad-pin)])
  (check-equal! "tree: status 0" 0 status)
  (check! "tree: stamp says where"
          (contains? (slurp (string-append work "/tree/src/.done")) tree))
  (check! "tree: stamp path is absolute"
          (starts-with? (slurp (string-append work "/tree/src/.done")) "tree /"))
  (check! "tree: stamp path in output"
          (contains? out (string-append work "/tree/src/.done")))
  (check! "tree: nothing extracted"
          (not (file-exists? (string-append work "/tree/src/ghc-9.14.1")))))

;;; Tree stamp, no VHC_GHC_SRC: the stamped tree is used again

;; GHC_SRC_URL points to a file that does not exist: a download would fail.
(define (boot-stamped boot)
  (run-capture (string-append clean-env " GHC_SRC_URL=file://"
                              (abs-path (string-append work "/no-such"))
                              " GHC_SRC_SHA256_FILE=" good-pin
                              " sh tools/boot-source.sh " (abs-path boot))))

;; Makes a boot dir (under work) whose src/.done is the given text.
(define (make-stamp! name text)
  (setup! (string-append "mkdir -p " work "/" name "/src && echo '" text "' > "
                         work "/" name "/src/.done")))

(define (no-tarball? name)
  (not (file-exists? (string-append work "/" name "/src/ghc-9.14.1-src.tar.xz"))))

(let* ([stamp (string-append work "/tree/src/.done")]
       [before (slurp stamp)])
  (let-values ([(status out err) (boot-stamped (string-append work "/tree"))])
    (check-equal! "stamped tree: status 0" 0 status)
    (check! "stamped tree: says so" (contains? out "using the tree"))
    (check! "stamped tree: no download" (not (contains? out "downloading")))
    (check-equal! "stamped tree: stamp unchanged" before (slurp stamp))
    (check! "stamped tree: nothing extracted"
            (not (file-exists? (string-append work "/tree/src/ghc-9.14.1"))))
    (check! "stamped tree: no tarball" (no-tarball? "tree"))))

;; The tree is gone: exit 1 naming it, no download.
(make-stamp! "gone" (string-append "tree " (abs-path work) "/nope"))
(let-values ([(status out err) (boot-stamped (string-append work "/gone"))])
  (check-equal! "gone tree: status 1" 1 status)
  (check! "gone tree: names it" (contains? err (string-append (abs-path work) "/nope")))
  (check! "gone tree: no download" (not (contains? out "downloading")))
  (check! "gone tree: no tarball" (no-tarball? "gone")))

;; A broken tree (an empty dir has none of the needed files).
(setup! (string-append "mkdir -p " work "/broken-tree"))
(make-stamp! "broken" (string-append "tree " (abs-path work) "/broken-tree"))
(let-values ([(status out err) (boot-stamped (string-append work "/broken"))])
  (check-equal! "broken tree: status 1" 1 status)
  (check! "broken tree: names a file" (contains? err "libraries/ghc-internal/configure"))
  (check! "broken tree: no download" (not (contains? out "downloading"))))

;; A relative path or a backslash in the stamp is refused.
(make-stamp! "rel-stamp" "tree some/dir")
(let-values ([(status out err) (boot-stamped (string-append work "/rel-stamp"))])
  (check-equal! "relative stamp: status 1" 1 status)
  (check! "relative stamp: message" (contains? err "must be absolute"))
  (check! "relative stamp: no download" (not (contains? out "downloading"))))
(make-stamp! "bs-stamp" "tree /a\\b")
(let-values ([(status out err) (boot-stamped (string-append work "/bs-stamp"))])
  (check-equal! "backslash stamp: status 1" 1 status)
  (check! "backslash stamp: message" (contains? err "backslash"))
  (check! "backslash stamp: no download" (not (contains? out "downloading"))))

;; A sha stamp whose tarball is gone: exit 1, no download, stamp kept.
(make-stamp! "shastamp" sum)
(let-values ([(status out err) (boot-download (string-append work "/shastamp") good-pin)])
  (check-equal! "sha stamp, no tarball: status 1" 1 status)
  (check! "sha stamp, no tarball: names VHC_GHC_SRC" (contains? err "VHC_GHC_SRC"))
  (check! "sha stamp, no tarball: remove hint"
          (contains? err (string-append "remove " (abs-path work) "/shastamp/src/.done")))
  (check! "sha stamp, no tarball: no download" (not (contains? out "downloading")))
  (check! "sha stamp, no tarball: no tarball" (no-tarball? "shastamp"))
  (check-equal! "sha stamp, no tarball: stamp unchanged" (list sum)
                (split-lines (slurp (string-append work "/shastamp/src/.done")))))

;; No stamp at all: downloads (file:// url).
(setup! (string-append "mkdir -p " work "/nostamp/src"))
(let-values ([(status out err) (boot-download (string-append work "/nostamp") good-pin)])
  (check-equal! "no stamp: status 0" 0 status)
  (check! "no stamp: downloads" (contains? out "downloading"))
  (check! "no stamp: tarball kept" (not (no-tarball? "nostamp")))
  (check-equal! "no stamp: stamp" (list sum)
                (split-lines (slurp (string-append work "/nostamp/src/.done")))))

;; A sha stamp and VHC_GHC_SRC=tree: the tree wins, the stamp becomes a tree stamp.
(make-stamp! "sha-tree" sum)
(let-values ([(status out err) (boot-source (string-append work "/sha-tree") tree good-pin)])
  (check-equal! "sha stamp, tree: status 0" 0 status)
  (check! "sha stamp, tree: tree stamp"
          (starts-with? (slurp (string-append work "/sha-tree/src/.done")) "tree /")))

;; VHC_GHC_SRC still wins over a tree stamp.
(let-values ([(status out err) (boot-source (string-append work "/sw-tar") tree good-pin)])
  (check-equal! "switch setup: status 0" 0 status))
(let-values ([(status out err) (boot-source (string-append work "/sw-tar") tarball good-pin)])
  (check-equal! "tree stamp, tarball: status 0" 0 status)
  (check-equal! "tree stamp, tarball: sha stamp" (list sum)
                (split-lines (slurp (string-append work "/sw-tar/src/.done"))))
  (check! "tree stamp, tarball: extracted"
          (file-exists? (string-append work "/sw-tar/src/ghc-9.14.1/"
                                       "utils/genprimopcode/Lexer.hs"))))

(setup! (string-append "cp -r " tree " " work "/tree2"))
(let-values ([(status out err) (boot-source (string-append work "/sw-tree") tree good-pin)])
  (check-equal! "switch setup 2: status 0" 0 status))
(let-values ([(status out err) (boot-source (string-append work "/sw-tree")
                                            (string-append work "/tree2") good-pin)])
  (check-equal! "tree stamp, other tree: status 0" 0 status)
  (check! "tree stamp, other tree: stamp names it"
          (contains? (slurp (string-append work "/sw-tree/src/.done"))
                     (string-append (abs-path work) "/tree2"))))

;;; Paths

(let-values ([(status out err)
              (run-capture (string-append clean-env " VHC_GHC_SRC=" tree
                                          " GHC_SRC_SHA256_FILE=" good-pin
                                          " sh tools/boot-source.sh " work "/rel"))])
  (check-equal! "relative BOOT_DIR: status 1" 1 status)
  (check! "relative BOOT_DIR: message" (contains? err "BOOT_DIR must be absolute"))
  (check! "relative BOOT_DIR: nothing made"
          (not (file-exists? (string-append work "/rel")))))

;; A tree whose path has a backslash (it would go into a Haskell string).
(setup! (string-append "cp -r " tree " '" work "/a\\b'"))
(let-values ([(status out err)
              (boot-source (string-append work "/slash") (string-append "'" work "/a\\b'")
                           good-pin)])
  (check-equal! "VHC_GHC_SRC backslash: status 1" 1 status)
  (check! "VHC_GHC_SRC backslash: message" (contains? err "VHC_GHC_SRC has a space"))
  (check! "VHC_GHC_SRC backslash: no stamp"
          (not (file-exists? (string-append work "/slash/src/.done")))))

(setup! (string-append "rm " tree "/libraries/ghc-internal/include/HsBaseConfig.h.in"))
(let-values ([(status out err) (boot-source (string-append work "/short") tree good-pin)])
  (check-equal! "short tree: status 1" 1 status)
  (check! "short tree: names the file" (contains? err "HsBaseConfig.h.in"))
  (check! "short tree: no stamp"
          (not (file-exists? (string-append work "/short/src/.done")))))
