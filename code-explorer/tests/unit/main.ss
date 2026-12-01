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
              (some? (string->number
                      (substring line (string-length prefix)
                                 (- (string-length line) (string-length suffix)))))))))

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

;;; A Scheme page holds what the glue wrote (spec §4.3, §4.4, §4.6)

(check! "main: a definition's name is the anchor"
        (contains? src-page "<span class=\"tok def\" id=\"def:"))

;; A use inside the file is a link: to the definition's anchor, or to the
;; line that binds it.
(check! "main: a use is a link"
        (or (contains? src-page "<a class=\"use\" href=\"#def:")
            (contains? src-page "<a class=\"use local\" href=\"#L")))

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
