;;; The smoke test (spec §12): one full run on this repo, through the
;;; generator that make explorer runs, into build/explorer-smoke/. It fails
;;; when git fails, when the generator fails, when a tracked file has no
;;; page, when a page belongs to no tracked file, when a page is empty, when
;;; a page's ?current= is not a link in tree.html, when the entry page's
;;; count is not the tracked files, when a tree or an asset is missing or
;;; empty, and when a `match` pattern head is not the link its name has (D44).
;;; The references pages are checked the same way and by the same rule: one per
;;; file whose page holds a definition and no other, each opening the tree at
;;; its file's page, each holding its file's definitions as its entries (§8).
;;; A definition's name is checked there too: it must be the span inside the link
;;; to its own file's entry, an entry the page itself wrote, and a link with text
;;; in it (§4.4). The name index is checked against the run and against its own
;;; search data: its rows are the entries the references pages hold, in name
;;; order, each a definition and its entry, and every page of the run links it at
;;; its own depth while the root pages link it not at all (§8, §9, D38). It
;;; prints the page count, the file count, the run time and the unresolved count
;;; on a run that passed, and the references pages', the definition links' and the
;;; name index's numbers.
;;;
;;; It reads the file list itself (git ls-files), not the Makefile's list:
;;; a smoke test that trusted that list could not catch a wrong one.
;;;
;;; Everything is local to the let: run.ss loads every test file into one
;;; process, so a top-level define here would shadow another file's.
(import (chezscheme) (code-explorer text) (code-explorer page)
        (code-explorer tests harness) (vhc match) (vhc std))

(let ()

  ;;; Where the run puts things

  ;; The run's scratch. Not build/explorer: that is make explorer's output,
  ;; and the suite must not race with a human's run (spec §2).
  (define out-dir "build/explorer-smoke")
  ;; The tracked paths, git's answer. A sibling of build/explorer-files.txt,
  ;; for the same reason: not under out-dir, which the run removes.
  (define list-file "build/explorer-smoke-files.txt")
  ;; The generator's stdout, for the checks below and the failure message.
  (define out-capture "build/explorer-smoke-out.txt")
  ;; The generator's stderr, for the failure message.
  (define err-capture "build/explorer-smoke-err.txt")
  ;; git's stderr. Not err-capture: advice about a dirty tree must not read
  ;; like the generator's last words.
  (define git-err-capture "build/explorer-smoke-git-err.txt")

  ;;; Reading

  ;; The text of path, "" when it is not there. Strict UTF-8: the generator
  ;; writes UTF-8, and anything else is a page no browser would show.
  (define (slurp path)
    (if (file-exists? path) (read-file->string path) ""))

  ;; Does str end with suffix?
  (define (ends-with? str suffix)
    (let ([len (string-length str)]
          [suffix-len (string-length suffix)])
      (and (>= len suffix-len)
           (string=? (substring str (- len suffix-len) len) suffix))))

  ;; Where sub starts in str at or after start, or #f.
  (define (position-of str sub start)
    (let ([len (string-length str)]
          [sub-len (string-length sub)])
      (let loop ([i start])
        (cond
          [(> (+ i sub-len) len) #f]
          [(string=? (substring str i (+ i sub-len)) sub) i]
          [else (loop (+ i 1))]))))

  ;; The files under path whose name ends with suffix, added to found.
  (define (walk-files path suffix found)
    (fold-left
     (lambda (found name)
       (let ([child (string-append path "/" name)])
         (cond
           [(file-directory? child) (walk-files child suffix found)]
           [(ends-with? name suffix) (cons child found)]
           [else found])))
     found
     (directory-list path)))

  ;; Every file under dir whose name ends with suffix, sorted.
  (define (files-under dir suffix)
    (if (file-exists? dir) (list-sort string<? (walk-files dir suffix '())) '()))

  ;; Is the file out-dir/name non-empty?
  (define (written? name)
    (> (string-length (slurp (string-append out-dir "/" name))) 0))

  ;; The trees, the report, the name index and the assets that are not there or
  ;; are empty (spec §4.7, §8: the report and the index are at the output root,
  ;; beside the two trees, and the search data is an asset it generates).
  (define (absent-assets)
    (filter (lambda (name) (not (written? name)))
            (list "index.html" "tree.html" "unresolved.html" "names.html"
                  "assets/style.css" "assets/script.js" "assets/names.js")))

  ;; The text of str between the first a and the next b, or "".
  (define (between str a b)
    (let* ([from (position-of str a 0)]
           [start (and from (+ from (string-length a)))])
      (if (not start)
          ""
          (let ([end (position-of str b start)])
            (if end (substring str start end) "")))))

  ;; How many times sub is in str.
  (define (count-of str sub)
    (let loop ([from 0] [n 0])
      (let ([at (position-of str sub from)])
        (cond
          [(not at) n]
          [else (loop (+ at 1) (+ n 1))]))))

  ;; The ids of a page that start with prefix, in page order: what the page
  ;; anchors, a file's page its definitions and a references page its entries
  ;; (spec §4.4, §8).
  (define (ids-of text prefix)
    (let loop ([from 0] [found '()])
      (let ([at (position-of text "id=\"" from)])
        (cond
          [(not at) (reverse found)]
          [else
           (let* ([start (+ at 4)]
                  [end (position-of text "\"" start)]
                  [id (and end (substring text start end))])
             (loop (if end end start)
                   (if (and id (starts-with? id prefix)) (cons id found) found)))]))))

  ;; How many bytes str is in UTF-8, which is what the file it is written to
  ;; holds: §13's sizes are bytes, and a character count would under-report them.
  (define (byte-length str) (bytevector-length (string->utf8 str)))

  ;; The three numbers the report's total line holds, as (total counted
  ;; unncounted), or '() when the line is not there: "N unresolved names: C
  ;; counted, U not counted." (spec §4.7, D29).
  (define (report-totals report)
    (let ([after (position-of report " unresolved names: " 0)])
      (if (not after)
          '()
          (let* ([from (+ after (string-length " unresolved names: "))]
                 [before (let loop ([i after])
                           (cond
                             [(< i 0) -1]
                             [(char=? (string-ref report i) #\>) i]
                             [else (loop (- i 1))]))]
                 [total (string->number
                         (substring report (if (< before 0) 0 (+ before 1)) after))]
                 [counted-at (position-of report " counted, " from)]
                 [counted (and counted-at
                               (string->number (substring report from counted-at)))]
                 [uncounted-at (and counted-at
                                    (position-of report " not counted."
                                                 (+ counted-at (string-length " counted, "))))]
                 [uncounted (and uncounted-at
                                 (string->number
                                  (substring report
                                             (+ counted-at (string-length " counted, "))
                                             uncounted-at)))])
            (if (and total counted uncounted)
                (list total counted uncounted)
                '())))))

  ;; The hrefs of the report's src/ links, as a list.
  (define (report-hrefs report)
    (let loop ([from 0] [found '()])
      (let ([at (position-of report "href=\"src/" from)])
        (cond
          [(not at) (reverse found)]
          [else
           (let ([start (+ at 6)])
             (let ([end (position-of report "\"" start)])
               (if end
                   (loop end (cons (substring report start end) found))
                   (reverse found))))]))))

  ;; The strings of xs that are not in have.
  (define (missing xs have)
    (let ([in-have (make-hashtable string-hash string=?)])
      (for-each (lambda (x) (hashtable-set! in-have x #t)) have)
      (filter (lambda (x) (not (hashtable-contains? in-have x))) xs)))

  ;; The value of the frame's ?current= of a page (spec §4.1), or #f.
  (define (frame-current text)
    (let* ([marker "tree.html?current="]
           [at (position-of text marker 0)])
      (and at
           (let* ([start (+ at (string-length marker))]
                  [end (position-of text "\"" start)])
             (and end (substring text start end))))))

  ;;; Following a link, as a reader does (spec §12, §4.3, D36)

  ;; The first anchor of page at or after from whose class attribute is
  ;; class, as (tag text at): the opening tag from "<a" to ">", the text
  ;; between the two tags, and where the tag starts. #f when the page has
  ;; none.
  (define (find-anchor page class from)
    (let ([at (position-of page (string-append "<a class=\"" class "\"") from)])
      (and at
           (let* ([tag-end (position-of page ">" at)]
                  [text-end (and tag-end (position-of page "</a>" tag-end))])
             (and tag-end text-end
                  (list (substring page at (+ tag-end 1))
                        (substring page (+ tag-end 1) text-end)
                        at))))))

  ;; The first anchor of page from that ok? accepts, as find-anchor's three
  ;; parts, or #f. A walk looks for the shape it needs, not for the first
  ;; anchor of a class: the page's first `a.use` is a library name.
  (define (first-anchor page class ok? from)
    (let loop ([from from])
      (let ([anchor (find-anchor page class from)])
        (cond
          [(not anchor) #f]
          [(ok? anchor) anchor]
          [else (loop (+ (car (cdr (cdr anchor))) 1))]))))

  ;; The value of the attribute name in the text of an opening tag, or #f.
  ;; The generator writes name="value", so that spelling is the search
  ;; (§4.3).
  (define (attribute tag name)
    (let* ([marker (string-append " " name "=\"")]
           [at (position-of tag marker 0)])
      (and at
           (let* ([start (+ at (string-length marker))]
                  [end (position-of tag "\"" start)])
             (and end (substring tag start end))))))

  ;; The last of markers that starts before index, or #f: the nearest one to
  ;; what the walk asks about, so the page's own order says what encloses it.
  (define (last-before page markers index)
    (define (end-of marker)
      (let loop ([from 0] [found #f])
        (let ([at (position-of page marker from)])
          (cond
            [(or (not at) (>= at index)) found]
            [else (loop (+ at 1) at)]))))
    (fold-left (lambda (latest marker)
                 (let ([at (end-of marker)])
                   (cond
                     [(not at) latest]
                     [(not latest) at]
                     [else (max latest at)])))
               #f
               markers))

  ;; The number of the page's line that index falls on: the id of the last
  ;; `<div class="line" id="L<n>">` before it (§4.3), or #f. It is
  ;; `last-before` plus a number: the same walk back to the last row, and the
  ;; n the row's own id spells.
  (define (line-of page index)
    (define marker "<div class=\"line\" id=\"L")
    (let loop ([from 0] [line #f])
      (let ([at (position-of page marker from)])
        (cond
          [(or (not at) (> at index)) line]
          [else
           (loop (+ at 1)
                 (let read ([i (+ at (string-length marker))] [n 0])
                   (let ([c (string-ref page i)])
                     (if (char-numeric? c)
                         (read (+ i 1) (+ (* n 10) (- (char->integer c) 48)))
                         n))))]))))

  ;; The row of the page's line n: its `<div class="line" id="L<n>">` to its
  ;; `</div>` (§4.3), or "" when the page has no such row.
  (define (row-of page n)
    (let* ([open (string-append "<div class=\"line\" id=\"L" (number->string n) "\">")]
           [at (position-of page open 0)])
      (and at
           (let ([end (position-of page "</div>" at)])
             (and end (substring page at end))))))

  ;; The number after prefix in str, or #f.
  (define (number-after str prefix)
    (let ([at (and str (position-of str prefix 0))])
      (and at
           (string->number (substring str (+ at (string-length prefix))
                                      (string-length str))))))

  ;; The segments of path, split on "/".
  (define (segments-of path)
    (let loop ([from 0] [start 0] [found '()])
      (cond
        [(= from (string-length path))
         (reverse (if (= start from) found (cons (substring path start from) found)))]
        [(char=? (string-ref path from) #\/)
         (loop (+ from 1) (+ from 1)
               (if (= start from) found (cons (substring path start from) found)))]
        [else (loop (+ from 1) start found)])))

  ;; The href without its #fragment, and the fragment with its "#".
  (define (href-path href)
    (let ([at (position-of href "#" 0)])
      (if at (substring href 0 at) href)))
  (define (href-fragment href)
    (let ([at (position-of href "#" 0)])
      (if at (substring href at (string-length href)) "")))

  ;; The directory part of path: everything before its last "/".
  (define (dir-of path)
    (let loop ([i (- (string-length path) 1)])
      (cond
        [(< i 0) ""]
        [(char=? (string-ref path i) #\/) (substring path 0 i)]
        [else (loop (- i 1))])))

  ;; The file a page of a path is: the path's last segment without the `.html`
  ;; every page's name ends with (§3).
  (define (page-file path)
    (let ([names (segments-of path)])
      (let ([file (list-ref names (- (length names) 1))])
        (substring file 0 (- (string-length file) (string-length ".html"))))))

  ;; The path an href of the page in page-dir opens, read as a browser reads
  ;; it: each ".." walks up one directory (§4.3). The answer is the path
  ;; under the output root, since every page is under it and no href leaves
  ;; it; a resolved path that does not start with src/ fails the check that
  ;; reads the page it names.
  (define (resolve-href page-dir href)
    (define segments
      (fold-left (lambda (stack segment)
                   (if (string=? segment "..")
                       (cdr stack)
                       (cons segment stack)))
                 (reverse (segments-of page-dir))
                 (segments-of href)))
    (fold-left (lambda (path segment)
                 (if (= 0 (string-length path))
                     segment
                     (string-append path "/" segment)))
               ""
               (reverse segments)))

  ;; Is the page whole: a document of its own, with the header that names it
  ;; and the frame that shows the tree (§4.1)? Then Back has a page to
  ;; return to, whichever page the reader came from.
  (define (whole-page? text)
    (and (starts-with? text "<!DOCTYPE html>")
         (some? (position-of text "<header class=\"head\">" 0))
         (some? (position-of text "tree.html?current=" 0))))

  ;; Is the anchor a plain navigation: no script of its own, no javascript
  ;; URL and no new frame (§4.3, D36)? The browser's Back then returns to
  ;; the page the reader was on, since the click opened nothing else.
  (define (plain-navigation? anchor)
    (let ([tag (car anchor)])
      (and (not (some? (position-of tag "onclick" 0)))
           (not (some? (position-of tag "javascript:" 0)))
           (not (some? (position-of tag "target=" 0))))))

  ;; The hrefs of tree.html that are a page of a file, as a set.
  (define (tree-links tree)
    (let ([links (make-hashtable string-hash string=?)])
      (let loop ([from 0])
        (let ([at (position-of tree "href=\"" from)])
          (cond
            [(not at) links]
            [else
             (let* ([start (+ at 6)]
                    [end (position-of tree "\"" start)])
               (if end
                   (let ([href (substring tree start end)])
                     (when (starts-with? href "src/") (hashtable-set! links href #t))
                     (loop end))
                   links))])))))

  ;; The first 5 of things, with a tail: a broken run must not print a page
  ;; of them.
  (define (brief things)
    (if (<= (length things) 5)
        things
        (append (list-head things 5)
                (list (format "... and ~a more" (- (length things) 5))))))

  ;; What a per-page check reports: () when nothing is wrong, else the count
  ;; and the first few, so a failure names what to look at.
  (define (report bad)
    (if (null? bad) '() (list (length bad) (brief bad))))

  ;; At most 20 lines of text, with a tail.
  (define (say-lines text)
    (let ([lines (split-lines text)])
      (for-each (lambda (line) (printf "  ~a\n" line))
                (if (<= (length lines) 20)
                    lines
                    (append (list-head lines 20)
                            (list (format "... and ~a more lines"
                                          (- (length lines) 20))))))))

  ;; The unresolved count main printed (spec §2), from the line
  ;; "explorer: 1234 unresolved names", or #f when no line says it. The
  ;; number is read, not assumed, so a change in the count needs no edit
  ;; here.
  (define (unresolved-count lines)
    (define suffix " unresolved names")
    (define prefix "explorer: ")
    (define suffix-len (string-length suffix))
    (let loop ([lines lines])
      (cond
        [(null? lines) #f]
        [(ends-with? (car lines) suffix)
         (let* ([line (car lines)]
                [head (substring line 0 (- (string-length line) suffix-len))])
           (and (starts-with? head prefix)
                (string->number (substring head (string-length prefix)
                                           (string-length head)))))]
        [else (loop (cdr lines))])))

  ;; A monotonic clock in milliseconds: a wall clock that NTP moves would
  ;; print a lie.
  (define (now-ms)
    (let ([t (current-time 'time-monotonic)])
      (+ (* (time-second t) 1000) (quotient (time-nanosecond t) 1000000))))

  ;; A variable the Makefile passes. Missing or empty is an error, not a
  ;; skip: a smoke test that quietly did nothing would be a check that
  ;; cannot fail.
  (define (env-var name)
    (define hint " in the environment: run make explorer-test")
    (let ([value (getenv name)])
      (cond
        [(not value) (error 'env-var (string-append "no " name hint))]
        [(= 0 (string-length value)) (error 'env-var (string-append "empty " name hint))]
        [else value])))

  ;;; The run

  ;; The old output goes first, with the recipe's own command: what the
  ;; checks below find is then this run's, never last run's. build/ is made
  ;; first: the list and the three captures go there. Gives rm's status.
  (define (clear-old-output!)
    (ensure-directory! "build")
    (system (string-append "rm -rf " out-dir)))
  ;; rm's status: the first check fails when the old output can't go.
  (define rm-status (clear-old-output!))

  ;; The tracked paths, into list-file. git's own words go to their own
  ;; file: advice about a dirty tree must not land in the list.
  ;; core.quotePath=false is the recipe's flag: git would otherwise C-quote a
  ;; path with a non-ASCII byte, and the page would take the quoted name.
  (define git-status
    (system (string-append "git -c core.quotePath=false ls-files > " list-file
                           " 2> " git-err-capture)))
  ;; The tracked paths, one per line, blank lines dropped. () when git
  ;; failed.
  (define files
    (if (= 0 git-status)
        (filter (lambda (line) (> (string-length line) 0))
                (split-lines (slurp list-file)))
        '()))

  ;; The generator's command: $(CHEZ) rebuilt from SCHEME and VHC_LIBDIRS,
  ;; capped by $(TIMEOUT) $(EXPLORER_TIMEOUT) as explorer's recipe does.
  (define command
    (string-append (env-var "TIMEOUT") " " (env-var "EXPLORER_TIMEOUT") " "
                   (env-var "SCHEME") " --libdirs '" (env-var "VHC_LIBDIRS")
                   "' --libexts .sls"
                   " --program code-explorer/bin/explore.ss . "
                   list-file " " out-dir))

  ;; The clock before the run.
  (define start (now-ms))
  ;; The run, a side effect inside this definition: it writes out-dir and
  ;; the two captures.
  (define run-status
    (system (string-append "( " command " ) > " out-capture " 2> " err-capture)))
  ;; The run's seconds. start and this are right only because internal
  ;; defines are evaluated in order.
  (define seconds (/ (- (now-ms) start) 1000.0))

  ;; The harness's failed count before this file's checks: the summary is
  ;; printed only when nothing here added to it.
  (define failed-before (test-run-failed (current-test-run)))

  ;;; What the run wrote

  ;; The page of a tracked path.
  (define (page-of path)
    (string-append out-dir "/src/" path ".html"))

  ;; The tracked paths with no page, and the pages of paths git does not
  ;; list, both ways round: spec §2's "a run rewrites the whole output".
  (define (page-drift pages)
    (define expected (list-sort string<? (map page-of files)))
    (append
     (map (lambda (path) (list "no page" path)) (missing expected pages))
     (map (lambda (path) (list "not tracked" path)) (missing pages expected))))

  ;; The line the human reads: the counts, the run's time and the
  ;; unresolved count. The over-target line tests the value printed, one
  ;; decimal, so the two can't disagree.
  (define (say-summary page-count unresolved)
    (define shown (string->number (format "~,1f" seconds)))
    (printf "explorer smoke: ~a pages, ~a files, ~,1f s, ~a unresolved\n"
            page-count (length files) seconds unresolved)
    (when (>= shown 10.0)
      (printf "explorer smoke: over the 10 s target of spec §13\n")))

  ;; A failed generator: its status, its command and its words.
  (define (say-failure)
    (printf "smoke: the generator failed: status ~a~a\n" run-status
            (if (= 124 run-status) " (timed out: EXPLORER_TIMEOUT)" ""))
    (printf "smoke: the command was:\n  ~a\n" command)
    (printf "smoke: the run's stderr:\n")
    (say-lines (slurp err-capture))
    (printf "smoke: the run's stdout:\n")
    (say-lines (slurp out-capture)))

  ;; Everything that reads what the run wrote. Gives the page count and the
  ;; unresolved count, for the summary.
  (define (check-run!)
    (define pages (files-under (string-append out-dir "/src") ".html"))
    (define tree (slurp (string-append out-dir "/tree.html")))
    (define links (tree-links tree))
    ;; One pass over the pages: their text is the expensive part, so the
    ;; per-page checks share one read — the ones below, and the references
    ;; pages' expectation, which is the files whose page holds a definition (§8).
    (define-values (empty-pages bad-currents defined)
      (let loop ([pages pages] [empty-pages '()] [bad '()] [defined '()])
        (cond
          [(null? pages) (values (reverse empty-pages) (reverse bad)
                                 (reverse defined))]
          [else
           (let* ([path (car pages)] [text (slurp path)] [current (frame-current text)]
                  [ids (ids-of text "def:")])
             (loop (cdr pages)
                   (if (= 0 (string-length text)) (cons path empty-pages) empty-pages)
                   (cond
                     [(not current) (cons (list path "no frame") bad)]
                     [(hashtable-contains? links current) bad]
                     [else (cons (list path current) bad)])
                   (if (null? ids) defined (cons (cons path ids) defined))))])))

    ;;; The references pages (spec §8)

    ;; One pass over them: each page's entries, its frame's ?current=, its rows
    ;; and its size in bytes, as the file it writes is measured on disk — the
    ;; three checks below and the numbers §13 reads.
    (define refs-pages (files-under (string-append out-dir "/refs") ".html"))

    (define-values (refs-entries refs-currents refs-rows refs-largest)
      (let loop ([rest refs-pages] [entries '()] [currents '()] [rows 0] [largest 0])
        (cond
          [(null? rest) (values (reverse entries) (reverse currents) rows largest)]
          [else
           (let* ([path (car rest)] [text (slurp path)] [current (frame-current text)])
             (loop (cdr rest)
                   (cons (cons path (ids-of text "def:")) entries)
                   (cons (cons path current) currents)
                   (+ rows (count-of text "<li><a"))
                   (max largest (byte-length text))))])))

    ;; The rule, both ways round: a references page sits at the path of the file
    ;; whose page holds a definition, one directory over (§3, §8).
    (define src-prefix (string-append out-dir "/src/"))
    (define refs-prefix (string-append out-dir "/refs/"))

    ;; The references page of a file, from its file's page path.
    (define (refs-path-of page-path)
      (string-append refs-prefix (substring page-path (string-length src-prefix)
                                             (string-length page-path))))

    ;; The file's page, from a references page's path, as a page names another:
    ;; what a frame's ?current= holds (spec §4.1).
    (define (src-name-of refs-path)
      (string-append "src/" (substring refs-path (string-length refs-prefix)
                                       (string-length refs-path))))

    ;; The same page as the run wrote it.
    (define (src-path-of refs-path)
      (string-append out-dir "/" (src-name-of refs-path)))

    ;; The `def:` ids of a file's page, as a set comparable with a references
    ;; page's: the file order of one and the markup order of the other are two
    ;; orders (§8).
    ;; The run's own list, searched by path: `assp` hands its predicate each
    ;; pair's key, which is the page path here.
    (define (definition-ids page-path)
      (let ([found (assp (lambda (path) (string=? page-path path)) defined)])
        (if found (list-sort string<? (cdr found)) '())))

    ;;; The definition links (spec §4.4, §8)

    ;; The text of the token span a definition link wraps, or #f when the link
    ;; wraps none: the run between the `<span class="tok def…">` tag and its
    ;; `</span>`. An empty run is the empty string, which no link may wrap.
    (define (span-text-of-link inner)
      (let ([gt (position-of inner ">" 0)])
        (and gt
             (starts-with? (substring inner 0 gt) "<span class=\"tok def")
             (let ([close (position-of inner "</span>" gt)])
               (and close (substring inner (+ gt 1) close))))))

    ;; How many definition links one page has, and what is wrong with them: a
    ;; link whose target is not this file's own references page, whose fragment
    ;; is no id the page wrote, or whose span is missing or empty (§4.4, §8). Each
    ;; is what the run's own self-check cannot see: it proves the href resolves,
    ;; not that the page a name links to is the name's own.
    (define (definition-links page-path text)
      (let loop ([from 0] [bad '()] [n 0])
        (let ([anchor (find-anchor text "refs" from)])
          (cond
            [(not anchor) (values n (reverse bad))]
            [else
             (let* ([tag (car anchor)]
                    [inner (car (cdr anchor))]
                    [at (car (cdr (cdr anchor)))]
                    [href (attribute tag "href")]
                    [target (and href (resolve-href (dir-of page-path)
                                                    (href-path href)))]
                    [fragment (and href (href-fragment href))]
                    [id (and fragment
                             (> (string-length fragment) 0)
                             (substring fragment 1 (string-length fragment)))]
                    [span (and href (span-text-of-link inner))])
               (loop (+ at 1)
                     (if (and target
                              (string=? target (refs-path-of page-path))
                              (some? (and id
                                          (memp (lambda (one) (string=? one id))
                                                (definition-ids page-path))))
                              span
                              (> (string-length span) 0))
                         bad
                         (cons (cons page-path (if href href "no href")) bad))
                     (+ n 1)))]))))

    ;; Every page's definition links, in one pass: the things wrong with them,
    ;; how many there are, and how many pages hold one. A page whose name is a
    ;; definition and whose run has no text holds none, so the count is the links
    ;; the pages write and not the `def:` ids they carry.
    (define-values (definition-link-problems definition-link-count
                                             definition-link-pages)
      (let loop ([rest defined] [bad '()] [total 0] [pages 0])
        (cond
          [(null? rest) (values (apply append (reverse bad)) total pages)]
          [else
           (let-values ([(count bad-here)
                         (definition-links (car (car rest)) (slurp (car (car rest))))])
             (loop (cdr rest)
                   (cons bad-here bad)
                   (+ total count)
                   (if (= 0 count) pages (+ pages 1))))])))

    ;;; The name index (spec §8, §9)

    ;; The index and the search data it writes beside the style sheet, both read
    ;; once: the checks below compare them with each other and with the run.
    (define names-page (slurp (string-append out-dir "/names.html")))
    (define names-js (slurp (string-append out-dir "/assets/names.js")))

    ;; The index's rows, in page order, each as the page wrote it: its markup
    ;; between "<tr><td>" and "</tr>". The head's row is `<tr><th>`, so it is
    ;; no row here (§8).
    (define name-rows
      (let loop ([from 0] [found '()])
        (let ([at (position-of names-page "<tr><td>" from)])
          (cond
            [(not at) (reverse found)]
            [else
             (let ([end (position-of names-page "</tr>" at)])
               (if end
                   (loop end (cons (substring names-page at (+ end 5)) found))
                   (reverse found)))]))))

    ;; The hrefs of an index row, in the order the row writes them: the
    ;; definition's and its entry's.
    (define (index-row-hrefs row)
      (let loop ([from 0] [found '()])
        (let ([at (position-of row "href=\"" from)])
          (cond
            [(not at) (reverse found)]
            [else
             (let ([end (position-of row "\"" (+ at 6))])
               (if end
                   (loop end (cons (substring row (+ at 6) end) found))
                   (reverse found)))]))))

    ;; The ids the pages wrote, by page path under the output root, as one table:
    ;; the two passes above answered this per page already — `defined` for a
    ;; file's page, `refs-entries` for its references page (§10).
    (define ids-by-page
      (let ([table (make-hashtable string-hash string=?)])
        (for-each (lambda (pair) (hashtable-set! table (car pair) (cdr pair)))
                  (append defined refs-entries))
        table))

    ;; The ids the page at rel wrote, or '() for a page no pass recorded.
    (define (ids-of-page rel)
      (let ([ids (hashtable-lookup ids-by-page (string-append out-dir "/" rel))])
        (if ids ids '())))

    ;; Do the two links of a row name one anchor the pages hold: the definition
    ;; on a file's page, and the entry on that file's references page (§8)? A row
    ;; that named two anchors, or an anchor no page wrote, would send half of
    ;; itself nowhere the other half is — in row nine thousand as in row one, so
    ;; this reads every row and no page twice.
    (define (row-lands? row)
      (let* ([hrefs (index-row-hrefs row)]
             [definition (if (pair? hrefs) (car hrefs) "")]
             [entry (if (pair? (cdr hrefs)) (car (cdr hrefs)) "")]
             [fragment (href-fragment entry)]
             [anchor (if (> (string-length fragment) 1)
                         (substring fragment 1 (string-length fragment))
                         "")]
             [definition-page (resolve-href "" (href-path definition))]
             [entry-page (resolve-href "" (href-path entry))])
        (and (= 2 (length hrefs))
             (> (string-length anchor) 0)
             (string=? fragment (href-fragment definition))
             (starts-with? definition "src/")
             (starts-with? entry "refs/")
             (some? (memp (lambda (one) (string=? one anchor))
                          (ids-of-page definition-page)))
             (some? (memp (lambda (one) (string=? one anchor))
                          (ids-of-page entry-page))))))

    ;; The row the index writes for the four fields of a data row (§8, §9): the
    ;; name links the definition on the file's page, the path links its entry on
    ;; the references page, and the kind is plain text. Both come from the root
    ;; the index stands at, so neither href is a step up, and the values go
    ;; through page.sls's own escaper: a row built here is a row that page could
    ;; have written, entity for entity.
    (define (index-row-of fields)
      (let ([name (field-of fields 0)]
            [kind (field-of fields 1)]
            [path (field-of fields 2)]
            [anchor (field-of fields 3)])
        (call-with-string-output-port
         (lambda (port)
           (put-string port "<tr><td><a href=\"")
           (put-string port (escape-text (string-append "src/" path ".html#" anchor)))
           (put-string port "\">")
           (put-string port (escape-text name))
           (put-string port "</a></td><td>")
           (put-string port kind)
           (put-string port "</td><td><a href=\"")
           (put-string port (escape-text (string-append "refs/" path ".html#" anchor)))
           (put-string port "\">")
           (put-string port (escape-text path))
           (put-string port "</a></td></tr>")))))

    ;; The nth field of a data row, or "" when the row holds fewer: a line the
    ;; parser cut short fails its check instead of stopping the suite.
    (define (field-of fields n)
      (let ([rest (list-tail fields (min n (length fields)))])
        (if (null? rest) "" (car rest))))

    ;; The rows of the search data, in file order: every line the one assignment
    ;; holds (§9). between gives "" when the file is not the one asked for, which
    ;; is what the check below then fails on.
    (define data-rows
      (filter (lambda (line) (> (string-length line) 0))
              (split-lines (between names-js "window.VHC_NAMES = [\n" "];\n"))))

    ;; The four fields of one line of the data file, read as a script's parser
    ;; reads them: a field is a quoted run, and a backslash takes the next
    ;; character as it is — `\\`, `\"` and the `\u00XX` a control character is
    ;; written as. Cutting at `","` would split a name that holds an escaped
    ;; quote, which is the one thing put-js-string! exists for (§9).
    (define (data-row-fields line)
      (let ([len (string-length line)])
        (let loop ([i 0] [inside? #f] [chars '()] [fields '()])
          (cond
            [(= i len) (reverse fields)]
            [else
             (let ([ch (string-ref line i)])
               (cond
                 [(char=? ch #\")
                  (loop (+ i 1) (not inside?) '()
                        (if inside?
                            (cons (list->string (reverse chars)) fields)
                            fields))]
                 [(not inside?) (loop (+ i 1) inside? chars fields)]
                 [(char=? ch #\\)
                  (cond
                    [(and (< (+ i 5) len) (char=? (string-ref line (+ i 1)) #\u))
                     (loop (+ i 6) inside?
                           (cons (integer->char
                                  (string->number (substring line (+ i 2) (+ i 6)) 16))
                                 chars)
                           fields)]
                    [(< (+ i 1) len)
                     (loop (+ i 2) inside? (cons (string-ref line (+ i 1)) chars) fields)]
                    [else (loop (+ i 1) inside? chars fields)])]
                 [else (loop (+ i 1) inside? (cons ch chars) fields)]))]))))

    ;; The number the index must hold: the `def:` ids of every references page,
    ;; which is the run's entry count, as §8 defines the index to be every entry.
    (define entry-count
      (fold-left (lambda (n pair) (+ n (length (cdr pair)))) 0 refs-entries))

    ;; The data file's rows, each as the four fields its line holds (§9).
    (define data-row-fields-list (map data-row-fields data-rows))

    ;; Do the names come in ascending order (§8)? Equal names are two rows of one
    ;; name, and the sort's other keys order them (names.ss). The names read here
    ;; are the search data's, which the check below proves are the page's rows: a
    ;; page's name is escaped, and `bytes&lt;?` would come before `bytes-text` for
    ;; the `&` the escaper writes, so the page's own text is no order. The first
    ;; name seeds the loop, so no value has to stand for "no name yet".
    (define (names-in-order? names)
      (match names
        [() #t]
        [(cons first rest)
         (let loop ([previous first] [rest rest])
           (cond
             [(null? rest) #t]
             [(string<=? previous (car rest)) (loop (car rest) (cdr rest))]
             [else #f]))]))

    ;; The steps from a page to the output root, as "../" taken once per
    ;; directory above it: a file's page and a references page both hang one
    ;; directory under the root, so a page's own depth is the way up.
    (define (steps-up rel)
      (fold-left (lambda (steps segment) (string-append steps "../"))
                 "" (segments-of (dir-of rel))))

    ;; The pages that link the index and do not, or do it twice (§8, D38): every
    ;; file's page and every references page carries one link, at its own depth.
    ;; Nothing else is asked of them.
    (define (index-link-problems page-paths)
      (let loop ([rest page-paths] [bad '()])
        (cond
          [(null? rest) (reverse bad)]
          [else
           (let* ([path (car rest)]
                  [rel (substring path (+ (string-length out-dir) 1)
                                  (string-length path))]
                  [up (steps-up rel)]
                  [href (string-append up "names.html")]
                  [link (string-append "<a class=\"index\" href=\"" href
                                       "\">names</a>")]
                  [seen (count-of (slurp path) link)])
             (loop (cdr rest)
                   (if (= 1 seen) bad (cons (list rel href seen) bad))))])))

    ;; The pages that load the script and do not, or load it twice, each with the
    ;; href its own depth gives; and the pages that hold the box's markup, which
    ;; is the script's to build (spec §9, D15).
    (define (script-problems page-paths)
      (let loop ([rest page-paths] [bad '()])
        (cond
          [(null? rest) (reverse bad)]
          [else
           (let* ([path (car rest)]
                  [rel (substring path (+ (string-length out-dir) 1)
                                  (string-length path))]
                  [text (slurp path)]
                  [href (string-append (steps-up rel) "assets/script.js")]
                  [link (string-append "<script src=\"" href "\"></script>")]
                  [seen (count-of text link)]
                  [boxed (some? (position-of text "class=\"box\"" 0))])
             (loop (cdr rest)
                   (if (and (= 1 seen) (not boxed))
                       bad
                       (cons (list rel href seen boxed) bad))))])))

    (define report-lines (split-lines (slurp out-capture)))
    (define unresolved (unresolved-count report-lines))
    (define entry (slurp (string-append out-dir "/index.html")))
    ;; Two pages of this repo's own run (spec §4.3, §3, D22): a Scheme page
    ;; carries token spans, and a broken one carries the banner instead.
    ;; Both checks survive T05: more classes don't remove "tok ".
    (define scheme-page
      (slurp (string-append out-dir "/src/vhc/backend/lower.sls.html")))
    (define broken-page
      (slurp (string-append out-dir
                            "/src/tests/checker/fail/syntax-read-unbalanced.sls.html")))
    ;; A .scm that doesn't read gets the banner too: the kind and the banner
    ;; are independent (spec §3, D22, D33). VHC's own fixture, read only.
    (define broken-scm-page
      (slurp (string-append out-dir
                            "/src/tests/unit/data/sigs/tables/.hidden.scm.html")))
    ;; A YCHR page, and a YCHR file broken on purpose (spec §3, §4.3, D31,
    ;; G8): the goldens draw the fixture tree, so this run is where the
    ;; classes and the banner's sentence meet this repo's own files.
    (define chr-page (slurp (string-append out-dir "/src/vhc/chr/core.chr.html")))
    (define broken-chr-page
      (slurp (string-append out-dir "/src/code-explorer/tests/fixtures/tree"
                            "/nested/broken.chr.html")))
    (define count-line
      (string-append "<p>" (number->string (length files)) " files.</p>"))
    ;; The report page (§4.7, D29) — `report` is the per-page check's — and
    ;; the three numbers its total line holds.
    (define report-page (slurp (string-append out-dir "/unresolved.html")))
    (define totals (report-totals report-page))
    ;; The three walks of the done-when (spec §12, D36), on this run's own
    ;; page: a local use to its binder's row, a top-level one to its
    ;; definition, an imported one to the other page's anchor. Each derives
    ;; its use from the page, follows it the way a browser follows a plain
    ;; href, and prints what it read; a page with no such link fails the
    ;; check below rather than passing quietly, which is the done-when.
    (define home "src/vhc/backend/lower.sls.html")

    ;; The local walk: the page's first `<a class="use local">` that leads to
    ;; another row — the first of them all is a `define`'s own parameter, on
    ;; the line it is read — its href `#L<n>`, its title
    ;; `local: bound at line <N>`, and the row it names.
    (define (away-from-own-row? anchor)
      (let* ([href (attribute (car anchor) "href")]
             [target (and href (starts-with? href "#L")
                          (string->number (substring href 2 (string-length href))))])
        (and target
             (not (= target (line-of scheme-page (car (cdr (cdr anchor)))))))))
    (define local-use (first-anchor scheme-page "use local" away-from-own-row? 0))
    (define local-href (and local-use (attribute (car local-use) "href")))
    (define local-name (and local-use (car (cdr local-use))))
    (define local-line (and local-use (line-of scheme-page (car (cdr (cdr local-use))))))
    (define local-target
      (and local-href (starts-with? local-href "#L")
           (string->number (substring local-href 2 (string-length local-href)))))
    (define local-bound
      (and local-use (number-after (attribute (car local-use) "title")
                                   "local: bound at line ")))
    (define local-row (and local-target (row-of scheme-page local-target)))

    ;; The top-level walk: the first use that is a `#def:` anchor here.
    (define (top-level-use? anchor)
      (let ([href (attribute (car anchor) "href")])
        (and href
             (starts-with? href "#def:")
             (let ([title (attribute (car anchor) "title")])
               (and title (string=? title "top-level: defined in this file"))))))
    (define top-use (first-anchor scheme-page "use" top-level-use? 0))
    (define top-name (and top-use (car (cdr top-use))))
    (define top-line (and top-use (line-of scheme-page (car (cdr (cdr top-use))))))
    (define top-href (and top-use (attribute (car top-use) "href")))
    (define top-id (and top-href (substring top-href 1 (string-length top-href))))

    ;; The imported walk: the first use whose href is another page's, its
    ;; library tooltip, and the page the href opens from this page's
    ;; directory, read as the browser reads it (§4.3).
    (define (imported-use? anchor)
      (let ([href (attribute (car anchor) "href")])
        (and href
             (not (starts-with? href "#"))
             (some? (position-of href "#" 0))
             (let ([title (attribute (car anchor) "title")])
               (and title (starts-with? title "("))))))
    (define imported-use (first-anchor scheme-page "use" imported-use? 0))
    (define imported-href (and imported-use (attribute (car imported-use) "href")))
    (define imported-name (and imported-use (car (cdr imported-use))))
    (define imported-line
      (and imported-use (line-of scheme-page (car (cdr (cdr imported-use))))))
    (define imported-target
      (and imported-href (resolve-href (dir-of home) (href-path imported-href))))
    (define imported-id
      (and imported-href (substring (href-fragment imported-href) 1
                                    (string-length (href-fragment imported-href)))))
    (define imported-page-text
      (and imported-target (slurp (string-append out-dir "/" imported-target))))

    ;; A top-level use's anchor is its name's, numbered from the second
    ;; definition of a name the file defines twice (§4.6, D32).
    (define (named-anchor? anchor name)
      (and (starts-with? anchor (string-append "def:" name))
           (or (string=? anchor (string-append "def:" name))
               (let ([n (+ (string-length name) 4)])
                 (and (> (string-length anchor) n)
                      (char=? (string-ref anchor n) #\:))))))

    ;; The three .chr walks (spec §12, §6.3, §4.4, D22): a type name into
    ;; another .chr page, a guessed link's dotted mark and its reason, and a
    ;; `use_module`'s link to the module's page. Each derives its link from the
    ;; page and prints what it read, as the three above do.

    ;; (i) A type name of one `.chr` file in another (§6.3's first step): the
    ;; first link of `ir.chr`'s page whose tooltip says `type: defined in core`
    ;; — a type of `vhc/chr/core.chr`, which stands in `ir.chr`'s own
    ;; directory. Step 2 is (iii)'s, and step 3 (ii)'s.
    (define ir-home "src/vhc/chr/ir.chr.html")
    (define ir-page (slurp (string-append out-dir "/" ir-home)))
    (define (type-of-core? anchor)
      (let ([title (attribute (car anchor) "title")])
        (and title (string=? title "type: defined in core"))))
    (define chr-type-use (first-anchor ir-page "use" type-of-core? 0))
    (define chr-type-href (and chr-type-use (attribute (car chr-type-use) "href")))
    (define chr-type-name (and chr-type-use (car (cdr chr-type-use))))
    (define chr-type-line
      (and chr-type-use (line-of ir-page (car (cdr (cdr chr-type-use))))))
    (define chr-type-target
      (and chr-type-href (resolve-href (dir-of ir-home) (href-path chr-type-href))))
    (define chr-type-id
      (and chr-type-href
           (substring (href-fragment chr-type-href) 1
                      (string-length (href-fragment chr-type-href)))))
    (define chr-type-page
      (and chr-type-target (slurp (string-append out-dir "/" chr-type-target))))

    ;; (ii) A guess (§4.4, D22): the first `use guess` of `spikes/h5-unify/
    ;; h5.chr.html` that lands on an anchor, so that the walk can check where it
    ;; goes. The page's modules and the types it takes from them live in
    ;; `checker/`, a directory the build's `.chr` groups never see from
    ;; `spikes/`, which is why the lookup had to guess — the tail of the
    ;; tooltip says so. The fixture `tests/unit/data/chr-guess/` pins the same
    ;; behaviour without a spike (chr-markup.ss), so this walk is the
    ;; end-to-end half of it.
    (define guess-home "src/spikes/h5-unify/h5.chr.html")
    (define guess-page-text (slurp (string-append out-dir "/" guess-home)))
    (define (anchored-guess? anchor)
      (let ([href (attribute (car anchor) "href")])
        (and href (starts-with? href "../../../src/checker/")
             (some? (position-of href "#def:" 0)))))
    (define chr-guess (first-anchor guess-page-text "use guess" anchored-guess? 0))
    (define chr-guess-href (and chr-guess (attribute (car chr-guess) "href")))
    (define chr-guess-name (and chr-guess (car (cdr chr-guess))))
    (define chr-guess-title (and chr-guess (attribute (car chr-guess) "title")))
    (define chr-guess-line
      (and chr-guess (line-of guess-page-text (car (cdr (cdr chr-guess))))))
    (define chr-guess-target
      (and chr-guess-href (resolve-href (dir-of guess-home) (href-path chr-guess-href))))
    (define chr-guess-page
      (and chr-guess-target (slurp (string-append out-dir "/" chr-guess-target))))
    (define chr-guess-fragment
      (and chr-guess-href (href-fragment chr-guess-href)))

    ;; (iii) A `use_module`'s module name (§4.4, §6.3): `infer.chr`'s first
    ;; import, `scheme`, whose file is `chr/scheme.chr` at the root — §6.3's
    ;; second step, and no guess.
    (define module-home "src/checker/infer.chr.html")
    (define module-page-text (slurp (string-append out-dir "/" module-home)))
    (define (module-use? anchor)
      (let ([title (attribute (car anchor) "title")])
        (and title (starts-with? title "module "))))
    (define chr-module-use (first-anchor module-page-text "use" module-use? 0))
    (define chr-module-href (and chr-module-use (attribute (car chr-module-use) "href")))
    (define chr-module-name (and chr-module-use (car (cdr chr-module-use))))
    (define chr-module-title
      (and chr-module-use (attribute (car chr-module-use) "title")))
    (define chr-module-line
      (and chr-module-use
           (line-of module-page-text (car (cdr (cdr chr-module-use))))))
    (define chr-module-target
      (and chr-module-href
           (resolve-href (dir-of module-home) (href-path chr-module-href))))
    (define chr-module-page
      (and chr-module-target (slurp (string-append out-dir "/" chr-module-target))))

    ;; (iv) and (v) The two schema walks (spec §12, §5.5, §6.4, D36): a name
    ;; §6.4 generates, on the page of a Scheme file that imports the module,
    ;; followed to the declaration of `M.chr` a browser reaches from it. (iv) is
    ;; the explorer's own schema, whose file is outside test data, so its link
    ;; carries no guess; (v) is a module of the test tree, so §6.3's third step
    ;; picked the file and the link says so (Q7).
    ;; `ir:make-top` is a constructor, and a constructor's anchor is its own
    ;; token's: `def:top:2`, not the type's `def:top`. That is why the check
    ;; below reads the element the anchor stands on, never the name searched.
    (define schema-home "src/tests/unit/ir-schema.ss.html")
    (define schema-page-text (slurp (string-append out-dir "/" schema-home)))

    ;; The name a G5 title's own words name, is what the element the link lands
    ;; on must say (§5.5, D36): `type T`, `constructor C(…) of type T`, or
    ;; `field L of constructor C`. The library tail is the page's, so it is cut
    ;; with the module's own words rather than the whole title parsed.
    (define (row-subject title module)
      (let* ([tail (string-append " in (ychr ground-types " module ")")]
             [at (position-of title tail 0)]
             [subject (if at (substring title 0 at) title)])
        (cond
          [(starts-with? subject "type ")
           (substring subject 5 (string-length subject))]
          [(starts-with? subject "constructor ")
           (substring subject 12 (position-of subject "(" 0))]
          [else
           (let ([of (position-of subject " of constructor " 0)])
             (substring subject 6 of))])))

    ;; A link of this kind tests its shape, not a name: a use that leaves the
    ;; page, lands on a `#def:` anchor, and carries G5's words with this
    ;; module's library and no guess. Which names a module mints is §6.4's, and
    ;; the three names D42 measured are pinned below as they read.
    (define (generated-use? anchor)
      (let ([href (attribute (car anchor) "href")]
            [title (attribute (car anchor) "title")])
        (and href
             (not (starts-with? href "#"))
             (some? (position-of href "#def:" 0))
             title
             (ends-with? title " in (ychr ground-types ir)")
             (not (some? (position-of title " (guess: " 0))))))
    (define schema-use (first-anchor schema-page-text "use schema" generated-use? 0))
    (define schema-href (and schema-use (attribute (car schema-use) "href")))
    (define schema-name (and schema-use (car (cdr schema-use))))
    (define schema-title (and schema-use (attribute (car schema-use) "title")))
    (define schema-line
      (and schema-use (line-of schema-page-text (car (cdr (cdr schema-use))))))
    (define schema-target
      (and schema-href (resolve-href (dir-of schema-home) (href-path schema-href))))
    (define schema-id
      (and schema-href (substring (href-fragment schema-href) 1
                                  (string-length (href-fragment schema-href)))))
    (define schema-page
      (and schema-target (slurp (string-append out-dir "/" schema-target))))

    ;; (v) The guessed one: `sh:make-point` of `tests/unit/match.ss`, whose
    ;; module's only `.chr` is under the test tree.
    (define shapes-home "src/tests/unit/match.ss.html")
    (define shapes-page-text (slurp (string-append out-dir "/" shapes-home)))
    ;; The guess's tail follows the library's words, so the title is G5's
    ;; sentence, the library, and then `(guess: …)` — the shape the check below
    ;; reads, whatever the name.
    (define (guessed-schema-use? anchor)
      (let ([href (attribute (car anchor) "href")]
            [title (attribute (car anchor) "title")])
        (and href
             (not (starts-with? href "#"))
             (some? (position-of href "#def:" 0))
             title
             (some? (position-of title " in (ychr ground-types shapes) (guess: " 0)))))
    (define shapes-use
      (first-anchor shapes-page-text "use schema guess" guessed-schema-use? 0))
    (define shapes-href (and shapes-use (attribute (car shapes-use) "href")))
    (define shapes-name (and shapes-use (car (cdr shapes-use))))
    (define shapes-title (and shapes-use (attribute (car shapes-use) "title")))
    (define shapes-line
      (and shapes-use (line-of shapes-page-text (car (cdr (cdr shapes-use))))))
    (define shapes-target
      (and shapes-href (resolve-href (dir-of shapes-home) (href-path shapes-href))))
    (define shapes-id
      (and shapes-href (substring (href-fragment shapes-href) 1
                                  (string-length (href-fragment shapes-href)))))
    (define shapes-page
      (and shapes-target (slurp (string-append out-dir "/" shapes-target))))

    ;; (vi) The report's two sections, as Q1(a) leaves them: a file that
    ;; imports a schema module whose `.chr` the repo has is counted, and one
    ;; that imports `(ychr runtime)` is not.
    (define counted-section
      (between report-page "<section class=\"counted\">" "</section>"))
    (define uncounted-section
      (between report-page "<section class=\"uncounted\">" "</section>"))

    ;; (vii) A pattern head (D44): `tests/checker/pass/match.sls`'s `sh:dot`,
    ;; `sh:circle` and `sh:point` are constructor names the module's library
    ;; offers, so each is an anchor of the page — with the class §5.5 gives a
    ;; guessed schema name — and it lands on the element of shapes.chr.html that
    ;; carries the constructor's own name. `main.sls`'s `cx:stub_content` is the
    ;; same rule on a module the run is sure of, so no guess tail.
    ;; The four heads, each as the page it is on, the name, its class and the
    ;; page it must open.
    (define head-walks
      (list (list "src/tests/checker/pass/match.sls.html" "sh:dot"
                  "use schema guess" "src/tests/unit/chr/shapes.chr.html")
            (list "src/tests/checker/pass/match.sls.html" "sh:circle"
                  "use schema guess" "src/tests/unit/chr/shapes.chr.html")
            (list "src/tests/checker/pass/match.sls.html" "sh:point"
                  "use schema guess" "src/tests/unit/chr/shapes.chr.html")
            (list "src/code-explorer/main.sls.html" "cx:stub_content"
                  "use schema" "src/code-explorer/chr/cx_page.chr.html")))

    ;; A head's link: the page it opens, the anchor it names and the words of
    ;; its tooltip, or #f for a name that is no link of that class.
    (define (head-link home name class)
      (let ([anchor (first-anchor (slurp (string-append out-dir "/" home)) class
                                  (lambda (a) (string=? (car (cdr a)) name)) 0)])
        (and anchor
             (let ([href (attribute (car anchor) "href")]
                   [title (attribute (car anchor) "title")])
               (and href title
                    (list (resolve-href (dir-of home) (href-path href))
                          (substring (href-fragment href) 1
                                     (string-length (href-fragment href)))
                          title))))))

    ;; Does that link open a `#def:` anchor of the page asked for, on an element
    ;; that carries the name the tooltip's own words name (§5.5, D36)? A .chr
    ;; declaration is written with an atom's own spelling, so the element may
    ;; hold the name in quotes: `vhc/chr/ir.chr` writes the constructor `fun` as
    ;; `'fun'`, and §6.2's rule makes that the anchor's name (§6.2, D45).
    (define (head-lands? home name class target)
      (let ([link (head-link home name class)])
        (and link
             (let* ([page (car link)]
                    [id (car (cdr link))]
                    [title (car (cdr (cdr link)))]
                    [module (between title " in (ychr ground-types " ")")]
                    [subject (row-subject title module)]
                    [target-text (slurp (string-append out-dir "/" page))])
               (and (string=? page target)
                    (string=? (substring id 0 4) "def:")
                    (or (some? (position-of target-text
                                            (string-append "id=\"" id "\">"
                                                           subject "<")
                                            0))
                        (some? (position-of target-text
                                            (string-append "id=\"" id "\">'"
                                                           subject "'<")
                                            0))))))))

    ;; The fourth walk (spec §12, §14, D48): the done-when's own four names —
    ;; `ir:make-top`, a predicate, a field accessor and a `core:nonrec` pattern
    ;; — each a `use schema` link on a Scheme page. A row is the page it is on,
    ;; the name, the link's class, the page it must open, and the anchor it must
    ;; land on: the constructor's own and not its type's.
    (define schema-walks
      (list (list "src/tests/unit/ir-schema.ss.html" "ir:make-top" "use schema"
                  "src/vhc/chr/ir.chr.html" "def:top:2")
            (list "src/tests/unit/ir-schema.ss.html" "ir:fun?" "use schema"
                  "src/vhc/chr/ir.chr.html" "def:fun")
            (list "src/tests/unit/ir-schema.ss.html" "ir:top-rhs" "use schema"
                  "src/vhc/chr/ir.chr.html" "def:top-rhs")
            (list "src/tests/unit/lower.ss.html" "core:nonrec" "use schema"
                  "src/vhc/chr/core.chr.html" "def:nonrec")))

    ;; The anchor a row names, on the text of the page it is on: the first of
    ;; the row's class whose own text is the row's name, or #f.
    (define (walk-anchor page-text row)
      (first-anchor page-text (car (cdr (cdr row)))
                    (lambda (a) (string=? (car (cdr a)) (car (cdr row))))
                    0))

    ;; One row's answer (§12, D48): `head-lands?` on its four arguments, the
    ;; row's own anchor in the link's fragment, and the two things §12 says of
    ;; every walk — a plain navigation into a page that is a document of its
    ;; own.
    (define (done-when-lands? row)
      (let* ([page-text (slurp (string-append out-dir "/" (car row)))]
             [anchor (walk-anchor page-text row)]
             [target (car (cdr (cdr (cdr row))))])
        (and (apply head-lands? (list-head row 4))
             (some? anchor)
             (string=? (href-fragment (attribute (car anchor) "href"))
                       (string-append "#" (car (cdr (cdr (cdr (cdr row)))))))
             (plain-navigation? anchor)
             (whole-page? (slurp (string-append out-dir "/" target))))))

    ;; The fifth walk (spec §12, §14, X3): from a constructor in `ir.chr` to the
    ;; Scheme uses of it. A row is the page the constructor is declared on, its
    ;; name, the anchor its own entry carries — the constructor's `def:top:2` and
    ;; not the type's `def:top` (D48) — and the Scheme page a row of the entry must
    ;; lead into. The run writes that entry on the file's references page (§8).
    (define constructor-walks
      (list (list "src/vhc/chr/ir.chr.html" "top" "def:top:2"
                  "src/tests/unit/ir-schema.ss.html")))

    ;; The first anchor of page from that ok? accepts, whatever its class: a
    ;; references row writes a plain `<a href>` and no class at all (§8). The same
    ;; three parts find-anchor gives.
    (define (first-link page ok? from)
      (let loop ([from from])
        (let ([at (position-of page "<a href=\"" from)])
          (cond
            [(not at) #f]
            [else
             (let* ([tag-end (position-of page ">" at)]
                    [text-end (and tag-end (position-of page "</a>" tag-end))])
               (if (and tag-end text-end)
                   (let ([anchor (list (substring page at (+ tag-end 1))
                                       (substring page (+ tag-end 1) text-end)
                                       at)])
                     (if (ok? anchor) anchor (loop (+ at 1))))
                   #f))]))))

    ;; The references page of a page under src/, from its own name: the run writes
    ;; `refs/` where the page has `src/`, one name for the same file (§8).
    (define (refs-of page-name)
      (string-append "refs/"
                     (substring page-name 4 (- (string-length page-name) 5))
                     ".html"))

    ;; The text of one entry of a references page, from the heading that holds the
    ;; anchor to the next entry's heading: the rows inside it are that entry's own,
    ;; so a row of another entry cannot answer for it (§8).
    (define (refs-entry-text refs-text id)
      (let ([at (position-of refs-text (string-append "id=\"" id "\"") 0)])
        (and at
             (let ([next (position-of refs-text "<h2 id=\"" (+ at 1))])
               (substring refs-text at (or next (string-length refs-text)))))))

    ;; The first row of an entry that leads into page, read as a browser reads it
    ;; from the references page's own directory, or #f (§8, §4.3).
    (define (entry-row entry refs-page page)
      (first-link entry
                  (lambda (anchor)
                    (let ([href (attribute (car anchor) "href")])
                      (and href
                           (string=? (resolve-href (dir-of refs-page) (href-path href))
                                     page))))
                  0))

    ;; One row of the constructor walk (§12, §14): the constructor's own name is a
    ;; link to its entry, the entry holds the anchor, and a row of that entry leads
    ;; into the Scheme page at a line that holds the name. Plain navigations into
    ;; whole pages, as §12 asks of every walk.
    (define (constructor-lands? row)
      (let* ([home (car row)]
             [name (car (cdr row))]
             [id (car (cdr (cdr row)))]
             [use-page (car (cdr (cdr (cdr row))))]
             [page-text (slurp (string-append out-dir "/" home))]
             [link (first-anchor
                    page-text "refs"
                    (lambda (anchor)
                      (some? (position-of (car (cdr anchor))
                                          (string-append "id=\"" id "\"") 0)))
                    0)]
             [href (and link (attribute (car link) "href"))]
             [refs-page (and href (resolve-href (dir-of home) (href-path href)))]
             [refs-text (and refs-page (slurp (string-append out-dir "/" refs-page)))]
             [entry (and refs-text (refs-entry-text refs-text id))]
             [use-link (and entry (entry-row entry refs-page use-page))]
             [use-text (and use-link (slurp (string-append out-dir "/" use-page)))]
             [row-href (and use-link (attribute (car use-link) "href"))]
             [line (and row-href (number-after (href-fragment row-href) "#L"))]
             [line-text (and use-text line (row-of use-text line))])
        (and (some? link)
             (some? href)
             (some? refs-page)
             (plain-navigation? link)
             (string=? refs-page (refs-of home))
             (string=? (href-fragment href) (string-append "#" id))
             (some? refs-text)
             (whole-page? refs-text)
             (some? entry)
             (some? use-link)
             (plain-navigation? use-link)
             line
             (some? line-text)
             (some? (position-of line-text name 0))
             (some? use-text)
             (whole-page? use-text))))

    ;; The sixth walk (spec §12, §14, X3): a `See Note [...]` comment links to the
    ;; Note. `ast.sls` spells the title over two lines — `See Note [AST` and then
    ;; `diags]` — so the citation's own text is the part on its first line and the
    ;; rest is text, while the anchor holds the title joined (§7, T05). A row is
    ;; the page, the words the first line writes, the anchor it must reach, and the
    ;; title the Note's own element holds.
    (define citation-walks
      (list (list "src/checker/ast.sls.html" "Note [AST" "def:AST%20diags"
                  "Note [AST diags]")))

    ;; One row of the citation walk: the comment's citation is a link whose own
    ;; text is the first line's part, its href is the Note's anchor on this page —
    ;; a Note in the file that cites it is a bare fragment (§7, T03) — and the
    ;; element that anchor names holds the title the two lines spell.
    (define (citation-lands? row)
      (let* ([home (car row)]
             [words (car (cdr row))]
             [id (car (cdr (cdr row)))]
             [title (car (cdr (cdr (cdr row))))]
             [page-text (slurp (string-append out-dir "/" home))]
             [link (first-anchor
                    page-text "use"
                    (lambda (anchor)
                      (let ([href (attribute (car anchor) "href")])
                        (and href
                             (string=? (car (cdr anchor)) words)
                             (string=? (href-path href) "")
                             (string=? (href-fragment href)
                                       (string-append "#" id)))))
                    0)])
        (and (some? link)
             (plain-navigation? link)
             (whole-page? page-text)
             (some? (position-of page-text
                                 (string-append "id=\"" id "\">" title "<") 0)))))

    ;; Do all the rows of a walk answer? One bad row fails the walk, so a row added
    ;; to a walk is a row that is checked: a walk that read its first row alone
    ;; could not fail on the rest.
    (define (all-rows? lands? rows)
      (let loop ([rest rows])
        (cond
          [(null? rest) #t]
          [(lands? (car rest)) (loop (cdr rest))]
          [else #f])))

    ;; YCHR's Notes (§7, T07): the words a `%` line holds alone are a
    ;; definition, so the title is anchored inside a link to its references
    ;; entry, as a type's own name is, and a citation of it is a link to the
    ;; anchor the run minted — in its own file, and from another language's page
    ;; three directories away.
    (define ty-chr-page (slurp (string-append out-dir "/src/checker/ty.chr.html")))
    (define (note-title? anchor)
      (some? (position-of (car (cdr anchor)) ">Note [Type variables]<" 0)))
    (define ty-note (first-anchor ty-chr-page "refs" note-title? 0))
    (define ty-note-href (and ty-note (attribute (car ty-note) "href")))
    (define ty-refs-page
      (and ty-note-href
           (slurp (string-append out-dir "/"
                                 (resolve-href (dir-of "src/checker/ty.chr.html")
                                               (href-path ty-note-href))))))
    (define (own-note-use? anchor)
      (let ([href (attribute (car anchor) "href")]
            [title (attribute (car anchor) "title")])
        (and href title
             (string=? href "#def:Type%20variables")
             (string=? title "note: defined in this file"))))
    (define ty-cite (first-anchor ty-chr-page "use" own-note-use? 0))
    ;; A `.chr` Note is named by its module on both halves (§4.6, G5, T07's
    ;; decision 5): `ir.chr` declares `ir`, and its page says so too.
    (define (chr-note-use? anchor)
      (let ([href (attribute (car anchor) "href")]
            [title (attribute (car anchor) "title")])
        (and href title
             (some? (position-of href ".chr.html#" 0))
             (starts-with? title "note: defined in ir"))))
    (define scm-chr-cite (first-anchor scheme-page "use guess" chr-note-use? 0))
    (define scm-chr-href (and scm-chr-cite (attribute (car scm-chr-cite) "href")))
    (define scm-chr-page
      (and scm-chr-href
           (slurp (string-append out-dir "/"
                                 (resolve-href (dir-of home)
                                               (href-path scm-chr-href))))))

    ;; A goal its own file declares (spec §12, §14, X4, §6.3): `infer.chr`'s
    ;; `groups` rule is `groups @ infer_groups(Self, Gs) <=> env([]),
    ;; next_id(0), infer_each(Self, Gs).`, and each of its goals names a
    ;; constraint that same file declares, so each is a link to this page's own
    ;; `#def:` anchor and no other page's (§4.4). The walk reads the link of the
    ;; rule's first goal, `env`, and holds it to the line and the anchor it must
    ;; have: a page that moved the goal, or a link that led elsewhere, fails
    ;; here rather than passing on whatever it found.
    (define goal-home "src/checker/infer.chr.html")
    (define goal-page-text (slurp (string-append out-dir "/" goal-home)))
    ;; The link a name is on a page: the `use` whose own text is the name, in a
    ;; rule's body, whose tooltip opens with a constraint's row — or #f. Both
    ;; goal walks below read one; they differ in the file they expect it to
    ;; reach.
    (define (goal-anchor page name)
      (first-anchor page "use"
                    (lambda (anchor)
                      (let ([title (attribute (car anchor) "title")])
                        (and (string=? (car (cdr anchor)) name)
                             title
                             (starts-with? title "constraint ")
                             (goal-of-body? page anchor))))
                    0))

    ;; Does the anchor stand in a rule's body: does the arrow that opens a body
    ;; come before it, with no clause's end in between (§6.1, §6.3)? A rule's
    ;; head stands before its arrow and is a name site of its own, so a walk
    ;; that took the page's first `#def:` link would read a head and call it a
    ;; goal. The arrows are `<=>`, `==>` and `->`, which a page writes escaped,
    ;; and a simpagation rule's `\`; a clause ends with the `.` the page writes
    ;; plain, so each is found by its own text. Neither is the line's: a body
    ;; may open on one line and go on over the next, as `checker.chr`'s
    ;; `check_library` rule does.
    (define (goal-of-body? page anchor)
      (let* ([at (car (cdr (cdr anchor)))]
             [arrow (last-before page
                                 (list "&lt;=&gt;" "==&gt;"
                                       "operator\">-&gt;<" "operator\">\\<")
                                 at)]
             [end (last-before page (list ".</span></div>") at)])
        (and arrow (or (not end) (> arrow end)))))

    ;; The markup a page writes a definition's name in: where the anchor's id
    ;; and the name stand, for the position of that text, or #f (§4.3).
    (define (element-of page id name)
      (position-of page (string-append "id=\"" id "\">" name "<") 0))

    ;; The `NAME/ARITY` a `def:` anchor holds (§4.4, §6.2).
    (define (anchor-label id)
      (substring id (string-length "def:") (string-length id)))

    ;; The module of a `MOD:NAME/ARITY` name (§6.5) and the `NAME/ARITY` it
    ;; holds, one cut of the same colon: `checker:check_library/4` gives
    ;; `checker` and `check_library/4`. A short name has no module, and is its
    ;; own label.
    (define (name-module name)
      (let ([at (position-of name ":" 0)])
        (if at (substring name 0 at) "")))
    (define (name-label name)
      (let ([module (name-module name)])
        (if (> (string-length module) 0)
            (substring name (+ (string-length module) 1)
                      (string-length name))
            name)))
    ;; The name of a label's `NAME/ARITY`, which a declaration's element
    ;; carries (§6.2): `env/1` gives `env`.
    (define (label-name label)
      (let ([at (position-of label "/" 0)])
        (if at (substring label 0 at) label)))

    (define own-goal-name "env")
    (define own-goal-id "def:env/1")
    (define own-goal (goal-anchor goal-page-text own-goal-name))
    (define own-goal-href (and own-goal (attribute (car own-goal) "href")))
    (define own-goal-title (and own-goal (attribute (car own-goal) "title")))
    (define own-goal-line
      (and own-goal (line-of goal-page-text (car (cdr (cdr own-goal))))))
    (define own-goal-element
      (element-of goal-page-text own-goal-id own-goal-name))

    ;; Has the link the shape §4.4 and §6.3 give a goal of this file: a bare
    ;; fragment of the page, the constraint's own tooltip with the anchor's
    ;; label in it, and the name on the element that anchor stands on?
    (define (own-goal-lands?)
      (and (some? own-goal)
           own-goal-line
           ;; The rule's first goal, on the line it is written on.
           (= own-goal-line 575)
           (string=? (href-path own-goal-href) "")
           (string=? (href-fragment own-goal-href)
                     (string-append "#" own-goal-id))
           (string=? own-goal-title
                     (string-append "constraint " (anchor-label own-goal-id)
                                    ": defined in this file"))
           (some? own-goal-element)
           (whole-page? goal-page-text)
           (plain-navigation? own-goal)))

    ;; A goal another module declares (spec §12, §14, X4, §6.3): `checker.chr`'s
    ;; `check_library` rule opens with `infer_groups/2`, declared in
    ;; `infer.chr`, so its link leaves the page and its href is that file read
    ;; from this page's own directory (§4.3, D45). The walk reads the link, as
    ;; the one above does, and holds it to the page and the anchor it must
    ;; reach.
    (define other-goal-home "src/checker/checker.chr.html")
    (define other-goal-page-text
      (slurp (string-append out-dir "/" other-goal-home)))

    ;; The module a `.chr` goal's tooltip names, after `: defined in ` (§4.6):
    ;; `constraint infer_groups/2: defined in infer` gives `infer`. A tooltip
    ;; without the phrase names no module, and answers "".
    (define (goal-module title)
      (let ([at (position-of title ": defined in " 0)])
        (if at
            (substring title (+ at (string-length ": defined in "))
                      (string-length title))
            "")))

    (define other-goal-name "infer_groups")
    (define other-goal-id "def:infer_groups/2")
    (define other-goal-target "src/checker/infer.chr.html")
    (define other-goal (goal-anchor other-goal-page-text other-goal-name))
    (define other-goal-href
      (and other-goal (attribute (car other-goal) "href")))
    (define other-goal-title
      (and other-goal (attribute (car other-goal) "title")))
    (define other-goal-line
      (and other-goal
           (line-of other-goal-page-text (car (cdr (cdr other-goal))))))
    (define other-goal-landed
      (and other-goal-href
           (resolve-href (dir-of other-goal-home) (href-path other-goal-href))))
    ;; The page the href opens, and the name on the element its anchor stands
    ;; on (§4.3, §4.4).
    (define other-goal-target-text
      (slurp (string-append out-dir "/" other-goal-target)))
    (define other-goal-element
      (element-of other-goal-target-text other-goal-id other-goal-name))

    ;; Has the link the shape another module's declaration gets: the page the
    ;; href opens is the one the tooltip names (§6.3), read from this page's
    ;; directory (§4.3), and the fragment is the anchor the name stands on.
    (define (other-goal-lands?)
      (and (some? other-goal)
           other-goal-line
           (= other-goal-line 27)
           (some? other-goal-href)
           (string=? other-goal-landed other-goal-target)
           (string=? (page-file other-goal-target)
                     (string-append (goal-module other-goal-title) ".chr"))
           (string=? (href-fragment other-goal-href)
                     (string-append "#" other-goal-id))
           (starts-with? other-goal-title
                         (string-append "constraint "
                                        (anchor-label other-goal-id)
                                        ": defined in "))
           (some? other-goal-element)
           (whole-page? other-goal-target-text)
           (plain-navigation? other-goal)))

    ;; A program's names (spec §12, §14, X4, §6.5): a `(ychr generated P)`
    ;; import brings a Scheme file each exported constraint as `MOD:NAME/ARITY`,
    ;; whose link lands on the declaration's anchor in `MOD`'s own file, and the
    ;; maker `P`, whose link is `P.chr`'s page and no anchor of it, a maker
    ;; being no declaration of any file (§4.4). `session.sls` imports the
    ;; program in an `only` form written over two lines, and uses the same two
    ;; names again in its own body lower down.
    (define program-home "src/checker/session.sls.html")
    (define program-page-text (slurp (string-append out-dir "/" program-home)))
    ;; The program's own file: the page the maker opens, and the file the
    ;; constraint's module is named after (§6.5). One page for both halves.
    (define program-file "src/checker/checker.chr.html")
    (define program-file-text (slurp (string-append out-dir "/" program-file)))

    ;; The library a program's tooltip names: `… in (ychr generated P)` (§6.5).
    (define (program-of title)
      (between title "(ychr generated " ")"))

    ;; Does line stand on the import itself: on the row that spells
    ;; `(ychr generated P)`, or on the row the form goes on to, since the `only`
    ;; form of `session.sls` takes two. A body's use of the same name stands in
    ;; a `define`, and the row above it holds no such words.
    (define (import-row? page library line)
      (define (holds? n)
        (let ([row (and n (> n 0) (row-of page n))])
          (and row
               (some? (position-of row
                                   (string-append "(ychr generated "
                                                  library ")")
                                   0)))))
      (or (holds? line) (holds? (- line 1))))

    ;; Is the anchor a name a program's import brings in: a `use schema` whose
    ;; tooltip opens with the word the library gives it, `program` or
    ;; `constraint`, and which stands on the import's own rows (§4.6, §6.5)?
    (define (program-use? page word anchor)
      (let ([title (attribute (car anchor) "title")])
        (and title
             (starts-with? title (string-append word " "))
             (import-row? page (program-of title)
                          (line-of page (car (cdr (cdr anchor))))))))

    (define program-maker
      (first-anchor program-page-text "use schema"
                    (lambda (anchor)
                      (program-use? program-page-text "program" anchor))
                    0))
    (define program-maker-name (and program-maker (car (cdr program-maker))))
    (define program-maker-title
      (and program-maker (attribute (car program-maker) "title")))
    (define program-maker-href
      (and program-maker (attribute (car program-maker) "href")))
    ;; The fragment a whole page's link has not got (§4.4), and the page it
    ;; names, read from this page's own directory (§4.3).
    (define program-maker-fragment
      (and program-maker-href (href-fragment program-maker-href)))
    (define program-maker-target
      (and program-maker-href
           (resolve-href (dir-of program-home) (href-path program-maker-href))))
    (define program-maker-line
      (and program-maker
           (line-of program-page-text (car (cdr (cdr program-maker))))))

    ;; §14's own name, `checker:check_library/4`, the one the import writes with
    ;; its `MOD:` (§6.5). The walk names it rather than taking the import's
    ;; first one: `sigs:tell_sigs/1` is the library's too, a line earlier.
    (define program-constraint
      (first-anchor program-page-text "use schema"
                    (lambda (anchor)
                      (and (program-use? program-page-text "constraint" anchor)
                           (string=? (car (cdr anchor))
                                     "checker:check_library/4")))
                    0))
    (define program-constraint-name
      (and program-constraint (car (cdr program-constraint))))
    (define program-constraint-title
      (and program-constraint (attribute (car program-constraint) "title")))
    (define program-constraint-href
      (and program-constraint (attribute (car program-constraint) "href")))
    ;; The anchor its href names, without the `#`, and the label the name and
    ;; the anchor hold in common (§4.4, §6.5).
    (define program-constraint-id
      (and program-constraint-href
           (substring (href-fragment program-constraint-href) 1
                      (string-length (href-fragment program-constraint-href)))))
    (define program-constraint-label
      (and program-constraint-name (name-label program-constraint-name)))
    (define program-constraint-target
      (and program-constraint-href
           (resolve-href (dir-of program-home)
                         (href-path program-constraint-href))))
    (define program-constraint-line
      (and program-constraint
           (line-of program-page-text (car (cdr (cdr program-constraint))))))
    (define program-constraint-element
      (and program-constraint-label
           (element-of program-file-text
                       (string-append "def:" program-constraint-label)
                       (label-name program-constraint-label))))

    ;; A body's variables (spec §9's bullet on occurrences, §6.3, Q1(a)): a page
    ;; writes each occurrence as `<span class="tok variable" data-occ="N">`, N
    ;; the clause the script marks a name's runs together by (Note [A clause and
    ;; its variables] in (code-explorer chr-decl)), and a variable is no link.
    ;; The runs are `infer.chr`'s page, the one the walk above reads: it is
    ;; where a name of one clause is a name of another's too.
    (define (occurrence-runs page)
      (define marker "<span class=\"tok variable\" data-occ=\"")
      (let loop ([from 0] [found '()])
        (let ([at (position-of page marker from)])
          (cond
            [(not at) (reverse found)]
            [else
             (let* ([start (+ at (string-length marker))]
                    [end (position-of page "\"" start)]
                    [text-start (and end (+ end 2))]
                    [text-end (and text-start
                                   (position-of page "</span>" text-start))])
               ;; The generator closes every span it opens, so the second arm is
               ;; a page it did not write: the walk ends there rather than read
               ;; past the break, and the runs it has found stand.
               (if (and end text-start text-end)
                   (loop text-end
                         (cons (list (substring page text-start text-end)
                                     (string->number (substring page start end))
                                     at)
                               found))
                   (reverse found)))]))))

    ;; The first two runs of a page that collide, as a pair, or #f: one pass,
    ;; keyed by what the caller groups a run by and told what a collision is, so
    ;; that one loop answers both questions below.
    (define (two-runs runs key collide?)
      (define seen (make-hashtable string-hash string=?))
      (let loop ([rest runs])
        (cond
          [(null? rest) #f]
          [else
           (let* ([run (car rest)]
                  [by (key run)]
                  [first-run (and by (hashtable-lookup seen by))])
             (cond
               ;; A run with no key is grouped with nothing, and is no first
               ;; run of anything either.
               [(not by) (loop (cdr rest))]
               [(not first-run)
                (hashtable-set! seen by run)
                (loop (cdr rest))]
               [(collide? first-run run) (list first-run run)]
               [else (loop (cdr rest))]))])))

    (define occ-page goal-page-text)
    (define occ-runs (occurrence-runs occ-page))
    ;; The group: one name twice in one clause. Its key is the name and the
    ;; clause, so the pair the loop hands back is that name in that clause.
    (define occ-group
      (two-runs occ-runs
                (lambda (run)
                  (let ([clause (car (cdr run))])
                    (and clause
                         (string-append (car run) "/"
                                        (number->string clause)))))
                (lambda (first-run mate) #t)))
    ;; The same name in two clauses: the page's own proof that the number is the
    ;; clause's and not one per name, which a constant would satisfy.
    (define occ-apart
      (two-runs occ-runs
                (lambda (run) (and (car (cdr run)) (car run)))
                (lambda (first-run mate)
                  (not (= (car (cdr first-run)) (car (cdr mate)))))))
    (define occ-name (and occ-group (car (car occ-group))))
    (define occ-clause (and occ-group (car (cdr (car occ-group)))))
    ;; The clause the same name stands in elsewhere on the page, or #f: the
    ;; fact that says the number is the clause's.
    (define occ-elsewhere (and occ-apart (car (cdr occ-apart))))
    (define occ-elsewhere-clause
      (and occ-elsewhere (car (cdr occ-elsewhere))))
    ;; A variable is no link (§6.3): no anchor of the name anywhere on the page,
    ;; neither one of its own (`>NAME</a>`) nor one wrapped round a run, in the
    ;; clause the runs were read from or in any other.
    (define occ-anchor-at
      (and occ-name
           (position-of occ-page (string-append ">" occ-name "</a>") 0)))
    (define occ-wrapped-at
      (and occ-name
           (position-of occ-page (string-append ">" occ-name "</span></a>") 0)))

    ;; A name the language has is plain text in a body (spec §6.3's miss rule,
    ;; §4.7): `infer.chr` imports `lists`, so `length/1` is that library's name
    ;; and the page draws it as the source spells it — no span, no class and no
    ;; link. The needle is the name and its own parenthesis, and nothing after
    ;; it: what stands there is the argument's markup, which is another check's
    ;; business (a variable's span, a link's, or plain text), and this check
    ;; must not redden for one of those.
    (define plain-length-at (position-of occ-page "(length(" 0))
    ;; A marked run of the name, whatever its class: the page writes the name's
    ;; text between a tag's `>` and its `<` (§4.3).
    (define marked-length-at (position-of occ-page ">length<" 0))
    ;; The typo is another file's: no page of this repo shows a plain built-in
    ;; beside a name nothing owns. `warn.chr`'s `foo` is no constructor of its
    ;; module, so the page marks it unresolved (§4.7) and the report counts it,
    ;; with a row of its own in the counted section.
    (define typo-home "src/tests/unit/data/chr-warn/warn.chr.html")
    (define typo-page (slurp (string-append out-dir "/" typo-home)))
    (define typo-at
      (position-of typo-page "<span class=\"tok unresolved\">foo</span>" 0))
    (define typo-row-at (position-of counted-section ">foo</a>" 0))

    (printf "smoke: the local walk: ~a line ~a, ~a -> #L~a\n"
            home local-line local-name local-target)
    (printf "smoke: the top-level walk: ~a line ~a, ~a -> ~a\n"
            home top-line top-name top-href)
    (printf "smoke: the imported walk: ~a line ~a, ~a -> ~a (~a)\n"
            home imported-line imported-name imported-target imported-id)
    (for-each
     (lambda (walk)
       (let ([link (head-link (car walk) (car (cdr walk)) (car (cdr (cdr walk))))])
         (printf "smoke: the pattern head walk: ~a ~a -> ~a (~a)\n"
                 (car walk) (car (cdr walk))
                 (if link (car link) "nothing")
                 (if link (car (cdr link)) "nothing"))))
     head-walks)
    (printf "smoke: the .chr type walk: ~a line ~a, ~a -> ~a (~a)\n"
            ir-home chr-type-line chr-type-name chr-type-target chr-type-id)
    (printf "smoke: the .chr guess walk: ~a line ~a, ~a -> ~a, ~a\n"
            guess-home chr-guess-line chr-guess-name chr-guess-target
            chr-guess-title)
    (printf "smoke: the module walk: ~a line ~a, ~a -> ~a (\"~a\")\n"
            module-home chr-module-line chr-module-name chr-module-target
            chr-module-title)
    (printf "smoke: the schema walk: ~a line ~a, ~a -> ~a (~a, \"~a\")\n"
            schema-home schema-line schema-name schema-target schema-id schema-title)
    (printf "smoke: the schema guess walk: ~a line ~a, ~a -> ~a (~a, \"~a\")\n"
            shapes-home shapes-line shapes-name shapes-target shapes-id shapes-title)
    (for-each
     (lambda (row)
       (let* ([page-text (slurp (string-append out-dir "/" (car row)))]
              [anchor (walk-anchor page-text row)]
              [link (head-link (car row) (car (cdr row)) (car (cdr (cdr row))))])
         (printf "smoke: the done-when walk: ~a, ~a line ~a -> ~a (~a, \"~a\")\n"
                 (car (cdr row)) (car row)
                 (if anchor (line-of page-text (car (cdr (cdr anchor)))) "nothing")
                 (if link (car link) "nothing")
                 (if link (car (cdr link)) "nothing")
                 (if link (car (cdr (cdr link))) "nothing"))))
     schema-walks)
    (for-each
     (lambda (row)
       (let* ([page-text (slurp (string-append out-dir "/" (car row)))]
              [link (first-anchor
                     page-text "refs"
                     (lambda (anchor)
                       (some? (position-of (car (cdr anchor))
                                           (string-append "id=\""
                                                          (car (cdr (cdr row)))
                                                          "\"") 0)))
                     0)]
              [href (and link (attribute (car link) "href"))])
         (printf "smoke: the constructor walk: ~a, ~a -> ~a (~a)\n"
                 (car row) (car (cdr row))
                 (if href (resolve-href (dir-of (car row)) (href-path href)) "nothing")
                 (if href (href-fragment href) "nothing"))))
     constructor-walks)
    (for-each
     (lambda (row)
       (let* ([page-text (slurp (string-append out-dir "/" (car row)))]
              [link (first-anchor page-text "use"
                                  (lambda (anchor)
                                    (string=? (car (cdr anchor)) (car (cdr row))))
                                  0)]
              [href (and link (attribute (car link) "href"))])
         (printf "smoke: the citation walk: ~a, ~a -> ~a\n"
                 (car row) (car (cdr row)) (if href href "nothing"))))
     citation-walks)

    (printf "smoke: the goal walk: ~a line ~a, ~a -> ~a (~a, name at ~a)\n"
            goal-home own-goal-line own-goal-name own-goal-href own-goal-id
            own-goal-element)
    (printf "smoke: the goal walk, another file: ~a line ~a, ~a -> ~a\n"
            other-goal-home other-goal-line other-goal-name other-goal-landed)
    (printf "smoke: the goal walk, another file: ~a, name at ~a\n"
            other-goal-id other-goal-element)
    (printf "smoke: the program's name: ~a line ~a, ~a -> ~a (~a, name at ~a)\n"
            program-home program-constraint-line program-constraint-name
            program-constraint-target program-constraint-id
            program-constraint-element)
    (printf "smoke: the program's maker: ~a line ~a, ~a -> ~a (\"~a\")\n"
            program-home program-maker-line program-maker-name
            program-maker-target program-maker-fragment)
    (printf "smoke: the variable runs: ~a runs on ~a, ~a twice in clause ~a\n"
            (length occ-runs) goal-home occ-name occ-clause)
    (printf "smoke: the variable runs: ~a again in clause ~a, links at ~a ~a\n"
            occ-name occ-elsewhere-clause occ-anchor-at occ-wrapped-at)
    (printf "smoke: the plain name: length at ~a, a marked length at ~a\n"
            plain-length-at marked-length-at)
    (printf "smoke: the typo: ~a marked at ~a, counted at ~a\n"
            typo-home typo-at typo-row-at)

    (printf "smoke: the references pages: ~a pages, ~a rows, largest ~a bytes\n"
            (length refs-pages) refs-rows refs-largest)
    (printf "smoke: the definition links: ~a links over ~a pages\n"
            definition-link-count definition-link-pages)
    (printf "smoke: the name index: ~a rows, ~a bytes, ~a pages link it\n"
            (length name-rows) (byte-length names-page)
            (+ (length pages) (length refs-pages)))

    (check-equal! "smoke: the run reports the entry page"
                  (string-append "explorer: " out-dir "/index.html")
                  (if (pair? report-lines) (car report-lines) ""))
    (unless unresolved
      (printf "smoke: the run's stdout was:\n")
      (say-lines (slurp out-capture)))
    (check! "smoke: the run reports the unresolved count" (some? unresolved))
    (check-equal! "smoke: one page per tracked file" '() (report (page-drift pages)))
    (check-equal! "smoke: no page is empty" '() (report empty-pages))
    (check-equal! "smoke: every page's ?current= is a link in tree.html" '()
                  (report bad-currents))
    (check-equal! "smoke: one references page per file whose page holds a definition"
                  '()
                  (report (append (map (lambda (path) (list "no references page" path))
                                       (missing (map (lambda (pair)
                                                       (refs-path-of (car pair)))
                                                     defined)
                                                (map car refs-entries)))
                                  (map (lambda (path) (list "no definition" path))
                                       (missing (map car refs-entries)
                                                (map (lambda (pair)
                                                       (refs-path-of (car pair)))
                                                     defined))))))
    (check-equal! "smoke: a references page opens the tree at its file's page" '()
                  (report (filter
                           (lambda (pair)
                             (let ([current (cdr pair)])
                               (not (and current
                                         (string=? current (src-name-of (car pair)))
                                         (hashtable-contains? links current)))))
                           refs-currents)))
    (check-equal! "smoke: a references page's entries are its file's definitions"
                  '()
                  (report (filter
                           (lambda (pair)
                             (not (equal? (list-sort string<? (cdr pair))
                                          (definition-ids (src-path-of (car pair))))))
                           refs-entries)))
    (check-equal! "smoke: every definition's name links to its own entry" '()
                  (report definition-link-problems))
    ;; The name index (spec §8, §9). Its rows are the run's entries — the
    ;; `def:` ids the references pages wrote, which are the `<h2>`s of the same
    ;; pages — and the number its own `<p>` says: three counts, none of them
    ;; written down here, and the run's to agree on.
    (check-equal! "smoke: the name index's rows are the run's entries"
                  (list #t #t #t)
                  (list (> (length name-rows) 0)
                        (= (length name-rows) entry-count)
                        (some? (position-of
                                names-page
                                (string-append "<p>"
                                               (number->string (length name-rows))
                                               " definitions.</p>")
                                0))))
    ;; Every row is a definition and its entry, and both links land on an id the
    ;; run wrote: the self-check proves each href resolves, and this proves the
    ;; pair is one entry's, row by row (§8, §10).
    (check-equal! "smoke: every index row links a definition and its entry" '()
                  (report (filter (lambda (row) (not (row-lands? row)))
                                  name-rows)))
    (check-equal! "smoke: the name index is in name order" #t
                  (names-in-order?
                   (map (lambda (fields) (field-of fields 0)) data-row-fields-list)))
    (check-equal! "smoke: the search data holds the index's rows, in order" #t
                  (and (> (length data-rows) 0)
                       (equal? (map index-row-of data-row-fields-list) name-rows)))
    ;; Every page of a file and every references page carries the one link, at
    ;; its own depth (D38); the index, the two trees and the report carry none,
    ;; since a link to the page a reader is on is noise (§8).
    (check-equal! "smoke: every page links the name index once at its own depth" '()
                  (report (index-link-problems (append pages refs-pages))))
    ;; The script is the header's (spec §4.1, §9): a file's page and a references
    ;; page both load it once at their own depth, and neither holds the box's
    ;; markup, since the script builds it (D15). The tree is the other document
    ;; that loads it — link.ss is the check on that element (D39) — and the root
    ;; pages load none.
    (check-equal! "smoke: a page of a file or of references loads the one script" '()
                  (report (script-problems (append pages refs-pages))))
    (check-equal! "smoke: the root pages load no script" (list #f #f #f)
                  (list (some? (position-of entry "<script" 0))
                        (some? (position-of report-page "<script" 0))
                        (some? (position-of names-page "<script" 0))))
    (check-equal! "smoke: the root pages link no name index" (list #f #f #f #f)
                  (list (some? (position-of entry "<a class=\"index\"" 0))
                        (some? (position-of tree "<a class=\"index\"" 0))
                        (some? (position-of report-page "<a class=\"index\"" 0))
                        (some? (position-of names-page "<a class=\"index\"" 0))))
    ;; The index is one document of its own: no sidebar, no script, and the foot
    ;; every page has (§3, D38). `absent-assets` above is the other half — it is
    ;; there, and its data with it.
    (check-equal! "smoke: the name index is one document with no frame"
                  (list #t #t #t)
                  (list (starts-with? names-page "<!DOCTYPE html>")
                        (not (some? (position-of names-page "<iframe" 0)))
                        (not (some? (position-of names-page "<script" 0)))))
    (check! "smoke: the entry page counts the tracked files"
            (some? (position-of entry count-line 0)))
    (check! "smoke: the entry page links the report with the same count"
            (and (some? (position-of entry "href=\"unresolved.html\"" 0))
                 (some? (position-of entry
                                     (string-append ">" (number->string unresolved)
                                                    " unresolved names</a>")
                                     0))))
    (check-equal! "smoke: the trees, the report and the assets are there" '()
                  (absent-assets))
    (check! "smoke: a Scheme page carries token spans"
            (some? (position-of scheme-page "class=\"tok " 0)))
    (check! "smoke: a broken page is the banner and plain lines"
            (and (some? (position-of broken-page "class=\"banner\"" 0))
                 (some? (position-of broken-page "id=\"L1\"" 0))
                 (not (some? (position-of broken-page "class=\"tok" 0)))))
    (check! "smoke: a broken .scm is the banner and plain lines"
            (and (some? (position-of broken-scm-page "class=\"banner\"" 0))
                 (some? (position-of broken-scm-page "id=\"L1\"" 0))
                 (not (some? (position-of broken-scm-page "class=\"tok" 0)))))
    ;; A definition's name is the span inside the link to its entry (spec §4.4,
    ;; §8), spelled out on this repo's own page: `lower.sls` stands three
    ;; directories down, and the entry's anchor is the name's.
    (check! "smoke: a Scheme page's definition name is the link, the anchor on the span"
            (some? (position-of
                    scheme-page
                    (string-append
                     "<a class=\"refs\" href=\"../../../refs/vhc/backend/lower.sls.html"
                     "#def:lower-vcore\"><span class=\"tok def\""
                     " id=\"def:lower-vcore\">lower-vcore</span></a>")
                    0)))
    ;; A .chr file is marked up like any other code page, and one broken on
    ;; purpose is the banner over plain lines, with G8's own sentence: a
    ;; `.chr` fixture is a tracked file like the rest (spec §3, §4.3, G8).
    (check! "smoke: a .chr page carries token spans"
            (some? (position-of chr-page "class=\"tok " 0)))
    (check! "smoke: a broken .chr is the banner and plain lines"
            (and (some? (position-of broken-chr-page "class=\"banner\"" 0))
                 (some? (position-of broken-chr-page "id=\"L1\"" 0))
                 (some? (position-of
                         broken-chr-page
                         (string-append
                          ">Not highlighted: line 3 opens a bracket that never closes."
                          " The page is plain text (spec §3, D22).</p>")
                         0))
                 (not (some? (position-of broken-chr-page "class=\"tok" 0)))))
    ;; A .chr page's header, its anchors and its outline (§6.2 with §4.1, §4.4
    ;; and §4.6, G7): the module's name bare in a lib span, a declaration's own
    ;; `def:` anchor, an outline naming it with its mark, and the export list's
    ;; own entry a link to that anchor with G5's tooltip.
    (check! "smoke: a .chr page names its module, its anchors and its outline"
            (and (some? (position-of chr-page "<span class=\"lib\">core</span>" 0))
                 (some? (position-of chr-page "id=\"def:format\"" 0))
                 (some? (position-of chr-page "<details class=\"outline\"" 0))
                 (some? (position-of
                         chr-page ">format</a><span class=\"exp\">exported</span>"
                         0))
                 (some? (position-of
                         chr-page
                         (string-append "<a class=\"use\" href=\"#def:format\""
                                        " title=\"type: defined in this file\">"
                                        "format</a>")
                         0))))
    ;; A declaration's name is that same link, and a constructor or a field
    ;; label's is too: `def schema` rides in the span, the anchor stays on it
    ;; (spec §4.4, §8, G9).
    (check! "smoke: a .chr page's definition name is the link, def schema too"
            (and (some? (position-of
                         chr-page
                         (string-append
                          "<a class=\"refs\" href=\"../../../refs/vhc/chr/core.chr.html"
                          "#def:format\"><span class=\"tok def\" id=\"def:format\">"
                          "format</span></a>")
                         0))
                 (some? (position-of
                         chr-page
                         (string-append
                          "<a class=\"refs\" href=\"../../../refs/vhc/chr/core.chr.html"
                          "#def:vhc-core\"><span class=\"tok def schema\""
                          " id=\"def:vhc-core\">'vhc-core'</span></a>")
                         0))))
    ;; A file the reader gave up on has neither: a guessed module name in its
    ;; header would be a lie (D22, G7), and an outline to open with nothing in
    ;; it is worse than none (D32).
    (check! "smoke: a broken .chr has no module and no outline"
            (and (not (some? (position-of broken-chr-page "class=\"lib\"" 0)))
                 (not (some? (position-of broken-chr-page "<details" 0)))))
    ;; The report (§4.7, D29): the count the run printed is its total, the
    ;; total is its two sections, and each `#L` it links is a page it wrote.
    (check-equal! "smoke: the report's total is its two sections" 3
                  (length totals))
    (when (= 3 (length totals))
      (check-equal! "smoke: the report's total is counted plus not counted" #t
                    (= (car totals) (+ (car (cdr totals)) (car (cdr (cdr totals))))))
      (check-equal! "smoke: the printed count is the report's total" unresolved
                    (car totals))
      (check-equal! "smoke: the counted section holds the counted names"
                    (car (cdr totals))
                    (count-of (between report-page "<section class=\"counted\">"
                                       "</section>")
                              "<li>"))
      ;; The third section (spec §7, §8 item 3): its rows are the citations that
      ;; found no Note, they are there, and the total leaves them out — a page
      ;; whose total counted them would not hold more rows than it counts.
      (check-equal! "smoke: the report's third section is outside its total" #t
                    (let ([rows (count-of
                                 (between report-page
                                          "<section class=\"citations\">"
                                          "</section>")
                                 "<li>")])
                      (and (> rows 0)
                           (not (= (car totals)
                                   (+ (car (cdr totals)) (car (cdr (cdr totals)))
                                      rows)))))))
    ;; A `.chr` Note's title is anchored inside a link to its entry, and the
    ;; entry's page holds the anchor (§4.4, §8, §7).
    (check! "smoke: a .chr Note's title links its references entry"
            (and ty-note
                 (string=? ty-note-href
                           "../../refs/checker/ty.chr.html#def:Type%20variables")))
    (check! "smoke: a .chr Note's title is drawn on its comment's first line"
            (= (line-of ty-chr-page (car (cdr (cdr ty-note)))) 5))
    (check! "smoke: a .chr Note's title is the anchored span"
            (string=? (car (cdr ty-note))
                      (string-append "<span class=\"tok def\""
                                     " id=\"def:Type%20variables\">"
                                     "Note [Type variables]</span>")))
    (check! "smoke: the references page holds that Note's anchor"
            (some? (position-of ty-refs-page
                                "id=\"def:Type%20variables\"" 0)))
    ;; Its citation, in the same file: `use`, this page's own anchor, and the
    ;; words §7 draws the run on (§4.4, §4.6).
    (check! "smoke: a .chr citation is drawn on the words it names"
            (and ty-cite
                 (string=? (car (cdr ty-cite)) "Note [Type variables]")))
    (check! "smoke: a .chr citation opens its own page's anchor"
            (= (line-of ty-chr-page (car (cdr (cdr ty-cite)))) 54))
    ;; The other crossing (§7): a Scheme page's citation names a `.chr` file, the
    ;; run's table says which Notes it holds, and the link opens the anchor on
    ;; that page — a file only §6.3's third step found is a guess, and says so.
    (check! "smoke: a Scheme citation of a .chr Note opens its page"
            (and scm-chr-cite
                 (string=? scm-chr-href
                           (string-append "../../../src/vhc/chr/ir.chr.html"
                                          "#def:eval%20of%20an%20atom"))))
    (check! "smoke: a Scheme citation of a .chr Note names the module"
            (string=? (car (cdr scm-chr-cite)) "Note [eval of an atom]"))
    (check! "smoke: the .chr page a Scheme citation opens holds the anchor"
            (some? (position-of scm-chr-page
                                "id=\"def:eval%20of%20an%20atom\"" 0)))
    (check! "smoke: the report's links are pages it wrote"
            (let ([written (map (lambda (path)
                                  (string-append "src/" path ".html"))
                                files)])
              (let loop ([rest (report-hrefs report-page)])
                (cond
                  [(null? rest) #t]
                  [else
                   (let* ([href (car rest)]
                          [target (let ([hash (position-of href "#" 0)])
                                    (if hash (substring href 0 hash) href))])
                     (and (some? (memp (lambda (page) (string=? page target)) written))
                          (loop (cdr rest))))]))))
    ;; The walks themselves (spec §12, D36). A missing use fails its check:
    ;; a derivation that gave way to a written-down answer could not.
    (check-equal! "smoke: a local use leads to its binder's row" #t
                  (and (some? local-use)
                       local-line
                       local-target
                       (some? local-bound)
                       (= local-target local-bound)
                       (some? local-row)
                       (> (string-length local-row) 0)
                       (some? (position-of local-row
                                           (string-append ">" local-name "<") 0))))
    (check-equal! "smoke: a top-level use leads to its definition" #t
                  (and (some? top-use)
                       top-line
                       (some? top-id)
                       (named-anchor? top-id top-name)
                       (some? (position-of scheme-page
                                           (string-append "id=\"" top-id "\">"
                                                          top-name "<")
                                           0))))
    (check-equal! "smoke: an imported use leads to the other page's anchor" #t
                  (and (some? imported-use)
                       imported-line
                       (some? imported-target)
                       (starts-with? imported-target "src/")
                       (not (string=? imported-target home))
                       (some? imported-page-text)
                       (> (string-length imported-page-text) 0)
                       (let ([fragment (href-fragment imported-href)])
                         (and (or (starts-with? fragment "#def:")
                                  (starts-with? fragment "#exp:"))
                              (some? (position-of imported-page-text
                                                  (string-append "id=\"" imported-id
                                                                 "\">" imported-name "<")
                                                  0))))))
    ;; The Back claim (§12, D36): each of the three links is a plain
    ;; navigation, so the browser's Back returns to the page the reader was
    ;; on, and the two pages a walk opens are whole documents of their own.
    (check-equal! "smoke: the three walks are plain navigations" #t
                  (and (some? local-use) (plain-navigation? local-use)
                       (some? top-use) (plain-navigation? top-use)
                       (some? imported-use) (plain-navigation? imported-use)))
    (check-equal! "smoke: the pages a walk opens are whole documents" #t
                  (and (whole-page? scheme-page)
                       (some? imported-page-text)
                       (whole-page? imported-page-text)))
    ;; The .chr walks (§12, §6.3, §4.4, D22). A missing link fails its check,
    ;; as above: the page must carry it, and following it must reach the anchor
    ;; whose text is the name.
    (check-equal! "smoke: a .chr type name leads to the other module's anchor" #t
                  (and (some? chr-type-use)
                       chr-type-line
                       (string=? chr-type-target "src/vhc/chr/core.chr.html")
                       (some? chr-type-page)
                       (> (string-length chr-type-page) 0)
                       (starts-with? chr-type-id "def:")
                       (some? (position-of chr-type-page
                                           (string-append "id=\"" chr-type-id "\">"
                                                          chr-type-name "<")
                                           0))
                       (whole-page? chr-type-page)))
    (check-equal! "smoke: a guessed .chr link is dotted, says why, and opens" #t
                  (and (some? chr-guess)
                       chr-guess-line
                       chr-guess-title
                       (some? (position-of chr-guess-title " (guess: " 0))
                       (some? chr-guess-target)
                       (starts-with? chr-guess-target "src/checker/")
                       (not (string=? chr-guess-target guess-home))
                       (some? chr-guess-page)
                       (whole-page? chr-guess-page)
                       (plain-navigation? chr-guess)
                       (starts-with? chr-guess-fragment "#def:")
                       (some? (position-of
                               chr-guess-page
                               (string-append
                                "id=\""
                                (substring chr-guess-fragment 1
                                           (string-length chr-guess-fragment))
                                "\">" chr-guess-name "<")
                               0))))
    (check-equal! "smoke: a use_module links the module's page" #t
                  (and (some? chr-module-use)
                       chr-module-line
                       (string=? chr-module-title "module scheme: chr/scheme.chr")
                       (string=? chr-module-target "src/chr/scheme.chr.html")
                       (some? chr-module-page)
                       (whole-page? chr-module-page)
                       (plain-navigation? chr-module-use)
                       (string=? chr-module-target
                                 (string-append "src/chr/" chr-module-name ".chr.html"))))
    ;; The schema walks (spec §12, §5.5, §6.4). A missing link fails its check:
    ;; the page must carry it, the title must be G5's words plus the library,
    ;; and following the href must reach the element the declaration's anchor
    ;; stands on — the one whose text is the name, never the name searched.
    (check-equal! "smoke: a generated name leads to its .chr declaration" #t
                  (and (some? schema-use)
                       schema-line
                       (string=? schema-target "src/vhc/chr/ir.chr.html")
                       (some? schema-page)
                       (starts-with? schema-id "def:")
                       (some? (position-of schema-page
                                           (string-append "id=\"" schema-id "\">"
                                                          (row-subject schema-title "ir")
                                                          "<")
                                           0))
                       (whole-page? schema-page)
                       (plain-navigation? schema-use)))
    (check-equal! "smoke: a schema name of the test tree is a guess" #t
                  (and (some? shapes-use)
                       shapes-line
                       (string=? shapes-target "src/tests/unit/chr/shapes.chr.html")
                       (some? shapes-page)
                       (starts-with? shapes-id "def:")
                       (some? (position-of shapes-page
                                           (string-append "id=\"" shapes-id "\">"
                                                          (row-subject shapes-title "shapes")
                                                          "<")
                                           0))
                       (some? shapes-title)
                       (some? (position-of shapes-title " (guess: " 0))
                       (whole-page? shapes-page)
                       (plain-navigation? shapes-use)))
    ;; D42's three names, as `ir-schema.ss`'s page writes them: a link each, and
    ;; the constructor's own anchor `def:top:2` and not the type's `def:top`.
    (check-equal! "smoke: D42's three names are links on the page" #t
                  (and (some? schema-page-text)
                       (let ([link? (lambda (name)
                                      (some? (position-of
                                              schema-page-text
                                              (string-append ">" name "</a>") 0)))])
                         (and (link? "ir:make-top")
                              (link? "ir:fun?")
                              (link? "ir:top-rhs")
                              (some? (position-of
                                      schema-page-text
                                      "chr/ir.chr.html#def:top:2\""
                                      0))))))
    ;; The report's membership (Q1(a), §4.7): `bin/launch.ss`'s `tool` resolves
    ;; to nothing and the file leans on no library the repo has no source for,
    ;; so it is counted; `tests/unit/data/scope/sets.sls` imports `(rnrs lists)`
    ;; and `(rnrs base)` and so leans, and its `d:g` is not counted. A file
    ;; whose names all resolve is in neither section, which
    ;; `tests/unit/lower.ss` is now (D44).
    (check-equal! "smoke: the report counts a lone name and leaves the leaner out" #t
                  (and (some? (position-of counted-section ">bin/launch.ss</a>" 0))
                       (some? (position-of uncounted-section
                                           ">tests/unit/data/scope/sets.sls</a>" 0))
                       (not (some? (position-of uncounted-section
                                               ">bin/launch.ss</a>" 0)))
                       (not (some? (position-of counted-section
                                                ">tests/unit/lower.ss</a>" 0)))
                       (not (some? (position-of uncounted-section
                                               ">tests/unit/lower.ss</a>" 0)))))

    ;; Every head lands, and `sh:point`'s own anchor is the constructor's
    ;; `def:point:2` and not the type's `def:point`: the one anchor a check
    ;; names, as D42's `def:top:2` above is.
    (check-equal! "smoke: a pattern head links to the constructor's declaration" #t
                  (and (some? (position-of
                               (slurp (string-append
                                       out-dir "/src/tests/checker/pass/match.sls.html"))
                               "chr/shapes.chr.html#def:point:2\"" 0))
                       (let loop ([rest head-walks])
                         (cond
                           [(null? rest) #t]
                           [else (and (apply head-lands? (car rest))
                                      (loop (cdr rest)))]))))

    ;; The fourth walk (spec §12, §14, D48): each of the done-when's four names
    ;; on its own, so a failure says which one — it lands on the anchor its row
    ;; names, as a plain navigation into a page that is a document of its own.
    (check-equal! "smoke: ir:make-top leads to its .chr declaration" #t
                  (done-when-lands? (list-ref schema-walks 0)))
    (check-equal! "smoke: ir:fun? leads to its .chr declaration" #t
                  (done-when-lands? (list-ref schema-walks 1)))
    (check-equal! "smoke: ir:top-rhs leads to its .chr declaration" #t
                  (done-when-lands? (list-ref schema-walks 2)))
    (check-equal! "smoke: core:nonrec leads to its .chr declaration" #t
                  (done-when-lands? (list-ref schema-walks 3)))

    ;; X3's two walks (spec §12, §14): from a constructor in `ir.chr` to the Scheme
    ;; uses of it, and from a `See Note [...]` comment to the Note. One check each,
    ;; as the four above, so a failure says which half of the done-when broke.
    (check-equal! "smoke: a constructor in ir.chr leads to its Scheme uses" #t
                  (all-rows? constructor-lands? constructor-walks))
    (check-equal! "smoke: a See Note comment links to the Note" #t
                  (all-rows? citation-lands? citation-walks))

    ;; X4's walks (spec §12, §14). A missing link fails its check: the page must
    ;; carry the goal, the tooltip must be the sentence §4.6 and §6.3 spell for
    ;; the name, and following the href from the page's own directory must land
    ;; on the element that carries the name. A goal its own file declares and a
    ;; goal another module declares are one walk — §14's done-when names the
    ;; goal once — so the two prints above, not two checks, are what says which
    ;; half a red run is about.
    (check-equal! "smoke: a body goal leads to its declaration" #t
                  (and (own-goal-lands?) (other-goal-lands?)))
    ;; The program's two names are two checks, as the four done-when walks
    ;; above are one each: `checker:check_library/4` is the half of §14's
    ;; sentence that names the constraint, and a break in the maker must not
    ;; report the constraint as missing.
    (check-equal! "smoke: a program's name leads to its .chr declaration" #t
                  (and (some? program-constraint)
                       program-constraint-line
                       program-constraint-label
                       (some? program-constraint-target)
                       (string=? program-constraint-target program-file)
                       ;; The `MOD` of `MOD:NAME/ARITY` is the module the file
                       ;; declares, which its page names in a `lib` span
                       ;; (§6.5, §6.2, §4.1), and the anchor is the one that
                       ;; declaration minted (§4.4).
                       (string=? (name-module program-constraint-name)
                                 (between program-file-text
                                          "<span class=\"lib\">"
                                          "</span>"))
                       (string=? program-constraint-id
                                 (string-append "def:"
                                                program-constraint-label))
                       (starts-with? program-constraint-title
                                     (string-append "constraint "
                                                    program-constraint-label
                                                    " in (ychr generated "))
                       (some? program-constraint-element)
                       (whole-page? program-file-text)
                       (plain-navigation? program-constraint)))
    (check-equal! "smoke: a program's maker leads to its page" #t
                  (and (some? program-maker)
                       program-maker-line
                       ;; A maker is no declaration of any file, so its link
                       ;; names the page and no fragment of it (§6.5, §4.4).
                       (string=? program-maker-fragment "")
                       (string=? program-maker-target program-file)
                       (string=? program-file
                                 (string-append (dir-of program-file) "/"
                                                program-maker-name ".chr.html"))
                       (string=? program-maker-title
                                 (string-append "program " program-maker-name
                                                " in (ychr generated "
                                                program-maker-name ")"))
                       (whole-page? program-file-text)
                       (plain-navigation? program-maker)))

    ;; A body's variables are no links, and their runs carry the clause the
    ;; script marks a name's together by (§9's bullet on occurrences, §6.3,
    ;; Q1(a)). The group's key holds the name and the clause, so the check does
    ;; not restate them: what it adds is a clause number, a second clause for
    ;; the same name, and no anchor of the name anywhere on the page.
    (check-equal! "smoke: a body variable's runs carry their clause and no link"
                  #t
                  (and (some? occ-group)
                       occ-clause
                       (>= occ-clause 1)
                       (some? occ-apart)
                       (not occ-anchor-at)
                       (not occ-wrapped-at)))
    ;; The plain name and the typo are one check: §6.3's miss rule leaves a
    ;; name the language has as text, and the same run that reads a page's names
    ;; must still count a name nothing owns (§4.7). The two stand in different
    ;; files: no page of this repo writes a plain built-in beside a typo.
    (check-equal! "smoke: a name the language has is plain and a typo counted"
                  #t
                  (and (some? plain-length-at)
                       (not (some? marked-length-at))
                       (some? typo-at)
                       (some? typo-row-at)))

    ;; (viii) A head nothing owns is still plain text (D44): `(list a b)` is no
    ;; constructor pattern however §5.3 reads it, and the module has no
    ;; `triangle`.
    (check-equal! "smoke: a pattern head nothing owns stays plain" #t
                  (let ([page-text (slurp (string-append
                                           out-dir
                                           "/src/tests/checker/fail/syntax-match.sls.html"))])
                    (and (some? (position-of
                                 page-text
                                 "<span class=\"tok unresolved\">list</span>" 0))
                         (some? (position-of
                                 page-text
                                 "<span class=\"tok unresolved\">sh:triangle</span>" 0)))))

    (values (length pages) unresolved))

  ;;; The checks

  (check-equal! "smoke: the old output goes" 0 rm-status)
  (check-equal! "smoke: git ls-files" 0 git-status)
  (unless (pair? files)
    (printf "smoke: git ls-files gave no path: run this from the repo root\n")
    (printf "smoke: git's stderr:\n")
    (say-lines (slurp git-err-capture)))
  (check! "smoke: the repo has tracked files" (pair? files))
  (check-equal! "smoke: the generator runs" 0 run-status)
  (if (= 0 run-status)
      (let-values ([(page-count unresolved) (check-run!)])
        (when (= failed-before (test-run-failed (current-test-run)))
          (say-summary page-count unresolved)))
      (say-failure)))
