;;; The YCHR programs of the run (spec §6.5): what the library exports to a
;;; Scheme file that imports `(ychr generated P)` — the session maker `P`, each
;;; exported constraint of the program as `MOD:NAME/ARITY`, and the short names
;;; the library exports and the explorer leaves plain.
;;;
;;; A program is a directory whose base name some Scheme file of the run imports
;;; as `(ychr generated P)`. The build names a group after its directory
;;; (`CHR_PROG := checker` in the root Makefile), and an import is what a
;;; program answers, so a directory nothing imports is no program: this offers
;;; one program per directory of the run's `.chr` files as candidates, and
;;; (code-explorer scheme-index)'s `index-add-programs!` keeps the ones the
;;; run's imports name. A program is made of its directory's `.chr` files and
;;; the repo's `chr/`, which every group sees. Nothing here reads `build/gen`:
;;; the generated library there is what a test compares this against, never an
;;; input (D10).
;;;
;;; The names are made from the same declarations the `.chr` pages are drawn
;;; from (code-explorer chr-decl), so a name's anchor is the one its declaration
;;; minted and no page computes one again (§4.4).
(library (code-explorer chr-program)
  (export
    ;; The run's programs, one per directory, each with the name the build
    ;; gives it
    build-programs
    ;; Which of a name's programs a file means, and why it is a guess (§6.3)
    find-program)
  (import (chezscheme) (vhc std)
          (code-explorer note-lookup)
          (prefix (ychr ground-types cx_chr) cr:))

  #| Note [What a program's library exports]

  §6.5 gives `(ychr generated P)` three kinds of name:

  - the maker `P`, which is no constraint of any file: the build makes it, and
    it links to `P.chr`'s page when the program has one, else it is plain text;
  - each exported constraint of the program as `MOD:NAME/ARITY`, where MOD is
    any module of the program. The file is that module's own, and the anchor is
    the one the declaration minted, so a name never leaves the page that holds
    it (§4.4), and no lookup picks a file for it;
  - the short `NAME/ARITY` of a pair unique across the program, and YCHR's
    internal names. No Scheme file of the repo uses one, and the explorer does
    not resolve them: a use is the plain text a name of a library with no
    source is (§4.7), and a typo beside it is still a counted gap.

  So the exported constraints are the file's `:- chr_constraint` declarations
  that its `:- module` list names, and no others: a program's library exports
  what its modules export. A module YCHR compiles from its own `libraries/` is
  in no group's directory, so its `MOD:` names are not offered at all (§4.7) —
  that is why the name is `MOD:NAME/ARITY` of a run's module and never a walk
  of every `.chr` file of the repo.

  The short names are computed here, not copied from YCHR's list: "unique in
  the program" is the rule §6.5 states, and it is a fact of the declarations
  the table holds.
  |#

  ;;; The table

  ;; The run's programs, one per directory of its `.chr` files, in path order
  ;; (Note [A program is a directory] in (ychr ground-types cx_chr)):
  ;; candidates, because a directory is a program only when an import names it,
  ;; and the index is what knows the imports. The table keyed by the name the
  ;; build gives each is the Scheme index's, since two directories of one name
  ;; are two programs and the importing file decides which it means (§6.3): the
  ;; list here is what it keys. by-path is the run's `.chr` files by path, which
  ;; is where a program's modules are read from — the `.chr` index has read them
  ;; once already.
  (define (build-programs chr-paths by-path)
    (map (lambda (dir) (make-program-of (base-name dir) dir chr-paths by-path))
         (program-dirs chr-paths)))

  ;; The directories the run's `.chr` files are in, each once, in path order:
  ;; the candidates of a program, before their modules are read (Note [A
  ;; program is a directory] in (ychr ground-types cx_chr)).
  (define (program-dirs chr-paths)
    (let loop ([rest chr-paths] [done '()])
      (cond
        [(null? rest) (reverse done)]
        [else
         (let ([dir (dir-of (car rest))])
           (if (some? (memp (lambda (other) (string=? other dir)) done))
               (loop (cdr rest) done)
               (loop (cdr rest) (cons dir done))))])))

  ;; One program of a directory, built (§6.5, and the record's own doc in
  ;; (ychr ground-types cx_chr)).
  (define (make-program-of name dir chr-paths by-path)
    (let ([modules (program-modules dir chr-paths by-path)])
      (cr:make-program name dir (maker-file name dir by-path) modules
                       (short-names modules))))

  ;; The file a program's maker links to (§6.5): `P.chr` in the program's
  ;; directory, or none when the run has no such file and the maker stays plain
  ;; text.
  (define (maker-file name dir by-path)
    (let ([path (join dir (string-append name ".chr"))])
      (if (hashtable-contains? by-path path) (some path) none)))

  ;;; A program's modules

  ;; The modules a program is made of (§6.5): its directory's `.chr` files and
  ;; the repo's `chr/`, which every group of the build sees, in path order. A
  ;; file is a module only when its base name is the module it declares, the
  ;; rule the `.chr` index's libraries follow (Note [A module's file and a
  ;; module's name] in (code-explorer chr-index)): the anchor a name carries is
  ;; the one that file's declaration minted, so the file and the name cannot
  ;; disagree.
  (define (program-modules dir chr-paths by-path)
    (let loop ([rest chr-paths] [done '()])
      (cond
        [(null? rest) (reverse done)]
        [else
         (let* ([path (car rest)]
                [where (dir-of path)])
           (if (or (string=? where dir) (string=? where "chr"))
               (let ([info (hashtable-lookup by-path path)])
                 (if info
                     (let ([module (declared-module path info)])
                       (loop (cdr rest)
                             (if module
                                 (cons (build-module module path info) done)
                                 done)))
                     (loop (cdr rest) done)))
               (loop (cdr rest) done)))])))

  ;; The module the file declares, or none when it declares none or its base
  ;; name is another module's.
  (define (declared-module path info)
    (let ([module (cr:chr_info-module info)])
      (if (and module (string=? (base-name path) (string-append module ".chr")))
          (some module)
          none)))

  ;; One module of a program: the module, its file, the names its exported
  ;; constraints offer, and the same names by lookup — the shape a schema
  ;; library has, so that a program's module and a `(ychr ground-types M)` are
  ;; read the same way (cx_chr's `schema_module`).
  (define (build-module module path info)
    (let ([names (constraint-names module info)])
      (cr:make-schema_module module path names (name-table names))))

  ;; The names one module offers a program (§6.5): `MOD:NAME/ARITY` for each
  ;; constraint its export list names, in file order, each with the anchor its
  ;; declaration minted and the words its tooltip opens with (G5). A constraint
  ;; the list does not name is the module's own and no name the library
  ;; exports.
  (define (constraint-names module info)
    (let loop ([rest (cr:chr_info-declarations info)] [done '()])
      (cond
        [(null? rest) (reverse done)]
        [else
         (let ([decl (car rest)])
           (loop (cdr rest)
                 (if (exported-constraint? decl)
                     (let ([name (constraint-name module decl)])
                       (if name (cons name done) done))
                     done)))])))

  ;; Is decl a constraint the file's export list names?
  (define (exported-constraint? decl)
    (and (cr:dk_constraint? (cr:declaration-kind decl))
         (cr:declaration-exported decl)))

  ;; One constraint as the name the library offers (§6.5), or none for a
  ;; declaration with no anchor, which the run's `.chr` files always have.
  (define (constraint-name module decl)
    (let* ([label (with-arity (cr:declaration-name decl) (cr:declaration-arity decl))]
           [anchor (cr:declaration-anchor decl)])
      (if anchor
          (some (cr:make-schema_name (string-append module ":" label) anchor
                                     (string-append "constraint " label)))
          none)))

  ;; name/arity, the spelling §6.2 gives a constraint (§6.5's `NAME/ARITY`).
  (define (with-arity name arity)
    (string-append name "/" (number->string arity)))

  ;; One name per entry, keyed by the name: a module does not declare one
  ;; constraint's name twice, and YCHR refuses a schema where it does.
  (define (name-table names)
    (let ([table (make-hashtable string-hash string=?)])
      (for-each (lambda (entry)
                  (hashtable-set! table (cr:schema_name-name entry) entry))
                names)
      table))

  ;;; The short names

  ;; The short names a program's library also exports (§6.5): the `NAME/ARITY`
  ;; half of its `MOD:NAME/ARITY` names, one per pair no two modules of the
  ;; program offer, in the program's order. A name that two modules offer is no
  ;; short name at all: the library has no one name for it.
  (define (short-names modules)
    (let ([labels (all-labels modules)])
      (filter (lambda (label) (= 1 (count-label labels label))) labels)))

  ;; The `NAME/ARITY` half of every name of every module, in the program's
  ;; order.
  (define (all-labels modules)
    (if (null? modules)
        '()
        (append (map (lambda (name) (short-label (cr:schema_name-name name)))
                     (cr:schema_module-names (car modules)))
                (all-labels (cdr modules)))))

  ;; The `NAME/ARITY` half of a `MOD:NAME/ARITY` name: what follows its first
  ;; `:`.
  (define (short-label name)
    (let loop ([i 0])
      (cond
        [(= i (string-length name)) name]
        [(char=? (string-ref name i) #\:)
         (substring name (+ i 1) (string-length name))]
        [else (loop (+ i 1))])))

  ;; How many entries of labels are label.
  (define (count-label labels label)
    (fold-left (lambda (n other) (if (string=? other label) (+ n 1) n)) 0 labels))

  ;;; Which program a file means

  ;; The one of a name's programs that the file at importer means, and why it
  ;; is a guess (§6.5, §6.3): the directory §6.3's third step picks, which is
  ;; the program in it. Gives the program and the reason, or two nones.
  (define (find-program importer programs)
    (let-values ([(dir guess) (program-dir-of importer (map cr:program-dir programs))])
      (if dir
          (values (find (lambda (program) (string=? (cr:program-dir program) dir))
                        programs)
                  guess)
          (values none none)))))
