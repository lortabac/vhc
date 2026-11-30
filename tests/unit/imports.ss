;;; (vhc backend imports): the built-in GHC.Internal.Prim iface, the
;;; modules a vcore needs, the search and its per-run cache (spec
;;; §9.2, D216). tests/unit/vhc-backend.ss checks the search through
;;; the CLI.
(import (chezscheme) (tests harness) (tests unit-util) (tests iface-stubs)
        (vhc std)
        (only (vhc core read) read-core-file)
        (vhc backend imports)
        (only (vhc backend iface) print-iface write-iface!)
        (only (vhc backend ir-iface) ir->iface)
        (only (vhc backend core-iface) vcore->iface)
        (only (vhc backend names) iface-path unit-dir)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types iface) iface:))

(define work "build/test-imports")

(system (string-append "rm -rf " work " && mkdir -p " work))

(define (read-vcore path)
  (let-values ([(v diags) (read-core-file path)])
    (unless v (error 'read-vcore "does not read" path))
    v))

;; Each print-iface line of x, read with Chez's read.
(define (iface-lines x)
  (map (lambda (l) (read (open-string-input-port l)))
       (split-lines (call-with-string-output-port (lambda (out) (print-iface out x))))))

(define (lines-with head x) (filter (lambda (l) (eq? (car l) head)) (iface-lines x)))

(define (assoc-occ occ lines)
  (find (lambda (l) (string=? (cadr l) occ)) lines))

;;; The built-in Prim iface

(define prim (prim-iface))
(define prim-binders (lines-with 'binder prim))
(define prim-tycons (lines-with 'tycon prim))

(check-equal! "Prim: the iface line" '(iface "ghc-internal" "GHC.Internal.Prim" 0 0 0)
              (cadr (iface-lines prim)))
(check-equal! "Prim: a binder per primop and pseudoop" (+ 735 6) (length prim-binders))
(check-equal! "Prim: +# is fun 2" '(binder "+#" (fun 2) lifted #t)
              (assoc-occ "+#" prim-binders))
(check-equal! "Prim: State# args count" '(binder "readMutVar#" (fun 2) lifted #t)
              (assoc-occ "readMutVar#" prim-binders))
(check-equal! "Prim: seq" '(binder "seq" (fun 2) lifted #t)
              (assoc-occ "seq" prim-binders))
(check-equal! "Prim: coerce" '(binder "coerce" (fun 2) lifted #t)
              (assoc-occ "coerce" prim-binders))
(check-equal! "Prim: realWorld# is unlifted zero" '(binder "realWorld#" unlifted zero #t)
              (assoc-occ "realWorld#" prim-binders))
(check-equal! "Prim: proxy#" '(binder "proxy#" unlifted zero #t)
              (assoc-occ "proxy#" prim-binders))
(check-equal! "Prim: nullAddr# is unlifted addr" '(binder "nullAddr#" unlifted addr #t)
              (assoc-occ "nullAddr#" prim-binders))
(check-equal! "Prim: binders sorted"
              (list-sort string<? (map cadr prim-binders)) (map cadr prim-binders))
(check-equal! "Prim: Int# is a prim tycon" '(tycon "Int#" prim ())
              (assoc-occ "Int#" prim-tycons))
(check-equal! "Prim: the wired-in tycons"
              '((tycon "CONSTRAINT" prim ()) (tycon "TYPE" prim ()) (tycon "~#" prim ())
                (tycon "~R#" prim ()))
              (map (lambda (occ) (assoc-occ occ prim-tycons))
                   '("CONSTRAINT" "TYPE" "~#" "~R#")))
(check-equal! "Prim: 36 primtypes and 4 wired in" 40 (length prim-tycons))
(check-equal! "Prim: no refs" '() (lines-with 'ref prim))

;;; The modules a vcore needs

(define data-path "tests/codegen/data.vcore")
(define datalib-path "tests/codegen/datalib.vcore")
(define data (read-vcore data-path))
(define datalib (read-vcore datalib-path))

;; Extids first (Types' : is the first non-Prim one), then extdecls.
;; Prim and the module itself never.
(check-equal! "needed-modules of Data"
              '(("ghc-internal" "GHC.Internal.Types"
                 (e "ghc-internal" "GHC.Internal.Types" ":"))
                ("main" "DataLib" (e "main" "DataLib" "P"))
                ("main" "Probe" (e "main" "Probe" "tick")))
              (map (lambda (n)
                     (list (need-unit n) (need-module n)
                           (let ([name (need-name n)])
                             (list 'e (core:e-unit name) (core:e-module name)
                                   (core:e-occ name)))))
                   (needed-modules data)))
;; DataLib's only non-Prim facts are Types' extdecls.
(check-equal! "needed-modules of DataLib"
              '(("ghc-internal" "GHC.Internal.Types"
                 "ghc-internal:GHC.Internal.Types.Int"))
              (map (lambda (n)
                     (list (need-unit n) (need-module n) (name-text (need-name n))))
                   (needed-modules datalib)))

;;; Search

;; A finder with no Core-only provider: no module is given.
(define (plain-finder dirs) (build-finder dirs (lambda (path) none)))

;; The problem of load-imports, or "ok".
(define (load-text v f)
  (let ([r (load-imports v f)])
    (or (import-result-problem r) "ok")))

(define stubs (write-stub-ifaces! (string-append work "/stubs") (list data datalib)))

(define no-types
  (string-append "no interface for ghc-internal:GHC.Internal.Types"
                 " (needed by ghc-internal:GHC.Internal.Types.:)"))

(check-equal! "load: no dir" no-types (load-text data (plain-finder '())))
(check-equal! "load: from the stubs" "ok" (load-text data (plain-finder (list stubs))))

;; A junk GHC.Internal.Prim.vbi in a dir is never read: Prim is built
;; in.
(let ([dir (string-append work "/prim-junk")])
  (mkdir dir)
  (mkdir (string-append dir "/ghc-internal"))
  (call-with-output-file (iface-path dir "ghc-internal" "GHC.Internal.Prim")
    (lambda (p) (display "junk" p)))
  (let ([r (load-imports data (plain-finder (list dir stubs)))])
    (check-equal! "Prim: no file read" #f (import-result-problem r))
    (let ([imports (import-result-imports r)]
          [plus (core:make-e "ghc-internal" "GHC.Internal.Prim" "+#")])
      (check-equal! "Prim: the source" "the built-in GHC.Internal.Prim"
                    (and imports (imports-source imports plus)))
      (check-equal! "Prim: the binder of +#" '(fun 2)
                    (let ([b (and imports (imports-binder imports plus))])
                      (and b (iface:fun? (iface:binder-kind b))
                           (list 'fun (iface:fun-arity (iface:binder-kind b)))))))))

;; A copy of the stubs: the cache test deletes files from it.
(define (copy-stubs! name)
  (let ([dir (string-append work "/" name)])
    (system (string-append "cp -r " stubs " " dir))
    dir))

;; One finder is one run: a module read once is not read again. Once
;; Types.vbi is gone, a new finder can't find it, the old one can.
(let* ([dir (copy-stubs! "cache")]
       [f (plain-finder (list dir))])
  (check-equal! "cache: first load" "ok" (load-text data f))
  (delete-file (iface-path dir "ghc-internal" "GHC.Internal.Types"))
  (check-equal! "cache: the same run" "ok" (load-text data f))
  (check-equal! "cache: a new run" no-types (load-text data (plain-finder (list dir)))))

;; finder-add! puts a written iface in the cache, so a later file of
;; the run finds it with no file in any dir.
(let* ([dir (copy-stubs! "add")]
       [f (plain-finder (list dir))]
       [lib (ir->iface (lower-with-stubs datalib) 0 0)])
  (delete-file (iface-path dir "main" "DataLib"))
  (check-equal! "add: not there yet"
                "no interface for main:DataLib (needed by main:DataLib.P)"
                (load-text data f))
  (finder-add! f "x/main/DataLib.vbi" lib)
  (check-equal! "add: found" "ok" (load-text data f))
  (let ([imports (import-result-imports (load-imports data f))])
    (check-equal! "add: the source is the written path" "x/main/DataLib.vbi"
                  (and imports
                       (imports-source imports (core:make-e "main" "DataLib" "P"))))))

;; The first dir with the file wins; a bad one is the reader's error.
(let* ([junk (string-append work "/junk")])
  (mkdir junk)
  (mkdir (string-append junk "/main"))
  (call-with-output-file (iface-path junk "main" "DataLib")
    (lambda (p) (display "junk" p)))
  (check-equal! "order: junk first"
                (string-append junk "/main/DataLib.vbi: not a backend interface")
                (load-text data (plain-finder (list junk stubs))))
  (check-equal! "order: stubs first" "ok"
                (load-text data (plain-finder (list stubs junk)))))

;; An iface of another module at the path: the reader's error.
(let ([dir (string-append work "/wrong")])
  (mkdir dir)
  (mkdir (string-append dir "/main"))
  (write-iface! (iface-path dir "main" "DataLib")
                (iface:make-iface "main" "Other" 0 0 0 '() '() '()))
  (check-equal! "wrong module"
                (string-append dir "/main/DataLib.vbi: backend interface of main:Other,"
                               " expected main:DataLib")
                (load-text data (plain-finder (list dir stubs)))))

;;; Given modules (Note [Given modules])

;; A finder over dirs where DataLib is given. provider: as
;; build-finder's. Gives the finder.
(define (given-finder dirs provider)
  (let ([f (build-finder dirs provider)])
    (finder-given! f "main" "DataLib" datalib-path)
    f))

;; A provider that gives DataLib's Core-only iface, and counts its
;; calls in the box n.
(define (counting-provider n)
  (lambda (path)
    (set-box! n (+ (unbox n) 1))
    (vcore->iface (read-vcore path) 0 0)))

(define datalib-p (core:make-e "main" "DataLib" "P"))

;; Not compiled yet: the Core-only iface, built once.
(let* ([n (box 0)]
       [f (given-finder (list stubs) (counting-provider n))])
  (check-equal! "given: first load" "ok" (load-text data f))
  (check-equal! "given: second load" "ok" (load-text data f))
  (check-equal! "given: one Core-only build" 1 (unbox n))
  (check-equal! "given: the source"
                (string-append "the Core-only interface of " datalib-path)
                (imports-source (import-result-imports (load-imports data f)) datalib-p))
  (check! "given: finder-core-only" (some? (finder-core-only f "main" "DataLib")))
  ;; Once compiled, its own iface replaces the Core-only one.
  (finder-add! f "x/main/DataLib.vbi" (ir->iface (lower-with-stubs datalib) 0 0))
  (check-equal! "given: replaced" "x/main/DataLib.vbi"
                (imports-source (import-result-imports (load-imports data f)) datalib-p))
  (check-equal! "given: still one build" 1 (unbox n)))

;; Compiled before it is needed: no Core-only build.
(let* ([n (box 0)]
       [f (given-finder (list stubs) (counting-provider n))])
  (finder-add! f "x/main/DataLib.vbi" (ir->iface (lower-with-stubs datalib) 0 0))
  (check-equal! "given, compiled: ok" "ok" (load-text data f))
  (check-equal! "given, compiled: no build" 0 (unbox n))
  (check-equal! "given, compiled: no Core-only iface" #f
                (finder-core-only f "main" "DataLib")))

;; A junk DataLib.vbi in a dir is never read for a given module.
(let* ([dir (string-append work "/given-junk")]
       [n (box 0)])
  (mkdir dir)
  (mkdir (string-append dir "/main"))
  (call-with-output-file (iface-path dir "main" "DataLib")
    (lambda (p) (display "junk" p)))
  (check-equal! "given: junk on disk not read" "ok"
                (load-text data (given-finder (list dir stubs) (counting-provider n)))))

;; Failed: the importer gets the module in import-result-failed, and
;; the provider is not called.
(let* ([n (box 0)]
       [f (given-finder (list stubs) (counting-provider n))])
  (finder-failed! f "main" "DataLib")
  (let ([r (load-imports data f)])
    (check-equal! "failed: the module" "main:DataLib" (import-result-failed r))
    (check-equal! "failed: no problem" #f (import-result-problem r))
    (check-equal! "failed: no imports" #f (import-result-imports r))
    (check-equal! "failed: no build" 0 (unbox n))))

;; Failed after its Core-only iface was used: failed wins.
(let* ([n (box 0)]
       [f (given-finder (list stubs) (counting-provider n))])
  (check-equal! "failed late: first ok" "ok" (load-text data f))
  (finder-failed! f "main" "DataLib")
  (check-equal! "failed late: then failed" "main:DataLib"
                (import-result-failed (load-imports data f))))

;; A provider that gives none: the module is failed.
(let ([f (given-finder (list stubs) (lambda (path) none))])
  (check-equal! "provider none: failed" "main:DataLib"
                (import-result-failed (load-imports data f))))

;; A provider that gives another module's iface: an internal error.
(let ([f (given-finder (list stubs)
                       (lambda (path) (vcore->iface (read-vcore data-path) 0 0)))])
  (check! "provider, wrong module: raises"
          (guard (c [else #t]) (load-imports data f) #f)))

;; A provider that raises: the module is failed, so the next importer
;; skips and the provider is not called again.
(let* ([n (box 0)]
       [f (given-finder (list stubs)
                        (lambda (path)
                          (set-box! n (+ (unbox n) 1))
                          (error 'provider "boom")))])
  (check! "provider raises: raises" (guard (c [else #t]) (load-imports data f) #f))
  (check-equal! "provider raises: then failed" "main:DataLib"
                (import-result-failed (load-imports data f)))
  (check-equal! "provider raises: called once" 1 (unbox n)))

;;; The imports

;; imports-tycons: each extdecl with a tycon, in extdecl order, from
;; the ifaces. Data's P comes from DataLib's real iface.
;; The stubs of v, but the iface of module mname is x.
(define (stubs-but v mname x)
  (cons x (filter (lambda (y) (not (string=? (iface:iface-module y) mname)))
                  (stub-ifaces (list v)))))

(let* ([lib (ir->iface (lower-with-stubs datalib) 0 0)]
       [imports (ifaces->imports data "d" (stubs-but data "DataLib" lib))])
  (check-equal! "imports-tycons: names"
                '("CONSTRAINT" "Int#" "TYPE" "~R#" "Bool" "Int" "Levity" "List"
                  "RuntimeRep" "VecCount" "VecElem" "Addr#" "Double#" "RealWorld"
                  "State#" "ByteArray#" "MutableByteArray#" "P")
                (map (lambda (p) (core:e-occ (fst p))) (imports-tycons imports)))
  (check-equal! "imports-source: from dir" "d/main/DataLib.vbi"
                (imports-source imports (core:make-e "main" "DataLib" "P")))
  (check-equal! "imports-source: the module itself" #f
                (imports-source imports (core:make-e "main" "Data" "mkP")))
  (check-equal! "imports-binder: sumP" '(fun 1)
                (let ([b (imports-binder imports (core:make-e "main" "DataLib" "sumP"))])
                  (and b (list 'fun (iface:fun-arity (iface:binder-kind b))))))
  (check-equal! "imports-binder: none" #f
                (imports-binder imports (core:make-e "main" "DataLib" "nope"))))
