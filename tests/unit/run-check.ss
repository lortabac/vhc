;;; tools/run-check.ss without a boot store: usage and a missing store
;;; are exit 2. The stamp: missing outputs, a missing stamp or a changed
;;; key make the 11 stale. Timing lines and the status. make run-check
;;; runs the real thing (D220).
(import (chezscheme) (tests harness) (tests unit-util) (tests run-hs))

(define work "build/test-run-check")

(system (string-append "rm -rf " work " && mkdir -p " work))

(define (run-check args)
  (run-capture (string-append (scheme-command) " --program tools/run-check.ss " args)))

;;; Usage and the store

(let-values ([(st o e) (run-check "a b")])
  (check-equal! "usage: status 2" 2 st)
  (check! "usage: message" (contains? e "usage: run-check CORE-DIR OBJ-DIR WORK-DIR")))

(let-values ([(st o e) (run-check (string-append work "/none " work "/obj " work "/w"))])
  (check-equal! "no store: status 2" 2 st)
  (check! "no store: message" (contains? e "no boot store: "))
  (check! "no store: says BOOT_DIR" (contains? e "BOOT_DIR=/abs/path"))
  (check-equal! "no store: no work dir" #f (file-exists? (string-append work "/w"))))

;; A fake store: the 11 as empty files.
(define core (string-append work "/core"))
(system (string-append "mkdir -p " core "/ghc-internal"))
(for-each (lambda (m)
            (call-with-output-file (string-append core "/ghc-internal/" m ".vcore")
              (lambda (p) (display "" p))))
          primitive-modules)
(delete-file (string-append core "/ghc-internal/GHC.Internal.Tuple.vcore"))

(let-values ([(st o e) (run-check (string-append core " " work "/obj " work "/w"))])
  (check-equal! "a missing module: status 2" 2 st)
  (check! "a missing module: names it" (contains? e "GHC.Internal.Tuple.vcore")))

(call-with-output-file (string-append core "/ghc-internal/GHC.Internal.Tuple.vcore")
  (lambda (p) (display "" p)))

;;; The stamp

(define cdir (string-append core "/ghc-internal"))
(define obj (string-append work "/obj"))

(check-equal! "11 modules" 11 (length primitive-modules))
(check-equal! "22 outputs" 22 (length (module-outputs obj)))
(check! "stale: no outputs" (modules-stale? cdir obj))

(system (string-append "mkdir -p " obj "/ghc-internal"))
(for-each (lambda (f) (call-with-output-file f (lambda (p) (display "x" p))))
          (module-outputs obj))
(check! "stale: no stamp" (modules-stale? cdir obj))

(write-stamp! cdir obj)
(check-equal! "fresh after the stamp" #f (modules-stale? cdir obj))
(check! "the key has the root"
        (starts-with? (stamp-key cdir) (string-append "root " (current-directory) "\n")))
(check! "the key has a runtime object"
        (contains? (stamp-key cdir) "build/obj/vhc/runtime"))

;; The export's stamp is in the key: another export, another key.
(define stamp-a (string-append work "/stamp-a"))
(define stamp-b (string-append work "/stamp-b"))
(call-with-output-file stamp-a (lambda (p) (display "k\nrun 1 2\n" p)))
(call-with-output-file stamp-b (lambda (p) (display "k\nrun 3 4\n" p)))
(check! "the key has the export stamp"
        (contains? (export-stamp-key cdir stamp-a) "export k\nrun 1 2\n\n"))
(check! "another export, another key"
        (not (string=? (export-stamp-key cdir stamp-a) (export-stamp-key cdir stamp-b))))
(check! "the same export, the same key"
        (string=? (export-stamp-key cdir stamp-a) (export-stamp-key cdir stamp-a)))
(check! "no stamp: none in the key"
        (contains? (export-stamp-key cdir (string-append work "/nope")) "export none\n"))
(system (string-append "mkdir -p " work "/stamps"))
(call-with-output-file (string-append work "/stamps/ghc-internal")
  (lambda (p) (display "k\nrun 5 6\n" p)))
(check! "the key reads BOOT_DIR/stamps/ghc-internal"
        (contains? (stamp-key cdir) "export k\nrun 5 6\n\n"))
(delete-file (string-append work "/stamps/ghc-internal"))

;; A .vcore that changes size changes the key.
(call-with-output-file (string-append cdir "/GHC.Internal.Magic.vcore")
  (lambda (p) (display "changed" p)) 'replace)
(check! "stale: a .vcore changed" (modules-stale? cdir obj))
(write-stamp! cdir obj)
(check-equal! "fresh again" #f (modules-stale? cdir obj))

(delete-file (string-append obj "/ghc-internal/GHC.Internal.Debug.vbi"))
(check! "stale: an output gone" (modules-stale? cdir obj))
(call-with-output-file (string-append obj "/ghc-internal/GHC.Internal.Debug.vbi")
  (lambda (p) (display "x" p)))

(call-with-output-file (stamp-path obj)
  (lambda (p) (display "root /elsewhere\n" p))
  'replace)
(check! "stale: another key" (modules-stale? cdir obj))

;;; A failed compile of the 11: no stamp, every module row compile
;;; (none has its .so and .vbi), every program skipped, status not 0.
;;; The fake .vcore files are empty, so they don't read.

(define obj2 (string-append work "/obj2"))
(system (string-append "mkdir -p " obj2 "/ghc-internal"))
(call-with-output-file (stamp-path obj2) (lambda (p) (display "old\n" p)))

(let-values ([(st o e) (run-check (string-append core " " obj2 " " work "/w2"))])
  (check! "failed compile: status 1 or 2" (and (memv st '(1 2)) #t))
  (check-equal! "failed compile: no stamp" #f (file-exists? (stamp-path obj2)))
  (check! "failed compile: module rows say compile" (contains? o "  compile\n"))
  (check-equal! "failed compile: no ok module" #f (contains? o "  ok\n"))
  (check! "failed compile: programs skipped" (contains? o "  skipped\n")))

;;; Timing lines and status

(define timing-text
  (string-append "timing ghc-internal GHC.Internal.Magic read 1.500\n"
                 "noise\n"
                 "timing-total read 2.250\n"
                 "timing-total chez 10\n"))

(define (timing->list t) (list (timing-module t) (timing-phase t) (timing-ms t)))

(check-equal! "timing lines" '(("GHC.Internal.Magic" "read" 1.5))
              (map timing->list (timing-lines timing-text "timing")))
(check-equal! "timing-total lines" '(("" "read" 2.25) ("" "chez" 10))
              (map timing->list (timing-lines timing-text "timing-total")))
(check-equal! "status: 2 wins" 2 (worst-status 2 1))
(check-equal! "status: 1 over 0" 1 (worst-status 0 1))
(check-equal! "sh-quote" "'a'\\''b'" (sh-quote "a'b"))
