;;; The programs of tests/run/main, the GHC side only: their files are
;;; well formed, the README names each one, and each exports at each
;;; level with the installed GHC and the plugin (no boot store). Three
;;; shapes in the Core: derived Eq on a sum with fields calls patError
;;; (spec §14 item 29), at -O1 rules give build (item 30), and in
;;; Heads a case-headed app is an arg of another (D255). Then an export
;;; into a path with a space; trunk-units, stamp-problem and
;;; native-libs on a fake store; and tools/trunk-check.ss exits 2 on a
;;; problem before any work.
(import (chezscheme) (tests harness) (tests unit-util)
        (only (tests core-util) read-bytes)
        (only (vhc core read) read-core-file)
        (only (vhc backend imports) name-text)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types core_file) cf:)
        (only (tests trunk) current-key-common package-key-input make-key-input
              key-input-root key-input-runtime key-input-backend key-input-deps
              key-input-errors key-text stamp-path output-lines file-output-lines
              seed-key library-key c-compiler)
        (tests run-main))

(define work "build/test-run-main")

(system (string-append "rm -rf " work " && mkdir -p " work))

;;; parse-exit and parse-args

(check-equal! "exit: 3" 3 (parse-exit "3\n"))
(check-equal! "exit: no newline" 0 (parse-exit "0"))
(check-equal! "exit: 255" 255 (parse-exit "255\n"))
(check-equal! "exit: 256" #f (parse-exit "256\n"))
(check-equal! "exit: empty" #f (parse-exit ""))
(check-equal! "exit: sign" #f (parse-exit "-1\n"))
(check-equal! "exit: space" #f (parse-exit " 1\n"))
(check-equal! "args: none" '() (parse-args (bytevector)))
(check-equal! "args: lines" '("a" "b c" "" "é")
              (parse-args (string->utf8 "a\nb c\n\né\n")))
(check-equal! "args: no last newline" #f (parse-args (string->utf8 "a\nb")))
(check-equal! "args: not UTF-8" #f (parse-args (bytevector 97 255 10)))
(check-equal! "args: NUL" #f (parse-args (bytevector 97 0 10)))

;;; The set of programs

(define programs (main-programs))

(check! "at least 20 programs" (>= (length programs) 20))
(check-equal! "no problem with the files" '() (program-problems))
(check! "Show and Lists are programs"
        (and (member "Show" programs) (member "Lists" programs) #t))

;; The words of a README table row's last cell (the Program column),
;; split on commas and spaces. The header row gives "Program" and the
;; --- row "---": neither is a program.
(define (row-programs row)
  (let ([cells (filter (lambda (c) (not (string=? (trim c) "")))
                       (split-on #\| row))])
    (if (null? cells)
        '()
        (let ([last (car (last-pair cells))])
          (filter (lambda (w) (not (string=? w "")))
                  (apply append (map (lambda (c) (split-on #\space c))
                                     (split-on #\, last))))))))

;; s split at each c.
(define (split-on c s)
  (let loop ([cs (string->list s)] [cur '()] [acc '()])
    (cond
      [(null? cs) (reverse (cons (list->string (reverse cur)) acc))]
      [(char=? (car cs) c) (loop (cdr cs) '() (cons (list->string (reverse cur)) acc))]
      [else (loop (cdr cs) (cons (car cs) cur) acc)])))

;; s without spaces at either end.
(define (trim s)
  (let loop ([i 0] [j (string-length s)])
    (cond
      [(and (< i j) (char=? (string-ref s i) #\space)) (loop (+ i 1) j)]
      [(and (< i j) (char=? (string-ref s (- j 1)) #\space)) (loop i (- j 1))]
      [else (substring s i j)])))

;; The programs no row of the README's table names.
(define (readme-missing text)
  (let* ([rows (filter (lambda (l) (starts-with? l "|")) (split-lines text))]
         [named (apply append (map row-programs rows))])
    (filter (lambda (p) (not (member p named))) programs)))

(check-equal! "row: last cell" '("ST") (row-programs "| `runST`, ST and IORef | ST |"))
(check-equal! "row: two programs" '("Arith" "Lists")
              (row-programs "| x | Arith, Lists |"))
(check-equal! "row: header" '("Program") (row-programs "| Feature | Program |"))
(check-equal! "readme: named only in a feature cell" '("Hello")
              (filter (lambda (p) (string=? p "Hello"))
                      (readme-missing "| `putStrLn` like Hello | Args |\n")))

(let ([readme (string-append main-dir "/README.md")])
  (check! "README is there" (file-exists? readme))
  (when (file-exists? readme)
    (let ([text (slurp readme)])
      (check-equal! "README's table names every program" '() (readme-missing text))
      ;; Without the Integer row, Integer is missing.
      (check-equal! "README check sees a missing row" '("Integer")
                    (readme-missing
                     (apply string-append
                            (map (lambda (l) (string-append l "\n"))
                                 (filter (lambda (l) (not (ends-with? l "| Integer |")))
                                         (split-lines text)))))))))

;;; Each program, at each level

;; The unit and module of the .vcore at path, as a pair, or #f if
;; it doesn't read.
(define (vcore-unit-module path)
  (let-values ([(v diags) (read-core-file path)])
    (and v
         (let ([h (cf:vcore-header v)])
           (cons (core:header-unit h) (core:header-module h))))))

;; The names the .vcore at path refers to (its extids), as
;; unit:Module.occ.
(define (extid-names path)
  (let-values ([(v diags) (read-core-file path)])
    (if v
        (map (lambda (x) (name-text (core:extid-name x))) (cf:vcore-extids v))
        '())))

;; The modules p must export: Main, and the .hs files of its dir.
(define (wanted-modules p)
  (let ([own (string-append main-dir "/" p)])
    (list-sort string<?
               (cons "Main"
                     (if (file-directory? own)
                         (map path-root
                              (filter (lambda (f) (string=? (path-extension f) "hs"))
                                      (directory-list own)))
                         '())))))

(define pat-error-name "ghc-internal:GHC.Internal.Control.Exception.Base.patError")

(define build-name "ghc-internal:GHC.Internal.Base.build")

;; Is e an app whose head (through apps) is a case?
(define (case-headed? e)
  (and (core:app? e)
       (let ([fn (core:app-fn e)])
         (or (core:case? fn) (case-headed? fn)))))

;; The args of the app e, through apps.
(define (spine-args e)
  (if (core:app? e)
      (append (spine-args (core:app-fn e)) (core:app-args e))
      '()))

;; Is e Heads' shape (D255): a case-headed app with a case-headed app
;; among its args? The inner app is then in an unknown slot.
(define (heads-shape? e)
  (and (case-headed? e) (exists case-headed? (spine-args e))))

;; Does e have Heads' shape somewhere?
(define (has-heads-shape? e)
  (cond
    [(core:app? e)
     (or (heads-shape? e)
         (has-heads-shape? (core:app-fn e))
         (exists has-heads-shape? (core:app-args e)))]
    [(core:lam? e) (has-heads-shape? (core:lam-body e))]
    [(core:let? e)
     (or (exists has-heads-shape? (bind-rhss (core:let-bind e)))
         (has-heads-shape? (core:let-body e)))]
    [(core:case? e)
     (or (has-heads-shape? (core:case-scrut e))
         (exists (lambda (a) (has-heads-shape? (core:alt-rhs a))) (core:case-alts e)))]
    [(core:cast? e) (has-heads-shape? (core:cast-expr e))]
    [else #f]))

(define (bind-rhss b)
  (if (core:nonrec? b)
      (list (core:nonrec-rhs b))
      (map core:def-rhs (core:rec-defs b))))

;; The occs of the nonrec tops of the .vcore at path with Heads'
;; shape, sorted.
(define (heads-shape-tops path)
  (let-values ([(v diags) (read-core-file path)])
    (if v
        (list-sort string<?
                   (map (lambda (b) (core:e-occ (core:id-name (core:nonrec-bndr b))))
                        (filter (lambda (b)
                                  (and (core:nonrec? b)
                                       (has-heads-shape? (core:nonrec-rhs b))))
                                (cf:vcore-binds v))))
        '())))

;; Exports p at level and checks what comes out.
(define (check-export! p level)
  (let ([label (string-append p " at " (car level))]
        [out (string-append work "/" (car level) "/" p "/out/main")])
    (let-values ([(st e paths cmd) (export-main! p level work #f 300 #f)])
      (check-equal! (string-append label ": export") 0 st)
      (unless (= st 0) (printf "~a\n~a" cmd e))
      (let ([ums (map vcore-unit-module paths)]
            [main (string-append out "/Main.vcore")])
        (check! (string-append label ": Main.vcore") (file-exists? main))
        (check-equal! (string-append label ": every .vcore reads, in unit main")
                      (map (lambda (x) "main") paths)
                      (map (lambda (um) (if um (car um) "does not read")) ums))
        (check-equal! (string-append label ": the modules")
                      (wanted-modules p)
                      (list-sort string<? (map (lambda (um) (if um (cdr um) "")) ums)))
        (check-equal! (string-append label ": no .error") '()
                      (filter (lambda (f) (string=? (path-extension f) "error"))
                              (if (file-directory? out) (directory-list out) '())))
        (when (string=? p "Show")
          (check! (string-append label ": derived Eq calls patError")
                  (and (member pat-error-name (extid-names main)) #t)))
        (when (string=? p "Heads")
          (check-equal! (string-append label ": a case-headed app as an arg of one")
                        '("bump" "render") (heads-shape-tops main)))
        (when (and (string=? p "Lists") (string=? (car level) "O1"))
          (check! (string-append label ": rules give build")
                  (and (member build-name (extid-names main)) #t)))))))

(for-each (lambda (level)
            (for-each (lambda (p) (check-export! p level)) programs))
          main-levels)

;;; A work path with a space: the export quotes its paths.

(let-values ([(st e paths cmd)
              (export-main! "Hello" (car main-levels) (string-append work "/a b")
                            #f 300 #f)])
  (check-equal! "a work path with a space: export" 0 st)
  (check-equal! "a work path with a space: Main.vcore"
                (list (string-append work "/a b/O0/Hello/out/main/Main.vcore"))
                paths))

;;; The boot objects on a fake store: trunk-units, stamp-problem and
;;; native-libs

(define boot (string-append work "/boot"))
(define core (string-append boot "/core"))
(define obj (string-append work "/obj"))
(define ov (string-append work "/overlay"))

(define (write-file! path text)
  (call-with-output-file path (lambda (p) (display text p)) 'replace))

;; rts has no modules. ghc-internal's unit dir is its name; the others
;; use their id. gi-1 waits for rts-1, so prim-1 goes first: it is
;; ready and has the smallest id. base-1 waits for gi-1.
(system (string-append "mkdir -p " boot "/db " core "/ghc-internal " core "/base-1 "
                       core "/prim-1 " obj "/ghc-internal " obj "/base-1 " obj "/prim-1"))
(write-file! (string-append boot "/db/rts.conf") "name: rts\nid: rts-1\n")
(write-file! (string-append boot "/db/gi.conf")
             "name: ghc-internal\nid: gi-1\nexposed-modules: A\ndepends: rts-1\n")
(write-file! (string-append boot "/db/base.conf")
             "name: base\nid: base-1\nexposed-modules: B\ndepends: gi-1\n")
(write-file! (string-append boot "/db/prim.conf")
             "name: prim\nid: prim-1\nexposed-modules: P\n")

;; Each unit: its module, a .vcore in the store, a .so and .vbi in obj.
(define unit-modules '(("prim-1" . "P") ("ghc-internal" . "A") ("base-1" . "B")))
(for-each (lambda (um)
            (write-file! (string-append core "/" (car um) "/" (cdr um) ".vcore") (cdr um))
            (write-file! (string-append obj "/" (car um) "/" (cdr um) ".so") "so")
            (write-file! (string-append obj "/" (car um) "/" (cdr um) ".vbi") "vbi"))
          unit-modules)

(define (units-or-problem core)
  (let-values ([(units problem) (trunk-units core)]) (or problem units)))

(define (libs-or-problem)
  (let-values ([(libs problem) (native-libs core obj work)]) (or problem libs)))

(check-equal! "trunk-units: deps first, no rts" '("prim-1" "ghc-internal" "base-1")
              (units-or-problem core))
(check! "trunk-units: no db"
        (starts-with? (units-or-problem work) "no package db: "))

;; The stamps trunk-build writes, deps first. overlay: (module sha
;; plugin) for an overlay of base-1's B, or #f.
(define (write-stamps! overlay)
  (let ([common (current-key-common work)])
    (for-each
     (lambda (um)
       (let* ([u (car um)]
              [m (cdr um)]
              [ov? (and overlay (string=? u "base-1"))]
              [ki (package-key-input
                   work common obj
                   (list (list m (if ov? "overlay" "store")
                               (if ov? #f (string-append core "/" u "/" m ".vcore"))))
                   '()
                   (cond [(string=? u "base-1") '("ghc-internal")] [else '()])
                   #f)]
              [ki (if ov?
                      (make-key-input (key-input-root ki) (key-input-runtime ki)
                                      (key-input-backend ki) (caddr overlay)
                                      (key-input-deps ki)
                                      (list (list m "overlay" (cadr overlay)))
                                      (key-input-errors ki))
                      ki)])
         (write-file! (stamp-path obj u)
                      (string-append (key-text ki) (output-lines obj u (list m))))))
     unit-modules)))

;; No overlays, whatever the repo's overlay/ holds. The overlay block
;; below sets its own dir.
(putenv "VHC_OVERLAY_DIR" "")
(check! "stamps: none"
        (contains? (stamp-problem core obj work)
                   "prim-1/trunk-build.stamp: run make trunk-build"))
(write-stamps! #f)
(check-equal! "stamps: current" #f (stamp-problem core obj work))
(write-file! (string-append core "/base-1/B.vcore") "B, changed")
(check! "stamps: a .vcore changed"
        (contains? (stamp-problem core obj work) "base-1/trunk-build.stamp is stale"))
(write-file! (string-append core "/base-1/B.vcore") "B")
(write-file! (string-append obj "/prim-1/P.so") "another so")
(check! "stamps: an output changed"
        (contains? (stamp-problem core obj work) "prim-1/trunk-build.stamp is stale"))
(write-stamps! #f)
(check-equal! "stamps: current again" #f (stamp-problem core obj work))

;; A failed export: trunk-build can't fix it, so the problem says so
;; (not "run make trunk-build"). ghc-internal goes before base-1.
(define a2-error (string-append core "/ghc-internal/A2.error"))
(write-file! a2-error "failed")
(check-equal! "stamps: a .error"
              (string-append "ghc-internal has export errors (" a2-error
                             "): fix the export or add an overlay")
              (stamp-problem core obj work))
(write-file! (string-append core "/ghc-internal/A3.error") "failed")
(check! "stamps: two .error"
        (contains? (stamp-problem core obj work) "/A2.error and 1 more): fix"))
(delete-file (string-append core "/ghc-internal/A3.error"))
(system (string-append "mkdir -p " ov "/ghc-internal"))
(write-file! (string-append ov "/ghc-internal/A2.hs") "")
(putenv "VHC_OVERLAY_DIR" ov)
(check! "stamps: a .error with an overlay is no export error"
        (contains? (stamp-problem core obj work)
                   "ghc-internal/trunk-build.stamp is stale"))
(putenv "VHC_OVERLAY_DIR" "")
(system (string-append "rm -rf " ov "/ghc-internal"))
(delete-file a2-error)
(write-file! (string-append boot "/db/gi.conf")
             "name: ghc-internal\nid: gi-1\nexposed-modules: A A4\ndepends: rts-1\n")
(check-equal! "stamps: a module of the conf with no file"
              (string-append "ghc-internal: A4 is in the conf, but the store has no"
                             " .vcore or .error for it: fix the export")
              (stamp-problem core obj work))
(write-file! (string-append boot "/db/gi.conf")
             "name: ghc-internal\nid: gi-1\nexposed-modules: A\ndepends: rts-1\n")
(check-equal! "stamps: current after the export problems" #f (stamp-problem core obj work))

;; An overlay: its line and the plugin line come from the stamp.
(system (string-append "mkdir -p " ov "/base"))
(write-file! (string-append ov "/base/B.hs") "")
(putenv "VHC_OVERLAY_DIR" ov)
(check! "stamps: a new overlay"
        (contains? (stamp-problem core obj work) "base-1/trunk-build.stamp is stale"))
(write-stamps! '("B" "0123" "4567"))
(check-equal! "stamps: an overlay's sha is the stamp's" #f (stamp-problem core obj work))
(putenv "VHC_OVERLAY_DIR" "")
(check! "stamps: an overlay gone"
        (contains? (stamp-problem core obj work) "base-1/trunk-build.stamp is stale"))
(write-stamps! #f)

;; The C libraries.
(define seed (string-append obj "/libvhcrts.so"))
(define prim-lib (string-append obj "/prim-1/libvhc-prim-1.so"))
(define prim-stamp (string-append obj "/prim-1/libvhc-prim-1.stamp"))

;; Writes the library stamp of prim-1 (no includes, no rts dir, no
;; cbits) with its stub P.capi.c, and the seed's stamp.
(define (write-native-stamps!)
  (write-file! (string-append obj "/libvhcrts.stamp")
               (string-append (seed-key work (c-compiler))
                              (file-output-lines obj '("libvhcrts.so"))))
  (write-file! prim-stamp
               (string-append (library-key work seed (c-compiler) #f '() #f '()
                                           (string-append obj "/prim-1") '("P.capi.c"))
                              (file-output-lines (string-append obj "/prim-1")
                                                 '("libvhc-prim-1.so")))))

(check-equal! "native-libs: no C, no library" '() (libs-or-problem))
(write-file! (string-append obj "/prim-1/P.capi.c") "stub")
(check! "native-libs: a stub and no library"
        (contains? (libs-or-problem)
                   (string-append "no " prim-lib ", but prim-1 has C")))
(write-file! prim-lib "lib")
(check! "native-libs: no seed"
        (contains? (libs-or-problem) (string-append "no " seed ":")))
(write-file! seed "seed")
(write-native-stamps!)
(check-equal! "native-libs: current, absolute"
              (list (string-append (current-directory) "/" prim-lib))
              (libs-or-problem))
(write-file! (string-append obj "/prim-1/P.capi.c") "another stub")
(check! "native-libs: a stub changed"
        (contains? (libs-or-problem) (string-append prim-lib " is stale")))
(write-file! (string-append obj "/prim-1/P.capi.c") "stub")
(check-equal! "native-libs: current again" 1 (length (libs-or-problem)))
(delete-file (string-append obj "/libvhcrts.stamp"))
(check! "native-libs: a stale seed"
        (contains? (libs-or-problem) (string-append seed " is stale")))
(write-native-stamps!)
;; base-1 has a cbits source: it needs its library.
(system (string-append "mkdir -p " boot "/pkg/base/cbits"))
(write-file! (string-append boot "/pkg/base/cbits/b.c") "int b;\n")
(check! "native-libs: cbits and no library"
        (contains? (libs-or-problem) "libvhc-base-1.so, but base-1 has C"))
(system (string-append "rm -rf " boot "/pkg"))

(write-file! (string-append boot "/db/odd.conf")
             "name: odd\nid: odd-1\nexposed-modules: O\n")
(check! "trunk-units: no unit dir"
        (contains? (units-or-problem core) "odd.conf: no unit dir"))
(write-file! (string-append boot "/db/odd.conf")
             "name: odd\nid: odd-1\nexposed-modules: O\ndepends: zz\n")
(check! "trunk-units: an unknown dep"
        (contains? (units-or-problem core) "depends on zz"))
(write-file! (string-append boot "/db/odd.conf")
             "name: odd\nid: ..\nexposed-modules: O\n")
(check! "trunk-units: a bad unit name"
        (contains? (units-or-problem core) "can't be a unit dir"))
(delete-file (string-append boot "/db/odd.conf"))

;;; tools/trunk-check.ss: the problems before any work are exit 2.
;;; make trunk-check runs the real thing.

(define (trunk-check args)
  (run-capture (string-append (scheme-command) " --program tools/trunk-check.ss " args)))

(define (trunk-check-env env args)
  (run-capture (string-append "env " env " " (scheme-command)
                              " --program tools/trunk-check.ss " args)))

(define tc-work (string-append work "/tc"))

;; Runs the tool with args: status 2 and message on stderr. made?: is
;; tc-work there after it (wiped once the db reads)?
(define (check-problem! label args message made?)
  (system (string-append "rm -rf " tc-work))
  (let-values ([(st o e) (trunk-check args)])
    (check-equal! (string-append label ": status 2") 2 st)
    (check! (string-append label ": message") (contains? e message))
    (check-equal! (string-append label ": WORK-DIR made") made? (file-exists? tc-work))))

;; The stubs changed above, and the package stamp covers them.
(write-stamps! #f)
(define stamps (map (lambda (u) (stamp-path obj u)) '("ghc-internal" "base-1" "prim-1")))

(check-problem! "usage" "a b" "usage: trunk-check CORE-DIR OBJ-DIR WORK-DIR" #f)
(check-problem! "no db" (string-append work "/none/core " obj " " tc-work)
                "no package db: " #f)
(check-problem! "WORK-DIR is OBJ-DIR" (string-append core " " obj " " obj)
                "it would be wiped" #f)
(check! "WORK-DIR is OBJ-DIR: OBJ still holds its stamps" (for-all file-exists? stamps))
(check-problem! "WORK-DIR holds the store" (string-append core " " obj " " boot)
                "it would be wiped" #f)
(check! "WORK-DIR holds the store: the store is still there"
        (file-exists? (string-append boot "/db/gi.conf")))
(check-problem! "WORK-DIR inside OBJ-DIR"
                (string-append core " " obj " " obj "/prim-1/w")
                "it would be wiped" #f)
(check! "WORK-DIR inside OBJ-DIR: OBJ still holds its stamps"
        (for-all file-exists? stamps))
(write-file! (string-append core "/base-1/B.vcore") "B, changed")
(check-problem! "a stale stamp" (string-append core " " obj " " tc-work)
                "base-1/trunk-build.stamp is stale" #t)
(write-file! (string-append core "/base-1/B.vcore") "B")
;; Another C compiler: the library's key changes, the package's not.
(system (string-append "rm -rf " tc-work))
(let-values ([(st o e) (trunk-check-env "CC=another-cc"
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "a stale library: status 2" 2 st)
  (check! "a stale library: message" (contains? e "libvhc-prim-1.so is stale")))
(let-values ([(st o e) (trunk-check-env "GHC=false"
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "no GHC: status 2" 2 st)
  (check! "no GHC: the stamps passed" (contains? e "GHC does not run: false")))
(let-values ([(st o e) (trunk-check-env "GHC=/bin/echo"
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "another GHC: status 2" 2 st)
  (check! "another GHC: message" (contains? e ", not 9.14.1")))
;; VHC_PLUGIN picks the plugin, as in trunk-build.
(let-values ([(st o e) (trunk-check-env (string-append "VHC_PLUGIN=" work "/no-plugin.so")
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "VHC_PLUGIN: none there: status 2" 2 st)
  (check! "VHC_PLUGIN: none there: message"
          (contains? e (string-append "/" work "/no-plugin.so (or it is empty)"))))
(write-file! (string-append work "/empty.so") "")
(let-values ([(st o e) (trunk-check-env (string-append "VHC_PLUGIN=" work "/empty.so")
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "VHC_PLUGIN: an empty file: status 2" 2 st)
  (check! "VHC_PLUGIN: an empty file: message"
          (contains? e (string-append "/" work "/empty.so (or it is empty)"))))
(write-file! (string-append work "/a;b.so") "x")
(let-values ([(st o e) (trunk-check-env (string-append "'VHC_PLUGIN=" work "/a;b.so'")
                                        (string-append core " " obj " " tc-work))])
  (check-equal! "VHC_PLUGIN with a ;: status 2" 2 st)
  (check! "VHC_PLUGIN with a ;: message" (contains? e "VHC_PLUGIN must not have ;")))
(write-file! (string-append work "/plugin.so") "x")
(let-values ([(st o e) (trunk-check-env (string-append "GHC=false VHC_PLUGIN=" work
                                                       "/plugin.so")
                                        (string-append core " " obj " " tc-work))])
  (check! "VHC_PLUGIN: a file there passes" (contains? e "GHC does not run: false")))
