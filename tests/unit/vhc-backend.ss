;;; bin/vhc-backend (spec §9.1, §9.2, D191 (2), D195): compile writes
;;; the provisional .vbi of each externals fixture, iface prints it,
;;; and bad usage exits 2.
(import (chezscheme) (tests harness) (tests unit-util)
        (vhc std)
        (vhc backend iface)
        (prefix (ychr ground-types iface) iface:))

(define work "build/test-backend")

(system (string-append "rm -rf " work " && mkdir -p " work))

;; Runs bin/vhc-backend with args (a string). Returns the exit status,
;; stdout and stderr.
(define (vhc-backend args)
  (run-capture (string-append "timeout 120 " (scheme-bin)
                              " --script bin/vhc-backend " args)))

;; Each line of text, read with Chez's read.
(define (read-lines text)
  (map (lambda (line) (read (open-string-input-port line))) (split-lines text)))

(define pass "tests/core/sexp/pass")

(define (pass-file m) (string-append pass "/" m ".vcore"))

;; A nested --out that doesn't exist yet.
(define out (string-append work "/out/a/b"))

;;; compile: each pass fixture with externals

(define externals-files
  (map pass-file
       '("decls" "exprs" "externals-types" "foreign" "full" "info" "literals"
         "rules")))

(for-each
 (lambda (path)
   (let-values ([(status o e)
                 (vhc-backend (string-append "compile --out " out " " path))])
     (check-equal! (string-append path ": status 0") 0 status)
     (check-equal! (string-append path ": no stdout") "" o)
     (check-equal! (string-append path ": no stderr") "" e)))
 externals-files)

;; The .vbi path comes from the header, not from the file name.
(check-equal! "the .vbi files"
              '("Decls.vbi" "Exprs.vbi" "Ext.vbi" "Foreign.vbi" "Full.vbi"
                "Info.vbi" "Literals.vbi" "Rules.vbi")
              (list-sort string<? (directory-list (string-append out "/main"))))

(define (vbi mname) (string-append out "/main/" mname ".vbi"))

;; The binder lines that iface prints for a .vbi, read.
(define (binder-lines mname)
  (let-values ([(status o e) (vhc-backend (string-append "iface " (vbi mname)))])
    (filter (lambda (x) (eq? (car x) 'binder)) (read-lines o))))

(define (file-hash path) (fnv1a-64 (read-file->bytevector path)))

(let ([x (read-iface (vbi "Exprs") "main" "Exprs")])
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
              (binder-lines "Exprs"))

(define (assoc-occ occ lines)
  (find (lambda (x) (string=? (cadr x) occ)) lines))

;; literals.vcore has no extdecls, so I# is not known: int0 is a caf.
(let ([bs (binder-lines "Literals")])
  (check-equal! "Literals hello"
                '(binder "hello" unlifted addr #f) (assoc-occ "hello" bs))
  (check-equal! "Literals empty"
                '(binder "empty" unlifted addr #f) (assoc-occ "empty" bs))
  (check-equal! "Literals int0"
                '(binder "int0" caf lifted #f) (assoc-occ "int0" bs)))

(check-equal! "Foreign binders"
              '((binder "mkCb" (fun 1) lifted #f)
                (binder "twice" (fun 1) lifted #t))
              (binder-lines "Foreign"))

;; Tycons: family and axiom are left out, cons in tag order. The one
;; binder is the selector insert. Coll is unary, so lowering makes it
;; fun (d) d: still fun 1, as here.
(let-values ([(status o e) (vhc-backend (string-append "iface " (vbi "Decls")))])
  (let* ([lines (read-lines o)]
         [ts (filter (lambda (l) (eq? (car l) 'tycon)) (cddr lines))])
    (check-equal! "iface Decls: status 0" 0 status)
    (check-equal! "iface Decls: no stderr" "" e)
    (check-equal! "iface Decls: format line" '(vhc-iface 1) (car lines))
    (check-equal! "iface Decls: iface line"
                  (list 'iface "main" "Decls" 1 (file-hash (pass-file "decls")))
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

(let ([ts (iface:iface-tycons (read-iface (vbi "Full") "main" "Full"))])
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

;; A line of a fixture, moved to module Stat.
(define (moved fixture from prefix)
  (replace (line-of (pass-file fixture) prefix)
           (string-append "\"" from "\"") "\"Stat\""))

(define stat-path (string-append work "/Stat.vcore"))

;; data N = N Addr# Int#.
(define n-decl
  (let ([prim (lambda (occ)
                (string-append "(tcon " (gi-name "GHC.Internal.Prim" occ) ")"))]
        [n (stat "N")])
    (string-append
     "(data " n " () (tcon " (gi-name "GHC.Internal.Types" "Type") ") "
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
      (line-of (pass-file "exprs")
               "(extid (e \"ghc-internal\" \"GHC.Internal.Types\" \"I#\")")
      (line-of (pass-file "exprs")
               "(extdecl (data (e \"ghc-internal\" \"GHC.Internal.Types\" \"Int\")")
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

(let-values ([(status o e)
              (vhc-backend (string-append "compile --out " out " " stat-path))])
  (check-equal! "Stat: status" 0 status)
  (check-equal! "Stat: no stderr" "" e))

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
(check-equal! "Stat level" 2
              (iface:iface-level (read-iface (vbi "Stat") "main" "Stat")))

;;; compile: the golden Core (real exporter output), in one run

(define golden-files
  (map (lambda (f) (string-append "tests/core/golden/main/" f))
       (filter (lambda (f) (string=? (path-extension f) "vcore"))
               (list-sort string<? (directory-list "tests/core/golden/main")))))

(let-values ([(status o e)
              (vhc-backend (apply string-append "compile --out " work "/golden"
                                  (map (lambda (f) (string-append " " f)) golden-files)))])
  (check-equal! "golden: status 0" 0 status)
  (check-equal! "golden: no stderr" "" e)
  (check-equal! "golden: one .vbi each" (length golden-files)
                (length (directory-list (string-append work "/golden/main")))))

(define (golden-binders mname)
  (let-values ([(status o e)
                (vhc-backend (string-append "iface " work "/golden/main/" mname ".vbi"))])
    (filter (lambda (x) (eq? (car x) 'binder)) (read-lines o))))

;; :Main.main is left out, the user's main is there.
(check-equal! "golden Main binders"
              '((binder "$trModule" caf lifted #f)
                (binder "main" caf lifted #t))
              (golden-binders "Main"))

;; Arity after flattening: unboxed tuples, sums and zero parts.
(let ([bs (golden-binders "Reps")])
  (check-equal! "Reps nested" '(binder "nested" (fun 3) lifted #t) (assoc-occ "nested" bs))
  (check-equal! "Reps sumA" '(binder "sumA" (fun 4) lifted #t) (assoc-occ "sumA" bs))
  (check-equal! "Reps zeros" '(binder "zeros" (fun 3) lifted #t) (assoc-occ "zeros" bs)))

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
                                          (pass-file "exprs")))])
  (check-equal! "mixed: status 1" 1 status)
  (check! "mixed: good file written"
          (file-exists? (string-append work "/mixed/main/Exprs.vbi"))))

;; --out is . by default.
(let-values ([(status o e)
              (run-capture (string-append "cd " work " && timeout 120 " (scheme-bin)
                                          " --script ../../bin/vhc-backend compile ../../"
                                          (pass-file "exprs")))])
  (check-equal! "default --out: status 0" 0 status)
  (check! "default --out: in ." (file-exists? (string-append work "/main/Exprs.vbi"))))

;; --iface-dir and --level are accepted.
(let-values ([(status o e)
              (vhc-backend (string-append "compile --out " work "/opts --iface-dir " out
                                          " --iface-dir " work " --level 2 "
                                          (pass-file "exprs")))])
  (check-equal! "options: status 0" 0 status)
  (check-equal! "options: no stderr" "" e))

;;; Exit 2

(define (check-exit-2! name args message)
  (let-values ([(status o e) (vhc-backend args)])
    (check-equal! (string-append name ": status 2") 2 status)
    (check-equal! (string-append name ": no stdout") "" o)
    (check! (string-append name ": message on stderr")
            (starts-with? e (string-append "vhc-backend: " message)))))

(define exprs (pass-file "exprs"))

(define (compile-args . args)
  (apply string-append "compile" (map (lambda (a) (string-append " " a)) args)))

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
(check-exit-2! "--dump-ir" (compile-args "--dump-ir" exprs) "--dump-ir: not yet")
(check-exit-2! "--dump-scheme" (compile-args "--dump-scheme" exprs)
               "--dump-scheme: not yet")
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
                (vhc-backend (compile-args "--out" dir exprs bad (pass-file "full")))])
    (check-equal! "bad UTF-8: status 2" 2 status)
    (check-equal! "bad UTF-8: no stdout" "" o)
    (check-equal! "bad UTF-8: message"
                  (string-append "vhc-backend: " bad ": not valid UTF-8\n") e)
    (check! "bad UTF-8: the file before it is done"
            (file-exists? (string-append dir "/main/Exprs.vbi")))
    (check! "bad UTF-8: the file after it is not"
            (not (file-exists? (string-append dir "/main/Full.vbi"))))))

;; A .vbi cut short: a bad file, not an internal error.
(let ([cut (string-append work "/cut.vbi")]
      [bytes (bytevector->u8-list (read-file->bytevector (vbi "Exprs")))])
  (call-with-binary-output-file cut
    (lambda (p)
      (put-bytevector p (u8-list->bytevector
                         (list-head bytes (quotient (length bytes) 2))))))
  (check-exit-2! "iface of a cut .vbi" (string-append "iface " cut)
                 (string-append cut ": not a backend interface (")))

;; --dump-ir writes nothing.
(check! "--dump-ir: no .vbi"
        (begin (vhc-backend (compile-args "--out" (string-append work "/dump")
                                          "--dump-ir" exprs))
               (not (file-exists? (string-append work "/dump")))))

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

(let-values ([(status lines e) (timings-run (string-append exprs " " (pass-file "full")))])
  (check-equal! "--timings: status 0" 0 status)
  (check-equal! "--timings: no stderr" "" e)
  (check-equal! "--timings: 3 lines per module (2 modules), then 3 totals" 9
                (length lines))
  (check-equal! "--timings: module lines"
                '(("timing" "main" "Exprs" "read") ("timing" "main" "Exprs" "iface")
                  ("timing" "main" "Exprs" "driver")
                  ("timing" "main" "Full" "read") ("timing" "main" "Full" "iface")
                  ("timing" "main" "Full" "driver"))
                (map (lambda (l) (list-head l 4)) (list-head lines 6)))
  (check-equal! "--timings: total lines"
                '(("timing-total" "read") ("timing-total" "iface")
                  ("timing-total" "driver"))
                (map (lambda (l) (list-head l 2)) (list-tail lines 6)))
  (check-ms-fields! "--timings: MS has 3 decimals" lines))

;; The same module twice: lines for each, totals once.
(let-values ([(status lines e) (timings-run (string-append exprs " " exprs))])
  (check-equal! "--timings twice: status 0" 0 status)
  (check-equal! "--timings twice: 3 + 3 + 3 lines" 9 (length lines)))

;; A file with a diag (status 1): no module lines, the totals are there.
(let-values ([(status lines e)
              (timings-run "tests/core/sexp/fail/version.vcore")])
  (check-equal! "--timings, diag: status 1" 1 status)
  (check-equal! "--timings, diag: only totals"
                '(("timing-total" "read") ("timing-total" "driver"))
                (map (lambda (l) (list-head l 2)) lines))
  (check-ms-fields! "--timings, diag: MS" lines))

;; No externals (status 2): no totals.
(let-values ([(status lines e) (timings-run (pass-file "header"))])
  (check-equal! "--timings, no externals: status 2" 2 status)
  (check-equal! "--timings, no externals: no lines" '() lines))

;; --timings doesn't make --dump-ir work.
(check-exit-2! "--timings --dump-ir" (compile-args "--timings --dump-ir" exprs)
               "--dump-ir: not yet")
