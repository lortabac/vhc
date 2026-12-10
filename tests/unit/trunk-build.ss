;;; tools/trunk-build.ss and (tests trunk): the conf parser, the
;;; order, unit dirs, hashes, the keys and an overlay's header; then
;;; the tool on a fake store (hand-written Core): the problems before
;;; any work, a first build, a reuse, overlays through a stand-in hook
;;; (no GHC), the dep chain, old outputs and strays, a failed package
;;; and its dependents, the stamp's output lines, the guards on
;;; WORK-DIR and unit names; then, when cc is on PATH, the C libraries.
;;; make trunk-build runs the real thing (D249).
(import (chezscheme) (tests harness) (tests unit-util) (tests trunk)
        (only (tests run-main) stamp-problem native-libs))

(define work "build/test-trunk-build")

(system (string-append "rm -rf " work " && mkdir -p " work))

(define (write-file path text)
  (call-with-output-file path (lambda (p) (display text p)) 'replace))

;;; The conf parser

(define conf-text
  (string-append
   "-- a comment\n"
   "Name:  ghc-internal\n"
   "id: gi-1\n"
   "exposed-modules:\n"
   "    GHC.A, GHC.B\n"
   "    GHC.C\n"
   "hidden-modules: GHC.H\n"
   "\n"
   "description:\n"
   "    two: words\n"
   "include-dirs:\n"
   "    /a/include\n"
   "    /b/include\n"
   "depends: rts-1 x-2\n"))

(check-equal! "conf-fields: names, continuation lines"
              '(("name" . "ghc-internal") ("id" . "gi-1")
                ("exposed-modules" . "\nGHC.A, GHC.B\nGHC.C")
                ("hidden-modules" . "GHC.H") ("description" . "\ntwo: words")
                ("include-dirs" . "\n/a/include\n/b/include") ("depends" . "rts-1 x-2"))
              (conf-fields conf-text))

(let ([p (parse-conf conf-text "x.conf")])
  (check-equal! "parse-conf: name" "ghc-internal" (pkg-name p))
  (check-equal! "parse-conf: id" "gi-1" (pkg-id p))
  (check-equal! "parse-conf: depends" '("rts-1" "x-2") (pkg-depends p))
  (check-equal! "parse-conf: include-dirs" '("/a/include" "/b/include")
                (pkg-include-dirs p))
  (check-equal! "parse-conf: modules, exposed then hidden"
                '("GHC.A" "GHC.B" "GHC.C" "GHC.H") (pkg-modules p))
  (check-equal! "parse-conf: not external" #f (pkg-external? p)))

(check-equal! "parse-conf: reexports are not modules"
              '("Dummy")
              (pkg-modules
               (parse-conf (string-append "name: p\nid: p-1\nexposed-modules:\n"
                                          "    GHC.A from gi-1:GHC.Internal.A,\n"
                                          "    GHC.B from gi-1:GHC.Internal.B\n"
                                          "hidden-modules: Dummy\n")
                           "p.conf")))
(check! "parse-conf: only reexports is external"
        (pkg-external?
         (parse-conf "name: p\nid: p-1\nexposed-modules: A from q:B\n" "p.conf")))
;; missing-modules: not a file, not virtual.
(check-equal! "missing-modules"
              '("B")
              (missing-modules
               (make-pkg "p" "p" '() '() '("A" "B" "GHC.Internal.Prim" "E") "c")
               '("A" "E")))
(check! "parse-conf: no modules is external"
        (pkg-external? (parse-conf "name: rts\nid: rts-1\n" "rts.conf")))
(check! "parse-conf: no id raises"
        (guard (c [else #t]) (parse-conf "name: x\n" "x.conf") #f))
(check! "conf-fields: a line with no field raises"
        (guard (c [else #t]) (conf-fields "name x\n") #f))

;;; The order

(define (pk id deps) (make-pkg id id deps '() '("M") (string-append id ".conf")))

(define (order-ids pkgs)
  (let-values ([(order problem) (package-order pkgs)])
    (if problem problem (map pkg-id order))))

;; Each step takes the first ready id: b (a waits), then a, then c.
(check-equal! "order: deps first, ties by id"
              '("b" "a" "c" "d")
              (order-ids
               (list (pk "d" '("a" "c")) (pk "c" '()) (pk "a" '("b")) (pk "b" '()))))
(check-equal! "order: an unknown dep"
              "b.conf: depends on zz, which is not in the db"
              (order-ids (list (pk "a" '()) (pk "b" '("a" "zz")))))
(check-equal! "order: a cycle"
              "a dependency cycle among b c"
              (order-ids (list (pk "a" '()) (pk "b" '("c")) (pk "c" '("b" "a")))))

;;; Unit dirs

(system (string-append "mkdir -p " work "/ud/byid-1 " work "/ud/byname"))
(check-equal! "unit-dir: by id" (string-append work "/ud/byid-1")
              (unit-dir (string-append work "/ud")
                        (make-pkg "byid" "byid-1" '() '() '("M") "c")))
(check-equal! "unit-dir: by name" (string-append work "/ud/byname")
              (unit-dir (string-append work "/ud")
                        (make-pkg "byname" "byname-2" '() '() '("M") "c")))
(check-equal! "unit-dir: neither" #f
              (unit-dir (string-append work "/ud")
                        (make-pkg "n" "n-1" '() '() '("M") "c")))
(check-equal! "unit-name-ok?"
              '(#t #f #f #f #f)
              (map unit-name-ok? '("ghc-internal" "" "." ".." "a/b")))

;;; Paths

(check! "path-within?: the dir itself" (path-within? "/a/b" "/a/b"))
(check! "path-within?: under it" (path-within? "/a" "/a/b/c"))
(check! "path-within?: the root holds all" (path-within? "/" "/a"))
(check-equal! "path-within?: a sibling with the same prefix" #f
              (path-within? "/a/b" "/a/bc"))
(check-equal! "path-within?: above it" #f (path-within? "/a/b" "/a"))
(check-equal! "real-paths: . and .. resolved, a missing path is fine"
              (list (string-append (current-directory) "/" work "/no/such"))
              (real-paths (list (string-append work "/ud/../no/./such"))))

;;; Hashes and the key

(write-file (string-append work "/abc") "abc")
(check-equal! "sha256-files"
              '("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
              (sha256-files work (list (string-append work "/abc"))))
(check-equal! "sha256-files: none" '() (sha256-files work '()))

(define (key plugin deps)
  (key-text (make-key-input "/r" "00ff" '(("s1" . "build/x.so")) plugin deps
                            '(("A" "store" "h1") ("B" "overlay" "h3"))
                            '(("E" . "h2")))))

(check-equal! "key-text"
              (string-append "trunk-build 1\nroot /r\nruntime 00ff\n"
                             "backend s1 build/x.so\nplugin none\ndep u d1\n"
                             "vcore A store h1\nvcore B overlay h3\nerror E h2\n")
              (key #f '(("u" . "d1"))))
(check! "key-text: a plugin" (contains? (key "p1" '()) "\nplugin p1\n"))
(check! "key-text: another dep stamp, another key"
        (not (string=? (key #f '(("u" . "d1"))) (key #f '(("u" . "d2"))))))
(check-equal! "stamp-path" "o/u/trunk-build.stamp" (stamp-path "o" "u"))

;; output-lines: the size and mtime of each .so and .vbi.
(system (string-append "mkdir -p " work "/ol/u"))
(for-each (lambda (f) (write-file (string-append work "/ol/u/" f) "xy"))
          '("M.so" "M.vbi"))
(system (string-append "touch -d @1000000000 " work "/ol/u/M.so " work "/ol/u/M.vbi"))
(check-equal! "output-lines"
              "output M.so 2 1000000000.0\noutput M.vbi 2 1000000000.0\n"
              (output-lines (string-append work "/ol") "u" '("M")))
(check-equal! "output-lines: a file missing" #f
              (output-lines (string-append work "/ol") "u" '("M" "N")))

;; file-output-lines: any files.
(check-equal! "file-output-lines"
              "output M.so 2 1000000000.0\n"
              (file-output-lines (string-append work "/ol/u") '("M.so")))
(check-equal! "file-output-lines: a file missing" #f
              (file-output-lines (string-append work "/ol/u") '("X.so")))

;;; An overlay's header

(write-file (string-append work "/h.vcore")
            (string-append "(vhc-core 2)\n"
                           "(header \"fake-b\" \"Fake.B\" (flags 1 () ()) () () #t)\n"
                           "(x)\n"))
(check-equal! "vcore-header-names" '("fake-b" . "Fake.B")
              (vcore-header-names (string-append work "/h.vcore")))
(write-file (string-append work "/h.vcore") "(vhc-core 2)\n(extid 1)\n")
(check-equal! "vcore-header-names: not a header" #f
              (vcore-header-names (string-append work "/h.vcore")))
(write-file (string-append work "/h.vcore") "(vhc-core 2)\n(header \"u\"\n")
(check-equal! "vcore-header-names: cut short" #f
              (vcore-header-names (string-append work "/h.vcore")))
(check-equal! "vcore-header-names: no file" #f
              (vcore-header-names (string-append work "/none.vcore")))

;;; The C libraries' keys

(define (conf-pkg id name deps incs) (make-pkg name id deps incs '("M") "c"))

(define inc-pkgs
  (list (conf-pkg "rts-1" "rts" '() '("/rts/include"))
        (conf-pkg "gi" "ghc-internal" '("rts-1") '("/gi/a" "/gi/b"))
        (conf-pkg "prim" "ghc-prim" '("gi") '())
        (conf-pkg "base" "base" '("gi" "prim") '("/gi/a" "/base"))))

(check-equal! "include-closure: own, then the deps', no rts, no repeat"
              '("/gi/a" "/base" "/gi/b")
              (include-closure inc-pkgs (list-ref inc-pkgs 3)))
(check-equal! "include-closure: rts alone has none" '()
              (include-closure inc-pkgs (car inc-pkgs)))
(check-equal! "rts-include" "/rts/include" (rts-include inc-pkgs))
(check-equal! "rts-include: no rts" #f (rts-include (cdr inc-pkgs)))

(define (native-key seed capi-sha)
  (native-key-text (make-native-input seed "s2" "cc" "/rts" '("/gi/a") "/p"
                                      (list (list "c" "c1" "/p/cbits/a.c")
                                            (list "h" "h1" "/gi/a/x.h")
                                            (list "capi" capi-sha "M.capi.c")))))

(check-equal! "native-key-text"
              (string-append "native-lib 1\nseed s1\nscript s2\ncc cc\n"
                             "rts-include /rts\npkg /p\ninclude /gi/a\n"
                             "c c1 /p/cbits/a.c\nh h1 /gi/a/x.h\ncapi k1 M.capi.c\n")
              (native-key "s1" "k1"))
(check! "native-key-text: another stub, another key"
        (not (string=? (native-key "s1" "k1") (native-key "s1" "k2"))))
(check! "native-key-text: another seed, another key"
        (not (string=? (native-key "s1" "k1") (native-key "s9" "k1"))))
(check! "native-key-text: no rts, no pkg"
        (contains? (native-key-text (make-native-input "a" "b" "cc" #f '() #f '()))
                   "\nrts-include ghc-pkg\npkg none\n"))
(check-equal! "seed-key-text" "native-seed 1\nsrc a\nscript b\ncc gcc\n"
              (seed-key-text "a" "b" "gcc"))

;;; Compile results

(check-equal! "compile-status"
              '("ok" "compile" "error" "timeout" "timeout" "killed" "killed" "killed")
              (list (compile-status 0 5 10) (compile-status 1 5 10)
                    (compile-status 2 5 10) (compile-status 124 10000 10)
                    (compile-status 137 10000 10)
                    (compile-status 137 5 10) (compile-status 139 5 10)
                    (compile-status -9 5 10)))
(write-file (string-append work "/rss") "Command exited with non-zero status 1\n2048\n")
(check-equal! "rss-kb" 2048 (rss-kb (string-append work "/rss")))
(check-equal! "rss-kb: no file" #f (rss-kb (string-append work "/none")))

;;; The tool

(define (trunk-build-env env args)
  (run-capture (string-append env " " (scheme-command)
                              " --program tools/trunk-build.ss " args)))

(define (trunk-build args) (trunk-build-env "" args))

(define (tsv path) (map split-tabs (split-lines (slurp path))))

(let-values ([(st o e) (trunk-build "a b")])
  (check-equal! "usage: status 2" 2 st)
  (check! "usage: message" (contains? e "usage: trunk-build CORE-DIR OBJ-DIR WORK-DIR")))

(let-values ([(st o e)
              (trunk-build (string-append work "/none/core " work "/o " work "/w"))])
  (check-equal! "no store: status 2" 2 st)
  (check! "no store: message" (contains? e "no boot store: "))
  (check-equal! "no store: no work dir" #f (file-exists? (string-append work "/w"))))

;; A store with only the given confs (name . text) and unit dirs.
(define (fake-store! dir confs units)
  (system (string-append "rm -rf " dir " " dir "-work && mkdir -p " dir "/db "
                         dir "/core"))
  (for-each (lambda (c) (write-file (string-append dir "/db/" (car c)) (cdr c))) confs)
  (for-each (lambda (u) (system (string-append "mkdir -p " dir "/core/" u))) units))

;; Runs the tool on the store in dir, with obj and work under it.
(define (run-store dir)
  (trunk-build (string-append dir "/core " dir "/obj " dir "-work")))

(define bad (string-append work "/bad"))

(fake-store! bad '() '())
(let-values ([(st o e) (run-store bad)])
  (check-equal! "no db: status 2" 2 st)
  (check! "no db: message" (contains? e "no package db: ")))

(fake-store! bad '(("a.conf" . "name: a\nid: a\nexposed-modules: M\ndepends: zz\n"))
             '("a"))
(let-values ([(st o e) (run-store bad)])
  (check-equal! "unknown dep: status 2" 2 st)
  (check! "unknown dep: message" (contains? e "depends on zz, which is not in the db"))
  (check-equal! "unknown dep: no work dir" #f (file-exists? (string-append bad "-work"))))

(fake-store! bad '(("a.conf" . "name: a\nid: a\nexposed-modules: M\ndepends: b\n")
                   ("b.conf" . "name: b\nid: b\nexposed-modules: M\ndepends: a\n"))
             '("a" "b"))
(let-values ([(st o e) (run-store bad)])
  (check-equal! "cycle: status 2" 2 st)
  (check! "cycle: message" (contains? e "a dependency cycle among a b")))

(fake-store! bad '(("a.conf" . "name: a\nid: a-1\nexposed-modules: M\n")) '())
(let-values ([(st o e) (run-store bad)])
  (check-equal! "no unit dir: status 2" 2 st)
  (check! "no unit dir: message" (contains? e "no unit dir: neither ")))

(fake-store! bad '(("a.conf" . "name: a\nexposed-modules: M\n")) '("a"))
(let-values ([(st o e) (run-store bad)])
  (check-equal! "no id: status 2" 2 st)
  (check! "no id: message" (contains? e "want one id")))

(fake-store! bad '(("a.conf" . "name: a\nid: a\nexposed-modules: M\n")) '("a"))
(let-values ([(st o e)
              (trunk-build-env "TRUNK_COMPILE_TIMEOUT=x"
                               (string-append bad "/core " bad "/obj " bad "-work"))])
  (check-equal! "bad timeout: status 2" 2 st)
  (check! "bad timeout: message" (contains? e "TRUNK_COMPILE_TIMEOUT")))

(fake-store! bad '(("a.conf" . "name: a\nid: .\nexposed-modules: M\n")) '("a"))
(let-values ([(st o e) (run-store bad)])
  (check-equal! "unit name .: status 2" 2 st)
  (check! "unit name .: message"
          (contains? e "the id or name can't be a unit dir: ., a")))

;; A WORK-DIR that would wipe the store or the objects.
(fake-store! bad '(("a.conf" . "name: a\nid: a\nexposed-modules: M\n")) '("a"))
(system (string-append "mkdir -p " bad "/obj"))
(write-file (string-append bad "/obj/keep") "")
(for-each
 (lambda (w label)
   (let-values ([(st o e) (trunk-build (string-append bad "/core " bad "/obj " w))])
     (check-equal! (string-append "WORK-DIR " label ": status 2") 2 st)
     (check! (string-append "WORK-DIR " label ": message")
             (contains? e "it would be wiped"))))
 (list (string-append bad "/core") bad (string-append bad "/obj") work
       (string-append bad "/core/../obj/.") (string-append bad "/obj/a")
       (string-append bad "/work"))
 '("is CORE-DIR" "is the store" "is OBJ-DIR" "holds the store"
   "is OBJ-DIR, spelled oddly" "is inside OBJ-DIR" "is inside the store"))
(check! "WORK-DIR: the store is still there"
        (file-exists? (string-append bad "/db/a.conf")))
(check! "WORK-DIR: the objects are still there"
        (file-exists? (string-append bad "/obj/keep")))
;; The checkout: work-problem alone, so a broken guard wipes nothing.
(for-each
 (lambda (w label)
   (check! (string-append "work-problem: " label)
           (string? (work-problem (string-append bad "/core") (string-append bad "/obj")
                                  w))))
 (list "." ".." (string-append bad "/core/a") (string-append bad "/db")
       (string-append bad "/work"))
 '("the current dir" "holds the current dir" "inside CORE-DIR" "the store's db"
   "inside the store"))
(check-equal! "work-problem: a dir next to the store is fine" #f
              (work-problem (string-append bad "/core") (string-append bad "/obj")
                            (string-append bad "-work")))


;;; A fake store: rts (no modules), ghc-internal (id ghc-internal-0.1,
;;; unit dir by name; CString hidden), fake-b (Fake.B, Fake.C) and
;;; fake-d (Fake.D, needs fake-b). fake-b.conf sorts first: the order
;;; is not the files'.

(define store (string-append work "/store"))
(define core (string-append store "/core"))
(define obj (string-append store "/obj"))
(define out (string-append store "-work"))

(define (conf name id modules deps)
  (string-append "name: " name "\nid: " id "\nexposed-modules: " modules
                 "\ndepends: " deps "\n"))

;; ghc-internal's conf, with the hidden modules hidden. GHC.Internal.Prim
;; is virtual: no file.
(define (ghc-internal-conf hidden)
  (string-append "name: ghc-internal\nid: ghc-internal-0.1\n"
                 "exposed-modules:\n    GHC.Internal.Prim,\n"
                 "    GHC.Internal.Types,\n"
                 "    GHC.Internal.Tuple\n"
                 "hidden-modules: " hidden "\n"
                 "depends: rts-1.0\n"))

(fake-store! store
             (list (cons "rts-1.0.conf"
                         "name: rts\nid: rts-1.0\ninclude-dirs: /nowhere\n")
                   (cons "ghc-internal-0.1.conf"
                         (ghc-internal-conf "GHC.Internal.CString"))
                   (cons "fake-b.conf" (conf "fake-b" "fake-b" "Fake.B Fake.C"
                                             "ghc-internal-0.1"))
                   (cons "fake-d.conf" (conf "fake-d" "fake-d" "Fake.D" "fake-b")))
             '("ghc-internal" "fake-b" "fake-d"))

(define (copy! from to)
  (system (string-append "cp " (sh-quote from) " " (sh-quote to))))

(for-each (lambda (f m)
            (copy! (string-append "tests/run/core/ghc-internal/" f ".vcore")
                   (string-append core "/ghc-internal/GHC.Internal." m ".vcore")))
          '("types" "tuple" "cstring")
          '("Types" "Tuple" "CString"))
(for-each (lambda (m)
            (copy! (string-append "tests/trunk-build/" m ".vcore")
                   (string-append core "/" (if (string=? m "Fake.D") "fake-d" "fake-b")
                                  "/" m ".vcore")))
          '("Fake.B" "Fake.C" "Fake.D"))

;; In OBJ: a unit gone from the db, with a stamp from this checkout; one
;; with a stamp from another checkout; a dir that is not ours; a plain
;; file.
(system (string-append "mkdir -p " obj "/gone-1 " obj "/gone-2 " obj "/other"))
(write-file (string-append obj "/gone-1/trunk-build.stamp")
            (string-append "trunk-build 1\nroot " (current-directory) "\n"))
(write-file (string-append obj "/gone-2/trunk-build.stamp")
            "trunk-build 1\nroot /elsewhere\n")
(write-file (string-append obj "/libvhcrts.so") "x")

(define (obj-file unit f) (string-append obj "/" unit "/" f))
(define (stamp-of unit) (slurp (stamp-path obj unit)))

;; The (unit module action status) of each modules.tsv row.
(define (module-rows)
  (map (lambda (r) (list (list-ref r 0) (list-ref r 1) (list-ref r 3) (list-ref r 9)))
       (tsv (string-append out "/modules.tsv"))))

;; The (unit id modules action status) of each packages.tsv row.
(define (package-rows)
  (map (lambda (r) (list (list-ref r 0) (list-ref r 1) (list-ref r 2) (list-ref r 3)
                         (list-ref r 8)))
       (tsv (string-append out "/packages.tsv"))))

;; The (unit native status) of each package.
(define (package-natives)
  (map (lambda (r) (list (list-ref r 0) (list-ref r 7) (list-ref r 8)))
       (tsv (string-append out "/packages.tsv"))))

;; The (unit module source action status) of each modules.tsv row of unit.
(define (source-rows unit)
  (map (lambda (r) (list (list-ref r 0) (list-ref r 1) (list-ref r 2) (list-ref r 3)
                         (list-ref r 9)))
       (filter (lambda (r) (string=? (car r) unit))
               (tsv (string-append out "/modules.tsv")))))

;; The (unit action status) of each package.
(define (package-actions)
  (map (lambda (r) (list (car r) (list-ref r 3) (list-ref r 4))) (package-rows)))

(define (rows-with action status)
  (list (list "ghc-internal" "GHC.Internal.CString" action status)
        (list "ghc-internal" "GHC.Internal.Tuple" action status)
        (list "ghc-internal" "GHC.Internal.Types" action status)
        (list "fake-b" "Fake.B" action status)
        (list "fake-b" "Fake.C" action status)
        (list "fake-d" "Fake.D" action status)))

;; vhc-run's output for Fake.D's d.
(define (run-d)
  (let-values ([(st o e)
                (run-capture (string-append (scheme-bin) " --script bin/vhc-run"
                                            " --obj " obj " --core " core
                                            "/fake-d/Fake.D.vcore d"))])
    (if (= st 0) o (string-append "status " (number->string st) ": " e))))

(let-values ([(st o e) (run-store store)])
  (check-equal! "first run: status 0" 0 st)
  (check-equal! "first run: stderr, the notes on OBJ's dirs"
                (string-append "removed " obj "/gone-1: not a unit of the db\n"
                               obj "/gone-2: not a unit of the db, and its"
                               " trunk-build.stamp is from another checkout;"
                               " left as it is\n"
                               obj "/other: not a unit of the db, and no"
                               " trunk-build.stamp; left as it is\n")
                e)
  (check-equal! "first run: packages, in order"
                '(("ghc-internal" "ghc-internal-0.1" "3" "compiled" "ok")
                  ("fake-b" "fake-b" "2" "compiled" "ok")
                  ("fake-d" "fake-d" "1" "compiled" "ok"))
                (package-rows))
  (check-equal! "first run: modules" (rows-with "compiled" "ok") (module-rows))
  (check! "first run: a phase time"
          (number? (string->number
                    (list-ref (car (tsv (string-append out "/modules.tsv"))) 4))))
  (check! "first run: the table"
          (contains? o "packages: 3 compiled, 0 reused, 0 skipped"))
  (check! "first run: the hidden module's .vbi"
          (file-exists? (obj-file "ghc-internal" "GHC.Internal.CString.vbi")))
  (check! "first run: a .so is vfasl" (vfasl-object? (obj-file "fake-d" "Fake.D.so")))
  (check! "first run: stamps" (for-all (lambda (u) (file-exists? (stamp-path obj u)))
                                       '("ghc-internal" "fake-b" "fake-d")))
  (check! "first run: the stamp starts with the key"
          (starts-with? (stamp-of "fake-b") "trunk-build 1\nroot "))
  (check! "first run: plugin none" (contains? (stamp-of "fake-b") "\nplugin none\n"))
  (check! "first run: vcore lines say store"
          (contains? (stamp-of "fake-b") "\nvcore Fake.B store "))
  (check-equal! "first run: no C, so native none"
                '(("ghc-internal" "none" "ok") ("fake-b" "none" "ok")
                  ("fake-d" "none" "ok"))
                (package-natives))
  (check-equal! "first run: no seed" #f (contains? o "seed "))
  (check! "first run: the stamp ends with the output lines"
          (contains? (stamp-of "fake-b") "\noutput Fake.C.vbi "))
  (check! "first run: the compile's output is kept"
          (file-exists? (string-append out "/fake-b.compile.out")))
  (check-equal! "first run: gone-1 is removed" #f
                (file-exists? (string-append obj "/gone-1")))
  (check! "first run: gone-2 stays" (file-directory? (string-append obj "/gone-2")))
  (check! "first run: other stays" (file-directory? (string-append obj "/other")))
  (check! "first run: a plain file stays"
          (file-exists? (string-append obj "/libvhcrts.so"))))

(check-equal! "vhc-run: d through fake-b" "d = 7\n" (run-d))

(let-values ([(st o e) (run-store store)])
  (check-equal! "second run: status 0" 0 st)
  (check-equal! "second run: modules reused" (rows-with "reused" "ok") (module-rows))
  (check! "second run: no compile"
          (not (exists (lambda (u)
                         (file-exists? (string-append out "/" u ".compile.out")))
                       '("ghc-internal" "fake-b" "fake-d")))))

;; A .capi.c stub that the stamp doesn't know (added, changed or
;; gone: the output lines cover the stubs): fake-b is stale, and its
;; compile deletes the stray stub.
(write-file (obj-file "fake-b" "Fake.B.capi.c") "/* stray */\n")

(let-values ([(st o e) (run-store store)])
  (check-equal! "stray stub: status 0" 0 st)
  (check-equal! "stray stub: fake-b and fake-d compile"
                '(("ghc-internal" "reused" "ok") ("fake-b" "compiled" "ok")
                  ("fake-d" "compiled" "ok"))
                (package-actions))
  (check-equal! "stray stub: gone" #f (file-exists? (obj-file "fake-b" "Fake.B.capi.c"))))

;;; Overlays, through a stand-in for tools/overlay-export.sh: the test
;;; has no GHC, so the hook copies the hand-written export of
;;; tests/overlay (README there). HOOK_MODE picks a failure.

(define hook (string-append work "/hook.sh"))
(define hook-args (string-append work "/hook.args"))

(write-file hook
            (string-append
             "# OUTDIR UNIT NAME MODULE SRC DEP-ID...\n"
             "echo \"$*\" > " hook-args "\n"
             "echo \"BOOT_DIR=$BOOT_DIR\" >> " hook-args "\n"
             "case ${HOOK_MODE:-copy} in\n"
             "  fail) echo 'no luck' >&2; exit 1;;\n"
             "  none) exit 0;;\n"
             "  other) mkdir -p \"$1/$2\" &&\n"
             "    cp tests/trunk-build/Fake.D.vcore \"$1/$2/$4.vcore\";;\n"
             "  *) mkdir -p \"$1/$2\" &&\n"
             "    cp tests/overlay/fake-b/$4.vcore \"$1/$2/$4.vcore\";;\n"
             "esac\n"))

(define (overlay-env mode)
  (string-append "VHC_OVERLAY_DIR=tests/overlay VHC_OVERLAY_EXPORT=" hook
                 " HOOK_MODE=" mode))

(define (run-store-env env)
  (trunk-build-env env (string-append store "/core " store "/obj " store "-work")))

(define abs-store (string-append (current-directory) "/" store))

(let-values ([(st o e) (run-store-env (overlay-env "copy"))])
  (check-equal! "overlay: status 0" 0 st)
  (check-equal! "overlay: fake-b and fake-d compile"
                '(("ghc-internal" "reused" "ok") ("fake-b" "compiled" "ok")
                  ("fake-d" "compiled" "ok"))
                (package-actions))
  (check-equal! "overlay: Fake.B comes from the overlay"
                '(("fake-b" "Fake.B" "overlay" "compiled" "ok")
                  ("fake-b" "Fake.C" "store" "compiled" "ok"))
                (source-rows "fake-b"))
  (check-equal! "overlay: the hook's args and BOOT_DIR"
                (string-append abs-store "-work/overlay fake-b fake-b Fake.B"
                               " tests/overlay/fake-b/Fake.B.hs ghc-internal-0.1\n"
                               "BOOT_DIR=" abs-store "\n")
                (slurp hook-args))
  (check! "overlay: the vcore line"
          (contains? (stamp-of "fake-b") "\nvcore Fake.B overlay "))
  (check-equal! "overlay: the plugin counts" #f
                (contains? (stamp-of "fake-b") "\nplugin none\n"))
  (check! "overlay: no plugin line for ghc-internal"
          (contains? (stamp-of "ghc-internal") "\nplugin none\n")))

(check-equal! "vhc-run: d sees the overlay" "d = 42\n" (run-d))

(let-values ([(st o e) (run-store-env (overlay-env "copy"))])
  (check-equal! "overlay again: status 0" 0 st)
  (check-equal! "overlay again: all reused"
                '(("ghc-internal" "reused" "ok") ("fake-b" "reused" "ok")
                  ("fake-d" "reused" "ok"))
                (package-actions)))

(let-values ([(st o e) (run-store-env (overlay-env "fail"))])
  (check-equal! "overlay hook fails: status 1" 1 st)
  (check-equal! "overlay hook fails: fake-b not compiled, fake-d skipped"
                '(("ghc-internal" "reused" "ok") ("fake-b" "skipped" "export")
                  ("fake-d" "skipped" "skipped"))
                (package-actions))
  (check-equal! "overlay hook fails: the rows"
                '(("fake-b" "Fake.B" "overlay" "skipped" "export")
                  ("fake-b" "Fake.C" "store" "skipped" "skipped"))
                (source-rows "fake-b"))
  (check! "overlay hook fails: the note" (contains? e "the hook's status is 1"))
  (check! "overlay hook fails: the hook's output" (contains? e "no luck")))

(let-values ([(st o e) (run-store-env (overlay-env "none"))])
  (check-equal! "overlay hook writes nothing: status 2" 2 st)
  (check-equal! "overlay hook writes nothing: fake-b"
                '("fake-b" "skipped" "error") (cadr (package-actions)))
  (check! "overlay hook writes nothing: the note" (contains? e "the hook wrote no ")))

(let-values ([(st o e) (run-store-env (overlay-env "other"))])
  (check-equal! "overlay of another module: status 2" 2 st)
  (check! "overlay of another module: the note"
          (contains? e "doesn't name unit fake-b and module Fake.B")))

;; The default hook's usage errors (its real run needs GHC and a store).
(define (default-hook env args)
  (run-capture (string-append env " sh tools/overlay-export.sh " args)))

(define (default-hook-usage! label env args text)
  (let-values ([(st o e) (default-hook env args)])
    (check-equal! (string-append "overlay-export.sh: " label ": status 2") 2 st)
    (check! (string-append "overlay-export.sh: " label ": message") (contains? e text))))

(default-hook-usage! "few args" "" "o u n" "usage: ")
(default-hook-usage! "no BOOT_DIR" "VHC_PLUGIN=/p" "o u n M s"
                     "BOOT_DIR must be set and absolute")
(default-hook-usage! "BOOT_DIR relative" "BOOT_DIR=b VHC_PLUGIN=/p" "o u n M s"
                     "BOOT_DIR must be set and absolute")
(default-hook-usage! "VHC_PLUGIN relative" "BOOT_DIR=/b VHC_PLUGIN=p" "o u n M s"
                     "VHC_PLUGIN must be set and absolute")
(default-hook-usage! "no source" "BOOT_DIR=/b VHC_PLUGIN=/p"
                     (string-append work "/o u n M /no/such.hs") "no source: ")

;; Without the overlay: the store's Fake.B again.
(let-values ([(st o e) (run-store store)])
  (check-equal! "overlay gone: status 0" 0 st)
  (check-equal! "overlay gone: fake-b and fake-d compile"
                '(("ghc-internal" "reused" "ok") ("fake-b" "compiled" "ok")
                  ("fake-d" "compiled" "ok"))
                (package-actions))
  (check! "overlay gone: plugin none" (contains? (stamp-of "fake-b") "\nplugin none\n")))

(check-equal! "vhc-run: d back to the store's" "d = 7\n" (run-d))

;; The default hook with a fake GHC that kills itself: its status
;; (137) is passed on, and trunk-build says killed. An OUTDIR it can't
;; make is its own failure: 2.
(define fake-ghc (string-append abs-store "/fake-ghc.sh"))
(define fake-plugin (string-append abs-store "/fake-plugin.so"))
(write-file fake-ghc "#!/bin/sh\nkill -9 $$\n")
(system (string-append "chmod +x " fake-ghc))
(write-file fake-plugin "x")
(system (string-append "mkdir -p " store "/dist/fake-b/build"))

(define (fake-hook-env)
  (string-append "BOOT_DIR=" abs-store " VHC_PLUGIN=" fake-plugin " GHC=" fake-ghc))

(let-values ([(st o e)
              (default-hook (fake-hook-env)
                            (string-append work "/hook-out fake-b fake-b Fake.B"
                                           " tests/overlay/fake-b/Fake.B.hs"))])
  (check-equal! "overlay-export.sh: GHC killed: its status" 137 st))

(write-file (string-append work "/plain") "")
(let-values ([(st o e)
              (default-hook (fake-hook-env)
                            (string-append work "/plain/out fake-b fake-b Fake.B"
                                           " tests/overlay/fake-b/Fake.B.hs"))])
  (check-equal! "overlay-export.sh: an OUTDIR it can't make: status 2" 2 st))

(let-values ([(st o e)
              (run-store-env (string-append "VHC_OVERLAY_DIR=tests/overlay "
                                            "VHC_PLUGIN=" fake-plugin " GHC=" fake-ghc))])
  (check-equal! "default hook, GHC killed: status 2" 2 st)
  (check-equal! "default hook, GHC killed: fake-b"
                '("fake-b" "skipped" "killed") (cadr (package-actions))))

;; An overlay replaces a module the store has as .error (a failed
;; export): its .vcore is compiled, with no export row. fake-b gets two
;; deps here, so the hook gets two ids.
(rename-file (string-append core "/fake-b/Fake.B.vcore")
             (string-append core "/fake-b/Fake.B.error"))
(write-file (string-append store "/db/fake-b.conf")
            (conf "fake-b" "fake-b" "Fake.B Fake.C" "ghc-internal-0.1 rts-1.0"))

(let-values ([(st o e) (run-store-env (overlay-env "copy"))])
  (check-equal! "overlay of a .error: status 0" 0 st)
  (check-equal! "overlay of a .error: the rows"
                '(("fake-b" "Fake.B" "overlay" "compiled" "ok")
                  ("fake-b" "Fake.C" "store" "compiled" "ok"))
                (source-rows "fake-b"))
  (check-equal! "overlay of a .error: no error line" #f
                (contains? (stamp-of "fake-b") "\nerror "))
  (check! "overlay of a .error: two dep ids"
          (contains? (slurp hook-args) "Fake.B.hs ghc-internal-0.1 rts-1.0\n")))

;; trunk-check reads these stamps as current: overlays, a .error.
(putenv "VHC_OVERLAY_DIR" "tests/overlay")
(check-equal! "trunk-check: the stamps with an overlay of a .error are current" #f
              (stamp-problem core obj out))
(let-values ([(libs problem) (native-libs core obj out)])
  (check-equal! "trunk-check: no C, no library" '(() #f) (list libs problem)))
(putenv "VHC_OVERLAY_DIR" "")

(check-equal! "vhc-run: d through the overlay of a .error" "d = 42\n" (run-d))

(rename-file (string-append core "/fake-b/Fake.B.error")
             (string-append core "/fake-b/Fake.B.vcore"))
(write-file (string-append store "/db/fake-b.conf")
            (conf "fake-b" "fake-b" "Fake.B Fake.C" "ghc-internal-0.1"))

(let-values ([(st o e) (run-store store)])
  (check-equal! "store's Fake.B back: fake-b compiles"
                '("fake-b" "compiled" "ok") (cadr (package-actions))))

(check-equal! "trunk-check: the stamps are current" #f (stamp-problem core obj out))

;; ghc-internal compiles again (an object's mtime changes) and gets a
;; new stamp, as trunk-build writes it. Its dependents are now stale.
(let* ([dir (string-append core "/ghc-internal")]
       [mods (names-with-ext dir ".vcore")]
       [ki (package-key-input out (current-key-common out) obj
                              (map (lambda (m)
                                     (list m "store" (string-append dir "/" m ".vcore")))
                                   mods)
                              '() '() #f)])
  (system (string-append "touch -d '2000-01-01' "
                         (obj-file "ghc-internal" "GHC.Internal.Types.so")))
  (write-file (stamp-path obj "ghc-internal")
              (string-append (key-text ki) (output-lines obj "ghc-internal" mods))))
(check! "trunk-check: a dep's new stamp makes its dependent stale"
        (contains? (or (stamp-problem core obj out) "")
                   "fake-b/trunk-build.stamp is stale"))
(let-values ([(st o e) (run-store store)])
  (check-equal! "dep stamp: ghc-internal reused, fake-b compiles"
                '(("ghc-internal" "reused" "ok") ("fake-b" "compiled" "ok")
                  ("fake-d" "compiled" "ok"))
                (package-actions)))


;; Bad overlay dirs: exit 2 before any work (the work dir stays).
(define (overlay-problem! label env text)
  (write-file (string-append out "/mark") "")
  (let-values ([(st o e) (run-store-env env)])
    (check-equal! (string-append label ": status 2") 2 st)
    (check! (string-append label ": message") (contains? e text))
    (check! (string-append label ": no work done")
            (file-exists? (string-append out "/mark")))))

(define (overlay-dir! name files)
  (let ([dir (string-append work "/" name)])
    (system (string-append "rm -rf " dir))
    (for-each (lambda (f)
                (system (string-append "mkdir -p "
                                       (path-parent (string-append dir "/" f))))
                (write-file (string-append dir "/" f) "module X where\n"))
              files)
    dir))

(overlay-problem! "overlay dir missing"
                  (string-append "VHC_OVERLAY_DIR=" work "/no-such-dir")
                  "is not a dir")
(overlay-problem! "overlay of an unknown package"
                  (string-append "VHC_OVERLAY_DIR=" (overlay-dir! "ov1" '("nope/X.hs")))
                  "no package named nope in the db")
(overlay-problem! "overlay of a package with no modules"
                  (string-append "VHC_OVERLAY_DIR=" (overlay-dir! "ov2" '("rts/X.hs")))
                  "package rts has no modules")
(overlay-problem! "overlay of a module not in the store"
                  (string-append "VHC_OVERLAY_DIR="
                                 (overlay-dir! "ov3" '("fake-b/Fake.X.hs")))
                  "Fake.X.hs: the store has no Fake.X.vcore or Fake.X.error in ")
(overlay-problem! "overlay with no hook"
                  (string-append "VHC_OVERLAY_DIR=tests/overlay VHC_OVERLAY_EXPORT="
                                 work "/no-hook.sh")
                  "no overlay hook ")
;; A dir with no .hs, and files that are not .hs, are left alone.
(define ov4 (overlay-dir! "ov4" '("nope/README" "fake-b/ghc-options")))

(let-values ([(st o e) (run-store-env (string-append "VHC_OVERLAY_DIR=" ov4))])
  (check-equal! "overlay dir with no .hs: status 0" 0 st)
  (check-equal! "overlay dir with no .hs: all reused"
                '(("ghc-internal" "reused" "ok") ("fake-b" "reused" "ok")
                  ("fake-d" "reused" "ok"))
                (package-actions)))

;; A dep's .vcore changes (the overlay's Fake.B, answer 42; the same
;; modules): fake-b and fake-d compile again.
(copy! "tests/overlay/fake-b/Fake.B.vcore" (string-append core "/fake-b/Fake.B.vcore"))

(let-values ([(st o e) (run-store store)])
  (check-equal! "content change: status 0" 0 st)
  (check-equal! "content change: fake-b and fake-d compile"
                '(("ghc-internal" "reused" "ok") ("fake-b" "compiled" "ok")
                  ("fake-d" "compiled" "ok"))
                (package-actions)))

(check-equal! "vhc-run: d sees the new Fake.B" "d = 42\n" (run-d))

;; An output rewritten by something else (another mtime): fake-b is
;; stale, and so is fake-d (fake-b's stamp changed).
(system (string-append "touch -d @1000000000 " (obj-file "fake-b" "Fake.C.so")))

(let-values ([(st o e) (run-store store)])
  (check-equal! "output changed: status 0" 0 st)
  (check-equal! "output changed: fake-b and fake-d compile"
                '(("ghc-internal" "reused" "ok") ("fake-b" "compiled" "ok")
                  ("fake-d" "compiled" "ok"))
                (package-actions)))

;; A store module goes (and leaves the conf): ghc-internal compiles again; its old CString
;; files and run-check's stamp go. Every dependent compiles, and
;; fake-b's stray .vbi goes.
;; The line of text that starts with prefix, or "".
(define (line-with text prefix)
  (let ([l (find (lambda (l) (starts-with? l prefix)) (split-lines text))])
    (or l "")))

(define fake-b-dep (line-with (stamp-of "fake-b") "dep ghc-internal "))
(delete-file (string-append core "/ghc-internal/GHC.Internal.CString.vcore"))
(write-file (string-append store "/db/ghc-internal-0.1.conf") (ghc-internal-conf ""))
(write-file (obj-file "fake-b" "Gone.vbi") "x")
(write-file (obj-file "ghc-internal" "run-check.stamp") "old\n")

(let-values ([(st o e) (run-store store)])
  (check-equal! "dep chain: status 0" 0 st)
  (check-equal! "dep chain: all compile"
                '(("ghc-internal" "ghc-internal-0.1" "2" "compiled" "ok")
                  ("fake-b" "fake-b" "2" "compiled" "ok")
                  ("fake-d" "fake-d" "1" "compiled" "ok"))
                (package-rows))
  (check-equal! "dep chain: the old CString .vbi is gone" #f
                (file-exists? (obj-file "ghc-internal" "GHC.Internal.CString.vbi")))
  (check-equal! "dep chain: the old CString .so is gone" #f
                (file-exists? (obj-file "ghc-internal" "GHC.Internal.CString.so")))
  (check-equal! "dep chain: run-check's stamp is gone" #f
                (file-exists? (obj-file "ghc-internal" "run-check.stamp")))
  (check-equal! "dep chain: the stray is gone" #f
                (file-exists? (obj-file "fake-b" "Gone.vbi")))
  (check! "dep chain: fake-b's dep line changed"
          (not (string=? fake-b-dep (line-with (stamp-of "fake-b") "dep ghc-internal "))))
  (check! "dep chain: fake-b has a dep line" (not (string=? fake-b-dep ""))))

;; A failed package: Fake.C has a reader diag and the store has
;; Fake.E.error. fake-d needs fake-b, so it is skipped.
(write-file (string-append core "/fake-b/Fake.C.vcore") "(vhc-core 2)\n")
(write-file (string-append core "/fake-b/Fake.E.error") "export failed\n")

(let-values ([(st o e) (run-store store)])
  (check-equal! "failed: status 1" 1 st)
  (check-equal! "failed: packages"
                '(("ghc-internal" "ghc-internal-0.1" "2" "reused" "ok")
                  ("fake-b" "fake-b" "3" "compiled" "compile")
                  ("fake-d" "fake-d" "1" "skipped" "skipped"))
                (package-rows))
  (check-equal! "failed: modules"
                '(("ghc-internal" "GHC.Internal.Tuple" "reused" "ok")
                  ("ghc-internal" "GHC.Internal.Types" "reused" "ok")
                  ("fake-b" "Fake.B" "compiled" "ok")
                  ("fake-b" "Fake.C" "compiled" "compile")
                  ("fake-b" "Fake.E" "compiled" "export")
                  ("fake-d" "Fake.D" "skipped" "skipped"))
                (module-rows))
  (check-equal! "failed: no stamp" #f (file-exists? (stamp-path obj "fake-b")))
  (check-equal! "failed: Fake.C's old .vbi is gone" #f
                (file-exists? (obj-file "fake-b" "Fake.C.vbi")))
  (check-equal! "failed: Fake.C's old .so is gone" #f
                (file-exists? (obj-file "fake-b" "Fake.C.so")))
  (check! "failed: the note" (contains? e "fake-b: vhc-backend compile status 1"))
  (check! "failed: the backend's message" (contains? e "Fake.C.vcore"))
  (check! "failed: the skip note" (contains? e "fake-d: skipped: a dep is not ok")))

;; Only the .error: fake-b compiles, the package says export, fake-d is
;; still skipped, status 1.
(copy! "tests/trunk-build/Fake.C.vcore" (string-append core "/fake-b/Fake.C.vcore"))

(let-values ([(st o e) (run-store store)])
  (check-equal! "export: status 1" 1 st)
  (check-equal! "export: packages"
                '(("ghc-internal" "reused" "ok") ("fake-b" "compiled" "export")
                  ("fake-d" "skipped" "skipped"))
                (package-actions))
  (check! "export: the stamp is written" (file-exists? (stamp-path obj "fake-b")))
  ;; trunk-check says why: trunk-build can't make fake-b ok.
  (check-equal! "export: trunk-check's message"
                (string-append "fake-b has export errors (" core "/fake-b/Fake.E.error):"
                               " fix the export or add an overlay")
                (stamp-problem core obj out)))

;; fake-b recovers: the skipped fake-d is built.
(delete-file (string-append core "/fake-b/Fake.E.error"))

(let-values ([(st o e) (run-store store)])
  (check-equal! "recovered: status 0" 0 st)
  (check-equal! "recovered: packages"
                '(("ghc-internal" "reused" "ok") ("fake-b" "compiled" "ok")
                  ("fake-d" "compiled" "ok"))
                (package-actions)))

;; The conf lists a module with no file: an export row and a note;
;; fake-b is not ok, so fake-d is skipped. (GHC.Internal.Prim, in
;; ghc-internal's conf from the start, is virtual: no row.)
(write-file (string-append store "/db/fake-b.conf")
            (conf "fake-b" "fake-b" "Fake.B Fake.C Fake.M" "ghc-internal-0.1"))

(let-values ([(st o e) (run-store store)])
  (check-equal! "conf module with no file: status 1" 1 st)
  (check-equal! "conf module with no file: packages"
                '(("ghc-internal" "reused" "ok") ("fake-b" "reused" "export")
                  ("fake-d" "skipped" "skipped"))
                (package-actions))
  (check-equal! "conf module with no file: fake-b's rows"
                '(("fake-b" "Fake.B" "reused" "ok") ("fake-b" "Fake.C" "reused" "ok")
                  ("fake-b" "Fake.M" "reused" "export"))
                (filter (lambda (r) (string=? (car r) "fake-b")) (module-rows)))
  (check-equal! "conf module with no file: no row for the virtual module" #f
                (exists (lambda (r) (string=? (cadr r) "GHC.Internal.Prim"))
                        (module-rows)))
  (check! "conf module with no file: the note"
          (contains? e (string-append "fake-b: Fake.M is in the conf, but the store"
                                      " has no .vcore or .error"))))

(write-file (string-append store "/db/fake-b.conf")
            (conf "fake-b" "fake-b" "Fake.B Fake.C" "ghc-internal-0.1"))

(let-values ([(st o e) (run-store store)])
  (check-equal! "conf fixed: status 0" 0 st))

;; A .vcore whose header names another unit (fake-z's dir holds a copy
;; of Fake.D): vhc-backend exits 0, but fake-z has no .so or .vbi of
;; its own, so it is not ok and gets no stamp.
(write-file (string-append store "/db/fake-z.conf")
            (conf "fake-z" "fake-z" "Fake.D" "fake-b"))
(system (string-append "mkdir -p " core "/fake-z"))
(copy! "tests/trunk-build/Fake.D.vcore" (string-append core "/fake-z/Fake.D.vcore"))

(let-values ([(st o e) (run-store store)])
  (check-equal! "other unit: status 1" 1 st)
  (check-equal! "other unit: fake-z's row"
                '("fake-z" "compiled" "compile")
                (list-ref (package-actions) 3))
  (check-equal! "other unit: no stamp" #f (file-exists? (stamp-path obj "fake-z")))
  (check! "other unit: the note"
          (contains? e "fake-z: vhc-backend compile status 0, but")))

(delete-file (string-append store "/db/fake-z.conf"))

;; vhc-backend status 2 (a file with no externals section): status 2.
(write-file (string-append core "/fake-b/Fake.C.vcore")
            "(vhc-core 2)\n(header \"fake-b\" \"Fake.C\" (flags 1 () ()) () () #f)\n")

(let-values ([(st o e) (run-store store)])
  (check-equal! "backend status 2: status 2" 2 st)
  (check-equal! "backend status 2: fake-b's row"
                '("fake-b" "fake-b" "2" "compiled" "error")
                (cadr (package-rows))))

;;; The C libraries, when cc is on PATH. fake-d gets a cbits/ file
;;; that includes a header from ghc-internal's include dir (a dep's
;;; -I). The rts include dir is a fake one with an empty ghcversion.h.

(copy! "tests/trunk-build/Fake.C.vcore" (string-append core "/fake-b/Fake.C.vcore"))

(define (on-path? cmd)
  (zero? (system (string-append "command -v " cmd " >/dev/null 2>&1"))))

(define (write-file-mkdir! path text)
  (system (string-append "mkdir -p " (sh-quote (path-parent path))))
  (write-file path text))

(define rts-inc (string-append abs-store "/rts-include"))
(define gi-inc (string-append abs-store "/pkg/ghc-internal/include"))
(define answer-c (string-append store "/pkg/fake-d/cbits/answer.c"))

(define (answer-h! n)
  (write-file-mkdir! (string-append gi-inc "/fake-answer.h")
                     (string-append "#define FAKE_ANSWER " n "\n")))

(when (on-path? "cc")
  (write-file-mkdir! (string-append rts-inc "/ghcversion.h") "")
  (answer-h! "42")
  (write-file-mkdir! answer-c
                     (string-append "#include \"fake-answer.h\"\n"
                                    "int fake_answer(void) { return FAKE_ANSWER; }\n"))
  (write-file (string-append store "/db/rts-1.0.conf")
              (string-append "name: rts\nid: rts-1.0\ninclude-dirs: " rts-inc "\n"))
  (write-file (string-append store "/db/ghc-internal-0.1.conf")
              (string-append (ghc-internal-conf "") "include-dirs: " gi-inc "\n"))

  (let-values ([(st o e) (run-store store)])
    (check-equal! "C: status 0" 0 st)
    (check-equal! "C: fake-d's library is built"
                  '(("ghc-internal" "none" "ok") ("fake-b" "none" "ok")
                    ("fake-d" "built" "ok"))
                  (package-natives))
    (check! "C: the seed is built" (contains? o "/libvhcrts.so: built"))
    (check! "C: the seed's stamp" (file-exists? (string-append obj "/libvhcrts.stamp")))
    (check! "C: the library" (file-exists? (obj-file "fake-d" "libvhc-fake-d.so")))
    (let ([s (slurp (obj-file "fake-d" "libvhc-fake-d.stamp"))])
      (check! "C: the stamp has the dep's -I"
              (contains? s (string-append "\ninclude " gi-inc "\n")))
      (check! "C: the stamp has the rts dir"
              (contains? s (string-append "\nrts-include " rts-inc "\n")))
      (check! "C: the stamp has the C file" (contains? s "/pkg/fake-d/cbits/answer.c\n"))
      (check! "C: the stamp has the header" (contains? s "/fake-answer.h\n"))
      (check! "C: the stamp ends with the output line"
              (contains? s "\noutput libvhc-fake-d.so "))))

  (let-values ([(st o e) (run-store store)])
    (check-equal! "C again: status 0" 0 st)
    (check-equal! "C again: reused"
                  '(("ghc-internal" "none" "ok") ("fake-b" "none" "ok")
                    ("fake-d" "reused" "ok"))
                  (package-natives))
    (check! "C again: the seed is reused" (contains? o "/libvhcrts.so: reused"))
    ;; trunk-check reads the library and the seed as current.
    (let-values ([(libs problem) (native-libs core obj out)])
      (check-equal! "trunk-check: fake-d's library"
                    (list (list (string-append (current-directory) "/"
                                               (obj-file "fake-d" "libvhc-fake-d.so")))
                          #f)
                    (list libs problem)))
    (check-equal! "trunk-check: the stamps with C are current" #f
                  (stamp-problem core obj out)))

  ;; A dep's header changes: only the library is built again.
  (answer-h! "43")
  (let-values ([(st o e) (run-store store)])
    (check-equal! "C header: status 0" 0 st)
    (check-equal! "C header: fake-d reused, its library built"
                  '("fake-d" "reused" "ok") (list-ref (package-actions) 2))
    (check-equal! "C header: native built" '("fake-d" "built" "ok")
                  (list-ref (package-natives) 2)))

  ;; cc fails: status 1, no library, fake-d native.
  (write-file-mkdir! answer-c "int broken(void) { return }\n")
  (let-values ([(st o e) (run-store store)])
    (check-equal! "C fails: status 1" 1 st)
    (check-equal! "C fails: fake-d" '("fake-d" "failed" "native")
                  (list-ref (package-natives) 2))
    (check-equal! "C fails: no library" #f
                  (file-exists? (obj-file "fake-d" "libvhc-fake-d.so")))
    (check! "C fails: the note" (contains? e "fake-d: native-lib.sh failed")))

  ;; No C any more: the library and its stamp go.
  (system (string-append "rm -rf " store "/pkg/fake-d"))
  (let-values ([(st o e) (run-store store)])
    (check-equal! "C gone: status 0" 0 st)
    (check-equal! "C gone: native none" '("fake-d" "none" "ok")
                  (list-ref (package-natives) 2))
    (check-equal! "C gone: no stamp" #f
                  (file-exists? (obj-file "fake-d" "libvhc-fake-d.stamp")))))

;;; More C, when cc is on PATH: a cbits dir with only a skipped file
;;; (native-lib.sh's own list decides), a capi-only package (base's
;;; shape: stubs, no --pkg), stubs and the stamp, a failed compile that
;;; removes the library, and a new seed that rebuilds the libraries.

(define fake-e-vcore (string-append core "/fake-e/Fake.E.vcore"))

;; Fake.E: tests/codegen/capisys.vcore as a module of fake-e.
(define (write-fake-e!)
  (system (string-append
           "mkdir -p " core "/fake-e && sed"
           " -e 's/(e \"main\" \"Capisys\"/(e \"fake-e\" \"Fake.E\"/g'"
           " -e 's/(header \"main\" \"Capisys\" (flags 1 () ())"
           " ((dep \"ghc-internal\" \"GHC.Internal.Base\"))/"
           "(header \"fake-e\" \"Fake.E\" (flags 1 () ()) ()/'"
           " tests/codegen/capisys.vcore > " fake-e-vcore)))

;; The (unit action native status) of unit's package row.
(define (package-of unit)
  (let ([r (find (lambda (r) (string=? (car r) unit))
                 (tsv (string-append out "/packages.tsv")))])
    (and r (list (list-ref r 0) (list-ref r 3) (list-ref r 7) (list-ref r 8)))))

(when (on-path? "cc")
  (write-file-mkdir! (string-append store "/pkg/fake-d/cbits/Win32Utils.c")
                     "#error not compiled\n")
  (write-fake-e!)
  (write-file (string-append store "/db/fake-e.conf")
              (conf "fake-e" "fake-e" "Fake.E" "ghc-internal-0.1"))

  (let-values ([(st o e) (run-store store)])
    (check-equal! "capi: status 0" 0 st)
    (check-equal! "capi: a skipped cbits file is no C"
                  '("fake-d" "reused" "none" "ok") (package-of "fake-d"))
    (check-equal! "capi: fake-e's library is built"
                  '("fake-e" "compiled" "built" "ok") (package-of "fake-e"))
    (check! "capi: the stub" (file-exists? (obj-file "fake-e" "Fake.E.capi.c")))
    (check! "capi: the library" (file-exists? (obj-file "fake-e" "libvhc-fake-e.so")))
    (let ([s (slurp (obj-file "fake-e" "libvhc-fake-e.stamp"))])
      (check! "capi: no --pkg" (contains? s "\npkg none\n"))
      (check! "capi: the stub's line" (contains? s "\ncapi "))
      (check! "capi: the dep's -I"
              (contains? s (string-append "\ninclude " gi-inc "\n"))))
    (check! "capi: the package stamp has the stub"
            (contains? (stamp-of "fake-e") "\noutput Fake.E.capi.c ")))

  (let-values ([(st o e) (run-store store)])
    (check-equal! "capi again: reused" '("fake-e" "reused" "reused" "ok")
                  (package-of "fake-e")))

  ;; A stub changed by hand: the package compiles again and writes the
  ;; same stub, so the library is reused.
  (call-with-output-file (obj-file "fake-e" "Fake.E.capi.c")
    (lambda (p) (put-string p "/* changed */\n"))
    'append)
  (let-values ([(st o e) (run-store store)])
    (check-equal! "stub changed: compiled, library reused"
                  '("fake-e" "compiled" "reused" "ok") (package-of "fake-e")))

  ;; A stub gone: the same.
  (delete-file (obj-file "fake-e" "Fake.E.capi.c"))
  (let-values ([(st o e) (run-store store)])
    (check-equal! "stub gone: compiled, library reused"
                  '("fake-e" "compiled" "reused" "ok") (package-of "fake-e"))
    (check! "stub gone: back" (file-exists? (obj-file "fake-e" "Fake.E.capi.c"))))

  ;; A failed compile: the old library goes with the old stubs.
  (write-file fake-e-vcore "(vhc-core 2)\n")
  (let-values ([(st o e) (run-store store)])
    (check-equal! "failed compile: status 1" 1 st)
    (check-equal! "failed compile: the library is removed"
                  '("fake-e" "compiled" "removed" "compile") (package-of "fake-e"))
    (check-equal! "failed compile: no library" #f
                  (file-exists? (obj-file "fake-e" "libvhc-fake-e.so")))
    (check-equal! "failed compile: no library stamp" #f
                  (file-exists? (obj-file "fake-e" "libvhc-fake-e.stamp"))))

  (let-values ([(st o e) (run-store store)])
    (check-equal! "failed again: nothing to remove"
                  '("fake-e" "compiled" "skipped" "compile") (package-of "fake-e")))

  (write-fake-e!)
  (let-values ([(st o e) (run-store store)])
    (check-equal! "recovered: built" '("fake-e" "compiled" "built" "ok")
                  (package-of "fake-e")))

  ;; A new seed (other bytes, from a flag that is not in any key):
  ;; fake-e's library is built again. CC is the same wrapper in both
  ;; runs, so only the seed's sha changes.
  (let ([wrap (string-append abs-store "/cc-wrap.sh")])
    (write-file wrap "#!/bin/sh\nexec cc ${WRAP_FLAG:-} \"$@\"\n")
    (system (string-append "chmod +x " wrap))
    (let-values ([(st o e) (run-store-env (string-append "CC=" wrap))])
      (check-equal! "wrapped cc: status 0" 0 st)
      (check! "wrapped cc: the seed is built" (contains? o "/libvhcrts.so: built")))
    (delete-file (string-append obj "/libvhcrts.so"))
    (let-values ([(st o e) (run-store-env (string-append "CC=" wrap " WRAP_FLAG=-g"))])
      (check-equal! "new seed: status 0" 0 st)
      (check! "new seed: the seed is built" (contains? o "/libvhcrts.so: built"))
      (check-equal! "new seed: fake-e's library is built"
                    '("fake-e" "reused" "built" "ok") (package-of "fake-e")))))
