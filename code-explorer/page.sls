;;; The pages: one HTML document per file (spec §3, §4.1, §4.2).
;;; The tree pages live in (code-explorer link); they start and end with
;;; put-page-head! and put-page-foot!.
(library (code-explorer page)
  (export
    ;; Escaping
    escape-text
    ;; A page's head and foot
    put-page-head! put-page-foot!
    ;; The hrefs a page wrote
    hrefs-style hrefs-tree hrefs-home hrefs-crumbs hrefs-in-order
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
  ;; (§4.1).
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
  ;; script only opens the file's directories and marks its link (§9).
  (define (put-frame! port tree-href)
    (put-string port "<iframe class=\"tree-frame\" title=\"File tree\" src=\"")
    (put-escaped! port tree-href)
    (put-string port "\"></iframe>\n"))

  ;; The end of every page.
  (define (put-page-foot! port)
    (put-string port "</body>\n</html>\n"))

  ;;; The page of one file

  ;; The hrefs one page writes (spec §4.1): the style sheet, the
  ;; sidebar's tree opened at this page, the entry page, and one per
  ;; ancestor directory, pointing at that directory's node in the tree.
  (define-record-type hrefs
    (fields style tree home crumbs)
    (sealed #t))

  ;; The hrefs of a page, in the order the page writes them: what the link
  ;; step turns into the records the self-check reads.
  (define (hrefs-in-order hrefs)
    (append (list (hrefs-style hrefs) (hrefs-tree hrefs) (hrefs-home hrefs))
            (hrefs-crumbs hrefs)))

  ;; depth copies of "../": the way up from a page to the output root.
  (define (up-prefix depth)
    (call-with-string-output-port
     (lambda (port)
       (let loop ([n depth])
         (when (> n 0)
           (put-string port "../")
           (loop (- n 1)))))))

  ;; The hrefs file-page writes, in the order it writes them.
  (define (page-hrefs path depth)
    (let ([up (up-prefix depth)]
          [len (string-length path)])
      (let loop ([i 0] [start 0] [dir ""] [crumbs '()])
        (cond
          [(= i len)
           (make-hrefs (string-append up "assets/style.css")
                       ;; The tree opens at this page. The page name goes
                       ;; in raw, so a path with a "+" or an "&" would lose
                       ;; the marking; no tracked path has one.
                       (string-append up "tree.html?current=src/" path ".html")
                       (string-append up "index.html")
                       (reverse crumbs))]
          [(char=? (string-ref path i) #\/)
           (let ([name (substring path start i)])
             (let ([next (if (string=? dir "") name (string-append dir "/" name))])
               (loop (+ i 1) (+ i 1) next
                     (cons (string-append up "index.html#d:" next) crumbs))))]
          [else (loop (+ i 1) start dir crumbs)]))))

  ;; The header: the link to the entry page, then the path as
  ;; breadcrumbs. A root file has no crumb but its own name (spec §4.1).
  (define (put-header! port path home-href crumb-hrefs)
    (put-string port "<header class=\"head\"><a class=\"home\" href=\"")
    (put-escaped! port home-href)
    (put-string port "\">VHC code explorer</a> <nav class=\"crumbs\">")
    (let ([len (string-length path)])
      (let loop ([i 0] [start 0] [crumbs crumb-hrefs])
        (cond
          [(= i len)
           (put-string port "<span class=\"last\">")
           (put-escaped! port (substring path start i))
           (put-string port "</span>")]
          [(char=? (string-ref path i) #\/)
           (put-string port "<a href=\"")
           (put-escaped! port (car crumbs))
           (put-string port "\">")
           (put-escaped! port (substring path start i))
           (put-string port "</a><span class=\"sep\">/</span>")
           (loop (+ i 1) (+ i 1) (cdr crumbs))]
          [else (loop (+ i 1) start crumbs)])))
    (put-string port "</nav></header>\n"))

  ;; The class a marked run gets (spec §4.3, D33): the words a page writes
  ;; and the style sheet matches. A class from T05 is one more arm here and
  ;; one more word there.
  (define (highlight->class mark)
    (match mark
      [(cx:hl_comment) "comment"]
      [(cx:hl_string) "string"]
      [(cx:hl_literal) "literal"]))

  ;; One piece of a line: plain source as it is, a marked run inside a span.
  ;; The span has no padding and no separator of its own, so a copy of the
  ;; page takes the code alone (spec §3, §4.2).
  (define (put-piece! port piece)
    (match piece
      [(cx:plain text) (put-escaped! port text)]
      [(cx:marked mark text)
       (put-string port "<span class=\"tok ")
       (put-string port (highlight->class mark))
       (put-string port "\">")
       (put-escaped! port text)
       (put-string port "</span>")]))

  ;; Writes every piece of a line, in order.
  (define (put-pieces! port pieces)
    (for-each (lambda (piece) (put-piece! port piece)) pieces))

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

  ;; The page of one file, the hrefs it wrote and the record of what it
  ;; shows (spec §3). body is what the file gives its page. depth is the
  ;; number of directories between the page and the output root: 1 for a
  ;; file at the repo root.
  (define (file-page path body depth)
    (let ([hrefs (page-hrefs path depth)])
      (let-values ([(port page-text) (open-string-output-port)])
        (put-page-head! port (string-append path " - VHC code explorer")
                        (hrefs-style hrefs) (some "file-page"))
        (put-frame! port (hrefs-tree hrefs))
        (put-header! port path (hrefs-home hrefs) (hrefs-crumbs hrefs))
        ;; One clause per kind of body: each writes its markup and its
        ;; record from the same match, so a stub can't be recorded as a
        ;; text page.
        (let ([page (match body
                      [(cx:text_body lines)
                       (put-code! port (lines->pieces lines))
                       (cx:make-page path cx:text (length lines))]
                      [(cx:code_body lines)
                       (put-code! port lines)
                       (cx:make-page path cx:text (length lines))]
                      [(cx:broken_body banner lines)
                       (put-banner! port banner)
                       (put-code! port (lines->pieces lines))
                       (cx:make-page path cx:text (length lines))]
                      [(cx:stub_body reason size)
                       (put-stub! port path reason size)
                       (cx:make-page path cx:binary 0)])])
          (put-page-foot! port)
          (values (page-text) hrefs page))))))
