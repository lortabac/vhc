;;; The parts of tools/trunk-build.ss that are worth a unit test, or
;;; that tools/trunk-check.ss needs too: the package db (Cabal's .conf
;;; text), its checks, the package order, the unit dir of a package,
;;; content hashes, the package stamp's key and its inputs, overlays,
;;; the C libraries' paths and keys, and the small helpers the trunk
;;; tools share (timings, RSS, text) (D249, D250, docs/backend.md
;;; "trunk-build"). One copy, so the tools can't drift apart.
(library (tests trunk)
  (export
    ;; The db
    make-pkg pkg-name pkg-id pkg-depends pkg-include-dirs pkg-modules pkg-conf
    pkg-external? conf-fields parse-conf read-db missing-modules
    ;; Order and unit dirs
    package-order unit-name-ok? unit-dir pkg-unit units-problem
    ;; The boot db
    db-dir db-problem module-packages
    ;; Paths
    real-paths path-within? work-problem names-with-ext find-files trunk-plugin
    ;; Hashes and sh
    sha256-files sh-words
    ;; The stamp
    make-key-input key-text stamp-path stamp-file-name output-lines file-output-lines
    current-key-common key-common-root package-key-input key-input-vcores
    key-input-plugin key-input-root key-input-runtime key-input-backend key-input-deps
    key-input-errors stamp-matches? key-modules key-vcores key-errors module-deps
    ;; Overlays
    vcore-header-names overlay-dir overlay-modules
    ;; The native step
    include-closure rts-include make-native-input native-key-text seed-key-text
    native-script seed-src c-compiler library-key seed-key
    seed-path seed-stamp-path seed-outputs library-path library-stamp-path
    library-outputs store-pkg-dir unit-stubs has-c? unit-library-key run-cbits-sources
    ;; Compile results
    compile-status rss-kb
    ;; Tool output
    ms-text opt-ms ms-since rss-prefix zero-totals add-totals totals-line head-lines
    first-line)
  (import (chezscheme) (tests unit-util)
          (only (tests run-hs) run-capture-in sh-quote so-files timeout-command
                phase-names)
          (only (vhc backend iface) runtime-fingerprint load-runtime-exports! hash-hex)
          (only (vhc cli) condition->string))

  ;;; The db

  ;; One package of the db. depends are ids. modules are its own
  ;; exposed and hidden ones (no reexport). conf is the file it came
  ;; from.
  (define-record-type pkg
    (fields name id depends include-dirs modules conf)
    (sealed #t))

  ;; A package with no module (rts): nothing to compile.
  (define (pkg-external? p)
    (null? (pkg-modules p)))

  ;; Is c a space or a tab?
  (define (blank-char? c)
    (or (char=? c #\space) (char=? c #\tab)))

  ;; s without spaces and tabs at both ends.
  (define (trim s)
    (let* ([n (string-length s)]
           [i (let loop ([i 0])
                (if (and (< i n) (blank-char? (string-ref s i))) (loop (+ i 1)) i))]
           [j (let loop ([j n])
                (if (and (> j i) (blank-char? (string-ref s (- j 1))))
                    (loop (- j 1))
                    j))])
      (substring s i j)))

  ;; The index of the first : in s, or #f.
  (define (colon-index s)
    (let loop ([i 0])
      (cond
        [(= i (string-length s)) #f]
        [(char=? (string-ref s i) #\:) i]
        [else (loop (+ i 1))])))

  ;; The fields of a .conf text, in order, as (name . value). The
  ;; syntax is Cabal's InstalledPackageInfo: "name: value", and an
  ;; indented line goes on the value before it. Names are lower case
  ;; (Cabal ignores case). A value is its lines joined with newlines.
  ;; Lines that start with "--" are comments. A line that is neither
  ;; is an error.
  (define (conf-fields text)
    (let loop ([ls (split-lines text)] [acc '()])
      (cond
        [(null? ls) (reverse acc)]
        [else
         (let ([l (car ls)])
           (cond
             [(string=? (trim l) "") (loop (cdr ls) acc)]
             [(starts-with? (trim l) "--") (loop (cdr ls) acc)]
             [(blank-char? (string-ref l 0))
              (when (null? acc) (error 'conf-fields "a value with no field" l))
              (loop (cdr ls)
                    (cons (cons (caar acc) (string-append (cdar acc) "\n" (trim l)))
                          (cdr acc)))]
             [(colon-index l)
              => (lambda (i)
                   (loop (cdr ls)
                         (cons (cons (string-downcase (trim (substring l 0 i)))
                                     (trim (substring l (+ i 1) (string-length l))))
                               acc)))]
             [else (error 'conf-fields "not a field" l)]))])))

  ;; The words of s, split on blanks, newlines and commas.
  (define (list-words s)
    (let loop ([cs (string->list s)] [w '()] [acc '()])
      (define (flush) (if (null? w) acc (cons (list->string (reverse w)) acc)))
      (cond
        [(null? cs) (reverse (flush))]
        [(memv (car cs) '(#\space #\tab #\newline #\,)) (loop (cdr cs) '() (flush))]
        [else (loop (cdr cs) (cons (car cs) w) acc)])))

  ;; The module names of a module list. A reexport, "M from unit:N",
  ;; is not the package's own module, so it is dropped.
  (define (module-names s)
    (let loop ([ws (list-words s)] [acc '()])
      (cond
        [(null? ws) (reverse acc)]
        [(and (pair? (cdr ws)) (string=? (cadr ws) "from"))
         (loop (if (pair? (cddr ws)) (cdddr ws) '()) acc)]
        [else (loop (cdr ws) (cons (car ws) acc))])))

  ;; The package of a .conf text from file conf. Raises when it has no
  ;; name or no id.
  (define (parse-conf text conf)
    (let ([fs (conf-fields text)])
      (define (field name)
        (let ([p (assp (lambda (n) (string=? n name)) fs)]) (if p (cdr p) "")))
      (define (one name)
        (let ([ws (list-words (field name))])
          (unless (= (length ws) 1)
            (error 'parse-conf (string-append conf ": want one " name)))
          (car ws)))
      (make-pkg (one "name") (one "id") (list-words (field "depends"))
                (list-words (field "include-dirs"))
                (append (module-names (field "exposed-modules"))
                        (module-names (field "hidden-modules")))
                conf)))

  ;; GHC's virtual modules: listed in the conf, but GHC makes them up,
  ;; so the export writes no file for them. GHC.Internal.Prim is
  ;; ghc-internal's (9.14); GHC.Prim was its name in ghc-prim before.
  (define virtual-modules '("GHC.Internal.Prim" "GHC.Prim"))

  ;; The modules of p with no file: not in have (the modules that have
  ;; a .vcore or a .error) and not virtual.
  (define (missing-modules p have)
    (filter (lambda (m) (not (or (string-in? m have) (string-in? m virtual-modules))))
            (pkg-modules p)))

  ;; The packages of the db dir (its *.conf files), sorted by file
  ;; name. Raises on a bad file or two packages with one id.
  (define (read-db db)
    (let* ([files (list-sort string<?
                             (filter (lambda (f) (ends-with? f ".conf"))
                                     (directory-list db)))]
           [pkgs (map (lambda (f)
                        (let ([path (string-append db "/" f)])
                          (parse-conf (slurp path) path)))
                      files)])
      (let loop ([ps pkgs] [seen '()])
        (cond
          [(null? ps) pkgs]
          [(memp (lambda (id) (string=? id (pkg-id (car ps)))) seen)
           (error 'read-db (string-append "two packages with id " (pkg-id (car ps))))]
          [else (loop (cdr ps) (cons (pkg-id (car ps)) seen))]))))

  ;;; Order and unit dirs

  (define (some? x) (if x #t #f))

  ;; The packages in dependency order: a package comes after its deps.
  ;; When several are ready, the smallest id goes first (Kahn's
  ;; algorithm). Returns the list and #f, or '() and the problem. The
  ;; problems are a depends id with no package and a cycle, as in
  ;; Cabal's PackageIndex.
  (define (package-order pkgs)
    (let ([ids (map pkg-id pkgs)])
      (define (unknown p) (find (lambda (d) (not (string-in? d ids))) (pkg-depends p)))
      (cond
        [(find unknown pkgs)
         => (lambda (p)
              (values '() (string-append (pkg-conf p) ": depends on " (unknown p)
                                         ", which is not in the db")))]
        [else (kahn pkgs)])))

  (define (kahn pkgs)
    (let loop ([left (list-sort (lambda (a b) (string<? (pkg-id a) (pkg-id b))) pkgs)]
               [done '()]
               [acc '()])
      (cond
        [(null? left) (values (reverse acc) #f)]
        [(find (lambda (p) (for-all (lambda (d) (string-in? d done)) (pkg-depends p)))
               left)
         => (lambda (p)
              (loop (remq p left) (cons (pkg-id p) done) (cons p acc)))]
        [else
         (values '()
                 (string-append "a dependency cycle among "
                                (join-with (map pkg-id left) " ")))])))

  ;; Can s name a dir under CORE-DIR and OBJ-DIR? Not "", ".", ".." or
  ;; a name with a /.
  (define (unit-name-ok? s)
    (not (or (string-in? s '("" "." ".."))
             (some? (memv #\/ (string->list s))))))

  ;; The unit dir of p under core: core/<id> when it exists, else
  ;; core/<name> (ghc-internal's unit is its name, not its id), else #f.
  (define (unit-dir core p)
    (let ([by-id (string-append core "/" (pkg-id p))]
          [by-name (string-append core "/" (pkg-name p))])
      (cond
        [(file-directory? by-id) by-id]
        [(file-directory? by-name) by-name]
        [else #f])))

  ;; The unit of p: the name of its unit dir under core.
  (define (pkg-unit core p)
    (path-last (unit-dir core p)))

  ;; The problem with the unit dirs of pkgs (the packages with modules),
  ;; or #f: an id or name that can't be a dir name, or no unit dir.
  (define (units-problem core pkgs)
    (let ([bad (find (lambda (p) (not (and (unit-name-ok? (pkg-id p))
                                           (unit-name-ok? (pkg-name p)))))
                     pkgs)]
          [missing (find (lambda (p) (not (unit-dir core p))) pkgs)])
      (cond
        [bad
         (string-append (pkg-conf bad) ": the id or name can't be a unit dir: "
                        (pkg-id bad) ", " (pkg-name bad))]
        [missing
         (string-append (pkg-conf missing) ": no unit dir: neither "
                        core "/" (pkg-id missing) " nor "
                        core "/" (pkg-name missing))]
        [else #f])))

  ;;; The boot db

  ;; The db of the store whose core dir is core.
  (define (db-dir core)
    (string-append core "/../db"))

  ;; The problem with db, or #f: it must hold a .conf.
  (define (db-problem db)
    (if (and (file-directory? db)
             (exists (lambda (f) (ends-with? f ".conf")) (directory-list db)))
        #f
        (string-append "no package db: " db " has no .conf")))

  ;; All the packages of db, those with modules in order (deps first),
  ;; and #f; or '() '() and the problem: a bad conf (read-db's
  ;; message), an unknown dep, a cycle, or a problem of units-problem.
  (define (module-packages core db)
    (let ([all (guard (c [else (condition->string c)]) (read-db db))])
      (if (string? all)
          (values '() '() all)
          (let-values ([(order problem) (package-order all)])
            (if problem
                (values '() '() problem)
                (let ([pkgs (filter (lambda (p) (not (pkg-external? p))) order)])
                  (cond
                    [(units-problem core pkgs) => (lambda (p) (values '() '() p))]
                    [else (values all pkgs #f)])))))))

  ;;; Hashes

  ;; The strings xs as sh words, each after a space.
  (define (sh-words xs)
    (apply string-append (map (lambda (x) (string-append " " (sh-quote x))) xs)))

  ;; The sha256 of each file of paths, in order, as hex text. One
  ;; sha256sum run; its output goes through dir's capture files.
  ;; Raises when sha256sum fails.
  (define (sha256-files dir paths)
    (if (null? paths)
        '()
        (let-values ([(st o e)
                      (run-capture-in
                       dir
                       (string-append "sha256sum --" (sh-words paths)))])
          (let ([ls (split-lines o)])
            (unless (and (= st 0) (= (length ls) (length paths)))
              (error 'sha256-files (string-append "sha256sum failed: " e)))
            (map (lambda (l)
                   (when (< (string-length l) 64)
                     (error 'sha256-files (string-append "bad sha256sum line: " l)))
                   (substring l 0 64))
                 ls)))))

  ;;; Paths

  ;; paths made absolute, with links and . and .. resolved (realpath
  ;; -m: a path need not exist). Raises when realpath fails.
  (define (real-paths paths)
    (let* ([p (process (string-append "realpath -m --" (sh-words paths)))]
           [text (get-string-all (car p))])
      (close-port (car p))
      (close-port (cadr p))
      (let ([ls (if (eof-object? text) '() (split-lines text))])
        (unless (= (length ls) (length paths))
          (error 'real-paths "realpath failed" paths))
        ls)))

  ;; Is path dir, or under it? Both absolute and resolved.
  (define (path-within? dir path)
    (or (string=? dir path)
        (starts-with? path (if (ends-with? dir "/") dir (string-append dir "/")))))

  ;; The problem with WORK-DIR, or #f. Both tools wipe it, so it must
  ;; not be or hold the current dir (the checkout), CORE-DIR, its
  ;; parent (the store) or OBJ-DIR. It must not be inside the store
  ;; (its db, pkg, src) or OBJ-DIR either.
  (define (work-problem core obj work)
    (let* ([ps (real-paths (list work (current-directory) core
                                 (string-append core "/..") obj))]
           [w (car ps)])
      (cond
        [(exists (lambda (p) (path-within? w p)) (cdr ps))
         (string-append "WORK-DIR " work " is or holds the current dir, CORE-DIR,"
                        " its parent or OBJ-DIR; it would be wiped")]
        [(or (path-within? (list-ref ps 3) w) (path-within? (list-ref ps 4) w))
         (string-append "WORK-DIR " work " is inside the store (CORE-DIR/..) or"
                        " OBJ-DIR; it would be wiped")]
        [else #f])))

  ;; The plugin: VHC_PLUGIN, else the checkout's (the current dir's)
  ;; build/plugin/libvhc-export.so. Not resolved: see real-paths.
  (define (trunk-plugin)
    (or (getenv "VHC_PLUGIN") (string-append (current-directory) "/" plugin-so)))

  ;; The names of the files of dir that end with ext, ext dropped,
  ;; sorted.
  (define (names-with-ext dir ext)
    (list-sort string<?
               (map (lambda (f) (substring f 0 (- (string-length f) (string-length ext))))
                    (filter (lambda (f) (ends-with? f ext)) (directory-list dir)))))

  ;; The files under dir named like pattern (find -name), sorted. '()
  ;; when there is no dir.
  (define (find-files dir pattern)
    (if (file-directory? dir)
        (let* ([p (process (string-append "find " (sh-quote dir) " -type f -name "
                                          (sh-quote pattern) " | LC_ALL=C sort"))]
               [text (get-string-all (car p))])
          (close-port (car p))
          (close-port (cadr p))
          (if (eof-object? text) '() (split-lines text)))
        '()))

  ;;; The stamp

  ;; What a package's key is made of (Note [Package stamp] in
  ;; tools/trunk-build.ss).
  ;;   root     the repo root (the current dir)
  ;;   runtime  the runtime hash, hex
  ;;   backend  (sha . path) of each .so of the build
  ;;   plugin   the plugin's sha, or #f: only a package with an
  ;;            overlay counts it
  ;;   deps     (unit . sha of its stamp file) of each dep with modules
  ;;   vcores   (module source sha) of each .vcore, sorted by module;
  ;;            source is store or overlay
  ;;   errors   (module . sha) of each .error, sorted by module
  (define-record-type key-input
    (fields root runtime backend plugin deps vcores errors)
    (sealed #t))

  ;; The key as text, one fact per line, so two keys can be diffed.
  ;; The source in a vcore line is where the file comes from (store or
  ;; overlay), as in the module table's source column.
  (define (key-text k)
    (call-with-string-output-port
     (lambda (port)
       (define (line . parts)
         (put-string port (join-with parts " "))
         (put-char port #\newline))
       (line "trunk-build" "1")
       (line "root" (key-input-root k))
       (line "runtime" (key-input-runtime k))
       (for-each (lambda (b) (line "backend" (car b) (cdr b))) (key-input-backend k))
       (line "plugin" (or (key-input-plugin k) "none"))
       (for-each (lambda (d) (line "dep" (car d) (cdr d))) (key-input-deps k))
       (for-each (lambda (v) (line "vcore" (car v) (cadr v) (caddr v)))
                 (key-input-vcores k))
       (for-each (lambda (v) (line "error" (car v) (cdr v))) (key-input-errors k)))))

  ;; What every package key of a run shares: the repo root (the
  ;; current dir), the runtime hash, and (sha . path) of each .so of
  ;; the build.
  (define-record-type key-common
    (fields root runtime backend)
    (sealed #t))

  ;; The key-common of this checkout now. sha256sum's output goes
  ;; through work's capture files.
  (define (current-key-common work)
    (let ([paths (append (so-files "build/obj/vhc") (so-files "build/gen"))])
      (make-key-common (current-directory)
                       (hash-hex (runtime-fingerprint (load-runtime-exports!)))
                       (map cons (sha256-files work paths) paths))))

  ;; A package's key (Note [Package stamp] in tools/trunk-build.ss).
  ;;   vcores     (module source path) per .vcore, sorted by module;
  ;;              source is store or overlay. A #f path gets a #f sha:
  ;;              the caller must fill it in before key-text.
  ;;   errors     (module . path) per .error, sorted by module
  ;;   dep-units  the units of its deps with modules, in obj
  ;;   plugin     #f for a package with no overlay, else the plugin's
  ;;              path ("missing" in the key when it is not there)
  (define (package-key-input work common obj vcores errors dep-units plugin)
    (let* ([vpaths (filter string? (map caddr vcores))]
           [ppaths (if (and plugin (file-exists? plugin)) (list plugin) '())]
           [shas (sha256-files work
                               (append vpaths (map cdr errors)
                                       (map (lambda (u) (stamp-path obj u)) dep-units)
                                       ppaths))]
           [nv (length vpaths)]
           [ne (length errors)]
           [nd (length dep-units)])
      (make-key-input
       (key-common-root common) (key-common-runtime common) (key-common-backend common)
       (cond
         [(not plugin) #f]
         [(null? ppaths) "missing"]
         [else (list-ref shas (+ nv ne nd))])
       (map cons dep-units (list-head (list-tail shas (+ nv ne)) nd))
       (fill-shas vcores (list-head shas nv))
       (map (lambda (e sha) (cons (car e) sha))
            errors (list-head (list-tail shas nv) ne)))))

  ;; vcores as (module source sha): each entry with a path takes the
  ;; next of shas, one with no path gets #f.
  (define (fill-shas vcores shas)
    (let loop ([vs vcores] [ss shas] [acc '()])
      (cond
        [(null? vs) (reverse acc)]
        [(caddr (car vs))
         (loop (cdr vs) (cdr ss) (cons (list (caar vs) (cadar vs) (car ss)) acc))]
        [else (loop (cdr vs) ss (cons (list (caar vs) (cadar vs) #f) acc))])))

  ;; The modules of a package's key, from its unit dir and the modules
  ;; that have an overlay (ovs): the .vcore ones (the store's, and the
  ;; overlays of .error modules), sorted, and the .error ones with no
  ;; overlay.
  (define (key-modules dir ovs)
    (let ([store (names-with-ext dir ".vcore")])
      (values (list-sort string<?
                         (append store
                                 (filter (lambda (m) (not (string-in? m store))) ovs)))
              (filter (lambda (m) (not (string-in? m ovs)))
                      (names-with-ext dir ".error")))))

  ;; The vcores of package-key-input for modules vcores of unit dir
  ;; dir. A module of ovs has the .vcore its export wrote, from exported
  ;; as (module . path), else #f. The others have the store's.
  (define (key-vcores dir ovs exported vcores)
    (map (lambda (m)
           (if (string-in? m ovs)
               (list m "overlay" (let ([x (assp (lambda (k) (string=? k m)) exported)])
                                   (and x (cdr x))))
               (list m "store" (string-append dir "/" m ".vcore"))))
         vcores))

  ;; The errors of package-key-input for modules errors of unit dir dir.
  (define (key-errors dir errors)
    (map (lambda (m) (cons m (string-append dir "/" m ".error"))) errors))

  ;; The packages of pkgs that p depends on, in its depends order. With
  ;; pkgs the packages with modules, these are the deps in p's key.
  (define (module-deps pkgs p)
    (fold-right (lambda (id acc)
                  (let ([d (find (lambda (q) (string=? (pkg-id q) id)) pkgs)])
                    (if d (cons d acc) acc)))
                '()
                (pkg-depends p)))

  ;; Is the stamp file the key followed by outputs (not #f)?
  (define (stamp-matches? stamp key outputs)
    (and outputs (file-exists? stamp)
         (string=? (slurp stamp) (string-append key outputs))))

  ;; The stamp's name, in OBJ/<unit>.
  (define stamp-file-name "trunk-build.stamp")

  ;; The stamp of unit in obj.
  (define (stamp-path obj unit)
    (string-append obj "/" unit "/" stamp-file-name))

  ;; "output FILE SIZE MTIME" for the .so and .vbi of each module of
  ;; modules in obj/unit, then for each .capi.c stub there, one per
  ;; line. #f when a .so or .vbi is missing. The stamp ends with them,
  ;; so a file that another tool rewrote, or a stub changed or gone,
  ;; makes the package stale.
  (define (output-lines obj unit modules)
    (let ([dir (string-append obj "/" unit)])
      (file-output-lines
       dir
       (append (apply append
                      (map (lambda (m) (list (string-append m ".so")
                                             (string-append m ".vbi")))
                           modules))
               (if (file-directory? dir)
                   (list-sort string<?
                              (filter (lambda (f) (ends-with? f ".capi.c"))
                                      (directory-list dir)))
                   '())))))

  ;; "output FILE SIZE MTIME" for each file of files (names) in dir.
  ;; #f when one is missing.
  (define (file-output-lines dir files)
    (let ([dir (string-append dir "/")])
      (and (for-all (lambda (f) (file-exists? (string-append dir f))) files)
           (call-with-string-output-port
            (lambda (port)
              (for-each (lambda (f) (put-string port (output-line dir f))) files))))))

  (define (output-line dir f)
    (let* ([path (string-append dir f)]
           [p (open-file-input-port path)]
           [size (file-length p)]
           [t (file-modification-time path)])
      (close-port p)
      (string-append "output " f " " (number->string size) " "
                     (number->string (time-second t)) "."
                     (number->string (time-nanosecond t)) "\n")))

  ;;; Overlays

  ;; The unit and module that the header of the .vcore at path names,
  ;; as (unit . module). #f when line 2 is not a header. Reads only
  ;; the first two lines.
  (define (vcore-header-names path)
    (guard (c [else #f])
      (call-with-input-file path
        (lambda (port)
          (get-line port)
          (let ([l (get-line port)])
            (and (string? l)
                 (let ([x (read (open-string-input-port l))])
                   (and (pair? x) (eq? (car x) 'header)
                        (>= (length x) 3)
                        (string? (cadr x)) (string? (caddr x))
                        (cons (cadr x) (caddr x))))))))))

  ;; The overlay dir: VHC_OVERLAY_DIR, else overlay. #f when it is "",
  ;; or when the default is not there.
  (define (overlay-dir)
    (let ([d (getenv "VHC_OVERLAY_DIR")])
      (cond
        [(not d) (and (file-directory? "overlay") "overlay")]
        [(string=? d "") #f]
        [else d])))

  ;; The modules of package name that have an overlay under root (the
  ;; .hs files of root/name), sorted. '() when root is #f or there is
  ;; no such dir.
  (define (overlay-modules root name)
    (let ([dir (and root (string-append root "/" name))])
      (if (and dir (file-directory? dir)) (names-with-ext dir ".hs") '())))

  ;;; The native step

  ;; Is p the rts? Its include dirs are GHC's, passed on their own.
  (define (rts? p)
    (string=? (pkg-name p) "rts"))

  ;; The include dirs for p's C code: its own, then its deps' and
  ;; theirs (Cabal does the same), with no rts and no repeat. pkgs is
  ;; the whole db.
  (define (include-closure pkgs p)
    (define (by-id id)
      (find (lambda (q) (string=? (pkg-id q) id)) pkgs))
    ;; Breadth first. acc: the dirs, newest first.
    (let loop ([todo (list p)] [seen '()] [acc '()])
      (cond
        [(null? todo) (reverse acc)]
        [(or (string-in? (pkg-id (car todo)) seen) (rts? (car todo)))
         (loop (cdr todo) seen acc)]
        [else
         (let ([q (car todo)])
           (loop (append (cdr todo)
                         (filter pkg? (map by-id (pkg-depends q))))
                 (cons (pkg-id q) seen)
                 (fold-left (lambda (a d) (if (string-in? d a) a (cons d a)))
                            acc (pkg-include-dirs q))))])))

  ;; GHC's rts include dir: the first include dir of the rts package,
  ;; or #f (then native-lib.sh asks ghc-pkg).
  (define (rts-include pkgs)
    (let ([r (find rts? pkgs)])
      (and r (pair? (pkg-include-dirs r)) (car (pkg-include-dirs r)))))

  ;; What a package's C library is made of (its stamp, libvhc-<unit>.stamp).
  ;;   seed      the seed .so's sha
  ;;   script    native-lib.sh's sha
  ;;   cc        $CC, or cc
  ;;   rts       the rts include dir, or #f
  ;;   includes  the -I dirs
  ;;   pkg-dir   the --pkg dir (it has cbits/), or #f
  ;;   files     (kind sha path) per input: c (a file of cbits/), h (a
  ;;             header of the -I dirs), capi (a stub)
  (define-record-type native-input
    (fields seed script cc rts includes pkg-dir files)
    (sealed #t))

  (define (lines-text lines)
    (apply string-append (map (lambda (l) (string-append (join-with l " ") "\n")) lines)))

  ;; The library's key as text, one fact per line.
  (define (native-key-text k)
    (lines-text
     (append (list (list "native-lib" "1")
                   (list "seed" (native-input-seed k))
                   (list "script" (native-input-script k))
                   (list "cc" (native-input-cc k))
                   (list "rts-include" (or (native-input-rts k) "ghc-pkg"))
                   (list "pkg" (or (native-input-pkg-dir k) "none")))
             (map (lambda (d) (list "include" d)) (native-input-includes k))
             (native-input-files k))))

  ;; The seed's key (libvhcrts.stamp): its source's sha, the script's
  ;; sha and the C compiler.
  (define (seed-key-text src script cc)
    (lines-text (list (list "native-seed" "1") (list "src" src) (list "script" script)
                      (list "cc" cc))))

  ;; The script that builds the C libraries, and the seed's source.
  (define native-script "tools/native-lib.sh")
  (define seed-src "vhc/runtime/c/vhcrts.c")

  ;; The C compiler: CC, else cc.
  (define (c-compiler)
    (let ([s (getenv "CC")])
      (if (and s (not (string=? s ""))) s "cc")))

  ;; The key of a unit's C library, as text (libvhc-<unit>.stamp). seed
  ;; is the seed's .so, cc the C compiler, rts the rts include dir or
  ;; #f, includes the -I dirs, pkg-dir the --pkg dir or #f, sources the
  ;; cbits files native-lib.sh compiles, capi the stubs' names in udir.
  ;; sha256sum's output goes through work's capture files.
  (define (library-key work seed cc rts includes pkg-dir sources udir capi)
    (let* ([header-dirs (if pkg-dir
                            (cons (string-append pkg-dir "/cbits") includes)
                            includes)]
           [headers (apply append (map (lambda (d) (find-files d "*.h")) header-dirs))]
           [capi-paths (map (lambda (f) (string-append udir "/" f)) capi)]
           [shas (sha256-files work (append (list seed native-script)
                                            sources headers capi-paths))]
           [ns (length sources)]
           [nh (length headers)]
           [rest (cddr shas)])
      (native-key-text
       (make-native-input
        (car shas) (cadr shas) cc rts includes pkg-dir
        (append (map (lambda (s f) (list "c" s f)) (list-head rest ns) sources)
                (map (lambda (s f) (list "h" s f)) (list-head (list-tail rest ns) nh)
                     headers)
                (map (lambda (s f) (list "capi" s f))
                     (list-tail rest (+ ns nh)) capi))))))

  ;; The seed's key, as text (libvhcrts.stamp), for C compiler cc.
  (define (seed-key work cc)
    (let ([shas (sha256-files work (list seed-src native-script))])
      (seed-key-text (car shas) (cadr shas) cc)))

  ;; The seed and its stamp in obj, and the stamp's output line.
  (define (seed-path obj)
    (string-append obj "/libvhcrts.so"))

  (define (seed-stamp-path obj)
    (string-append obj "/libvhcrts.stamp"))

  (define (seed-outputs obj)
    (file-output-lines obj '("libvhcrts.so")))

  ;; unit's C library and its stamp in obj, and the stamp's output line.
  (define (library-path obj unit)
    (string-append obj "/" unit "/libvhc-" unit ".so"))

  (define (library-stamp-path obj unit)
    (string-append obj "/" unit "/libvhc-" unit ".stamp"))

  (define (library-outputs obj unit)
    (file-output-lines (string-append obj "/" unit)
                       (list (string-append "libvhc-" unit ".so"))))

  ;; p's dir in the store boot (absolute): it may have cbits/.
  (define (store-pkg-dir boot p)
    (string-append boot "/pkg/" (pkg-name p)))

  ;; The .capi.c stubs of obj/unit, by name, sorted. '() when there is
  ;; no such dir.
  (define (unit-stubs obj unit)
    (let ([udir (string-append obj "/" unit)])
      (if (file-directory? udir)
          (map (lambda (m) (string-append m ".capi.c")) (names-with-ext udir ".capi.c"))
          '())))

  ;; Does a unit have C: a stub or a cbits source?
  (define (has-c? stubs sources)
    (or (pair? stubs) (pair? sources)))

  ;; The key of unit's library in obj (library-key with obj's seed).
  ;; pkg-dir is the --pkg dir: #f when there is no source.
  (define (unit-library-key work obj unit cc rts includes pkg-dir sources stubs)
    (library-key work (seed-path obj) cc rts includes pkg-dir sources
                 (string-append obj "/" unit) stubs))

  ;; Runs native-lib.sh's sources mode on pkg-dir, with a cap of secs,
  ;; its stdout and stderr into the files out and err. Returns the
  ;; cbits files it lists (the ones it compiles) and its exit status.
  ;; No pkg-dir: no run, '() and 0.
  (define (run-cbits-sources pkg-dir secs out err)
    (if (file-directory? pkg-dir)
        (let ([st (system (string-append (timeout-command) " " (number->string secs)
                                         " sh " native-script " sources --pkg "
                                         (sh-quote pkg-dir)
                                         " >" (sh-quote out) " 2>" (sh-quote err)))])
          (values (split-lines (slurp out)) st))
        (values '() 0)))

  ;;; Compile results

  ;; The package status for vhc-backend's exit status st, after ms of
  ;; wall time with a cap of secs. timeout exits 124 when the cap
  ;; fires, 137 when it had to kill. A signal before the cap (an OOM
  ;; kill, say) is killed. Chez's system gives -N when the shell itself
  ;; dies from signal N: killed too.
  (define (compile-status st ms secs)
    (cond
      [(= st 0) "ok"]
      [(= st 1) "compile"]
      [(= st 124) "timeout"]
      [(or (< st 0) (> st 128)) (if (>= ms (* secs 1000)) "timeout" "killed")]
      [else "error"]))

  ;; A prefix that records the max RSS (kB) of a command into file, or ""
  ;; when there is no /usr/bin/time, like tools/run-check.ss.
  (define (rss-prefix file)
    (if (file-exists? "/usr/bin/time")
        (string-append "/usr/bin/time -f %M -o " (sh-quote file) " ")
        ""))

  ;; The max RSS in kB that rss-prefix wrote into file, or #f when there
  ;; is none (no /usr/bin/time). GNU time puts a "Command exited ..."
  ;; line first when the status is not 0.
  (define (rss-kb file)
    (let ([ls (if (file-exists? file) (split-lines (slurp file)) '())])
      (if (null? ls) #f (string->number (list-ref ls (- (length ls) 1))))))

  ;;; Tool output

  ;; ms with no decimals.
  (define (ms-text ms)
    (number->string (exact (round ms))))

  ;; ms as text, or none-text when ms is #f.
  (define (opt-ms ms none-text)
    (if ms (ms-text ms) none-text))

  ;; Wall ms since t0 (a monotonic time).
  (define (ms-since t0)
    (let ([d (time-difference (current-time 'time-monotonic) t0)])
      (+ (* (time-second d) 1000) (quotient (time-nanosecond d) 1000000))))

  ;; Timing totals by phase, as (phase . ms): none yet, and a sum.
  (define zero-totals (map (lambda (ph) (cons ph 0)) phase-names))

  (define (add-totals a b)
    (map (lambda (x y) (cons (car x) (+ (cdr x) (cdr y)))) a b))

  ;; label, then each phase and its ms, and a newline.
  (define (totals-line label t)
    (call-with-string-output-port
     (lambda (p)
       (put-string p label)
       (for-each (lambda (x)
                   (put-string p (string-append " " (car x) " " (ms-text (cdr x)))))
                 t)
       (put-string p "\n"))))

  ;; The first n lines of text, and a count of the rest.
  (define (head-lines text n)
    (let ([ls (split-lines text)])
      (if (<= (length ls) n)
          text
          (string-append (join-with (list-head ls n) "\n")
                         "\n... (" (number->string (- (length ls) n)) " more lines)\n"))))

  ;; The first line of text.
  (define (first-line text)
    (let ([ls (split-lines text)])
      (if (null? ls) "" (car ls)))))
