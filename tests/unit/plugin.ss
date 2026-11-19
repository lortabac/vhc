;;; The Core exporter plugin (plugin/): GHC loads it with
;;; -fplugin-library and it writes OUTDIR/UNIT/MOD.vcore. make test
;;; builds it first (make plugin).
(import (chezscheme) (tests harness) (tests unit-util) (tests core-util))

(define out "build/test-plugin")
(define hello "tests/core/hs/Hello.hs")
(define dotted "tests/core/hs/A/B.hs")
(define out-arg (string-append "[\"" out "\"]"))

(system (string-append "rm -rf " out " && mkdir -p " out))

;; The command that compiles source with the plugin and flags.
(define (ghc-command source args flags)
  (string-append (ghc-bin) " -package-env - -outputdir " out "/obj "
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

;; The second datum in path: the header.
(define (second-datum path)
  (let ([ds (read-all path)])
    (if (and (pair? ds) (pair? (cdr ds))) (cadr ds) 'no-header)))

;; The lines joined, each with a LF after it.
(define (lines . xs)
  (apply string-append (map (lambda (x) (string-append x "\n")) xs)))

;; The flags of a module compiled with no -O and no pragma: level 0,
;; ON and OFF as GHC's -O0 sets them.
(define o0-flags
  (string-append
   "(flags 0 (\"-fignore-interface-pragmas\" \"-fomit-interface-pragmas\")"
   " (\"-fcross-module-specialise\" \"-fenable-rewrite-rules\""
   " \"-fexpose-all-unfoldings\" \"-fignore-asserts\" \"-fpedantic-bottoms\""
   " \"-fspecialise\" \"-fspecialise-aggressively\" \"-fstrictness\""
   " \"-funbox-small-strict-fields\" \"-funbox-strict-fields\" \"-fworker-wrapper\"))"))

;; The DEPs of a module that imports only the Prelude. The unit id is
;; the installed GHC's.
(define prelude-deps "((dep \"base-4.22.0.0-2cc2\" \"Prelude\"))")

;;; Output file

(check! "plugin .so is built" (file-exists? plugin-so))

(define vcore (string-append out "/main/Hello.vcore"))
(delete-if-there! vcore)
(let-values ([(status stdout stderr) (ghc-run hello out-arg "-c -fforce-recomp")])
  (check-equal! "ghc with the plugin exits 0" 0 status))
(check! "writes OUTDIR/main/Hello.vcore" (file-exists? vcore))
(when (file-exists? vcore)
  (check-equal! "four datums: format line, header, two bindings" 4
                (length (read-all vcore)))
  ;; -c is one-shot mode; export.ss covers the store under --make.
  ;; String is a synonym, so greeting's type is List Char.
  (check-equal! "the whole file"
                (lines "(vhc-core 1)"
                       (string-append
                        "(header \"main\" \"Hello\" " o0-flags " " prelude-deps
                        " ((export nsvar (e \"main\" \"Hello\" \"greeting\"))) #f)")
                       (string-append
                        "(nonrec (id (e \"main\" \"Hello\" \"greeting\")"
                        " (tcon (e \"ghc-internal\" \"GHC.Internal.Types\" \"List\")"
                        " (tcon (e \"ghc-internal\" \"GHC.Internal.Types\" \"Char\")))"
                        " lifted #f)"
                        " (app (var (e \"ghc-internal\" \"GHC.Internal.CString\""
                        " \"unpackCString#\"))"
                        " (lit (string #vu8(104 101 108 108 111)))))")
                       (string-append
                        "(nonrec (id (e \"main\" \"Hello\" \"$trModule\")"
                        " (tcon (e \"ghc-internal\" \"GHC.Internal.Types\" \"Module\"))"
                        " lifted #f)"
                        " (app (var (e \"ghc-internal\" \"GHC.Internal.Types\""
                        " \"Module\"))"
                        " (app (var (e \"ghc-internal\" \"GHC.Internal.Types\""
                        " \"TrNameS\"))"
                        " (lit (string #vu8(109 97 105 110))))"
                        " (app (var (e \"ghc-internal\" \"GHC.Internal.Types\""
                        " \"TrNameS\"))"
                        " (lit (string #vu8(72 101 108 108 111))))))"))
                (slurp vcore))
  ;; Without the option: EXTERNALS is #f and there are no externals.
  (let ([h (second-datum vcore)])
    (check-equal! "no externals: EXTERNALS is #f" #f (and (pair? h) (list-ref h 6))))
  (check! "no externals: no extid or extdecl line"
          (not (exists (lambda (l) (or (starts-with? l "(extid ")
                                       (starts-with? l "(extdecl ")))
                       (split-lines (slurp vcore))))))
(check! "no tmp file left" (not (file-exists? (string-append vcore ".tmp"))))

;;; Externals

;; Hello again, with the option. The file is the same, apart from
;; EXTERNALS and the new lines. The lists are what Hello names: the
;; vars, then the tycons closed under naming (spec 6.1, Externals).
(define ext-vcore (string-append out "/ext/main/Hello.vcore"))
(delete-if-there! ext-vcore)
(let-values ([(status stdout stderr)
              (ghc-run hello (string-append "[\"" out "/ext\",\"externals\"]")
                       "-c -fforce-recomp")])
  (check-equal! "externals: exits 0" 0 status))
(check! "externals: writes the .vcore" (file-exists? ext-vcore))
(when (and (file-exists? ext-vcore) (file-exists? vcore))
  (let* ([ext-line? (lambda (l) (or (starts-with? l "(extid ")
                                    (starts-with? l "(extdecl ")))]
         [plain (split-lines (slurp vcore))]
         [with (split-lines (slurp ext-vcore))]
         [rest (filter (lambda (l) (not (ext-line? l))) with)]
         [ds (read-all ext-vcore)]
         [occ-of (lambda (name) (string-append (caddr name) "." (cadddr name)))])
    (check! "externals: the header ends #t)"
            (and (pair? (cdr with)) (contains? (cadr with) " #t)")
                 (not (contains? (cadr with) " #f)"))))
    (check! "externals: some extid" (exists (lambda (l) (starts-with? l "(extid ")) with))
    (check-equal! "externals: the other lines are the same, apart from line 2"
                  (cons (car plain) (cddr plain))
                  (if (pair? rest) (cons (car rest) (cddr rest)) '()))
    (check-equal! "externals: the extids"
                  '(("GHC.Internal.CString.unpackCString#" . vanilla)
                    ("GHC.Internal.Types.Module" . worker)
                    ("GHC.Internal.Types.TrNameS" . worker))
                  (map (lambda (d) (cons (occ-of (cadr d)) (list-ref d 4)))
                       (filter (lambda (d) (eq? (car d) 'extid)) ds)))
    (check-equal! "externals: the extdecls"
                  '("GHC.Internal.Prim.Addr#" "GHC.Internal.Prim.Char#"
                    "GHC.Internal.Prim.TYPE" "GHC.Internal.Types.Char"
                    "GHC.Internal.Types.Levity" "GHC.Internal.Types.List"
                    "GHC.Internal.Types.Module" "GHC.Internal.Types.RuntimeRep"
                    "GHC.Internal.Types.TrName" "GHC.Internal.Types.VecCount"
                    "GHC.Internal.Types.VecElem")
                  (map (lambda (d) (occ-of (cadr (cadr d))))
                       (filter (lambda (d) (eq? (car d) 'extdecl)) ds)))))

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
(when (file-exists? foo-vcore)
  (let ([h (second-datum foo-vcore)])
    (check-equal! "-this-unit-id foo: UNIT" "foo" (and (pair? h) (cadr h)))
    (check-equal! "-this-unit-id foo: the export is in unit foo"
                  '((export nsvar (e "foo" "Hello" "greeting")))
                  (and (pair? h) (list-ref h 5)))))

(define dotted-vcore (string-append out "/main/A.B.vcore"))
(delete-if-there! dotted-vcore)
(let-values ([(status stdout stderr) (ghc-run dotted out-arg "-c -fforce-recomp")])
  (check-equal! "A.B exits 0" 0 status))
(check! "dotted module keeps its dots" (file-exists? dotted-vcore))
(when (file-exists? dotted-vcore)
  (let ([h (second-datum dotted-vcore)])
    (check-equal! "A.B: MODULE" "A.B" (and (pair? h) (caddr h)))
    (check-equal! "A.B: the export" '((export nsvar (e "main" "A.B" "b")))
                  (and (pair? h) (list-ref h 5)))))

;;; Flags

;; One-shot mode reads OPTIONS_GHC too: -O1 on the command line, -O0
;; in the pragma.
(define flags-vcore (string-append out "/main/Flags.vcore"))
(delete-if-there! flags-vcore)
(let-values ([(status stdout stderr)
              (ghc-run "tests/core/hs/Flags.hs" out-arg "-c -fforce-recomp -O1")])
  (check-equal! "Flags -c -O1 exits 0" 0 status))
(check! "Flags -c writes Flags.vcore" (file-exists? flags-vcore))
(when (file-exists? flags-vcore)
  (let ([flags (let ([h (second-datum flags-vcore)]) (and (pair? h) (list-ref h 3)))])
    (check-equal! "Flags -c: level 0 from OPTIONS_GHC" 0
                  (and (pair? flags) (cadr flags)))
    (check! "Flags -c: -funbox-strict-fields is on"
            (and (pair? flags) (member "-funbox-strict-fields" (caddr flags)) #t))))

;;; :Main.main

;; GHC's root binder of a Main module is an e name in module :Main
;; (spec 6.1, Names). It calls the user's main through runMainIO.
(define main-vcore (string-append out "/main/Main.vcore"))
(define main-root "(nonrec (id (e \"main\" \":Main\" \"main\") ")
(define run-main-io
  "(var (e \"ghc-internal\" \"GHC.Internal.TopHandler\" \"runMainIO\"))")
(delete-if-there! main-vcore)
(let-values ([(status stdout stderr)
              (ghc-run "tests/core/hs/Main.hs" out-arg "-c -fforce-recomp")])
  (check-equal! "Main exits 0" 0 status))
(check! "Main writes Main.vcore" (file-exists? main-vcore))
(when (file-exists? main-vcore)
  ;; Format line, header, main, :Main.main and $trModule.
  (check-equal! "Main: five datums" 5 (length (read-all main-vcore)))
  (let ([root (find (lambda (line) (starts-with? line main-root))
                    (split-lines (slurp main-vcore)))])
    (check! "Main: has the :Main.main entry" (and root #t))
    (check! "Main: :Main.main calls runMainIO"
            (and root (contains? root run-main-io)))
    (check! "Main: :Main.main calls Main.main"
            (and root (contains? root "(var (e \"main\" \"Main\" \"main\"))")))))

;;; Determinism

;; Other uniques must give the same bytes: no output order may come
;; from a Unique (spec 6.1, Names). The externals are on, so their
;; sort is checked too. Each module is compiled three
;; times: with GHC's uniques, with shifted ones, and with uniques that
;; count down, which flips their order (as GHC's own test determ004).
;; A positive increment may keep the order of the fresh uniques, so
;; it alone could miss a sort or a map walk by Unique.
(define unique-runs
  '(("det1" . "")
    ("det2" . "-dinitial-unique=7777 -dunique-increment=13")
    ("det3" . "-dinitial-unique=16777215 -dunique-increment=-1")))

;; The mode and flags of a determinism run, before its own flags.
;; --make, so a fixture can import a helper (Families imports Fam.Base).
(define det-mode "--make -no-link -itests/core/hs -O1 -fforce-recomp ")

;; The .vcore files of the store at root, as sorted "UNIT/FILE" paths.
(define (store-files root)
  (define (vcore? f)
    (let ([n (string-length f)])
      (and (> n 6) (string=? (substring f (- n 6) n) ".vcore"))))
  (define (unit-files unit)
    (map (lambda (f) (string-append unit "/" f))
         (filter vcore? (directory-list (string-append root "/" unit)))))
  (if (file-directory? root)
      (list-sort string<? (apply append (map unit-files (directory-list root))))
      '()))

;; Each fixture gets its own store per run, so every .vcore it writes
;; (helpers too) is compared with det1's.
(for-each
 (lambda (name)
   ;; Compiles name into OUT/dir/name with flags. Returns the store.
   (define (run dir flags)
     (let ([store (string-append out "/" dir "/" name)])
       (let-values ([(status stdout stderr)
                     (ghc-run (string-append "tests/core/hs/" name ".hs")
                              (string-append "[\"" store "\",\"externals\"]")
                              (string-append det-mode flags))])
         (check-equal! (string-append name " " dir ": exits 0") 0 status)
         store)))
   (let* ([stores (map (lambda (r) (run (car r) (cdr r))) unique-runs)]
          [files (store-files (car stores))]
          [main (string-append "main/" name ".vcore")])
     (for-each
      (lambda (r store)
        (check! (string-append name " " (car r) ": writes the .vcore")
                (file-exists? (string-append store "/" main))))
      unique-runs stores)
     (for-each
      (lambda (r store)
        (check-equal! (string-append name " " (car r) ": same files as det1")
                      files (store-files store))
        (for-each
         (lambda (f)
           (let ([path (string-append store "/" f)])
             (when (file-exists? path)
               (check-equal! (string-append name " " (car r) ": " f
                                            ": same bytes as det1")
                             (slurp (string-append (car stores) "/" f))
                             (slurp path)))))
         files))
      (cdr unique-runs) (cdr stores))))
 '("Data" "Names" "Types" "Case" "Lits" "Reps" "Join" "Records" "Decls" "Decls0"
   "DeclsStrict" "Families" "Facts" "ImpSpec" "ImpSpec0" "FFI" "FFIUse" "Ext"
   "Big" "AbsBoot"))

;;; Ticks

;; Ticks are dropped before app and lam are flattened (spec 6.1,
;; Expressions).
;; - -g must give the same file as no flag. GHC moves its ticks inside
;;   lambdas, so -g can't test the flattening.
;; - -fhpc leaves a tick between curried's two lambdas. It also
;;   changes the rest of the Core, so we compare only the listed
;;   entries. Facts' entries hold unfolding templates, so this also
;;   checks that ticks are dropped from them. Not con: with -fhpc GHC
;;   gives its unfolding another GUIDANCE (boring_ok is False).
;; -hpcdir keeps the .mix files under OUT.

;; Compiles name into OUT/dir with flags. Returns the .vcore path.
(define (tick-run name dir flags)
  (let-values ([(status stdout stderr)
                (ghc-run (string-append "tests/core/hs/" name ".hs")
                         (string-append "[\"" out "/" dir "\"]")
                         (string-append "-c -O1 -fforce-recomp " flags))])
    (check-equal! (string-append name " " dir ": exits 0") 0 status)
    (string-append out "/" dir "/main/" name ".vcore")))

;; The line of entry occ in a .vcore of module name, or #f.
(define (entry-line path name occ)
  (let ([prefix (string-append "(nonrec (id (e \"main\" \"" name "\" \"" occ "\") ")])
    (find (lambda (line) (starts-with? line prefix)) (split-lines (slurp path)))))

(for-each
 (lambda (test)
   (let* ([name (car test)]
          [occs (cdr test)]
          [plain (tick-run name "tick-none" "")]
          [with-g (tick-run name "tick-g" "-g")]
          [with-hpc (tick-run name "tick-hpc"
                              (string-append "-fhpc -hpcdir " out "/hpc"))])
     (check! (string-append name " -g: writes the .vcore") (file-exists? with-g))
     (check! (string-append name " -fhpc: writes the .vcore") (file-exists? with-hpc))
     (when (and (file-exists? plain) (file-exists? with-g))
       (check-equal! (string-append name " -g: same bytes as no ticks")
                     (slurp plain)
                     (slurp with-g)))
     (when (and (file-exists? plain) (file-exists? with-hpc))
       (for-each
        (lambda (occ)
          (let ([want (entry-line plain name occ)])
            (check! (string-append name " " occ ": has an entry") (and want #t))
            (check-equal! (string-append name " -fhpc: " occ " as with no ticks")
                          want
                          (entry-line with-hpc name occ))))
        occs))))
 '(("Names" "nested" "shadow")
   ("Case" "nested" "hello" "absurd" "curried" "square")
   ("Facts" "inl" "inl1" "able" "outer" "pick")))

;;; Join points

;; Join points are demoted to plain lets and letrecs (spec 7.3). With
;; verbose the plugin says how many on stderr; without it, stderr is
;; empty. The totals come from GHC's -ddump-ds: it counts 7 join points
;; in Join.hs ("joins: 7/7") and 2 in Facts. pick's unfolding template
;; has one more, which the plugin counts too, so Facts gives 3.
(define join-suffix " join points demoted")

;; The N of the verbose line of module name in stderr, or #f.
(define (join-count name stderr)
  (let* ([prefix (string-append "vhc-export: " name ": ")]
         [line (find (lambda (text) (starts-with? text prefix)) (split-lines stderr))])
    (and line
         (let ([len (string-length line)]
               [pre-len (string-length prefix)]
               [suf-len (string-length join-suffix)])
           (and (>= len (+ pre-len suf-len))
                (string=? (substring line (- len suf-len) len) join-suffix)
                (string->number (substring line pre-len (- len suf-len))))))))

(for-each
 (lambda (test)
   (let ([name (car test)] [total (cdr test)])
     (let-values ([(status stdout stderr)
                   (ghc-run (string-append "tests/core/hs/" name ".hs")
                            (string-append "[\"" out "\",\"verbose\"]")
                            "-c -fforce-recomp -O1")])
       (check-equal! (string-append name " verbose: exits 0") 0 status)
       (let ([count (join-count name stderr)])
         (check! (string-append name " verbose: says how many join points")
                 (number? count))
         (unless (number? count) (printf "~a stderr:\n~a" name stderr))
         (check-equal! (string-append name " verbose: as many as GHC says")
                       total count)))))
 '(("Join" . 7) ("Facts" . 3)))

(let-values ([(status stdout stderr)
              (ghc-run "tests/core/hs/Join.hs" out-arg "-c -fforce-recomp -O1")])
  (check-equal! "Join: exits 0" 0 status)
  (check-equal! "Join: no verbose, nothing on stderr" "" stderr))

;;; Implicit bindings

;; GHC's class-op selectors and constructor wrappers come first in the
;; bindings, in -ddump-prep order (spec 6.1, Files). Checked on the
;; goldens. Each binder is there once, a wrapper has INFO, a selector
;; has none. A newtype constructor is never bound nor used as a var.

;; The golden of module name.
(define (golden-text name)
  (slurp (string-append golden-dir "/main/" name ".vcore")))

;; How many times sub occurs in str.
(define (count-of str sub)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i 0] [count 0])
      (cond
        [(> (+ i m) n) count]
        [(string=? (substring str i (+ i m)) sub) (loop (+ i 1) (+ count 1))]
        [else (loop (+ i 1) count)]))))

;; The e name of occ in module name, as the golden prints it.
(define (e-name name occ)
  (string-append "(e \"main\" \"" name "\" \"" occ "\")"))

;; The occ of a top-level binding line of module name, or #f.
(define (binding-occ name line)
  (let ([prefix (string-append "(nonrec (id (e \"main\" \"" name "\" \"")])
    (and (starts-with? line prefix)
         (let* ([rest (substring line (string-length prefix) (string-length line))]
                [len (let loop ([i 0])
                       (if (char=? (string-ref rest i) #\") i (loop (+ i 1))))])
           (substring rest 0 len)))))

;; The start of a wrapper's INFO (GHC's mkDataConRep).
(define wrapper-info
  "(info (pragma inline final #f conlike) (unfolding srcsystem #t (unfwhen ")

(for-each
 (lambda (test)
   (let* ([name (car test)]
          [occs (cdr test)]
          [text (golden-text name)]
          [binds (filter (lambda (l) (or (starts-with? l "(nonrec ")
                                         (starts-with? l "(rec ")))
                         (split-lines text))])
     (check-equal! (string-append name ": implicit bindings come first, in order")
                   occs
                   (map (lambda (l) (binding-occ name l))
                        (list-head binds (min (length occs) (length binds)))))
     (for-each
      (lambda (occ)
        (let ([line (find (lambda (l) (equal? (binding-occ name l) occ)) binds)])
          (check-equal! (string-append name ": " occ " is bound once")
                        1 (count-of text (string-append "(id " (e-name name occ) " ")))
          (if (starts-with? occ "$W")
              (check! (string-append name ": " occ " has the wrapper INFO")
                      (and line (contains? line wrapper-info)))
              (check! (string-append name ": " occ " has no INFO")
                      (and line (not (contains? line "(info ")))))))
      occs)))
 '(("Decls" "$p1V" "u" "$p1Sh" "area" "nm"
    "$WGI" "$WMaybeU" "$WLCons" "$WStrict" "$WAged" "$WSmall")
   ("Facts" "one" "m1" "m2")
   ("Families" "$WDInt" "$WDNone" "$WDList" "$WEInt" "$WSlotT" "$WSlotU" "$WBoxInt"
    "size")
   ("Types" "$WGInt" "$WGBool")
   ("Decls0" "$WGI")
   ("DeclsStrict" "$WS")))

;; A newtype instance's wrapper is not bound. No newtype constructor,
;; worker or wrapper, is used as a var.
(check! "Families: $WDBool is not bound"
        (not (contains? (golden-text "Families")
                        (string-append "(id " (e-name "Families" "$WDBool") " "))))
(for-each
 (lambda (test)
   (let ([name (car test)] [occ (cdr test)])
     (check! (string-append name ": no var of " occ)
             (not (contains? (golden-text name)
                             (string-append "(var " (e-name name occ) ")"))))))
 '(("Families" . "$WDBool") ("Families" . "DBool") ("Decls" . "Age")
   ("Decls" . "Wrap") ("Decls" . "Rec") ("Types" . "N") ("Records" . "N")))

;;; Plugin errors

;; VecRep, a representation-polymorphic newtype and a rule on a local
;; binder are not supported. The compile fails and says so. The message
;; names the module, then the binder(s) or the type. These fail on
;; purpose, so run-capture, not ghc-run. -O1 is the corpus default.
(define fail-texts
  (list (list "LocalSpec"
              (string-append "vhc-export: LocalSpec: f: g: a rule on a local binder is"
                             " not supported (a SPECIALISE on a where or let function)"))
        (list "VecRep"
              (string-append "vhc-export: VecRep: f: x: a VecRep representation"
                             " is not supported"))
        (list "RepPoly"
              (string-append "vhc-export: RepPoly: N: MkN: field 1: its representation"
                             " is not known"))))

(define (fail-source name) (string-append "tests/core/plugin-fail/" name ".hs"))

(for-each
 (lambda (test)
   (let ([name (car test)] [texts (cdr test)])
     (let-values ([(status stdout stderr)
                   (run-capture
                    (ghc-command (fail-source name) out-arg "-c -fforce-recomp -O1"))])
       (check! (string-append name ": fails") (not (= 0 status)))
       (for-each
        (lambda (text)
          (check! (string-append name ": says " text) (contains? stderr text))
          (unless (contains? stderr text)
            (printf "~a stderr:\n~a" name stderr)))
        texts))))
 fail-texts)

;;; Keep going

;; With keep-going a plugin error doesn't fail the module: the message
;; goes to stderr and to MOD.error, a stale MOD.vcore goes, and GHC
;; compiles on (D174). RepPoly, not VecRep: GHC now runs codegen too.
;; No fixture makes the typecheck hook fail (an imported SPECIALISE we
;; can't desugar), so that path isn't tested here.
(define kg-out (string-append out "/kg"))
(define kg-arg (string-append "[\"" kg-out "\",\"keep-going\"]"))
(define kg-main (string-append kg-out "/main/"))
(system (string-append "rm -rf " kg-out " && mkdir -p " kg-main))

;; Writes text to path.
(define (write-text path text)
  (with-output-to-file path (lambda () (display text)) 'truncate))

(let ([line (string-append (cadr (assoc "RepPoly" fail-texts)) "\n")]
      [err-file (string-append kg-main "RepPoly.error")]
      [stale (string-append kg-main "RepPoly.vcore")])
  (write-text stale "junk\n")
  (let-values ([(status stdout stderr)
                (ghc-run (fail-source "RepPoly") kg-arg "-c -fforce-recomp -O1")])
    (check-equal! "keep-going: RepPoly exits 0" 0 status)
    (check-equal! "keep-going: RepPoly.error is the message" line
                  (and (file-exists? err-file) (slurp err-file)))
    (check! "keep-going: the message on stderr" (contains? stderr line))
    (check! "keep-going: no RepPoly.vcore" (not (file-exists? stale)))
    (check! "keep-going: no RepPoly.error.tmp"
            (not (file-exists? (string-append err-file ".tmp"))))))

;; A good export removes a stale MOD.error, with keep-going or without.
(for-each
 (lambda (test)
   (let ([dir (string-append kg-out "/" (car test))] [opts (cdr test)])
     (let ([err-file (string-append dir "/main/Hello.error")]
           [vcore (string-append dir "/main/Hello.vcore")])
       (system (string-append "mkdir -p " dir "/main"))
       (write-text err-file "junk\n")
       (let-values ([(status stdout stderr)
                     (ghc-run hello (string-append "[\"" dir "\"" opts "]")
                              "-c -fforce-recomp")])
         (check-equal! (string-append (car test) ": Hello exits 0") 0 status)
         (check! (string-append (car test) ": Hello.vcore written") (file-exists? vcore))
         (check! (string-append (car test) ": stale Hello.error gone")
                 (not (file-exists? err-file)))))))
 '(("stale-kg" . ",\"keep-going\"") ("stale-plain" . "")))

(check-equal! "keep-going: a good module, the same bytes"
              (slurp (string-append kg-out "/stale-plain/main/Hello.vcore"))
              (slurp (string-append kg-out "/stale-kg/main/Hello.vcore")))

;; --make goes on past the failed module, to the module that imports
;; it too (RepPolyUse).
(define kg-make (string-append kg-out "/make"))
(let-values ([(status stdout stderr)
              (ghc-run (string-append hello " " (fail-source "RepPoly") " "
                                      (fail-source "RepPolyUse"))
                       (string-append "[\"" kg-make "\",\"keep-going\"]")
                       (string-append "--make -no-link -fforce-recomp -O1 -outputdir "
                                      out "/obj-kg"))])
  (check-equal! "keep-going --make: exits 0" 0 status)
  (check! "keep-going --make: Hello.vcore"
          (file-exists? (string-append kg-make "/main/Hello.vcore")))
  (check! "keep-going --make: RepPolyUse.vcore"
          (file-exists? (string-append kg-make "/main/RepPolyUse.vcore")))
  (check! "keep-going --make: RepPoly.error"
          (file-exists? (string-append kg-make "/main/RepPoly.error")))
  (check! "keep-going --make: no RepPoly.vcore"
          (not (file-exists? (string-append kg-make "/main/RepPoly.vcore")))))

;;; GHC.Internal.Prim

;; The plugin skips GHC.Internal.Prim of unit ghc-internal (Note
;; [GHC.Internal.Prim]). The same file under another unit is exported.
(define prim-out (string-append out "/prim"))
(system (string-append "rm -rf " prim-out))
(for-each
 (lambda (test)
   (let ([unit (car test)] [want (cdr test)])
     (let-values ([(status stdout stderr)
                   (ghc-run "tests/core/plugin-skip/Prim.hs"
                            (string-append "[\"" prim-out "\"]")
                            (string-append "-c -fforce-recomp -this-unit-id " unit
                                           " -outputdir " out "/obj-prim-" unit))])
       (check-equal! (string-append "Prim as " unit ": exits 0") 0 status)
       (check-equal! (string-append "Prim as " unit ": .vcore") want
                     (file-exists? (string-append prim-out "/" unit
                                                  "/GHC.Internal.Prim.vcore"))))))
 '(("ghc-internal" . #f) ("foo" . #t)))
(check! "Prim as ghc-internal: no dir"
        (not (file-exists? (string-append prim-out "/ghc-internal"))))

;;; GHC.Internal.Unsafe.Coerce

;; unsafeCoerce# is a RepPolyId: its compulsory unfolding is nounf, the
;; stub right-hand side stays (Note [RepPolyId unfoldings]). The module
;; is unit ghc-internal, so its imports are home modules: one-shot GHC
;; finds their .hi files through -i, the installed import dir. No
;; -outputdir: it sets -hidir, and GHC then looks only there.
(define coerce-out (string-append out "/unsafe-coerce"))
(system (string-append "rm -rf " coerce-out " && mkdir -p " coerce-out "/obj"))
(define internal-dir
  (let-values ([(status stdout stderr)
                (run-capture (string-append (ghc-pkg-bin) " --global field ghc-internal"
                                            " import-dirs --simple-output"))])
    (check-equal! "ghc-pkg finds ghc-internal's import dir" 0 status)
    (let ([ls (split-lines stdout)]) (if (pair? ls) (car ls) ""))))
(let-values ([(status stdout stderr)
              (run-capture
               (string-append
                (ghc-bin) " -package-env - "
                (plugin-flag (string-append "[\"" coerce-out "\",\"externals\"]"))
                " -c -fforce-recomp -this-unit-id ghc-internal -i" internal-dir
                " -o " coerce-out "/obj/UnsafeCoerce.o"
                " -ohi " coerce-out "/obj/UnsafeCoerce.hi"
                " tests/core/plugin-skip/UnsafeCoerce.hs"))])
  (unless (= 0 status) (printf "ghc exited ~a:\n~a" status stderr))
  (check-equal! "UnsafeCoerce: exits 0" 0 status))
(define coerce-dir (string-append coerce-out "/ghc-internal/"))
(define coerce-vcore (string-append coerce-dir "GHC.Internal.Unsafe.Coerce.vcore"))
(check! "UnsafeCoerce: .vcore" (file-exists? coerce-vcore))
(check! "UnsafeCoerce: no .error"
        (not (file-exists?
              (string-append coerce-dir "GHC.Internal.Unsafe.Coerce.error"))))

;; Is x somewhere in the datum d?
(define (has-datum? d x)
  (or (equal? d x)
      (and (pair? d) (or (has-datum? (car d) x) (has-datum? (cdr d) x)))))
(when (file-exists? coerce-vcore)
  (let ([b (find (lambda (d)
                   (and (pair? d) (eq? (car d) 'nonrec)
                        (equal? (cadr (cadr d))
                                '(e "ghc-internal" "GHC.Internal.Unsafe.Coerce"
                                    "unsafeCoerce#"))))
                 (read-all coerce-vcore))])
    (check! "UnsafeCoerce: unsafeCoerce# is bound" (and b #t))
    (check-equal! "UnsafeCoerce: INFO is nounf"
                  '(info (pragma inline always #f funlike) nounf)
                  (and b (list-ref (cadr b) 4)))
    (check-equal! "UnsafeCoerce: REP" 'lifted (and b (list-ref (cadr b) 3)))
    (check! "UnsafeCoerce: the stub calls error"
            (and b (has-datum? (caddr b)
                               '(var (e "ghc-internal" "GHC.Internal.Err" "error"))))))
  (let-values ([(status stdout stderr)
                (vhc-core (string-append "check --lint " coerce-vcore))])
    (unless (= 0 status) (printf "vhc-core:\n~a~a" stdout stderr))
    (check-equal! "UnsafeCoerce: Lint" 0 status)))

;;; --make -j2

;; Two modules typechecked in parallel: each Core pass finds its own
;; entry in the store.
(define make-out (string-append out "/j2"))
(system (string-append "rm -rf " make-out))
(let-values ([(status stdout stderr)
              (ghc-run (string-append hello " " dotted)
                       (string-append "[\"" make-out "\"]")
                       (string-append "--make -no-link -j2 -fforce-recomp -outputdir "
                                      out "/obj-j2"))])
  (check-equal! "--make -j2 exits 0" 0 status))
(let ([hello-j2 (string-append make-out "/main/Hello.vcore")]
      [dotted-j2 (string-append make-out "/main/A.B.vcore")])
  (check-equal! "--make -j2: Hello's export"
                '((export nsvar (e "main" "Hello" "greeting")))
                (and (file-exists? hello-j2)
                     (let ([h (second-datum hello-j2)])
                       (and (pair? h) (list-ref h 5)))))
  (check-equal! "--make -j2: A.B's export" '((export nsvar (e "main" "A.B" "b")))
                (and (file-exists? dotted-j2)
                     (let ([h (second-datum dotted-j2)])
                       (and (pair? h) (list-ref h 5))))))

;;; Sexp atoms

;; The atoms no fixture writes yet, rendered by VHC.Export.Sexp in
;; ghc -e. Strings keep their escapes.
(let-values ([(status stdout stderr)
              (run-capture
               (string-append
                (ghc-bin) " -package-env - -package ghc -package bytestring"
                " -outputdir " out "/obj-sexp -e '"
                "Data.ByteString.Builder.hPutBuilder System.IO.stdout (renderLine (List"
                " [Bool True, absent, Rat (1/10), Rat (-3), Rat (-1/3),"
                " Bytes (Data.ByteString.pack [0, 255]), Bytes Data.ByteString.empty,"
                " Int (-7), Sym \"x\", Str \"a\\\"b\\n\\x7f\"]))"
                "' plugin/src/VHC/Export/Sexp.hs"))])
  (check-equal! "Sexp atoms: ghc -e exits 0" 0 status)
  (unless (= status 0) (printf "ghc -e stderr:\n~a" stderr))
  (check-equal! "Sexp atoms: rendered"
                "(#t #f 1/10 -3 -1/3 #vu8(0 255) #vu8() -7 x \"a\\\"b\\n\\x7f;\")\n"
                stdout))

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
              (run-capture (ghc-command hello (string-append "[\"" out "\",\"frob\"]")
                                        "-c -fforce-recomp"))])
  (check! "unknown option fails" (not (= 0 status)))
  (check! "unknown option says which"
          (contains? stderr "vhc-export: unknown option: frob")))

(let-values ([(status stdout stderr)
              (run-capture
               (ghc-command hello (string-append "[\"" out "\",\"verbose\",\"verbose\"]")
                            "-c -fforce-recomp"))])
  (check! "verbose twice fails" (not (= 0 status)))
  (check! "verbose twice says so"
          (contains? stderr "vhc-export: duplicate option: verbose")))

(let-values ([(status stdout stderr)
              (run-capture
               (ghc-command hello
                            (string-append "[\"" out "\",\"externals\",\"externals\"]")
                            "-c -fforce-recomp"))])
  (check! "externals twice fails" (not (= 0 status)))
  (check! "externals twice says so"
          (contains? stderr "vhc-export: duplicate option: externals")))

(let-values ([(status stdout stderr)
              (run-capture
               (ghc-command hello
                            (string-append "[\"" out "\",\"keep-going\",\"keep-going\"]")
                            "-c -fforce-recomp"))])
  (check! "keep-going twice fails" (not (= 0 status)))
  (check! "keep-going twice says so"
          (contains? stderr "vhc-export: duplicate option: keep-going")))

;; The options, in any order: the verbose line and EXTERNALS #t.
(for-each
 (lambda (test)
   (let ([dir (string-append out "/" (car test))] [opts (cdr test)])
     (let-values ([(status stdout stderr)
                   (ghc-run hello (string-append "[\"" dir "\"," opts "]")
                            "-c -fforce-recomp")])
       (check-equal! (string-append opts ": exits 0") 0 status)
       (check! (string-append opts ": the verbose line")
               (contains? stderr "vhc-export: Hello: 0 join points demoted"))
       (let ([path (string-append dir "/main/Hello.vcore")])
         (check-equal! (string-append opts ": EXTERNALS is #t") #t
                       (and (file-exists? path)
                            (let ([h (second-datum path)])
                              (and (pair? h) (list-ref h 6)))))))))
 '(("opt-ev" . "\"externals\",\"verbose\"")
   ("opt-ve" . "\"verbose\",\"externals\"")
   ("opt-kev" . "\"keep-going\",\"externals\",\"verbose\"")))

;;; Pass order

;; Ours runs before the first builtin pass. -dshow-passes writes to
;; stderr. GHC prints two spaces: "Core plugin: " <+> name. The first
;; line naming either pass must name ours.
(let-values ([(status stdout stderr)
              (ghc-run hello out-arg "-c -fforce-recomp -O1 -dshow-passes")])
  (let* ([ours "*** Core plugin:  vhc-export [Hello]"]
         [simpl "*** Simplifier [Hello]"]
         [first (find (lambda (l) (or (contains? l ours) (contains? l simpl)))
                      (split-lines stderr))])
    (check-equal! "-O1 -dshow-passes exits 0" 0 status)
    (check! "pass shows in -dshow-passes" (contains? stderr ours))
    (check! "pass runs before the simplifier"
            (and first (contains? first ours) (contains? stderr simpl)))))
