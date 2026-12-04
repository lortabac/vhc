;;; The name index (spec §8): every definition the references pages hold, in one
;;; page in name order, and the same rows again as the script the search box
;;; reads (spec §9). The rows are the entries the page pass recorded, so the
;;; index holds a definition the run found and nothing else: no name a file only
;;; exports, and one row per anchor rather than per name, so a name a file
;;; declares twice — a `.chr` type and its constructor — is two rows.
;;;
;;; Both outputs are at the output root or under assets/, so their hrefs are
;;; root-relative like the two trees', and the page has no sidebar (D38).
(library (code-explorer names)
  (export
    ;; The rows, the page they make, and the data file
    names-rows names-page names-data)
  (import (chezscheme)
          (vhc std)
          (code-explorer page) (code-explorer link)
          (prefix (ychr ground-types cx_page) cx:))

  ;;; The rows

  ;; The rows of the name index (spec §8): one per entry of every file the run
  ;; resolved, in the order the page lists them. entries: the run's
  ;; (list cx:file_entries), one per file, in reverse file-list order, each
  ;; file's entries in its own line order. Flattening the files and sorting the
  ;; rows is the whole job, because row-before? is total (cx_page's Note [A row
  ;; is name, kind, file and nothing else]).
  (define (names-rows entries)
    (list-sort row-before?
               (apply append
                      (map (lambda (file)
                             (let ([path (cx:file_entries-path file)])
                               (map (lambda (entry) (row-of path entry))
                                    (cx:file_entries-entries file))))
                           entries))))

  ;; The row of one entry of the file at path: the entry's four fields and the
  ;; path, which the entry does not hold because a file's page pass records its
  ;; entries together.
  (define (row-of path entry)
    (cx:make-names_row (cx:refs_entry-name entry) (cx:refs_entry-kind entry)
                       path (cx:refs_entry-line entry)
                       (cx:refs_entry-anchor entry)))

  ;; Does the row x come before the row y? By name, then by the file that
  ;; defines it, then by the line, then by the anchor. Every step is needed for
  ;; one file the fixture holds: `tag` is a type on line 8 and a constructor on
  ;; line 9, and the two `twice` definitions sit on one line and differ only in
  ;; their anchor. The anchor is unique within a file, so the order is total and
  ;; no two rows compare equal (spec §8).
  (define (row-before? x y)
    (let ([ax (cx:names_row-anchor x)] [ay (cx:names_row-anchor y)]
          [lx (cx:names_row-line x)] [ly (cx:names_row-line y)]
          [px (cx:names_row-path x)] [py (cx:names_row-path y)]
          [nx (cx:names_row-name x)] [ny (cx:names_row-name y)])
      (cond
        [(not (string=? nx ny)) (string<? nx ny)]
        [(not (string=? px py)) (string<? px py)]
        [(not (= lx ly)) (< lx ly)]
        [else (string<? ax ay)])))

  ;;; The page

  ;; The name index (spec §8): one document, the count of its rows, and the rows
  ;; as a table of a name, a kind and a file. It is the run's only page that is
  ;; a table, and its header is the head of the two trees. The count is the
  ;; length of rows, never a number the page is told.
  ;;
  ;; Gives the page's text and the hrefs it wrote, in the order it wrote them:
  ;; the style sheet's, the entry page's, and then every row's two — the
  ;; definition's, then its entry's (spec §10).
  (define (names-page rows)
    (let-values ([(port page-text) (open-string-output-port)])
      (put-page-head! port "VHC code explorer: names" style-name none)
      (put-string port "<header class=\"head\">")
      (put-head-links! port index-name none)
      (put-string port " <h1>Names</h1></header>\n")
      (put-string port "<main>\n<p>")
      (put-string port (number->string (length rows)))
      (put-string port " definitions.</p>\n<table class=\"names\">\n<thead>\n")
      (put-string port "<tr><th>name</th><th>kind</th><th>file</th></tr>\n")
      (put-string port "</thead>\n<tbody>\n")
      (let ([hrefs (fold-left (lambda (acc row) (put-row! port row acc))
                              '() rows)])
        (put-string port "</tbody>\n</table>\n</main>\n")
        (put-page-foot! port)
        (values (page-text)
                (append (list style-name index-name) (reverse hrefs))))))

  ;; One row of the table: the name, linking the definition on its file's page;
  ;; the word of its kind, plain text; and the file, linking the entry on its
  ;; references page. The two hrefs are the row's own, built at depth 0 because
  ;; the page sits at the output root. Gives them, the entry's newest.
  (define (put-row! port row acc)
    (let* ([path (cx:names_row-path row)]
           [anchor (cx:names_row-anchor row)]
           [definition-href (string-append (page-name path) "#" anchor)]
           [entry-href (refs-href path 0 anchor)])
      (put-string port "<tr><td><a href=\"")
      (put-string port (escape-text definition-href))
      (put-string port "\">")
      (put-string port (escape-text (cx:names_row-name row)))
      (put-string port "</a></td><td>")
      (put-string port (refs-kind->word (cx:names_row-kind row)))
      (put-string port "</td><td><a href=\"")
      (put-string port (escape-text entry-href))
      (put-string port "\">")
      (put-string port (escape-text path))
      (put-string port "</a></td></tr>\n")
      (cons entry-href (cons definition-href acc))))

  ;;; The data file

  ;; The three comment lines the data file opens with (spec §9): what it is, the
  ;; four fields of a row, and that it is one script, one global and no fetch.
  (define data-comment
    (string-append
     "// VHC code explorer: every definition the references pages hold, for the search\n"
     "// box (spec §8, §9). One row per entry: name, kind, file, anchor. Written by\n"
     "// the generator; a classic script assigns one global, and nothing is fetched.\n"))

  ;; The rows again, as the script the search box reads (spec §9): a row per
  ;; line, the whole file one assignment of one global, and nothing fetched, so
  ;; the box works from a page opened off the filesystem. A row is the name, the
  ;; word of its kind, the path and the anchor — the page's two hrefs are built
  ;; from the last two, so a row holds no depth and no href.
  (define (names-data rows)
    (let-values ([(port data-text) (open-string-output-port)])
      (put-string port data-comment)
      (put-string port "window.VHC_NAMES = [\n")
      (for-each (lambda (row) (put-data-row! port row)) rows)
      (put-string port "];\n")
      (data-text)))

  ;; One row of the data file: its four fields, in a line of their own.
  (define (put-data-row! port row)
    (put-string port "[\"")
    (put-js-string! port (cx:names_row-name row))
    (put-string port "\",\"")
    (put-js-string! port (refs-kind->word (cx:names_row-kind row)))
    (put-string port "\",\"")
    (put-js-string! port (cx:names_row-path row))
    (put-string port "\",\"")
    (put-js-string! port (cx:names_row-anchor row))
    (put-string port "\"],\n"))

  ;; The characters of the two hex digits of \u00XX's tail.
  (define hex-digits "0123456789abcdef")

  ;; n (0 to 31) as those two digits.
  (define (hex-pair n)
    (string (string-ref hex-digits (quotient n 16))
            (string-ref hex-digits (remainder n 16))))

  ;; Writes str as the inside of a JS string literal: a backslash and a quote
  ;; escaped, and every character below a space as \u00XX. A name is a file's
  ;; word and a row is one line, so neither may be left to a script's parser.
  (define (put-js-string! port str)
    (let ([len (string-length str)])
      (let loop ([i 0])
        (when (< i len)
          (let ([ch (string-ref str i)])
            (cond
              [(char=? ch #\\) (put-string port "\\\\")]
              [(char=? ch #\") (put-string port "\\\"")]
              [(< (char->integer ch) 32)
               (put-string port "\\u00")
               (put-string port (hex-pair (char->integer ch)))]
              [else (write-char ch port)]))
          (loop (+ i 1)))))))
