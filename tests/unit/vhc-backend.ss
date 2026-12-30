;;; bin/vhc-backend (spec §9.1, §9.2, D191 (2), D195): compile lowers
;;; and lints each externals fixture, makes its code and writes its .so
;;; and its .vbi from the IR (D216), iface prints it, --dump-ir prints
;;; the IR, and bad usage exits 2. For a fixture that doesn't lower,
;;; the iface checks build its Core-only iface in this process (the
;;; same binders and tycons, no refs). tests/unit/codegen.ss checks
;;; the .so and --dump-scheme. Every compile reads the .vbi of its
;;; imports (D216): the tests write stub ifaces first
;;; (tests/iface-stubs.sls). The files may come in any order (D217):
;;; the order tests check hs-boot pairs both ways, given modules that
;;; ignore old .vbi files, skipped files and two files of one module.
;;; The last part checks the search, a missing .vbi, the mismatch
;;; fixture and a stale DataLib.
(import (chezscheme) (tests harness) (tests unit-util) (tests iface-stubs)
        (vhc std)
        (only (vhc core read) read-core-file)
        (vhc backend iface)
        (only (vhc backend core-iface) vcore->iface)
        (only (vhc backend lower) lower-vcore)
        (only (vhc backend ir-print) print-ir-module)
        (only (vhc backend names) iface-path unit-dir)
        (prefix (ychr ground-types iface) iface:))

(define work "build/test-backend")

;; The names (vhc runtime) exports, as compile reads them.
(define runtime-names
  (begin
    (environment '(vhc runtime))
    (library-exports '(vhc runtime))))

(system (string-append "rm -rf " work " && mkdir -p " work))

;; Runs bin/vhc-backend with args (a string). Returns the exit status,
;; stdout and stderr.
(define (vhc-backend-raw args)
  (run-capture (string-append "timeout 120 " (scheme-bin)
                              " --script bin/vhc-backend " args)))

;; The stub ifaces (tests iface-stubs) of what the files compiled here
;; import: compile needs a .vbi for each import. Written below, then
;; again once Stat.vcore is made. Absolute: some runs are from work.
(define stubs (string-append (current-directory) "/" work "/stubs"))

;; vhc-backend-raw, and a compile gets --iface-dir stubs first. The
;; tests of the search use vhc-backend-raw.
(define (vhc-backend args)
  (vhc-backend-raw
   (if (starts-with? args "compile")
       (string-append "compile --iface-dir " stubs
                      (substring args 7 (string-length args)))
       args)))

;; Each line of text, read with Chez's read.
(define (read-lines text)
  (map (lambda (line) (read (open-string-input-port line))) (split-lines text)))

(define (compile-args . args)
  (apply string-append "compile" (map (lambda (a) (string-append " " a)) args)))

(define pass "tests/core/sexp/pass")

(define (pass-file m) (string-append pass "/" m ".vcore"))

;; A fixture that compiles all the way: functions only.
(define funs "tests/codegen/funs.vcore")

;; Data and the module it imports, DataLib.
(define data "tests/codegen/data.vcore")
(define datalib "tests/codegen/datalib.vcore")

;; A nested --out that doesn't exist yet.
(define out (string-append work "/out/a/b"))

;; The golden file names.
(define golden-names
  (filter (lambda (f) (string=? (path-extension f) "vcore"))
          (list-sort string<? (directory-list "tests/core/golden/main"))))

;; The paths of the golden files.
(define golden-files
  (map (lambda (f) (string-append "tests/core/golden/main/" f)) golden-names))

;; The files whose imports get stubs, but Stat.
(define stub-files
  (append (map pass-file '("decls" "exprs" "externals-types" "foreign" "full" "info"
                           "rules" "literals"))
          golden-files
          (list funs "tests/lower/tail.vcore" datalib data "tests/lower/capi.vcore"
                "tests/lower/fexports.vcore")))

(write-stub-ifaces! stubs (map read-vcore stub-files))

;;; compile: each pass fixture with externals

;; The diag of the fixture f whose Int has the kind Type, at line.
(define (unsupported-diag f line)
  (string-append (pass-file f) ":" (number->string line)
                 ":1: error: unsupported in M2: con of a type whose kind gives no rep\n"))

;; What compile gives for each fixture: (fixture status stderr). Most
;; reader fixtures don't lower: their Int has the kind Type (a
;; synonym, so no rep), and literals.vcore (below) has I# with no
;; Int. Their iface is built in this process below.
(for-each
 (lambda (x)
   (let ([f (car x)]
         [status (cadr x)]
         [err (caddr x)])
     (let-values ([(st o e)
                   (vhc-backend (string-append "compile --out " out " " (pass-file f)))])
       (check-equal! (string-append f ": status") status st)
       (check-equal! (string-append f ": no stdout") "" o)
       (check-equal! (string-append f ": stderr") err e))))
 (list (list "decls" 0 "")
       (list "exprs" 1 (unsupported-diag "exprs" 12))
       (list "externals-types" 0 "")
       (list "foreign" 1 (unsupported-diag "foreign" 9))
       (list "full" 1 (unsupported-diag "full" 16))
       (list "info" 1 (unsupported-diag "info" 23))
       (list "rules" 1 (unsupported-diag "rules" 14))))

;; An internal error in lowering names the file: exit 2.
(let-values ([(status o e)
              (vhc-backend (compile-args "--out" out (pass-file "literals")))])
  (check-equal! "literals: status 2" 2 status)
  (check! "literals: internal error"
          (starts-with? e (string-append "vhc-backend: " (pass-file "literals")
                                         ": internal error: Exception in lower-var-app:"
                                         " worker with no constructor"))))

;; The .so and .vbi paths come from the header, not from the file
;; name. A file with a diag or an internal error gets none.
(check-equal! "the compiled files" '("Decls.so" "Decls.vbi" "Ext.so" "Ext.vbi")
              (list-sort string<? (directory-list (string-append out "/main"))))

(define (vbi mname) (string-append out "/main/" mname ".vbi"))

;; The objects are vfasl (D257): one fasl header, then vfasl entries.
(check! "Decls: the .so is vfasl" (vfasl-object? (string-append out "/main/Decls.so")))

;; The lines with head that iface prints for a .vbi, read.
(define (vbi-lines head mname)
  (let-values ([(status o e) (vhc-backend (string-append "iface " (vbi mname)))])
    (filter (lambda (x) (eq? (car x) head)) (read-lines o))))

(define (binder-lines mname) (vbi-lines 'binder mname))

(define (file-hash path) (fnv1a-64 (read-file->bytevector path)))

;; The .vbi that compile would write for the file path, built in this
;; process: compile can't lower it or make its code.
(define (iface-of-path path)
  (let-values ([(v diags) (read-core-file path)])
    (unless v (error 'iface-of-path "does not read" path))
    (vcore->iface v (file-hash path) 0)))

(define (iface-of f) (iface-of-path (pass-file f)))

;; The binder lines of the iface text of the fixture f, read.
(define (iface-binder-lines f)
  (let ([text (call-with-string-output-port
               (lambda (out) (print-iface out (iface-of f))))])
    (filter (lambda (x) (eq? (car x) 'binder)) (read-lines text))))

(let ([x (iface-of "exprs")])
  (check-equal! "Exprs level" 1 (iface:iface-level x))
  (check-equal! "Exprs core_hash" (file-hash (pass-file "exprs"))
                (iface:iface-core_hash x))
  (check-equal! "Exprs refs" '() (iface:iface-refs x))
  (check-equal! "Exprs tycons" '() (iface:iface-tycons x)))

(check-equal! "Exprs binders"
              '((binder "absI" (fun 1) lifted #f)
                (binder "callPtr" (fun 2) lifted #f)
                (binder "castTo" (fun 2) lifted #f)
                (binder "even" (fun 1) lifted #f)
                (binder "isZero" (fun 1) lifted #f)
                (binder "odd" (fun 1) lifted #f)
                (binder "plus" (fun 2) lifted #f)
                (binder "prim" (fun 1) lifted #f)
                (binder "seven" caf lifted #f)
                (binder "sinD" (fun 1) lifted #f)
                (binder "spin" (fun 1) lifted #f)
                (binder "twice" (fun 1) lifted #f))
              (iface-binder-lines "exprs"))

(define (assoc-occ occ lines)
  (find (lambda (x) (string=? (cadr x) occ)) lines))

;; literals.vcore has no extdecls, so I# is not known: int0 is a caf.
(let ([bs (iface-binder-lines "literals")])
  (check-equal! "Literals hello"
                '(binder "hello" unlifted addr #f) (assoc-occ "hello" bs))
  (check-equal! "Literals empty"
                '(binder "empty" unlifted addr #f) (assoc-occ "empty" bs))
  (check-equal! "Literals int0"
                '(binder "int0" caf lifted #f) (assoc-occ "int0" bs)))

(check-equal! "Foreign binders"
              '((binder "mkCb" (fun 1) lifted #f)
                (binder "twice" (fun 1) lifted #t))
              (iface-binder-lines "foreign"))

;; Tycons: family and axiom are left out, cons in tag order. The one
;; binder is the selector insert. Coll is unary, so lowering makes it
;; fun (d) d: still fun 1, as here. The .vbi is the one compile
;; wrote above.
(let-values ([(status o e) (vhc-backend (string-append "iface " (vbi "Decls")))])
  (let* ([lines (read-lines o)]
         [ts (filter (lambda (l) (eq? (car l) 'tycon)) (cddr lines))])
    (check-equal! "iface Decls: status 0" 0 status)
    (check-equal! "iface Decls: no stderr" "" e)
    (check-equal! "iface Decls: format line" '(vhc-iface 3) (car lines))
    (check-equal! "iface Decls: iface line"
                  (list 'iface "main" "Decls" 1 (file-hash (pass-file "decls"))
                        (runtime-fingerprint runtime-names) #f)
                  (cadr lines))
    (check-equal! "iface Decls: binders" '((binder "insert" (fun 1) lifted #f))
                  (filter (lambda (l) (eq? (car l) 'binder)) (cddr lines)))
    (check-equal! "iface Decls: tycons"
                  '("Coll" "Ex" "G" "Ord2" "P" "Proxy2" "R:DFInt" "Wrap")
                  (map cadr ts))
    (check-equal! "iface Decls: unary class"
                  '(tycon "Coll" class ((dcon "C:Coll" 1 ((cfield lifted #f)) erased)))
                  (list-ref ts 0))
    (check-equal! "iface Decls: zero field is a tag"
                  '(tycon "G" data ((dcon "GInt" 1 ((cfield zero #f)) tag)))
                  (list-ref ts 2))
    (check-equal! "iface Decls: nullary"
                  '(tycon "Proxy2" data ((dcon "P2" 1 () tag)))
                  (list-ref ts 5))
    (check-equal! "iface Decls: newtype"
                  '(tycon "Wrap" newtype ((dcon "Wrap" 1 ((cfield lifted #f)) erased)))
                  (list-ref ts 7))
    (let ([dcon (car (list-ref (list-ref ts 4) 3))])
      (check-equal! "iface Decls: record fields"
                    '((cfield int #f) (cfield lifted #t))
                    (list-ref dcon 3))
      (check-equal! "iface Decls: record uid prefix" "main:Decls.P%rtd%"
                    (substring (cadr (list-ref dcon 4)) 0 17)))))

(let ([ts (iface:iface-tycons (iface-of "full"))])
  (check-equal! "Full: one tycon" '("Age") (map iface:tycon-occ ts))
  (check! "Full: newtype Age erased"
          (iface:erased? (iface:dcon-repr (car (iface:tycon-cons (car ts)))))))

;;; compile: binder kinds on a hand-made module

;; The line of file that starts with prefix.
(define (line-of file prefix)
  (or (find (lambda (l) (starts-with? l prefix)) (split-lines (slurp file)))
      (error 'line-of "no such line" file prefix)))

;; s with every from replaced by to.
(define (replace s from to)
  (let ([n (string-length from)])
    (let loop ([i 0] [acc '()])
      (cond
        [(> (+ i n) (string-length s))
         (apply string-append (reverse (cons (substring s i (string-length s)) acc)))]
        [(string=? (substring s i (+ i n)) from) (loop (+ i n) (cons to acc))]
        [else (loop (+ i 1) (cons (string (string-ref s i)) acc))]))))

;; The text of a name of module m: (e "main" "m" "occ"), and of
;; ghc-internal's module m.
(define (main-name m occ) (string-append "(e \"main\" \"" m "\" \"" occ "\")"))
(define (gi-name m occ) (string-append "(e \"ghc-internal\" \"" m "\" \"" occ "\")"))

(define (stat occ) (main-name "Stat" occ))
(define (stat-var occ) (string-append "(var " (stat occ) ")"))
(define (app f . args)
  (apply string-append "(app " f (map (lambda (a) (string-append " " a)) args)))
(define (app-close f . args) (string-append (apply app f args) ")"))

(define int-ty (string-append "(tcon " (gi-name "GHC.Internal.Types" "Int") ")"))
(define i-hash (string-append "(var " (gi-name "GHC.Internal.Types" "I#") ")"))
(define plus-hash (string-append "(var " (gi-name "GHC.Internal.Prim" "+#") ")"))
(define imported (string-append "(var " (gi-name "GHC.Internal.Base" "thing") ")"))
(define lit0 "(lit (num int 0))")

(define (bind occ rhs)
  (string-append "(nonrec (id " (stat occ) " " int-ty " lifted #f) " rhs ")"))

(define (def occ rhs)
  (string-append "(def (id " (stat occ) " " int-ty " lifted #f) " rhs ")"))

;; Type, and TYPE (BoxedRep Lifted), the form GHC exports. Type is a
;; synonym, so lowering finds no rep for it.
(define type-kind (string-append "(tcon " (gi-name "GHC.Internal.Types" "Type") ")"))
(define lifted-kind
  (string-append "(tcon " (gi-name "GHC.Internal.Prim" "TYPE") " (tprom "
                 (gi-name "GHC.Internal.Types" "BoxedRep") " (tprom "
                 (gi-name "GHC.Internal.Types" "Lifted") ")))"))

;; A line of a fixture, moved to module Stat, with the kind Type as
;; GHC exports it.
(define (moved fixture from prefix)
  (replace (replace (line-of (pass-file fixture) prefix)
                    (string-append "\"" from "\"") "\"Stat\"")
           type-kind lifted-kind))

(define stat-path (string-append work "/Stat.vcore"))

(define case-file "tests/core/golden/main/Case.vcore")

;; data N = N Addr# Int#.
(define n-decl
  (let ([prim (lambda (occ)
                (string-append "(tcon " (gi-name "GHC.Internal.Prim" occ) ")"))]
        [n (stat "N")])
    (string-append
     "(data " n " () " lifted-kind " "
     "((con " n " 1 () () ("
     "(field many " (prim "Addr#") " addr (srcbang unpnone strnone) lazy #f) "
     "(field many " (prim "Int#") " int (srcbang unpnone strnone) lazy #f)) "
     "(tcon " n ") " n " ((reparg " (prim "Addr#") " addr #f) "
     "(reparg " (prim "Int#") " int #f)) #f)))")))

;; The header exports int0, and Other's alias (a re-export): Stat's own
;; alias is not exported.
(define stat-header
  (string-append "(header \"main\" \"Stat\" (flags 2 () ()) () ("
                 "(export nsvar " (stat "int0") ") "
                 "(export nsvar " (main-name "Stat.Other" "alias") ")) #t)"))

(call-with-output-file stat-path
  (lambda (p)
    (for-each
     (lambda (l) (display l p) (newline p))
     (list
      "(vhc-core 2)"
      stat-header
      ;; N: an Addr# field and an Int# field (as TrNameS, but no box).
      n-decl
      ;; P: an Int# field and a strict lifted field.
      (moved "decls" "Decls" "(data (e \"main\" \"Decls\" \"P\")")
      (moved "decls" "Decls" "(data (e \"main\" \"Decls\" \"Proxy2\")")
      (moved "full" "Full" "(newtype (e \"main\" \"Full\" \"Age\")")
      (moved "full" "Full" "(axiom (e \"main\" \"Full\" \"N:Age\")")
      ;; I# and Int as GHC exports them (Int's kind is TYPE (BoxedRep
      ;; Lifted), so lowering gets its rep), +# and an imported thing.
      (string-append "(extid " (gi-name "GHC.Internal.Base" "thing") " " int-ty
                     " lifted vanilla)")
      (line-of "tests/core/golden/main/Join.vcore"
               (string-append "(extid " (gi-name "GHC.Internal.Prim" "+#")))
      (line-of case-file (string-append "(extid " (gi-name "GHC.Internal.Types" "I#")))
      (line-of case-file
               (string-append "(extdecl (data " (gi-name "GHC.Internal.Types" "Int")))
      (bind "int0" (app-close i-hash lit0))
      (bind "alias" (stat-var "int0"))
      (bind "nested" (app-close i-hash (app-close plus-hash lit0 lit0)))
      (bind "unsat" i-hash)
      (bind "p2" (stat-var "P2"))
      (bind "age" (app-close (stat-var "Age") (stat-var "P2")))
      (bind "ageInt" (app-close (stat-var "Age") (stat-var "int0")))
      (bind "casted"
            (string-append "(cast " (app-close i-hash lit0)
                           " (co representational " int-ty " " int-ty "))"))
      ;; Strict field: a caf there makes a caf, a value a static_con.
      ;; A con arg (s3, sc) makes a caf: in the IR it needs a binding.
      ;; A string literal arg (sstr) is an atom (str), so a static_con.
      (bind "s1" (app-close (stat-var "P") lit0 (stat-var "nested")))
      (bind "s2" (app-close (stat-var "P") lit0 (stat-var "int0")))
      (bind "s3" (app-close (stat-var "P") lit0 (stat-var "P2")))
      (bind "s4" (app-close (stat-var "P") lit0 imported))
      (bind "s5" (app-close (stat-var "P") lit0 (stat-var "s2")))
      (bind "sstr" (app-close (stat-var "N") "(lit (string #vu8(104 105)))" lit0))
      ;; An Addr# top bound to a string literal: unlifted.
      (string-append "(nonrec (id " (stat "hello") " (tcon "
                     (gi-name "GHC.Internal.Prim" "Addr#") ") addr #f)"
                     " (lit (string #vu8(104 105))))")
      ;; An own fun, an erased con's binder, a forward reference:
      ;; values. A cast of a con, a self-reference and a strict rec
      ;; cycle: cafs.
      (bind "f" (string-append "(lam ((id (l \"x\" 0) " int-ty " lifted #f))"
                               " (var (l \"x\" 0)))"))
      (bind "sf" (app-close (stat-var "P") lit0 (stat-var "f")))
      ;; An own fun of 2 under-applied: a static_pap, a value in a
      ;; strict field.
      (bind "g" (string-append "(lam ((id (l \"x\" 0) " int-ty " lifted #f)"
                               " (id (l \"y\" 1) " int-ty " lifted #f))"
                               " (var (l \"x\" 0)))"))
      (bind "pg" (app-close (stat-var "g") (stat-var "int0")))
      (bind "sp" (app-close (stat-var "P") lit0 (stat-var "pg")))
      (bind "sc" (app-close (stat-var "P") lit0
                            (string-append "(cast " (stat-var "P2")
                                           " (co representational " int-ty " " int-ty "))")))
      (bind "sa" (app-close (stat-var "P") lit0 (stat-var "age")))
      (bind "sl" (app-close (stat-var "P") lit0 (stat-var "later")))
      (bind "later" (stat-var "P2"))
      (bind "self" (app-close (stat-var "P") lit0 (stat-var "self")))
      (string-append "(rec " (def "ra" (app-close (stat-var "P") lit0 (stat-var "rb")))
                     " " (def "rb" (app-close (stat-var "P") lit0 (stat-var "ra"))) ")")
      ;; GHC's root main is left out.
      (string-append "(nonrec (id " (main-name ":Main" "main") " " int-ty " lifted #f) "
                     (stat-var "p2") ")")))))

;; Stat has con tops: compile writes its .so and .vbi.
(write-stub-ifaces! stubs (map read-vcore (cons stat-path stub-files)))
(let-values ([(status o e)
              (vhc-backend (string-append "compile --out " out " " stat-path))])
  (check-equal! "Stat: status" 0 status)
  (check-equal! "Stat: no stderr" "" e)
  (check! "Stat: the .so" (file-exists? (string-append out "/main/Stat.so")))
  (check! "Stat: the .so is vfasl"
          (vfasl-object? (string-append out "/main/Stat.so"))))

;; At level 2 too (Stat has static forms).
(let ([dir (string-append work "/level-2")])
  (let-values ([(status o e)
                (vhc-backend (compile-args "--out" dir "--level 2" stat-path))])
    (check-equal! "Stat, level 2: status" 0 status)
    (check-equal! "Stat, level 2: no stderr" "" e)
    (check! "Stat, level 2: the .so is vfasl"
            (vfasl-object? (string-append dir "/main/Stat.so")))
    (check-equal! "Stat, level 2: no .tmp" '("Stat.so" "Stat.vbi")
                  (list-sort string<? (directory-list (string-append dir "/main"))))))

(define i-hash-con '(e "ghc-internal" "GHC.Internal.Types" "I#"))
(define p-con '(e "main" "Stat" "P"))

(check-equal! "Stat binders"
              `((binder "age" (static_con (e "main" "Stat" "P2")) lifted #f)
                (binder "ageInt" caf lifted #f)
                (binder "alias" caf lifted #f)
                (binder "casted" (static_con ,i-hash-con) lifted #f)
                (binder "f" (fun 1) lifted #f)
                (binder "g" (fun 2) lifted #f)
                (binder "hello" unlifted addr #f)
                (binder "int0" (static_con ,i-hash-con) lifted #t)
                (binder "later" (static_con (e "main" "Stat" "P2")) lifted #f)
                (binder "nested" caf lifted #f)
                (binder "p2" (static_con (e "main" "Stat" "P2")) lifted #f)
                (binder "pg" (static_pap 1) lifted #f)
                (binder "ra" caf lifted #f)
                (binder "rb" caf lifted #f)
                (binder "s1" caf lifted #f)
                (binder "s2" (static_con ,p-con) lifted #f)
                (binder "s3" caf lifted #f)
                (binder "s4" caf lifted #f)
                (binder "s5" (static_con ,p-con) lifted #f)
                (binder "sa" (static_con ,p-con) lifted #f)
                (binder "sc" caf lifted #f)
                (binder "self" caf lifted #f)
                (binder "sf" (static_con ,p-con) lifted #f)
                (binder "sl" (static_con ,p-con) lifted #f)
                (binder "sp" (static_con ,p-con) lifted #f)
                (binder "sstr" (static_con (e "main" "Stat" "N")) lifted #f)
                (binder "unsat" caf lifted #f))
              (binder-lines "Stat"))
;; I# is a con name, thing is used in s4's thunk, +# is Prim: no
;; static ref, no Prim.
(check-equal! "Stat refs"
              '((ref (dep "ghc-internal" "GHC.Internal.Base") #f)
                (ref (dep "ghc-internal" "GHC.Internal.Types") #f))
              (vbi-lines 'ref "Stat"))
(check-equal! "Stat level" 2
              (iface:iface-level (read-iface (vbi "Stat") "main" "Stat")))

;;; compile: the golden Core (real exporter output), in one run

;; The goldens that compile: all of them.
(define golden-compiled (map path-root golden-names))

;; The .so of golden module m.
(define (golden-so m) (string-append work "/golden/main/" m ".so"))

;; The stubs of every unit but main: a given module's iface comes
;; only from the run (Note [Given modules] in (vhc backend imports)).
(define stubs-nomain
  (let ([dir (string-append (current-directory) "/" work "/stubs-nomain")])
    (for-each (lambda (x)
                (unless (string=? (iface:iface-unit x) "main")
                  (ensure-directory! (unit-dir dir (iface:iface-unit x)))
                  (write-iface! (iface-path dir (iface:iface-unit x)
                                            (iface:iface-module x))
                                x)))
              (stub-ifaces (map read-vcore (cons stat-path stub-files))))
    dir))

;; compile with --iface-dir stubs-nomain, --out work/out, then files.
(define (compile-nomain out . files)
  (vhc-backend-raw (apply string-append "compile --out " work "/" out " --iface-dir "
                          stubs-nomain (map (lambda (f) (string-append " " f)) files))))

;; Every file is lowered and linted, in one run with no main stubs and
;; no hand order (the hs-boot pairs need each other). Every file gets
;; its .so, and stderr is empty (no diag, no IR lint problem, no
;; codegen error).
(let-values ([(status o e) (apply compile-nomain "golden" golden-files)])
  (check-equal! "golden: status 0" 0 status)
  (check-equal! "golden: no stderr" "" e)
  (check-equal! "golden: a .so for every file" '()
                (filter (lambda (m) (not (file-exists? (golden-so m))))
                        golden-compiled))
  (check-equal! "golden: 37 files compile" 37
                (length (filter (lambda (f) (string=? (path-extension f) "so"))
                                (directory-list (string-append work "/golden/main")))))
  (check! "golden: FFI.vbi"
          (file-exists? (string-append work "/golden/main/FFI.vbi")))
  ;; FFI's stub has its capi wrappers and its two export stubs.
  (let ([stub (string-append work "/golden/main/FFI.capi.c")])
    (check! "golden: FFI.capi.c has the vhc_twice stub"
            (string? (line-of stub "int32_t vhc_twice(int32_t a1)")))
    (check! "golden: FFI.capi.c has the vhc_neg stub"
            (string? (line-of stub "int64_t vhc_neg(int64_t a1)")))))

;; The main modules that golden module m depends on (its header's
;; deps) and that compile.
(define (golden-deps m)
  (let ([h (read (open-string-input-port (line-of (golden-file m) "(header ")))])
    (fold-right (lambda (d acc)
                  (if (and (string=? (cadr d) "main") (member (caddr d) golden-compiled))
                      (cons (caddr d) acc)
                      acc))
                '()
                (list-ref h 4))))

;; Each compiled golden loads in a fresh process, after the ones it
;; depends on: loading runs no Haskell, and no static con reads an
;; imported top (an hs-boot pair loads both ways).
(for-each
 (lambda (m)
   (let ([script (string-append work "/golden-load-" m ".ss")])
     (call-with-output-file script
       (lambda (p)
         (for-each (lambda (d) (write `(load ,(golden-so d)) p) (newline p))
                   (append (golden-deps m) (list m)))
         (write '(display "loaded") p)))
     (let-values ([(status o e)
                   (run-capture (string-append "timeout 60 " (scheme-command)
                                               " --script " script))])
       (check-equal! (string-append "golden " m ": loads in a fresh process")
                     '(0 "loaded" "")
                     (list status o e)))))
 golden-compiled)

;; Join's unlifted and pair, called from its .so (Bool args are the
;; fixnums 0 and 1): a nullary join of Int# and one of a tuple.
(let ([script (string-append work "/golden-run-Join.ss")])
  (call-with-output-file script
    (lambda (p)
      (for-each (lambda (d) (write d p) (newline p))
                `((load ,(golden-so "Join"))
                  (write (list (main:Join.unlifted 1 0 5) (main:Join.unlifted 0 1 5)
                               (main:Join.unlifted 0 0 5)
                               (call-with-values (lambda () (main:Join.pair 1 0 5)) list)
                               (call-with-values (lambda () (main:Join.pair 0 0 5))
                                 list)))))))
  (let-values ([(status o e)
                (run-capture (string-append "timeout 60 " (scheme-command)
                                            " --script " script))])
    (check-equal! "golden Join: unlifted and pair run"
                  '(0 "(7 7 0 (5 5) (0 0))" "")
                  (list status o e))))

;; The binder lines of the .vbi that compile wrote for golden module
;; mname.
(define (golden-binders mname)
  (let-values ([(status o e)
                (vhc-backend (string-append "iface " work "/golden/main/" mname ".vbi"))])
    (filter (lambda (x) (eq? (car x) 'binder)) (read-lines o))))

;; :Main.main is left out, the user's main is there.
(check-equal! "golden Main binders"
              '((binder "$trModule" caf lifted #f)
                (binder "main" caf lifted #t))
              (golden-binders "Main"))

;; The refs that compile wrote: Ext.Lib's $fNamedBool holds Show's
;; $fShowBool in a field, a static ref (Note [Static refs] in
;; iface.chr).
(let-values ([(status o e)
              (vhc-backend (string-append "iface " work "/golden/main/Ext.Lib.vbi"))])
  (check-equal! "golden Ext.Lib refs"
                '((ref (dep "ghc-internal" "GHC.Internal.CString") #f)
                  (ref (dep "ghc-internal" "GHC.Internal.Show") #t)
                  (ref (dep "ghc-internal" "GHC.Internal.Types") #t))
                (filter (lambda (x) (eq? (car x) 'ref)) (read-lines o))))

;; Arity after flattening: unboxed tuples, sums and zero parts.
(let ([bs (golden-binders "Reps")])
  (check-equal! "Reps nested" '(binder "nested" (fun 3) lifted #t) (assoc-occ "nested" bs))
  (check-equal! "Reps sumA" '(binder "sumA" (fun 4) lifted #t) (assoc-occ "sumA" bs))
  (check-equal! "Reps zeros" '(binder "zeros" (fun 3) lifted #t) (assoc-occ "zeros" bs)))

;;; compile: the order of the files (Note [Compile order] in (vhc
;;; backend order)) and given modules (Note [Given modules] in (vhc
;;; backend imports))

;; The run's stderr lines, each with its newline.
(define (stderr-lines e) (map (lambda (l) (string-append l "\n")) (split-lines e)))

;; The iface text of a .vbi.
(define (iface-text path)
  (let-values ([(status o e) (vhc-backend-raw (string-append "iface " path))])
    o))

;; The goldens with a main dep, and their deps.
(define golden-dep-modules
  '("AbsBoot" "AbsBoot.Use" "Boot" "Boot.Use" "Ext" "Ext.Lib" "Families" "Fam.Base"
    "ImpSpec" "ImpSpec0" "ImpSpec.Lib"))

;; In reverse order, into another --out: the same .vbi as the run
;; above.
(let-values ([(status o e)
              (apply compile-nomain "golden-rev"
                     (reverse (map golden-file golden-dep-modules)))])
  (check-equal! "reverse order: status 0" 0 status)
  (check-equal! "reverse order: no stderr" "" e)
  (for-each (lambda (m)
              (check-equal! (string-append "reverse order: " m ".vbi")
                            (iface-text (string-append work "/golden/main/" m ".vbi"))
                            (iface-text (string-append work "/golden-rev/main/" m
                                                       ".vbi"))))
            golden-dep-modules))

;; An hs-boot pair from scratch, both ways: each needs the other's
;; facts (for AbsBoot only one way), so one of them is compiled against
;; the other's Core-only iface.
(for-each
 (lambda (a b)
   (let ([fwd (string-append "pair-" a "-fwd")]
         [rev (string-append "pair-" a "-rev")])
     (let-values ([(s1 o1 e1) (compile-nomain fwd (golden-file a) (golden-file b))]
                  [(s2 o2 e2) (compile-nomain rev (golden-file b) (golden-file a))])
       (check-equal! (string-append a " pair: status") '(0 0) (list s1 s2))
       (check-equal! (string-append a " pair: no stderr") '("" "") (list e1 e2))
       (for-each (lambda (dir)
                   (check-equal! (string-append a " pair: four files in " dir)
                                 (list-sort string<?
                                            (list (string-append a ".so")
                                                  (string-append a ".vbi")
                                                  (string-append b ".so")
                                                  (string-append b ".vbi")))
                                 (list-sort string<?
                                            (directory-list
                                             (string-append work "/" dir "/main")))))
                 (list fwd rev))
       (for-each (lambda (m)
                   (check-equal! (string-append a " pair: " m ".vbi both ways")
                                 (iface-text (string-append work "/" fwd "/main/" m
                                                            ".vbi"))
                                 (iface-text (string-append work "/" rev "/main/" m
                                                            ".vbi"))))
                 (list a b)))))
 '("Boot" "AbsBoot")
 '("Boot.Use" "AbsBoot.Use"))

;; The importer first: still compiles.
(define xcall "tests/codegen/xcall.vcore")
(define xcalllib "tests/codegen/xcalllib.vcore")
(define stubs-x (string-append (current-directory) "/" work "/stubs-x"))
(write-stub-ifaces! stubs-x (map read-vcore (list xcall xcalllib)))
(let-values ([(s1 o1 e1)
              (vhc-backend (compile-args "--out" (string-append work "/any1") data
                                         datalib))]
             [(s2 o2 e2)
              (vhc-backend-raw (compile-args "--out" (string-append work "/any2")
                                             "--iface-dir" stubs-x xcall xcalllib))])
  (check-equal! "any order: Data, DataLib" '(0 "") (list s1 e1))
  (check-equal! "any order: XCall, XLib" '(0 "") (list s2 e2)))

;; A junk file of the text "junk" at dir/main/m.vbi.
(define (junk-vbi! dir m)
  (ensure-directory! (string-append dir "/main"))
  (call-with-output-file (string-append dir "/main/" m ".vbi")
    (lambda (p) (display "junk" p))))

;; A given module's .vbi on disk is never read: junk in --out and in
;; an --iface-dir. The one in --out is replaced.
(let ([o (string-append work "/given-junk")]
      [d (string-append work "/given-junk-dir")])
  (junk-vbi! o "DataLib")
  (junk-vbi! d "DataLib")
  (let-values ([(status out e)
                (vhc-backend-raw (compile-args "--out" o "--iface-dir" d "--iface-dir"
                                               stubs data datalib))])
    (check-equal! "given junk: status 0" 0 status)
    (check-equal! "given junk: no stderr" "" e)
    (check-equal! "given junk: replaced" '(iface "main" "DataLib")
                  (let ([text (iface-text (string-append o "/main/DataLib.vbi"))])
                    (list-head (cadr (read-lines text)) 3)))))
(let ([o (string-append work "/given-junk-boot")])
  (junk-vbi! o "Boot.Use")
  (let-values ([(status out e)
                (vhc-backend-raw (compile-args "--out" o "--iface-dir" stubs-nomain
                                               (golden-file "Boot")
                                               (golden-file "Boot.Use")))])
    (check-equal! "given junk, Boot: status 0" '(0 "") (list status e))))

;; datalib with a junk last line: a read diag.
(define bad-datalib
  (let ([path (string-append work "/bad-datalib.vcore")])
    (call-with-output-file path
      (lambda (p)
        (display (slurp datalib) p)
        (display "(junk)\n" p)))
    path))

(define (skip-note path m)
  (string-append "vhc-backend: " path ": not compiled: needs main:" m
                 ", which did not compile\n"))

;; A module that fails: the files that need it are skipped with a note
;; (no status of its own), the others compile.
(let ([o (string-append work "/skip")])
  (let-values ([(status out e)
                (vhc-backend (compile-args "--out" o data bad-datalib funs))])
    (let ([lines (stderr-lines e)])
      (check-equal! "skip: status 1" 1 status)
      (check! "skip: the diag first"
              (starts-with? (car lines) (string-append bad-datalib ":")))
      (check-equal! "skip: then the note" (skip-note data "DataLib") (cadr lines))
      (check-equal! "skip: two lines" 2 (length lines))
      (check-equal! "skip: only Funs" '("Funs.so" "Funs.vbi")
                    (list-sort string<? (directory-list (string-append o "/main")))))))

;; A stale .vbi: a good run, then one where DataLib fails. Data is
;; skipped, not compiled against the old DataLib.vbi, and the old
;; files stay (D210).
(let* ([o (string-append work "/stale-given")]
       [files (lambda ()
                (list-sort string<? (directory-list (string-append o "/main"))))])
  (let-values ([(status out e) (vhc-backend (compile-args "--out" o datalib data))])
    (check-equal! "stale given: first run" '(0 "") (list status e)))
  (let ([before (files)]
        [old (iface-text (string-append o "/main/Data.vbi"))])
    (let-values ([(status out e) (vhc-backend (compile-args "--out" o bad-datalib data))])
      (check-equal! "stale given: status 1" 1 status)
      (check-equal! "stale given: the note" (skip-note data "DataLib")
                    (cadr (stderr-lines e)))
      (check-equal! "stale given: the old files stay" before (files))
      (check-equal! "stale given: Data.vbi unchanged" old
                    (iface-text (string-append o "/main/Data.vbi"))))))

;;; compile: files with problems

;; No externals section: exit 2, no .vbi.
(for-each
 (lambda (m)
   (let ([path (pass-file m)])
     (let-values ([(status o e)
                   (vhc-backend (string-append "compile --out " work "/noext " path))])
       (check-equal! (string-append path ": status 2") 2 status)
       (check-equal! (string-append path ": message")
                     (string-append "vhc-backend: " path ": no externals section: run the"
                                    " exporter with the externals option\n")
                     e)
       (check! (string-append path ": no .vbi")
               (not (file-exists? (string-append work "/noext")))))))
 '("header" "misc"))

;; A diag: exit 1, the diag on stderr, no .vbi.
(let ([path "tests/core/sexp/fail/version.vcore"])
  (let-values ([(status o e)
                (vhc-backend (string-append "compile --out " work "/fail " path))])
    (check-equal! "fail fixture: status 1" 1 status)
    (check-equal! "fail fixture: diag" (slurp "tests/core/sexp/fail/version.expected") e)
    (check! "fail fixture: no .vbi" (not (file-exists? (string-append work "/fail"))))))

;; A diag and a good file: exit 1, the good one written.
(let-values ([(status o e)
              (vhc-backend (string-append "compile --out " work "/mixed"
                                          " tests/core/sexp/fail/version.vcore "
                                          funs))])
  (check-equal! "mixed: status 1" 1 status)
  (check! "mixed: good file written"
          (file-exists? (string-append work "/mixed/main/Funs.vbi"))))

;; FFI.vcore with a wrapper TYPE that has no C type (Int# -> IO Int32),
;; at bad-ffi. Only hand-written Core has one.
(define bad-ffi (string-append work "/bad-ffi/FFI.vcore"))
(let* ([head "(fwrapper \"zdmainzdFFIzdFFIzumkCb\" (arrow tt many "]
       [good (string-append head "(tcon (e \"ghc-internal\" \"GHC.Internal.Int\""
                            " \"Int32\"))")]
       [bad (string-append head "(tcon (e \"ghc-internal\" \"GHC.Internal.Prim\""
                           " \"Int#\"))")]
       [lines (map (lambda (l)
                     (if (starts-with? l good)
                         (string-append bad (substring l (string-length good)
                                                       (string-length l)))
                         l))
                   (split-lines (slurp (golden-file "FFI"))))])
  (check-equal! "bad FFI: one line changed" 1
                (length (filter (lambda (l) (starts-with? l bad)) lines)))
  (ensure-directory! (string-append work "/bad-ffi"))
  (call-with-output-file bad-ffi
    (lambda (p) (for-each (lambda (l) (display l p) (newline p)) lines))
    'replace))

;; The diag of bad-ffi, at mkCb's line (83), where the label is.
(define ffi-diag
  (string-append bad-ffi ":83:1: error: unsupported in M2: foreign import wrapper"
                 " zdmainzdFFIzdFFIzumkCb: no C type for (tcon (e \"ghc-internal\""
                 " \"GHC.Internal.Prim\" \"Int#\"))\n"))

;; A construct M2 does not lower: exit 1, the diag at its entry's line,
;; no .vbi.
(let* ([dir (string-append work "/ffi")]
       [mkcb (line-of bad-ffi "(nonrec (id (e \"main\" \"FFI\" \"mkCb\")")])
  (let-values ([(status o e)
                (vhc-backend (compile-args "--out" dir bad-ffi))])
    (check-equal! "FFI: status 1" 1 status)
    (check-equal! "FFI: no stdout" "" o)
    (check-equal! "FFI: the diag" ffi-diag e)
    (check-equal! "FFI: line 83 is the entry" mkcb
                  (list-ref (split-lines (slurp bad-ffi)) 82))
    (check! "FFI: no .vbi" (not (file-exists? dir)))))

;; The same, then a good file: exit 1, the good file written.
(let ([dir (string-append work "/ffi-good")])
  (let-values ([(status o e)
                (vhc-backend (compile-args "--out" dir bad-ffi funs))])
    (check-equal! "FFI, Funs: status 1" 1 status)
    (check-equal! "FFI, Funs: the diag" ffi-diag e)
    (check-equal! "FFI, Funs: only Funs" '("Funs.so" "Funs.vbi")
                  (list-sort string<? (directory-list (string-append dir "/main"))))))

;; --out is . by default.
(let-values ([(status o e)
              (run-capture (string-append "cd " work " && timeout 120 " (scheme-bin)
                                          " --script ../../bin/vhc-backend compile"
                                          " --iface-dir " stubs " ../../" funs))])
  (check-equal! "default --out: status 0" 0 status)
  (check! "default --out: in ." (file-exists? (string-append work "/main/Funs.vbi"))))

;; --iface-dir and --level are accepted.
(let-values ([(status o e)
              (vhc-backend (string-append "compile --out " work "/opts --iface-dir " out
                                          " --iface-dir " work " --level 2 "
                                          funs))])
  (check-equal! "options: status 0" 0 status)
  (check-equal! "options: no stderr" "" e))

;;; compile: capi stubs (Note [capi stubs] in (vhc backend capi))

;; Capi writes its stub next to its .so, through a .tmp, and its .vbi
;; says capi #t. Funs has no capi call: its old stub goes, its .vbi
;; says #f.
(let* ([dir (string-append work "/capi")]
       [stub (lambda (m) (string-append dir "/main/" m ".capi.c"))])
  (let-values ([(status o e)
                (vhc-backend (compile-args "--out" dir "tests/lower/capi.vcore"))])
    (check-equal! "capi: status 0" 0 status)
    (check-equal! "capi: no stderr" "" e)
    (check-equal! "capi: the files" '("Capi.capi.c" "Capi.so" "Capi.vbi")
                  (list-sort string<? (directory-list (string-append dir "/main"))))
    (check! "capi: the stub has the first wrapper"
            (string? (line-of (stub "Capi") "int32_t vhc_capi_main_Capi_0(")))
    (let-values ([(st o e) (vhc-backend (string-append "iface " dir "/main/Capi.vbi"))])
      (check-equal! "capi: iface status 0" 0 st)
      (check-equal! "capi: the capi flag" #t
                    (let ([line (read (open-string-input-port (cadr (split-lines o))))])
                      (list-ref line (- (length line) 1))))))
  (call-with-output-file (stub "Funs") (lambda (p) (display "stale\n" p)))
  (let-values ([(status o e) (vhc-backend (compile-args "--out" dir funs))])
    (check-equal! "capi: Funs, status 0" 0 status)
    (check! "capi: Funs's stale stub is gone" (not (file-exists? (stub "Funs"))))
    (check-equal! "capi: Funs's capi flag" #f
                  (iface:iface-capi (read-iface (string-append dir "/main/Funs.vbi")
                                                "main" "Funs")))
    (check! "capi: Capi's stub stays" (file-exists? (stub "Capi"))))
  ;; Compiled again: the same bytes, so the stub is not written again.
  (let ([before (file-modification-time (stub "Capi"))])
    (sleep (make-time 'time-duration 10000000 0))
    (let-values ([(status o e)
                  (vhc-backend (compile-args "--out" dir "tests/lower/capi.vcore"))])
      (check-equal! "capi: again, status 0" 0 status)
      (check! "capi: again, the stub keeps its mtime"
              (time=? before (file-modification-time (stub "Capi")))))))

;; Fexports has foreign exports and no capi call: it gets a stub, and
;; its .vbi says capi #t. The same module with its fexports gone: the
;; stale stub is deleted, the .vbi says #f.
(let* ([dir (string-append work "/fexports")]
       [stub (string-append dir "/main/Fexports.capi.c")]
       [vbi (string-append dir "/main/Fexports.vbi")]
       [no-exports (string-append work "/fexports-src/Fexports.vcore")])
  (let-values ([(status o e)
                (vhc-backend (compile-args "--out" dir "tests/lower/fexports.vcore"))])
    (check-equal! "fexports: status 0" 0 status)
    (check-equal! "fexports: no stderr" "" e)
    (check-equal! "fexports: the files"
                  '("Fexports.capi.c" "Fexports.so" "Fexports.vbi")
                  (list-sort string<? (directory-list (string-append dir "/main"))))
    (check! "fexports: the stub has the first export"
            (string? (line-of stub "int32_t fx_i32(int32_t a1)")))
    (check-equal! "fexports: the capi flag" #t
                  (iface:iface-capi (read-iface vbi "main" "Fexports"))))
  (ensure-directory! (string-append work "/fexports-src"))
  (call-with-output-file no-exports
    (lambda (p)
      (for-each (lambda (l)
                  (unless (starts-with? l "(fexport ")
                    (display l p)
                    (newline p)))
                (split-lines (slurp "tests/lower/fexports.vcore"))))
    'replace)
  (let-values ([(status o e) (vhc-backend (compile-args "--out" dir no-exports))])
    (check-equal! "fexports: none left, status 0" 0 status)
    (check-equal! "fexports: none left, no stderr" "" e)
    (check! "fexports: none left, the stale stub is gone" (not (file-exists? stub)))
    (check-equal! "fexports: none left, the capi flag" #f
                  (iface:iface-capi (read-iface vbi "main" "Fexports")))))

;; fexports.vcore with the C name of f5's export (f5 is a rec) made
;; a.b: exit 1, the diag at the line of f5's binding, no stub.
(let* ([dir (string-append work "/fexports-bad")]
       [src (string-append work "/fexports-bad-src/Fexports.vcore")]
       [lines (map (lambda (l) (replace l "\"fx_ptrs\"" "\"a.b\""))
                   (split-lines (slurp "tests/lower/fexports.vcore")))]
       [f5 (let loop ([ls lines] [i 1])
             (if (starts-with? (car ls) "(rec (def (id (e \"main\" \"Fexports\" \"f5\")")
                 i
                 (loop (cdr ls) (+ i 1))))])
  (ensure-directory! (string-append work "/fexports-bad-src"))
  (call-with-output-file src
    (lambda (p) (for-each (lambda (l) (display l p) (newline p)) lines))
    'replace)
  (let-values ([(status o e) (vhc-backend (compile-args "--out" dir src))])
    (check-equal! "fexports, bad C name: status 1" 1 status)
    (check-equal! "fexports, bad C name: the diag at f5's line"
                  (string-append src ":" (number->string f5) ":1: error:"
                                 " unsupported in M2: foreign export C name not an"
                                 " ASCII C identifier: a.b\n")
                  e)
    (check! "fexports, bad C name: no stub"
            (not (file-exists? (string-append dir "/main/Fexports.capi.c"))))))

;;; Exit 2

(define (check-exit-2! name args message)
  (let-values ([(status o e) (vhc-backend args)])
    (check-equal! (string-append name ": status 2") 2 status)
    (check-equal! (string-append name ": no stdout") "" o)
    (check! (string-append name ": message on stderr")
            (starts-with? e (string-append "vhc-backend: " message)))))

(define exprs (pass-file "exprs"))
(define decls (pass-file "decls"))

(check-exit-2! "no args" "" "no command given")
(check-exit-2! "unknown command" (string-append "frob " exprs) "unknown command frob")
(check-exit-2! "compile without a file" "compile" "no FILE given")
(check-exit-2! "compile, options only" "compile --out x" "no FILE given")
(check-exit-2! "unknown option" (compile-args "--frob" exprs) "unknown option --frob")
(check-exit-2! "option after a file" (compile-args exprs "--out x")
               "unknown option --out")
(check-exit-2! "--level 4" (compile-args "--level 4" exprs) "--level needs 2 or 3")
(check-exit-2! "--level x" (compile-args "--level x" exprs) "--level needs 2 or 3")
(check-exit-2! "--out with no value" "compile --out" "--out needs a DIR")
(check-exit-2! "--out empty" (compile-args "--out ''" exprs) "--out needs a DIR")
(check-exit-2! "--iface-dir empty" (compile-args "--iface-dir ''" exprs)
               "--iface-dir needs a DIR")
(check-exit-2! "missing file" "compile build/no-such-file.vcore"
               "build/no-such-file.vcore: no such file or directory")
(check-exit-2! "directory" "compile tests/core/sexp" "tests/core/sexp: is a directory")
(check-exit-2! "missing --iface-dir" (compile-args "--iface-dir build/no-such-dir" exprs)
               "build/no-such-dir: no such directory")
(check-exit-2! "iface without a file" "iface" "no FILE given")
(check-exit-2! "iface of a .vcore" (string-append "iface " exprs)
               (string-append exprs ": not a backend interface"))
(check-exit-2! "iface with two files"
               (string-append "iface " (vbi "Exprs") " " (vbi "Full"))
               "iface takes one FILE")
(check-exit-2! "iface of a missing file" "iface build/no-such-file.vbi"
               "build/no-such-file.vbi: no such file or directory")

;; A DIR that looks like an option: exit 2, and nothing made.
(let-values ([(status o e)
              (run-capture (string-append "cd " work " && timeout 120 " (scheme-bin)
                                          " --script ../../bin/vhc-backend compile"
                                          " --out --level 2 ../../" exprs))])
  (check-equal! "--out --level: status 2" 2 status)
  (check! "--out --level: message"
          (starts-with? e "vhc-backend: --out needs a DIR"))
  (check! "--out --level: nothing made"
          (not (file-exists? (string-append work "/--level")))))
(check-exit-2! "--iface-dir --out" (compile-args "--iface-dir --out x" exprs)
               "--iface-dir needs a DIR")

;; A file that isn't UTF-8 between two good ones: exit 2 at its turn.
;; The file before it keeps its .vbi, the one after is not compiled
;; (Note [One read per file]).
(let* ([dir (string-append work "/utf8")]
       [bad "tests/unit/data/bad-utf8.txt"])
  (let-values ([(status o e)
                (vhc-backend (compile-args "--out" dir funs bad
                                           (pass-file "externals-types")))])
    (check-equal! "bad UTF-8: status 2" 2 status)
    (check-equal! "bad UTF-8: no stdout" "" o)
    (check-equal! "bad UTF-8: message"
                  (string-append "vhc-backend: " bad ": not valid UTF-8\n") e)
    (check! "bad UTF-8: the file before it is done"
            (file-exists? (string-append dir "/main/Funs.vbi")))
    (check! "bad UTF-8: the file after it is not"
            (not (file-exists? (string-append dir "/main/Ext.vbi"))))))

;; A .vbi cut short: a bad file, not an internal error.
(let ([cut (string-append work "/cut.vbi")]
      [bytes (bytevector->u8-list (read-file->bytevector (vbi "Decls")))])
  (call-with-binary-output-file cut
    (lambda (p)
      (put-bytevector p (u8-list->bytevector
                         (list-head bytes (quotient (length bytes) 2))))))
  (check-exit-2! "iface of a cut .vbi" (string-append "iface " cut)
                 (string-append cut ": not a backend interface (")))

;; The words of a line, split on spaces.
(define (split-words line)
  (let loop ([cs (string->list line)] [cur '()] [acc '()])
    (cond
      [(null? cs) (reverse (cons (list->string (reverse cur)) acc))]
      [(char=? (car cs) #\space)
       (loop (cdr cs) '() (cons (list->string (reverse cur)) acc))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

;; Is s a number of ms with 3 decimals, like "1.234"?
(define (ms? s)
  (let ([n (string-length s)])
    (and (> n 4)
         (char=? (string-ref s (- n 4)) #\.)
         (string->number s)
         #t)))

;; --timings: one line per module and phase, then the totals. Only the
;; format is checked, not the values.
(define (timings-run args)
  (let-values ([(status o e)
                (vhc-backend (compile-args "--out" (string-append work "/timings")
                                           "--timings" args))])
    (values status (map split-words (split-lines o)) e)))

(define (check-ms-fields! name lines)
  (check! name (for-all (lambda (l) (ms? (car (reverse l)))) lines)))

(define ext (pass-file "externals-types"))

(define (phase-rows prefix)
  (map (lambda (p) (append prefix (list p)))
       '("read" "lower" "codegen" "chez" "iface" "driver")))

(let-values ([(status lines e) (timings-run (string-append funs " " ext))])
  (check-equal! "--timings: status 0" 0 status)
  (check-equal! "--timings: no stderr" "" e)
  (check-equal! "--timings: 6 lines per module (2 modules), then 6 totals" 18
                (length lines))
  (check-equal! "--timings: module lines"
                (append (phase-rows '("timing" "main" "Funs"))
                        (phase-rows '("timing" "main" "Ext")))
                (map (lambda (l) (list-head l 4)) (list-head lines 12)))
  (check-equal! "--timings: total lines" (phase-rows '("timing-total"))
                (map (lambda (l) (list-head l 2)) (list-tail lines 12)))
  (check-ms-fields! "--timings: MS has 3 decimals" lines))

;; Two files of one module: exit 2 up front, nothing compiled, no
;; lines.
(let ([copy (string-append work "/funs-copy.vcore")])
  (call-with-output-file copy (lambda (p) (display (slurp funs) p)))
  (for-each
   (lambda (second)
     (let ([dir (string-append work "/dup")])
       (let-values ([(status o e)
                     (vhc-backend (compile-args "--out" dir "--timings" funs ext
                                                second))])
         (check-equal! "duplicate: status 2" 2 status)
         (check-equal! "duplicate: no stdout" "" o)
         (check-equal! "duplicate: message"
                       (string-append "vhc-backend: " second
                                      ": module main:Funs is also given as " funs "\n")
                       e)
         (check! "duplicate: nothing written" (not (file-exists? dir))))))
   (list funs copy)))

;; The module lines of a run, (UNIT MODULE PHASE) each.
(define (module-lines lines)
  (map (lambda (l) (list-head (cdr l) 3))
       (filter (lambda (l) (string=? (car l) "timing")) lines)))

;; Data first: DataLib's lines come first, in compile order.
(let-values ([(status lines e) (timings-run (string-append data " " datalib))])
  (check-equal! "--timings, Data DataLib: status 0" 0 status)
  (check-equal! "--timings, Data DataLib: module lines"
                (append (phase-rows '("main" "DataLib")) (phase-rows '("main" "Data")))
                (module-lines lines))
  (check-equal! "--timings, Data DataLib: 6 totals" 6
                (length (filter (lambda (l) (string=? (car l) "timing-total")) lines))))

;; The Boot pair: one Core-only build inside the iface phase, no extra
;; span or line.
(let-values ([(status lines e)
              (vhc-backend-raw (compile-args "--out" (string-append work "/timings-boot")
                                             "--iface-dir" stubs-nomain "--timings"
                                             (golden-file "Boot")
                                             (golden-file "Boot.Use")))])
  (let ([ls (map split-words (split-lines lines))])
    (check-equal! "--timings, Boot: status 0" 0 status)
    (check-equal! "--timings, Boot: 6 lines per module"
                  (append (phase-rows '("main" "Boot.Use")) (phase-rows '("main" "Boot")))
                  (module-lines ls))))

;; A skipped file: no module lines, the totals are there (status 1).
(let-values ([(status lines e) (timings-run (string-append data " " bad-datalib))])
  (check-equal! "--timings, skip: status 1" 1 status)
  (check-equal! "--timings, skip: no module lines" '() (module-lines lines))
  (check-equal! "--timings, skip: totals"
                '(("timing-total" "read") ("timing-total" "iface")
                  ("timing-total" "driver"))
                (map (lambda (l) (list-head l 2)) lines)))

;; A file with a diag (status 1): no module lines, the totals are there.
(let-values ([(status lines e)
              (timings-run "tests/core/sexp/fail/version.vcore")])
  (check-equal! "--timings, diag: status 1" 1 status)
  (check-equal! "--timings, diag: only totals"
                '(("timing-total" "read") ("timing-total" "driver"))
                (map (lambda (l) (list-head l 2)) lines))
  (check-ms-fields! "--timings, diag: MS" lines))

;; An unsupported construct (status 1): no module lines either, though
;; the module is known (spec §2.2). Its imports were read (iface).
(let-values ([(status lines e) (timings-run bad-ffi)])
  (check-equal! "--timings, FFI: status 1" 1 status)
  (check-equal! "--timings, FFI: only totals"
                '(("timing-total" "read") ("timing-total" "lower")
                  ("timing-total" "iface") ("timing-total" "driver"))
                (map (lambda (l) (list-head l 2)) lines)))

;; No externals (status 2): no totals.
(let-values ([(status lines e) (timings-run (pass-file "header"))])
  (check-equal! "--timings, no externals: status 2" 2 status)
  (check-equal! "--timings, no externals: no lines" '() lines))

;;; --dump-ir

(define tail-file "tests/lower/tail.vcore")

;; Each line break of the layout, with its indent, back to one space
;; (Note [Pretty layout] in (vhc core pretty)).
(define (undo-pretty text)
  (let walk ([cs (string->list text)] [acc '()])
    (cond
      [(null? cs) (list->string (reverse acc))]
      [(and (char=? (car cs) #\newline) (pair? (cdr cs)) (char=? (cadr cs) #\space))
       (walk (let skip ([cs (cdr cs)])
               (if (and (pair? cs) (char=? (car cs) #\space)) (skip (cdr cs)) cs))
             (cons #\space acc))]
      [else (walk (cdr cs) (cons (car cs) acc))])))

;; The IR text of tail.vcore, lowered in this process.
(define tail-ir
  (let-values ([(v diags) (read-core-file tail-file)])
    (call-with-string-output-port (lambda (p) (print-ir-module p (lower-with-stubs v))))))

;; The module line, then the tops (Tail has no strings). The IR is
;; laid out, so some tops take more than one line. Then the module is
;; compiled as usual.
(let ([dir (string-append work "/dump")])
  (let-values ([(status o e)
                (vhc-backend (compile-args "--out" dir "--dump-ir" tail-file))])
    (let ([xs (read-datums o)]
          [n-tops (length (filter (lambda (l) (starts-with? l "(top "))
                                  (split-lines tail-ir)))])
      (check-equal! "--dump-ir: status 0" 0 status)
      (check-equal! "--dump-ir: no stderr" "" e)
      (check-equal! "--dump-ir: module line" '(module "main" "Tail" 1) (car xs))
      (check-equal! "--dump-ir: the tops" n-tops (length (cdr xs)))
      (check! "--dump-ir: all tops" (for-all (lambda (x) (eq? (car x) 'top)) (cdr xs)))
      (check-equal! "--dump-ir: ident"
                    '(top (var (e "main" "Tail" "ident") lifted #t)
                          (fun ((var (l "x" 0) lifted #f))
                               (eval (var (l "y" 1) lifted #t)
                                     (atom (use (var (l "x" 0) lifted #f)))
                                     (atom (use (var (l "y" 1) lifted #t))))
                               #f))
                    (cadr xs))
      (check! "--dump-ir: some top is laid out on more lines"
              (> (length (split-lines o)) (length xs)))
      (check-equal! "--dump-ir: the IR text, laid out" tail-ir (undo-pretty o))
      (check-equal! "--dump-ir: the .so and .vbi" '("Tail.so" "Tail.vbi")
                    (list-sort string<? (directory-list (string-append dir "/main")))))))

;; Two files: two modules, in order.
(let-values ([(status o e)
              (vhc-backend (compile-args "--out" (string-append work "/dump2") "--dump-ir"
                                         tail-file decls))])
  (check-equal! "--dump-ir, two files: status 0" 0 status)
  (check-equal! "--dump-ir, two files: module lines"
                '((module "main" "Tail" 1) (module "main" "Decls" 1))
                (filter (lambda (x) (eq? (car x) 'module)) (read-datums o))))

;; A file with a diag prints no IR.
(let-values ([(status o e)
              (vhc-backend (compile-args "--out" (string-append work "/dump3") "--dump-ir"
                                         bad-ffi))])
  (check-equal! "--dump-ir, FFI: status 1" 1 status)
  (check-equal! "--dump-ir, FFI: no stdout" "" o))

;; With --timings, the dump comes before the module's timing lines.
(let-values ([(status o e)
              (vhc-backend (compile-args "--out" (string-append work "/dump4")
                                         "--timings --dump-ir" funs))])
  (let ([lines (split-lines o)])
    (check-equal! "--timings --dump-ir: status 0" 0 status)
    (check-equal! "--timings --dump-ir: module line first" "(module \"main\" \"Funs\" 1)"
                  (car lines))
    (check-equal! "--timings --dump-ir: 12 timing lines last" 12
                  (length (filter (lambda (l) (starts-with? l "timing")) lines)))
    (check! "--timings --dump-ir: timing lines after the IR"
            (for-all (lambda (l) (starts-with? l "timing"))
                     (list-tail lines (- (length lines) 12))))))

;;; Internal errors in a file

;; The file at src (module m) with each "m" in its first n lines (0:
;; all) made "m/x", written to work.
(define (renamed src m n)
  (let ([path (string-append work "/" m "-x-" (number->string n) ".vcore")]
        [lines (split-lines (slurp src))])
    (call-with-output-file path
      (lambda (p)
        (let loop ([ls lines] [i 1])
          (unless (null? ls)
            (display (if (or (= n 0) (<= i n))
                         (replace (car ls) (string-append "\"" m "\"")
                                  (string-append "\"" m "/x\""))
                         (car ls))
                     p)
            (newline p)
            (loop (cdr ls) (+ i 1))))))
    path))

;; Only the header renamed: the tops are of another module, a lint
;; problem. Exit 2, no .vbi. With --dump-ir the IR comes first.
(let ([path (renamed (golden-file "Hello") "Hello" 2)]
      [dir (string-append work "/lint")])
  (let-values ([(status o e) (vhc-backend (compile-args "--out" dir "--dump-ir" path))])
    (check-equal! "lint problem: status 2" 2 status)
    (check! "lint problem: message"
            (starts-with? e (string-append "vhc-backend: " path
                                           ": internal error: IR lint:"
                                           " (e \"main\" \"Hello\" \"greeting\"):"
                                           " top of another module: ")))
    (check-equal! "lint problem: the IR is printed" '(module "main" "Hello/x" 1)
                  (car (read-datums o)))
    (check! "lint problem: no .vbi" (not (file-exists? dir)))))

;; Renamed everywhere: it lints and has code, but "Funs/x" is no file
;; name, so writing the .so raises. That names the file, leaves no
;; dir, and the next file is still compiled.
(let ([path (renamed funs "Funs" 0)]
      [dir (string-append work "/path-error")])
  (let-values ([(status o e) (vhc-backend (compile-args "--out" dir path))])
    (check-equal! "path error: status 2" 2 status)
    (check! "path error: message"
            (starts-with? e (string-append "vhc-backend: " path ": internal error:"
                                           " Exception in object-path:")))
    (check! "path error: no dir" (not (file-exists? dir))))
  (let-values ([(status o e)
                (vhc-backend (compile-args "--out" dir path ext))])
    (check-equal! "path error, Ext: status 2" 2 status)
    (check-equal! "path error, Ext: Ext written" '("Ext.so" "Ext.vbi")
                  (list-sort string<? (directory-list (string-append dir "/main"))))))

;; The .vbi can't be written (a directory is in the way): exit 2, and
;; the new .so is deleted, so the module gets neither file.
(let ([dir (string-append work "/vbi-dir")])
  (mkdir dir)
  (mkdir (string-append dir "/main"))
  (mkdir (string-append dir "/main/Funs.vbi"))
  (let-values ([(status o e) (vhc-backend (compile-args "--out" dir funs))])
    (check-equal! "no .vbi: status 2" 2 status)
    (check! "no .vbi: message" (starts-with? e (string-append "vhc-backend: " funs ": ")))
    (check-equal! "no .vbi: no .so, no .tmp" '("Funs.vbi")
                  (directory-list (string-append dir "/main")))))

;; The vfasl conversion fails (a directory is in the way of
;; Funs.so.tmp): exit 2, an i/o error of vfasl-convert-file, no .so
;; and no .fasl.tmp, and the next file is still compiled. The dir in
;; the way stays.
(let ([dir (string-append work "/vfasl-fail")])
  (mkdir dir)
  (mkdir (string-append dir "/main"))
  (mkdir (string-append dir "/main/Funs.so.tmp"))
  (let-values ([(status o e) (vhc-backend (compile-args "--out" dir funs ext))])
    (check-equal! "vfasl fails: status 2" 2 status)
    (check! "vfasl fails: message"
            (starts-with? e (string-append "vhc-backend: " funs ": i/o error:"
                                           " Exception in vfasl-convert-file:")))
    (check-equal! "vfasl fails: no .so, Ext written"
                  '("Ext.so" "Ext.vbi" "Funs.so.tmp")
                  (list-sort string<? (directory-list (string-append dir "/main"))))))

;;; compile: the interfaces of imports (Note [Interface search] and
;;; Note [Cross-check])

;; Writes the stubs of the files at paths under work/name, made even
;; when empty. Returns the dir.
(define (stub-dir! name paths)
  (let ([dir (string-append work "/" name)])
    (mkdir dir)
    (write-stub-ifaces! dir (map read-vcore paths))))

;; A dir with a junk main/Other.vbi: a bad file where funs looks.
(define (junk-dir! name)
  (let ([dir (string-append work "/" name)])
    (mkdir dir)
    (mkdir (string-append dir "/main"))
    (call-with-output-file (string-append dir "/main/Other.vbi")
      (lambda (p) (display "junk" p)))
    dir))

;; No .vbi for main:Other: exit 2, named by its first extid, no .so or
;; .vbi for Funs. The next file still compiles.
(let ([dir (string-append work "/noiface")]
      [only-tail (stub-dir! "stubs-tail" (list tail-file))])
  (let-values ([(status o e)
                (vhc-backend-raw (compile-args "--out" dir "--iface-dir" only-tail funs
                                               tail-file))])
    (check-equal! "no interface: status 2" 2 status)
    (check-equal! "no interface: message"
                  (string-append "vhc-backend: " funs ": no interface for main:Other"
                                 " (needed by main:Other.msg)\n")
                  e)
    (check-equal! "no interface: only Tail" '("Tail.so" "Tail.vbi")
                  (list-sort string<? (directory-list (string-append dir "/main"))))))

;; --out is searched before --iface-dir: a bad Other.vbi there is an
;; error, with the reader's message after the vcore's path. No later
;; dir is tried.
(let* ([dir (junk-dir! "search-out")]
       [bad (string-append dir "/main/Other.vbi")])
  (let-values ([(status o e)
                (vhc-backend-raw (compile-args "--out" dir "--iface-dir" stubs funs))])
    (check-equal! "--out first: status 2" 2 status)
    (check-equal! "--out first: the reader's message"
                  (string-append "vhc-backend: " funs ": " bad
                                 ": not a backend interface\n")
                  e)
    (check! "--out first: no Funs.vbi"
            (not (file-exists? (string-append dir "/main/Funs.vbi"))))))

;; The --iface-dirs in order: the first one with the file wins.
(let* ([junk (junk-dir! "search-junk")]
       [bad (string-append junk "/main/Other.vbi")])
  (let-values ([(status o e)
                (vhc-backend-raw (compile-args "--out" (string-append work "/order1")
                                               "--iface-dir" junk "--iface-dir" stubs
                                               funs))])
    (check-equal! "dir order, junk first: status 2" 2 status)
    (check-equal! "dir order, junk first: message"
                  (string-append "vhc-backend: " funs ": " bad
                                 ": not a backend interface\n")
                  e))
  (let-values ([(status o e)
                (vhc-backend-raw (compile-args "--out" (string-append work "/order2")
                                               "--iface-dir" stubs "--iface-dir" junk
                                               funs))])
    (check-equal! "dir order, stubs first: status 0" 0 status)
    (check-equal! "dir order, stubs first: no stderr" "" e)))

;; mismatch.vcore's extdecl of P has a strict second field, DataLib's
;; .vbi (written by the same run, in --out) a lazy one: exit 2, the
;; message names both files, Mismatch gets no .so or .vbi.
(let ([dir (string-append work "/mismatch")]
      [path "tests/codegen/mismatch.vcore"])
  (let-values ([(status o e)
                (vhc-backend-raw (compile-args "--out" dir "--iface-dir" stubs datalib
                                               path))])
    (check-equal! "mismatch: status 2" 2 status)
    (check-equal! "mismatch: message"
                  (list (string-append "vhc-backend: " path ": interface mismatch with "
                                       dir "/main/DataLib.vbi: main:DataLib.P: field 2"
                                       " strict #t here, #f in the interface\n"))
                  (stderr-lines e))
    (check-equal! "mismatch: only DataLib" '("DataLib.so" "DataLib.vbi")
                  (list-sort string<? (directory-list (string-append dir "/main"))))))

;; A stale interface: Data compiles against DataLib, then against a
;; DataLib changed since (datalib2.vcore: P's second field strict),
;; which Data's extdecls don't know about.
(let ([o1 (string-append work "/stale1")]
      [o2 (string-append work "/stale2")]
      [o3 (string-append work "/stale3")])
  (let-values ([(status o e)
                (vhc-backend-raw (compile-args "--out" o1 "--iface-dir" stubs datalib
                                               data))])
    (check-equal! "stale: DataLib then Data, status 0" 0 status)
    (check-equal! "stale: DataLib then Data, no stderr" "" e))
  (let-values ([(status o e)
                (vhc-backend-raw (compile-args "--out" o2 "--iface-dir" stubs
                                               "tests/codegen/datalib2.vcore"))])
    (check-equal! "stale: the new DataLib, status 0" 0 status))
  (let-values ([(status o e)
                (vhc-backend-raw (compile-args "--out" o3 "--iface-dir" o2 "--iface-dir"
                                               stubs data))])
    (check-equal! "stale: status 2" 2 status)
    (check-equal! "stale: message"
                  (list (string-append "vhc-backend: " data ": interface mismatch with "
                                       o2 "/main/DataLib.vbi: main:DataLib.P: field 2"
                                       " strict #f here, #t in the interface\n"))
                  (stderr-lines e))
    (check! "stale: nothing written" (not (file-exists? o3)))))
