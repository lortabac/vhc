;;; Tests for (code-explorer scheme-markup): the pieces of a Scheme file's
;;; page, the classes and the links the resolver gives them, the banner of a
;;; broken file, and the invariant that the pieces give the source back
;;; (spec §3, §4.3, §4.4, D22, D33). Data only: a body is compared through
;;; the views below, never as HTML.
(import (chezscheme) (code-explorer scheme-markup) (code-explorer scheme-read)
        (code-explorer scheme-resolve) (code-explorer scheme-import)
        (code-explorer scheme-index) (code-explorer chr-index)
        (code-explorer note-lookup) (code-explorer text)
        (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_page) cx:)
        (prefix (ychr ground-types cx_scheme) cs:))

;;; Views

;; A piece as the checks compare it: plain source, or a class and its
;; text. The class is the word the style sheet uses (spec §4.3).
(define (piece-view piece)
  (match piece
    [(cx:plain str) (list 'plain str)]
    [(cx:marked mark str) (list 'marked (class-of mark) str)]
    [(cx:anchored mark anchor str) (list 'anchored (class-of mark) anchor str)]
    [(cx:def_link mark href anchor str)
     (list 'def_link (class-of mark) href anchor str)]
    [(cx:linked mark href title str) (list 'linked (class-of mark) href title str)]
    [(cx:occurrence clause str) (list 'occurrence clause str)]))

;; A highlight as its class name: the word a page writes, and three of them are
;; two words (spec §4.3, §4.4).
(define (class-of mark)
  (match mark
    [(cx:hl_comment) "comment"]
    [(cx:hl_string) "string"]
    [(cx:hl_literal) "literal"]
    [(cx:hl_keyword) "keyword"]
    [(cx:hl_def) "def"]
    [(cx:hl_def_schema) "def schema"]
    [(cx:hl_use) "use"]
    [(cx:hl_use_guess) "use guess"]
    [(cx:hl_use_schema) "use schema"]
    [(cx:hl_use_schema_guess) "use schema guess"]
    [(cx:hl_local) "use local"]
    [(cx:hl_unresolved) "unresolved"]
    [(cx:hl_variable) "variable"]
    [(cx:hl_directive) "directive"]
    [(cx:hl_rule) "rule"]
    [(cx:hl_operator) "operator"]))

;; An interface a test builds by hand: the file a library name says, its
;; parts, the names it exports, each with its own def: anchor, and the Notes its
;; file defines, in file order (§7) — the last '() for a file with none.
(define (interface-at path parts exports notes)
  (cs:make-interface path
                     (some (cs:make-library_name parts))
                     (map (lambda (name)
                            (cs:make-export name path (string-append "def:" name)))
                          exports)
                     exports
                     notes))

;; The facts of a text resolved against env, with the library name and the
;; exports a header would give it (or '() and none).
(define (facts-of env path text)
  (let ([result (read-scheme text)])
    (cs:make-page_facts (library-of env path result)
                        (exports-of env path result)
                        (resolve-file env path result))))

(define (library-of env path result)
  (let ([iface (file-interface path result)])
    (if iface (cs:interface-library iface) none)))

(define (exports-of env path result)
  (let ([iface (file-interface path result)])
    (if iface (map cs:export-name (cs:interface-exports iface)) '())))

;; The pieces of a linked page of text at depth, against env.
(define (linked-lines-at env path text depth)
  (let* ([result (read-scheme text)]
         [facts (cs:make-page_facts (library-of env path result)
                                    (exports-of env path result)
                                    (resolve-file env path result))])
    (match (scheme-linked-body text result path depth facts)
      [(cx:code_body lines) (map (lambda (pieces) (map piece-view pieces)) lines)]
      [(cx:broken_body banner lines) (list 'broken banner lines)])))

;; The pieces of a linked page at the repo root, against no interface.
(define (linked-lines text)
  (linked-lines-at (import-env-of '()) "x/fixture.ss" text 1))

;; The pieces of a text that reads, one piece list per line.
(define (lines-of text)
  (match (scheme-body text (read-scheme text))
    [(cx:code_body lines) (map (lambda (pieces) (map piece-view pieces)) lines)]
    [(cx:broken_body banner lines) (list 'broken banner lines)]))

;; The text a piece holds.
(define (piece-text piece)
  (match piece
    [(cx:plain str) str]
    [(cx:marked mark str) str]
    [(cx:anchored mark anchor str) str]
    [(cx:def_link mark href anchor str) str]
    [(cx:linked mark href title str) str]
    [(cx:occurrence clause str) str]))

;; A line's pieces as the source line again.
(define (pieces-text pieces)
  (apply string-append (map piece-text pieces)))

;;; One line, every kind of token

(check-equal! "scheme-markup: one line, every class"
              (list (list (list 'plain "(")
                          (list 'plain "f")
                          (list 'plain " ")
                          (list 'plain "'")
                          (list 'plain "q")
                          (list 'plain " ")
                          (list 'plain "`")
                          (list 'plain "r")
                          (list 'plain " ")
                          (list 'plain ",")
                          (list 'plain "s")
                          (list 'plain " ")
                          (list 'plain ",@")
                          (list 'plain "t")
                          (list 'plain " ")
                          (list 'marked "string" "\"x\"")
                          (list 'plain " ")
                          (list 'marked "literal" "1")
                          (list 'plain " ")
                          (list 'marked "literal" "#\\c")
                          (list 'plain " ")
                          (list 'marked "literal" "#t")
                          (list 'plain " ")
                          (list 'plain ".")
                          (list 'plain ")")
                          (list 'plain " ")
                          (list 'marked "comment" "; c")))
              (lines-of "(f 'q `r ,s ,@t \"x\" 1 #\\c #t .) ; c"))

;; The T01 reader files the four marks and #; as other literals, so #' is
;; a token and the x after it another. None of the five is a value, so a
;; page leaves it plain, like the ' and , it pairs with (D33).
(check-equal! "scheme-markup: #'x is two plain pieces"
              (list (list (list 'plain "#'") (list 'plain "x")))
              (lines-of "#'x"))
(check-equal! "scheme-markup: a datum comment and a boolean"
              (list (list (list 'plain "#;") (list 'plain " ")
                          (list 'marked "literal" "#t")))
              (lines-of "#; #t"))
;; All five, side by side: the reader files each one as an other literal,
;; and a page leaves each one plain (D33).
(check-equal! "scheme-markup: the five marks T01 files as literals are plain"
              (list (list (list 'plain "#'") (list 'plain " ")
                          (list 'plain "#`") (list 'plain " ")
                          (list 'plain "#,") (list 'plain " ")
                          (list 'plain "#,@") (list 'plain " ")
                          (list 'plain "#;")))
              (lines-of "#' #` #, #,@ #;"))

;;; Tokens that cross lines

(check-equal! "scheme-markup: a block comment over two lines"
              (list (list (list 'marked "comment" "#| a"))
                    (list (list 'marked "comment" "b |#")
                          (list 'plain " ")
                          (list 'plain "x")))
              (lines-of "#| a\nb |# x"))
(check-equal! "scheme-markup: a string over two lines"
              (list (list (list 'marked "string" "\"a"))
                    (list (list 'marked "string" "b\"")))
              (lines-of "\"a\nb\""))
;; A verbatim symbol is an identifier, so its pieces are plain: only the
;; three classes are marked this task.
(check-equal! "scheme-markup: a verbatim symbol over two lines"
              (list (list (list 'plain "|a")) (list (list 'plain "b|")))
              (lines-of "|a\nb|"))
(check-equal! "scheme-markup: a #\\ and the newline after it"
              (list (list (list 'marked "literal" "#\\"))
                    (list (list 'plain "(") (list 'plain "x") (list 'plain ")")))
              (lines-of "#\\\n(x)"))
;; The empty middle line is a line with no piece, and no empty span.
(check-equal! "scheme-markup: a blank line inside a block comment"
              (list (list (list 'marked "comment" "#| a"))
                    '()
                    (list (list 'marked "comment" " b |#")))
              (lines-of "#| a\n\n b |#"))

;;; Lines with no token, and no text

;; The tail of a line is plain source, trailing spaces and all (spec §3).
(check-equal! "scheme-markup: trailing spaces and a blank line"
              (list (list (list 'plain "x") (list 'plain "  "))
                    '()
                    (list (list 'plain "y")))
              (lines-of "x  \n\ny"))
(check-equal! "scheme-markup: an empty text has no line" '()
              (lines-of ""))
(check-equal! "scheme-markup: a text of one newline has one empty line" (list '())
              (lines-of "\n"))

;;; The source comes back

;; Does the markup keep text: one piece list per source line, and each
;; line's pieces give the line back. This is what a page copies (§3).
(define (keeps-text? text)
  (let ([lines (split-lines text)])
    (match (scheme-body text (read-scheme text))
      [(cx:code_body pieces)
       (and (= (length pieces) (length lines))
            (for-all (lambda (one-line source) (string=? (pieces-text one-line)
                                                         source))
                     pieces lines))]
      [(cx:broken_body _ _) #f])))

(check! "scheme-markup: vhc/backend/lower.sls comes back"
        (keeps-text? (read-file->string "vhc/backend/lower.sls")))
(check! "scheme-markup: bin/vhc-check comes back"
        (keeps-text? (read-file->string "bin/vhc-check")))
(check! "scheme-markup: checker/prims/chez.scm comes back"
        (keeps-text? (read-file->string "checker/prims/chez.scm")))
(check! "scheme-markup: a text with no line end comes back"
        (keeps-text? "x"))
(check! "scheme-markup: a text of blank lines comes back" (keeps-text? "\n\n\na"))
(check! "scheme-markup: a block comment at the end comes back"
        (keeps-text? "(a)\n#| b\n c |#\n"))

;;; The classes

;; The class names the markup of text uses, each once, in the order the
;; page meets them.
(define (classes-of text)
  (let ([all (match (scheme-body text (read-scheme text))
               [(cx:code_body lines) (apply append lines)]
               [(cx:broken_body banner lines) '()])])
    (let loop ([pieces all] [seen '()])
      (cond
        [(null? pieces) (reverse seen)]
        [else
         (match (car pieces)
           [(cx:plain str) (loop (cdr pieces) seen)]
           [(cx:marked mark str)
            (let ([class (class-of mark)])
              (if (memp (lambda (s) (string=? s class)) seen)
                  (loop (cdr pieces) seen)
                  (loop (cdr pieces) (cons class seen))))])]))))

;; Only three classes this task (spec §4.3): the keyword class and the
;; name at a definition come with T05's resolver.
(check-equal! "scheme-markup: the classes are comment, string and literal"
              (list "comment" "string" "literal")
              (classes-of "#| c |# ; d\n\"s\" 1 #\\a #t foo (bar) .\n"))

;;; The classes and the links the resolver gives (spec §4.3, §4.4)

;; The piece at index i of a line of a body, the line counted from 1.
(define (piece-at body line i)
  (list-ref (list-ref body (- line 1)) i))

;; The pieces of one line, for the checks that read one line of a page.
(define (line-of env path text depth line)
  (let loop ([lines (linked-lines-at env path text depth)] [n 1])
    (cond
      [(null? lines) 'no-line]
      [(= n line) (car lines)]
      [else (loop (cdr lines) (+ n 1))])))

;; A local binding is a link to its binder's line, and a use of it is the
;; same link: one piece each (spec §4.4).
(check-equal! "scheme-markup: a binder and its use link to the binder's line"
              (list (list 'plain "(") (list 'marked "keyword" "define")
                    (list 'plain " ") (list 'plain "(")
                    (list 'def_link "def" "../refs/x/fixture.ss.html#def:f"
                          "def:f" "f")
                    (list 'plain " ")
                    (list 'linked "use local" "#L1" "local: bound at line 1" "x")
                    (list 'plain ")") (list 'plain " ")
                    (list 'linked "use local" "#L1" "local: bound at line 1" "x")
                    (list 'plain ")"))
              (car (linked-lines "(define (f x) x)\n")))

;; A use of a top-level definition goes to the anchor of the definition's
;; name, and the name at the definition carries that anchor.
(check-equal! "scheme-markup: a top-level use goes to the definition's anchor"
              (list (list (list 'plain "(")
                          (list 'linked "use" "#def:a" "top-level: defined in this file" "a")
                          (list 'plain ")")))
              (cdr (linked-lines "(define (a) 1)\n(a)\n")))

;; Two definitions of one name: the anchors differ, and a use goes to the
;; first (spec §4.4, G2).
(check-equal! "scheme-markup: a second definition gets :2, the use goes to the first"
              (list (list 'def_link "def" "../refs/x/fixture.ss.html#def:f"
                          "def:f" "f")
                    (list 'def_link "def" "../refs/x/fixture.ss.html#def:f:2"
                          "def:f:2" "f")
                    (list 'linked "use" "#def:f" "top-level: defined in this file" "f"))
              (let ([body (linked-lines "(define f 1)\n(define f 2)\n(f)\n")])
                (list (piece-at body 1 3) (piece-at body 2 3) (piece-at body 3 1))))

;; A name from a library with no file is plain text, and it is not a link
;; either (spec §4.7).
(check-equal! "scheme-markup: a name of a library with no file is plain"
              (list (list 'plain "(") (list 'plain "car") (list 'plain " ")
                    (list 'marked "literal" "1") (list 'plain ")"))
              (car (cdr (linked-lines "(import (chezscheme))\n(car 1)\n"))))

;; A name nothing places is marked unresolved and links nowhere (§4.7).
(check-equal! "scheme-markup: an unresolved name is marked and links nowhere"
              (list (list 'plain "(") (list 'marked "unresolved" "unknown")
                    (list 'plain ")"))
              (car (linked-lines "(unknown)\n")))

;; A form head that is no definition and no local is a keyword (§4.3).
(check-equal! "scheme-markup: a form head is a keyword"
              (list (list 'plain "(") (list 'marked "keyword" "if")
                    (list 'plain " ") (list 'marked "literal" "1") (list 'plain ")"))
              (car (linked-lines "(if 1)\n")))

;; An imported name is a link to the other page, through the same `../`×depth
;; the frame uses, and its tooltip says which library and which file (§4.6).
(define std-env
  (import-env-of (list (interface-at "vhc/std.sls" (list "vhc" "std")
                                     (list "pair") '()))))

(check-equal! "scheme-markup: an imported use is a link to the other page"
              (list (list 'plain "(")
                    (list 'linked "use" "../src/vhc/std.sls.html#def:pair"
                          "(vhc std) vhc/std.sls" "pair")
                    (list 'plain ")"))
              (line-of std-env "x/f.ss" "(import (vhc std))\n(pair)\n" 1 2))

(check-equal! "scheme-markup: the way up is the page's own depth"
              (list (list 'plain "(")
                    (list 'linked "use" "../../../src/vhc/std.sls.html#def:pair"
                          "(vhc std) vhc/std.sls" "pair")
                    (list 'plain ")"))
              (line-of std-env "x/f.ss" "(import (vhc std))\n(pair)\n" 3 2))

;; A name an export list minted goes to its `exp:` anchor, which is in the
;; library's own page (§5.4).
(define exp-env
  (import-env-of (list (cs:make-interface "vhc/exp.sls"
                                          (some (cs:make-library_name (list "vhc" "exp")))
                                          (list (cs:make-export "ghost" "vhc/exp.sls"
                                                                "exp:ghost"))
                                          '()
                                          '()))))

(check-equal! "scheme-markup: an imported exp: anchor is the library's own"
              (list (list 'plain "(")
                    (list 'linked "use" "../src/vhc/exp.sls.html#exp:ghost"
                          "(vhc exp) vhc/exp.sls" "ghost")
                    (list 'plain ")"))
              (line-of exp-env "x/f.ss" "(import (vhc exp))\n(ghost)\n" 1 2))

;;; The piece a generated name is (spec §5.5, G5, G9)

;; The env of a run over four `.chr` modules: shapes.chr under the test tree,
;; so its file is a guess; checker/sx.chr outside it, so its file is not; and
;; the two dup.chr files that tie, which is where the plural sentence of the
;; guess comes from. The chr index's libraries go into a Scheme index's table,
;; as the run does (code-explorer main).
(define generated-env
  (let* ([chr-index
          (build-chr-index "." '("tests/unit/chr/shapes.chr"
                                 "checker/sx.chr"
                                 "tests/unit/data/chr-guess/tie1/dup.chr"
                                 "tests/unit/data/chr-guess/tie2/dup.chr"))]
         [index (build-index "." '("vhc/std.sls"))])
    (index-add-schema-modules! index (chr-schema-modules chr-index))
    (index-env index)))

;; A generated name is `use schema`, its href is the declaration's own anchor,
;; and its tooltip is G5's words plus the library the import spells — and no
;; guess tail when the run is sure of the file (§5.5, §4.6). The piece is the
;; second of the line: `(sx:make-loc 1 2 3)` opens with a bracket.
(check-equal! "scheme-markup: a generated name is a use schema link"
              (list 'linked "use schema" "../../src/checker/sx.chr.html#def:loc:2"
                    (string-append
                     "constructor loc(file :: string, line :: int, col :: int)"
                     " of type loc in (ychr ground-types sx)")
                    "sx:make-loc")
              (car (cdr (line-of generated-env "tests/unit/x.ss"
                                (string-append
                                 "(import (prefix (ychr ground-types sx) sx:))\n"
                                 "(sx:make-loc 1 2 3)\n")
                                2 2))))

;; A guessed one is `use schema guess`, and its tooltip says why the file is a
;; guess: the module's one file is under a test directory, so §6.3's third step
;; took it (Q7).
(check-equal! "scheme-markup: a guessed schema name says why"
              (list 'linked "use schema guess"
                    "../../src/tests/unit/chr/shapes.chr.html#def:point:2"
                    (string-append
                     "constructor point(x :: int, y :: int) of type point"
                     " in (ychr ground-types shapes)"
                     " (guess: no shapes.chr outside a test data directory)")
                    "sh:make-point")
              (car (cdr (line-of generated-env "tests/unit/x.ss"
                                (string-append
                                 "(import (prefix (ychr ground-types shapes) sh:))\n"
                                 "(sh:make-point 1 2)\n")
                                2 2))))

;; Two files of one module is the other sentence: the count, and the name the
;; third step could not find outside a test data directory (Q7).
(check-equal! "scheme-markup: two candidate files are the plural tail"
              (list 'linked "use schema guess"
                    "../../src/tests/unit/data/chr-guess/tie1/dup.chr.html#def:yes"
                    (string-append
                     "constructor yes() of type flag in (ychr ground-types dup)"
                     " (guess: 2 files named dup.chr)")
                    "dup:yes")
              (car (cdr (line-of generated-env "tests/unit/x.ss"
                                (string-append
                                 "(import (prefix (ychr ground-types dup) dup:))\n"
                                 "(dup:yes)\n")
                                2 2))))

;;; A program's guess (spec §4.6, §6.3, §6.5)

;; A program with one directory is the singular sentence, and its noun is the
;; directory's: §6.3's third step chose among the directories themselves, which
;; is what a sentence about files of that name would not say (§6.5). The env is
;; the check's own, built in a body: a top-level `define` here would be a
;; definition of the file, and the counts §8 publishes would move.
(check-equal! "scheme-markup: a guessed program's maker says why"
              (list 'linked "use schema guess"
                    (string-append "../../src/code-explorer/tests/unit/data"
                                   "/prog/prog.chr.html")
                    (string-append
                     "program prog in (ychr generated prog)"
                     " (guess: no prog outside a test data directory)")
                    "prog")
              (let ()
                (define chr-index
                  (build-chr-index
                   "."
                   '("code-explorer/tests/unit/data/prog/alpha.chr"
                     "code-explorer/tests/unit/data/prog/prog.chr"
                     "chr/scheme.chr")))
                (define index (build-index "." '("vhc/std.sls")))
                (index-add-schema-modules! index
                                           (chr-schema-modules chr-index))
                (index-add-programs! index (chr-programs chr-index) '("prog"))
                (car (cdr (line-of (index-env index) "tests/unit/x.ss"
                                   (string-append
                                    "(import (ychr generated prog))\n"
                                    "(prog x)\n")
                                   2 2)))))

;; Two directories of one name is the plural one: the count, and the
;; directories counted rather than files, since `P.chr` is one file a program
;; need not have (§6.5, D57). The page is `deep`'s: neither directory shares one
;; with the citing file's, and the tie is §6.3's first in path order.
(check-equal! "scheme-markup: two candidate directories are the plural tail"
              (list 'linked "use schema guess"
                    (string-append "../../src/code-explorer/tests/unit/data"
                                   "/prog-guess/deep/prog2/prog2.chr.html")
                    (string-append
                     "program prog2 in (ychr generated prog2)"
                     " (guess: 2 directories named prog2)")
                    "prog2")
              (let ()
                (define chr-index
                  (build-chr-index
                   "."
                   '("code-explorer/tests/unit/data/prog-guess/prog2/prog2.chr"
                     "code-explorer/tests/unit/data/prog-guess/deep/prog2/prog2.chr"
                     "chr/scheme.chr")))
                (define index (build-index "." '("vhc/std.sls")))
                (index-add-schema-modules! index
                                           (chr-schema-modules chr-index))
                (index-add-programs! index (chr-programs chr-index) '("prog2"))
                (car (cdr (line-of (index-env index) "tests/unit/x.ss"
                                   (string-append
                                    "(import (ychr generated prog2))\n"
                                    "(prog2 x)\n")
                                   2 2)))))

;; A library name in an import spec is a link to that library's page; the
;; file's own library name in its header is plain text, and a library with no
;; file is plain too (§4.4, §4.5, §4.7).
(define header-env
  (import-env-of
   (list (interface-at "vhc/std.sls" (list "vhc" "std") (list "pair") '())
         (interface-at "checker/keywords.sls" (list "checker" "keywords")
                       (list "keyword?") '()))))

(define header-text
  (string-append "(library (vhc own)\n"
                 "  (export f)\n"
                 "  (import (checker keywords) (chezscheme))\n"
                 "  (define (f) keyword?))\n"))

(check-equal! "scheme-markup: a library name links to its page"
              (list (list 'plain "  ") (list 'plain "(")
                    (list 'marked "keyword" "import") (list 'plain " ")
                    (list 'plain "(")
                    (list 'linked "use" "../../src/checker/keywords.sls.html"
                          "library (checker keywords)" "checker")
                    (list 'plain " ")
                    (list 'linked "use" "../../src/checker/keywords.sls.html"
                          "library (checker keywords)" "keywords")
                    (list 'plain ")") (list 'plain " ")
                    (list 'plain "(") (list 'plain "chezscheme") (list 'plain ")")
                    (list 'plain ")"))
              (line-of header-env "vhc/own.sls" header-text 2 3))

;; The file's own library name in its own header: plain text, no self-link.
(check-equal! "scheme-markup: the file's own library name is plain"
              (list (list 'plain "(") (list 'marked "keyword" "library")
                    (list 'plain " ") (list 'plain "(") (list 'plain "vhc")
                    (list 'plain " ") (list 'plain "own") (list 'plain ")"))
              (line-of header-env "vhc/own.sls" header-text 2 1))

;; A name whose line is in the page's own text but which the outline shows
;; too: the definition's name carries the anchor the use goes to, and the link
;; to the entry it has on the file's references page (§4.4, §8).
(check-equal! "scheme-markup: a definition's name links to its entry"
              (list 'def_link "def" "../refs/x/fixture.ss.html#def:a"
                    "def:a" "a")
              (piece-at (linked-lines "(define (a) 1)\n") 1 4))

;; A name the header exports and the file does not define is an `exp:` anchor on
;; the export list's own token, and §8 gives it no entry: the name stays bare,
;; because a link to it would dangle (§4.4, §8, D32).
(check-equal! "scheme-markup: an exported name is no link"
              (list 'anchored "def" "exp:missing" "missing")
              (piece-at (linked-lines
                         (string-append "(library (x y)\n"
                                        "  (export missing)\n"
                                        "  (import (chezscheme)))\n"))
                        2 4))

;; A record mints six to eight names at its own token, and only the record's own
;; name is written there: the constructor's and the predicate's run is empty, so
;; they are anchors and nothing to wrap (§5.3, D35).
(define record-text "(define-record-type box (fields v))\n")

;; The pieces of that record's page, in document order.
(define record-pieces
  (match (scheme-linked-body record-text (read-scheme record-text) "x/fixture.ss"
                             1
                             (facts-of (import-env-of '()) "x/fixture.ss"
                                       record-text))
    [(cx:code_body lines) (apply append lines)]
    [(cx:broken_body banner lines) '()]))

;; Is piece an empty anchor at anchor: an anchored run the engine handed no text,
;; which is how a name the source writes nowhere is drawn (§5.3, D35)?
(define (empty-anchor? piece anchor)
  (match piece
    [(cx:anchored mark one str) (and (string=? one anchor) (string=? str ""))]
    [else #f]))

;; Is piece a definition's link whose run has no text? A def_link piece's run is
;; never empty (cx_page's Note [A definition's name keeps its anchor]).
(define (empty-def-link? piece)
  (match piece
    [(cx:def_link mark href anchor str) (string=? str "")]
    [else #f]))

(check-equal! "scheme-markup: a record's minted names are anchors, not links"
              (list #t #t #f)
              (list (some? (memp (lambda (piece) (empty-anchor? piece "def:make-box"))
                                 record-pieces))
                    (some? (memp (lambda (piece) (empty-anchor? piece "def:box?"))
                                 record-pieces))
                    (some? (memp empty-def-link? record-pieces))))

;;; A Note's run (spec §7)

;; A Note is a comment whose start the page draws as a `def` run: the pieces
;; either side of the run are the comment's own class, and the run takes the
;; link a definition's name takes (§4.4, §7).
(check-equal! "scheme-markup: a Note's run is a def span inside its comment"
              (list (list 'marked "comment" "#| ")
                    (list 'def_link "def" "../refs/x/fixture.ss.html#def:X"
                          "def:X" "Note [X]")
                    (list 'marked "comment" " |#"))
              (line-of (import-env-of '()) "x/fixture.ss" "#| Note [X] |#\n" 1 1))

;; The link is this file's own references page, at the page's own depth, and
;; its fragment is the entry's anchor: the title, percent-encoded (§4.4, §7).
(check-equal! "scheme-markup: a Note's link opens its own entry"
              (list (list 'marked "comment" "#| ")
                    (list 'def_link "def"
                          "../../refs/x/fixture.ss.html#def:A%20title"
                          "def:A%20title" "Note [A title]")
                    (list 'marked "comment" " |#"))
              (line-of (import-env-of '()) "x/fixture.ss"
                       "#| Note [A title] |#\n" 2 1))

;;; A citation's run (spec §7)

;; The env the citation checks read: one library with a Note of `Shared`, and one
;; file with a Note no other has — the guess's answer (§7, D32).
(define citation-env
  (import-env-of
   (list (interface-at "x/lib.sls" '("lib") '()
                       (list (cs:make-note_ref "Shared" "x/lib.sls" "def:Shared"
                                               none)))
         (interface-at "x/other.sls" '("other") '()
                       (list (cs:make-note_ref "Lonely" "x/other.sls" "def:Lonely"
                                               none))))))

;; The env a `.chr` Note is looked up in: `x/other.chr` holds one Note of `Far`,
;; and its module — `other` — is the place a tooltip names (§4.6, G5).
(define (chr-citation-env)
  (let ([env (import-env-of '())])
    (add-file-notes! env "x/other.chr"
                     (list (cs:make-note_ref "Far" "x/other.chr" "def:Far"
                                             (some "other"))))
    env))

;; A citation is a run of its comment's text like a Note's, drawn as the
;; comment's own class around it and a `use` link inside: the link opens the
;; Note's entry, and the text either side stays the comment's (§4.3, §4.4, §7).
(check-equal! "scheme-markup: a citation links inside its comment"
              (list (list 'marked "comment" ";; See ")
                    (list 'linked "use" "#def:Own" "note: defined in this file"
                          "Note [Own]")
                    (list 'marked "comment" " here."))
              (line-of (import-env-of '()) "x/fixture.ss"
                       "#| Note [Own] |#\n;; See Note [Own] here.\n" 1 2))

;; Another page's Note: the href is the Note's page, at this page's own depth,
;; and the tooltip names the library that page declares (§4.6, §7).
(check-equal! "scheme-markup: a citation of another page's Note links across pages"
              (list (list 'marked "comment" ";; See ")
                    (list 'linked "use" "../src/x/lib.sls.html#def:Shared"
                          "note: defined in (lib)" "Note [Shared]")
                    (list 'marked "comment" " in (lib) of the library."))
              (line-of citation-env "x/fixture.ss"
                       ";; See Note [Shared] in (lib) of the library.\n" 1 1))

;; A guess is dotted, like a name §6.3's third step settles, and its tooltip says
;; why it is one (§4.4, §4.6, D32).
(check-equal! "scheme-markup: a guessed citation is dotted and says why"
              (list (list 'marked "comment" ";; ")
                    (list 'linked "use guess" "../src/x/other.sls.html#def:Lonely"
                          (string-append
                           "note: defined in (other)"
                           " (guess: no Note of that title in this file)")
                          "Note [Lonely]"))
              (line-of citation-env "x/fixture.ss" ";; Note [Lonely]\n" 1 1))

;; A citation that finds no Note is still prose: its comment's own class, and no
;; link at all (§7, §8 item 3).
(check-equal! "scheme-markup: a citation that finds no Note stays the comment"
              (list (list 'marked "comment" ";; ")
                    (list 'marked "comment" "Note [No such note]"))
              (line-of (import-env-of '()) "x/fixture.ss"
                       ";; Note [No such note]\n" 1 1))

;; A `.chr` file's Note is named by its module: the file declares no library, so
;; the module's name is the place its tooltip says — the same words its own page
;; writes (§4.6, G5, T07's decision 5).
(check-equal! "scheme-markup: a citation of a .chr Note names its module"
              (list (list 'marked "comment" ";; ")
                    (list 'linked "use" "../src/x/other.chr.html#def:Far"
                          "note: defined in other" "Note [Far]")
                    (list 'marked "comment" " in other.chr"))
              (line-of (chr-citation-env) "x/fixture.ss"
                       ";; Note [Far] in other.chr\n" 1 1))

;;; The page's info: its library name and its outline (spec §4.6, D32)

;; A header that exports two of its three names marks both and the third not,
;; and all three are listed with the line each is on: the export list's name
;; the file does not define comes first, and it is an export and no
;; definition (§4.6, D32).
(let* ([text (string-append "(library (x y)\n"
                            "  (export two three)\n"
                            "  (import (chezscheme))\n"
                            "\n"
                            "  (define (one) 1)\n"
                            "  (define (two) 2))\n")]
       [facts (facts-of (import-env-of '()) "x/y.sls" text)]
       [info (scheme-info facts)])
  (check-equal! "scheme-markup: the outline marks the exported names"
                (list (some "(x y)")
                      (list (list "three" 2 #t #t)
                            (list "one" 5 #f #f)
                            (list "two" 6 #t #f)))
                (list (cx:page_info-library info)
                      (map (lambda (entry)
                             (list (cx:outline_entry-name entry)
                                   (cx:outline_entry-line entry)
                                   (cx:outline_entry-exported entry)
                                   (cx:outline_entry-export_only entry)))
                           (cx:page_info-outline info)))))

;; A Note is a definition, so the outline lists it: its title, at the line its
;; comment starts on, marked as exported only if the header claims it (§4.6,
;; §7).
(check-equal! "scheme-markup: the outline lists a Note at its line"
              (list none (list (list "X" 1 #f #f) (list "f" 2 #f #f)))
              (let* ([text "#| Note [X] |#\n(define (f) 1)\n"]
                     [info (scheme-info (facts-of (import-env-of '()) "x/p.ss" text))])
                (list (cx:page_info-library info)
                      (map (lambda (entry)
                             (list (cx:outline_entry-name entry)
                                   (cx:outline_entry-line entry)
                                   (cx:outline_entry-exported entry)
                                   (cx:outline_entry-export_only entry)))
                           (cx:page_info-outline info)))))

;; A file with no top-level definition and no library header has neither:
;; the page writes no outline and names no library.
(check-equal! "scheme-markup: a program's info is empty" (list none '())
              (let ([info (scheme-info (facts-of (import-env-of '()) "x/p.ss"
                                                 "(display 1)\n"))])
                (list (cx:page_info-library info) (cx:page_info-outline info))))

;;; A `.scm` page has no link and no anchor (spec §3, G10)

(define (anchored? piece)
  (match piece
    [(cx:anchored mark anchor str) #t]
    [else #f]))

(define (linked? piece)
  (match piece
    [(cx:linked mark href title str) #t]
    [else #f]))

(define (def-link? piece)
  (match piece
    [(cx:def_link mark href anchor str) #t]
    [else #f]))

;; Does a body hold a piece the test accepts?
(define (some-piece? body test?)
  (match body
    [(cx:code_body lines) (some? (memp test? (apply append lines)))]
    [(cx:broken_body banner lines) #f]
    [(cx:text_body lines) #f]
    [(cx:stub_body reason size) #f]))

;; The body scheme-body writes is the one T02 wrote: a comment, a string, a
;; literal, and every name plain.
(check-equal! "scheme-markup: a .scm body carries no link and no anchor"
              (list #f #f)
              (let ([body (scheme-body "(define x 1)" (read-scheme "(define x 1)"))])
                (list (some-piece? body anchored?) (some-piece? body linked?))))

;; Nor a third kind of piece: a `.scm` has no site at all, so no name is a link
;; to an entry either (§3, G10).
(check-equal! "scheme-markup: a .scm body carries no refs piece" #f
              (some-piece? (scheme-body "(define x 1)"
                                        (read-scheme "(define x 1)"))
                           def-link?))

;;; The source comes back, with the links on (spec §3)

;; Does a linked body keep the text, as the unlinked one does?
(define (linked-keeps-text? env path text depth)
  (let ([lines (split-lines text)])
    (match (scheme-linked-body text (read-scheme text) path depth
                               (facts-of env path text))
      [(cx:code_body pieces)
       (and (= (length pieces) (length lines))
            (for-all (lambda (one-line source) (string=? (pieces-text one-line) source))
                     pieces lines))]
      [(cx:broken_body _ _) #f])))

(check! "scheme-markup: a linked text comes back"
        (linked-keeps-text? (import-env-of '()) "x/f.ss"
                            "(define (f x) (g x \"s\"))\n  (unknown 1)\n" 1))

;; The depth is the file's own, three components: a made-up one would write the
;; right text with the wrong number of `../` in every link (§8).
(check! "scheme-markup: vhc/backend/lower.sls comes back linked"
        (linked-keeps-text? (import-env-of '()) "vhc/backend/lower.sls"
                            (read-file->string "vhc/backend/lower.sls") 3))

(check! "scheme-markup: bin/vhc-check comes back linked"
        (linked-keeps-text? (import-env-of '()) "bin/vhc-check"
                            (read-file->string "bin/vhc-check") 1))

;;; A site no token meets stops the run (§5.1, G12)

;; Does thunk raise?
(define (raises? thunk)
  (guard (condition [else #t]) (thunk) #f))

;; The text of a body, with its occurrences moved by shift.
(define (linked-with-shifted-sites text shift)
  (let* ([result (read-scheme text)]
         [resolved (resolve-file (import-env-of '()) "x/f.ss" result)]
         [moved (map shift (cs:resolved-occurrences resolved))]
         [facts (cs:make-page_facts none '()
                                    (cs:make-resolved (cs:resolved-definitions resolved)
                                                      moved))])
    (scheme-linked-body text result "x/fixture.ss" 1 facts)))

;; A site one column behind its token is a site the markup has passed, and a
;; name that would come out wrong: the run stops instead of writing it.
(check! "scheme-markup: a site behind its token stops the run"
        (raises? (lambda ()
                   (linked-with-shifted-sites
                    "(define (f x) x)\n"
                    (lambda (occ)
                      (cs:make-occurrence (cs:occurrence-role occ)
                                          (cs:token-with-col (cs:occurrence-token occ)
                                                             (- (cs:token-col
                                                                 (cs:occurrence-token occ))
                                                                1))))))))

;; A site past the last token is a name marked nowhere: the run stops too.
(check! "scheme-markup: a site no token meets stops the run"
        (raises? (lambda ()
                   (linked-with-shifted-sites
                    "(define (f x) x)\n"
                    (lambda (occ)
                      (cs:make-occurrence (cs:occurrence-role occ)
                                          (cs:token-with-line (cs:occurrence-token occ)
                                                              99)))))))

;;; Broken files

;; The banner and the plain lines of a text the reader gives up on.
(define (broken-view text)
  (match (scheme-body text (read-scheme text))
    [(cx:broken_body banner lines) (list banner lines)]
    [(cx:code_body _) (list 'read-ok)]))

(check-equal! "scheme-markup: the banner of an unterminated string"
              (list (string-append
                     "Not highlighted: line 1 opens a string that never ends."
                     " The page is plain text (spec §3, D22).")
                    (list "\"abc"))
              (broken-view "\"abc"))
(check-equal! "scheme-markup: the banner of an unterminated block comment"
              (list (string-append
                     "Not highlighted: line 1 opens a #| comment that never ends."
                     " The page is plain text (spec §3, D22).")
                    (list "#| a"))
              (broken-view "#| a"))
(check-equal! "scheme-markup: the banner of an unterminated verbatim symbol"
              (list (string-append
                     "Not highlighted: line 1 opens a |…| symbol that never ends."
                     " The page is plain text (spec §3, D22).")
                    (list "|a"))
              (broken-view "|a"))
(check-equal! "scheme-markup: the banner of a bracket that never closes"
              (list (string-append
                     "Not highlighted: line 1 opens a bracket that never closes."
                     " The page is plain text (spec §3, D22).")
                    (list "(a"))
              (broken-view "(a"))
(check-equal! "scheme-markup: the banner of a bracket never opened"
              (list (string-append
                     "Not highlighted: line 1 closes a bracket that was never opened."
                     " The page is plain text (spec §3, D22).")
                    (list ")"))
              (broken-view ")"))
;; The line is the one the token starts on, and the column is not in the
;; sentence: a broken page on line 2 says 2 (spec §17 D33).
(check-equal! "scheme-markup: the banner names the line the token starts on"
              (list (string-append
                     "Not highlighted: line 2 opens a string that never ends."
                     " The page is plain text (spec §3, D22).")
                    (list "x" "\"abc"))
              (broken-view "x\n\"abc"))
;; A token that crosses lines: this string starts on line 1 and the
;; reader meets the end of the file on line 2, and the banner says 1.
(check-equal! "scheme-markup: a string the file ends inside says its first line"
              (list (string-append
                     "Not highlighted: line 1 opens a string that never ends."
                     " The page is plain text (spec §3, D22).")
                    (list "\"a" " b"))
              (broken-view "\"a\n b"))
;; A whole file of the repo, broken on purpose: a banner and its lines.
(check! "scheme-markup: a broken fixture gets the banner and its lines"
        (let ([text (read-file->string
                     "tests/checker/fail/syntax-read-unbalanced.sls")])
          (match (scheme-body text (read-scheme text))
            [(cx:broken_body banner lines)
             (and (string=? banner
                            (string-append
                             "Not highlighted: line 2 opens a bracket that never closes."
                             " The page is plain text (spec §3, D22)."))
                  (equal? lines (split-lines text)))]
            [(cx:code_body lines) #f])))

;;; The piece a program's name is (spec §6.5)

;; The env of a run over the checker's group and the repo's `chr/`: the program
;; `checker` and its 34 names, added as the run adds them (code-explorer main).
;; The page below is the real `checker/session.sls`, read from disk, which is the
;; one file of the repo whose import of a program is a page a human opens.
(define program-env
  (let* ([chr-index
          (build-chr-index "."
                           (list "checker/check_diag.chr" "checker/checker.chr"
                                 "checker/check_schema.chr" "checker/cli.chr"
                                 "checker/infer.chr" "checker/scope.chr"
                                 "checker/sigs.chr" "checker/sx.chr"
                                 "checker/syn.chr" "checker/ty.chr"
                                 "checker/ty_print.chr" "checker/unify.chr"
                                 "checker/xpat.chr" "chr/scheme.chr"))]
         [index (build-index "." '("vhc/std.sls"))])
    (index-add-schema-modules! index (chr-schema-modules chr-index))
    ;; The names are the ones `checker/session.sls` imports: the page below is
    ;; that file's, and it is the run's one importer of a program (§6.5).
    (index-add-programs! index (chr-programs chr-index) '("checker"))
    (index-env index)))

;; The text of the file the checks below read, and its lines: `checker/session.sls`
;; is two directories below the output root, so a link out of it opens `../../`.
(define session-path "checker/session.sls")

(define session-text (read-file->string session-path))

;; The three identifiers of `(ychr generated checker)` are `use` links to the
;; program's page, with the library's own words: the library has a file, so its
;; name is a link like any other (§4.4, §4.7, §5.5).
(check-equal! "scheme-markup: a program's library name is a library link"
              (list (list 'linked "use" "../../src/checker/checker.chr.html"
                          "library (ychr generated checker)" "ychr")
                    (list 'linked "use" "../../src/checker/checker.chr.html"
                          "library (ychr generated checker)" "generated")
                    (list 'linked "use" "../../src/checker/checker.chr.html"
                          "library (ychr generated checker)" "checker"))
              (let ([line (line-of program-env session-path session-text 2 7)])
                (list (list-ref line 5) (list-ref line 7) (list-ref line 9))))

;; The maker is `use schema`, a link to the page and no fragment at all: a maker
;; is no declaration of a file (§6.5), and `page#` would be a fragment no page
;; has. The class says the library is a program's and no guess is involved,
;; since the group's directory is the program's.
(check-equal! "scheme-markup: the maker links to the page and no fragment"
              (list 'linked "use schema" "../../src/checker/checker.chr.html"
                    "program checker in (ychr generated checker)" "checker")
              (list-ref (line-of program-env session-path session-text 2 7) 12))

;; A `MOD:NAME/ARITY` name is `use schema` to the declaration of the module's
;; own file, with G5's words and the library the form spells — and no guess tail,
;; since the file a constraint's anchor is written in is its own module's.
(check-equal! "scheme-markup: a constraint name links its own module's declaration"
              (list (list 'linked "use schema"
                          "../../src/checker/checker.chr.html#def:check_library/4"
                          "constraint check_library/4 in (ychr generated checker)"
                          "checker:check_library/4"))
              (list (car (cdr (line-of program-env session-path session-text 2 8)))))

(check-equal! "scheme-markup: a second module's name links that module's file"
              (list 'linked "use schema"
                    "../../src/checker/sigs.chr.html#def:tell_sigs/1"
                    "constraint tell_sigs/1 in (ychr generated checker)"
                    "sigs:tell_sigs/1")
              (list-ref (line-of program-env session-path session-text 2 7) 14))

;; The two body uses of line 24 and 25 are links to the same two declarations:
;; one page's import makes every use of the names it brings in (§5.4).
(check-equal! "scheme-markup: a body use of a program's name links its declaration"
              (list (list 'linked "use schema"
                          "../../src/checker/sigs.chr.html#def:tell_sigs/1"
                          "constraint tell_sigs/1 in (ychr generated checker)"
                          "sigs:tell_sigs/1")
                    (list 'linked "use schema"
                          "../../src/checker/checker.chr.html#def:check_library/4"
                          "constraint check_library/4 in (ychr generated checker)"
                          "checker:check_library/4"))
              (list (list-ref (line-of program-env session-path session-text 2 24) 2)
                    (list-ref (line-of program-env session-path session-text 2 25) 2)))

;; The same page's other import is unchanged: `(ychr runtime)` is YCHR's own
;; library, no program of the run, so its name and its names stay plain text
;; (§4.7). This is the check that the program's answers did not swallow a
;; library that has none.
(check-equal! "scheme-markup: (ychr runtime)'s names stay plain"
              (list (list 'plain "ychr") (list 'plain "runtime")
                    (list 'plain "make-var") (list 'plain "deep-deref")
                    (list 'plain "ground?"))
              (let ([line (line-of program-env session-path session-text 2 6)])
                (list (list-ref line 5) (list-ref line 7)
                      (list-ref line 10) (list-ref line 12) (list-ref line 14))))
