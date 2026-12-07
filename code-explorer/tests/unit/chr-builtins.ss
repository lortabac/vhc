;;; Tests for (code-explorer chr-builtins): YCHR's own names (spec §6.3's
;;; miss rule) — the prelude's, which every module has, and one list per
;;; library, which a module has only when it imports it.
;;;
;;; The count of each list is pinned (56, 29 and 4 names), so a name added to
;;; one or dropped from it fails here; a name swapped for another of the same
;;; arity does not. One check reads a real file's `use_module`s, so the
;;; spelling `library(L)` is the parser's and not the test's, and another asks
;;; that every library the run's `.chr` files import has a table.
;;;
;;; Everything is local to the let: run.ss loads every test file into one
;;; process over one body, so a top-level define here would shadow another
;;; file's, and a `let` body defines before it checks.
(import (chezscheme) (code-explorer text) (code-explorer chr-builtins)
        (code-explorer chr-read) (code-explorer chr-decl)
        (code-explorer chr-index) (code-explorer tests harness) (vhc std)
        (prefix (ychr ground-types cx_chr) cr:))

(let ()

  ;;; Views and readers

  ;; The imports of a file that says these `use_module`s: the module name an
  ;; import spells, no list, and no entries (code-explorer chr-decl).
  (define (imports-of libraries)
    (map (lambda (library) (cr:make-chr_import library #f '())) libraries))

  ;; The imports of a `.chr` file of the repo, as the run reads them.
  (define (imports-of-file path)
    (let ([text (read-file->string path)])
      (cr:chr_info-imports (chr-info text (read-chr text) path))))

  ;; The `library(...)` imports of a `.chr` file of the repo.
  (define (library-imports-of path)
    (filter
     (lambda (import)
       (starts-with? (cr:chr_import-module import) "library("))
     (imports-of-file path)))

  ;; Every path git lists: the run's file list (spec §12).
  (define (tracked-paths!)
    (let ([status (system (string-append
                           "git -c core.quotePath=false ls-files > "
                           "build/explorer-chr-builtins-files.txt"))])
      (if (= 0 status)
          (filter (lambda (path) (> (string-length path) 0))
                  (split-lines
                   (read-file->string "build/explorer-chr-builtins-files.txt")))
          '())))

  ;; Does path name a YCHR file?
  (define (chr-path? path)
    (let ([len (string-length path)])
      (and (>= len 4) (string=? (substring path (- len 4) len) ".chr"))))

  ;;; The tables the checks ask

  ;; The three lists, read from this repo.
  (define builtins (build-builtins "."))

  ;; The imports of a file of the repo that says them: checker/ty_print.chr
  ;; imports `lists` and `strings`, and checker/unify.chr `lists` only.
  (define lists-imports (imports-of '("library(lists)")))
  (define strings-imports (imports-of '("library(strings)")))
  (define maybe-imports (imports-of '("library(maybe)")))
  (define ty-print-imports (imports-of-file "checker/ty_print.chr"))
  (define unify-imports (imports-of-file "checker/unify.chr"))

  ;; A root with no `data/`: the fixture tree has a `code-explorer/`, and no
  ;; `code-explorer/data/` under it.
  (define no-data-root "code-explorer/tests/fixtures/tree")
  (define empty-builtins (build-builtins no-data-root))

  ;; Every `library(L)` the run's `.chr` files import, with the file that
  ;; imports it, in path order.
  (define library-imports
    (fold-left
     (lambda (acc path)
       (append acc (map (lambda (import) (pair path (cr:chr_import-module import)))
                        (library-imports-of path))))
     '()
     (filter chr-path? (tracked-paths!))))

  ;;; How many names each file holds

  (check-equal! "data/ychr-prelude-names.txt holds 56 names"
                56 (prelude-name-count builtins))
  (check-equal! "data/ychr-lists-names.txt holds 29 names"
                29 (library-name-count builtins "library(lists)"))
  (check-equal! "data/ychr-strings-names.txt holds 4 names"
                4 (library-name-count builtins "library(strings)"))

  ;;; The prelude: every module's, with no import to ask about

  (check! "prelude: max/2 is a builtin"
          (prelude-builtin? builtins "max" 2))
  (check! "prelude: writeln/1 is a builtin, the file's last name"
          (prelude-builtin? builtins "writeln" 1))
  (check! "prelude: an operator's name is a builtin with its quotes off"
          (prelude-builtin? builtins "*" 2))
  (check! "prelude: max/1 is not a builtin, the arity is the key"
          (not (prelude-builtin? builtins "max" 1)))
  (check! "prelude: length/1 is no prelude name, it is lists'"
          (not (prelude-builtin? builtins "length" 1)))
  (check! "a goal with no import is answered the prelude's name"
          (builtin? builtins '() "writeln" 1))

  ;;; A library: only the importing module's

  (check! "lists: length/1 is a builtin of a file importing lists"
          (builtin? builtins lists-imports "length" 1))
  (check! "lists: maplist/2 is a builtin of a file importing lists"
          (builtin? builtins lists-imports "maplist" 2))
  (check! "lists: cons/2 is a builtin of a file importing lists"
          (builtin? builtins lists-imports "cons" 2))
  (check! "lists: foldl/3 is a builtin of a file importing lists"
          (builtin? builtins lists-imports "foldl" 3))
  (check! "lists: zip_with/3 is a builtin, the file's last name"
          (builtin? builtins lists-imports "zip_with" 3))
  (check! "strings: string_upper/1 is a builtin, the file's last name"
          (builtin? builtins strings-imports "string_upper" 1))
  (check! "a strings name is not answered without its import"
          (not (builtin? builtins lists-imports "string_length" 1)))
  (check! "a strings name is not answered by no import at all"
          (not (builtin? builtins '() "string_length" 1)))
  (check! "a lists name is not answered by the strings import"
          (not (builtin? builtins strings-imports "length" 1)))

  ;;; A file of the repo's own imports

  (check! "checker/ty_print.chr: length/1 is a builtin, it imports lists"
          (builtin? builtins ty-print-imports "length" 1))
  (check! "checker/ty_print.chr: string_upper/1 is a builtin, it imports strings"
          (builtin? builtins ty-print-imports "string_upper" 1))
  (check! "checker/unify.chr: length/1 is a builtin, it imports lists"
          (builtin? builtins unify-imports "length" 1))
  (check! "checker/unify.chr: string_upper/1 is no builtin, it imports no strings"
          (not (builtin? builtins unify-imports "string_upper" 1)))

  ;;; The seven reserved names: no file and no import needed

  (check! "reserved: true/0 is a builtin with no import"
          (builtin? builtins '() "true" 0))
  (check! "reserved: quote/1 is a builtin with no import"
          (builtin? builtins '() "quote" 1))
  (check! "reserved: tell/3 is a builtin, a name matched with no arity"
          (builtin? builtins '() "tell" 3))
  (check! "reserved: is/2 is no builtin, an operator is no name"
          (not (builtin? builtins '() "is" 2)))

  ;;; A library no table carries: §6.3 names lists and strings, not this one

  (check! "a library no table carries answers none of its names"
          (not (library-builtin? builtins "library(maybe)" "just" 1)))
  (check! "a library no table carries answers nothing even when imported"
          (not (builtin? builtins maybe-imports "just" 1)))

  ;;; Every library the run's files import has a table

  (check! "the run's .chr files import a library"
          (> (length library-imports) 0))
  (check-equal! "every library(L) the run's .chr files import has a table"
                '()
                (filter (lambda (entry)
                          (= 0 (library-name-count builtins (snd entry))))
                        library-imports))

  ;;; A root with no `data/`: empty tables and no error

  (check! "no data/: no prelude name"
          (not (prelude-builtin? empty-builtins "max" 2)))
  (check! "no data/: no library name"
          (not (library-builtin? empty-builtins "library(lists)" "length" 1)))
  (check! "no data/: no library name even when the import is there"
          (not (builtin? empty-builtins lists-imports "length" 1)))
  (check! "no data/: a reserved name still answers"
          (builtin? empty-builtins '() "true" 0))
  (check! "no data/: the index still builds, with empty tables"
          (not (prelude-builtin? (chr-index-builtins
                                  (build-chr-index no-data-root '()))
                                 "max" 2)))
  (check! "the index carries the lists of the root it was built from"
          (prelude-builtin? (chr-index-builtins (build-chr-index "." '()))
                            "max" 2)))
