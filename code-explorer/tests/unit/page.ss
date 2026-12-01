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
  (file-page "vhc/std.sls" (cx:make-text_body (list "one" "two" "three")) 2))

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
                (file-page "a.txt" (cx:make-text_body (list "a & b < c > d \" e")) 1)])
    html))

(check! "page: escapes & < > \" in a line"
        (and (contains? escaped
                        "<span class=\"src\">a &amp; b &lt; c &gt; d &quot; e</span>")
             (not (contains? escaped "a & b"))))

;; The path goes into the title and the hrefs, so both are escaped.
(define amp-page
  (let-values ([(html hrefs record)
                (file-page "a&b/c d.txt" (cx:make-text_body (list "x")) 2)])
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
             1))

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
                                 1)])
          (and (contains? html "<span class=\"tok comment\">;; c</span>")
               (contains? html "<span class=\"tok string\">&quot;s&quot;</span>")
               (contains? html "<span class=\"tok literal\">1</span>"))))

(check-equal! "page: a code body records text and its lines"
              (list #t 2)
              (list (cx:text? (cx:page-kind marked-record))
                    (cx:page-lines marked-record)))

;; The plain page is untouched by the marks: a text body writes no span.
(check! "page: a text body carries no token span"
        (not (contains? code-page "class=\"tok")))

;; A file the reader gave up on: the banner, then its lines as plain text.
(define broken-banner
  (string-append "Not highlighted: line 2 opens a bracket that never closes."
                 " The page is plain text (spec §3, D22)."))

(define-values (broken-page broken-hrefs broken-record)
  (file-page "broken.sls" (cx:make-broken_body broken-banner (list "(a" "b")) 2))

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
                      (file-page "c.sls" (cx:make-broken_body "a & b" '()) 1)])
          (contains? html "<p class=\"banner\">a &amp; b</p>")))

;;; The hrefs

(define-values (root-page root-page-hrefs root-record)
  (file-page "Makefile" (cx:make-text_body (list "all:")) 1))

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
(define-values (nested-html nested-hrefs nested-record)
  (file-page "vhc/backend/lower.sls" (cx:make-text_body (list "x")) 3))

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

;; A stub and a text page of an empty file both have no lines, so a test of
;; the lines alone can't tell them apart: the main element and the record
;; do.
(define-values (empty-page empty-page-hrefs empty-record)
  (file-page "empty.txt" (cx:make-text_body '()) 1))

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
  (file-page "spikes/x/Collatz.so" (cx:make-stub_body cx:not_utf8 6288) 2))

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
                (file-page "a.txt" (cx:make-stub_body cx:nul_byte 1) 1)])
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

;; No page runs a script: tree.html is the only document that does
;; (spec §9).
(check! "page: no script"
        (and (not (contains? code-page "<script"))
             (not (contains? stub-page "<script"))))
