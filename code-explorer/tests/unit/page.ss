;;; Tests for (code-explorer page): the document, the lines, the
;;; breadcrumbs, the sidebar, the escaping and the page record. No files: a
;;; file's body is built here, not read.
(import (chezscheme) (code-explorer page) (code-explorer tests harness)
        (vhc std) (prefix (ychr ground-types cx_page) cx:))

;; Does str have sub in it?
(define (contains? str sub)
  (let ([len (string-length str)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) len) #f]
        [(string=? (substring str i (+ i m)) sub) #t]
        [else (loop (+ i 1))]))))

;; How many times sub occurs in str.
(define (count-of str sub)
  (let ([len (string-length str)] [m (string-length sub)])
    (let loop ([i 0] [n 0])
      (cond
        [(> (+ i m) len) n]
        [(string=? (substring str i (+ i m)) sub) (loop (+ i 1) (+ n 1))]
        [else (loop (+ i 1) n)]))))

;;; A whole document

(define-values (code-page code-page-hrefs code-record)
  (file-page "vhc/std.sls" (cx:make-text_body (list "one" "two" "three")) none 2))

(check! "page: a complete document"
        (and (contains? code-page "<!DOCTYPE html>\n")
             (contains? code-page "<meta charset=\"utf-8\">\n")
             (= 1 (count-of code-page "<body"))
             (let ([n (string-length code-page)])
               (string=? (substring code-page (- n 8) n) "</html>\n"))))

;;; The lines

(check-equal! "page: one anchor per line" (list 1 1 1 0)
              (list (count-of code-page "id=\"L1\"")
                    (count-of code-page "id=\"L2\"")
                    (count-of code-page "id=\"L3\"")
                    (count-of code-page "id=\"L4\"")))

(check-equal! "page: the number is a link to its line" 1
              (count-of code-page "<a class=\"ln\" href=\"#L2\">2</a>"))

;; The code cell holds the line, and nothing else: no number in it.
(check! "page: the code cell holds the line alone"
        (contains? code-page
                   "<a class=\"ln\" href=\"#L1\">1</a><span class=\"src\">one</span>"))

;;; The record of what a page shows

;; The kind and the line count come from the same match as the markup, so a
;; stub can't be recorded as a text page.
(check-equal! "page: a text body records text"
              (list "vhc/std.sls" #t 3)
              (list (cx:page-path code-record)
                    (cx:text? (cx:page-kind code-record))
                    (cx:page-lines code-record)))

;;; Escaping

(define escaped
  (let-values ([(html hrefs record)
                (file-page "a.txt" (cx:make-text_body (list "a & b < c > d \" e")) none 1)])
    html))

(check! "page: escapes & < > \" in a line"
        (and (contains? escaped
                        "<span class=\"src\">a &amp; b &lt; c &gt; d &quot; e</span>")
             (not (contains? escaped "a & b"))))

;; The path goes into the title and the hrefs, so both are escaped.
(define amp-page
  (let-values ([(html hrefs record)
                (file-page "a&b/c d.txt" (cx:make-text_body (list "x")) none 2)])
    html))

(check! "page: escapes a path with &"
        (and (contains? amp-page "<title>a&amp;b/c d.txt - VHC code explorer</title>")
             (contains? amp-page "<a href=\"../../index.html#d:a&amp;b\">a&amp;b</a>")))

;;; Marked-up lines, and the banner (spec §4.3, §3, D22)

;; Two lines: the first plain, the second indented and then a comment. The
;; row's exact text is also the check that the number's anchor is outside
;; .src and that no link is inside it: a link would have to appear here.
(define-values (marked-page marked-hrefs marked-record)
  (file-page "a.sls"
             (cx:make-code_body
              (list (list (cx:make-plain "x"))
                    (list (cx:make-plain "  ")
                          (cx:make-marked cx:hl_comment ";;; x"))))
             none 1))

(check! "page: a marked line, piece by piece"
        (contains? marked-page
                   (string-append
                    "<div class=\"line\" id=\"L2\">"
                    "<a class=\"ln\" href=\"#L2\">2</a>"
                    "<span class=\"src\">  <span class=\"tok comment\">;;; x</span>"
                    "</span></div>")))

(check! "page: every class has its span"
        (let-values ([(html hrefs record)
                      (file-page "b.sls"
                                 (cx:make-code_body
                                  (list (list (cx:make-marked cx:hl_comment ";; c")
                                              (cx:make-plain " ")
                                              (cx:make-marked cx:hl_string "\"s\"")
                                              (cx:make-plain " ")
                                              (cx:make-marked cx:hl_literal "1"))))
                                 none 1)])
          (and (contains? html "<span class=\"tok comment\">;; c</span>")
               (contains? html "<span class=\"tok string\">&quot;s&quot;</span>")
               (contains? html "<span class=\"tok literal\">1</span>"))))

(check-equal! "page: a code body records text and its lines"
              (list #t 2)
              (list (cx:text? (cx:page-kind marked-record))
                    (cx:page-lines marked-record)))

;; Every mark a page can write, as the word its span gets (spec §4.3, D31):
;; sixteen classes, five of them more than one word — `use local`,
;; `def schema`, `use schema` and `use schema guess`. This is where the words a
;; page may write stand in one list, so a word that goes missing from the page
;; fails here, with the word's name, before any golden page shows it.
(define class-words
  (list "comment" "string" "literal" "keyword" "variable" "directive"
        "rule" "operator" "def" "def schema" "use" "use guess" "use schema"
        "use schema guess" "use local" "unresolved"))

(define class-marks
  (list cx:hl_comment cx:hl_string cx:hl_literal cx:hl_keyword cx:hl_variable
        cx:hl_directive cx:hl_rule cx:hl_operator cx:hl_def cx:hl_def_schema
        cx:hl_use cx:hl_use_guess cx:hl_use_schema cx:hl_use_schema_guess
        cx:hl_local cx:hl_unresolved))

(check-equal! "page: every class word has its span"
              (list 16 '())
              (let-values ([(html hrefs record)
                            (file-page "a.chr"
                                       (cx:make-code_body
                                        (map (lambda (mark)
                                               (list (cx:make-marked mark "x")))
                                             class-marks))
                                       none 1)])
                (list (count-of html "class=\"tok ")
                      (filter
                       (lambda (word)
                         (not (contains?
                               html
                               (string-append "<span class=\"tok " word
                                              "\">x</span>"))))
                       class-words))))

;; The plain page is untouched by the marks: a text body writes no span.
(check! "page: a text body carries no token span"
        (not (contains? code-page "class=\"tok")))

;; A file the reader gave up on: the banner, then its lines as plain text.
(define broken-banner
  (string-append "Not highlighted: line 2 opens a bracket that never closes."
                 " The page is plain text (spec §3, D22)."))

(define-values (broken-page broken-hrefs broken-record)
  (file-page "broken.sls" (cx:make-broken_body broken-banner (list "(a" "b")) none 2))

(check! "page: a broken page puts the banner above the code"
        (contains? broken-page
                   (string-append "<p class=\"banner\">" broken-banner "</p>\n"
                                  "<main class=\"code\">\n")))

(check-equal! "page: a broken page has its anchors and no token"
              (list 1 1 0 2)
              (list (count-of broken-page "id=\"L1\"")
                    (count-of broken-page "id=\"L2\"")
                    (count-of broken-page "class=\"tok")
                    (count-of broken-page "class=\"src\"")))

(check-equal! "page: a broken body records text and its lines"
              (list #t 2)
              (list (cx:text? (cx:page-kind broken-record))
                    (cx:page-lines broken-record)))

;; The banner goes through the escaper like every other value.
(check! "page: the banner is escaped"
        (let-values ([(html hrefs record)
                      (file-page "c.sls" (cx:make-broken_body "a & b" '()) none 1)])
          (contains? html "<p class=\"banner\">a &amp; b</p>")))

;;; The hrefs

(define-values (root-page root-page-hrefs root-record)
  (file-page "Makefile" (cx:make-text_body (list "all:")) none 1))

(check-equal! "page: a root file's hrefs"
              (list "../assets/style.css" "../tree.html?current=src/Makefile.html"
                    "../index.html" "../names.html" '())
              (list (hrefs-style root-page-hrefs) (hrefs-tree root-page-hrefs)
                    (hrefs-home root-page-hrefs) (hrefs-names root-page-hrefs)
                    (hrefs-crumbs root-page-hrefs)))

(check! "page: a root file links to the entry page"
        (contains? root-page "href=\"../index.html\""))

;; The name index is the head's second link, first after the home link the
;; reader is already used to (spec §8, D38): one element, its class, and its
;; href at this page's depth.
(check! "page: a root file's header links the name index"
        (contains? root-page
                   (string-append "<a class=\"home\" href=\"../index.html\">"
                                  "VHC code explorer</a> "
                                  "<a class=\"index\" href=\"../names.html\">names</a>")))

(check-equal! "page: the header holds one name index link" 1
              (count-of root-page "<a class=\"index\""))

(check! "page: a root file has no crumb"
        (contains? root-page
                   "<nav class=\"crumbs\"><span class=\"last\">Makefile</span></nav>"))

;; The five hrefs of a file two directories down, in the order the page
;; writes them, and how often each one is a quoted value of the page: once.
;; The frame's is an iframe's src, the others are hrefs. The home href is a
;; prefix of the crumb hrefs, so a plain "contains" can't fail for it.
(define-values (nested-html nested-hrefs nested-record)
  (file-page "vhc/backend/lower.sls" (cx:make-text_body (list "x")) none 3))

(define nested-written (hrefs-in-order nested-hrefs))

(check-equal! "page: the hrefs of a nested file"
              (list (list "../../../assets/style.css"
                          "../../../tree.html?current=src/vhc/backend/lower.sls.html"
                          "../../../index.html" "../../../names.html"
                          "../../../index.html#d:vhc" "../../../index.html#d:vhc/backend"
                          "../../../assets/script.js")
                    (list 1 1 1 1 1 1 1))
              (list nested-written
                    (map (lambda (href)
                           (count-of nested-html (string-append "\"" href "\"")))
                         nested-written)))

(check! "page: the breadcrumbs of a nested file"
        (contains? nested-html
                   (string-append "<nav class=\"crumbs\">"
                                  "<a href=\"../../../index.html#d:vhc\">vhc</a>"
                                  "<span class=\"sep\">/</span>"
                                  "<a href=\"../../../index.html#d:vhc/backend\">backend</a>"
                                  "<span class=\"sep\">/</span>"
                                  "<span class=\"last\">lower.sls</span></nav>")))

;;; Empty files and stubs

;; A stub and a text page of an empty file both have no lines, so a test of
;; the lines alone can't tell them apart: the main element and the record
;; do.
(define-values (empty-page empty-page-hrefs empty-record)
  (file-page "empty.txt" (cx:make-text_body '()) none 1))

(check! "page: an empty file has no line"
        (and (contains? empty-page "<main class=\"code\">\n</main>\n")
             (not (contains? empty-page "id=\"L"))
             (not (contains? empty-page "<div class=\"line\""))))

;; An empty file is text: it has no lines, and still no stub.
(check! "page: an empty file is text, not a stub"
        (and (not (contains? empty-page "<main class=\"stub\">"))
             (not (contains? empty-page "Not shown"))))

(check-equal! "page: an empty text body records text"
              (list #t 0)
              (list (cx:text? (cx:page-kind empty-record))
                    (cx:page-lines empty-record)))

(define-values (stub-page stub-page-hrefs stub-record)
  (file-page "spikes/x/Collatz.so" (cx:make-stub_body cx:not_utf8 6288) none 2))

(check! "page: a stub page"
        (and (contains? stub-page "<p class=\"name\">spikes/x/Collatz.so</p>")
             (contains? stub-page "<p class=\"size\">6288 bytes</p>")
             (contains? stub-page "<p class=\"why\">Not shown: not UTF-8 (spec §3, D21).</p>")
             (not (contains? stub-page "id=\"L"))
             (not (contains? stub-page "<span class=\"src\""))
             (not (contains? stub-page "<main class=\"code\">"))))

;; A stub is no banner page: it says why in its own block.
(check! "page: a stub carries no banner"
        (not (contains? stub-page "class=\"banner\"")))

(check-equal! "page: a stub body records binary"
              (list #t 0)
              (list (cx:binary? (cx:page-kind stub-record))
                    (cx:page-lines stub-record)))

;; One byte is spelled out, and each reason has its own sentence.
(define one-byte-stub
  (let-values ([(html hrefs record)
                (file-page "a.txt" (cx:make-stub_body cx:nul_byte 1) none 1)])
    html))

(check! "page: a stub says why it is one, and its size"
        (and (contains? one-byte-stub "<p class=\"size\">1 byte</p>")
             (contains? one-byte-stub
                        (string-append "<p class=\"why\">"
                                       "Not shown: it holds a NUL byte (spec §3, D28)."
                                       "</p>"))))

;;; The sidebar (spec §4.1)

;; One frame per page, and the way up to the shared tree.html is the
;; page's own depth.
(check! "page: one frame, at the page's own depth"
        (and (= 1 (count-of code-page "<iframe"))
             (= 1 (count-of root-page "<iframe"))
             (contains? code-page
                        (string-append "<iframe class=\"tree-frame\" title=\"File tree\""
                                       " src=\"../../tree.html?current=src/vhc/std.sls.html\">"
                                       "</iframe>"))
             (contains? root-page
                        (string-append "<iframe class=\"tree-frame\" title=\"File tree\""
                                       " src=\"../tree.html?current=src/Makefile.html\">"
                                       "</iframe>"))))

;; The frame's href carries the path, so it goes through the escaper.
(check! "page: the frame's href is escaped"
        (contains? amp-page
                   (string-append "<iframe class=\"tree-frame\" title=\"File tree\""
                                  " src=\"../../tree.html?current=src/a&amp;b/c d.txt.html\">"
                                  "</iframe>")))

;; The tree is one shared file in the frame, never a copy in the page
;; (spec §4.1, D20).
(check! "page: no tree of its own"
        (and (not (contains? code-page "<nav class=\"tree\""))
             (not (contains? code-page "id=\"d:"))
             (not (contains? stub-page "<nav class=\"tree\""))))

(check-equal! "page: the body says it has a frame" 1
              (count-of code-page "<body class=\"file-page\">"))

(check! "page: a stub page carries the frame"
        (contains? stub-page "<iframe class=\"tree-frame\""))

;; A file's page loads the one script, at its own depth, and nothing else: the
;; search box is the script's work, and the page has no markup for it (spec §9,
;; D15). A stub page loads it too, since a reader may search from any file.
(check-equal! "page: a file's page loads the one script"
              (list 1 1)
              (list (count-of code-page "<script")
                    (count-of stub-page "<script")))

(check! "page: the script is the last thing in the body"
        (contains? nested-html
                   (string-append "</main>\n<script src=\"../../../assets/script.js\">"
                                  "</script>\n</body>")))

;; The box is the script's work, so a page written with scripts off holds none of
;; it: no input and no class to find (spec §9, D15). A page that grew either
;; would show a control that does nothing until the script runs, and nothing at
;; all when scripts are off.
(check-equal! "page: a page written with scripts off holds no box"
              (list 0 0 0 0)
              (list (count-of code-page "<input")
                    (count-of code-page "class=\"box\"")
                    (count-of stub-page "<input")
                    (count-of stub-page "class=\"box\"")))

;;; The classes and the links (spec §4.3, §4.4)

;; One line for each of the five renderings: a keyword, a definition's name
;; with its id, a top-level use, a local use, and an unresolved name.
(define-values (pieces-page pieces-hrefs pieces-record)
  (file-page "p.sls"
             (cx:make-code_body
              (list (list (cx:make-marked cx:hl_keyword "if")
                          (cx:make-plain " ")
                          (cx:make-anchored cx:hl_def "def:f" "f")
                          (cx:make-plain " ")
                          (cx:make-linked cx:hl_use "#def:f"
                                          "top-level: defined in this file" "f")
                          (cx:make-plain " ")
                          (cx:make-linked cx:hl_local "#L1"
                                          "local: bound at line 1" "x")
                          (cx:make-plain " ")
                          (cx:make-marked cx:hl_unresolved "ghost"))))
             none 1))

(check! "page: a keyword, a definition, two uses and an anchor"
        (contains? pieces-page
                   (string-append
                    "<span class=\"src\">"
                    "<span class=\"tok keyword\">if</span> "
                    "<span class=\"tok def\" id=\"def:f\">f</span> "
                    "<a class=\"use\" href=\"#def:f\""
                    " title=\"top-level: defined in this file\">f</a> "
                    "<a class=\"use local\" href=\"#L1\""
                    " title=\"local: bound at line 1\">x</a> "
                    "<span class=\"tok unresolved\">ghost</span>"
                    "</span>")))

;; The name at a definition is the target of a link, so the id is on the run
;; and not on the row: a #def: jump lands on the name (D32).
(check-equal! "page: a definition's id is on its run" (list 1 0)
              (list (count-of pieces-page "id=\"def:f\"")
                    (count-of pieces-page "id=\"def:g\"")))

;; The record carries the ids the page wrote, so the self-check can resolve a
;; fragment against them (spec §10).
(check-equal! "page: the record holds the page's anchors"
              (list "def:f")
              (cx:page-anchors pieces-record))

;; A linked line's code cell holds the code and nothing else: the number is
;; outside it, so a copy takes no numbers (spec §3).
(check! "page: a linked line's code cell holds only the code"
        (contains? pieces-page
                   (string-append "<div class=\"line\" id=\"L1\">"
                                  "<a class=\"ln\" href=\"#L1\">1</a>"
                                  "<span class=\"src\">")))

;; A text body and a broken body have no anchors.
(check-equal! "page: text and broken pages have no anchor" (list '() '())
              (list (cx:page-anchors code-record) (cx:page-anchors broken-record)))

;;; A YCHR variable's occurrence carries its clause's number (spec §6.3, §9)

;; The shape T07 greps for and the script groups by: the run keeps the `variable`
;; class and gains `data-occ`, a plain decimal, with no link and no title (Note
;; [A clause and its variables] in (code-explorer chr-decl)).
(check-equal! "page: a variable's occurrence writes its clause's number"
              (list #t 1)
              (let-values ([(html hrefs record)
                            (file-page "a.chr"
                                       (cx:make-code_body
                                        (list (list (cx:make-occurrence 3 "C"))))
                                       none 1)])
                (list (contains? html
                                 (string-append "<span class=\"src\">"
                                                "<span class=\"tok variable\""
                                                " data-occ=\"3\">C</span></span>"))
                      (count-of html "data-occ="))))

;;; A definition's name is a link to its entry (spec §4.4, §8)

;; The run of a definition's name: the span inside the link, so the id stays
;; where a `#def:` jump lands and where every reader of `id="ANCHOR">NAME<`
;; looks for it (cx_page's Note [A definition's name keeps its anchor]).
(define named-body
  (cx:make-code_body
   (list (list (cx:make-def_link cx:hl_def "../refs/p.sls.html#def:f" "def:f"
                                 "f")))))

(define-values (named-page named-hrefs named-record)
  (file-page "p.sls" named-body none 1))

(check! "page: a definition's name is the span inside the link to its entry"
        (contains? named-page
                   (string-append
                    "<a class=\"refs\" href=\"../refs/p.sls.html#def:f\">"
                    "<span class=\"tok def\" id=\"def:f\">f</span></a>")))

;; The id is still the run's, which is what keeps the record and a fragment
;; that names it in step.
(check-equal! "page: the link's id is still the run's, and the record holds it"
              (list (list "def:f") (list "def:f"))
              (list (body-anchors named-body) (cx:page-anchors named-record)))

;; A definition's link is a link, so the href it writes is one the page records:
;; the self-check resolves it against the references page's own record (§10).
(check-equal! "page: the link's href is one the page records"
              (list (list "../refs/p.sls.html#def:f") #t)
              (list (body-hrefs named-body)
                    (some? (memp (lambda (href)
                                   (string=? href "../refs/p.sls.html#def:f"))
                                 (hrefs-in-order named-hrefs)))))

;; A run with no text takes no link: the anchor is there, and a link around it
;; would be invisible and unclickable (spec §5.3, §6.2, D35).
(check-equal! "page: a run with no text takes no link" 0
              (let-values ([(html hrefs record)
                            (file-page "u.sls"
                                       (cx:make-code_body
                                        (list (list (cx:make-anchored
                                                     cx:hl_def_schema "def:pt-1" ""))))
                                       none 1)])
                (count-of html "<a class=\"refs\"")))

;; An anchor can hold a `&` (`exp:a&b` today, and a `def:` one the day a source
;; spells it), so the href and the id go through the escaper like every other
;; value a page writes: a raw one would end the attribute and the self-check
;; would compare a string no browser reads the same way (§10).
(check! "page: a definition link escapes its anchor"
        (let-values ([(html hrefs record)
                      (file-page "v.sls"
                                 (cx:make-code_body
                                  (list (list (cx:make-def_link
                                               cx:hl_def "../refs/v.sls.html#def:a&b"
                                               "def:a&b" "a"))))
                                 none 1)])
          (and (contains? html
                          (string-append
                           "<a class=\"refs\" href=\"../refs/v.sls.html#def:a&amp;b\">"
                           "<span class=\"tok def\" id=\"def:a&amp;b\">a</span></a>"))
               (equal? (list "def:a&b") (cx:page-anchors record)))))

;; The href an anchor and a tooltip carry is escaped like every other value a
;; page writes.
(let-values ([(html hrefs record)
              (file-page "q.sls"
                         (cx:make-code_body
                          (list (list (cx:make-linked cx:hl_use "#def:a&b"
                                                      "say \"x\" & y" "a"))))
                         none 1)])
  (check! "page: a title and an href are escaped"
          (contains? html
                     (string-append "<a class=\"use\" href=\"#def:a&amp;b\""
                                    " title=\"say &quot;x&quot; &amp; y\">a</a>"))))

;; A guess's class is two words, `use guess` (D32), and the sheet's dotted
;; rule is what matches it (§4.4, D22).
(let-values ([(html hrefs record)
              (file-page "g.sls"
                         (cx:make-code_body
                          (list (list (cx:make-linked
                                       cx:hl_use_guess
                                       "../../src/other.chr.html#def:t"
                                       (string-append
                                        "type: defined in other"
                                        " (guess: no other.chr in this directory or chr/)")
                                       "t"))))
                         none 1)])
  (check-equal! "page: a guess's link says use guess"
                (list 1 1)
                (list (count-of html "<a class=\"use guess\" href=")
                      (count-of html (string-append
                                      " (guess: no other.chr in this directory or chr/)"
                                      "\">t</a>")))))

;; The sheet names every class a page writes (D31): a class string with no
;; rule is a mark a reader never sees, and no check of a page's own text can
;; find that out. The guess's two rules are the ones T04 spends, so they are
;; what this reads.
(define style-sheet (read-file->string "code-explorer/web/style.css"))

(check-equal! "page: the style sheet dots a guessed link, hover included"
              (list #t #t)
              (list (contains? style-sheet
                               (string-append "a.use.guess {\n"
                                              "  text-decoration-style: dotted;\n}"))
                    (contains? style-sheet
                               (string-append "a.use.guess:hover {\n"
                                              "  text-decoration-style: dotted;\n}"))))

;; A definition's name is a link, and `a` colours a link: the sheet gives the
;; wrapper the code's own colour, so a name does not turn into a blue one. And
;; the entry a name lands on is marked, the way a code page marks the run a
;; `#def:` jump lands on — the id is on the entry's h2, so :target is all a rule
;; can catch (spec §4.3, §4.4, §8).
(check-equal! "page: the sheet colours the refs link and marks the entry it lands on"
              (list #t #t)
              (list (contains? style-sheet
                               (string-append "a.refs {\n"
                                              "  color: inherit;\n}"))
                    (contains? style-sheet
                               (string-append "main.refs h2:target {\n"
                                              "  background: var(--mark);\n}"))))

;; D31 is about the classes a page writes; these seven are the script's, and it
;; writes them on a page whose markup holds none of them, so a reader gets an
;; unstyled box, no occurrence mark, a bare tooltip or a tree that cannot filter if
;; the sheet loses them (spec §9, D39). They stand in the sheet's own order. The
;; three of the tree are read here too: one script serves every document the run
;; writes, and its marks are the sheet's wherever they are drawn.
(check-equal! "page: the sheet rules the classes the script builds"
              (list #t #t #t #t #t #t #t)
              (list (contains? style-sheet "a.occ, span.occ {\n")
                    (contains? style-sheet ".tree-box {\n")
                    (contains? style-sheet ".tree .hidden {\n")
                    (contains? style-sheet ".tree details.reached > summary {\n")
                    (contains? style-sheet ".head .box {\n")
                    (contains? style-sheet ".box .hits {\n")
                    (contains? style-sheet ".card {\n")))

;;; The header's library name (spec §4.1, D32)

(check! "page: the header shows the library name after the last crumb"
        (let-values ([(html hrefs record)
                      (file-page "vhc/std.sls" (cx:make-text_body (list "x"))
                                 (cx:make-page_info (some "(vhc std)") '()) 2)])
          (contains? html
                     (string-append "<span class=\"last\">std.sls</span>"
                                    " <span class=\"lib\">(vhc std)</span>"
                                    "</nav></header>"))))

(check! "page: a page with no library name shows none"
        (and (not (contains? code-page "class=\"lib\""))
             (not (contains? broken-page "class=\"lib\""))))

;;; The outline (spec §4.6, D32)

(define outline-info
  (cx:make-page_info (some "(vhc std)")
                     (list (cx:make-outline_entry "one" 1 #t #f)
                           (cx:make-outline_entry "two" 2 #f #f)
                           (cx:make-outline_entry "one" 3 #t #f))))

(define-values (outline-page outline-hrefs outline-record)
  (file-page "vhc/std.sls" (cx:make-text_body (list "x" "y" "z")) outline-info 2))

(check! "page: the outline sits between the header and the main"
        (contains? outline-page
                   (string-append "</nav></header>\n"
                                  "<details class=\"outline\">"
                                  "<summary>Outline</summary><ol>\n"
                                  "<li><a href=\"#L1\" title=\"definition at line 1\">one</a>"
                                  "<span class=\"exp\">exported</span></li>\n")))

;; One entry per definition, in file order, each pointing at its own line.
(check-equal! "page: one entry per definition, in file order"
              (list (list "one" 1 1) (list "two" 2 1) (list "one" 3 1))
              (map (lambda (entry)
                     (list (cx:outline_entry-name entry)
                           (cx:outline_entry-line entry)
                           (count-of outline-page
                                     (string-append "<a href=\"#L"
                                                    (number->string
                                                     (cx:outline_entry-line entry))
                                                    "\" title=\"definition at line "
                                                    (number->string
                                                     (cx:outline_entry-line entry))
                                                    "\">"
                                                    (cx:outline_entry-name entry)
                                                    "</a>"))))
                   (cx:page_info-outline outline-info)))

(check-equal! "page: the marker is on the first of a repeated name" 1
              (count-of outline-page "<span class=\"exp\">"))

(check-equal! "page: the outline closes before the code"
              (list 1 1)
              (list (count-of outline-page "</ol></details>\n<main class=\"code\">")
                    (count-of outline-page "</ol></details>")))

;; A name the file exports and does not define is titled as what it is: the
;; export list's line, not a definition the shallow resolver can't see (D32).
(let-values ([(html hrefs record)
              (file-page "vhc/std.sls" (cx:make-text_body (list "x" "y" "z"))
                         (cx:make-page_info none
                                            (list (cx:make-outline_entry
                                                   "missing" 3 #t #t)))
                         2)])
  (check! "page: an export-list name is titled an export"
          (contains? html
                     (string-append "<li><a href=\"#L3\" title=\"export at line 3\""
                                    ">missing</a>"
                                    "<span class=\"exp\">exported</span></li>"))))

;; No definitions, no outline: no empty details to open (D32).
(check! "page: a file with no definition has no outline"
        (and (not (contains? code-page "<details"))
             (not (contains? broken-page "<details"))
             (not (contains? empty-page "<details"))))

;;; Every link a page wrote, in document order (spec §10)

;; The four of the frame come first, then the crumbs, then the links of the
;; outline and of the code, then the script: hrefs-in-order is the order the
;; page writes them (spec §9).
(check-equal! "page: the script's href comes last"
              (list "../../assets/style.css"
                    "../../tree.html?current=src/vhc/std.sls.html"
                    "../../index.html" "../../names.html" "../../index.html#d:vhc"
                    "#L1" "#L2" "#L3" "../../assets/script.js")
              (hrefs-in-order outline-hrefs))

;; A page whose outline and code hold no link writes the frame's five and the
;; script alone.
(check-equal! "page: a page with no link writes the frame's five and the script"
              (list "../../assets/style.css"
                    "../../tree.html?current=src/vhc/std.sls.html"
                    "../../index.html" "../../names.html" "../../index.html#d:vhc"
                    "../../assets/script.js")
              (hrefs-in-order code-page-hrefs))

;; A code body's links are its pieces' hrefs, alone and in order.
(check-equal! "page: a code body's links are its pieces'"
              (list "#def:f" "#L1")
              (hrefs-links pieces-hrefs))
