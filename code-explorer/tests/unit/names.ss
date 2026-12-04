;;; Tests for (code-explorer names): the rows, the page they make and the search
;;; data beside it (spec §8, §9). No files: the rows are built here, and nothing
;;; is written.
;;;
;;; Everything is local to the let: run.ss loads every test file into one
;;; process, so a top-level define here would shadow another file's.
(import (chezscheme) (code-explorer names) (code-explorer page) (code-explorer text)
        (code-explorer tests harness) (vhc std)
        (prefix (ychr ground-types cx_page) cx:))

(let ()

  ;;; Reading

  ;; Does str hold sub?
  (define (contains? str sub)
    (let ([len (string-length str)] [m (string-length sub)])
      (let loop ([i 0])
        (cond
          [(> (+ i m) len) #f]
          [(string=? (substring str i (+ i m)) sub) #t]
          [else (loop (+ i 1))]))))

  ;; How many times sub occurs in str.
  (define (count-of str sub)
    (let loop ([from 0] [n 0])
      (let ([at (position-of str sub from)])
        (cond
          [(not at) n]
          [else (loop (+ at 1) (+ n 1))]))))

  ;; Where sub starts in str at or after from, or #f.
  (define (position-of str sub from)
    (let ([len (string-length str)] [m (string-length sub)])
      (let loop ([i from])
        (cond
          [(> (+ i m) len) #f]
          [(string=? (substring str i (+ i m)) sub) i]
          [else (loop (+ i 1))]))))

  ;;; Rows and files made by hand

  ;; The entries of the file at path, as the page pass hands them to the run.
  (define (file path entries) (cx:make-file_entries path entries))

  ;; One entry of a file's entries: the four fields a references entry holds,
  ;; and no path, which is the file's (spec §8).
  (define (entry anchor name kind line)
    (cx:make-refs_entry anchor name kind line))

  ;; One file's rows, as the index lists them.
  (define (rows-of path entries) (names-rows (list (file path entries))))

  ;; The five fields of a row, as a check compares them: the entry's four and
  ;; the path of the file that holds it (cx_page's Note [A row is name, kind,
  ;; file and nothing else]).
  (define (row-view row)
    (list (cx:names_row-name row) (cx:names_row-kind row) (cx:names_row-path row)
          (cx:names_row-line row) (cx:names_row-anchor row)))

  ;; The fields of one line of the search data, in the order the script has
  ;; them: the line between its brackets, cut at the `","` that separate two
  ;; fields. A name holding a quote is the escaping check's business below, and
  ;; no name here holds one.
  (define (data-fields line)
    (let ([inner (substring line 2 (- (string-length line) 3))])
      (let loop ([from 0] [start 0] [found '()])
        (let ([at (position-of inner "\",\"" from)])
          (cond
            [(not at) (reverse (cons (substring inner start (string-length inner))
                                     found))]
            [else (loop (+ at 3) (+ at 3) (cons (substring inner start at) found))])))))

  ;; The rows the data file holds, in file order: its lines, and no comment.
  (define (data-rows data)
    (filter (lambda (line) (contains? line "[\"")) (split-lines data)))

  ;;; The rows the checks share

  ;; Two files, four entries: two names and two rows of one name — a `.chr`
  ;; file's type `tag` and its constructor, which is the fixture's case — given
  ;; the way a run has them, in reverse file-list order.
  (define rows
    (names-rows
     (list (file "vhc/b.sls" (list (entry "def:zeta" "zeta" cx:rk_definition 3)
                                   (entry "def:alpha" "alpha" cx:rk_record 1)))
           (file "vhc/a.sls" (list (entry "def:tag:2" "tag" cx:rk_constructor 9)
                                   (entry "def:tag" "tag" cx:rk_type 8))))))

  (define-values (html hrefs) (names-page rows))
  (define data (names-data rows))

  ;;; A row is an entry with the file that defines it

  (check-equal! "names: a row is an entry and the file that defines it"
                (list (list "f" cx:rk_definition "vhc/a.sls" 7 "def:f"))
                (map row-view (rows-of "vhc/a.sls"
                                       (list (entry "def:f" "f" cx:rk_definition 7)))))

  ;; An `exp:` name is the export list's anchor and no entry (§4.4, §8): the
  ;; rows are entries, so a file whose entries are none contributes none.
  (check-equal! "names: a file with no entry makes no row" '()
                (map row-view (rows-of "vhc/base.sls" '())))

  ;;; The order

  (check-equal! "names: the rows come in name order"
                (list "alpha" "tag" "tag" "zeta")
                (map cx:names_row-name rows))

  ;; The same entries the other way round: the sort is total, so the run's file
  ;; order reaches neither the order nor the rows (spec §8).
  (check-equal! "names: the input's order reaches nothing"
                (map row-view rows)
                (map row-view
                     (names-rows
                      (list (file "vhc/a.sls"
                                  (list (entry "def:tag" "tag" cx:rk_type 8)
                                        (entry "def:tag:2" "tag" cx:rk_constructor 9)))
                            (file "vhc/b.sls"
                                  (list (entry "def:alpha" "alpha" cx:rk_record 1)
                                        (entry "def:zeta" "zeta" cx:rk_definition 3)))))))

  ;; One name, two rows: the line orders them, and the anchor is the last word,
  ;; so two definitions on one line keep an order of their own (§8).
  (check-equal! "names: one name twice is two rows, the anchor last"
                (list "def:twice" "def:twice:2")
                (map cx:names_row-anchor
                     (rows-of "vhc/t.chr"
                              (list (entry "def:twice:2" "twice" cx:rk_type 5)
                                    (entry "def:twice" "twice" cx:rk_type 5)))))

  ;;; The page

  ;; One row of the table: the name, linking the definition on the file's page;
  ;; the word of its kind; and the file, linking the entry it is an entry of.
  ;; The page stands at the output root, so neither href is a step up (§8).
  (check! "names: a row links the definition and its entry"
          (contains? html
                     (string-append
                      "<tr><td><a href=\"src/vhc/a.sls.html#def:tag\">tag</a></td>"
                      "<td>type</td>"
                      "<td><a href=\"refs/vhc/a.sls.html#def:tag\">vhc/a.sls</a>"
                      "</td></tr>")))

  ;; What the self-check reads: every href the page wrote, in the order it wrote
  ;; them — the head's two and then each row's two (§10).
  (check-equal! "names: the page's hrefs are the ones it wrote, in order"
                (list "assets/style.css" "index.html"
                      "src/vhc/b.sls.html#def:alpha" "refs/vhc/b.sls.html#def:alpha"
                      "src/vhc/a.sls.html#def:tag" "refs/vhc/a.sls.html#def:tag"
                      "src/vhc/a.sls.html#def:tag:2" "refs/vhc/a.sls.html#def:tag:2"
                      "src/vhc/b.sls.html#def:zeta" "refs/vhc/b.sls.html#def:zeta")
                hrefs)

  ;; The count the page says is its own row count: the page is given rows and
  ;; never a number, so a number it said would be the one thing it could not
  ;; know (§8). Both are the four rows above, from the two ends of the page.
  (check-equal! "names: the page counts its own rows"
                (list 4 4 #t)
                (list (length rows)
                      (count-of html "<tr><td>")
                      (some? (position-of html "<p>4 definitions.</p>\n" 0))))

  ;; A name and a path go through the escaper once, into the text and into the
  ;; href: a raw `&` would end the value early and a raw `<` a tag (§4.1).
  (let-values ([(odd-html odd-hrefs)
                (names-page (rows-of "a&b/c<d.sls"
                                     (list (entry "def:x&y" "x&y<z"
                                                  cx:rk_record 1))))])
    (check! "names: a name and a path are escaped once"
            (and (contains? odd-html ">x&amp;y&lt;z</a>")
                 (contains? odd-html ">a&amp;b/c&lt;d.sls</a>")
                 (contains? odd-html
                            "href=\"src/a&amp;b/c&lt;d.sls.html#def:x&amp;y\"")
                 (not (contains? odd-html "x&y"))
                 ;; The href the page recorded is the raw one: escaping is the
                 ;; markup's job, and the self-check compares the run's own
                 ;; strings (spec §10).
                 (some? (memp (lambda (href)
                                (string=? href "src/a&b/c<d.sls.html#def:x&y"))
                              odd-hrefs)))))

  ;; The index is one document of its own and no file's page: no sidebar, no
  ;; script, no `?current=` (spec §3, D38).
  (check! "names: the page is one document with no frame"
          (and (contains? html "<!DOCTYPE html>\n<html lang=\"en\">\n")
               (not (contains? html "<iframe"))
               (not (contains? html "<script"))
               (not (contains? html "?current="))
               (contains? html "</body>\n</html>\n")))

  ;;; The search data

  ;; One global, one assignment and nothing fetched: a page opened off the
  ;; filesystem has no server to ask (§9).
  (check! "names: the data assigns one global and fetches nothing"
          (and (contains? data "window.VHC_NAMES = [\n")
               (= 1 (count-of data "window."))
               (= 1 (count-of data " = ["))
               (not (contains? data "fetch("))
               (not (contains? data "<script"))
               (contains? data "];\n")))

  ;; The same rows as the page, in the same order, all of them: the data's line
  ;; and the page's row are the same four nouns, and only the hrefs differ
  ;; (§8, §9).
  (check-equal! "names: the data holds the page's rows, in order"
                (list (list "alpha" "record" "vhc/b.sls" "def:alpha")
                      (list "tag" "type" "vhc/a.sls" "def:tag")
                      (list "tag" "constructor" "vhc/a.sls" "def:tag:2")
                      (list "zeta" "definition" "vhc/b.sls" "def:zeta"))
                (map data-fields (data-rows data)))

  ;; A quote, a backslash and a control character are escaped for a script's
  ;; parser: a row is one line, and a name may hold anything a file's does (§9).
  (check! "names: the data escapes a quote, a backslash and a newline"
          (contains? (names-data
                      (rows-of "a.sls"
                               (list (entry "def:q" "a\"b\\c\nd" cx:rk_condition 1))))
                     "\"a\\\"b\\\\c\\u000ad\","))

  ;; A run whose files define nothing writes an empty table and not no page:
  ;; every page's header links it (spec §8, D38).
  (let-values ([(empty-html empty-hrefs) (names-page '())])
    (check-equal! "names: a run with no entry is an empty table"
                  (list #t #t #t (list "assets/style.css" "index.html"))
                  (list (contains? empty-html "<p>0 definitions.</p>\n")
                        (contains? empty-html "<tbody>\n</tbody>\n")
                        (contains? empty-html "<!DOCTYPE html>")
                        empty-hrefs))))
