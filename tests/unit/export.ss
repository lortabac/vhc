;;; The Core fixture corpus: compiles each tests/core/hs/*.hs with the
;;; plugin and compares every .vcore with its golden, byte for byte.
;;; UPDATE_GOLDEN=1 rewrites the goldens. See tests/core/README.md.
(import (chezscheme) (tests harness) (tests unit-util) (tests core-util))

(system (string-append "rm -rf " export-dir " && mkdir -p " export-dir "/selftest"))

(when (update-golden?)
  (printf "UPDATE_GOLDEN=1: goldens will be rewritten\n"))

;; The level and the other flags of a first line, as a list.
(define (flags-of line)
  (call-with-values (lambda () (fixture-flags line)) list))

;; Writes text to path.
(define (write-text! path text)
  (call-with-output-file path (lambda (p) (put-string p text)) 'replace))


;;; First line

(check-equal! "no vhc line: -O1" '("-O1" ()) (flags-of "-- Hello"))
(check-equal! "empty vhc line: -O1" '("-O1" ()) (flags-of "-- vhc:"))
(check-equal! "-O0" '("-O0" ()) (flags-of "-- vhc: -O0"))
(check-equal! "level and a flag" '("-O2" ("-fno-full-laziness"))
              (flags-of "-- vhc: -O2 -fno-full-laziness"))
(check-equal! "level first" '("-O1" ("-fno-x"))
              (flags-of "-- vhc: -fno-x -O1"))
(check-equal! "BOM and CR are ignored" '("-O0" ("-fx"))
              (flags-of "\xFEFF;-- vhc: -O0 -fx\r"))
(check-equal! "-ignore-package is a normal flag" '("-O1" ("-ignore-package"))
              (flags-of "-- vhc: -ignore-package"))
(check-error! "two levels" (lambda () (flags-of "-- vhc: -O1 -O0")))
(check-error! "bare -O" (lambda () (flags-of "-- vhc: -O")))
(check-error! "plugin flag" (lambda () (flags-of "-- vhc: -fplugin=X")))
(check-error! "outputdir" (lambda () (flags-of "-- vhc: -outputdir x")))
(check-error! "quote in a flag" (lambda () (flags-of "-- vhc: -x'y")))
(check-error! "semicolon in a flag" (lambda () (flags-of "-- vhc: -x;y")))
(check-error! "typo in the prefix" (lambda () (flags-of "--vhc: -O0")))
(check-error! "upper case VHC" (lambda () (flags-of "-- VHC: -O0")))
(check-error! "-package-env with the name attached"
              (lambda () (flags-of "-- vhc: -package-envFoo")))
(check-error! "-i" (lambda () (flags-of "-- vhc: -i")))
(check-error! "-iDIR" (lambda () (flags-of "-- vhc: -ifoo")))
(check-error! "-no-link" (lambda () (flags-of "-- vhc: -no-link")))
(check-error! "-dumpdir" (lambda () (flags-of "-- vhc: -dumpdir")))
(check-error! "-stubdir" (lambda () (flags-of "-- vhc: -stubdir")))
(check-error! "-hiedir" (lambda () (flags-of "-- vhc: -hiedir")))
(check-error! "non-ASCII in a flag" (lambda () (flags-of "-- vhc: -f\xE9;")))
(check-error! "-tmpdir" (lambda () (flags-of "-- vhc: -tmpdir")))

;; The error tests above use the same helper, so a valid line must not
;; raise through it: else they would pass for any line.
(check-equal! "a valid line does not raise" '("-O0" ())
              (flags-of "-- vhc: -O0"))

;;; Fixture names

(check! "Hello is a name" (fixture-name? "Hello"))
(check! "Foo_2 is a name" (fixture-name? "Foo_2"))
(check! "a dotfile is not a name" (not (fixture-name? ".#Foo")))
(check! "a space is not in a name" (not (fixture-name? "Foo Bar")))
(check! "lower case is not a name" (not (fixture-name? "foo")))
(check! "empty is not a name" (not (fixture-name? "")))
(check! "non-ASCII is not in a name" (not (fixture-name? "Fo\xE9;")))

;;; Command

;; The pure builder: level, the other flags in order, then the file.
(let ([cmd (fixture-command "Foo" "-- vhc: -fno-x -O0 -fy")])
  (check! "command: level, flags in order, file"
          (contains? cmd " -O0 -fno-x -fy tests/core/hs/Foo.hs"))
  (check! "command: output dir of the fixture"
          (contains? cmd "-outputdir build/test-core/obj/Foo")))
(check! "command: default level"
        (contains? (fixture-command "Foo" "-- Foo") " -O1 tests/core/hs/Foo.hs"))

;;; Comparator

(define a-file (string-append export-dir "/selftest/a.txt"))

(define b-file (string-append export-dir "/selftest/b.txt"))

(write-text! a-file "one\ntwo\nthree\n")
(write-text! b-file "one\ntwo\nthree\n")
(check-equal! "same bytes: no mismatch" #f (golden-mismatch a-file b-file))

(write-text! b-file "one\ntwX\nthree\n")
(let ([report (golden-mismatch a-file b-file)])
  (check! "one byte differs: a report" (string? report))
  (check! "report has line and column"
          (and (string? report) (contains? report "line 2, column 3")))
  (check! "report has a diff"
          (and (string? report) (contains? report "-two")
               (contains? report "+twX"))))

(write-text! b-file "one\ntwo\nthree")
(check! "missing newline differs"
        (string? (golden-mismatch a-file b-file)))

;; A difference far inside a long line must show in the report.
(write-text! a-file (string-append (make-string 1000 #\a) "x"
                                   (make-string 1000 #\b) "\n"))
(write-text! b-file (string-append (make-string 1000 #\a) "y"
                                   (make-string 1000 #\b) "\n"))
(let ([report (golden-mismatch a-file b-file)])
  (check! "long line: the difference is shown"
          (and (string? report) (contains? report "ax") (contains? report "ay")
               (contains? report "column 1001"))))

;; A long context line, then a line that differs far to the right.
(write-text! a-file (string-append (make-string 400 #\c) "\n"
                                   (make-string 1000 #\a) "x\n"))
(write-text! b-file (string-append (make-string 400 #\c) "\n"
                                   (make-string 1000 #\a) "y\n"))
(let ([report (guard (e [else "crashed"]) (golden-mismatch a-file b-file))])
  (check! "long context line: no crash"
          (and (string? report) (contains? report "ay")
               (not (string=? report "crashed")))))

;;; Conflicts

(define (fake-out name) (string-append export-dir "/selftest/out/" name))

(define (fake-path name rel) (string-append (fake-out name) "/" rel))

(for-each (lambda (n) (system (string-append "mkdir -p " (fake-out n) "/main")))
          '("X" "Y" "Z"))
(write-text! (fake-path "X" "main/M.vcore") "same\n")
(write-text! (fake-path "Y" "main/M.vcore") "same\n")
(write-text! (fake-path "Z" "main/M.vcore") "other\n")

(let* ([x (make-result "X" 0 '("main/M.vcore"))]
       [y (make-result "Y" 0 '("main/M.vcore"))]
       [z (make-result "Z" 0 '("main/M.vcore"))]
       [bad (make-result "W" 1 '("main/M.vcore"))])
  (check-equal! "owner is the first fixture" '(("main/M.vcore" . "X"))
                (module-owners (list x y z)))
  (check-equal! "failed fixtures own nothing" '(("main/N.vcore" . "X"))
                (module-owners (list bad (make-result "X" 0 '("main/N.vcore")))))
  (check-equal! "same bytes: no conflict" '()
                (module-conflicts (module-owners (list x y)) (list x y) fake-path))
  (check-equal! "different bytes: one conflict"
                '(("main/M.vcore" "X" "Z"))
                (module-conflicts (module-owners (list x y z)) (list x y z)
                                  fake-path)))

;;; Corpus

(define fixtures (core-fixtures))

(check-equal! "the corpus"
              '("AbsBoot" "Big" "Boot" "Case" "Data" "Decls" "Decls0" "DeclsStrict"
                "Default" "Default0" "Ext" "FFI" "FFIUse" "Facts" "Families" "Flags"
                "Hello" "ImpSpec"
                "ImpSpec0" "Join" "Lits" "Main" "Mode0" "Mode1" "Mode2" "Names"
                "PatSyn" "Records" "Reps" "Types")
              fixtures)

(for-each
 (lambda (f)
   (printf "bad fixture file name: ~a/~a\n" fixture-dir f)
   (check! (string-append f ": fixture name") #f))
 (bad-fixture-files))

;; What a condition says.
(define (condition-text e)
  (call-with-string-output-port (lambda (p) (display-condition e p))))

;; Compiles one fixture and checks that ghc exits 0 and writes Core.
(define (run-fixture name)
  (guard (e [else
             (printf "~a: ~a\n" name (condition-text e))
             (check! (string-append name ": runs") #f)
             (make-result name -1 '())])
    (let-values ([(status stderr rels cmd) (export-fixture! name)])
      (check-equal! (string-append name ": ghc exits 0") 0 status)
      (unless (= status 0)
        (printf "command: ~a\nghc stderr:\n~a" cmd stderr))
      (check! (string-append name ": writes some Core") (pair? rels))
      (make-result name status rels))))

;; Compile all, in order.
(define results
  (reverse (fold-left (lambda (acc name) (cons (run-fixture name) acc))
                      '()
                      fixtures)))

(define ok-results
  (filter (lambda (r) (= (result-status r) 0)) results))

(define all-ok? (= (length ok-results) (length results)))

(define (out-path name rel)
  (string-append export-dir "/out/" name "/" rel))

(define owners (module-owners results))

;; Modules that two fixtures compiled to different Core. Found before
;; any golden is checked, so none is written.
(define conflicts (module-conflicts owners results out-path))

(for-each
 (lambda (c)
   (printf "~a: ~a and ~a give different Core\n" (car c) (cadr c) (caddr c))
   (check! (string-append (car c) ": same Core from every fixture") #f))
 conflicts)

(for-each
 (lambda (entry)
   (unless (member (car entry) (map car conflicts))
     (check-golden! (string-append (cdr entry) ": " (car entry) " matches golden")
                    (car entry) (out-path (cdr entry) (car entry)))))
 owners)

;;; D69: Mode0, Mode1 and Mode2

;; The text of a module's output, or "" if it is missing, so a missing
;; file fails the checks below instead of crashing.
(define (mode-text name)
  (let ([path (out-path name (string-append "main/" name ".vcore"))])
    (if (file-exists? path) (slurp path) "")))

;; The line of the binding name of module mod, or "".
(define (binding-line text mod name)
  (let ([prefix (string-append "(nonrec (id (e \"main\" \"" mod "\" \"" name
                               "\") ")])
    (let loop ([ls (split-lines text)])
      (cond
        [(null? ls) ""]
        [(starts-with? (car ls) prefix) (car ls)]
        [else (loop (cdr ls))]))))

;; Checks the D69 differences in the output of ModeN, where N is the
;; level: build/foldr and assert at -O1/-O2, assertError and a letrec
;; at -O0.
(define (check-mode! level)
  (let* ([name (string-append "Mode" (number->string level))]
         [o0? (= level 0)]
         [text (mode-text name)]
         [evens (binding-line text name "evens")]
         [small (binding-line text name "small")]
         [checked (binding-line text name "checked")]
         [want (lambda (what str needle present?)
                 (check-equal! (string-append name ": " what)
                               present? (contains? str needle)))])
    (check! (string-append name ": has the output") (> (string-length text) 0))
    (check! (string-append name ": header level")
            (contains? text (string-append "(header \"main\" \"" name
                                           "\" (flags " (number->string level)
                                           " (")))
    (want "build in the module" text "\"build\")" (not o0?))
    (want "foldr in the module" text "\"foldr\")" (not o0?))
    (want "assertError in the module" text "\"assertError\")" o0?)
    (want "assert in the module" text "\"assert\")" (not o0?))
    (want "enumFromTo in the module" text "\"enumFromTo\")" #t)
    (check! (string-append name ": evens found") (> (string-length evens) 0))
    (check! (string-append name ": small found") (> (string-length small) 0))
    (check! (string-append name ": checked found")
            (> (string-length checked) 0))
    (want "evens: build" evens "\"build\")" (not o0?))
    (want "evens: foldr" evens "\"foldr\")" (not o0?))
    (want "evens: letrec" evens "(let (rec" o0?)
    (want "small: build" small "\"build\")" (not o0?))
    (want "checked: assertError" checked "\"assertError\")" o0?)
    (want "checked: assert" checked "\"assert\")" (not o0?))))

(check-mode! 0)
(check-mode! 1)
(check-mode! 2)

;;; D89: Decls and Decls0

;; The text without the extdecl lines: base's declarations have
;; unpacked fields of their own.
(define (own-text text)
  (apply string-append
         (map (lambda (l) (string-append l "\n"))
              (filter (lambda (l) (not (starts-with? l "(extdecl ")))
                      (split-lines text)))))

;; At -O1 GHC unpacks small strict fields; at -O0 it unpacks nothing.
;; The lines of the two unary classes end in #t). A wrapper's pragma is
;; active in the final phase. The unary selector u applies itself.
(let ([decls (own-text (mode-text "Decls"))]
      [decls0 (own-text (mode-text "Decls0"))])
  (check! "Decls: has the output" (> (string-length decls) 0))
  (check! "Decls0: has the output" (> (string-length decls0) 0))
  (check! "Decls: some field unpacked" (contains? decls " unpacked "))
  (check! "Decls0: no field unpacked" (not (contains? decls0 " unpacked ")))
  (check-equal! "Decls: two unary classes" 2
                (length (filter (lambda (line)
                                  (and (starts-with? line "(class ")
                                       (ends-with? line " #t)")))
                                (split-lines decls))))
  (check! "Decls: a wrapper is INLINE final"
          (contains? decls "(pragma inline final #f conlike)"))
  (check! "Decls: u applies itself"
          (contains? (binding-line decls "Decls" "u")
                     "(app (var (e \"main\" \"Decls\" \"u\")) "))
  ;; One dictsel per selector: Sh has 3 ($p1Sh, area, nm), U 1, V 1,
  ;; Z none. Superclasses first.
  (let ([marks (filter (lambda (l) (starts-with? l "(dictsel ")) (split-lines decls))]
        [mark (lambda (occ cls n)
                (format "(dictsel (e \"main\" \"Decls\" ~s) (e \"main\" \"Decls\" ~s) ~a)"
                        occ cls n))])
    (check-equal! "Decls: five dictsel marks" 5 (length marks))
    (for-each (lambda (m)
                (check! (string-append "Decls: has " m)
                        (exists (lambda (l) (string=? l m)) marks)))
              (list (mark "u" "U" 0) (mark "$p1V" "V" 0) (mark "$p1Sh" "Sh" 0)
                    (mark "area" "Sh" 1) (mark "nm" "Sh" 2)))))

;;; Families

;; The line after the first one that starts with prefix, or #f.
(define (line-after lines prefix)
  (cond
    [(or (null? lines) (null? (cdr lines))) #f]
    [(starts-with? (car lines) prefix) (cadr lines)]
    [else (line-after (cdr lines) prefix)]))

;; Container's associated families come right after it. Same's second
;; branch is incompatible with the first. Never has no equations, so
;; no axiom. U's Item comes from the default, with its own axiom; T's
;; Slot has a rep tycon.
(let* ([lines (split-lines (mode-text "Families"))]
       [item (line-after lines "(class (e \"main\" \"Families\" \"Container\")")])
  (check! "Families: has the output" (pair? lines))
  (check! "Families: Item after Container"
          (and item (starts-with? item "(family (e \"main\" \"Families\" \"Item\")")))
  (check! "Families: a branch with incomps (0)"
          (exists (lambda (l) (and (starts-with? l "(axiom ") (contains? l " (0))")))
                  lines))
  (check! "Families: no axiom for Never"
          (not (exists (lambda (l) (contains? l "\"Families\" \"D:R:Never"))
                       lines)))
  (check! "Families: an Item axiom for U"
          (exists (lambda (l)
                    (and (starts-with? l "(axiom ")
                         (contains? l " (e \"main\" \"Families\" \"Item\") ")
                         (contains? l "(tcon (e \"main\" \"Families\" \"U\"))")))
                  lines))
  (check! "Families: R:SlotT is declared"
          (exists (lambda (l)
                    (starts-with? l "(data (e \"main\" \"Families\" \"R:SlotT\")"))
                  lines)))

;;; Facts

;; Each kind of fact shows up somewhere in Facts (the golden has the
;; rest).
(let* ([text (mode-text "Facts")]
       [lines (split-lines text)])
  (check! "Facts: has the output" (pair? lines))
  (for-each
   (lambda (needle)
     (check! (string-append "Facts: has " needle) (contains? text needle)))
   '("(pragma inline " "(pragma inlinable " "(pragma noinline " "(pragma opaque "
     "(before 2)" "(after 1)" " never " " conlike)" "(unfolding srcuser "
     "(unfolding srcsystem " "(unfolding srccompulsory " "(dfun " "(rule \"USPEC "))
  (check-equal! "Facts: three dictsel marks" 3
                (length (filter (lambda (l) (starts-with? l "(dictsel ")) lines)))
  (check! "Facts: an orphan rule"
          (exists (lambda (l) (and (starts-with? l "(rule ") (ends-with? l " #f #t)")))
                  lines))
  ;; outer itself has no facts, so the pragma on its line is go's.
  (check! "Facts: the local go has an INLINE pragma"
          (contains? (binding-line text "Facts" "outer") "lifted (info (pragma inline ")))

;;; Big

;; An INLINABLE function over the size threshold: unfnever.
(check! "Big: unfnever guidance"
        (contains? (binding-line (mode-text "Big") "Big" "big")
                   "(unfolding srcuser #f unfnever "))

;;; ImpSpec and ImpSpec0

;; ImpSpec has one spec per pragma type (seven), after the rules. GHC's
;; copies and their USPEC rules are left out. A copy left in would
;; also take the occ $ssumSq, so ours would get other suffixes.
(let* ([lines (split-lines (mode-text "ImpSpec"))]
       [specs (filter (lambda (l) (starts-with? l "(spec ")) lines)]
       [after-rule (let loop ([ls lines] [seen #f])
                     (cond
                       [(null? ls) #t]
                       [(starts-with? (car ls) "(spec ") (loop (cdr ls) #t)]
                       [(and seen (starts-with? (car ls) "(rule ")) #f]
                       [else (loop (cdr ls) seen)]))]
       [has (lambda (needle) (exists (lambda (l) (contains? l needle)) specs))])
  (check-equal! "ImpSpec: seven spec entries" 7 (length specs))
  (check! "ImpSpec: a SPECIALISE INLINE [1]"
          (has "(pragma inline (after 1) #f funlike)"))
  (check! "ImpSpec: $ssumSq" (has "(e \"main\" \"ImpSpec\" \"$ssumSq\"))"))
  (check! "ImpSpec: $ssumSq_1" (has "(e \"main\" \"ImpSpec\" \"$ssumSq_1\"))"))
  (check! "ImpSpec: the user rule is kept"
          (exists (lambda (l) (starts-with? l "(rule \"plusTwo/two\" ")) lines))
  (check! "ImpSpec: no USPEC rule"
          (not (exists (lambda (l) (starts-with? l "(rule \"USPEC ")) lines)))
  (check! "ImpSpec: no binding of GHC's copies"
          (not (exists (lambda (l)
                         (contains? l "(id (e \"main\" \"ImpSpec\" \"$s"))
                       lines)))
  (check! "ImpSpec: the specs come after the rules" after-rule)
  ;; The list literal [x, x] is desugared with rewrite rules off: a
  ;; cons list, not build.
  (let ([lit (find (lambda (l) (contains? l "(id (l \"x\" 0) ")) specs)])
    (check! "ImpSpec: a spec with a list literal" (string? lit))
    (check! "ImpSpec: the list literal is a cons list"
            (and lit
                 (contains? lit "(var (e \"ghc-internal\" \"GHC.Internal.Types\" \":\"))")
                 (not (contains? lit "\"build\""))))))

;; At -O0 GHC drops the pragmas (D69): no spec and no copy.
(let ([text (mode-text "ImpSpec0")])
  (check! "ImpSpec0: has the output" (not (string=? text "")))
  (check! "ImpSpec0: level 0" (contains? text "(header \"main\" \"ImpSpec0\" (flags 0 "))
  (check! "ImpSpec0: no spec" (not (contains? text "(spec ")))
  (check! "ImpSpec0: no copy" (not (contains? text "\"$s"))))

;;; Default and Default0 (spec 14 item 25)

;; The id of name, bound in a rec group of a .vcore, or #f.
(define (rec-id datums mod name)
  (let ([e (list 'e "main" mod name)])
    (exists (lambda (d)
              (and (eq? (car d) 'rec)
                   (exists (lambda (def)
                             (let ([id (cadr def)])
                               (and (equal? (cadr id) e) id)))
                           (cdr d))))
            datums)))

;; The plugin drops imported unfoldings before GHC desugars (Note
;; [Imported unfoldings] in plugin/src/VHC/Export/Strip.hs). So each
;; method of instance C T is a call to its $dm, the derived Show's
;; showList is a call to base's $dmshowList, and f is a case on cfg.
;; Without the strip, $cm holds base's fromJust1 and f names Lib's
;; cfg2: GHC's optimizer binders, not in the desugared Core. Also:
;; unsafeCoerce# still inlines, and at -O1 the INLINE default's $cp
;; keeps its pragma.
(for-each
 (lambda (name)
   (let* ([lib (string-append name ".Lib")]
          [text (mode-text name)]
          [o1? (string=? name "Default")]
          [has (lambda (what needle)
                 (check! (string-append name ": " what) (contains? text needle)))]
          [lacks (lambda (what needle)
                   (check! (string-append name ": " what) (not (contains? text needle))))]
          [lib-var (lambda (occ)
                     (string-append "(var (e \"main\" \"" lib "\" \"" occ "\"))"))])
     (check! (string-append name ": has the output") (not (string=? text "")))
     (for-each (lambda (occ) (has (string-append "calls " occ) (lib-var occ)))
               '("$dmm" "$dmitems" "$dmn" "$dmp"))
     (has "calls $dmshowList"
          "(var (e \"ghc-internal\" \"GHC.Internal.Show\" \"$dmshowList\"))")
     (has "f is a case on cfg"
          (string-append "(nonrec (id (e \"main\" \"" name "\" \"f\") "
                         "(tcon (e \"ghc-internal\" \"GHC.Internal.Types\" \"Int\")) "
                         "lifted #f) (case " (lib-var "cfg")))
     (lacks "no cfg1" "\"cfg1\"")
     (lacks "no cfg2" "\"cfg2\"")
     (lacks "no fromJust1" "\"fromJust1\"")
     (lacks "no showList__" "\"showList__\"")
     (lacks "no unsafeCoerce#" "\"unsafeCoerce#\"")
     (when o1?
       (let* ([datums (read-all (out-path name (string-append "main/" name ".vcore")))]
              [id (rec-id datums name "$cp")]
              [info (and id (find (lambda (x) (and (pair? x) (eq? (car x) 'info)))
                                  (cddr id)))])
         (check! "Default: $cp has an INLINE pragma"
                 (and info (equal? (list-head (cadr info) 2) '(pragma inline))))))))
 '("Default" "Default0"))

;;; References into the fixture's own modules

;; The names a .vcore binds at top level, and its spec copies.
(define (top-names datums)
  (fold-left
   (lambda (acc d)
     (case (car d)
       [(nonrec) (cons (cadr (cadr d)) acc)]
       [(rec) (append (map (lambda (def) (cadr (cadr def))) (cdr d)) acc)]
       [(spec) (cons (list-ref d (- (length d) 1)) acc)]
       [else acc]))
   '()
   datums))

;; The vanilla extids of unit main.
(define (main-vanilla-refs datums)
  (filter (lambda (d)
            (and (eq? (car d) 'extid)
                 (equal? (cadr (cadr d)) "main")
                 (eq? (list-ref d (- (length d) 1)) 'vanilla)))
          datums))

;; Every vanilla extid of unit main whose module the same fixture
;; wrote names a binder of that module, or a spec copy (spec 14 item
;; 25, scaled down to the fixtures).
(for-each
 (lambda (r)
   (let* ([name (result-name r)]
          [files (map (lambda (rel) (cons rel (read-all (out-path name rel))))
                      (result-rels r))]
          [file-of (lambda (mod)
                     (assoc (string-append "main/" mod ".vcore") files))])
     (for-each
      (lambda (file)
        (for-each
         (lambda (ref)
           (let* ([e (cadr ref)]
                  [def (file-of (caddr e))])
             (when def
               (check! (format "~a: ~a: ~a.~a is a binder of its module"
                               name (car file) (caddr e) (cadddr e))
                       (and (member e (top-names (cdr def))) #t)))))
         (main-vanilla-refs (cdr file))))
      files)))
 ok-results)

;;; FFI

;; The rank of a line in the file order: 2 for an fwrapper, 1 for an
;; fexport, 0 for the rest.
(define (foreign-rank line)
  (cond
    [(starts-with? line "(fwrapper ") 2]
    [(starts-with? line "(fexport ") 1]
    [else 0]))

;; Each kind of call shows its CONV, SAFETY, TARGET and HEADER. A capi
;; call shows the C name of its declaration, never GHC's stub label.
;; The two fexports come after the bindings, in source order, then
;; the one fwrapper. GHC drops the unused imports.
(let* ([text (mode-text "FFI")]
       [lines (split-lines text)]
       [fexports (filter (lambda (l) (starts-with? l "(fexport ")) lines)]
       [fwrappers (filter (lambda (l) (starts-with? l "(fwrapper ")) lines)]
       [wrapper-label "(lit (label \"zdmainzdFFIzdFFIzumkCb\" isfunction))"]
       [in-order? (let loop ([ls lines] [rank 0])
                    (or (null? ls)
                        (let ([r (foreign-rank (car ls))])
                          (and (>= r rank) (loop (cdr ls) r)))))])
  (check! "FFI: has the output" (pair? lines))
  (for-each
   (lambda (needle)
     (check! (string-append "FFI: has " needle) (contains? text needle)))
   '("(fcall ccall unsafe " "(fcall ccall safe " "(fcall ccall interruptible "
     "(fcall capi safe (static \"tan\" #t) \"math.h\" "
     "(fcall capi safe (static \"INT_MAX\" #f) \"limits.h\" "
     "(fcall ccall safe (static \"cos\" #t) #f "
     "(fcall ccall safe dynamic #f "
     "(fcall primcall safe (static \"stg_vhcProbe\" #t) #f "
     "(fcall ccall unsafe (static \"createAdjustor\" #t) #f "
     "(lit (label \"free\" isfunction))" "(lit (label \"environ\" isdata))"))
  (check! "FFI: no GHC capi label"
          (not (or (contains? text "ghczuwrapper") (contains? text "ghc_wrapper"))))
  (check! "FFI: no unused import" (not (contains? text "fabs")))
  (check-equal! "FFI: two fexports" 2 (length fexports))
  (check! "FFI: vhc_twice then vhc_neg"
          (and (= (length fexports) 2)
               (contains? (car fexports) " \"vhc_twice\" ccall)")
               (contains? (cadr fexports) " \"vhc_neg\" ccall)")))
  (check! "FFI: the vhc_twice TYPE is FFI-normalised"
          (and (pair? fexports)
               (contains? (car fexports) "\"Int32\")")
               (not (contains? (car fexports) "\"CInt\")"))))
  (check-equal! "FFI: one fwrapper" 1 (length fwrappers))
  (check! "FFI: the fwrapper label"
          (and (pair? fwrappers)
               (starts-with? (car fwrappers)
                             "(fwrapper \"zdmainzdFFIzdFFIzumkCb\" ")))
  (check! "FFI: the fwrapper label is in a binding"
          (exists (lambda (l)
                    (and (starts-with? l "(nonrec ") (contains? l wrapper-label)))
                  lines))
  (check! "FFI: bindings, then fexports, then fwrappers" in-order?))

;; FFIUse's wrapper and capi imports are not exported, but each is used
;; once, so GHC keeps their bindings: one fwrapper, and the capi call
;; shows the C name and header.
(let* ([text (mode-text "FFIUse")]
       [lines (split-lines text)]
       [fwrappers (filter (lambda (l) (starts-with? l "(fwrapper ")) lines)])
  (check! "FFIUse: has the output" (pair? lines))
  (check-equal! "FFIUse: one fwrapper" 1 (length fwrappers))
  (check! "FFIUse: the fwrapper label"
          (and (pair? fwrappers)
               (starts-with? (car fwrappers)
                             "(fwrapper \"zdmainzdFFIUsezdFFIUsezumkCb\" ")))
  (check! "FFIUse: the capi call"
          (contains? text "(fcall capi safe (static \"cbrt\" #t) \"math.h\" "))
  (check! "FFIUse: no GHC capi label"
          (not (or (contains? text "ghczuwrapper") (contains? text "ghc_wrapper")))))

;;; Ext

;; Is there an extdecl (HEAD (e UNIT MODULE OCC) …) line?
(define (has-extdecl? lines head unit module occ)
  (let ([prefix (string-append "(extdecl (" head " (e \"" unit "\" \"" module "\" \""
                               occ "\") ")])
    (exists (lambda (l) (starts-with? l prefix)) lines)))

;; The extid line of the e name, or #f.
(define (extid-line lines unit module occ)
  (let ([prefix (string-append "(extid (e \"" unit "\" \"" module "\" \"" occ "\") ")])
    (find (lambda (l) (starts-with? l prefix)) lines)))

;; What Ext uses from Ext.Lib is declared, with the axioms that go with
;; it, and nothing that is not named: no associated family, no
;; instance axiom (spec 6.1, Externals).
(let* ([lines (split-lines (mode-text "Ext"))]
       [decl? (lambda (head occ) (has-extdecl? lines head "main" "Ext.Lib" occ))]
       [ends (lambda (unit module occ suffix)
               (let ([l (extid-line lines unit module occ)])
                 (and l (ends-with? l suffix))))])
  (check! "Ext: has the output" (pair? lines))
  (check! "Ext: the header says #t"
          (and (pair? (cdr lines)) (ends-with? (cadr lines) " #t)")))
  (check! "Ext: newtype Age" (decl? "newtype" "Age"))
  (check! "Ext: its axiom N:Age" (decl? "axiom" "N:Age"))
  (check! "Ext: family Pick" (decl? "family" "Pick"))
  (check! "Ext: its axiom D:R:Pick" (decl? "axiom" "D:R:Pick"))
  (check! "Ext: data family DF" (decl? "family" "DF"))
  (check! "Ext: its instance R:DFInt" (decl? "data" "R:DFInt"))
  (check! "Ext: no instance axiom D:R:DFInt0"
          (not (exists (lambda (l) (contains? l "\"D:R:DFInt0\"")) lines)))
  (check! "Ext: Color, for the tprom" (decl? "data" "Color"))
  (check! "Ext: a tprom of Red"
          (exists (lambda (l) (contains? l "(tprom (e \"main\" \"Ext.Lib\" \"Red\"))"))
                  lines))
  (check! "Ext: class Named" (decl? "class" "Named"))
  (check! "Ext: its superclass Show"
          (has-extdecl? lines "class" "ghc-internal" "GHC.Internal.Show" "Show"))
  (check! "Ext: no associated family Tag"
          (not (exists (lambda (l) (contains? l "\"Ext.Lib\" \"Tag\"")) lines)))
  (check! "Ext: no Tag instance axiom"
          (not (exists (lambda (l) (contains? l "\"D:R:TagBool")) lines)))
  (check! "Ext: data P" (decl? "data" "P"))
  (check! "Ext: the selector is vanilla"
          (ends "main" "Ext.Lib" "$fld:P:px" " lifted vanilla)"))
  (check! "Ext: name is a classop" (ends "main" "Ext.Lib" "name" " lifted classop)"))
  (check! "Ext: the dfun is vanilla"
          (ends "main" "Ext.Lib" "$fNamedBool" " lifted vanilla)"))
  (check! "Ext: P's worker" (ends "main" "Ext.Lib" "P" " lifted worker)"))
  (check! "Ext: +# is a primop"
          (ends "ghc-internal" "GHC.Internal.Prim" "+#" " lifted primop)"))
  (check! "Ext: the unboxed sum's workers"
          (and (ends "ghc-internal" "GHC.Internal.Types" "(# _| #)" " lifted worker)")
               (ends "ghc-internal" "GHC.Internal.Types" "(# |_ #)" " lifted worker)")))
  (check! "Ext: Double, named by the fexport TYPE only"
          (has-extdecl? lines "data" "ghc-internal" "GHC.Internal.Types" "Double"))
  (check! "Ext: Slot, named by an axiom only" (decl? "family" "Slot"))
  (check! "Ext: Sum2# is a prim"
          (has-extdecl? lines "prim" "ghc-internal" "GHC.Internal.Types" "Sum2#")))

;; The source lines of ModeN, without line 1.
(define (mode-source level)
  (let ([name (string-append "Mode" (number->string level))])
    (cdr (split-lines (slurp (string-append fixture-dir "/" name ".hs"))))))

;; Its lines without the module line.
(define (mode-body level)
  (filter (lambda (l) (not (starts-with? l "module ")))
          (mode-source level)))

;; The three sources are the same, apart from line 1 and the module
;; name. So a difference in the output comes from the level.
(let ([line-of (lambda (level)
                 (find (lambda (l) (starts-with? l "module "))
                       (mode-source level)))])
  (for-each
   (lambda (level)
     (check-equal! (string-append "Mode" (number->string level) ": module line")
                   (string-append "module Mode" (number->string level)
                                  " (evens, small, upTo, checked) where")
                   (line-of level))
     (check-equal! (string-append "Mode" (number->string level) ": same body")
                   (mode-body 0) (mode-body level)))
   '(0 1 2)))

;; The reader and Lint 1 on every output, in one bin/vhc-core run: each
;; file is ok, so the plugin writes what the reader takes and what
;; Lint accepts.
(unless (null? owners)
  (let* ([paths (map (lambda (entry) (out-path (cdr entry) (car entry))) owners)]
         [args (apply string-append (map (lambda (p) (string-append " " p)) paths))])
    (let-values ([(status out err)
                  (vhc-core (string-append "check --lint" args))])
      (unless (and (= status 0) (string=? err ""))
        (printf "bin/vhc-core check --lint stderr:\n~a" err))
      (check-equal! "bin/vhc-core check --lint on every output: status 0"
                    0 status)
      (check-equal! "bin/vhc-core check --lint on every output: ok lines"
                    (apply string-append
                           (map (lambda (p) (string-append p ": ok\n")) paths))
                    out)
      (check-equal! "bin/vhc-core check --lint on every output: no stderr" "" err))))

;; Goldens that no fixture produced. In an update run they are deleted,
;; but only if every fixture compiled: else the outputs are unknown.
(let ([strays (stray-goldens (apply append (map result-rels results)))])
  (cond
    [(and (update-golden?) all-ok?)
     (for-each (lambda (rel)
                 (printf "golden removed: ~a/~a\n" golden-dir rel)
                 (delete-file (string-append golden-dir "/" rel)))
               strays)
     (check! "no stray goldens" #t)]
    [else
     (for-each (lambda (rel)
                 (printf "stray golden: ~a/~a (UPDATE_GOLDEN=1 removes it)\n"
                         golden-dir rel))
               strays)
     (check! "no stray goldens" (null? strays))]))
