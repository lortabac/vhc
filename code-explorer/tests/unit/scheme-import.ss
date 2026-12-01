;;; Tests for (code-explorer scheme-import): the file a library name points
;;; at, and what an `(import ...)` form brings in (spec §5.4). The
;;; interfaces are values built here, so no file is read, and a name
;;; compares as its name and where it comes from, never as a record.
(import (chezscheme) (code-explorer scheme-import) (code-explorer scheme-read)
        (code-explorer tests harness) (vhc std) (vhc match)
        (prefix (ychr ground-types cx_scheme) cs:))

;;; Views

;; A library name as the checks compare it: its parts.
(define (parts-view library)
  (cs:library_name-parts library))

;; One imported name as the checks compare it: its name, from which library
;; and where, or outside.
(define (name-view entry)
  (match entry
    [(cs:imported_from name library path anchor)
     (list name 'from (parts-view library) path anchor)]
    [(cs:imported_outside name library) (list name 'outside (parts-view library))]))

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
                     exports))

;; The interface of a program: no library name and no export list (spec §5.2).
(define (program-interface path)
  (cs:make-interface path none '() '()))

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

(check-equal! "scheme-import: only keeps the names it lists, and names the rest excluded"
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
