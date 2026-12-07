;;; The pages: one HTML document per file (spec §3, §4.1, §4.2).
;;; The tree pages live in (code-explorer link); they start and end with
;;; put-page-head! and put-page-foot!.
(library (code-explorer page)
  (export
    ;; Escaping
    escape-text
    ;; A page's head, its two head links, its sidebar's frame, its script and
    ;; its foot
    put-page-head! put-head-links! put-frame! put-script! put-page-foot!
    ;; The way up from a page to the output root, and the sidebar's tree opened
    ;; at a page
    up-prefix tree-href
    ;; The hrefs a page wrote
    hrefs-style hrefs-tree hrefs-home hrefs-names hrefs-crumbs hrefs-links
    hrefs-in-order
    ;; What a body's pieces point at
    body-hrefs body-anchors
    ;; The word a references entry shows for its kind
    refs-kind->word
    ;; The page of one file
    file-page)
  (import (chezscheme) (vhc std) (vhc match)
          (prefix (ychr ground-types cx_page) cx:))

  ;;; Escaping
  ;;; One escaper for text and attribute values: a path goes into an
  ;;; href, and a line of code into a .src span.

  ;; The entity of ch, or none for a character that needs no escaping.
  (define (escape-of ch)
    (case ch
      [(#\&) (some "&amp;")]
      [(#\<) (some "&lt;")]
      [(#\>) (some "&gt;")]
      [(#\") (some "&quot;")]
      [else none]))

  ;; Writes str to port with & < > " escaped. It writes the runs between
  ;; them as they are, one put-string each.
  (define (put-escaped! port str)
    (let ([len (string-length str)])
      (let loop ([start 0] [i 0])
        (cond
          [(= i len) (when (> i start) (put-string port (substring str start i)))]
          [else
           (let ([entity (escape-of (string-ref str i))])
             (if entity
                 (begin
                   (when (< start i) (put-string port (substring str start i)))
                   (put-string port entity)
                   (loop (+ i 1) (+ i 1)))
                 (loop start (+ i 1))))]))))

  ;; str with & < > " escaped.
  (define (escape-text str)
    (call-with-string-output-port (lambda (port) (put-escaped! port str))))

  ;;; The frame of a page

  ;; The head of a page and its opening body tag. title and style-href go
  ;; through the escaper, like every other value a page writes. body-class
  ;; is the body's class, none for no class: a file's page carries
  ;; "file-page", which the style sheet uses to leave room for the sidebar
  ;; (§4.1), and so does a references page, which carries the same frame.
  (define (put-page-head! port title style-href body-class)
    (put-string port "<!DOCTYPE html>\n")
    (put-string port "<html lang=\"en\">\n<head>\n")
    (put-string port "<meta charset=\"utf-8\">\n")
    (put-string port "<meta name=\"viewport\" content=\"width=device-width,")
    (put-string port " initial-scale=1\">\n")
    (put-string port "<title>")
    (put-escaped! port title)
    (put-string port "</title>\n<link rel=\"stylesheet\" href=\"")
    (put-escaped! port style-href)
    (put-string port "\">\n</head>\n<body")
    (when body-class
      (put-string port " class=\"")
      (put-escaped! port body-class)
      (put-string port "\""))
    (put-string port ">\n"))

  ;; The sidebar (§4.1): one frame, the shared tree.html that
  ;; (code-explorer link) writes at the output root, opened at this page.
  ;; The tree inside is plain markup, so it works with scripts off; the
  ;; script only opens the file's directories and marks its link (§9). A
  ;; file's page opens it at itself, and a references page at the file its
  ;; entries are about (§8).
  (define (put-frame! port href)
    (put-string port "<iframe class=\"tree-frame\" title=\"File tree\" src=\"")
    (put-escaped! port href)
    (put-string port "\"></iframe>\n"))

  ;; The page's script (spec §9): the search box and the tree's marking are its
  ;; work. Last in the body, so nothing of it is drawn before the content, and a
  ;; page with scripts off holds the element and runs none of it (D15: the box
  ;; itself is the script's, so there is no dead control to hide). Three
  ;; documents load it — a file's page, a references page and the sidebar's
  ;; tree, whose writer is (code-explorer link)'s — since all three carry the
  ;; header the box goes into.
  (define (put-script! port href)
    (put-string port "<script src=\"")
    (put-escaped! port href)
    (put-string port "\"></script>\n"))

  ;; The end of every page.
  (define (put-page-foot! port)
    (put-string port "</body>\n</html>\n"))

  ;;; The page of one file

  ;; The hrefs one page writes (spec §4.1, §4.4, §4.6, §8, §9): the style sheet,
  ;; the sidebar's tree opened at this page, the entry page, the name index, one
  ;; per ancestor directory pointing at that directory's node in the tree, the
  ;; links of its outline and its code, and the script the page loads last, in
  ;; that order. The name index sits between the entry page and the crumbs
  ;; because the head writes it there: beside the home link, which is where a
  ;; reader looks for another root page.
  (define-record-type hrefs
    (fields style tree home names crumbs links script)
    (sealed #t))

  ;; The hrefs of a page, in the order the page writes them: what the link
  ;; step turns into the records the self-check reads. The script is last,
  ;; since the page writes it as the last thing in its body (spec §9).
  (define (hrefs-in-order hrefs)
    (append (list (hrefs-style hrefs) (hrefs-tree hrefs) (hrefs-home hrefs)
                  (hrefs-names hrefs))
            (hrefs-crumbs hrefs)
            (hrefs-links hrefs)
            (list (hrefs-script hrefs))))

  ;; depth copies of "../": the way up from a page to the output root.
  (define (up-prefix depth)
    (call-with-string-output-port
     (lambda (port)
       (let loop ([n depth])
         (when (> n 0)
           (put-string port "../")
           (loop (- n 1)))))))

  ;; The sidebar's tree, opened at the page named name (spec §4.1): the shared
  ;; tree.html and the query its script reads (§9). up is the way out of the
  ;; page's directory. The page name goes in raw, so a path with a "+" or an
  ;; "&" would lose the marking; no tracked path has one. One spelling for a
  ;; file's page and a references page alike.
  (define (tree-href up name)
    (string-append up "tree.html?current=" name))

  ;; The hrefs file-page writes, in the order it writes them: the five of
  ;; the frame, the links of the outline and the code, and the script. The root
  ;; pages and the assets are spelled here as link names them, as index.html
  ;; already is: link imports this library, so the words cannot come from
  ;; there.
  (define (page-hrefs path depth links)
    (let ([up (up-prefix depth)]
          [len (string-length path)])
      (let loop ([i 0] [start 0] [dir ""] [crumbs '()])
        (cond
          [(= i len)
           (make-hrefs (string-append up "assets/style.css")
                       (tree-href up (string-append "src/" path ".html"))
                       (string-append up "index.html")
                       (string-append up "names.html")
                       (reverse crumbs)
                       links
                       (string-append up "assets/script.js"))]
          [(char=? (string-ref path i) #\/)
           (let ([name (substring path start i)])
             (let ([next (if (string=? dir "") name (string-append dir "/" name))])
               (loop (+ i 1) (+ i 1) next
                     (cons (string-append up "index.html#d:" next) crumbs))))]
          [else (loop (+ i 1) start dir crumbs)]))))

  ;; The head's two links: the entry page's, then the name index's (spec §4.1,
  ;; §8). One writer for the pair, because three pages write it — a file's page,
  ;; a references page and the name index itself — and two links that must stand
  ;; in this order should not drift apart in three places. names-href is an
  ;; option: some on those two pages, none on the name index, the one page the
  ;; second link would point at itself, and a link to the page a reader is
  ;; already on is noise (D38).
  (define (put-head-links! port home-href names-href)
    (put-string port "<a class=\"home\" href=\"")
    (put-escaped! port home-href)
    (put-string port "\">VHC code explorer</a>")
    (when names-href
      (put-string port " <a class=\"index\" href=\"")
      (put-escaped! port names-href)
      (put-string port "\">names</a>")))

  ;; The header: the two head links, then the path as breadcrumbs, then the
  ;; file's library name when it has one. A root file has no crumb but its own
  ;; name (spec §4.1). The library name is plain text: it is the page's own
  ;; name, so a link would lead to the page reading it, and the crumbs already
  ;; say where it is (D32). The two head links stand before the crumbs because
  ;; they are pages of the whole run, and the crumbs are the path of this one.
  ;; names-href is an option, as put-head-links! takes it: a file's page always
  ;; has the name index to link, and says so with some.
  (define (put-header! port path home-href names-href crumb-hrefs library)
    (put-string port "<header class=\"head\">")
    (put-head-links! port home-href names-href)
    (put-string port " <nav class=\"crumbs\">")
    (let ([len (string-length path)])
      (let loop ([i 0] [start 0] [crumbs crumb-hrefs])
        (cond
          [(= i len)
           (put-string port "<span class=\"last\">")
           (put-escaped! port (substring path start i))
           (put-string port "</span>")
           (when library
             (put-string port " <span class=\"lib\">")
             (put-escaped! port library)
             (put-string port "</span>"))]
          [(char=? (string-ref path i) #\/)
           (put-string port "<a href=\"")
           (put-escaped! port (car crumbs))
           (put-string port "\">")
           (put-escaped! port (substring path start i))
           (put-string port "</a><span class=\"sep\">/</span>")
           (loop (+ i 1) (+ i 1) (cdr crumbs))]
          [else (loop (+ i 1) start crumbs)])))
    (put-string port "</nav></header>\n"))

  ;; The class of the link a definition's name is (spec §4.4): the one piece class
  ;; a page writes that no mark spells, so it stands here beside highlight->class
  ;; and not in it — that one takes a mark, and a link to an entry is no mark.
  ;; The style sheet has a rule for it, as D31 asks of every class a page writes.
  (define refs-class "refs")

  ;; The class a marked run gets (spec §4.3, §4.4, D32, D33): the words a page
  ;; writes and the style sheet matches. Five of them are more than one word: a
  ;; local is a use that goes to a binder, and the style sheet tells it from a
  ;; top-level use by the second one; a guess is a use the resolver is not sure
  ;; of, and the sheet draws it dotted (§4.4, D22); a schema constructor or a
  ;; field label is a definition, and `.def` weighs it while `schema` says which
  ;; kind of definition it is (G9, D31); and a name §6.4 generates is a use of a
  ;; schema declaration, `use schema` or `use schema guess` (§5.5, G9). The
  ;; class of the link a definition's name sits in is no mark's: refs-class
  ;; above is where that one word is.
  (define (highlight->class mark)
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

  ;; The word a references entry shows for its kind (spec §8): the only place the
  ;; words are written for a page, as highlight->class is for the classes. Two
  ;; `.chr` declarations in one file may name the same name — a type `pt` and a
  ;; constructor `pt` — and the word is what tells their entries apart (cx_page's
  ;; Note [The kinds are one word each]).
  (define (refs-kind->word kind)
    (match kind
      [(cx:rk_definition) "definition"]
      [(cx:rk_record) "record"]
      [(cx:rk_condition) "condition"]
      [(cx:rk_syntax) "syntax"]
      [(cx:rk_type) "type"]
      [(cx:rk_constructor) "constructor"]
      [(cx:rk_field) "field"]
      [(cx:rk_constraint) "constraint"]
      [(cx:rk_function) "function"]
      [(cx:rk_note) "note"]))

  ;; One piece of a line: plain source as it is, a marked run inside a span,
  ;; the target of a link, a definition's name inside the link to its entry, an
  ;; occurrence of a variable, or a link. The spans and the links have no
  ;; padding and no separator of their own, so a copy of the page takes the code
  ;; alone (spec §3, §4.2). The anchor and the href go through the escaper like
  ;; every other value a page writes.
  (define (put-piece! port piece)
    (match piece
      [(cx:plain text) (put-escaped! port text)]
      [(cx:marked mark text) (put-span! port (highlight->class mark) none text)]
      [(cx:anchored mark anchor text)
       (put-span! port (highlight->class mark) (some anchor) text)]
      [(cx:def_link mark href anchor text)
       (put-string port "<a class=\"")
       (put-string port refs-class)
       (put-string port "\" href=\"")
       (put-escaped! port href)
       (put-string port "\">")
       (put-span! port (highlight->class mark) (some anchor) text)
       (put-string port "</a>")]
      [(cx:linked mark href title text)
       (put-string port "<a class=\"")
       (put-string port (highlight->class mark))
       (put-string port "\" href=\"")
       (put-escaped! port href)
       (put-string port "\" title=\"")
       (put-escaped! port title)
       (put-string port "\">")
       (put-escaped! port text)
       (put-string port "</a>")]
      [(cx:occurrence clause text) (put-occurrence-span! port clause text)]))

  ;; A variable's occurrence inside a span: the clause number the script groups
  ;; by, and the text (spec §9, Note [A clause and its variables] in
  ;; (code-explorer chr-decl)). Its class is `variable`, which highlight->class
  ;; spells as it spells every run's (§4.3).
  (define (put-occurrence-span! port clause text)
    (put-string port "<span class=\"tok ")
    (put-string port (highlight->class cx:hl_variable))
    (put-string port "\" data-occ=\"")
    (put-string port (number->string clause))
    (put-string port "\">")
    (put-escaped! port text)
    (put-string port "</span>"))

  ;; A run inside a span: its class, its id when it is the target of a link,
  ;; and its text.
  (define (put-span! port class anchor text)
    (put-string port "<span class=\"tok ")
    (put-string port class)
    (when anchor
      (put-string port "\" id=\"")
      (put-escaped! port anchor))
    (put-string port "\">")
    (put-escaped! port text)
    (put-string port "</span>"))

  ;; Writes every piece of a line, in order.
  (define (put-pieces! port pieces)
    (for-each (lambda (piece) (put-piece! port piece)) pieces))

  ;; The hrefs of these pieces, consed onto acc: a def_link run has one, and so
  ;; has a linked one (§4.4, §8).
  (define (pieces-hrefs pieces acc)
    (let loop ([rest pieces] [acc acc])
      (cond
        [(null? rest) acc]
        [else
         (match (car rest)
           [(cx:def_link mark href anchor text) (loop (cdr rest) (cons href acc))]
           [(cx:linked mark href title text) (loop (cdr rest) (cons href acc))]
           [else (loop (cdr rest) acc)])])))

  ;; The ids these pieces carry, consed onto acc: an anchored run has one, and so
  ;; has a def_link, whose anchor stays on the run inside the link.
  (define (pieces-anchors pieces acc)
    (let loop ([rest pieces] [acc acc])
      (cond
        [(null? rest) acc]
        [else
         (match (car rest)
           [(cx:anchored mark anchor text) (loop (cdr rest) (cons anchor acc))]
           [(cx:def_link mark href anchor text) (loop (cdr rest) (cons anchor acc))]
           [else (loop (cdr rest) acc)])])))

  ;; The hrefs a body's pieces carry, in the order the page writes them: the
  ;; links of its code, a definition's name among them (§4.4, §8).
  (define (body-hrefs body)
    (match body
      [(cx:code_body lines) (fold-lines lines pieces-hrefs)]
      [else '()]))

  ;; The ids a body's pieces carry, in the order the page writes them: the
  ;; definitions its code anchors, a definition's name inside its link as much
  ;; as a bare run. A line's own anchor is its row's, not a piece's (§4.2).
  (define (body-anchors body)
    (match body
      [(cx:code_body lines) (fold-lines lines pieces-anchors)]
      [else '()]))

  ;; The accumulator a fold over a body's lines gives, in document order.
  (define (fold-lines lines piece-fold)
    (let loop ([rest lines] [acc '()])
      (cond
        [(null? rest) (reverse acc)]
        [else (loop (cdr rest) (piece-fold (car rest) acc))])))

  ;; The lines of a text as pieces, one plain piece each: what a text page
  ;; writes, and what a broken page writes under its banner.
  (define (lines->pieces lines)
    (map (lambda (line) (list (cx:make-plain line))) lines))

  ;; One row of code: the number, as a link to the row, then the line's
  ;; pieces. The number is its own element, so a copy takes no numbers
  ;; (spec §3).
  (define (put-line! port n pieces)
    (put-string port "<div class=\"line\" id=\"L")
    (put-string port (number->string n))
    (put-string port "\"><a class=\"ln\" href=\"#L")
    (put-string port (number->string n))
    (put-string port "\">")
    (put-string port (number->string n))
    (put-string port "</a><span class=\"src\">")
    (put-pieces! port pieces)
    (put-string port "</span></div>\n"))

  ;; The lines of the file, one row per line. An empty file gives an empty
  ;; main (spec §4.2).
  (define (put-code! port lines)
    (put-string port "<main class=\"code\">\n")
    (let loop ([n 1] [rest lines])
      (unless (null? rest)
        (put-line! port n (car rest))
        (loop (+ n 1) (cdr rest))))
    (put-string port "</main>\n"))

  ;; The banner of a file the reader gave up on, above its plain lines
  ;; (spec §3, D22, D33): the sentence (code-explorer scheme-markup)
  ;; builds, naming the line where the token it could not finish, or the
  ;; bracket it could not match, starts.
  (define (put-banner! port banner)
    (put-string port "<p class=\"banner\">")
    (put-escaped! port banner)
    (put-string port "</p>\n"))

  ;; The stub of a file that isn't shown: its name, its byte size and why
  ;; (spec §3). The sentence is whole here: one clause per reason.
  (define (put-stub! port path reason size)
    (put-string port "<main class=\"stub\">\n<p class=\"name\">")
    (put-escaped! port path)
    (put-string port "</p>\n<p class=\"size\">")
    (put-string port (number->string size))
    (put-string port " byte")
    (unless (= size 1) (put-string port "s"))
    (put-string port "</p>\n<p class=\"why\">")
    (match reason
      [(cx:not_utf8) (put-string port "Not shown: not UTF-8 (spec §3, D21).")]
      [(cx:nul_byte) (put-string port "Not shown: it holds a NUL byte (spec §3, D28).")])
    (put-string port "</p>\n</main>\n"))

  ;; The outline (spec §4.6): one entry per top-level definition, in file
  ;; order, each a link to its line. An exported one is marked, and a name
  ;; the file defines twice is marked once. A file with no definition has no
  ;; outline: no empty details, and nothing to open (D32).
  (define (put-outline! port outline)
    (unless (null? outline)
      (put-string port "<details class=\"outline\"><summary>Outline</summary><ol>\n")
      (let loop ([rest outline] [marked '()])
        (unless (null? rest)
          (let ([entry (car rest)])
            (put-outline-entry! port entry marked)
            (loop (cdr rest) (cons (cx:outline_entry-name entry) marked)))))
      (put-string port "</ol></details>\n")))

  ;; One entry of the outline. marked are the names an earlier entry wrote:
  ;; a name is marked exported once. The tooltip says which kind of line it
  ;; is: a name the file only exports sits in the export list, and calling
  ;; that a definition would be a lie the shallow resolver can't check
  ;; (§4.6, D32).
  (define (put-outline-entry! port entry marked)
    (let ([line (cx:outline_entry-line entry)])
      (put-string port "<li><a href=\"#L")
      (put-string port (number->string line))
      (put-string port "\" title=\"")
      (put-string port (if (cx:outline_entry-export_only entry)
                           "export at line "
                           "definition at line "))
      (put-string port (number->string line))
      (put-string port "\">")
      (put-escaped! port (cx:outline_entry-name entry))
      (put-string port "</a>")
      (when (and (cx:outline_entry-exported entry)
                 (not (memp (lambda (name)
                              (string=? name (cx:outline_entry-name entry)))
                            marked)))
        (put-string port "<span class=\"exp\">exported</span>"))
      (put-string port "</li>\n")))

  ;; The links an outline writes, in the order it writes them.
  (define (outline-hrefs outline)
    (map (lambda (entry)
           (string-append "#L" (number->string (cx:outline_entry-line entry))))
         outline))

  ;; The page of one file, the hrefs it wrote and the record of what it
  ;; shows (spec §3, §4.6). body is what the file gives its page, and info
  ;; what its header and outline say, none for a file that has neither.
  ;; depth is the number of directories between the page and the output
  ;; root: 1 for a file at the repo root.
  (define (file-page path body info depth)
    (let* ([outline (if info (cx:page_info-outline info) '())]
           [library (if info (cx:page_info-library info) none)]
           [hrefs (page-hrefs path depth
                              (append (outline-hrefs outline) (body-hrefs body)))])
      (let-values ([(port page-text) (open-string-output-port)])
        (put-page-head! port (string-append path " - VHC code explorer")
                        (hrefs-style hrefs) (some "file-page"))
        (put-frame! port (hrefs-tree hrefs))
        (put-header! port path (hrefs-home hrefs) (some (hrefs-names hrefs))
                     (hrefs-crumbs hrefs) library)
        (put-outline! port outline)
        ;; One clause per kind of body: each writes its markup and its
        ;; record from the same match, so a stub can't be recorded as a
        ;; text page.
        (let ([page (match body
                      [(cx:text_body lines)
                       (put-code! port (lines->pieces lines))
                       (cx:make-page path cx:text (length lines) '())]
                      [(cx:code_body lines)
                       (put-code! port lines)
                       (cx:make-page path cx:text (length lines) (body-anchors body))]
                      [(cx:broken_body banner lines)
                       (put-banner! port banner)
                       (put-code! port (lines->pieces lines))
                       (cx:make-page path cx:text (length lines) '())]
                      [(cx:stub_body reason size)
                       (put-stub! port path reason size)
                       (cx:make-page path cx:binary 0 '())])])
          (put-script! port (hrefs-script hrefs))
          (put-page-foot! port)
          (values (page-text) hrefs page))))))
