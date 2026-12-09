;;; The parts of tools/trunk-build.ss that are worth a unit test: the
;;; package db (Cabal's .conf text), the package order, the unit dir of
;;; a package, content hashes and the package stamp's key (D249,
;;; docs/backend.md "trunk-build").
(library (tests trunk)
  (export
    ;; The db
    make-pkg pkg-name pkg-id pkg-depends pkg-include-dirs pkg-modules pkg-conf
    pkg-external? conf-fields parse-conf read-db missing-modules
    ;; Order and unit dirs
    package-order unit-name-ok? unit-dir
    ;; Paths
    real-paths path-within?
    ;; Hashes
    sha256-files
    ;; The stamp
    make-key-input key-text stamp-path stamp-file-name output-lines
    ;; Compile results
    compile-status rss-kb)
  (import (chezscheme) (tests unit-util)
          (only (tests run-hs) run-capture-in sh-quote))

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
    (filter (lambda (m) (not (or (id-in? m have) (id-in? m virtual-modules))))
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

  ;; Is id one of ids?
  (define (id-in? id ids)
    (some? (memp (lambda (x) (string=? x id)) ids)))

  (define (some? x) (if x #t #f))

  ;; The packages in dependency order: a package comes after its deps.
  ;; When several are ready, the smallest id goes first (Kahn's
  ;; algorithm). Returns the list and #f, or '() and the problem. The
  ;; problems are a depends id with no package and a cycle, as in
  ;; Cabal's PackageIndex.
  (define (package-order pkgs)
    (let ([ids (map pkg-id pkgs)])
      (define (unknown p) (find (lambda (d) (not (id-in? d ids))) (pkg-depends p)))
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
        [(find (lambda (p) (for-all (lambda (d) (id-in? d done)) (pkg-depends p))) left)
         => (lambda (p)
              (loop (remq p left) (cons (pkg-id p) done) (cons p acc)))]
        [else
         (values '()
                 (string-append "a dependency cycle among "
                                (join-with (map pkg-id left) " ")))])))

  ;; Can s name a dir under CORE-DIR and OBJ-DIR? Not "", ".", ".." or
  ;; a name with a /.
  (define (unit-name-ok? s)
    (not (or (id-in? s '("" "." ".."))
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

  ;;; The stamp

  ;; What a package's key is made of (Note [Package stamp] in
  ;; tools/trunk-build.ss).
  ;;   root     the repo root (the current dir)
  ;;   runtime  the runtime hash, hex
  ;;   backend  (sha . path) of each .so of the build
  ;;   plugin   the plugin's sha, or #f: only a package with an
  ;;            overlay counts it (no overlay yet)
  ;;   deps     (unit . sha of its stamp file) of each dep with modules
  ;;   vcores   (module . sha) of each .vcore, sorted by module
  ;;   errors   (module . sha) of each .error, sorted by module
  (define-record-type key-input
    (fields root runtime backend plugin deps vcores errors)
    (sealed #t))

  ;; The key as text, one fact per line, so two keys can be diffed.
  ;; "store" in a vcore line is where the file comes from, as in the
  ;; module table's source column.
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
       (for-each (lambda (v) (line "vcore" (car v) "store" (cdr v))) (key-input-vcores k))
       (for-each (lambda (v) (line "error" (car v) (cdr v))) (key-input-errors k)))))

  ;; The stamp's name, in OBJ/<unit>.
  (define stamp-file-name "trunk-build.stamp")

  ;; The stamp of unit in obj.
  (define (stamp-path obj unit)
    (string-append obj "/" unit "/" stamp-file-name))

  ;; "output FILE SIZE MTIME" for the .so and .vbi of each module of
  ;; modules in obj/unit, one per line. #f when one is missing. The
  ;; stamp ends with them, so a file that another tool rewrote makes
  ;; the package stale.
  (define (output-lines obj unit modules)
    (let ([files (apply append
                        (map (lambda (m) (list (string-append m ".so")
                                               (string-append m ".vbi")))
                             modules))]
          [dir (string-append obj "/" unit "/")])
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

  ;; The max RSS in kB that /usr/bin/time -f %M wrote into file, or #f
  ;; when there is none (no /usr/bin/time). GNU time puts a "Command
  ;; exited ..." line first when the status is not 0.
  (define (rss-kb file)
    (let ([ls (if (file-exists? file) (split-lines (slurp file)) '())])
      (if (null? ls) #f (string->number (list-ref ls (- (length ls) 1)))))))
