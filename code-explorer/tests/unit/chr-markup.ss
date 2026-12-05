;;; Tests for (code-explorer chr-markup) and (code-explorer chr-words): the
;;; class of a `.chr` token, the positions a class depends on, the anchors a
;;; page's declarations carry and the links they draw — into this page, and
;;; through §6.3's lookup into another module's — the module in the header, the
;;; outline, the banner's four sentences, the uses and the entries it hands the
;;; references pages, and the word lists (spec §4.3, §4.4, §4.6, §6.3, §3, §6.1,
;;; §6.2, D22, G8, D31, §8).
;;; Data only: a body is compared through the views below, never as HTML. What
;;; a file declares is (code-explorer chr-decl)'s, and its own tests pin every
;;; row; here the page is drawn from that data.
(import (chezscheme) (code-explorer chr-markup) (code-explorer chr-decl)
        (code-explorer chr-read) (code-explorer chr-words)
        (code-explorer chr-index) (code-explorer page) (code-explorer text)
        (code-explorer scheme-import) (code-explorer scheme-index)
        (code-explorer note-lookup)
        (prefix (ychr ground-types cx_scheme) cs:)
        (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_page) cx:)
        (prefix (ychr ground-types cx_chr) cr:))

;;; An index over nothing, for the pages that name only their own file: the
;;; checks that link into another module build one over the fixtures below.
(define empty-index (build-chr-index "." '()))

;;; The env those pages resolve their citations against: nothing of the repo is
;;; in it, so a citation of another file's Note finds none, which is the case
;;; the checks here write (§7).
(define empty-env (import-env-of '()))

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
    [(cx:hl_use_guess) "use guess"]
    [(cx:hl_use_schema) "use schema"]
    [(cx:hl_use_schema_guess) "use schema guess"]
    [(cx:hl_local) "use local"]
    [(cx:hl_unresolved) "unresolved"]))

;; A piece as the checks compare it: plain source, or a class and its text.
(define (piece-view piece)
  (match piece
    [(cx:plain str) (list 'plain str)]
    [(cx:marked mark str) (list 'marked (class-of mark) str)]
    [(cx:anchored mark anchor str) (list 'anchored (class-of mark) anchor str)]
    [(cx:def_link mark href anchor str)
     (list 'def_link (class-of mark) href anchor str)]
    [(cx:linked mark href title str) (list 'linked (class-of mark) href title str)]
    [(cx:occurrence clause str) (list 'occurrence clause str)]))

;; The classes of a read result's positions, as the page marks them:
;; (code-explorer chr-decl) finds the positions while it walks the sentences,
;; and the markup reads no sentence of its own.
(define (marks-of text result)
  (position-marks
   (cr:chr_info-positions (chr-info text result "vhc/chr/probe.chr"))))

;; The classes of a text's tokens, in file order, as (text . class) pairs:
;; the word a page writes, or "plain" for a token it leaves alone.
(define (classes-of text)
  (let ([result (read-chr text)])
    (match result
      [(cr:read_ok tokens _)
       (let ([marks (marks-of text result)])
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

;; The path a page of these checks draws: nothing is on disk at it, and the
;; index has no record of it, so the page walks its own text — and §6.3 looks
;; a module's file up from its directory (`vhc/chr`), which is where the
;; checks below put the files they name.
(define probe-path "vhc/chr/probe.chr")

;; Where a page of probe-path stands in the output tree.
(define probe-depth 3)

;; The href a definition's name writes on a page of probe-path: its own file's
;; references page, walked up from the depth the page is drawn at, and the
;; entry's anchor (§4.4, §8).
(define (entry-href anchor)
  (string-append (up-prefix probe-depth) "refs/" probe-path ".html#" anchor))

;; A page's record (cx_page's page_output): the body, the header's record, the two
;; records it hands the references pages and the report's gap, drawn from a text at
;; path, at depth, against index, with env for the Notes its citations look up
;; (§7).
(define (page-of text path depth index env)
  (chr-page-output text (read-chr text) path depth index env))

;; The pieces of a text's lines, as the checks compare them, or its banner
;; and its plain lines when it does not read.
(define (lines-of text)
  (let ([body (cx:page_output-body
               (page-of text probe-path probe-depth empty-index empty-env))])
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

;; Is the piece's view one a hover marks (spec §6.3, §9)? A variable's occurrence,
;; which carries its clause number, or a `variable` mark — the `_` no clause
;; numbers.
(define (variable-piece? piece)
  (cond
    [(eq? (car piece) 'occurrence) #t]
    [(eq? (car piece) 'marked) (string=? (cadr piece) "variable")]
    [else #f]))

;; The text a piece holds, as the source spells it.
(define (piece-words piece)
  (match piece
    [(cx:plain str) str]
    [(cx:marked mark str) str]
    [(cx:anchored mark anchor str) str]
    [(cx:def_link mark href anchor str) str]
    [(cx:linked mark href title str) str]
    [(cx:occurrence clause str) str]))

;; The pieces of a text's page's lines, as `cx` pieces rather than as views: what a
;; check reading a whole line's text wants.
(define (page-pieces text)
  (match (cx:page_output-body (page-of text probe-path probe-depth empty-index empty-env))
    [(cx:code_body lines) lines]
    [else '()]))

;; The page of a `.chr` file of the repo, drawn at probe-path.
(define (file-lines path) (lines-of (read-file->string path)))

;; What a text's page says about its header and outline, as (module, the
;; outline's rows), or 'none for a file the reader gave up on.
(define (info-of text)
  (let ([info (cx:page_output-info
               (page-of text probe-path probe-depth empty-index empty-env))])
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
  (let ([body (cx:page_output-body
               (page-of text probe-path probe-depth empty-index empty-env))])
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

;;; A variable's occurrences and their clause (spec §6.3, §9)

;; One rule, one clause: `C` stands twice in clause 1 and both occurrences carry
;; its number, and the `_` carries none — §6.3 gives each `_` a variable of its
;; own.
(check-equal! "chr-markup: a variable's occurrence draws its clause's number"
              (list (list 'occurrence 1 "C")
                    (list 'marked "variable" "_")
                    (list 'occurrence 1 "C"))
              (filter variable-piece?
                      (all-pieces "paint @ note(C, _) <=> C = red.")))

;; The number is the clause's, not the name's: `A` and `B` are one name each, in
;; two clauses of the file.
(check-equal! "chr-markup: two clauses, two numbers"
              (list (list 'occurrence 1 "A")
                    (list 'occurrence 1 "A")
                    (list 'occurrence 2 "B")
                    (list 'occurrence 2 "B"))
              (filter variable-piece?
                      (all-pieces (string-append "p @ c(A) <=> A = r.\n"
                                                 "q @ d(B) <=> B = r."))))

;; The fixture's own page: its declarations and their sites stand on lines 7 to
;; 21, its sites on the Notes at 31 and after, and its occurrences on 25 and 27
;; (Note [A variable's occurrences are a second list of positions] in
;; (code-explorer chr-markup)). An append of the two lists would put the Notes'
;; sites behind the occurrence at 25 and the page would stop, so the lines coming
;; out whole and in order is the merge's check. Every line's pieces spell the
;; source line, which no lost or doubled piece survives.
(check-equal! "chr-markup: a page's sites and its occurrences merge in file order"
              (list (list (list 'occurrence 1 "C")
                          (list 'marked "variable" "_")
                          (list 'occurrence 1 "C"))
                    (list (list 'occurrence 2 "X")
                          (list 'occurrence 2 "Y")
                          (list 'occurrence 2 "Y"))
                    #t #t)
              (let* ([path "code-explorer/tests/fixtures/tree/nested/decl.chr"]
                     [text (read-file->string path)]
                     [pieces (page-pieces text)]
                     [lines (map (lambda (one) (map piece-view one)) pieces)]
                     [source (split-lines text)])
                (list (filter variable-piece? (list-ref lines 24))
                      (filter variable-piece? (list-ref lines 26))
                      (= (length pieces) (length source))
                      (andmap (lambda (one line)
                                (string=? (apply string-append (map piece-words one))
                                          line))
                              pieces source))))

;; The other direction of the merge, which no page of the repo writes yet: a rule
;; before a site — here an entry of an import, which is drawn plain text (§4.7).
;; The occurrence must come first in the engine's one list: an append would put
;; the entry's site at line 2 behind the cursor the token of line 1 left, and the
;; page would stop there (spec §4.4).
(check-equal! "chr-markup: a site after an occurrence still reaches the cursor"
              (list (list (list 'occurrence 1 "X"))
                    ":- use_module(base, [type(t/0)]).")
              (let* ([text (string-append "p @ c(X) <=> true.\n"
                                          ":- use_module(base, [type(t/0)]).\n")]
                     [pieces (page-pieces text)]
                     [lines (map (lambda (one) (map piece-view one)) pieces)])
                (list (filter variable-piece? (car lines))
                      (apply string-append (map piece-words (list-ref pieces 1))))))

;;; The anchors and the links a page draws (spec §4.4, §6.2, G9, §8)

;; A type's own name is `def`; a constructor's and a labelled field's are
;; `def schema`, the class a generated name hangs off (G9, D31). Each is the
;; span inside the link to its entry, and no run of the line is left bare.
(check-equal! "chr-markup: a type is def, its constructor and field def schema"
              (list (list (list 'def_link "def" (entry-href "def:color")
                                "def:color" "color")
                          (list 'def_link "def schema" (entry-href "def:mix")
                                "def:mix" "mix")
                          (list 'def_link "def schema" (entry-href "def:mix-of")
                                "def:mix-of" "of"))
                    '())
              (list (pieces-marked ":- chr_type color ---> mix(of :: color)."
                                   'def_link)
                    (pieces-marked ":- chr_type color ---> mix(of :: color)."
                                   'anchored)))

;; The href is the page's own file's references page, the page's depth up, and
;; the entry's anchor: the same string a reader's browser resolves.
(check-equal! "chr-markup: a declaration's name links to its entry"
              (list 'def_link "def"
                    "../../../refs/vhc/chr/probe.chr.html#def:color"
                    "def:color" "color")
              (car (pieces-marked ":- chr_type color ---> mix(of :: color)."
                                  'def_link)))

;; A positional field is written nowhere: its anchor is an empty run on its
;; constructor's token, after the constructor's own (§6.2, D35, G14). An empty
;; run is nothing to wrap, so it stays bare, and the runs with text are links.
(check-equal! "chr-markup: an unlabelled field is an empty run on its constructor"
              (list (list (list 'def_link "def" (entry-href "def:pos")
                                "def:pos" "pos")
                          (list 'def_link "def schema" (entry-href "def:pt")
                                "def:pt" "pt"))
                    (list (list 'anchored "def schema" "def:pt-1" "")
                          (list 'anchored "def schema" "def:pt-2" "")))
              (list (pieces-marked ":- chr_type pos ---> pt(int, int)." 'def_link)
                    (pieces-marked ":- chr_type pos ---> pt(int, int)." 'anchored)))

;; An export list's name is no link: the header holds it, the file declares
;; nothing of the sort, so its anchor is an `exp:` one and no references page has
;; an entry for it (§4.4, §8, D32).
(check-equal! "chr-markup: an export list's name is no link"
              (list (list (list 'anchored "def" "exp:loc" "loc")) '())
              (list (pieces-marked ":- module(m, [type(loc/0)])." 'anchored)
                    (pieces-marked ":- module(m, [type(loc/0)])." 'def_link)))

;; A type name the file declares is a use: the name itself is the link, and
;; the tooltip is G5's, verbatim (§4.6).
(check-equal! "chr-markup: a type this file declares is a use link"
              (list (list 'linked "use" "#def:var"
                          "type: defined in this file" "var"))
              (pieces-marked
               (string-append ":- chr_type t ---> t(x :: var).\n"
                              ":- chr_type var ---> v.\n")
               'linked))

;; A type name the file cannot place draws no link: it has no anchor and no
;; page to send a reader to, so the page marks it and links it nowhere (§4.7).
;; The mark itself is the check below.
(check-equal! "chr-markup: a type nothing declares draws no link"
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

;;; A link into another module (spec §4.4, §4.6, §6.3, G13)

;; The pages of this section are drawn from a text at a path in a directory the
;; fixtures fill, against an index of those files: §6.3's steps and the tooltip
;; that names the module are what is under test, and the files are real ones.

;; The index of a using file and the module next to it: §6.3's first step.
(define chr-use-index
  (build-chr-index "." (list "tests/unit/data/chr-use/base.chr"
                             "tests/unit/data/chr-use/useb.chr")))

;; The index of the file the entry checks import: it declares a type, a
;; constraint and a function (§6.2).
(define entries-index
  (build-chr-index "." (list "tests/unit/data/chr-entries/mod.chr")))

;; The index of the two files named hit.chr, one two directories from the
;; probes and one three: §6.3's third step, with several candidates.
(define hit-index
  (build-chr-index "." (list "tests/unit/data/chr-guess/other/hit.chr"
                             "tests/unit/data/chr-guess/sub/deep/hit.chr")))

;; The pieces of a page drawn from text at path, at depth, against index, in
;; document order: the same view lines-of compares.
(define (pieces-of-page text path depth index)
  (let ([body (cx:page_output-body (page-of text path depth index empty-env))])
    (match body
      [(cx:code_body lines)
       (fold-right append '() (map (lambda (pieces) (map piece-view pieces)) lines))]
      [(cx:broken_body banner lines) '()]
      [(cx:text_body lines) '()]
      [(cx:stub_body reason size) '()])))

;; The pieces of such a page that are one view of a piece.
(define (view-of-page text path depth index view)
  (filter (lambda (piece) (eq? (car piece) view))
          (pieces-of-page text path depth index)))

;; The pieces of one line of a page drawn with env for its citations: the
;; citation checks draw a page of one Note and one citation, and what they
;; compare is the citation's line (§7).
(define (line-pieces text path depth index env line)
  (let ([body (cx:page_output-body (page-of text path depth index env))])
    (match body
      [(cx:code_body lines) (map piece-view (list-ref lines (- line 1)))]
      [else '()])))

;; The links of such a page.
(define (links-of-page text path depth index)
  (view-of-page text path depth index 'linked))

;; The links of such a page that land on a declaration: a module's link lands
;; on none, so its title names no row (§6.2, §4.6).
(define (anchor-links-of-page text path depth index)
  (filter (lambda (link) (not (starts-with? (link-title link) "module ")))
          (links-of-page text path depth index)))

;; The class, the href, the title and the text of a link as piece-view builds
;; it: a check reads these, and never the list by position.
(define (link-class link) (list-ref link 1))
(define (link-href link) (list-ref link 2))
(define (link-title link) (list-ref link 3))
(define (link-text link) (list-ref link 4))

;; The text a plain or marked piece holds, for a check that looks a word up.
(define (piece-text piece) (list-ref piece 1))

;; The one piece of a page whose text is str, or none.
(define (piece-with str text path depth index)
  (find (lambda (piece) (string=? (piece-text piece) str))
        (pieces-of-page text path depth index)))

;; The href a link of a page at tests/unit/data/<dir>/probe.chr writes to
;; another file's page: the page's own path, walked up from a directory five
;; components down (G13).
(define (href-from-five path) (string-append "../../../../../src/" path))

;; The same from a page at tests/unit/data/chr-guess/sub/probe.chr, six
;; components down.
(define (href-from-six path) (string-append "../../../../../../src/" path))

;; A type name another module declares is a link to that page's anchor, and the
;; tooltip says the module it is defined in (§4.6, §6.3, G5's `type:` row).
;; The href is the other page's own path, walked up from this page's
;; directory: five components of `tests/unit/data/chr-use/probe.chr`, so five
;; `../` (G13).
(check-equal! "chr-markup: a type another module declares links to its page"
              (list (list 'linked "use"
                          (href-from-five
                           "tests/unit/data/chr-use/base.chr.html#def:thing")
                          "type: defined in base" "thing"))
              (anchor-links-of-page
               (string-append ":- module(probe, []).\n"
                              ":- use_module(base).\n"
                              ":- chr_type t ---> t(x :: thing).\n")
               "tests/unit/data/chr-use/probe.chr" 5 chr-use-index))

;; An entry of an import list is a link to the declaration it names, and the
;; tooltip names the row it lands on: a type, a constraint, a function (§6.2,
;; §4.6).
(check-equal! "chr-markup: an import's entry links to the declaration it names"
              (list (list 'linked "use"
                          (href-from-five
                           "tests/unit/data/chr-entries/mod.chr.html#def:thing")
                          "type: defined in mod" "thing")
                    (list 'linked "use"
                          (href-from-five
                           "tests/unit/data/chr-entries/mod.chr.html#def:c/1")
                          "constraint c/1: defined in mod" "c")
                    (list 'linked "use"
                          (href-from-five
                           "tests/unit/data/chr-entries/mod.chr.html#def:f/1")
                          "function f/1: defined in mod" "f"))
              (anchor-links-of-page
               (string-append ":- module(probe, []).\n"
                              ":- use_module(mod, [type(thing/0), c/1, fun f/1]).\n")
               "tests/unit/data/chr-entries/probe.chr" 5 entries-index))

;; The two files of the corpus the check below reads: `one/1`, which
;; `checker/ty.chr` declares, and `checker/infer.chr`, whose body says
;; `one(t_bool)` in an argument (spec §6.3).
(define type-index
  (build-chr-index "." (list "checker/ty.chr" "checker/infer.chr")))

;; A constructor another module declares is a link to that page, and its
;; tooltip names the type the constructor belongs to — the one fact about the
;; row a site does not carry, so it is read off the target file's own record
;; (§4.6, §6.4, §6.3).
(check-equal! "chr-markup: a cross-module constructor's tooltip names its type"
              (list (list 'linked "use"
                          "../../src/checker/ty.chr.html#def:one"
                          "constructor of res: defined in ty" "one"))
              (filter (lambda (piece)
                        (and (eq? (car piece) 'linked)
                             (string=? (link-text piece) "one")))
                      (line-pieces (read-file->string "checker/infer.chr")
                                   "checker/infer.chr" 2 type-index empty-env 600)))

;; The two files the check below reads: `checker.chr`, whose line 27 is a goal,
;; and `checker/infer.chr`, which declares the constraint that goal names.
(define checker-index
  (build-chr-index "." (list "checker/checker.chr" "checker/infer.chr")))

;; The corpus's own cross-module body link: `checker.chr:27` is
;; `infer_groups(o_library(Name), Groups)`, so the page links `infer_groups` to
;; the other file's anchor with §4.6's words. The page stands two deep, under
;; `src/checker/`, and the href walks the two steps up (G13, §6.3).
(check-equal! "chr-markup: a goal naming another module's constraint links"
              (list (list 'linked "use"
                          "../../src/checker/infer.chr.html#def:infer_groups/2"
                          "constraint infer_groups/2: defined in infer"
                          "infer_groups"))
              (filter (lambda (piece)
                        (and (eq? (car piece) 'linked)
                             (string=? (link-text piece) "infer_groups")))
                      (line-pieces (read-file->string "checker/checker.chr")
                                   "checker/checker.chr" 2 checker-index empty-env 27)))

;; A `use_module` names a page: the module's name is a link to its file, and
;; the tooltip is G5's `module M: PATH` (§4.4, §4.6, §6.3).
(check-equal! "chr-markup: use_module links the module's page"
              (list (list 'linked "use"
                          (href-from-five "tests/unit/data/chr-use/base.chr.html")
                          "module base: tests/unit/data/chr-use/base.chr" "base"))
              (links-of-page ":- module(probe, []).\n:- use_module(base).\n"
                             "tests/unit/data/chr-use/probe.chr" 5 chr-use-index))

;; A module with no file of the run is plain text, and the page links nothing:
;; a link to a page that is not there is worse than none (§4.7).
(check-equal! "chr-markup: a module with no file is plain text"
              (list (list 'plain "lists") '())
              (let* ([text ":- module(probe, []).\n:- use_module(lists).\n"]
                     [path "tests/unit/data/chr-use/probe.chr"])
                (list (piece-with "lists" text path 5 chr-use-index)
                      (links-of-page text path 5 chr-use-index))))

;; A name of a module whose file the run has not is no link either: nothing
;; places it, so the page marks it `tok unresolved` and links nothing (§6.3,
;; §4.7).
(check-equal! "chr-markup: a name of a module with no file is marked unresolved"
              (list (list (list 'marked "unresolved" "ghost")) '())
              (let* ([text (string-append ":- module(probe, []).\n"
                                          ":- use_module(absent).\n"
                                          "p <=> ghost.\n")]
                     [path "tests/unit/data/chr-use/probe.chr"])
                (list (filter (lambda (piece)
                                (and (eq? (car piece) 'marked)
                                     (string=? (list-ref piece 2) "ghost")))
                              (pieces-of-page text path 5 chr-use-index))
                      (links-of-page text path 5 chr-use-index))))

;; A type name nothing declares is `tok unresolved` (§4.7, G11): the page marks
;; it, and the report counts it. It is no plain word and no link.
(check-equal! "chr-markup: a type nothing declares is marked unresolved"
              (list (list 'marked "unresolved" "ghost"))
              (pieces-of-class
               (string-append ":- module(probe, []).\n"
                              ":- chr_type t ---> t(x :: ghost).\n")
               "unresolved"))

;; An entry of an import list that the module does not declare is plain text:
;; it names another module's declaration, and no page can say what it is
;; (§4.7). The report leaves it out for the same reason.
(check-equal! "chr-markup: an import's entry nothing declares is plain"
              (list (list 'plain "zero"))
              (filter (lambda (piece) (string=? (piece-text piece) "zero"))
                      (pieces-of-page
                       ":- module(probe, []).\n:- use_module(mod, [type(zero/0)]).\n"
                       "tests/unit/data/chr-entries/probe.chr" 5 entries-index)))

;;; The Notes and the citations of them (spec §7, Note [A Note and a citation
;;; are a run of a comment] in (ychr ground-types cx_chr))

;; A Note's title is anchored inside a link to the entry the title has on the
;; file's references page, and it is `def`, as a definition's name is: the run
;; and its anchor are the page's, the link the references page's (§4.4, §8).
(check-equal! "chr-markup: a Note's title is a link to its references entry"
              (list (list 'def_link "def" (entry-href "def:Here") "def:Here"
                          "Note [Here]"))
              (view-of-page "% Note [Here]\n" probe-path probe-depth
                            empty-index 'def_link))

;; A citation of the file's own Note is a use of it: the words of `Note [Here]`
;; are the link, and it opens this page's own anchor (§7). The `%` and what
;; follows the run are the comment they are.
(check-equal! "chr-markup: a citation of the file's own Note opens its anchor"
              (list (list 'marked "comment" "% See ")
                    (list 'linked "use" "#def:Here"
                          "note: defined in this file" "Note [Here]")
                    (list 'marked "comment" "."))
              (line-pieces
               "% Note [Here]\n% See Note [Here].\n" probe-path probe-depth
               empty-index empty-env 2))

;; A citation of another file's Note is a link to that page, and — a file only
;; §6.3's third step found — a guess, which says why (§4.6, D22, §7).
(check-equal! "chr-markup: a citation of another file's Note is a dotted link"
              (list (list 'marked "comment" "% See ")
                    (list 'linked "use guess"
                          (string-append (up-prefix probe-depth)
                                         "src/deep/other.chr.html#def:Far")
                          (string-append
                           "note: defined in other"
                           " (guess: no Note of that title in this file)")
                          "Note [Far]")
                    (list 'marked "comment" "."))
              (line-pieces
               "% See Note [Far].\n" probe-path probe-depth empty-index
               (let ([env (import-env-of '())])
                 (add-file-notes! env "deep/other.chr"
                                  (list (cs:make-note_ref "Far" "deep/other.chr"
                                                          "def:Far" (some "other"))))
                 env) 1))

;; A citation that finds no Note is the comment's own text: no link, the class
;; the words had, and the report's third list takes the row (§4.4, §7, D47).
(check-equal! "chr-markup: a citation that finds no Note stays the comment"
              (list (list 'marked "comment" "% See ")
                    (list 'marked "comment" "Note [Nowhere]")
                    (list 'marked "comment" "."))
              (line-pieces "% See Note [Nowhere].\n" probe-path probe-depth
                           empty-index empty-env 1))

;;; The guess's class and its reason (spec §4.4, §4.6, D22)

;; The two files named hit.chr of tests/unit/data/chr-guess: §6.3's third step
;; picks the nearer one, the page says it is a guess, and the tooltip says how
;; many files it chose between (§4.6). A fixture, so the behaviour never
;; depends on a spike.
(check-equal! "chr-markup: a guessed module link is dotted and says why"
              (list (list 'linked "use guess"
                          (href-from-six
                           "tests/unit/data/chr-guess/sub/deep/hit.chr.html")
                          (string-append
                           "module hit: tests/unit/data/chr-guess/sub/deep/hit.chr"
                           " (guess: 2 files named hit.chr)")
                          "hit"))
              (links-of-page
               ":- module(probe, []).\n:- use_module(hit).\n"
               "tests/unit/data/chr-guess/sub/probe.chr" 6 hit-index))

;; One candidate at the third step: the tail names the file that is missing,
;; and the link is a guess all the same. The probe borrows the tie's own file,
;; which stands in another directory from it.
(check-equal! "chr-markup: a third-step guess names the file it missed"
              (list (list 'linked "use guess"
                          (href-from-five "tests/unit/data/chr-guess/tie1/dup.chr.html")
                          (string-append
                           "module dup: tests/unit/data/chr-guess/tie1/dup.chr"
                           " (guess: no dup.chr in this directory or chr/)")
                          "dup"))
              (links-of-page
               ":- module(probe, []).\n:- use_module(dup).\n"
               "tests/unit/data/chr-guess/probe.chr" 5
               (build-chr-index "." (list "tests/unit/data/chr-guess/tie1/dup.chr"))))

;; A type name §6.3's third step places is a guess too: the same class, and the
;; same tail after the tooltip that names the module.
(check-equal! "chr-markup: a guessed type link is dotted and says why"
              (list (list 'linked "use guess"
                          (href-from-six
                           "tests/unit/data/chr-guess/sub/deep/hit.chr.html#def:flag")
                          (string-append "type: defined in hit"
                                         " (guess: 2 files named hit.chr)")
                          "flag"))
              (anchor-links-of-page
               (string-append ":- module(probe, []).\n:- use_module(hit).\n"
                              ":- chr_type t ---> t(x :: flag).\n")
               "tests/unit/data/chr-guess/sub/probe.chr" 6 hit-index))

;; A name two imports provide is a guess about the name and not about a file:
;; both files are §6.3's first step, so the tail says what is really wrong
;; rather than naming a third step that did not happen (§6.3, §4.6). No import
;; carries a list, so the entries bring in no link of their own and the page's
;; only link is the type name's.
(check-equal! "chr-markup: a name two imports provide says so"
              (list (list 'linked "use guess"
                          (href-from-five
                           "tests/unit/data/chr-entries/mod2.chr.html#def:thing")
                          (string-append "type: defined in mod2"
                                         " (guess: another import provides it too)")
                          "thing"))
              (anchor-links-of-page
               (string-append ":- module(probe, []).\n"
                              ":- use_module(mod2).\n"
                              ":- use_module(mod).\n"
                              ":- chr_type probe ---> p(x :: thing).\n")
               "tests/unit/data/chr-entries/probe.chr" 5
               (build-chr-index "." (list "tests/unit/data/chr-entries/mod.chr"
                                          "tests/unit/data/chr-entries/mod2.chr"))))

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

;;; What a page hands the references pages (spec §8, §10 step 2)

;; The `.chr` files the two checks below draw: the fixture tree's, read as the
;; generator reads them.
(define decl-chr-path "code-explorer/tests/fixtures/tree/nested/decl.chr")
(define broken-chr-path "code-explorer/tests/fixtures/tree/nested/broken.chr")

;; What a page's uses record says, as the checks compare it: the file the record
;; names and how many uses it holds, or 'none for a file the reader gave up on.
(define (page-uses text path depth index)
  (let ([uses (cx:page_output-uses (page-of text path depth index empty-env))])
    (if uses
        (list (cx:file_uses-path uses) (length (cx:file_uses-uses uses)))
        'none)))

;; What the converter gives for the same text at path, out of the record the
;; page drew from: the page's answer and this one must be the same rows.
(define (file-uses-of text path index)
  (let ([uses (chr-file-uses path (split-lines text)
                             (chr-place path (chr-info text (read-chr text) path)
                                        index empty-env))])
    (list (cx:file_uses-path uses) (length (cx:file_uses-uses uses)))))

;; Fourteen uses: five the export list's entries, four the types below it spell
;; (`type(loc/0)` names no declaration, so it is no use at all), four the body's
;; names — the `note` of line 25 and of line 27, line 29's equation head and the
;; `red` right of line 25's `=`, which is a value and a constructor (§6.3) — and
;; the citation of the page's own Note. The record is the converter's, for the
;; same record the page drew from.
(check-equal! "chr-markup: a .chr page hands its uses to the references pages"
              (list (list "nested/decl.chr" 14) (list "nested/decl.chr" 14))
              (let ([text (read-file->string decl-chr-path)])
                (list (page-uses text "nested/decl.chr" 2 empty-index)
                      (file-uses-of text "nested/decl.chr" empty-index))))

;; A file the reader gave up on contributes nothing: its lines are plain text
;; and hold no site (§3, D22).
(check-equal! "chr-markup: a file the reader gives up on has no uses"
              'none
              (page-uses (read-file->string broken-chr-path) "nested/broken.chr" 2
                         empty-index))

;; A file that reads gets a record even with no use in it: an empty list is not
;; the same answer as no record.
(check-equal! "chr-markup: a file with no use still gets a record"
              (list "nested/plain.chr" '())
              (let ([uses (cx:page_output-uses
                           (page-of ":- module(plain).\n\n:- chr_type t ---> a.\n"
                                    "nested/plain.chr" 2 empty-index empty-env))])
                (if uses
                    (list (cx:file_uses-path uses) (cx:file_uses-uses uses))
                    'none)))

;; What a page's entries record says, as the checks compare it: the file the record
;; names and how many entries it holds, or 'none for a file the reader gave up on.
(define (page-entries text path depth index)
  (let ([entries (cx:page_output-entries (page-of text path depth index empty-env))])
    (if entries
        (list (cx:file_entries-path entries)
              (length (cx:file_entries-entries entries)))
        'none)))

;; Seventeen: three types (`color`, `pos`, `opaque`), five constructors (`color`'s
;; four and `pos`'s `pt`), three fields (`color`'s labelled one and `pos`'s two
;; positional ones), two constraints, three functions and the Note the file's
;; `%` comment declares. The two rules and the export list's own `loc` are no
;; entry (§8); (code-explorer chr-index)'s check is where the list itself is
;; pinned.
(check-equal! "chr-markup: a .chr page hands its entries to the references pages"
              (list "nested/decl.chr" 17)
              (page-entries (read-file->string decl-chr-path) "nested/decl.chr" 2
                            empty-index))

;; A file the reader gave up on contributes no entry: its lines are plain text and
;; hold no declaration (§3, D22).
(check-equal! "chr-markup: a file the reader gives up on has no entries"
              'none
              (page-entries (read-file->string broken-chr-path) "nested/broken.chr" 2
                            empty-index))

;;; §6.3's last bullet: a `host:` call (spec §6.3)

;; The tracked Scheme files, git's answer: the `.sls` and `.ss` ones, since a
;; `.scm` is no Scheme file here (§3).
(define (tracked-scheme-paths)
  (let ([status (system (string-append
                         "git -c core.quotePath=false ls-files > "
                         "build/explorer-chr-markup-files.txt"))])
    (if (= 0 status)
        (filter (lambda (path)
                  (and (> (string-length path) 0)
                       (let ([n (string-length path)])
                         (or (and (>= n 4)
                                  (string=? (substring path (- n 4) n) ".sls"))
                             (and (>= n 3)
                                  (string=? (substring path (- n 3) n) ".ss"))))))
                (split-lines
                 (read-file->string "build/explorer-chr-markup-files.txt")))
        '())))

;; The env of every tracked Scheme file: the run's own answer to a `host:` call
;; (§6.3).
(define hosts-env (index-env (build-index "." (tracked-scheme-paths))))

;; Every piece of a page drawn from text at path, at depth, against index and
;; env, in document order: the view lines-of compares, for its `host:` half.
(define (pieces-of-page-env text path depth index env)
  (match (cx:page_output-body (page-of text path depth index env))
    [(cx:code_body lines)
     (fold-right append '() (map (lambda (pieces) (map piece-view pieces)) lines))]
    [else '()]))

;; The links of such a page, in document order.
(define (links-of-page-env text path depth index env)
  (filter (lambda (piece) (eq? (car piece) 'linked))
          (pieces-of-page-env text path depth index env)))

;; The guessed links of such a page: a body's only guesses are `host:` calls'.
(define (host-links-of-page text path depth index env)
  (filter (lambda (link) (string=? (link-class link) "use guess"))
          (links-of-page-env text path depth index env)))

;; checker/ty_print.chr's two calls on lines 150 and 151: each is a guess link
;; to the procedure's own definition in checker/hosts.sls, class `use guess`
;; (§4.4, D32), and its tooltip G5's words with §6.3's tail.
(check-equal!
 "chr-markup: ty_print.chr's two host: calls are guess links to hosts.sls"
 (list (list 'linked "use guess"
             "../../src/checker/hosts.sls.html#def:vhc_symbol_text"
             (string-append
              "top-level: defined in (checker hosts)"
              " (guess: one top-level definition of that name in the repo)")
             "vhc_symbol_text")
       (list 'linked "use guess"
             "../../src/checker/hosts.sls.html#def:vhc_int_text"
             (string-append
              "top-level: defined in (checker hosts)"
              " (guess: one top-level definition of that name in the repo)")
             "vhc_int_text"))
 (host-links-of-page (read-file->string "checker/ty_print.chr")
                     "checker/ty_print.chr" 2 empty-index hosts-env))

;;; A body's names (§6.3): a head's and a goal's link into this page, a
;;; built-in stays plain, and a name nothing answers is the mark the report
;;; counts

;; The pieces of one line that are a name or a run: a link, an occurrence, and a
;; marked variable or rule. A page's operators and separators are marked too,
;; and the order the tests below ask about is not theirs.
(define (body-pieces-of text line)
  (filter (lambda (piece)
            (cond
              [(eq? (car piece) 'linked) #t]
              [(eq? (car piece) 'occurrence) #t]
              [(eq? (car piece) 'marked)
               (let ([class (cadr piece)])
                 (or (string=? class "variable") (string=? class "rule")))]
              [else #f]))
          (list-ref (lines-of text) (- line 1))))

;; One rule holds a site before its runs and a site after them: `note` stands in
;; the head, then `C` and `_` are runs, and `note` is the goal after them. The
;; engine's cursor only moves forward, so a merge that appended one list to the
;; other would stop the page here (§4.4, Note [A variable's occurrences are a
;; second list of positions]).
(check-equal!
 "chr-markup: a site and a run on one line merge in both orders"
 (list (list 'marked "rule" "paint")
       (list 'linked "use" "#def:note/2" "constraint note/2: defined in this file"
             "note")
       (list 'occurrence 1 "C")
       (list 'marked "variable" "_")
       (list 'linked "use" "#def:note/2" "constraint note/2: defined in this file"
             "note")
       (list 'occurrence 1 "C"))
 (body-pieces-of (string-append ":- chr_constraint note(any, any).\n"
                                "paint @ note(C, _) <=> note(C, \"a\").\n")
                 2))

;; A head's name is a link into this page: the class `use` and not `use guess`
;; (§4.3), and the tooltip is the one its declaration has (§4.6, G5).
(check-equal! "chr-markup: a head's name links to its own declaration"
              (list 'linked "use" "#def:note/2"
                    "constraint note/2: defined in this file" "note")
              (car (filter (lambda (piece) (eq? (car piece) 'linked))
                           (body-pieces-of (string-append
                                            ":- chr_constraint note(any, any).\n"
                                            "note(X, Y) <=> true.\n")
                                           2))))

;; A piece of plain text that spells word.
(define (plain-piece? word piece)
  (and (eq? (car piece) 'plain) (string=? (cadr piece) word)))

;; A piece marked `tok unresolved`.
(define (unresolved-piece? piece)
  (and (eq? (car piece) 'marked) (string=? (cadr piece) "unresolved")))

;; A built-in is plain text and no mark: §6.3's miss rule asks the language
;; before it calls a name unresolved, and `length` is the prelude's (§4.7). The
;; file's own head is a name nothing answers, so the two sit side by side.
(check-equal! "chr-markup: a builtin is plain, not tok unresolved"
              (list (list (list 'plain "length"))
                    (list (list 'marked "unresolved" "p")))
              (let ([pieces (all-pieces (string-append
                                         ":- use_module(library(lists)).\n"
                                         "p(X) <=> length(X).\n"))])
                (list (filter (lambda (piece) (plain-piece? "length" piece)) pieces)
                      (filter unresolved-piece? pieces))))

;; A name neither the file nor the language answers is `tok unresolved`, which is
;; what the report counts (§4.7, G11).
(check-equal! "chr-markup: a name the file does not answer is tok unresolved"
              (list (list 'marked "unresolved" "p")
                    (list 'marked "unresolved" "q"))
              (filter unresolved-piece? (all-pieces "p(X) <=> q(X).\n")))

;; A name the env has no definition of is no link and a mark the report counts:
;; the fixture's `vhc_test`, which no Scheme file defines (§4.7).
(check-equal!
 "chr-markup: a host: call no Scheme file defines is marked unresolved"
 (list '() (list (list 'marked "unresolved" "vhc_test")))
 (let ([text (read-file->string "tests/unit/data/chr_prog/chr_prog.chr")])
   (list (host-links-of-page text "x/chr_prog.chr" 2 empty-index hosts-env)
         (filter (lambda (piece)
                   (and (eq? (car piece) 'marked)
                        (string=? (cadr piece) "unresolved")))
                 (pieces-of-page-env text "x/chr_prog.chr" 2 empty-index
                                     hosts-env)))))
