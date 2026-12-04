;;; Tests for (code-explorer main): the arguments, the file list, the
;;; pages of a run and its self-check. Writes under build/explorer-test/
;;; only.
(import (chezscheme) (code-explorer main) (code-explorer tests harness)
        (code-explorer text) (vhc std))

(define out-dir "build/explorer-test")
(define list-file "build/explorer-test/files.txt")
(define page-path (string-append out-dir "/index.html"))

;; Does str have sub in it?
(define (contains? str sub)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) #t]
        [else (loop (+ i 1))]))))

;; Does str have sub in it, from index from on: where it starts, or #f.
(define (position-of str sub from)
  (let ([n (string-length str)] [m (string-length sub)])
    (let loop ([i from])
      (cond
        [(> (+ i m) n) #f]
        [(string=? (substring str i (+ i m)) sub) i]
        [else (loop (+ i 1))]))))

;; Is any definition link on this one page empty — `<a class="refs" href="…"></a>`,
;; a link around a run with no text (spec §4.4)? A link a reader can neither see
;; nor click is worse than none. One page here, because the run writes two; the
;; guarantee over the whole run is smoke.ss's (§12).
(define (empty-refs-link? str)
  (define open "<a class=\"refs\" href=\"")
  (let loop ([from 0])
    (let ([at (position-of str open from)])
      (cond
        [(not at) #f]
        [else
         (let ([end (position-of str ">" (+ at (string-length open)))])
           (cond
             [(not end) #f]
             [(and (>= (string-length str) (+ end 5))
                   (string=? (substring str (+ end 1) (+ end 5)) "</a>")) #t]
             [else (loop (+ at 1))]))]))))

;; Is text one or more digits and nothing else?
(define (digits? text)
  (let loop ([i 0])
    (cond
      [(= i (string-length text)) (> i 0)]
      [(char-numeric? (string-ref text i)) (loop (+ i 1))]
      [else #f])))

;; Is number a number written with exactly one decimal, N.N (D36): one or
;; more digits, one dot, one digit. "1 s" and "1.23 s" are both out.
(define (one-decimal? number)
  (let ([at (position-of number "." 0)])
    (and at
         (digits? (substring number 0 at))
         (= 1 (- (string-length number) at 1))
         (digits? (substring number (+ at 1) (string-length number))))))

;; Is line the run's time line, "explorer: N.N s" (D36)? The number is read,
;; not assumed: the run's own wall time is what it reports, one decimal.
(define (time-line? line)
  (define prefix "explorer: ")
  (define suffix " s")
  (and (> (string-length line) (+ (string-length prefix) (string-length suffix)))
       (let ([have-prefix (substring line 0 (string-length prefix))]
             [have-suffix (substring line (- (string-length line)
                                             (string-length suffix))
                                     (string-length line))])
         (and (string=? have-prefix prefix)
              (string=? have-suffix suffix)
              (one-decimal?
               (substring line (string-length prefix)
                          (- (string-length line) (string-length suffix))))))))

;; The value of the attribute name in the text of an opening tag, or #f. The
;; generator writes name="value", so that spelling is the search (§4.3).
(define (attribute tag name)
  (let* ([marker (string-append " " name "=\"")]
         [at (position-of tag marker 0)])
    (and at
         (let* ([start (+ at (string-length marker))]
                [end (position-of tag "\"" start)])
           (and end (substring tag start end))))))

;; The page's use anchors, as (href title) pairs, in page order.
(define (use-links page)
  (let loop ([from 0] [found '()])
    (let ([at (position-of page "<a class=\"use" from)])
      (cond
        [(not at) (reverse found)]
        [else
         (let ([end (position-of page ">" at)])
           (if (not end)
               (reverse found)
               (let ([tag (substring page at (+ end 1))])
                 (loop (+ end 1)
                       (cons (list (attribute tag "href") (attribute tag "title"))
                             found)))))]))))

;; Is title one of the four tooltips D32 gives a name, or the one a citation of
;; a Note carries (§4.6, §7)?
(define (link-tooltip? title)
  (or (and title (string=? title "top-level: defined in this file"))
      (and title (= 0 (or (position-of title "local: bound at line " 0) -1)))
      (and title (= 0 (or (position-of title "library (" 0) -1)))
      (and title (= 0 (or (position-of title "note: defined in " 0) -1)))
      (and title (= 0 (or (position-of title "(" 0) -1)))))

;; The problems one use anchor has (§4.4, D32), as a list of words: no href,
;; no fragment, a fragment the page holds no id for, or no known tooltip.
(define (use-link-problems page link)
  (let* ([href (car link)] [title (car (cdr link))])
    (append
     (if href '() (list "no href"))
     (if (and href (position-of href "#" 0)) '() (list "no fragment"))
     (if (and href
              (not (char=? (string-ref href 0) #\#))
              (position-of href "#" 0))
         '()                                    ; another page: not read here
         (if (and href
                  (let* ([at (position-of href "#" 0)]
                         [id (substring href (+ at 1) (string-length href))])
                    (position-of page (string-append "id=\"" id "\"") 0)))
             '()
             (list "no such id")))
     (if (link-tooltip? title) '() (list "no tooltip")))))

;; The text of a file, "" if it is not there.
(define (slurp-or-empty path)
  (if (file-exists? path) (read-file->string path) ""))

;; Deletes path, and everything under it when it is a dir. Only the
;; tests' own dir goes: no test file that loads before this one writes
;; under build/explorer-test (run.ss loads them in name order, so
;; text.ss's utf8/ is written after).
(define (delete-tree! path)
  (cond
    [(not (file-exists? path)) (void)]
    [(file-directory? path)
     (for-each (lambda (child) (delete-tree! (string-append path "/" child)))
               (directory-list path))
     (delete-directory path)]
    [else (delete-file path)]))

;; Writes text to path, replacing it.
(define (spit path text)
  (call-with-output-file path (lambda (p) (put-string p text)) 'replace))

;; A scratch repo root. A run copies the style sheet and the script out of
;; code-explorer/web, so every root needs both.
(define (make-root! root)
  (ensure-directory! (string-append root "/code-explorer/web"))
  (spit (string-append root "/code-explorer/web/style.css") "/* test */\n")
  (spit (string-append root "/code-explorer/web/script.js") "// test\n")
  root)

;; The status of one main call, and the text it printed on stdout. Usage
;; and errors go to stderr and stay in the log.
(define (run-main args)
  (let ([status (box 0)])
    (let ([printed (with-output-to-string
                     (lambda () (set-box! status (main args))))])
      (values (unbox status) printed))))

;; The status of one main call and the text it printed on stderr.
(define (run-main-errors args)
  (let-values ([(err-port err-text) (open-string-output-port)])
    (let ([status (box 0)])
      (parameterize ([current-error-port err-port])
        (set-box! status (main args)))
      (values (unbox status) (err-text)))))

;;; The arguments

;; No arguments is bad usage. The usage line goes to stderr, so the
;; stdout of make explorer stays the §2 contract.
(let-values ([(status printed) (run-main '())])
  (check-equal! "main: no arguments" (list 2 "") (list status printed)))

(let-values ([(status printed) (run-main (list "a" "b"))])
  (check-equal! "main: two arguments" 2 status))

;;; The run

;; The whole output dir goes first: the checks below must not read a
;; page, a tree or a style sheet that an earlier run left there.
(delete-tree! out-dir)
(ensure-directory! out-dir)
(spit list-file "Makefile\n\nvhc/std.sls\n")

(define-values (status printed) (run-main (list "." list-file out-dir)))
(define page (slurp-or-empty page-path))

(check-equal! "main: three arguments" 0 status)
(check! "main: prints the entry page" (contains? printed page-path))
;; The count as the line it is: a substring test would pass "10 unresolved
;; names" for "0 unresolved names", and this is the only unit guard on it.
(check! "main: prints the unresolved count"
        (some? (memp (lambda (line) (string=? line "explorer: 0 unresolved names"))
                     (split-lines printed))))
;; The run says how long it took, as the one line §13's target is read off
;; (D36): a two-file run prints its own time, however small.
(check! "main: prints the run's time"
        (some? (memp time-line? (split-lines printed))))
(check! "main: writes a page" (> (string-length page) 0))
;; The list file's blank line and trailing newline are not paths.
(check! "main: counts the paths" (contains? page "<p>2 files.</p>"))
(check! "main: lists every path"
        (and (contains? page "Makefile") (contains? page "vhc/std.sls")))

;; A missing list file is an input error, not a crash: an uncaught error
;; would exit 255 and take the whole run with it.
(let-values ([(status printed)
              (run-main (list "." "build/explorer-test/no-list.txt" out-dir))])
  (check-equal! "main: a missing list file" 1 status))

;; An empty list is no run either: the entry page of a repo with no files
;; would read like a good run. The message names the list.
(spit (string-append out-dir "/empty-files.txt") "\n")
(let-values ([(status err) (run-main-errors
                            (list "." (string-append out-dir "/empty-files.txt")
                                  out-dir))])
  (check-equal! "main: an empty list file" (list 1 #t)
                (list status (contains? err "empty file list"))))

;;; What that run wrote

(define src-page (slurp-or-empty (string-append out-dir "/src/vhc/std.sls.html")))

(check-equal! "main: one page per path" (list #t #t #t)
              (list (file-exists? (string-append out-dir "/src/Makefile.html"))
                    (> (string-length src-page) 0)
                    (file-exists? (string-append out-dir "/src/vhc/std.sls.html"))))

(check! "main: the lines are anchored"
        (and (contains? src-page "id=\"L1\"") (contains? src-page "id=\"L2\"")))

(check! "main: the trees, the style sheet and the script"
        (and (file-exists? (string-append out-dir "/tree.html"))
             (contains? page "src/vhc/std.sls.html")
             (starts-with? (slurp-or-empty (string-append out-dir "/assets/style.css"))
                           "/*")
             (string=? (read-file->string "code-explorer/web/script.js")
                       (slurp-or-empty (string-append out-dir "/assets/script.js")))))

;; The sidebar is one frame per page, and the tree it frames escapes that
;; frame (spec §4.1, §4.5).
(check! "main: the sidebar is a frame and the tree escapes it"
        (and (contains? src-page "<iframe class=\"tree-frame\"")
             (contains? (slurp-or-empty (string-append out-dir "/tree.html"))
                        "target=\"_top\"")))

;;; What the run wrote for the references pages (spec §8)

;; A file with definitions has entries, so the run wrote its references page,
;; and the page's ids are the entries (refs.ss pins the markup).
(let ([refs-html (slurp-or-empty (string-append out-dir "/refs/vhc/std.sls.html"))])
  (check! "main: a references page for a file with definitions"
          (and (> (string-length refs-html) 0)
               (contains? refs-html "id=\"def:"))))

;; `Makefile` defines nothing, so it has no entries and no references page: the
;; rule is the file's, not a page per file (§8).
(check! "main: no references page for a file with none"
        (not (file-exists? (string-append out-dir "/refs/Makefile.html"))))

;;; What the run wrote for the name index (spec §8, §9)

;; The anchor of one of the file's entries, read from the references page that
;; holds it: the index's rows are those entries, so an anchor taken from
;; anywhere else could pass for one no page has. "" when the page holds none,
;; which is what the check below then fails on.
(define name-anchor
  (let* ([refs-html (slurp-or-empty (string-append out-dir "/refs/vhc/std.sls.html"))]
         [at (position-of refs-html "id=\"def:" 0)]
         [end (and at (position-of refs-html "\"" (+ at 4)))])
    (if end (substring refs-html (+ at 4) end) "")))

;; Both files, and the one row they share: the page links the definition on the
;; file's page and the entry on its references page, and the data holds the
;; path and the anchor the search box builds those two from (§8, §9). names.ss
;; pins the markup; this is the run's own two files, written or not.
(let ([names-html (slurp-or-empty (string-append out-dir "/names.html"))]
      [names-js (slurp-or-empty (string-append out-dir "/assets/names.js"))])
  (check-equal! "main: writes the name index and its data"
                (list #t #t #t #t #t)
                (list (> (string-length names-html) 0)
                      (> (string-length names-js) 0)
                      (contains? names-html
                                 (string-append "<a href=\"src/vhc/std.sls.html#"
                                                name-anchor "\">"))
                      (contains? names-html
                                 (string-append "<a href=\"refs/vhc/std.sls.html#"
                                                name-anchor "\">vhc/std.sls</a>"))
                      (contains? names-js
                                 (string-append "\"vhc/std.sls\",\""
                                                name-anchor "\"],")))))

;;; A Scheme page holds what the glue wrote (spec §4.3, §4.4, §4.6)

(check! "main: a definition's name is the anchor"
        (contains? src-page "<span class=\"tok def\" id=\"def:"))

;; And the anchor sits inside the link to the name's entry, which is its own
;; file's references page two directories up (§4.4, §8).
(check! "main: a definition's name is the link to its entry"
        (contains? src-page
                   "<a class=\"refs\" href=\"../../refs/vhc/std.sls.html#def:"))

;; A run with no text takes no link, so the page holds no empty one (§5.3, D35).
(check! "main: no definition link is empty" (not (empty-refs-link? src-page)))

;; A use inside the file is a link: to the definition's anchor, or to the
;; line that binds it. Every use anchor the page holds is one — a fragment
;; the page has an id for, and a tooltip D32 names — and there are many of
;; them: one link in a page of thousands of names would not be the glue
;; working (§4.4, D32, D36).
;; The words once each: a failure names the fault, not 200 links.
(define (words-once words)
  (fold-left (lambda (acc word)
               (if (memp (lambda (other) (string=? other word)) acc)
                   acc
                   (append acc (list word))))
             '()
             words))

(let ([links (use-links src-page)])
  (check-equal! "main: the page has many use links" #t (>= (length links) 100))
  (check-equal! "main: a use is a link" '()
                (words-once
                 (fold-left (lambda (acc link)
                              (append (use-link-problems src-page link) acc))
                            '()
                            links))))

(check! "main: the outline of a page with definitions"
        (contains? src-page "<details class=\"outline\">"))

(check! "main: the header names the library"
        (contains? src-page "<span class=\"lib\">(vhc std)</span>"))

;;; The self-check fails the run

;; A path with a "#" in it: the tree's href is written as it is, so it
;; splits at the "#" and points at no page.
(define odd-root (make-root! (string-append out-dir "/odd-root")))
(define odd-list (string-append out-dir "/odd-files.txt"))

(spit (string-append odd-root "/a#b.txt") "one\n")
(spit odd-list "a#b.txt\n")

(let-values ([(status err)
              (run-main-errors (list odd-root odd-list (string-append out-dir "/odd-out")))])
  (check-equal! "main: a dangling link fails the run" (list 1 #t #t)
                (list status
                      (contains? err "dangling link")
                      (contains? err "src/a#b.txt.html"))))

;;; A .chr file is marked up, and a broken one is the banner (spec §3, §4.3)

;; The kind's dispatch, apart from the goldens (G17, D31, G8): one .chr that
;; reads gets its token spans, and one broken on purpose gets the banner over
;; plain lines. Both in one run, because the branch is the same one.
(define chr-root (make-root! (string-append out-dir "/chr-root")))
(define chr-out (string-append out-dir "/chr-out"))
(define chr-list (string-append out-dir "/chr-files.txt"))

(spit (string-append chr-root "/a.chr") ":- module(a, [type(t/0)]).\n")
(spit (string-append chr-root "/b.chr") ":- module(b, [type(t/0)].\n")
(spit chr-list "a.chr\nb.chr\n")

;; The three markers as strings, so the checks read without nested escapes:
;; the span's class attribute, the banner's, and the row's anchor.
(define span-class (string-append "class=" (string #\") "tok "))
(define banner-class (string-append "class=" (string #\") "banner"))
(define row-anchor (string-append "id=" (string #\") "L1"))

(let-values ([(status printed) (run-main (list chr-root chr-list chr-out))])
  (let ([a (slurp-or-empty (string-append chr-out "/src/a.chr.html"))]
        [b (slurp-or-empty (string-append chr-out "/src/b.chr.html"))])
    (check-equal! "main: a .chr page is marked up" (list 0 #t #f)
                  (list status (contains? a span-class) (contains? a banner-class)))
    (check-equal! "main: a broken .chr is the banner and plain lines" (list #t #t #f)
                  (list (contains? b banner-class)
                        (contains? b row-anchor)
                        (contains? b span-class)))))

;;; A file that isn't UTF-8

(define bin-root (make-root! (string-append out-dir "/bin-root")))
(define bin-out (string-append out-dir "/bin-out"))
(define bin-list (string-append out-dir "/bin-files.txt"))

(call-with-binary-output-file
 (string-append bin-root "/bin.bin")
 (lambda (p) (put-bytevector p #vu8(255 254 0))))
(spit bin-list "bin.bin\n")

(let-values ([(status printed) (run-main (list bin-root bin-list bin-out))])
  (let ([stub (slurp-or-empty (string-append bin-out "/src/bin.bin.html"))])
    (check-equal! "main: a file that isn't UTF-8 is a stub" (list 0 #t #t #t #f)
                  (list status
                        (contains? stub "<p class=\"name\">bin.bin</p>")
                        (contains? stub "<p class=\"size\">3 bytes</p>")
                        (contains? stub "Not shown: not UTF-8 (spec §3, D21).")
                        (contains? stub "id=\"L")))))

;;; A UTF-8 file with a NUL byte, and the two pages next to it

;; A NUL byte is no text either, so a UTF-8 file that holds one gets a
;; stub too. The empty file and the one-line one next to it stay text
;; pages. The repo's own case is code-explorer/tests/fixtures/tree/nul.txt,
;; the fixture whose golden page shows this stub (spec §12).
(define nul-root (make-root! (string-append out-dir "/nul-root")))
(define nul-out (string-append out-dir "/nul-out"))
(define nul-list (string-append out-dir "/nul-files.txt"))

(call-with-binary-output-file
 (string-append nul-root "/nul.txt")
 (lambda (p) (put-bytevector p (string->utf8 (string-append "a" (string #\nul) "b\n")))))
(spit (string-append nul-root "/empty.txt") "")
(spit (string-append nul-root "/one.txt") "one\n")
(spit nul-list "nul.txt\nempty.txt\none.txt\n")

(let-values ([(status printed) (run-main (list nul-root nul-list nul-out))])
  (let ([nul (slurp-or-empty (string-append nul-out "/src/nul.txt.html"))]
        [empty (slurp-or-empty (string-append nul-out "/src/empty.txt.html"))]
        [one (slurp-or-empty (string-append nul-out "/src/one.txt.html"))])
    (check-equal! "main: a NUL byte makes a stub" (list 0 #t #t #t #f)
                  (list status
                        (contains? nul "<p class=\"name\">nul.txt</p>")
                        (contains? nul "<p class=\"size\">4 bytes</p>")
                        (contains? nul "Not shown: it holds a NUL byte (spec §3, D28).")
                        (contains? nul "id=\"L")))
    (check-equal! "main: an empty file is a text page" (list 0 #t #f)
                  (list status
                        (contains? empty "<main class=\"code\">\n</main>\n")
                        (contains? empty "id=\"L")))
    (check-equal! "main: a UTF-8 file stays text" (list #t #t #f)
                  (list (contains? one "id=\"L1\"")
                        (contains? one "<span class=\"src\">one</span>")
                        (contains? one "<main class=\"stub\">")))))
