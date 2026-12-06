;;; Tests for (code-explorer scheme-import): the file a library name points
;;; at, and what an `(import ...)` form brings in (spec §5.4) — from a
;;; library's export list, or from a schema module's §6.4 names (§5.5). The
;;; interfaces are values built here and no Scheme file is read; the one
;;; section that reads a file reads a fixture `.chr` through chr-index, which
;;; is where a schema library comes from. A name compares as its name and
;;; where it comes from, never as a record.
(import (chezscheme) (code-explorer scheme-import)
        (code-explorer note-lookup) (code-explorer scheme-read)
        (code-explorer chr-index)
        (code-explorer tests harness) (vhc std) (vhc match)
        (prefix (ychr ground-types cx_scheme) cs:)
        (prefix (ychr ground-types cx_chr) cr:))

;;; Views

;; A library name as the checks compare it: its parts.
(define (parts-view library)
  (cs:library_name-parts library))

;; One imported name as the checks compare it: its name, from which library
;; and where, outside, or a generated name with the words its page shows.
(define (name-view entry)
  (match entry
    [(cs:imported_from name library path anchor)
     (list name 'from (parts-view library) path anchor)]
    [(cs:imported_outside name library) (list name 'outside (parts-view library))]
    [(cs:imported_generated name library path anchor label _)
     (list name 'generated (parts-view library) path anchor label)]))

;; A guess reason as the checks compare it, #f for no guess (§6.3).
;; Every constructor of the type is here, so a new reason fails a check rather
;; than the matcher.
(define (guess-view reason)
  (if reason
      (match reason
        [(cr:guess_third_step count) (list 'third-step count)]
        [(cr:guess_ambiguous) 'ambiguous]
        [(cr:guess_note_elsewhere) 'note-elsewhere]
        [(cr:guess_one_top_level) 'one-top-level])
      #f))

;; The guess of an entry, #f for the two kinds that never have one.
(define (entry-guess entry)
  (match entry
    [(cs:imported_generated _ _ _ _ _ guess) (guess-view guess)]
    [else #f]))

;; One whole library as the checks compare it: its parts and its prefix.
(define (open-view entry)
  (list (parts-view (cs:open_library-library entry)) (cs:open_library-prefix entry)))

;; What an import brings in, as the checks compare it: the names, the
;; libraries it takes whole, and the names it asked for and did not get.
(define (names-view imported)
  (list (map name-view (cs:imported_names-names imported))
        (map open-view (cs:imported_names-open imported))
        (cs:imported_names-excluded imported)))

;; The forms of a text. Every fixture here is one form.
(define (forms-of text)
  (match (read-scheme text)
    [(cs:read_ok _ forms) forms]
    [(cs:read_failed _) (error 'forms-of "unreadable fixture")]))

;; The forms of a text that is an `(import ...)` form, which is what an
;; `(import ...)` body would be.
(define (import-form text)
  (car (forms-of text)))

;;; The interfaces

;; The interface of a library with an export list: its path, its name and
;; the names it exports, each with its own anchor.
(define (library-interface-of path parts exports)
  (cs:make-interface path
                     (some (cs:make-library_name parts))
                     (map (lambda (name) (cs:make-export name path
                                                        (string-append "def:" name)))
                          exports)
                     exports
                     '()))

;; The interface of a program: no library name and no export list (spec §5.2).
(define (program-interface path)
  (cs:make-interface path none '() '() '()))

;; Two libraries the import specs below use.
(define std (library-interface-of "vhc/std.sls" '("vhc" "std")
                                  '("pair" "fst" "snd")))
(define keywords (library-interface-of "checker/keywords.sls" '("checker" "keywords")
                                      '("runtime-keywords")))

(define env (import-env-of (list std keywords)))

;; What an `(import ...)` form of a file at x/user.sls brings in.
(define (bindings-of text)
  (import-bindings env "x/user.sls" (import-form text)))

;; The import forms the checks below reuse, so that a long one is written
;; once.
(define only-pair "(import (only (vhc std) pair))")
(define renaming-missing "(import (rename (only (vhc std) pair) (nope n)))")
(define nested "(import (prefix (rename (only (vhc std) pair) (pair p)) q:))")
(define shapes "(import (prefix (ychr ground-types shapes) sh:))")
(define open-and-shapes "(import (rnrs) (prefix (ychr ground-types shapes) sh:))")

;; What those imports make of a name, as the checks compare it.
(define (owner-of text name)
  (let ([entry (import-owner (bindings-of text) name)])
    (if entry (name-view entry) 'unresolved)))

;;; A library against a program

;; Every name the library exports, in header order.
(check-equal! "scheme-import: a library brings in every name it exports"
              (list (list (list "pair" 'from '("vhc" "std") "vhc/std.sls" "def:pair")
                          (list "fst" 'from '("vhc" "std") "vhc/std.sls" "def:fst")
                          (list "snd" 'from '("vhc" "std") "vhc/std.sls" "def:snd"))
                    '()
                    '())
              (names-view (bindings-of "(import (vhc std))")))

;; A file with no export list brings in nothing: there is nothing to name.
(check-equal! "scheme-import: a file with no export list brings in nothing"
              (list '() '() '())
              (names-view
               (import-bindings (import-env-of (list (program-interface "x/p.sls")))
                                "x/user.sls"
                                (import-form "(import (x p))"))))

;; Two specs, one after the other, in the form's order.
(check-equal! "scheme-import: two specs bring in their names in order"
              (list (list "pair" 'from '("vhc" "std") "vhc/std.sls" "def:pair")
                    (list "runtime-keywords" 'from '("checker" "keywords")
                          "checker/keywords.sls" "def:runtime-keywords"))
              (map name-view
                   (cs:imported_names-names
                    (bindings-of "(import (only (vhc std) pair)
                                          (only (checker keywords) runtime-keywords))"))))

;;; only, except, prefix and rename

(check-equal! "scheme-import: only keeps the names it lists, and excludes the ones it did not get"
              (list (list (list "pair" 'from '("vhc" "std") "vhc/std.sls" "def:pair"))
                    '()
                    (list "missing"))
              (names-view (bindings-of "(import (only (vhc std) pair missing))")))

(check-equal! "scheme-import: only's names resolve and a name it leaves out does not"
              (list (list "pair" 'from '("vhc" "std") "vhc/std.sls" "def:pair")
                    'unresolved)
              (list (owner-of "(import (only (vhc std) pair))" "pair")
                    (owner-of "(import (only (vhc std) pair))" "fst")))

;; What an `except` drops is excluded, so that no import of the file claims
;; it any more (§4.7).
(check-equal! "scheme-import: except drops the names it lists"
              (list (list (list "pair" 'from '("vhc" "std") "vhc/std.sls" "def:pair")
                          (list "snd" 'from '("vhc" "std") "vhc/std.sls" "def:snd"))
                    '()
                    (list "fst"))
              (names-view (bindings-of "(import (except (vhc std) fst))")))

(check-equal! "scheme-import: except's names are gone and the rest resolve"
              (list 'unresolved
                    (list "snd" 'from '("vhc" "std") "vhc/std.sls" "def:snd"))
              (list (owner-of "(import (except (vhc std) fst))" "fst")
                    (owner-of "(import (except (vhc std) fst))" "snd")))

(check-equal! "scheme-import: prefix puts its prefix on every name"
              (list (list (list "s:pair" 'from '("vhc" "std") "vhc/std.sls" "def:pair"))
                    '()
                    '())
              (names-view (bindings-of "(import (prefix (only (vhc std) pair) s:))")))

(check-equal! "scheme-import: a prefixed name resolves and the bare one does not"
              (list (list "s:pair" 'from '("vhc" "std") "vhc/std.sls" "def:pair")
                    'unresolved)
              (list (owner-of "(import (prefix (only (vhc std) pair) s:))" "s:pair")
                    (owner-of "(import (prefix (only (vhc std) pair) s:))" "pair")))

(check-equal! "scheme-import: rename puts a name under its new name"
              (list (list (list "pr" 'from '("vhc" "std") "vhc/std.sls" "def:pair")
                          (list "fst" 'from '("vhc" "std") "vhc/std.sls" "def:fst")
                          (list "snd" 'from '("vhc" "std") "vhc/std.sls" "def:snd"))
                    '()
                    (list "pair"))
              (names-view (bindings-of "(import (rename (vhc std) (pair pr)))")))

(check-equal! "scheme-import: a renamed name resolves and its old name does not"
              (list (list "pr" 'from '("vhc" "std") "vhc/std.sls" "def:pair")
                    'unresolved)
              (list (owner-of "(import (rename (vhc std) (pair pr)))" "pr")
                    (owner-of "(import (rename (vhc std) (pair pr)))" "pair")))

(check-equal! "scheme-import: a rename of a name the library does not export is excluded"
              (list (list (list "pair" 'from '("vhc" "std") "vhc/std.sls" "def:pair"))
                    '()
                    (list "nope"))
              (names-view (bindings-of renaming-missing)))

;; The four operations nested: the only set first, then the rename, then the
;; prefix. The name a use sees is the outermost, and the anchor stays the
;; library's own.
(check-equal! "scheme-import: prefix over rename over only"
              (list (list "q:p" 'from '("vhc" "std") "vhc/std.sls" "def:pair")
                    'unresolved)
              (list (owner-of nested "q:p") (owner-of nested "p")))

;;; for

;; A `for` wrapper is dropped: its levels are no names, and the spec inside
;; it is the import.
(check-equal! "scheme-import: a for wrapper is dropped"
              (list (names-view (bindings-of "(import (vhc std))"))
                    (owner-of "(import (for (only (vhc std) pair) run expand))" "pair"))
              (list (names-view (bindings-of "(import (for (vhc std) run expand))"))
                    (list "pair" 'from '("vhc" "std") "vhc/std.sls" "def:pair")))

;;; Libraries with no file in the repo

;; The library itself is open: any name may come from it, and that is all
;; the form says (spec §4.7).
(check-equal! "scheme-import: a library with no file is open"
              (list '() (list (list '("rnrs") #f)) '())
              (names-view (bindings-of "(import (rnrs))")))

(check-equal! "scheme-import: any name of an open library is outside"
              (list (list "car" 'outside '("rnrs"))
                    'unresolved)
              (list (owner-of "(import (rnrs))" "car")
                    (owner-of "(import (only (rnrs) car))" "cdr")))

;; A set over a library with no file spells its names: those are the only
;; ones the form can bring in.
(check-equal! "scheme-import: only over a library with no file spells the names"
              (list (list (list "car" 'outside '("rnrs"))
                          (list "display" 'outside '("rnrs")))
                    '()
                    '())
              (names-view (bindings-of "(import (only (rnrs) car display))")))

;; A prefix is the one thing a form can say of a library with no file: the
;; prefixed name is its, and the bare one is nobody's.
(check-equal! "scheme-import: a prefix over a library with no file is open with a prefix"
              (list '() (list (list '("ychr" "ground-types" "shapes") "sh:")) '())
              (names-view (bindings-of shapes)))

(check-equal! "scheme-import: a prefixed name of a library with no file is outside"
              (list (list "sh:dot" 'outside '("ychr" "ground-types" "shapes"))
                    'unresolved)
              (list (owner-of shapes "sh:dot") (owner-of shapes "dot")))

;; A prefix claims its names before a library taken whole claims the rest:
;; the corpus imports both, and `sh:dot` is no name of `(rnrs)`.
(check-equal! "scheme-import: except takes a name away from a library with no file"
              (list (list "display" 'outside '("rnrs"))
                    'unresolved)
              (list (owner-of "(import (except (rnrs) car))" "display")
                    (owner-of "(import (except (rnrs) car))" "car")))

(check-equal! "scheme-import: a rename takes its old name away"
              (list (list "cdr" 'outside '("rnrs"))
                    'unresolved)
              (list (owner-of "(import (rename (rnrs) (car cdr)))" "cdr")
                    (owner-of "(import (rename (rnrs) (car cdr)))" "car")))

(check-equal! "scheme-import: only leaves out a name the library has not got"
              (list (list "pair" 'from '("vhc" "std") "vhc/std.sls" "def:pair")
                    'unresolved)
              (list (owner-of "(import (only (vhc std) pair missing))" "pair")
                    (owner-of "(import (only (vhc std) pair missing))" "missing")))

;; The longest matching prefix claims a name, not the first of them: two
;; generated libraries can both end in `:`, and a name belongs to the one
;; whose prefix it starts with in full.
(check-equal! "scheme-import: the longest prefix claims the name"
              (list (list "core:ty:x" 'outside '("ychr" "ground-types" "ty"))
                    (list "core:x" 'outside '("ychr" "ground-types" "core")))
              (list (owner-of "(import (prefix (ychr ground-types core) core:)
                                       (prefix (ychr ground-types ty) core:ty:))"
                              "core:ty:x")
                    (owner-of "(import (prefix (ychr ground-types core) core:)
                                       (prefix (ychr ground-types ty) core:ty:))"
                              "core:x")))

;; A version list and a `library` wrapper are how R6RS writes a library
;; name: `(rnrs base (6))` is `(rnrs base)` and `(library (rnrs lists))` is
;; `(rnrs lists)` (§5.4).
(check-equal! "scheme-import: a version list and a library wrapper are read"
              (list (list "car" 'outside '("rnrs" "base"))
                    (list "assq" 'outside '("rnrs" "lists")))
              (list (owner-of "(import (rnrs base (6)))" "car")
                    (owner-of "(import (library (rnrs lists)))" "assq")))

;; A prefix wins over a library taken whole: the corpus imports both, and
;; `sh:dot` is no name of `(rnrs)`.
(check-equal! "scheme-import: a prefix wins over a library taken whole"
              (list (list "sh:dot" 'outside '("ychr" "ground-types" "shapes"))
                    (list "car" 'outside '("rnrs")))
              (list (owner-of open-and-shapes "sh:dot")
                    (owner-of open-and-shapes "car")))

;;; A schema library (spec §5.5, §6.4)

;; The names §6.4 generates for `tests/unit/chr/shapes.chr`, as the run makes
;; them: the chr index over that one file, and its library in the env's table
;; under the module's name — the shape scheme-index's
;; index-add-schema-modules! fills in the real run.
(define (env-of-schemas libraries)
  (let ([env (import-env-of '())])
    (for-each
     (lambda (library)
       (let* ([module (cr:schema_module-module library)]
              [old (hashtable-lookup (cs:import_env-schemas env) module)])
         (hashtable-set! (cs:import_env-schemas env) module
                         (cons library (if old old '())))))
     (reverse libraries))
    env))

;; The names §6.4 generates for `tests/unit/chr/shapes.chr`, as the run makes
;; them: the chr index over that one file and its library in that table.
(define shapes-env
  (env-of-schemas (chr-schema-modules
                   (build-chr-index "." '("tests/unit/chr/shapes.chr")))))

;; One schema library built by hand: a module, the file its names were made
;; from, and the names, each with an anchor and a title of itself. A test that
;; needs one module's two files, or a file whose declarations mint no name, has
;; to write the record, because no fixture of the tree is one (F5, F15).
(define (library-of module path names)
  (let* ([entries (map (lambda (name)
                         (cr:make-schema_name name
                                              (string-append "def:" name)
                                              (string-append "type " name)))
                       names)]
         [table (make-hashtable string-hash string=?)])
    (for-each (lambda (entry)
                (hashtable-set! table (cr:schema_name-name entry) entry))
              entries)
    (cr:make-schema_module module path entries table)))

;; What a form of tests/unit/match.ss, a file under a test directory, brings
;; in: the module's file is a guess there (§6.3).
(define (shapes-bindings-of text)
  (import-bindings shapes-env "tests/unit/match.ss" (import-form text)))

;; The names of the first n entries, in order.
(define (names-of-first entries n)
  (let loop ([rest entries] [left n] [done '()])
    (cond
      [(or (= left 0) (null? rest)) (reverse done)]
      [else (loop (cdr rest) (- left 1)
                  (cons (imported-name-of (car rest)) done))])))

;; The last element of a list that has one.
(define (last-of items)
  (let loop ([rest items])
    (if (null? (cdr rest)) (car rest) (loop (cdr rest)))))

;; The entry of a list that goes by name, or none.
(define (named-entry entries name)
  (find (lambda (entry) (string=? (imported-name-of entry) name)) entries))

;; The 88 names the module offers behind a prefix — §6.4's 80 and the
;; constructors' own 8 (D44) — the first and the last of them, and what the
;; first one is: §6.4's `color-type?`, its anchor and the words its page shows
;; (G5). Every name is a generated entry, so none is an export of a `.sls`, and
;; the file §6.3 picks is a guess here.
(check-equal! "scheme-import: a schema library brings in §6.4's names"
              (list 88
                    (list "sh:color-type?" 'generated
                          '("ychr" "ground-types" "shapes")
                          "tests/unit/chr/shapes.chr" "def:color" "type color")
                    '("sh:color-type?" "sh:red" "sh:red?")
                    "sh:pt"
                    (list 'third-step 1))
              (let ([names (cs:imported_names-names (shapes-bindings-of shapes))])
                (list (length names)
                      (name-view (car names))
                      (names-of-first names 3)
                      (imported-name-of (last-of names))
                      (entry-guess (car names)))))

;; The names are in the file's own order, which is the order the four set
;; operations see: shapes.chr's 88 names start with the color type's predicate
;; and the point type's constructor, and the constructors' own names are the
;; last 8.
(check-equal! "scheme-import: a schema library's names keep the file's order"
              (list "sh:color-type?" "sh:red" "sh:red?" "sh:green" "sh:green?"
                    "sh:blue" "sh:blue?" "sh:point-type?" "sh:make-point" "sh:point?")
              (names-of-first
               (cs:imported_names-names (shapes-bindings-of shapes)) 10))

;; A constructor's own name is a name of the library too (D44): `sh:circle` is
;; a generated entry at the constructor's own anchor and with G5's words. It is
;; the name a `match` pattern's head spells, and §6.4's names alone leave it
;; unresolved.
(check-equal! "scheme-import: a schema library brings in a constructor's own name"
              (list (list "sh:circle" 'generated
                          '("ychr" "ground-types" "shapes")
                          "tests/unit/chr/shapes.chr" "def:circle"
                          "constructor circle(center :: point, r :: int) of type shape")
                    (list 'third-step 1))
              (let ([entry (named-entry
                            (cs:imported_names-names (shapes-bindings-of shapes))
                            "sh:circle")])
                (list (name-view entry) (entry-guess entry))))

;; `only` over a schema library: the one name the set lists and no other, so
;; nothing of the form claims the other 87 (§4.7). `excluded` holds the names
;; the set asked for and did not get, and it asked for one the module has, so
;; it is empty — as it is for a `.sls` library's `only` (the check above).
(check-equal! "scheme-import: only over a schema library brings in one name"
              (list (list "make-point" 'generated '("ychr" "ground-types" "shapes")
                          "tests/unit/chr/shapes.chr" "def:point:2"
                          "constructor point(x :: int, y :: int) of type point")
                    1
                    '())
              (let* ([imported (shapes-bindings-of
                                "(import (only (ychr ground-types shapes) make-point))")]
                     [names (cs:imported_names-names imported)])
                (list (name-view (car names))
                      (length names)
                      (cs:imported_names-excluded imported))))

;; `except` drops the one name and keeps the other 87, and the name is in
;; `excluded` so that nothing else of the file claims it.
(check-equal! "scheme-import: except over a schema library drops one name"
              (list 87 (list "make-point") #f)
              (let* ([imported (shapes-bindings-of
                                "(import (except (ychr ground-types shapes) make-point))")]
                     [names (cs:imported_names-names imported)])
                (list (length names)
                      (cs:imported_names-excluded imported)
                      (some? (named-entry names "make-point")))))

;; A rename puts a name under the word the file uses, keeps its file and its
;; words, and leaves the old spelling nobody's.
(check-equal! "scheme-import: a rename renames one name of a schema library"
              (list 88
                    (list "make-point")
                    (list "mp" 'generated '("ychr" "ground-types" "shapes")
                          "tests/unit/chr/shapes.chr" "def:point:2"
                          "constructor point(x :: int, y :: int) of type point"))
              (let* ([imported (shapes-bindings-of
                                "(import (rename (ychr ground-types shapes) (make-point mp)))")]
                     [names (cs:imported_names-names imported)])
                (list (length names)
                      (cs:imported_names-excluded imported)
                      (name-view (named-entry names "mp")))))

;; A module the run has no `.chr` for is the open library it always was, and a
;; library that is no schema module at all is unchanged: §5.5's shape is the
;; one the table answers.
(check-equal! "scheme-import: a module with no file is still an open library"
              (list (list '() (list (list '("ychr" "ground-types" "nosuch") #f)) '())
                    (list '() (list (list '("ychr" "runtime") #f)) '()))
              (list (names-view
                     (import-bindings shapes-env "tests/unit/x.ss"
                                      (import-form "(import (ychr ground-types nosuch))")))
                    (names-view
                     (import-bindings shapes-env "tests/unit/x.ss"
                                      (import-form "(import (ychr runtime))")))))

;; One module's two `.chr` files make two libraries, and a name never leaves the
;; file it was made from (§5.5): `checker/dup.chr` answers the file importing
;; from `checker/`, `spikes/dup.chr` the one importing from `spikes/`, though
;; both files declare the module `dup`. No fixture of the tree has a pair like
;; this, so the records are built here (F15).
(define dup-env
  (env-of-schemas (list (library-of "dup" "checker/dup.chr" '("a-name"))
                        (library-of "dup" "spikes/dup.chr" '("b-name")))))

;; What one import of the module brings in, as the checks compare it.
(define (dup-names-of path)
  (map name-view
       (cs:imported_names-names
        (import-bindings dup-env path (import-form "(import (ychr ground-types dup))")))))

(check-equal! "scheme-import: a name never leaves the file it was made from"
              (list (list (list "a-name" 'generated '("ychr" "ground-types" "dup")
                                "checker/dup.chr" "def:a-name" "type a-name"))
                    (list (list "b-name" 'generated '("ychr" "ground-types" "dup")
                                "spikes/dup.chr" "def:b-name" "type b-name")))
              (list (dup-names-of "checker/use.ss")
                    (dup-names-of "spikes/use.ss")))

;; A file whose declarations mint no name is a library all the same, so its
;; name links to its page: `chr/scheme.chr` is opaque throughout and its
;; generated library is empty, where a library's *first entry* would have had
;; no file to read (D42, F5). `tests/unit/data/chr-dup/scheme.chr` is the same
;; module's second candidate, which the root's `chr/` wins over.
(check-equal! "scheme-import: a module whose .chr mints no name still has a file"
              (list '() "chr/scheme.chr")
              (let ([env (env-of-schemas
                          (chr-schema-modules
                           (build-chr-index "." '("chr/scheme.chr"
                                                  "tests/unit/data/chr-dup/scheme.chr"))))]
                    [library (cs:make-library_name '("ychr" "ground-types" "scheme"))])
                (list (library-bindings env "vhc/x.sls" library)
                      (library-source-file env "vhc/x.sls" library))))

;;; Which file a library is

;; Nearest first (D17): a file's own directory before its parents, and the
;; repo's own copy last.
(check-equal! "scheme-import: the nearest copy of a library wins"
              (list "x/vhc/std.sls" "vhc/std.sls" "x/vhc/std.sls" "x/vhc/std.sls")
              (let* ([near (library-interface-of "x/vhc/std.sls" '("vhc" "std")
                                                 '("pair"))]
                     [far (library-interface-of "vhc/std.sls" '("vhc" "std")
                                                '("pair"))]
                     [env (import-env-of (list near far))]
                     [library (cs:make-library_name '("vhc" "std"))]
                     [interface-path (lambda (path)
                                       (let ([iface (library-interface env path library)])
                                         (if iface (cs:interface-path iface) "none")))])
                (list (interface-path "x/user.ss") (interface-path "y/user.ss")
                      (interface-path "x/deep/user.ss")
                      (interface-path "x/y/deep/user.ss"))))

;; A library with no file is none, not a crash: every directory on the way
;; was tried.
(check! "scheme-import: a library with no file has no interface"
        (eq? (library-interface env "x/user.ss" (cs:make-library_name '("no" "such")))
             #f))

;;; The one-step follow of a re-export

;; A name the imports take from a library that exports it: the export says
;; which file and which anchor (spec §5.4).
(check-equal! "scheme-import: a name follows its import to the library's export"
              (list (list "pair" "vhc/std.sls" "def:pair")
                    'no-export)
              (let* ([imports (bindings-of "(import (vhc std))")]
                     [found (imported-definition env "x/user.ss" imports "pair")]
                     [missing (imported-definition env "x/user.ss" imports "nope")])
                (list (if found
                          (list (cs:export-name found) (cs:export-path found)
                                (cs:export-anchor found))
                          'no-export)
                      (if missing 'export 'no-export))))

;; A name a set brought in by its own name is followed the same way.
(check-equal! "scheme-import: a name an only set brings in follows too"
              (list "pair" "vhc/std.sls" "def:pair")
              (let ([found (imported-definition env "x/user.ss"
                                                (bindings-of only-pair)
                                                "pair")])
                (if found
                    (list (cs:export-name found) (cs:export-path found)
                          (cs:export-anchor found))
                    'no-export)))

;;; A program (spec §6.5)

;; The programs of the checker's group and the repo's `chr/`, and the one of the
;; makerless fixture: the names a `(ychr generated P)` import brings in are made
;; from their modules' exported constraints, and the index's programs table is
;; what an env of them holds (scheme-index's index-add-programs!).
(define checker-programs
  (chr-programs
   (build-chr-index "."
                    (list "checker/check_diag.chr" "checker/checker.chr"
                          "checker/check_schema.chr" "checker/cli.chr"
                          "checker/infer.chr" "checker/scope.chr"
                          "checker/sigs.chr" "checker/sx.chr" "checker/syn.chr"
                          "checker/ty.chr" "checker/ty_print.chr"
                          "checker/unify.chr" "checker/xpat.chr"
                          "chr/scheme.chr"))))

(define makerless-programs
  (chr-programs
   (build-chr-index "." (list "code-explorer/tests/unit/data/makerless/beta.chr"))))

;; An env whose programs table holds these programs, each name's list under it,
;; in path order: what the run's pass makes of the chr index's list.
(define (env-of-programs programs)
  (let ([env (import-env-of '())])
    (for-each
     (lambda (program)
       (let* ([name (cr:program-name program)]
              [old (hashtable-lookup (cs:import_env-programs env) name)])
         (hashtable-set! (cs:import_env-programs env) name
                         (append (if old old '()) (list program)))))
     programs)
    env))

;; The two programs, in one env.
(define programs-env (env-of-programs (append checker-programs makerless-programs)))

;; What an import of a file at path brings in, against that env.
(define (program-bindings-of path text)
  (import-bindings programs-env path (import-form text)))

;; What a program's import makes of one name, from the checker's group's place.
(define (owner-of-program text name)
  (let ([entry (import-owner (program-bindings-of "checker/session.sls" text) name)])
    (if entry (name-view entry) 'unresolved)))

;; A whole `(ychr generated checker)`, from a file beside the group: one
;; directory outside a test data directory is the program's, so no guess is
;; involved (§6.3).
(define whole-program "(import (ychr generated checker))")

;; The two names §6.5 spells, and the maker.
(define program-import
  "(import (only (ychr generated checker) checker sigs:tell_sigs/1 checker:check_library/4))")

;; The names of the checker's library: its 34 constraint names, the maker and
;; the 34 short names.
(check-equal! "scheme-import: a program brings in the maker and its names"
              (list 69
                    (list "checker" 'generated '("ychr" "generated" "checker")
                          "checker/checker.chr" #f "program checker"))
              (let ([names (cs:imported_names-names
                            (program-bindings-of "checker/session.sls" whole-program))])
                (list (length names) (name-view (car names)))))

;; The maker's entry is the page and no fragment (§6.5): no anchor, and no
;; guess, since the group's directory is the program's.
(check-equal! "scheme-import: the maker is a link to the page and no anchor"
              (list #f #f)
              (let ([entry (car (cs:imported_names-names
                                 (program-bindings-of "checker/session.sls" whole-program)))])
                (list (entry-guess entry) (cadddr (cdr (name-view entry))))))

;; The two names §6.5 spells, each with its own module's file and the anchor its
;; declaration minted.
(check-equal! "scheme-import: a program's names are its modules' declarations"
              (list (list "checker" 'generated '("ychr" "generated" "checker")
                          "checker/checker.chr" #f "program checker")
                    (list "sigs:tell_sigs/1" 'generated '("ychr" "generated" "checker")
                          "checker/sigs.chr" "def:tell_sigs/1" "constraint tell_sigs/1")
                    (list "checker:check_library/4" 'generated
                          '("ychr" "generated" "checker") "checker/checker.chr"
                          "def:check_library/4" "constraint check_library/4"))
              (let ([names (cs:imported_names-names
                            (program-bindings-of "checker/session.sls" program-import))])
                (list (name-view (car names))
                      (name-view (named-entry names "sigs:tell_sigs/1"))
                      (name-view (named-entry names "checker:check_library/4")))))

;; A whole import is no open library: the program answers every name it
;; exports, so nothing of the library is left to guess at (§4.7).
(check-equal! "scheme-import: a whole program import leaves no open library"
              (list #f '())
              (let ([imported (program-bindings-of "checker/session.sls" whole-program)])
                (list (null? (cs:imported_names-names imported))
                      (cs:imported_names-open imported))))

;; `only` keeps the names the program offers and excludes the ones it does not:
;; a typo beside a real name is a gap and the real name is not (the plan's test
;; 10, and its risk 1).
(check-equal! "scheme-import: only over a program keeps its names and excludes the rest"
              (list (list "checker:check_library/4")
                    (list "checker:chek_library/4"))
              (let ([imported
                     (program-bindings-of
                      "checker/session.sls"
                      "(import (only (ychr generated checker)
                                     checker:check_library/4 checker:chek_library/4))")])
                (list (map imported-name-of (cs:imported_names-names imported))
                      (cs:imported_names-excluded imported))))

;; Does str start with prefix?
(define (starts-with? str prefix)
  (and (>= (string-length str) (string-length prefix))
       (string=? (substring str 0 (string-length prefix)) prefix)))

;; The five files of the repo that import the program, and what their own
;; `only` sets leave out: nothing. A name the enumeration missed would be here,
;; as a counted gap on the report (the plan's risk 1).
(define program-importers
  (list "checker/session.sls" "tests/unit/infer.ss" "tests/unit/prims.ss"
        "tests/unit/sigs.ss" "tests/unit/ty.ss"))

;; The import form of a file, as the explorer's reader makes it: a `.sls` file's
;; is one of the items of its `(library …)` form, and a `.ss` test's is the form
;; itself.
(define (import-form-of-file path)
  (match (read-scheme (read-file->string path))
    [(cs:read_ok _ forms)
     (let ([form (car forms)])
       (if (import-form? form)
           form
           (let ([found (find import-form? (group-items-of form))])
             (if found found (error 'import-form-of-file path)))))]
    [(cs:read_failed _) (error 'import-form-of-file path)]))

;; Is form an `(import …)` group?
(define (import-form? form)
  (match form
    [(cs:group _ items _)
     (match items
       [(cons head _) (atom-named? head "import")]
       [else #f])]
    [else #f]))

;; The items of a group, or none for a form that is not one.
(define (group-items-of form)
  (match form
    [(cs:group _ items _) items]
    [else '()]))

;; Is form the atom text?
(define (atom-named? form text)
  (match form
    [(cs:atom tok) (string=? (cs:token-text tok) text)]
    [else #f]))

;; Every name those sets asked the program for, as the entries and the names
;; left out.
(define importer-results
  (map (lambda (path)
         (let ([imported (import-bindings programs-env path
                                          (import-form-of-file path))])
           (list path
                 (length (filter (lambda (entry)
                                   (starts-with? (imported-name-of entry) "checker:"))
                                 (cs:imported_names-names imported)))
                 (cs:imported_names-excluded imported))))
       program-importers))

(check-equal! "scheme-import: the repo's five program imports leave nothing out"
              (list (list "checker/session.sls" 1 '())
                    (list "tests/unit/infer.ss" 6 '())
                    (list "tests/unit/prims.ss" 1 '())
                    (list "tests/unit/sigs.ss" 3 '())
                    (list "tests/unit/ty.ss" 4 '()))
              importer-results)

;; A short name is `outside`: §6.5 has YCHR export it and the explorer not
;; resolve it, so a use of one is the plain text a sourceless library's name is
;; (§4.7). A `MOD:` name the program does not export, and a name no import
;; claims, are still unresolved.
(check-equal! "scheme-import: a short name is outside and an unknown one unresolved"
              (list (list "check_library/4" 'outside '("ychr" "generated" "checker"))
                    'unresolved
                    'unresolved)
              (list (owner-of-program whole-program "check_library/4")
                    (owner-of-program whole-program "checker:nothing/2")
                    (owner-of-program whole-program "no_such_name/1")))

;; A program with no `P.chr` offers its names all the same, and its maker is the
;; plain name of the library: `(ychr generated makerless)` has no
;; `makerless.chr` (§6.5).
(check-equal! "scheme-import: a maker with no P.chr is outside, its names are not"
              (list (list "makerless" 'outside '("ychr" "generated" "makerless"))
                    (list "beta:finish/0" 'generated
                          '("ychr" "generated" "makerless")
                          "code-explorer/tests/unit/data/makerless/beta.chr"
                          "def:finish/0" "constraint finish/0"))
              (let ([text "(import (ychr generated makerless))"])
                (list (owner-of-program text "makerless")
                      (owner-of-program text "beta:finish/0"))))

;; The file a program's library name links to: the maker's (§6.5), and none for
;; a library that is no program of the run.
(check-equal! "scheme-import: a program's library name links its maker file"
              (list "checker/checker.chr" #f)
              (list (library-source-file programs-env "checker/session.sls"
                                         (cs:make-library_name
                                          '("ychr" "generated" "checker")))
                    (library-source-file programs-env "checker/session.sls"
                                         (cs:make-library_name
                                          '("ychr" "generated" "h5")))))

;; The 69 names are the 34 the program exports, the maker and the 34 short
;; names, in that order: the maker first, then each module's names in path
;; order, and the short names after them (Note [A program is a directory] in
;; cx_chr.chr).
(check-equal! "scheme-import: a program's names come maker first, shorts last"
              (list "checker" "checker:check_library/4" "sigs:tell_sigs/1"
                    "unify_res/3")
              (let ([names (cs:imported_names-names
                            (program-bindings-of "checker/session.sls" whole-program))])
                (list (imported-name-of (car names))
                      (imported-name-of (car (cdr names)))
                      (imported-name-of (named-entry names "sigs:tell_sigs/1"))
                      (imported-name-of (last-of names)))))

