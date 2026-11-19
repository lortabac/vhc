;;; tools/boot-export.sh genprim with a fake ghc and a fake source tree
;;; (no GHC 9.14.1 source needed, no network).
;;; Runs, outputs, log, time and stamp. A second run is up to date. A
;;; missing output or a new source stamp runs it again. A wrong GHC, no
;;; boot-source stamp and an unknown step are refused. A failing step
;;; removes its stamp. The source tree is not written.
(import (chezscheme) (tests harness) (tests unit-util))

(define work "build/test-boot-export")
(define cwd (current-directory))

;; Makes a path absolute (the driver wants an absolute BOOT_DIR).
(define (abs-path p) (string-append cwd "/" p))

(define (setup! cmd)
  (check! (string-append "setup: " cmd) (= 0 (system cmd))))

;;; The fake source tree and the fake ghc

;; The tree has the genprimopcode dir and primops.txt.pp, with a LINE
;; pragma line that must be dropped.
(define tree (abs-path (string-append work "/tree")))
(setup! (string-append "rm -rf " work " && mkdir -p " work
                       "/tree/utils/genprimopcode "
                       work "/tree/compiler/GHC/Builtin " work "/boot/src"))
(setup! (string-append "echo 'main = ()' > " tree
                       "/utils/genprimopcode/Main.hs"))
(setup! (string-append "printf '{-# LINE 1 \"x\" #-}\\nprimop A\\nprimop B\\n' > "
                       tree "/compiler/GHC/Builtin/primops.txt.pp"))

;; The fake ghc. --make writes a script for the exe and a file into
;; -outputdir (like .o files). With FAKE_FAIL set, --make fails. -E
;; copies the input.
(define fake-ghc (abs-path (string-append work "/fake-ghc.sh")))
(call-with-output-file fake-ghc
  (lambda (p)
    (display "#!/bin/sh
[ \"$1\" = --numeric-version ] && { echo \"${FAKE_VER:-9.14.1}\"; exit 0; }
[ \"${GHC_ENVIRONMENT:-}\" = - ] || exit 3
out=; in=; od=; mk=0
while [ $# -gt 0 ]; do
  case $1 in
    -o) out=$2; shift ;;
    -outputdir) od=$2; shift ;;
    --make) mk=1 ;;
    *.pp) in=$1 ;;
  esac
  shift
done
if [ $mk = 1 ]; then
  [ -z \"${FAKE_FAIL:-}\" ] || { echo 'fake ghc: boom'; exit 1; }
  echo obj > \"$od/Main.o\"
  printf '#!/bin/sh\\ncat > /dev/null\\necho \"module fake $1\"\\n' > \"$out\"
  chmod +x \"$out\"
else
  cp \"$in\" \"$out\"
fi
" p))
  'replace)
(setup! (string-append "chmod +x " fake-ghc))

;;; Helpers

(define boot (abs-path (string-append work "/boot")))

;; Runs the driver on a step. ENV is a string of VAR=value assignments.
(define (run-export step env)
  (run-capture (string-append "env BOOT_DIR=" boot " GHC=" fake-ghc " " env
                              " sh tools/boot-export.sh " step)))

;; Writes the boot-source stamp.
(define (stamp! text)
  (call-with-output-file (string-append boot "/src/.done")
    (lambda (p) (display text p) (newline p))
    'replace))

;; A file in BOOT_DIR/gen.
(define (gen f) (string-append boot "/gen/" f))

;; The sorted file list of the tree, to see that nothing is written.
(define (tree-files)
  (run-capture (string-append "find " tree " -type f | sort")))

;;; No stamp, unknown step

(let-values ([(status out err) (run-export "genprim" "")])
  (check-equal! "no stamp: status 1" 1 status)
  (check! "no stamp: message" (contains? err "boot-source")))

;; The step name is checked first: exit 2 and nothing created.
(let-values ([(status out err) (run-export "nope" "")])
  (check-equal! "unknown step: status 2" 2 status)
  (check! "unknown step: nothing created"
          (not (file-exists? (string-append boot "/logs")))))

;;; A good run

(stamp! (string-append "tree " tree))
(define before (let-values ([(s o e) (tree-files)]) o))

(let-values ([(status out err) (run-export "genprim" "")])
  (check-equal! "run: status 0" 0 status)
  (check! "run: says running" (contains? out "genprim: running")))
(check! "run: primops.txt has no LINE"
        (and (contains? (slurp (gen "primops.txt")) "primop B")
             (not (contains? (slurp (gen "primops.txt")) "{-# LINE"))))
(check! "run: wrappers"
        (contains? (slurp (gen "PrimopWrappers.hs")) "--make-haskell-wrappers"))
(check! "run: prim" (contains? (slurp (gen "Prim.hs")) "--make-haskell-source"))
(check! "run: object in outputdir" (file-exists? (gen "genprimopcode/obj/Main.o")))
(check! "run: log" (file-exists? (string-append boot "/logs/genprim.log")))
(check! "run: time has wall"
        (contains? (slurp (string-append boot "/logs/genprim.time")) "wall"))
(check! "run: stamp" (file-exists? (string-append boot "/stamps/genprim")))
(check-equal! "run: tree untouched" before
              (let-values ([(s o e) (tree-files)]) o))

(let-values ([(status out err) (run-export "genprim" "")])
  (check-equal! "again: status 0" 0 status)
  (check! "again: up to date" (contains? out "genprim: up to date")))

;;; Running again

;; An output is gone.
(setup! (string-append "rm " (gen "Prim.hs")))
(let-values ([(status out err) (run-export "genprim" "")])
  (check! "output gone: runs" (contains? out "genprim: running"))
  (check! "output gone: back" (file-exists? (gen "Prim.hs"))))

;; A source dir that does not exist is refused.
(stamp! "tree /elsewhere")
(let-values ([(status out err) (run-export "genprim" "")])
  (check! "bad source dir: refused" (not (= 0 status))))

;; A new source stamp (same tree, other text): runs again.
(stamp! (string-append "tree " tree "/"))
(let-values ([(status out err) (run-export "genprim" "")])
  (check! "new stamp: runs" (contains? out "genprim: running")))

;;; Refusals and failures

(let-values ([(status out err) (run-export "genprim" "FAKE_VER=9.12.2")])
  (check-equal! "wrong ghc: status 1" 1 status)
  (check! "wrong ghc: message" (contains? err "9.14.1")))

;; The ghc passes the version check and fails --make. The stamp and the
;; time file from the good run must be gone, and the log says why.
(check! "failing step: stamp there before"
        (file-exists? (string-append boot "/stamps/genprim")))
(setup! (string-append "rm " (gen "Prim.hs")))
(let-values ([(status out err) (run-export "genprim" "FAKE_FAIL=1")])
  (check-equal! "failing step: status 1" 1 status)
  (check! "failing step: says failed" (contains? err "genprim: FAILED")))
(check! "failing step: stamp removed"
        (not (file-exists? (string-append boot "/stamps/genprim"))))
(check! "failing step: time removed"
        (not (file-exists? (string-append boot "/logs/genprim.time"))))
(check! "failing step: log has the reason"
        (contains? (slurp (string-append boot "/logs/genprim.log")) "boom"))
