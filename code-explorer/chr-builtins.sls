;;; YCHR's built-in names (spec §6.3's miss rule): the prelude's, which every
;;; module has, and one list per library, which a module has only when it
;;; imports it. Three `name/arity` files under `code-explorer/data/`, read
;;; once per run from the root the driver is given, the way
;;; (code-explorer scheme-index) reads `(chezscheme)`'s and `(rnrs)`'s.
;;;
;;; Nothing here reads a `.chr` file. The reserved names are
;;; (code-explorer chr-words)'.
(library (code-explorer chr-builtins)
  (export
    ;; Building the tables, once per run
    build-builtins
    ;; One `name/arity`: the prelude's, a library's, and §6.3's question
    prelude-builtin? library-builtin? builtin?
    ;; How many names a list holds, which the test pins
    prelude-name-count library-name-count)
  (import (chezscheme) (vhc std) (code-explorer text) (code-explorer chr-words)
          (prefix (ychr ground-types cx_chr) cr:))

  #| Note [Why the lists are a copy]

  YCHR's own names come from YCHR's sources, and CI has none of them. A
  check can compare `code-explorer/ychr-commit` with `tools/ychr-commit` and
  nothing more (§12, D26). So the three files copy what
  `libraries/{prelude,lists,strings}.chr` export at the pin, and each one's
  first line names its file and its commit. Nothing re-derives them.

  The lists are read by path, so a missing one holds no names. A root with no
  data directory still builds an index, and answers no builtin but a reserved
  one.

  The key is `name/arity`, not the name: YCHR has one namespace for
  constraints and functions, by name and arity (§6.3). A name is spelled as a
  site spells it, quotes off, so the prelude's `'/'` is the key `//2`.

  A library the tables do not carry answers nothing, even in a file that
  imports it. §6.3 names two libraries, `lists` and `strings`, and the run
  imports no other.
  |#

  ;;; The tables

  ;; What YCHR has built in (Note [Why the lists are a copy]): the prelude's
  ;; names as a set, and each library's list under the module name an import
  ;; spells.
  (define-record-type builtins
    (fields prelude libraries)
    (sealed #t))

  ;;; Building the tables

  ;; The prelude's list. Every module has the prelude: this one is read on its
  ;; own, and no import is asked about it.
  (define prelude-file "ychr-prelude-names.txt")

  ;; The two libraries, each with the module name a `use_module` of it spells
  ;; (code-explorer chr-decl keeps the external form).
  (define library-files
    (list (pair "ychr-lists-names.txt" "library(lists)")
          (pair "ychr-strings-names.txt" "library(strings)")))

  ;; The dir of the three lists, under the root the driver is given.
  (define data-dir "code-explorer/data")

  ;; The tables, read from root. The prelude is a set: every term asks about
  ;; it. A library keeps its list: only a file that imports it asks.
  (define (build-builtins root)
    (let ([prelude (make-hashtable string-hash string=?)]
          [libraries (make-hashtable string-hash string=?)])
      (for-each (lambda (name) (hashtable-set! prelude name #t))
                (name-list (list-path root prelude-file)))
      (for-each
       (lambda (entry)
         (hashtable-set! libraries (snd entry)
                         (name-list (list-path root (fst entry)))))
       library-files)
      (make-builtins prelude libraries)))

  ;; The path of one list file, under root.
  (define (list-path root file)
    (string-append root "/" data-dir "/" file))

  ;; The names a list file holds, one per line: a `;` line is dropped, as a
  ;; blank one is.
  (define (name-list path)
    (if (file-exists? path)
        (filter (lambda (line)
                  (and (> (string-length line) 0)
                       (not (char=? (string-ref line 0) #\;))))
                (split-lines (read-file->string path)))
        '()))

  ;;; The questions §6.3's miss rule asks

  ;; The key a name and an arity make, as the three files spell it.
  (define (name-arity-key name arity)
    (string-append name "/" (number->string arity)))

  ;; Is name/arity one the prelude exports? Every module has the prelude.
  (define (prelude-builtin? builtins name arity)
    (hashtable-contains? (builtins-prelude builtins)
                         (name-arity-key name arity)))

  ;; Is name/arity one the library exports? A caller passes the library name
  ;; its own import spells. A library the tables do not carry answers #f.
  (define (library-builtin? builtins library name arity)
    (let ([names (hashtable-lookup (builtins-libraries builtins) library)])
      (cond
        [(not names) #f]
        [else
         (some? (memp (lambda (entry)
                        (string=? entry (name-arity-key name arity)))
                      names))])))

  ;; Is name/arity a builtin for a file with these imports? §6.3's miss rule,
  ;; which a caller asks where the run's own declarations claim nothing. A
  ;; reserved name answers for itself, the prelude for every module, and a
  ;; library only when one of the imports names it.
  (define (builtin? builtins imports name arity)
    (or (reserved-name? name)
        (prelude-builtin? builtins name arity)
        (some? (memp (lambda (import)
                       (library-builtin? builtins
                                         (cr:chr_import-module import)
                                         name arity))
                     imports))))

  ;;; How many names a list holds

  ;; The number of names the prelude's file holds.
  (define (prelude-name-count builtins)
    (hashtable-size (builtins-prelude builtins)))

  ;; The number of names the library's file holds, 0 when the tables carry no
  ;; such library.
  (define (library-name-count builtins library)
    (let ([names (hashtable-lookup (builtins-libraries builtins) library)])
      (if names (length names) 0))))
