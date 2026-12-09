;;; tools/trunk-build.ss and (tests trunk): the conf parser, the
;;; order, unit dirs, hashes and the key; then the tool on a fake store
;;; (hand-written Core, no C): the problems before any work, a first
;;; build, a reuse, the dep chain, old outputs and strays, a failed
;;; package and its dependents, the stamp's output lines, the guards
;;; on WORK-DIR and unit names. make trunk-build runs the real thing
;;; (D249).
(import (chezscheme) (tests harness) (tests unit-util) (tests trunk)
        (only (tests run-hs) sh-quote))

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
                            '(("A" . "h1")) '(("E" . "h2")))))

(check-equal! "key-text"
              (string-append "trunk-build 1\nroot /r\nruntime 00ff\n"
                             "backend s1 build/x.so\nplugin none\ndep u d1\n"
                             "vcore A store h1\nerror E h2\n")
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

(let-values ([(st o e) (trunk-build (string-append work "/none " work "/o " work "/w"))])
  (check-equal! "no store: status 2" 2 st)
  (check! "no store: message" (contains? e "no boot store: "))
  (check-equal! "no store: no work dir" #f (file-exists? (string-append work "/w"))))

;; A store with only the given confs (name . text) and unit dirs.
(define (fake-store! dir confs units)
  (system (string-append "rm -rf " dir " && mkdir -p " dir "/db " dir "/core"))
  (for-each (lambda (c) (write-file (string-append dir "/db/" (car c)) (cdr c))) confs)
  (for-each (lambda (u) (system (string-append "mkdir -p " dir "/core/" u))) units))

;; Runs the tool on the store in dir, with obj and work under it.
(define (run-store dir)
  (trunk-build (string-append dir "/core " dir "/obj " dir "/work")))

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
  (check-equal! "unknown dep: no work dir" #f (file-exists? (string-append bad "/work"))))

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
                               (string-append bad "/core " bad "/obj " bad "/work"))])
  (check-equal! "bad timeout: status 2" 2 st)
  (check! "bad timeout: message" (contains? e "TRUNK_COMPILE_TIMEOUT")))

(fake-store! bad '(("a.conf" . "name: a\nid: .\nexposed-modules: M\n")) '("a"))
(let-values ([(st o e) (run-store bad)])
  (check-equal! "unit name .: status 2" 2 st)
  (check! "unit name .: message"
          (contains? e "the id or name can't be a unit dir: ., a")))

;; A WORK-DIR that would wipe the store or the objects.
(fake-store! bad '(("a.conf" . "name: a\nid: a\nexposed-modules: M\n")) '("a"))
(for-each
 (lambda (w label)
   (let-values ([(st o e) (trunk-build (string-append bad "/core " bad "/obj " w))])
     (check-equal! (string-append "WORK-DIR " label ": status 2") 2 st)
     (check! (string-append "WORK-DIR " label ": message")
             (contains? e "it would be wiped"))))
 (list (string-append bad "/core") bad (string-append bad "/obj") work
       (string-append bad "/core/../obj/."))
 '("is CORE-DIR" "is the store" "is OBJ-DIR" "holds the store"
   "is OBJ-DIR, spelled oddly"))
(check! "WORK-DIR: the store is still there"
        (file-exists? (string-append bad "/db/a.conf")))


;;; A fake store: rts (no modules), ghc-internal (id ghc-internal-0.1,
;;; unit dir by name; CString hidden), fake-b (Fake.B, Fake.C) and
;;; fake-d (Fake.D, needs fake-b). fake-b.conf sorts first: the order
;;; is not the files'.

(define store (string-append work "/store"))
(define core (string-append store "/core"))
(define obj (string-append store "/obj"))
(define out (string-append store "/work"))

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
                         (list-ref r 7)))
       (tsv (string-append out "/packages.tsv"))))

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
  (check! "first run: stamps" (for-all (lambda (u) (file-exists? (stamp-path obj u)))
                                       '("ghc-internal" "fake-b" "fake-d")))
  (check! "first run: the stamp starts with the key"
          (starts-with? (stamp-of "fake-b") "trunk-build 1\nroot "))
  (check! "first run: plugin none" (contains? (stamp-of "fake-b") "\nplugin none\n"))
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
  (check! "export: the stamp is written" (file-exists? (stamp-path obj "fake-b"))))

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
