;;; The golden page test (spec §12): one run of the generator on the fixture
;;; tree in code-explorer/tests/fixtures/tree, into build/explorer-golden/,
;;; then every page the run wrote is compared with its golden in
;;; code-explorer/tests/fixtures/golden, character for character. It fails when
;;; the old output won't go, when the run fails, when a path in the fixture list
;;; has no page, when a page has no golden, when a golden has no page, when a
;;; page's text differs from its golden, when an asset is not the fixture's copy,
;;; when a fixture input is not in the list, and when make's build or typed check
;;; names the fixture tree (spec §16).
;;;
;;; On a difference it prints the first differing line, a window of that line in
;;; the golden and in the page, and what to do next.
;;;
;;; UPDATE_GOLDEN=1 makes the goldens follow the pages instead: a page with no
;;; golden gets one, a page whose golden differs rewrites it, and a golden no
;;; page wrote goes. It does that only when the list has paths and every one of
;;; them got a page: else it would record a broken run and delete the goldens
;;; of the rest. The convention is the one VHC's Core goldens use.
;;;
;;; The run goes through the real generator on a real root, not through
;;; file-page. A page's depth, its sidebar link and its breadcrumbs come from
;;; where its file sits in the tree, and a unit test of file-page cannot cover
;;; them (spec §3, §4.1).
;;;
;;; Everything is local to the let: run.ss loads every test file into one
;;; process, so a top-level define here would shadow another file's.
(import (chezscheme) (code-explorer text) (code-explorer tests harness) (vhc std))

(let ()

  ;;; Where things are

  ;; A run of its own: build/explorer belongs to make explorer, and the suite
  ;; must not race with a human's run (spec §2).
  (define out-dir "build/explorer-golden")
  ;; The fixture root: the tree the run walks.
  (define root "code-explorer/tests/fixtures/tree")
  ;; The paths that get a page, one per line. Not under the root: the root
  ;; holds the inputs and nothing else.
  (define list-file "code-explorer/tests/fixtures/files.txt")
  ;; A golden sits at the same path here as its page under out-dir.
  (define golden-dir "code-explorer/tests/fixtures/golden")
  ;; The run's stdout and stderr, for a failed run's message.
  (define out-capture "build/explorer-golden-out.txt")
  (define err-capture "build/explorer-golden-err.txt")
  ;; Where the two make targets' output goes. The stderr of each goes next to
  ;; its capture, with ".err" added.
  (define typed-capture "build/explorer-golden-typed.txt")
  (define build-capture "build/explorer-golden-build.txt")

  ;;; Reading

  ;; The text of path, "" when it is not there.
  (define (slurp path)
    (if (file-exists? path) (read-file->string path) ""))

  ;; Does str end with suffix?
  (define (ends-with? str suffix)
    (let ([len (string-length str)]
          [suffix-len (string-length suffix)])
      (and (>= len suffix-len)
           (string=? (substring str (- len suffix-len) len) suffix))))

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

  ;; The paths of paths, which are under dir, with dir/ dropped.
  (define (relative-to dir paths)
    (define cut (+ (string-length dir) 1))
    (map (lambda (path) (substring path cut (string-length path))) paths))

  ;; Where sub starts in str at or after start, or #f.
  (define (position-of str sub start)
    (let ([len (string-length str)]
          [sub-len (string-length sub)])
      (let loop ([i start])
        (cond
          [(> (+ i sub-len) len) #f]
          [(string=? (substring str i (+ i sub-len)) sub) i]
          [else (loop (+ i 1))]))))

  ;; The strings of xs that are not in have.
  (define (missing xs have)
    (let ([in-have (make-hashtable string-hash string=?)])
      (for-each (lambda (x) (hashtable-set! in-have x #t)) have)
      (filter (lambda (x) (not (hashtable-contains? in-have x))) xs)))

  ;; The first 5 of things, with a tail: a broken run must not print a page
  ;; of them.
  (define (brief things)
    (if (<= (length things) 5)
        things
        (append (list-head things 5)
                (list (format "... and ~a more" (- (length things) 5))))))

  ;; What a check of a list reports: () when nothing is wrong, else the count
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

  ;;; Where two texts differ

  ;; Where two texts first differ: a pair of the 1-based line number and column,
  ;; or #f when every line is the same (they can still differ in the final
  ;; newline). The column is one past the end of the shorter line, where one
  ;; line is a prefix of the other.
  (define (first-difference a b)
    (let loop ([n 1] [as a] [bs b])
      (cond
        [(and (null? as) (null? bs)) #f]
        [(or (null? as) (null? bs)) (pair n 1)]
        [(string=? (car as) (car bs)) (loop (+ n 1) (cdr as) (cdr bs))]
        [else
         (let ([x (car as)]
               [y (car bs)])
           (pair n
                 (let column ([i 0])
                   (cond
                     [(or (= i (string-length x)) (= i (string-length y))) (+ i 1)]
                     [(char=? (string-ref x i) (string-ref y i)) (column (+ i 1))]
                     [else (+ i 1)]))))])))

  ;; A window of line around the 1-based column col: 100 characters at most, so
  ;; a long line stays readable, "..." where it is cut.
  (define (line-window line col)
    (let* ([len (string-length line)]
           [from (max 0 (- col 20))]
           [to (min len (+ from 100))])
      (string-append (if (> from 0) "..." "")
                     (substring line from to)
                     (if (< to len) "..." ""))))

  ;; The line n of a text, for the log: a window of it around col, or a note
  ;; that it is empty or that the text has no such line. The last two read
  ;; apart from an empty window, which says nothing.
  (define (show-line lines n col)
    (cond
      [(> n (length lines)) (format "(the text ends after line ~a)" (length lines))]
      [(= 0 (string-length (list-ref lines (- n 1)))) "(an empty line)"]
      [else (line-window (list-ref lines (- n 1)) col)]))

  ;; How a text ends, in words: the one difference the lines can't show.
  (define (newline-note text)
    (let ([len (string-length text)])
      (if (and (> len 0) (char=? (string-ref text (- len 1)) #\newline))
          "ends with a newline"
          "has no newline at the end")))

  ;; Prints where two texts first differ, so the log says what to fix. A
  ;; difference in the final newline alone has no differing line: it is said in
  ;; words. The caller is the one that fails the check.
  (define (say-difference golden-text page-text)
    (let* ([golden (split-lines golden-text)]
           [page (split-lines page-text)]
           [at (first-difference golden page)])
      (cond
        [(not at)
         (printf "golden: the same lines; the golden ~a, the page ~a\n"
                 (newline-note golden-text) (newline-note page-text))]
        [else
         (let ([n (fst at)]
               [col (snd at)])
           (printf "golden: first difference at line ~a, column ~a\n" n col)
           (printf "  golden: ~a\n" (show-line golden n col))
           (printf "  page:   ~a\n" (show-line page n col)))])))

  ;;; The run

  ;; A variable the Makefile passes. Missing or empty is an error, not a skip:
  ;; a check that quietly did nothing could not fail.
  (define (env-var name)
    (define hint " in the environment: run make explorer-test")
    (let ([value (getenv name)])
      (cond
        [(not value) (error 'env-var (string-append "no " name hint))]
        [(= 0 (string-length value)) (error 'env-var (string-append "empty " name hint))]
        [else value])))

  ;; The old output goes first, with the recipe's own command: what the checks
  ;; below find is then this run's, never last run's. build/ is made first: the
  ;; captures go there. Gives rm's status.
  (define (clear-old-output!)
    (ensure-directory! "build")
    (system (string-append "rm -rf " out-dir)))

  ;; rm's status: the first check fails when the old output can't go.
  (define rm-status (clear-old-output!))

  ;; The generator's command: $(CHEZ) rebuilt from SCHEME and VHC_LIBDIRS,
  ;; capped by $(TIMEOUT) $(EXPLORER_TIMEOUT) as explorer's recipe does.
  (define command
    (string-append (env-var "TIMEOUT") " " (env-var "EXPLORER_TIMEOUT") " "
                   (env-var "SCHEME") " --libdirs '" (env-var "VHC_LIBDIRS")
                   "' --libexts .sls"
                   " --program code-explorer/bin/explore.ss " root " "
                   list-file " " out-dir))

  ;; The run, a side effect inside this definition: it writes out-dir and the
  ;; two captures.
  (define run-status
    (system (string-append "( " command " ) > " out-capture " 2> " err-capture)))

  ;; A failed generator: its status, its command and its words.
  (define (say-failure)
    (printf "golden: the generator failed: status ~a~a\n" run-status
            (if (= 124 run-status) " (timed out: EXPLORER_TIMEOUT)" ""))
    (printf "golden: the command was:\n  ~a\n" command)
    (printf "golden: the run's stderr:\n")
    (say-lines (slurp err-capture))
    (printf "golden: the run's stdout:\n")
    (say-lines (slurp out-capture)))

  ;;; The fixture list

  ;; The paths of the list, in order, blank lines dropped.
  (define paths
    (filter (lambda (line) (> (string-length line) 0))
            (split-lines (slurp list-file))))

  ;; The pages the list asks for: one per path, under src/.
  (define expected-pages
    (map (lambda (path) (string-append "src/" path ".html")) paths))

  ;;; The goldens

  ;; Is this an update run? The Makefile passes UPDATE_GOLDEN.
  (define (update-golden?)
    (equal? (getenv "UPDATE_GOLDEN") "1"))

  ;; The directory part of path: everything before its last "/", and "" for a
  ;; name at the root of the golden tree.
  (define (dir-of path)
    (let loop ([i (- (string-length path) 1)])
      (cond
        [(< i 0) ""]
        [(char=? (string-ref path i) #\/) (substring path 0 i)]
        [else (loop (- i 1))])))

  ;; Writes the golden of rel from its page, through a temp file: an update cut
  ;; short leaves a stale .tmp, never half a golden. Its directory is made
  ;; first: the search data's golden sits under assets/, which no page's does.
  (define (write-golden! rel)
    (define golden (string-append golden-dir "/" rel))
    (define tmp (string-append golden ".tmp"))
    (let ([dir (dir-of golden)])
      (unless (string=? dir "") (ensure-directory! dir)))
    (printf "golden: ~a ~a\n" (if (file-exists? golden) "updated" "created") golden)
    (write-utf8-file! tmp (slurp (string-append out-dir "/" rel)))
    (rename-file tmp golden))

  ;; Deletes the golden of rel: no page wrote it. Only an update run does.
  (define (remove-golden! rel)
    (define golden (string-append golden-dir "/" rel))
    (printf "golden: removed ~a\n" golden)
    (delete-file golden))

  ;; Compares the page at rel with its golden. When may-update? holds, a page
  ;; whose golden differs rewrites it and passes: the caller has checked that
  ;; the run may be recorded.
  (define (check-golden! rel may-update?)
    (define page (string-append out-dir "/" rel))
    (define golden (string-append golden-dir "/" rel))
    (define name (string-append "golden: " rel " matches its golden"))
    (define golden-text (slurp golden))
    (define page-text (slurp page))
    (cond
      [(not (file-exists? golden))
       (cond
         [may-update? (write-golden! rel) (check! name #t)]
         [else (printf "golden: no golden for ~a\n" page) (check! name #f)])]
      [(string=? golden-text page-text) (check! name #t)]
      [may-update?
       (write-golden! rel)
       (check! name #t)]
      [else
       (printf "golden: ~a and ~a differ\n" golden page)
       (say-difference golden-text page-text)
       (check! name #f)]))

  ;; May this run record itself? An update run rewrites a golden only when the
  ;; list has paths and every one of them got a page: an empty list or a short
  ;; run would otherwise be blessed, and its strays would take the goldens of
  ;; the pages it didn't write. Both the pages' goldens and the search data's
  ;; ask this one question.
  (define (may-update?)
    (and (update-golden?)
         (pair? paths)
         (null? (missing expected-pages
                         (relative-to out-dir (files-under out-dir ".html"))))))

  ;; Compares the run's pages with the goldens, both ways round, and then
  ;; character for character. On an update run the goldens follow the pages.
  (define (check-pages!)
    (let* ([produced (relative-to out-dir (files-under out-dir ".html"))]
           [goldens-before (relative-to golden-dir (files-under golden-dir ".html"))]
           [no-page (missing expected-pages produced)]
           ;; The same answer may-update? gives, read once for this pass.
           [may-update (may-update?)])
      (check! "golden: the fixture list has paths" (pair? paths))
      (check! "golden: the run wrote pages" (pair? produced))
      (check-equal! "golden: every listed path has a page" '() (report no-page))
      (when may-update
        (for-each remove-golden! (missing goldens-before produced))
        (for-each write-golden! (missing produced goldens-before)))
      (let ([goldens (relative-to golden-dir (files-under golden-dir ".html"))])
        (check-equal! "golden: every page has a golden" '()
                      (report (missing produced goldens)))
        (check-equal! "golden: every golden has a page" '()
                      (report (missing goldens produced)))
        (for-each (lambda (rel) (check-golden! rel may-update)) produced))))

  ;;; The assets

  ;; The copies the run makes, and the fixture file each comes from: the run
  ;; reads the assets out of the root it is given, so a copy of the repo's own
  ;; files, or no copy at all, has to fail.
  (define assets (list (pair "assets/style.css" "code-explorer/web/style.css")
                       (pair "assets/script.js" "code-explorer/web/script.js")))

  ;; The search data, which is generated and not copied: no asset of the list
  ;; above and no page either, so a golden of its own, where the run writes it
  ;; (§9). A run that wrote none is a failure, never a golden of nothing.
  (define data-name "assets/names.js")

  (define (check-data-file!)
    (cond
      [(not (file-exists? (string-append out-dir "/" data-name)))
       (printf "golden: the run wrote no ~a\n" data-name)
       (check! (string-append "golden: the run writes " data-name) #f)]
      [else (check-golden! data-name (may-update?))]))

  ;; One check per asset: the copy is the fixture file, character for
  ;; character.
  (define (check-assets!)
    (for-each
     (lambda (asset)
       (check! (string-append "golden: the run copies " (fst asset))
               (string=? (slurp (string-append root "/" (snd asset)))
                         (slurp (string-append out-dir "/" (fst asset))))))
     assets))

  ;;; The fixture tree stays out of the build and the typed check (spec §16)

  ;; The files the run copies out of the root: they are no page inputs.
  (define web-stubs (map snd assets))

  ;; The fixture inputs the list does not name: they would get no page, and
  ;; nothing would say so.
  (define (unlisted-inputs)
    (let ([inputs (missing (relative-to root (files-under root "")) web-stubs)])
      (missing inputs paths)))

  ;; The stdout of a make target, and its status as the second value. -s keeps
  ;; the recipes quiet; MAKEFLAGS is cleared, so this make inherits nothing from
  ;; the run that started it.
  (define (make-output target capture)
    (let ([status (system (string-append "MAKEFLAGS= make -s --no-print-directory "
                                         target " > " capture " 2> " capture ".err"))])
      (values (slurp capture) status)))

  ;; Does make's output name the fixture tree? The two strings are the dir's own
  ;; name and the tool's path: a wildcard that pulled the tree in would print one
  ;; of them.
  (define (names-the-fixture-tree? text)
    (or (some? (position-of text "fixtures" 0))
        (some? (position-of text "code-explorer/tests" 0))))

  ;; The build's own lists (SLS and CHR_GROUPS, as make -n build prints them
  ;; expanded) and the typed check's (print-check-typed) take no fixture file.
  (define (check-fixture-tree!)
    (check-equal! "golden: every fixture input is in the list" '()
                  (report (unlisted-inputs)))
    (let-values ([(typed typed-status) (make-output "print-check-typed" typed-capture)])
      (unless (= 0 typed-status)
        (say-lines (slurp (string-append typed-capture ".err"))))
      (check-equal! "golden: make print-check-typed runs" 0 typed-status)
      (check! "golden: the typed check names no fixture"
              (not (names-the-fixture-tree? typed))))
    (let-values ([(printed printed-status) (make-output "-n build" build-capture)])
      (unless (= 0 printed-status)
        (say-lines (slurp (string-append build-capture ".err"))))
      (check-equal! "golden: make -n build runs" 0 printed-status)
      (check! "golden: the build names no fixture"
              (not (names-the-fixture-tree? printed)))))

  ;;; After a failure

  ;; What to do about a golden failure. The goldens record what the generator
  ;; writes, so a difference here is usually the generator's bug; rewriting them
  ;; is the step after that, not the way to green.
  (define (say-how-to-fix)
    (printf "golden: the goldens record what the generator writes, so a failure here\n")
    (printf "golden: is usually the generator. If the new pages are right, rewrite\n")
    (printf "golden: the goldens:\n")
    (printf "golden:   make explorer-test UPDATE_GOLDEN=1\n"))

  ;;; The checks

  ;; The harness's failed count before this file's checks: the hint below prints
  ;; only when something here failed.
  (define failed-before (test-run-failed (current-test-run)))

  (check-equal! "golden: the old output goes" 0 rm-status)
  (check-equal! "golden: the run succeeds" 0 run-status)
  (if (= 0 run-status)
      (begin
        (check-pages!)
        (check-assets!)
        (check-data-file!))
      (say-failure))
  (check-fixture-tree!)
  (when (> (test-run-failed (current-test-run)) failed-before)
    (say-how-to-fix)))
