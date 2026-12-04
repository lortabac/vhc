;;; Tests for (code-explorer chr-schema): the names §6.4 generates for a
;;; module — `T-type?`, `make-C`, `C?`, `C`, `C-L`, `C-with-L` and `C-i` —
;;; what each one names (G5), and the names YCHR would escape, which §6.4
;;; leaves out of the table (G15).
;;;
;;; Escaping comes first and is texts only: this corpus has no name YCHR
;;; escapes, so a passing corpus comparison proves nothing about G15. The last
;;; section is that comparison, module by module, against the schemas `make
;;; explorer-build` writes under build/gen (§12). It is the one place a test
;;; reads build/gen: the generator never does (D10), and the schemas are the
;;; oracle here and not an input.
;;;
;;; The encoder below is SchemeTypes.hs at f425e2a4 spelled a second time, on
;;; purpose: two independent spellings of one rule, and the corpus is what
;;; checks that they agree.
;;;
;;; Everything is local to the let: run.ss loads every test file into one
;;; process over one body, so a top-level define here would shadow another
;;; file's.
(import (chezscheme) (code-explorer text) (code-explorer chr-read)
        (code-explorer chr-decl) (code-explorer chr-schema)
        (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_chr) cr:))

(let ()

  ;;; The declarations of a text, and its table

  ;; The record of a text, read at a fixed path: the module is the path's, and
  ;; nothing of these checks depends on it.
  (define (info-of text) (chr-info text (read-chr text) "vhc/chr/probe.chr"))

  ;; The declarations of a text.
  (define (decls-of text) (cr:chr_info-declarations (info-of text)))

  ;; What §6.4 generates for a text.
  (define (schema-of text) (module-schema (decls-of text)))

  ;; The names of a text's table, in file order.
  (define (names-of text) (map cr:generated_name-name (schema-names (schema-of text))))

  ;; The constructors' own names of a text's table, in file order (D44).
  (define (own-names-of text)
    (map cr:generated_name-name (schema-ctor-names (schema-of text))))

  ;; One name of a text as the checks compare it: its row, its name and the
  ;; anchor it lands on.
  (define (name-view name)
    (list (cr:generated_name-row name) (cr:generated_name-name name)
          (cr:generated_name-anchor name)))

  ;; The table of a text as the checks compare it whole, in file order.
  (define (table-of text) (map name-view (schema-names (schema-of text))))

  ;; The name called name, or none.
  (define (named text name) (schema-generated (schema-of text) name))

  ;; The subject of a generated name, as a list: (ty type-name), (con ty
  ;; fields) or (field type-name owner label position), with a field as
  ;; (label position text).
  (define (subject-of text name)
    (let ([entry (named text name)])
      (if entry (subject-fields (cr:generated_name-subject entry)) none)))

  (define (subject-fields subject)
    (match subject
      [(cr:gs_type ty) (list ty)]
      [(cr:gs_constructor con ty field-decls)
       (list con ty (map field-view field-decls))]
      [(cr:gs_field ty owner label position)
       (list ty owner label position)]))

  ;; The name called name in a text. The checks below ask for names the
  ;; fixtures have, so a missing one is this file's own bug.
  (define (must text name)
    (let ([entry (named text name)])
      (if entry entry (error 'chr-schema-test "no such name" name))))

  ;; The title of a generated name, which is G5's sentence.
  (define (title-of-name text name) (title-of (must text name)))

  ;; One field of a constructor's payload: its label, where it stands and its
  ;; type as the source spells it.
  (define (field-view field)
    (list (cr:generated_field-label field) (cr:generated_field-position field)
          (cr:generated_field-text field)))

  ;;; YCHR's keep set, and its encoder (SchemeTypes.hs at f425e2a4)

  ;; Is ch one of the characters text spells?
  (define (char-in? ch text)
    (let loop ([i 0])
      (cond
        [(= i (string-length text)) #f]
        [(char=? (string-ref text i) ch) #t]
        [else (loop (+ i 1))])))

  ;; Is ch an ASCII letter, as YCHR's isAlpha and isAscii ask?
  (define (ascii-letter? ch)
    (or (and (char<=? #\a ch) (char<=? ch #\z))
        (and (char<=? #\A ch) (char<=? ch #\Z))))

  ;; Does YCHR keep ch in a name anywhere?
  (define (kept? ch)
    (or (ascii-letter? ch)
        (and (char<=? #\0 ch) (char<=? ch #\9))
        (char-in? ch "!$%&*<=>?^_~+-.@")))

  ;; Does YCHR keep ch as a name's first character?
  (define (starts? ch)
    (or (ascii-letter? ch) (char-in? ch "!$%&*<=>?^_~")))

  ;; ch as YCHR escapes it: __u<hex>__, in lowercase (`showHex`).
  (define (escape-ch ch)
    (string-append "__u"
                   (string-downcase (number->string (char->integer ch) 16))
                   "__"))

  ;; One character, as an identifier's part.
  (define (encoded-char ch) (if (kept? ch) (string ch) (escape-ch ch)))

  ;; A source name as an identifier's part: every character kept or escaped.
  (define (encode-name name)
    (if (= (string-length name) 0)
        ""
        (string-append (encoded-char (string-ref name 0))
                       (encode-name (substring name 1 (string-length name))))))

  ;; A source name as an identifier's start: the first character by the start
  ;; rule, which also escapes a digit and `+ - . @`.
  (define (encode-name-start name)
    (cond
      [(= (string-length name) 0) "__empty__"]
      [(starts? (string-ref name 0))
       (string-append (string (string-ref name 0))
                      (encode-name (substring name 1 (string-length name))))]
      [else (string-append (escape-ch (string-ref name 0))
                           (encode-name (substring name 1 (string-length name))))]))

  ;; Does YCHR write this name as the source spells it, in a name's middle?
  (define (kept-name? name) (string=? (encode-name name) name))

  ;; And at a name's start?
  (define (kept-start? name) (string=? (encode-name-start name) name))


  ;;; The corpus: every tracked `.chr` file

  ;; One tracked `.chr` file: its path, the module it declares, its
  ;; declarations and the table §6.4 makes of them.
  (define-record-type source-file
    (fields path module declarations schema)
    (sealed #t))

  ;; The tracked paths, git's answer: the pass sees the repo, not a list a test
  ;; kept (spec §12, D41).
  (define (tracked-paths!)
    (let ([status (system (string-append
                           "git -c core.quotePath=false ls-files > "
                           "build/explorer-chr-schema-files.txt"))])
      (if (= 0 status)
          (filter (lambda (path) (> (string-length path) 0))
                  (split-lines
                   (read-file->string "build/explorer-chr-schema-files.txt")))
          '())))

  ;; Does path name a YCHR file?
  (define (chr-path? path)
    (let ([len (string-length path)])
      (and (>= len 4) (string=? (substring path (- len 4) len) ".chr"))))

  ;; The last component of path.
  (define (base-name path)
    (let loop ([i (- (string-length path) 1)])
      (cond
        [(< i 0) path]
        [(char=? (string-ref path i) #\/) (substring path (+ i 1) (string-length path))]
        [else (loop (- i 1))])))

  ;; What one file gives the pass. A file that does not read declares nothing,
  ;; so its table is empty, which is a value here and not the end of the pass.
  (define (read-source path)
    (let* ([text (read-file->string path)]
           [info (chr-info text (read-chr text) path)]
           [declarations (cr:chr_info-declarations info)])
      (make-source-file path (cr:chr_info-module info) declarations
                        (module-schema declarations))))

  ;; Every tracked `.chr` file, in path order.
  (define corpus (map read-source (filter chr-path? (tracked-paths!))))

  ;; One problem, with the file and the name in it (D41).
  (define (problem path name what)
    (string-append path ": " name ": " what))

  ;; The declaration of a file whose anchor is anchor, none when no
  ;; declaration of it mints that one.
  (define (declaration-at declarations anchor)
    (find (lambda (decl)
            (let ([theirs (cr:declaration-anchor decl)])
              (if theirs (string=? theirs anchor) #f)))
          declarations))

  ;; Does a payload name the constructor decl declares? Only a constructor's
  ;; row is asked, so the other two shapes answer #f here instead of in every
  ;; caller.
  (define (same-constructor? subject decl)
    (match subject
      [(cr:gs_constructor con _ _) (string=? con (cr:declaration-name decl))]
      [else #f]))

  ;; Every name of a file whose anchor is no declaration of that file, or a
  ;; declaration of another row: the invariant that makes a link land.
  (define (anchor-problems file)
    (let ([declarations (source-file-declarations file)])
      (let loop ([rest (schema-names (source-file-schema file))] [bad '()])
        (cond
          [(null? rest) (reverse bad)]
          [else
           (let* ([name (car rest)]
                  [anchor (cr:generated_name-anchor name)]
                  [row (cr:generated_name-row name)]
                  [decl (declaration-at declarations anchor)])
             (loop (cdr rest)
                   (cond
                     [(not decl)
                      (cons (problem (source-file-path file) anchor
                                     "is no declaration's anchor")
                            bad)]
                     [(not (eq? (cr:declaration-kind decl) row))
                      (cons (problem (source-file-path file) anchor
                                     "lands on another row")
                            bad)]
                     [else bad])))]))))

  ;; The names a file generates twice, which YCHR's `TypesNameCollision`
  ;; refuses.
  (define (duplicate-names names)
    (let loop ([rest names] [bad '()])
      (cond
        [(null? rest) (reverse bad)]
        [(some? (memp (lambda (other) (string=? other (car rest))) (cdr rest)))
         (loop (cdr rest) (cons (car rest) bad))]
        [else (loop (cdr rest) bad)])))

  ;; Every name a file generates twice, as problems.
  (define (duplicate-problems file)
    (map (lambda (name)
           (problem (source-file-path file) name "is generated twice"))
         (duplicate-names (map cr:generated_name-name
                               (schema-names (source-file-schema file))))))

  ;; Every line these files' problems make.
  (define (problems-of files make-problems)
    (if (null? files)
        '()
        (append (make-problems (car files))
                (problems-of (cdr files) make-problems))))

  ;; What the pass over all of them found, as lines to print when it is red.
  (define corpus-problems
    (append (problems-of corpus anchor-problems)
            (problems-of corpus duplicate-problems)))

  ;; The names the corpus's tables hold, which is the floor a new `.chr` file
  ;; must not break.
  (define name-count
    (fold-left (lambda (total file)
                 (+ total (length (schema-names (source-file-schema file)))))
               0 corpus))

  ;;; The corpus comparison: the table against build/gen's schemas

  ;; Where `make explorer-build` writes them.
  (define schema-dir "build/gen/ychr/ground-types")

  ;; The schemas that are there, in name order: none when the directory is
  ;; not, which is what the check below is for — a missing build must fail it
  ;; and not crash before it.
  (define schema-files
    (guard (c [else '()])
      (list-sort string<?
                 (filter (lambda (name) (ends-with? name ".schema.scm"))
                         (directory-list schema-dir)))))

  ;; The module a schema file is of: `shapes.schema.scm` is shapes'. Not
  ;; chr-schema's schema-module, which is the one that builds a table.
  (define (schema-file-module name)
    (substring name 0 (- (string-length name) (string-length ".schema.scm"))))

  ;; Every name a schema file gives, in file order: the atoms of its `(scheme
  ;; …)` groups, which hold an accessor's name and, for a labelled field, its
  ;; update's too.
  (define (schema-names-of-file path)
    (let ([port (open-string-input-port (read-file->string path))])
      (let loop ([done '()])
        (let ([form (read port)])
          (if (eof-object? form)
              (reverse done)
              (loop (append (scheme-names-of form) done)))))))

  ;; The names one schema form holds, and those of the forms inside it.
  (define (scheme-names-of form)
    (cond
      [(not (pair? form)) '()]
      [(eq? (car form) 'scheme) (map atom->string (cdr form))]
      [else (append-all (map scheme-names-of form))]))

  ;; A schema atom as a string: a name is a symbol, and one YCHR could not
  ;; write as an identifier reads as a string.
  (define (atom->string atom) (if (string? atom) atom (symbol->string atom)))

  ;; the lists in forms, one after the other.
  (define (append-all forms)
    (if (null? forms) '() (append (car forms) (append-all (cdr forms)))))

  ;; The names YCHR writes for one module, escaped spellings and all: §6.4's
  ;; table built with the encoder, as a list of (name . escaped?). The
  ;; explorer's table is the same walk with the escaped names left out, so the
  ;; two are one rule spelled twice.
  (define (encoded-names declarations)
    (if (null? declarations)
        '()
        (append (encoded-of declarations (car declarations))
                (encoded-names (cdr declarations)))))

  ;; The names one declaration gives, by its row.
  (define (encoded-of declarations decl)
    (match (cr:declaration-kind decl)
      [(cr:dk_type) (encoded-type-names declarations decl)]
      [(cr:dk_constructor) (encoded-constructor-names declarations decl)]
      [(cr:dk_field) '()]
      [(cr:dk_constraint) '()]
      [(cr:dk_function) '()]
      [(cr:dk_rule) '()]
      [(cr:dk_export) '()]
      [(cr:dk_note) '()]))

  ;; `T-type?`, for a type with at least one constructor.
  (define (encoded-type-names declarations decl)
    (let ([name (cr:declaration-name decl)])
      (if (has-constructor? declarations decl)
          (list (cons (string-append (encode-name-start name) "-type?")
                      (not (kept-start? name))))
          '())))

  ;; The names a constructor and its fields give: `make-C`/`C` and `C?`, then
  ;; `C-L` and `C-with-L` or `C-i`.
  (define (encoded-constructor-names declarations decl)
    (let* ([name (cr:declaration-name decl)]
           [ty (cr:declaration-ty decl)]
           [c (encode-name-start name)]
           [escaped? (not (kept-start? name))])
      (if ty
          (let ([field-decls (encoded-fields-of declarations name ty)])
            (append
             (list (cons (if (null? field-decls) c (string-append "make-" c))
                         escaped?)
                   (cons (string-append c "?") escaped?))
             (encoded-field-names c escaped? field-decls)))
          '())))

  ;; A constructor's field declarations, in file order.
  (define (encoded-fields-of declarations con-name ty)
    (filter (lambda (decl)
              (and (cr:dk_field? (cr:declaration-kind decl))
                   (let ([owner (cr:declaration-owner decl)]
                         [its-type (cr:declaration-ty decl)])
                     (and (if owner (string=? owner con-name) #f)
                          (if its-type (string=? its-type ty) #f)))))
            declarations))

  ;; A constructor's fields as names, in field order: `C-L` and `C-with-L` for
  ;; a labelled field, `C-i` for a positional one, which counts from 1.
  (define (encoded-field-names c c-escaped? field-decls)
    (let loop ([rest field-decls] [position 1])
      (if (null? rest)
          '()
          (let ([label (cr:declaration-label (car rest))])
            (append
             (if label
                 (let ([escaped? (or c-escaped? (not (kept-name? label)))])
                   (list (cons (string-append c "-" (encode-name label)) escaped?)
                         (cons (string-append c "-with-" (encode-name label))
                               escaped?)))
                 (list (cons (string-append c "-" (number->string position))
                             c-escaped?)))
             (loop (cdr rest) (+ position 1)))))))

  ;; Does this type have at least one constructor? `typePredName`'s rule, and
  ;; the reason an opaque type and a `:- chr_type T --->.` are one case.
  (define (has-constructor? declarations decl)
    (some? (find (lambda (other)
                   (and (cr:dk_constructor? (cr:declaration-kind other))
                        (let ([ty (cr:declaration-ty other)])
                          (if ty (string=? ty (cr:declaration-name decl)) #f))))
                 declarations)))

  ;; Where the comparison is: the modules it matched, the names it read and
  ;; the names the encoder escapes.
  (define compared-modules 0)
  (define compared-names 0)
  (define compared-escaped 0)
  (define comparison-problems '())

  ;; The pass itself, one module at a time: a definition and not a bare
  ;; expression, since a let body defines before it checks.
  (define compared
    (begin
      (for-each
       (lambda (schema-file)
         (let* ([module (schema-file-module schema-file)]
                [candidates (filter (lambda (file)
                                      (and (string=? (base-name (source-file-path file))
                                                     (string-append module ".chr"))
                                           (let ([declared (source-file-module file)])
                                             (if declared
                                                 (string=? declared module)
                                                 #f))))
                                    corpus)]
                [theirs (schema-names-of-file
                         (string-append schema-dir "/" schema-file))])
           (set! compared-modules (+ compared-modules 1))
           (set! compared-names (+ compared-names (length theirs)))
           (if (null? candidates)
               (set! comparison-problems
                     (cons (string-append schema-file ": no tracked .chr file of it")
                           comparison-problems))
               (for-each
                (lambda (file)
                  (let* ([declarations (source-file-declarations file)]
                         [encoded (encoded-names declarations)]
                         [escaped (map car (filter cdr encoded))]
                         [ours (map cr:generated_name-name
                                    (schema-names (source-file-schema file)))])
                    (set! compared-escaped (+ compared-escaped (length escaped)))
                    (for-each
                     (lambda (name)
                       (unless (some? (memp (lambda (other) (string=? other name))
                                            theirs))
                         (set! comparison-problems
                               (cons (string-append schema-file ": the schema has "
                                                    name " and the source does not")
                                     comparison-problems))))
                     (map car encoded))
                    (for-each
                     (lambda (name)
                       (unless (some? (memp (lambda (other) (string=? other name))
                                            (map car encoded)))
                         (set! comparison-problems
                               (cons (string-append schema-file ": the source has "
                                                    name " and the schema does not")
                                     comparison-problems))))
                     theirs)
                    (for-each
                     (lambda (name)
                       (when (some? (memp (lambda (other) (string=? other name))
                                          ours))
                         (set! comparison-problems
                               (cons (string-append schema-file ": " name
                                                    " is escaped and the table has it")
                                     comparison-problems))))
                     escaped)
                    (for-each
                     (lambda (name)
                       (unless (some? (memp (lambda (other) (string=? other name))
                                            ours))
                         (set! comparison-problems
                               (cons (string-append schema-file ": " name
                                                    " is plain and the table has it not")
                                     comparison-problems))))
                     (map car (filter (lambda (entry) (not (cdr entry))) encoded)))
                    ;; A name the table has and YCHR has none of is a name this
                    ;; file invented: the other three loops say what YCHR's set
                    ;; must give the table, and this one says the table invents
                    ;; nothing.
                    (for-each
                     (lambda (name)
                       (unless (some? (memp (lambda (other) (string=? other name))
                                            (map car encoded)))
                         (set! comparison-problems
                               (cons (string-append schema-file ": " name
                                                    " is in the table and YCHR has"
                                                    " none")
                                     comparison-problems))))
                     ours)))
                candidates))))
       schema-files)
      (length schema-files)))

  ;;; The two fixtures the checks below read, read once

  (define shapes-text (read-file->string "tests/unit/chr/shapes.chr"))

  (define shapes-names (names-of shapes-text))

  ;; The constructors' own names of that file, in file order: the lane a
  ;; library appends after §6.4's (D44), `red`, `dot` and `leaf` skipped since
  ;; §6.4's table already spells them.
  (define shapes-own-names
    (list "point" "circle" "square" "rect" "group" "node" "wide" "pt"))

  (define sig-shapes-text (read-file->string "tests/unit/chr/sig_shapes.chr"))

  (define sig-shapes-names (names-of sig-shapes-text))

  ;; The corpus's one quoted constructor: `'fun'` is the name `fun`, and
  ;; `def:fun` is the anchor it lands on.
  (define ir-text (read-file->string "vhc/chr/ir.chr"))

  ;; The shape YCHR rejects and `chr-decl` accepts: a constructor whose fields
  ;; mix a label with none.
  (define mixed-text ":- chr_type t ---> c(x :: int, int).\n")

  ;; Every constructor of a file whose payload names another constructor than
  ;; the declaration its anchor stands on (Q2: the payload carries the source
  ;; name, so the tooltip needs no rule of its own).
  (define (con-problems-of file)
    (let ([declarations (source-file-declarations file)])
      (let loop ([rest (schema-names (source-file-schema file))] [bad '()])
        (cond
          [(null? rest) (reverse bad)]
          [else
           (let ([entry (car rest)])
             (if (cr:dk_constructor? (cr:generated_name-row entry))
                 (let ([decl (declaration-at
                              declarations (cr:generated_name-anchor entry))])
                   (loop (cdr rest)
                         (if (and decl
                                  (same-constructor?
                                   (cr:generated_name-subject entry) decl))
                             bad
                             (cons (problem (source-file-path file)
                                            (cr:generated_name-name entry)
                                            "does not name its declaration")
                                   bad))))
                 (loop (cdr rest) bad)))]))))

  ;; How many constructor names the corpus's payloads carry: two per
  ;; constructor, `make-C` and `C?`, which is the floor the pass must clear.
  (define constructor-count
    (fold-left (lambda (total file)
                 (+ total
                    (length (filter (lambda (entry)
                                      (cr:dk_constructor?
                                       (cr:generated_name-row entry)))
                                    (schema-names (source-file-schema file))))))
               0 corpus))

  ;;; The escaped names (G15), first: the corpus has none to show

  ;; A type whose name YCHR escapes: it loses `T-type?` and nothing else, its
  ;; constructor and its field being spelled plainly.
  (check-equal! "chr-schema: an escaped type name loses only T-type?"
                (list '("make-c" "c?" "c-x" "c-with-x"))
                (list (names-of ":- chr_type 'a b' ---> c(x :: int).\n")))

  ;; The start rule: a type called `2t` is no `2t-type?`, and its constructor
  ;; is untouched.
  (check-equal! "chr-schema: a type name that starts with a digit loses T-type?"
                (list '("make-z" "z?" "z-a" "z-with-a"))
                (list (names-of ":- chr_type '2t' ---> z(a :: int).\n")))

  ;; A label with a `:`: `C-L` and `C-with-L` both go, and the type's and the
  ;; constructor's names stay.
  (check-equal! "chr-schema: an escaped label loses both of its names"
                (list '("q-type?" "make-q" "q?"))
                (list (names-of ":- chr_type q ---> q('a:b' :: int).\n")))

  (check-equal! "chr-schema: a label with a space loses both of its names"
                (list '("q-type?" "make-q" "q?"))
                (list (names-of ":- chr_type q ---> q('a b' :: int).\n")))

  (check-equal! "chr-schema: a label outside ASCII loses both of its names"
                (list '("q-type?" "make-q" "q?"))
                (list (names-of ":- chr_type q ---> q('é' :: int).\n")))

  ;; The positive control: the sixteen characters YCHR keeps keep their names,
  ;; and so does a name that starts with a digit's neighbour `!`.
  ;; A constructor whose name YCHR escapes takes its fields' names with it: it
  ;; is the only branch that drops more than one name at once.
  (check-equal! "chr-schema: an escaped constructor name takes its fields with it"
                (list '("q-type?"))
                (list (names-of ":- chr_type q ---> 'a b'(x :: int).\n")))

  (check-equal! "chr-schema: the whole keep set keeps its names"
                (list '("q-type?" "make-q" "q?" "q-!$%&*<=>?^_~+-.@"
                        "q-with-!$%&*<=>?^_~+-.@"))
                (list (names-of
                       ":- chr_type q ---> q('!$%&*<=>?^_~+-.@' :: int).\n")))

  (check-equal! "chr-schema: a plain name is one the encoder writes unchanged"
                (list #t #t #t #t #f #f #f)
                (list (kept-start? "t2") (kept-start? "x.y") (kept-start? "!_")
                      (kept-start? "q")
                      (kept-start? "2t") (kept-start? ".x") (kept-start? "")))

  (check-equal! "chr-schema: a label may start with a digit or a dot"
                (list #t #t #f #f)
                (list (kept-name? "2t") (kept-name? ".x")
                      (kept-name? "a b") (kept-name? "a:b")))

  ;; The explorer's rule and the encoder's are one rule: a name is plain iff
  ;; the encoder writes it as it is.
  (check-equal! "chr-schema: plain-name? is the encoder's own rule"
                (list #t #t #t #t #t #t #t #t #t)
                (list (eq? (plain-name? "q") (kept-name? "q"))
                      (eq? (plain-name? "a b") (kept-name? "a b"))
                      (eq? (plain-name? "a.b") (kept-name? "a.b"))
                      (eq? (plain-name? "é") (kept-name? "é"))
                      (eq? (plain-name? "2t") (kept-name? "2t"))
                      (eq? (plain-start-name? "q") (kept-start? "q"))
                      (eq? (plain-start-name? "2t") (kept-start? "2t"))
                      (eq? (plain-start-name? ".x") (kept-start? ".x"))
                      (eq? (plain-start-name? "x.y") (kept-start? "x.y"))))

  ;; The encoder's exact spellings, which nothing else in the suite pins.
  (check-equal! "chr-schema: the encoder's two spellings"
                (list "a__u20__b" "__u32__t" "__u3a__" "a__u3a__")
                (list (encode-name "a b") (encode-name-start "2t")
                      (encode-name ":") (encode-name "a:")))

  ;;; §6.4's table, row by row

  ;; The acceptance's own table: `tests/unit/chr/shapes.chr`'s 80 names, in
  ;; file order, with the row each lands on and its anchor.
  (check-equal! "chr-schema: shapes.chr's table, name by name"
                (list (list cr:dk_type "color-type?" "def:color")
                      (list cr:dk_constructor "red" "def:red")
                      (list cr:dk_constructor "red?" "def:red")
                      (list cr:dk_constructor "green" "def:green")
                      (list cr:dk_constructor "green?" "def:green")
                      (list cr:dk_constructor "blue" "def:blue")
                      (list cr:dk_constructor "blue?" "def:blue")
                      (list cr:dk_type "point-type?" "def:point")
                      (list cr:dk_constructor "make-point" "def:point:2")
                      (list cr:dk_constructor "point?" "def:point:2")
                      (list cr:dk_field "point-x" "def:point-x")
                      (list cr:dk_field "point-with-x" "def:point-x")
                      (list cr:dk_field "point-y" "def:point-y")
                      (list cr:dk_field "point-with-y" "def:point-y")
                      (list cr:dk_type "shape-type?" "def:shape")
                      (list cr:dk_constructor "dot" "def:dot")
                      (list cr:dk_constructor "dot?" "def:dot")
                      (list cr:dk_constructor "make-circle" "def:circle")
                      (list cr:dk_constructor "circle?" "def:circle")
                      (list cr:dk_field "circle-center" "def:circle-center")
                      (list cr:dk_field "circle-with-center" "def:circle-center")
                      (list cr:dk_field "circle-r" "def:circle-r")
                      (list cr:dk_field "circle-with-r" "def:circle-r")
                      (list cr:dk_constructor "make-square" "def:square")
                      (list cr:dk_constructor "square?" "def:square")
                      (list cr:dk_field "square-corner" "def:square-corner")
                      (list cr:dk_field "square-with-corner" "def:square-corner")
                      (list cr:dk_field "square-side" "def:square-side")
                      (list cr:dk_field "square-with-side" "def:square-side")
                      (list cr:dk_constructor "make-rect" "def:rect")
                      (list cr:dk_constructor "rect?" "def:rect")
                      (list cr:dk_field "rect-corner" "def:rect-corner")
                      (list cr:dk_field "rect-with-corner" "def:rect-corner")
                      (list cr:dk_field "rect-w" "def:rect-w")
                      (list cr:dk_field "rect-with-w" "def:rect-w")
                      (list cr:dk_field "rect-h" "def:rect-h")
                      (list cr:dk_field "rect-with-h" "def:rect-h")
                      (list cr:dk_constructor "make-group" "def:group")
                      (list cr:dk_constructor "group?" "def:group")
                      (list cr:dk_field "group-color" "def:group-color")
                      (list cr:dk_field "group-with-color" "def:group-color")
                      (list cr:dk_field "group-items" "def:group-items")
                      (list cr:dk_field "group-with-items" "def:group-items")
                      (list cr:dk_type "tree-type?" "def:tree")
                      (list cr:dk_constructor "leaf" "def:leaf")
                      (list cr:dk_constructor "leaf?" "def:leaf")
                      (list cr:dk_constructor "make-node" "def:node")
                      (list cr:dk_constructor "node?" "def:node")
                      (list cr:dk_field "node-left" "def:node-left")
                      (list cr:dk_field "node-with-left" "def:node-left")
                      (list cr:dk_field "node-value" "def:node-value")
                      (list cr:dk_field "node-with-value" "def:node-value")
                      (list cr:dk_field "node-right" "def:node-right")
                      (list cr:dk_field "node-with-right" "def:node-right")
                      (list cr:dk_type "wide-type?" "def:wide")
                      (list cr:dk_constructor "make-wide" "def:wide:2")
                      (list cr:dk_constructor "wide?" "def:wide:2")
                      (list cr:dk_field "wide-a" "def:wide-a")
                      (list cr:dk_field "wide-with-a" "def:wide-a")
                      (list cr:dk_field "wide-b" "def:wide-b")
                      (list cr:dk_field "wide-with-b" "def:wide-b")
                      (list cr:dk_field "wide-c" "def:wide-c")
                      (list cr:dk_field "wide-with-c" "def:wide-c")
                      (list cr:dk_field "wide-d" "def:wide-d")
                      (list cr:dk_field "wide-with-d" "def:wide-d")
                      (list cr:dk_field "wide-e" "def:wide-e")
                      (list cr:dk_field "wide-with-e" "def:wide-e")
                      (list cr:dk_field "wide-f" "def:wide-f")
                      (list cr:dk_field "wide-with-f" "def:wide-f")
                      (list cr:dk_field "wide-g" "def:wide-g")
                      (list cr:dk_field "wide-with-g" "def:wide-g")
                      (list cr:dk_field "wide-h" "def:wide-h")
                      (list cr:dk_field "wide-with-h" "def:wide-h")
                      (list cr:dk_field "wide-i" "def:wide-i")
                      (list cr:dk_field "wide-with-i" "def:wide-i")
                      (list cr:dk_type "pos-type?" "def:pos")
                      (list cr:dk_constructor "make-pt" "def:pt")
                      (list cr:dk_constructor "pt?" "def:pt")
                      (list cr:dk_field "pt-1" "def:pt-1")
                      (list cr:dk_field "pt-2" "def:pt-2"))
                (table-of shapes-text))

  ;; A positional field has an accessor and no setter (G14): `pt-1` and no
  ;; `pt-with-1`.
  (check-equal! "chr-schema: a positional field is C-i and no C-with-i"
                (list #f #f)
                (list (some? (memp (lambda (n) (string=? n "pt-with-1"))
                                   shapes-names))
                      (some? (memp (lambda (n) (string=? n "pt-with-2"))
                                   shapes-names))))

  ;; A type with no constructor gets no `T-type?`: `typePredName` gives
  ;; Nothing for it, and an opaque type is that same case.
  (check-equal! "chr-schema: a type with no constructor gets no T-type?"
                (list '("t-type?" "c" "c?") '())
                (list (names-of ":- chr_type ghost --->.\n:- chr_type t ---> c.\n")
                      (names-of ":- chr_type ghost --->.\n")))

  ;; A mixed file: an opaque type beside an algebraic one, which `chr/scheme.chr`
  ;; alone cannot pin — all of its types are opaque.
  (check-equal! "chr-schema: opaque blob has no T-type?, flip's names are there"
                (list #f #t #t)
                (let ([names sig-shapes-names])
                  (list (some? (memp (lambda (n) (string=? n "blob-type?")) names))
                        (some? (memp (lambda (n) (string=? n "make-flip")) names))
                        (some? (memp (lambda (n) (string=? n "flip-type?")) names)))))

  ;; A nullary constructor gives two names and a fielded one two per labelled
  ;; field plus one per positional field; a constraint, a function, a rule and
  ;; an export entry give none.
  (check-equal! "chr-schema: the rows that give no name give none"
                (list (list "a-type?" "a" "a?" "make-b" "b?" "b-x" "b-with-x"
                            "b-y" "b-with-y" "make-c" "c?" "c-1" "c-2"))
                (list (names-of (string-append
                                 ":- module(p, [type(a/0), type(nope/0)]).\n"
                                 ":- chr_type a ---> a ; b(x :: int, y :: int)"
                                 " ; c(int, int).\n"
                                 ":- chr_constraint con/1.\n"
                                 ":- function (f(x) -> int).\n"
                                 "rule @ con(X) <=> true.\n"))))

  ;; The table carries the declaration's own anchor, and never makes one:
  ;; a type and a constructor of one name give `def:top` and `def:top:2`.
  (check-equal! "chr-schema: a repeated name takes the anchor its declaration has"
                (list (list cr:dk_type "top-type?" "def:top")
                      (list cr:dk_constructor "make-top" "def:top:2")
                      (list cr:dk_constructor "top?" "def:top:2")
                      (list cr:dk_field "top-bndr" "def:top-bndr")
                      (list cr:dk_field "top-with-bndr" "def:top-bndr")
                      (list cr:dk_field "top-rhs" "def:top-rhs")
                      (list cr:dk_field "top-with-rhs" "def:top-rhs"))
                (table-of (string-append ":- module(p, []).\n"
                                         ":- chr_type top ---> top(bndr :: var,"
                                         " rhs :: rhs).\n")))

  ;; A constructor whose fields mix a label with none is a shape YCHR rejects
  ;; and never the corpus has: the walk declares each field by its own shape,
  ;; so the positional one's index is the source's own, `c-2`, and not this
  ;; file's count of the declarations it happens to see.
  (check-equal! "chr-schema: a mixed constructor keeps the source's own index"
                (list (list "t-type?" "make-c" "c?" "c-2" "c-x" "c-with-x"))
                (list (names-of mixed-text)))

  ;; The positional field's place in the payload is the source's own, 2, which
  ;; is the number its name carries. The labelled field's is where its
  ;; declaration stands in the walk: `chr-decl` mints the positional ones first,
  ;; and a constructor that mixes the two is one YCHR rejects, so no source
  ;; spells what the answer should be for it.
  (check-equal! "chr-schema: a mixed constructor's payload keeps the source's index"
                (list (list "c" "t" (list (list none 2 "int")
                                          (list (some "x") 2 "int"))))
                (list (subject-of mixed-text "make-c")))

  ;;; The payload a tooltip is made of (G5)

  ;; A field's type is the source's spelling and not the schema's: the parens
  ;; and the `->` of `(fun(int, string) -> bool)` are the point of the slice.
  (check-equal! "chr-schema: a constructor's fields as the source spells them"
                (list (list "hook" "hook"
                            (list (list (some "name") 1 "string")
                                  (list (some "run") 2 "(fun(int, string) -> bool)")
                                  (list (some "done") 3 "(fun() -> list(blob))"))))
                (list (subject-of sig-shapes-text
                                  "make-hook")))

  (check-equal! "chr-schema: a constructor's fields keep their own order"
                (list (list "flip" "flip"
                            (list (list (some "second") 1 "B")
                                  (list (some "first") 2 "A"))))
                (list (subject-of sig-shapes-text
                                  "make-flip")))

  (check-equal! "chr-schema: a positional field's payload is its source text"
                (list (list "cell" "cell"
                            (list (list none 1 "X") (list none 2 "opt(X)")
                                  (list none 3 "symbol"))))
                (list (subject-of sig-shapes-text
                                  "make-cell")))

  (check-equal! "chr-schema: a type's payload names the type"
                (list (list "hook"))
                (list (subject-of sig-shapes-text
                                  "hook-type?")))

  (check-equal! "chr-schema: an accessor's payload names its type and its field"
                (list (list "pos" "pt" none 1))
                (list (subject-of shapes-text
                                  "pt-1")))

  ;; A name the module does not have is none, which is what a resolver asks.
  (check-equal! "chr-schema: a name of another module is none"
                (list #f)
                (list (some? (named shapes-text
                                    "make-hook"))))

  ;;; The words a page shows (G5)

  ;; The rows of G5's table: a type's, a constructor's with fields, a nullary
  ;; constructor's and a labelled field's, then the positional pair from
  ;; `pos`, whose fields are the source's text alone.
  (check-equal! "chr-schema: a name's title is G5's sentence"
                (list "type color"
                      "constructor point(x :: int, y :: int) of type point"
                      "field x of constructor point"
                      "constructor red() of type color"
                      "constructor pt(int, int) of type pos"
                      "field 1 of constructor pt")
                (list (title-of-name shapes-text "color-type?")
                      (title-of-name shapes-text "make-point")
                      (title-of-name shapes-text "point-x")
                      (title-of-name shapes-text "red")
                      (title-of-name shapes-text "make-pt")
                      (title-of-name shapes-text "pt-1")))

  ;; A nullary constructor's field list is the empty pair, and the other names
  ;; of its type keep their own sentence.
  (check-equal! "chr-schema: a nullary constructor's title is its empty pair"
                (list "constructor dot() of type shape"
                      "field color of constructor group")
                (list (title-of-name shapes-text "dot")
                      (title-of-name shapes-text "group-color")))

  ;; A quoted constructor is its name and not its spelling: `'fun'` is `fun`,
  ;; and the anchor is the declaration's own.
  (check-equal! "chr-schema: a quoted constructor's title is its name"
                (list "def:fun"
                      (string-append
                       "constructor fun(params :: list(var), body :: expr,"
                       " known_calls :: bool) of type rhs"))
                (let ([entry (must ir-text "make-fun")])
                  (list (cr:generated_name-anchor entry) (title-of entry))))

  ;;; What an import gets (§5.5, Note [A schema in a Scheme page])

  (check-equal! "chr-schema: a file's table carries its path and both views"
                (list "shapes"
                      "tests/unit/chr/shapes.chr"
                      (append shapes-names shapes-own-names)
                      "def:point:2"
                      (string-append "constructor point(x :: int, y :: int)"
                                     " of type point"))
                (let* ([schema (schema-of shapes-text)]
                       [table (build-schema-module "shapes"
                                                  "tests/unit/chr/shapes.chr"
                                                  schema)]
                       [by-name (cr:schema_module-by_name table)]
                       [point (hashtable-lookup by-name "make-point")])
                  (list (cr:schema_module-module table)
                        (cr:schema_module-path table)
                        (map cr:schema_name-name (cr:schema_module-names table))
                        (if point (cr:schema_name-anchor point) "")
                        (if point
                            (cr:schema_name-title point)
                            ""))))

  ;; A nullary constructor's own name is the `C` §6.4 gives it already, so the
  ;; own lane skips it (D44): `red` is one entry of the table and not two, and a
  ;; constructor that has a field is the lane's one entry.
  (check-equal! "chr-schema: a nullary constructor adds no own name"
                (list '() 1 (list "circle"))
                (list (own-names-of ":- chr_type color ---> red ; green ; blue.\n")
                      (length (filter (lambda (name) (string=? name "red"))
                                      (names-of
                                       ":- chr_type color ---> red ; green ; blue.\n")))
                      (own-names-of
                       ":- chr_type shape ---> dot ; circle(center :: int).\n")))

  ;; The own names a library offers come after §6.4's, each at the
  ;; constructor's own declaration and with G5's sentence, so that a `match`
  ;; pattern's head has a row to land on (D44).
  (check-equal! "chr-schema: the library appends the constructors' own names"
                (list shapes-own-names
                      (list (list "def:point:2"
                                  "constructor point(x :: int, y :: int) of type point")
                            (list "def:circle"
                                  "constructor circle(center :: point, r :: int) of type shape")
                            (list "def:square"
                                  "constructor square(corner :: point, side :: int) of type shape")
                            (list "def:rect"
                                  "constructor rect(corner :: point, w :: int, h :: int) of type shape")
                            (list "def:group"
                                  "constructor group(color :: color, items :: list(shape)) of type shape")
                            (list "def:node"
                                  "constructor node(left :: tree(A), value :: A, right :: tree(A)) of type tree")
                            (list "def:wide:2"
                                  "constructor wide(a :: int, b :: int, c :: int, d :: int, e :: int, f :: int, g :: int, h :: int, i :: int) of type wide")
                            (list "def:pt"
                                  "constructor pt(int, int) of type pos")))
                (let ([appended
                       (list-tail (cr:schema_module-names
                                   (build-schema-module "shapes"
                                                        "tests/unit/chr/shapes.chr"
                                                        (schema-of shapes-text)))
                                  (length shapes-names))])
                  (list (map cr:schema_name-name appended)
                        (map (lambda (entry)
                               (list (cr:schema_name-anchor entry)
                                     (cr:schema_name-title entry)))
                             appended))))

  ;; The corpus pass over the payload, beside the other corpus checks (F7:
  ;; its definitions are among the helpers above, since a `let` body defines
  ;; before it checks).
  (check-equal! "chr-schema: every constructor's payload names its declaration"
                '() (problems-of corpus con-problems-of))

  (check-equal! "chr-schema: every name's anchor is a declaration of its file, on its row"
                '() corpus-problems)

  (check-equal! "chr-schema: the corpus is at least 45 files and 3,000 names"
                (list #t #t)
                (list (>= (length corpus) 45) (>= name-count 3000)))

  (check-equal! "chr-schema: the payloads carry two names per constructor"
                (list #t)
                (list (>= constructor-count 1300)))

  ;; The tallies, printed like the other corpus passes: a check that says how
  ;; much it read cannot pass on nothing.
  (printf "chr-schema: ~a modules, ~a names, ~a constructor names, ~a escaped\n"
          compared-modules compared-names constructor-count compared-escaped)

  (check! "chr-schema: the schemas under build/gen are there (run make build)"
          (>= (length schema-files) 25))

  (check-equal! "chr-schema: the source and the schemas agree, module by module"
                '() (reverse comparison-problems))

  (check-equal! "chr-schema: the comparison read every module and 3,000 names"
                (list #t #t)
                (list (>= compared-modules 25) (>= compared-names 3000)))

  (check-equal! "chr-schema: this corpus has no name the encoder escapes"
                (list 0)
                (list compared-escaped)))
