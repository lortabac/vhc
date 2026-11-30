;;; Tests for (code-explorer page): the document, the lines, the
;;; breadcrumbs, the sidebar and the escaping. No files: pages are strings.
(import (chezscheme) (code-explorer page) (code-explorer tests harness)
        (vhc std))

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

(define code-page
  (let-values ([(html hrefs) (file-page "vhc/std.sls"
                                        (some (list "one" "two" "three")) 2)])
    html))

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
        (contains? code-page "<a class=\"ln\" href=\"#L1\">1</a><span class=\"src\">one</span>"))

;;; Escaping

(define escaped
  (let-values ([(html _) (file-page "a.txt" (some (list "a & b < c > d \" e")) 1)])
    html))

(check! "page: escapes & < > \" in a line"
        (and (contains? escaped "<span class=\"src\">a &amp; b &lt; c &gt; d &quot; e</span>")
             (not (contains? escaped "a & b"))))

;; The path goes into the title and the hrefs, so both are escaped.
(define amp-page
  (let-values ([(html _) (file-page "a&b/c d.txt" (some (list "x")) 2)])
    html))

(check! "page: escapes a path with &"
        (and (contains? amp-page "<title>a&amp;b/c d.txt - VHC code explorer</title>")
             (contains? amp-page "<a href=\"../../index.html#d:a&amp;b\">a&amp;b</a>")))

;;; The hrefs

(define-values (root-page root-page-hrefs)
  (file-page "Makefile" (some (list "all:")) 1))

(check-equal! "page: a root file's hrefs"
              (list "../assets/style.css" "../tree.html?current=src/Makefile.html"
                    "../index.html" '())
              (list (hrefs-style root-page-hrefs) (hrefs-tree root-page-hrefs)
                    (hrefs-home root-page-hrefs) (hrefs-crumbs root-page-hrefs)))

(check! "page: a root file links to the entry page"
        (contains? root-page "href=\"../index.html\""))

(check! "page: a root file has no crumb"
        (contains? root-page
                   "<nav class=\"crumbs\"><span class=\"last\">Makefile</span></nav>"))

;; The five hrefs of a file two directories down, in the order the page
;; writes them, and how often each one is a quoted value of the page: once.
;; The frame's is an iframe's src, the others are hrefs. The home href is a
;; prefix of the crumb hrefs, so a plain "contains" can't fail for it.
(define-values (nested-html nested-hrefs)
  (file-page "vhc/backend/lower.sls" (some (list "x")) 3))

(define nested-written (hrefs-in-order nested-hrefs))

(check-equal! "page: the hrefs of a nested file"
              (list (list "../../../assets/style.css"
                          "../../../tree.html?current=src/vhc/backend/lower.sls.html"
                          "../../../index.html"
                          "../../../index.html#d:vhc" "../../../index.html#d:vhc/backend")
                    (list 1 1 1 1 1))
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

(define empty-page
  (let-values ([(html _) (file-page "tests/unit/data/empty.txt" (some '()) 3)])
    html))

(check! "page: an empty file has no line"
        (and (contains? empty-page "<main class=\"code\">\n</main>\n")
             (not (contains? empty-page "id=\"L"))
             (not (contains? empty-page "<div class=\"line\""))))

(define stub-page
  (let-values ([(html _) (file-page "spikes/x/Collatz.so" #f 2)])
    html))

(check! "page: a stub page"
        (and (contains? stub-page "not UTF-8")
             (contains? stub-page "<p class=\"name\">spikes/x/Collatz.so</p>")
             (not (contains? stub-page "id=\"L"))
             (not (contains? stub-page "<span class=\"src\""))))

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

;; No page runs a script: tree.html is the only document that does
;; (spec §9).
(check! "page: no script"
        (and (not (contains? code-page "<script"))
             (not (contains? stub-page "<script"))))
