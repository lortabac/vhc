;;; Tests for (code-explorer chr-markup) and (code-explorer chr-words): the
;;; class of a `.chr` token, the positions a class depends on, the anchors and
;;; links a page's declarations draw, the module in the header and the outline,
;;; the banner's four sentences, and the word lists (spec §4.3, §4.4, §4.6,
;;; §3, §6.1, §6.2, D22, G8, D31). Data only: a body is compared through the
;;; views below, never as HTML. What a file declares is (code-explorer
;;; chr-decl)'s, and its own tests pin every row; here the page is drawn from
;;; that data.
(import (chezscheme) (code-explorer chr-markup) (code-explorer chr-decl)
        (code-explorer chr-read) (code-explorer chr-words)
        (code-explorer chr-index)
        (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_page) cx:)
        (prefix (ychr ground-types cx_chr) cr:))

;;; An index over nothing: these pages draw what one file declares, and a page
;;; that names another file's declaration is (§6.3) a task's own business.
(define empty-index (build-chr-index "." '()))

;;; Views

;; A class as the word a page writes (spec §4.3).
(define (class-of mark)
  (match mark
    [(cx:hl_comment) "comment"]
    [(cx:hl_string) "string"]
    [(cx:hl_literal) "literal"]
    [(cx:hl_keyword) "keyword"]
    [(cx:hl_variable) "variable"]
    [(cx:hl_directive) "directive"]
    [(cx:hl_rule) "rule"]
    [(cx:hl_operator) "operator"]
    [(cx:hl_def) "def"]
    [(cx:hl_def_schema) "def schema"]
    [(cx:hl_use) "use"]
    [(cx:hl_local) "use local"]
    [(cx:hl_unresolved) "unresolved"]))

;; A piece as the checks compare it: plain source, or a class and its text.
(define (piece-view piece)
  (match piece
    [(cx:plain str) (list 'plain str)]
    [(cx:marked mark str) (list 'marked (class-of mark) str)]
    [(cx:anchored mark anchor str) (list 'anchored (class-of mark) anchor str)]
    [(cx:linked mark href title str) (list 'linked (class-of mark) href title str)]))

;; The classes of a read result's positions, as the page marks them:
;; (code-explorer chr-decl) finds the positions while it walks the sentences,
;; and the markup reads no sentence of its own.
(define (marks-of result)
  (position-marks (cr:chr_info-positions (chr-info result "vhc/chr/probe.chr"))))

;; The classes of a text's tokens, in file order, as (text . class) pairs:
;; the word a page writes, or "plain" for a token it leaves alone.
(define (classes-of text)
  (let ([result (read-chr text)])
    (match result
      [(cr:read_ok tokens _)
       (let ([marks (marks-of result)])
         (map (lambda (tok)
                (cons (cr:token-text tok)
                      (let ([mark (chr-marked-kind tok marks)])
                        (if mark (class-of mark) "plain"))))
              tokens))]
      [(cr:read_failed (cr:read_error reason line col))
       (list 'error reason line col)])))

;; The tokens a page marks, as the entries classes-of gives for them alone.
(define (marked-of text)
  (filter (lambda (entry) (not (string=? (cdr entry) "plain"))) (classes-of text)))

;; The pieces of a text's lines, as the checks compare them, or its banner
;; and its plain lines when it does not read.
(define (lines-of text)
  (let-values ([(body info gaps)
                (chr-page-body text (read-chr text) "vhc/chr/probe.chr"
                               empty-index)])
    (match body
      [(cx:code_body lines) (map (lambda (pieces) (map piece-view pieces)) lines)]
      [(cx:broken_body banner lines) (list 'broken banner lines)]
      [(cx:text_body lines) (list 'text lines)]
      [(cx:stub_body reason size) (list 'stub reason size)])))

;; Every piece of a text's page, in document order. A file the reader gave up
;; on has none: its lines are plain text.
(define (all-pieces text)
  (let ([lines (lines-of text)])
    (if (and (pair? lines) (eq? (car lines) 'broken))
        '()
        (fold-right append '() lines))))

;; The pieces of a text's page that are one view of a piece: the anchors, the
;; links, or the marks a page wrote.
(define (pieces-marked text view)
  (filter (lambda (piece) (eq? (car piece) view)) (all-pieces text)))

;; The pieces of a text's page that a page drew as one class — `rule`, `def
;; schema` and so on (spec §4.3).
(define (pieces-of-class text class)
  (filter (lambda (piece)
            (and (eq? (car piece) 'marked) (string=? (cadr piece) class)))
          (all-pieces text)))

;; What a text's page says about its header and outline, as (module, the
;; outline's rows), or 'none for a file the reader gave up on.
(define (info-of text)
  (let-values ([(body info gaps)
                (chr-page-body text (read-chr text) "vhc/chr/probe.chr"
                               empty-index)])
    (if info
        (list (cx:page_info-library info)
              (map (lambda (entry)
                     (list (cx:outline_entry-name entry)
                           (cx:outline_entry-line entry)
                           (cx:outline_entry-exported entry)
                           (cx:outline_entry-export_only entry)))
                   (cx:page_info-outline info)))
        'none)))

;; The sentence a broken text's page shows.
(define (banner-of text)
  (let-values ([(body info gaps)
                (chr-page-body text (read-chr text) "vhc/chr/probe.chr"
                               empty-index)])
    (match body
      [(cx:broken_body banner lines) banner]
      [(cx:code_body lines) 'read]
      [(cx:text_body lines) 'read]
      [(cx:stub_body reason size) 'read])))

;;; The class table (spec §4.3), as data

;; One token of each kind, and the word a page gives it: a comment, a string
;; and a number, the operators, the variables, and an atom that is neither a
;; position nor a keyword. The separators, the brackets and the clause end are
;; plain: none of them is a value.
(check-equal! "chr-markup: the class table"
              (list (cons "% c" "comment")
                    (cons "\"s\"" "string")
                    (cons "12" "literal")
                    (cons "--->" "operator")
                    (cons "::" "operator")
                    (cons "<=>" "operator")
                    (cons "->" "operator")
                    (cons "X" "variable")
                    (cons "_" "variable")
                    (cons "foo" "plain")
                    (cons "(" "plain")
                    (cons ")" "plain")
                    (cons "[" "plain")
                    (cons "]" "plain")
                    (cons "," "plain")
                    (cons "|" "plain")
                    (cons ";" "plain")
                    (cons "." "plain"))
              (classes-of "% c\n\"s\" 12 ---> :: <=> -> X _ foo ( ) [ ] , | ; ."))

;; A class reaches the piece the engine draws: the page's line, one piece.
(check-equal! "chr-markup: the class of a piece"
              (list (list (list 'marked "literal" "12")))
              (lines-of "12"))

;;; Two classes are positions, not words (Note [Two classes come from where a
;;; word stands] in (code-explorer chr-markup))

;; The positions are (code-explorer chr-decl)'s, and the markup marks what it
;; finds there: one check that a page marks a position it did not look for
;; itself — the head of a `:-` sentence.
(check-equal! "chr-markup: a position chr-decl finds is the class a page marks"
              (list (cons ":-" "operator")
                    (cons "module" "directive")
                    (cons "/" "operator")
                    (cons "0" "literal"))
              (marked-of ":- module(deep, [type(flag/0)])."))

;; The corpus's own counter-case: `module` is a field label in ten tracked
;; files — `checker/{check_schema,scope,sigs,sx,ty,xpat}.chr`,
;; `vhc/chr/{core,iface,ir}.chr` and `code-explorer/chr/cx_chr.chr`, fifteen
;; occurrences — and a field label is no directive. This is the check that
;; fails the day someone turns the class into a lookup by text.
(check-equal! "chr-markup: a field label named module is no directive"
              (list (cons ":-" "operator")
                    (cons "chr_type" "directive")
                    (cons "--->" "operator")
                    (cons "::" "operator"))
              (marked-of ":- chr_type con ---> con(module :: symbol)."))

;; A quoted atom names its word too: YCHR drops the quotes and reads the same
;; directive, so the position is a directive's and the class follows it (§6.2).
(check-equal! "chr-markup: a quoted directive word is a directive"
              (list (cons ":-" "operator") (cons "'chr_type'" "directive")
                    (cons "." "plain"))
              (classes-of ":- 'chr_type'."))

;; A rule's name is the atom before its `@` (§6.2): the one word that is a
;; `rule` by standing there, and `paint` is no other word's class.
(check-equal! "chr-markup: a rule's name takes the rule class"
              (list (list 'marked "rule" "paint"))
              (pieces-of-class "paint @ note(C, _) <=> C = red." "rule"))

;;; The anchors and the links a page draws (spec §4.4, §6.2, G9)

;; A type's own name is `def`; a constructor's and a labelled field's are
;; `def schema`, the class a generated name hangs off (G9, D31).
(check-equal! "chr-markup: a type is def, its constructor and field def schema"
              (list (list 'anchored "def" "def:color" "color")
                    (list 'anchored "def schema" "def:mix" "mix")
                    (list 'anchored "def schema" "def:mix-of" "of"))
              (pieces-marked ":- chr_type color ---> mix(of :: color)." 'anchored))

;; A positional field is written nowhere: its anchor is an empty run on its
;; constructor's token, after the constructor's own (§6.2, D35, G14).
(check-equal! "chr-markup: an unlabelled field is an empty run on its constructor"
              (list (list 'anchored "def" "def:pos" "pos")
                    (list 'anchored "def schema" "def:pt" "pt")
                    (list 'anchored "def schema" "def:pt-1" "")
                    (list 'anchored "def schema" "def:pt-2" ""))
              (pieces-marked ":- chr_type pos ---> pt(int, int)." 'anchored))

;; A type name the file declares is a use: the name itself is the link, and
;; the tooltip is G5's, verbatim (§4.6).
(check-equal! "chr-markup: a type this file declares is a use link"
              (list (list 'linked "use" "#def:var"
                          "type: defined in this file" "var"))
              (pieces-marked
               (string-append ":- chr_type t ---> t(x :: var).\n"
                              ":- chr_type var ---> v.\n")
               'linked))

;; A type name the file cannot place is plain text and no site: a `use_module`
;; type is T04's, and until it resolves nothing is marked (§6.2, §4.7).
(check-equal! "chr-markup: a type nothing declares is plain text"
              '()
              (pieces-marked ":- chr_type t ---> t(x :: number)." 'linked))

;; A built-in type is a word, not a name: no class and no site (§6.2).
(check-equal! "chr-markup: a built-in type is plain and no site"
              (list (cons "int" "plain") '())
              (list (assp (lambda (text) (string=? text "int"))
                          (classes-of ":- chr_type t ---> t(x :: int)."))
                    (pieces-marked ":- chr_type t ---> t(x :: int)." 'linked)))

;; A constraint and a function say which one a link lands on, and a type says
;; what it is (G5, §4.6): the export list's own entries.
(check-equal! "chr-markup: an export entry's tooltip names what it lands on"
              (list (list 'linked "use" "#def:size/1"
                          "function size/1: defined in this file" "size")
                    (list 'linked "use" "#def:c/1"
                          "constraint c/1: defined in this file" "c"))
              (pieces-marked
               (string-append ":- module(m, [fun size/1, c/1]).\n"
                              ":- chr_constraint c/1.\n"
                              ":- function (size(list(int)) -> int).\n")
               'linked))

;;; Keywords, and the quoted flag (spec §6.1, last paragraph)

(check-equal! "chr-markup: the word operators are keywords"
              (make-list 9 "keyword")
              (map cdr (classes-of "fun end is when requiring refining mod div rem")))

(check-equal! "chr-markup: a quoted atom is no keyword"
              (list (cons "'fun'" "plain")
                    (cons "(" "plain")
                    (cons "X" "variable")
                    (cons ")" "plain")
                    (cons "'chr_type'" "plain"))
              (classes-of "'fun'(X) 'chr_type'"))

;;; The header and the outline (spec §4.1, §4.6, G7)

;; The module's name is bare — a YCHR module is named without parentheses —
;; and every declaration is one entry in file order, the exported ones marked:
;; a `type(T/N)` entry stands for the type and all its constructors (§6.2).
(check-equal! "chr-markup: the module and the outline of a page"
              (list "probe"
                    (list (list "flag" 2 #t #f)
                          (list "yes" 2 #t #f)
                          (list "no" 2 #t #f)))
              (info-of (string-append ":- module(probe, [type(flag/0)]).\n"
                                      ":- chr_type flag ---> yes ; no.\n")))

;; A name the export list holds and the file does not declare is the export
;; list's own entry: the page titles it as an export, not as a definition the
;; resolver cannot see (D32).
(check-equal! "chr-markup: an export-list name is titled an export"
              (list "probe" (list (list "loc" 1 #t #t)))
              (info-of ":- module(probe, [type(loc/0)]).\n"))

;; A readable file with no header shows its path's last component without
;; `.chr`, and exports everything it declares (G7).
(check-equal! "chr-markup: a file with no module takes its path's name"
              (list "probe" (list (list "t" 1 #t #f) (list "a" 1 #t #f)))
              (info-of ":- chr_type t ---> a.\n"))

;;; The banner (spec §3, D22, G8)

;; G8's four sentences, verbatim, and at the line the bad token or bracket
;; starts on: the column the reader also knows is not in the sentence.
(check-equal! "chr-markup: G8's four sentences"
              (list (string-append
                     "Not highlighted: line 1 opens a string that never ends."
                     " The page is plain text (spec §3, D22).")
                    (string-append
                     "Not highlighted: line 1 opens a quoted atom that never ends."
                     " The page is plain text (spec §3, D22).")
                    (string-append
                     "Not highlighted: line 1 opens a bracket that never closes."
                     " The page is plain text (spec §3, D22).")
                    (string-append
                     "Not highlighted: line 1 closes a bracket that was never opened."
                     " The page is plain text (spec §3, D22)."))
              (list (banner-of "\"abc")
                    (banner-of "'ab")
                    (banner-of ":- module(m")
                    (banner-of "f(a))")))

;; N is the line the token starts on, not the line the file ends on.
(check-equal! "chr-markup: the banner names the token's own line"
              (string-append
               "Not highlighted: line 3 opens a quoted atom that never ends."
               " The page is plain text (spec §3, D22).")
              (banner-of "a.\nb.\n'x"))

;; A failed read is the banner over plain lines: no line of it is a piece,
;; so nothing in it can carry a class or a class's lie.
(check-equal! "chr-markup: a failed read is the banner and plain lines"
              (list 'broken
                    (string-append
                     "Not highlighted: line 1 opens a bracket that never closes."
                     " The page is plain text (spec §3, D22).")
                    (list ":- module(m" "x"))
              (lines-of ":- module(m\nx"))

;; A file the reader gave up on has no module and no outline: its name would be
;; a guess, and a guess in a header is a lie (D22, G7).
(check-equal! "chr-markup: a broken file has no header and no outline"
              'none
              (info-of ":- module(m, [type(flag/0)].\n"))

;;; The words (spec §6.1, §6.2; Note [Which words are directives] in
;;; (code-explorer chr-words))

;; The sixteen a directive may head with: §6.2's table and the fourteen
;; prefix words of YCHR's builtinOps at the pin.
(define directive-spellings
  (list "module" "use_module" "chr_constraint" "chr_type" "opaque_type"
        "function" "open_function" "class" "open_class" "extend_class_type"
        "extend_class" "extend_function" "inline" "constraint_use" "macro"
        "macro_decls"))

;; The six §6.2 gives a row: the four that declare a type or a name, module,
;; and use_module.
(define declaring-spellings
  (list "module" "use_module" "chr_type" "opaque_type" "chr_constraint"
        "function"))

(check-equal! "chr-words: the sixteen directive words"
              (make-list 16 #t)
              (map directive-word? directive-spellings))

(check-equal! "chr-words: no other word is a directive"
              (list #f #f #f #f #f)
              (list (directive-word? "type")
                    (directive-word? "modules")
                    (directive-word? "fun")
                    (directive-word? "Module")
                    (directive-word? "")))

(check-equal! "chr-words: the nine keyword words"
              (make-list 9 #t)
              (map keyword-word?
                   (list "is" "when" "requiring" "refining" "fun" "end"
                         "mod" "div" "rem")))

(check-equal! "chr-words: no other word is a keyword"
              (list #f #f #f)
              (list (keyword-word? "chrs") (keyword-word? "op") (keyword-word? "")))

;; The pin between the class table and the declaration parser: every declaring
;; word is a directive word, and strictly fewer of them, so the two lists cannot
;; drift apart in silence.
(check-equal! "chr-words: the declaring words are directive words"
              (list 6 (make-list 6 #t))
              (list (length declaring-spellings)
                    (map (lambda (name)
                           (and (declaring-directive-word? name)
                                (directive-word? name)))
                         declaring-spellings)))

(check-equal! "chr-words: ten of the sixteen declare nothing"
              (list 10 '())
              (list (length
                     (filter (lambda (name) (not (declaring-directive-word? name)))
                             directive-spellings))
                    (filter declaring-directive-word?
                            (list "inline" "class" "macro" "macro_decls"))))
