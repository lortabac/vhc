;;; Tests for (code-explorer page): the document, the lines, the
;;; breadcrumbs and the escaping. No files: pages are strings.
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

(define root-hrefs
  (let-values ([(html hrefs) (file-page "Makefile" (some (list "all:")) 1)])
    (list hrefs (contains? html "href=\"../index.html\""))))

(check-equal! "page: a root file's hrefs" (list (list "../assets/style.css" "../index.html") #t)
              root-hrefs)

(check! "page: a root file has no crumb"
        (contains? (let-values ([(html _) (file-page "Makefile" (some (list "all:")) 1)])
                     html)
                   "<nav class=\"crumbs\"><span class=\"last\">Makefile</span></nav>"))

;; The four hrefs of a file two directories down, and how often each one
;; is an href="..." of the page: once. The home href is a prefix of the
;; crumb hrefs, so a plain "contains" can't fail for it.
(define nested
  (let-values ([(html hrefs) (file-page "vhc/backend/lower.sls" (some (list "x")) 3)])
    (list hrefs
          (map (lambda (href) (count-of html (string-append "href=\"" href "\""))) hrefs)
          html)))

(check-equal! "page: the hrefs of a nested file"
              (list (list "../../../assets/style.css" "../../../index.html"
                          "../../../index.html#d:vhc" "../../../index.html#d:vhc/backend")
                    (list 1 1 1 1))
              (list (car nested) (cadr nested)))

(check! "page: the breadcrumbs of a nested file"
        (contains? (caddr nested)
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

;;; No page carries a script or a frame yet (spec §9, §4.1).

(check! "page: no script, no iframe"
        (and (not (contains? code-page "<script"))
             (not (contains? code-page "<iframe"))
             (not (contains? stub-page "<script"))
             (not (contains? stub-page "<iframe"))))
