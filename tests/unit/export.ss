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

(check! "corpus has Hello, Data, Flags, Boot, PatSyn, Main, Names and Types"
        (and (member "Hello" fixtures) (member "Data" fixtures)
             (member "Flags" fixtures) (member "Boot" fixtures)
             (member "PatSyn" fixtures) (member "Main" fixtures)
             (member "Names" fixtures) (member "Types" fixtures) #t))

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

;; The reader on every output, in one bin/vhc-core run: each file is
;; ok, so the plugin writes what the reader takes.
(unless (null? owners)
  (let* ([paths (map (lambda (entry) (out-path (cdr entry) (car entry))) owners)]
         [args (apply string-append (map (lambda (p) (string-append " " p)) paths))])
    (let-values ([(status out err) (vhc-core (string-append "check" args))])
      (unless (and (= status 0) (string=? err ""))
        (printf "bin/vhc-core check stderr:\n~a" err))
      (check-equal! "bin/vhc-core check on every output: status 0" 0 status)
      (check-equal! "bin/vhc-core check on every output: ok lines"
                    (apply string-append
                           (map (lambda (p) (string-append p ": ok\n")) paths))
                    out)
      (check-equal! "bin/vhc-core check on every output: no stderr" "" err))))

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
