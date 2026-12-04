;;; Tests for (code-explorer link): the layout, the trees and the
;;; self-check. The pages are strings and records here; nothing is
;;; written.
(import (chezscheme) (code-explorer link) (code-explorer page)
        (code-explorer refs) (code-explorer tests harness)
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

;; Where sub starts in str, or -1.
(define (position-of str sub)
  (let ([len (string-length str)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) len) -1]
        [(string=? (substring str i (+ i m)) sub) i]
        [else (loop (+ i 1))]))))

;;; The layout

(check-equal! "link: depth-of a root file" 1 (depth-of "Makefile"))
(check-equal! "link: depth-of a nested file" 3 (depth-of "vhc/backend/lower.sls"))
(check-equal! "link: page-name" (list "src/Makefile.html" "src/vhc/std.sls.html")
              (list (page-name "Makefile") (page-name "vhc/std.sls")))

;;; The trees

(define paths (list "Makefile" "vhc/backend/lower.sls" "vhc/std.sls"))

(define-values (entry-html entry-hrefs) (entry-page paths 7))
(define-values (tree-html tree-hrefs) (tree-page paths))

(check-equal! "link: one link per path" 3 (count-of entry-html "<a href=\"src/"))

(check! "link: the directories' anchors, open on the entry page"
        (and (contains? entry-html "<details open id=\"d:vhc\">")
             (contains? entry-html "<details open id=\"d:vhc/backend\">")))

(check! "link: a file link"
        (contains? entry-html
                   (string-append "<a href=\"src/vhc/backend/lower.sls.html\""
                                  " title=\"vhc/backend/lower.sls\">lower.sls</a>")))

;; The sorted paths come out in that order, one level at a time.
(let ([first (position-of entry-html "src/Makefile.html")]
      [second (position-of entry-html "src/vhc/backend/lower.sls.html")]
      [third (position-of entry-html "src/vhc/std.sls.html")])
  (check! "link: the paths in order"
          (and (>= first 0) (> second first) (> third second))))

;; Q3's one line: the count, and a link to the report, always written.
(check-equal! "link: the entry page links the unresolved report"
              (list "assets/style.css" "unresolved.html" "src/Makefile.html"
                    "src/vhc/backend/lower.sls.html" "src/vhc/std.sls.html")
              entry-hrefs)

(check! "link: the entry page's line holds the count"
        (contains? entry-html
                   (string-append "<p class=\"unresolved\"><a href=\"unresolved.html\">"
                                  "7 unresolved names</a></p>")))

;; At 0 too: the page is always written, and the line always links it (Q3).
(let-values ([(no-html no-hrefs) (entry-page paths 0)])
  (check! "link: the line is there at 0"
          (and (contains? no-html
                          (string-append "<p class=\"unresolved\"><a href=\"unresolved.html\">"
                                         "0 unresolved names</a></p>"))
               (equal? no-hrefs entry-hrefs))))

(check! "link: the entry page has the count and every path as a title"
        (and (contains? entry-html "<p>3 files.</p>")
             (contains? entry-html "title=\"Makefile\"")
             (contains? entry-html "title=\"vhc/backend/lower.sls\"")
             (contains? entry-html "title=\"vhc/std.sls\"")))

(check! "link: the tree page is a header and the bare tree"
        (and (contains? tree-html
                        (string-append "<a class=\"home\" href=\"index.html\""
                                       " target=\"_top\">VHC code explorer</a>"))
             (contains? tree-html "<nav class=\"tree\">")
             (not (contains? tree-html "<h1>"))
             (contains? tree-html "<details id=\"d:vhc\">")
             (not (contains? tree-html " open"))))

(check-equal! "link: the tree's hrefs, the style sheet and home first"
              (list "assets/style.css" "index.html" "src/Makefile.html"
                    "src/vhc/backend/lower.sls.html" "src/vhc/std.sls.html"
                    "assets/script.js")
              tree-hrefs)

;; The trees sort the paths themselves, so an unsorted list is fine: one
;; node per directory, and the pages in order.
(define-values (reversed-html reversed-hrefs) (entry-page (reverse paths) 7))

(check! "link: an unsorted list still gives one node per directory"
        (= 1 (count-of reversed-html "<details open id=\"d:vhc\">")))

(check-equal! "link: an unsorted list, sorted by the page"
              entry-hrefs reversed-hrefs)

(define tree-pages (map (lambda (path) (cx:make-page path cx:text 1 '())) paths))

;; The trees record their own hrefs, so the check covers the style sheet
;; and the script too.
(check-equal! "link: the trees' own links resolve" '()
              (check-links paths tree-pages '()
                           (append (links-of index-name entry-hrefs)
                                   (links-of tree-name tree-hrefs))))

;; The frame names the page it shows with ?current=, and tree.html names
;; that page with its own href: the same bytes. The two strings are written
;; in two libraries, so this crosses them.
(check! "link: the frame's current is the tree's own href"
        (let-values ([(html hrefs record) (file-page "vhc/backend/lower.sls"
                                                    (cx:make-text_body (list "x")) none 3)])
          (let ([name (page-name "vhc/backend/lower.sls")])
            (and (string=? (hrefs-tree hrefs)
                           (string-append "../../../tree.html?current=" name))
                 (some? (memp (lambda (href) (string=? href name)) tree-hrefs))))))

(check! "link: the entry page has no script and no frame"
        (and (not (contains? entry-html "<script"))
             (not (contains? entry-html "<iframe"))))

;; The tree page is the sidebar's document, never a page beside it.
(check! "link: the tree page loads the script and has no frame"
        (and (contains? tree-html "<script src=\"assets/script.js\"></script>\n")
             (not (contains? tree-html "<iframe"))))

;; A link of the sidebar loads its page in the top window (spec §4.5),
;; else the page lands inside the sidebar. The entry page needs no target:
;; nothing frames it.
(check! "link: every tree link carries target=_top"
        (and (= (count-of tree-html "<a ")
                (count-of tree-html "target=\"_top\""))
             (contains? tree-html
                        (string-append "<a href=\"src/vhc/backend/lower.sls.html\""
                                       " title=\"vhc/backend/lower.sls\""
                                       " target=\"_top\">lower.sls</a>"))))

(check! "link: the entry page's links carry no target"
        (not (contains? entry-html "target=")))

;;; The self-check

(define pages (list (cx:make-page "a.txt" cx:text 3 '())
                    (cx:make-page "x.bin" cx:binary 0 '())))
(define all-paths (list "a.txt" "vhc/backend/lower.sls" "x.bin"))

;; The dangling links of the hrefs a page of owner wrote.
(define (dangling-of owner hrefs)
  (check-links all-paths pages '()
               (map (lambda (href) (cx:make-link owner href)) hrefs)))

(check-equal! "link: nothing to check" '() (check-links '() '() '() '()))

(check-equal! "link: a page's own links resolve" '()
              (dangling-of "src/a.txt.html"
                             (list "../index.html" "../assets/style.css"
                                   "../index.html#d:vhc/backend" "#L3")))

(check-equal! "link: a missing page" 1
              (length (dangling-of "index.html" (list "src/no.html"))))

;; One "../" too few: the href points at src/index.html, which the run
;; didn't write.
(check-equal! "link: one ../ too few" (list 0 1)
              (list (length (dangling-of "src/a.txt.html" (list "../index.html")))
                    (length (dangling-of "src/a.txt.html" (list "index.html")))))

(check-equal! "link: above the output root" 2
              (length (append (dangling-of "src/a.txt.html" (list "../../index.html"))
                              (dangling-of "index.html" (list "../index.html")))))

(check-equal! "link: a line anchor in range and out of it" (list 0 1)
              (list (length (dangling-of "src/a.txt.html" (list "#L3")))
                    (length (dangling-of "src/a.txt.html" (list "#L4")))))

;; "#L3.0" reads as the number 3.0: not a line number.
(check-equal! "link: a line anchor that isn't a whole number" 1
              (length (dangling-of "src/a.txt.html" (list "#L3.0"))))

;; A stub has no line anchors at all.
(check-equal! "link: a line anchor on a stub" 1
              (length (dangling-of "src/x.bin.html" (list "#L1"))))

(check-equal! "link: a directory anchor known and not" (list 0 1)
              (list (length (dangling-of "index.html" (list "index.html#d:vhc/backend")))
                    (length (dangling-of "index.html" (list "index.html#d:nope")))))

(check-equal! "link: the style sheet, and a name that isn't one" (list 0 1)
              (list (length (dangling-of "src/a.txt.html" (list "../assets/style.css")))
                    (length (dangling-of "src/a.txt.html" (list "../assets/nope.css")))))

(check-equal! "link: the script, and a name that isn't one" (list 0 1)
              (list (length (dangling-of "src/a.txt.html" (list "../assets/script.js")))
                    (length (dangling-of "src/a.txt.html" (list "../assets/nope.js")))))

;; A "?" in a path stops the target, as a query would: the link dangles.
(let ([odd-paths (list "c?d.txt")]
      [odd-pages (list (cx:make-page "c?d.txt" cx:text 1 '()))])
  (check-equal! "link: a ? in a path dangles" 1
                (length (check-links odd-paths odd-pages '()
                                     (links-of index-name (map page-name odd-paths))))))

;; A "#" in a path is not escaped, so the tree's link to it splits short.
(let* ([odd-paths (list "a#b.txt")]
       [odd-pages (list (cx:make-page "a#b.txt" cx:text 1 '()))]
       [hrefs (map page-name odd-paths)]
       [dangling (check-links odd-paths odd-pages '()
                              (map (lambda (href) (cx:make-link index-name href)) hrefs))])
  (check-equal! "link: a # in a path dangles" 1 (length dangling))
  (check! "link: a dangling link keeps the page and the href as written"
          (let ([link (car dangling)])
            (and (string=? index-name (cx:link-page link))
                 (string=? "src/a#b.txt.html" (cx:link-href link))))))

;;; A definition's name is a link to its entry (spec §4.4, §8, §10)

;; The file a definition lives in, and the one entry its references page holds.
(define def-entry-pages (list (cx:make-refs_page "vhc/a.sls" (list "def:f"))))

;; The dangling links of a definition's href, written by the file's own page.
(define (dangling-def-href href)
  (check-links (list "vhc/a.sls") '() def-entry-pages
               (list (cx:make-link (page-name "vhc/a.sls") href))))

;; A definition's name links to the entry its own file's references page writes:
;; the href refs-href builds resolves against that page's record, and an anchor
;; the page does not hold dangles like any other fragment (§4.4, §8).
(check-equal! "link: a definition's name resolves through its refs entry"
              (list "../../refs/vhc/a.sls.html#def:f"
                    0
                    1)
              (list (refs-href "vhc/a.sls" (depth-of "vhc/a.sls") "def:f")
                    (length (dangling-def-href
                             (refs-href "vhc/a.sls" (depth-of "vhc/a.sls") "def:f")))
                    (length (dangling-def-href
                             (refs-href "vhc/a.sls" (depth-of "vhc/a.sls")
                                        "def:f:2")))))

;;; The definition anchors (spec §4.4, §10)

;; A page's anchors are the ids it wrote, so a fragment must be one of them
;; and a typo is a dangling link the run reports.
(define anchor-pages
  (list (cx:make-page "a.txt" cx:text 3 '())
        (cx:make-page "b.sls" cx:text 3 '("def:f" "exp:g"))))
(define anchor-paths (list "a.txt" "b.sls"))

(define (dangling-anchor owner hrefs)
  (check-links anchor-paths anchor-pages '()
               (map (lambda (href) (cx:make-link owner href)) hrefs)))

(check-equal! "link: a definition's anchor and a name the page doesn't hold"
              (list 0 1)
              (list (length (dangling-anchor "src/b.sls.html" (list "#def:f" "#exp:g")))
                    (length (dangling-anchor "src/b.sls.html" (list "#def:typo")))))

;; A page that holds no anchor holds no definition id, not even a plausible
;; one.
(check-equal! "link: a definition's anchor on a page that holds none" 1
              (length (dangling-anchor "src/a.txt.html" (list "#def:f"))))

;; A definition's id doesn't shadow the line anchors: both kinds resolve on
;; the same page.
(check-equal! "link: a line anchor beside a definition's" 0
              (length (dangling-anchor "src/b.sls.html" (list "#L3"))))

;; The check reads the anchors of the page the href points at, not the
;; writer's: a link from another page resolves when its target holds it.
(check-equal! "link: another page's definition" (list 0 1)
              (list (length (dangling-anchor "src/dir/x.txt.html"
                                             (list "../b.sls.html#def:f")))
                    (length (dangling-anchor "src/dir/x.txt.html"
                                             (list "../a.txt.html#def:f")))))

;;; The references pages (spec §8, §10)

(check-equal! "link: refs-name" "refs/vhc/std.sls.html" (refs-name "vhc/std.sls"))

;; A references page is a page the run wrote, because the run recorded it: the
;; name of a page nothing wrote dangles, whatever its shape (§10).
(define refs-records
  (list (cx:make-refs_page "a.sls" (list "def:f" "def:g"))))

;; The dangling links of hrefs a references page wrote.
(define (dangling-row owner hrefs)
  (check-links anchor-paths anchor-pages refs-records
               (map (lambda (href) (cx:make-link owner href)) hrefs)))

(check-equal! "link: a references page is a page the run wrote" (list 0 1)
              (list (length (dangling-row "src/a.txt.html"
                                          (list "../refs/a.sls.html")))
                    (length (dangling-row "src/a.txt.html"
                                          (list "../refs/nope.html")))))

;; The anchors are the page's own record, not the ids its file's page holds: a
;; row that names a `def:` id of the file's page is no id of this one (§10).
(check-equal! "link: a references page's entry anchor" (list 0 1)
              (list (length (dangling-row "src/a.txt.html"
                                          (list "../refs/a.sls.html#def:f")))
                    (length (dangling-row "src/a.txt.html"
                                          (list "../refs/a.sls.html#def:typo")))))

;; A row to a line the run did not write fails the run, and the report keeps
;; the page and the href as written, as it does for any other link.
(let ([dangling (dangling-row "refs/a.sls.html"
                              (list "../src/a.txt.html#L9"))])
  (check-equal! "link: a dangling row fails the run" 1 (length dangling))
  (check! "link: a dangling row keeps the page and the href as written"
          (let ([link (car dangling)])
            (and (string=? "refs/a.sls.html" (cx:link-page link))
                 (string=? "../src/a.txt.html#L9" (cx:link-href link))))))

;; A references page has no lines, so it holds no line anchor: its ids are the
;; entries its record names, and nothing else (§8).
(check-equal! "link: a line anchor on a references page" 1
              (length (dangling-row "src/a.txt.html"
                                    (list "../refs/a.sls.html#L1"))))

;; The references page's frame names the tree's own href, as a file page's does
;; (spec §4.1), and opens the tree at the file's page and not at itself. The two
;; spellings are written in two libraries, so this crosses them.
(let-values ([(html hrefs page)
               (refs-page "vhc/std.sls"
                          (list (cx:make-refs_item
                                 (cx:make-refs_entry "def:f" "f" cx:rk_definition 1)
                                 '())))])
  (let ([name (page-name "vhc/std.sls")])
    (check! "link: the references frame's current is the tree's own href"
            (and (string=? (cadr hrefs)
                           (string-append "../../tree.html?current=" name))
                 (some? (memp (lambda (href) (string=? href name)) tree-hrefs))))))

;;; The name index (spec §8, §9)

;; The two names the run writes at the root and under assets/, which are this
;; library's to name because the page library cannot: it is the one link imports.
(check-equal! "link: the name index and its data" (list "names.html" "assets/names.js")
              (list names-name names-data-name))

;; Neither is a file, so neither has a page record: a name each, like the two
;; trees and the assets, and a name that is nearly one still dangles (§10).
(check-equal! "link: the name index and its data are pages the run wrote" (list 0 1)
              (list (length (dangling-of "src/a.txt.html"
                                         (list "../names.html" "../assets/names.js")))
                    (length (dangling-of "src/a.txt.html"
                                         (list "../names-index.html")))))

;; A row of the index links the definition on its file's page and the entry on
;; its references page, both written from the root (§8): the first needs the
;; file's page record, the second the references page's, and an entry the page
;; does not hold dangles like any other fragment.
(let* ([paths (list "vhc/a.sls")]
       [def-pages (list (cx:make-page "vhc/a.sls" cx:text 1 (list "def:f")))]
       [def-refs (list (cx:make-refs_page "vhc/a.sls" (list "def:f")))])
  (define (dangling-name-row refs-pages anchor)
    (check-links paths def-pages refs-pages
                 (list (cx:make-link names-name
                                     (string-append (page-name "vhc/a.sls")
                                                    "#" anchor))
                       (cx:make-link names-name (refs-href "vhc/a.sls" 0 anchor)))))
  (check-equal! "link: a name index row's two links, and an entry that is gone"
                (list 0 1)
                (list (length (dangling-name-row def-refs "def:f"))
                      (length (dangling-name-row '() "def:f")))))
