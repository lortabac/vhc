;;; The Core exporter plugin (plugin/): GHC loads it with
;;; -fplugin-library and it writes OUTDIR/UNIT/MOD.vcore. make test
;;; builds it first (make plugin).
(import (chezscheme) (tests harness) (tests unit-util))

(define out "build/test-plugin")
(define so "build/plugin/libvhc-export.so")
(define hello "tests/core/hs/Hello.hs")
(define dotted "tests/core/hs/A/B.hs")
(define out-arg "[\"build/test-plugin\"]")

(system (string-append "rm -rf " out " && mkdir -p " out))

;; The -fplugin-library flag with the given arg list (Haskell syntax),
;; quoted for sh. GHC dlopens the path, so make it absolute.
(define (plugin-flag args)
  (string-append "'-fplugin-library=" (current-directory) "/" so
                 ";vhc-export;VHC.Export.Plugin;" args "'"))

;; The command that compiles source with the plugin and flags.
(define (ghc-command source args flags)
  (string-append (ghc-bin) " -outputdir " out "/obj "
                 (plugin-flag args) " " flags " " source))

;; Runs ghc-command. Returns the exit status, stdout and stderr. Prints
;; stderr when GHC fails, to help fix it.
(define (ghc-run source args flags)
  (let-values ([(status stdout stderr) (run-capture (ghc-command source args flags))])
    (unless (= 0 status)
      (printf "ghc exited ~a:\n~a" status stderr))
    (values status stdout stderr)))

;; Deletes path if it is there.
(define (delete-if-there! path)
  (when (file-exists? path) (delete-file path)))

;; The first datum in path.
(define (read-first path)
  (call-with-input-file path read))

;; Index of sub in str, or #f.
(define (index-of str sub)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) i]
        [else (loop (+ i 1))]))))

;;; Output file

(check! "plugin .so is built" (file-exists? so))

(define vcore (string-append out "/main/Hello.vcore"))
(delete-if-there! vcore)
(let-values ([(status stdout stderr) (ghc-run hello out-arg "-c -fforce-recomp")])
  (check-equal! "ghc with the plugin exits 0" 0 status))
(check! "writes OUTDIR/main/Hello.vcore" (file-exists? vcore))
(when (file-exists? vcore)
  (let ([d (read-first vcore)])
    (check! "reads as a list headed vhc_core"
            (and (pair? d) (eq? (car d) 'vhc_core)))
    (check-equal! "header datum" '(vhc_core 1 (module "main" "Hello")) d))
  (check-equal! "one canonical line" "(vhc_core 1 (module \"main\" \"Hello\"))\n"
                (slurp vcore)))
(check! "no tmp file left" (not (file-exists? (string-append vcore ".tmp"))))

;;; Recompile

;; In --make mode the .hi is up to date, so GHC would skip the module.
;; The plugin asks for a recompile, so the .vcore comes back. (-c turns
;; the recompile check off, so it can't test this.)
(let-values ([(status stdout stderr) (ghc-run hello out-arg "--make -no-link")])
  (check-equal! "first --make exits 0" 0 status))
(delete-if-there! vcore)
(let-values ([(status stdout stderr) (ghc-run hello out-arg "--make -no-link")])
  (check-equal! "second --make exits 0" 0 status)
  (check! "second --make says the plugin forced it"
          (contains? stdout "Impure plugin forced recompilation")))
(check! "plugin forces a recompile" (file-exists? vcore))

;;; File names

(define foo-vcore (string-append out "/foo/Hello.vcore"))
(delete-if-there! foo-vcore)
(let-values ([(status stdout stderr)
              (ghc-run hello out-arg "-c -fforce-recomp -this-unit-id foo")])
  (check-equal! "-this-unit-id foo exits 0" 0 status))
(check! "unit dir is the unit id" (file-exists? foo-vcore))

(define dotted-vcore (string-append out "/main/A.B.vcore"))
(delete-if-there! dotted-vcore)
(let-values ([(status stdout stderr) (ghc-run dotted out-arg "-c -fforce-recomp")])
  (check-equal! "A.B exits 0" 0 status))
(check! "dotted module keeps its dots" (file-exists? dotted-vcore))
(when (file-exists? dotted-vcore)
  (check-equal! "A.B header" '(vhc_core 1 (module "main" "A.B"))
                (read-first dotted-vcore)))

;;; Bad options

;; These fail on purpose, so run-capture, not ghc-run.
(for-each
 (lambda (args)
   (let-values ([(status stdout stderr)
                 (run-capture (ghc-command hello args "-c -fforce-recomp"))])
     (check! (string-append args ": fails") (not (= 0 status)))
     (check! (string-append args ": says why")
             (contains? stderr "vhc-export: no output directory"))))
 '("[]" "[\"\"]"))

(let-values ([(status stdout stderr)
              (run-capture (ghc-command hello "[\"build/test-plugin\",\"frob\"]"
                                        "-c -fforce-recomp"))])
  (check! "unknown option fails" (not (= 0 status)))
  (check! "unknown option says which"
          (contains? stderr "vhc-export: unknown option: frob")))

;;; Pass order

;; Ours runs before the first builtin pass. -dshow-passes writes to
;; stderr. GHC prints two spaces: "Core plugin: " <+> name.
(let-values ([(status stdout stderr)
              (ghc-run hello out-arg "-c -fforce-recomp -O1 -dshow-passes")])
  (let ([ours (index-of stderr "*** Core plugin:  vhc-export [Hello]")]
        [simpl (index-of stderr "*** Simplifier [Hello]")])
    (check-equal! "-O1 -dshow-passes exits 0" 0 status)
    (check! "pass shows in -dshow-passes" (number? ours))
    (check! "pass runs before the simplifier"
            (and (number? ours) (number? simpl) (< ours simpl)))))
