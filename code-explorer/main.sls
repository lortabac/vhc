;;; The code explorer's generator: writes build/explorer/ (spec §2).
;;;
;;; Three passes over the files (spec §10): the index, which reads every
;;; Scheme file's header once; the pages, which read every file and write
;;; its page; and the links, which write the entry page and the tree. What a
;;; page shows follows the file's kind (spec §3): Scheme code and a .scm are
;;; marked up alike here, YCHR code is marked up by its own library, and
;;; text is text; a file that doesn't read gets the banner. The two Scheme
;;; kinds part at T05, where the links and the tooltips come: a .scm page
;;; has neither, and it is never indexed (G10). A .chr page is read, declared
;;; and drawn — its own declarations' anchors and outline, the names it places
;;; in its own file and the ones §6.3 places in another module, its module's
;;; file a link like any other page, and the guesses marked as guesses — and it
;;; is in no Scheme index: what a `use_module` names is another file, which
;;; §6.3's chr index answers (code-explorer chr-index).
;;; At the end the run checks its own output and stops on a link that points
;;; nowhere.
(library (code-explorer main)
  (export main)
  (import (chezscheme)
          (vhc std) (vhc match)
          (code-explorer text) (code-explorer page) (code-explorer link)
          (code-explorer file-kind) (code-explorer scheme-read)
          (code-explorer scheme-markup) (code-explorer scheme-resolve)
          (code-explorer scheme-index) (code-explorer unresolved)
          (code-explorer chr-read) (code-explorer chr-markup)
          (code-explorer chr-index) (code-explorer refs)
          (code-explorer names)
          (prefix (ychr ground-types cx_page) cx:)
          (prefix (ychr ground-types cx_scheme) cs:))

  ;;; What the run has written so far: the pages and the links, which the link
  ;;; step and the self-check work from (spec §10); the uses of definitions each
  ;;; file's page pass found and the entries of its own definitions, which the
  ;;; references pages are built from (§8, §10 steps 2 and 3); and what each file
  ;;; gives the unresolved report (§4.7, G11). Every list is in reverse file-list
  ;;; order.

  (define-record-type written
    (fields pages links uses entries gaps)
    (sealed #t))

  ;;; The file list

  ;; The paths of the list file, in order, blank lines dropped. Raises
  ;; on a missing list file or one that isn't UTF-8.
  (define (read-paths list-file)
    (filter (lambda (line) (> (string-length line) 0))
            (split-lines (read-file->string list-file))))

  ;;; One page

  ;; What the page pass of path gives the run (spec §3, §8, §4.7): one record of
  ;; five, a page's body and the four things the run builds from it (cx_page's
  ;; Note [The page pass hands the run one record]). A stub stands for a file
  ;; that isn't text; text is text; Scheme code is read, marked up and resolved
  ;; against the index, a .scm is only marked up (G10), a .chr is read, drawn and
  ;; placed against the chr index — its own declarations first, then §6.3's
  ;; cross-file lookup — and a file the reader gives up on gets the banner.
  (define (page-output index chr-index path content)
    (match content
      [(cx:stub_content reason size)
       (cx:make-page_output (cx:make-stub_body reason size) none none none none)]
      [(cx:text_content text)
       (match (file-kind path text)
         [(cx:plain_text)
          (cx:make-page_output (cx:make-text_body (split-lines text))
                               none none none none)]
         [(cx:scheme_code) (resolved-output index path text)]
         [(cx:scm_code)
          (cx:make-page_output (scheme-body text (read-scheme text))
                               none none none none)]
         [(cx:chr_code)
          (chr-page-output text (read-chr text) path (depth-of path)
                           chr-index (index-env index))])]))

  ;; A Scheme file read once: the body of its page, its header's facts, its
  ;; uses of definitions and its own definitions' entries for the references
  ;; pages, and what it gives the report. A file that reads and does not resolve
  ;; is a bug in the resolver, not a broken file, so the run stops (the banner is
  ;; for the reader's failures).
  (define (resolved-output index path text)
    (let ([result (read-scheme text)])
      (match result
        [(cs:read_ok _ _)
         (let ([resolved (resolve-file (index-env index) path result)])
           (if resolved
               (let ([facts (page-facts index path resolved)])
                 (cx:make-page_output
                  (scheme-linked-body text result path (depth-of path) facts)
                  (some (scheme-info facts))
                  (some (file-uses path (split-lines text) resolved))
                  (some (file-entries path resolved))
                  (some (file-gaps index path resolved))))
               (error 'resolved-output (string-append "no resolution: " path))))]
        [(cs:read_failed _)
         (cx:make-page_output (scheme-body text result) none none none none)])))

  ;; What the report gets from this file (spec §4.7, §7, G11): the names nothing
  ;; placed, in line order, whether the file leans on a library whose names
  ;; nobody here has, and the citations that found no Note. All three are
  ;; questions of the resolution this pass holds, and unresolved.sls answers
  ;; them — unresolved-names, leans-outside? and citation-misses — so that the
  ;; pass that draws a page and the test that reads a report ask one code path.
  ;; A Scheme file makes no `host:` call, so the fifth list is always empty.
  (define (file-gaps index path resolved)
    (cx:make-file_gaps path (unresolved-names resolved)
                       (leans-outside? index resolved)
                       (citation-misses resolved) '()))

  ;; What the index says about path, and what the page pass resolved, in one
  ;; record (spec §4.6): the library name of the file's header, the names it
  ;; exports, and its resolution.
  (define (page-facts index path resolved)
    (let ([interface (index-interface index path)])
      (cs:make-page_facts
       (if interface (cs:interface-library interface) none)
       (if interface (map cs:export-name (cs:interface-exports interface)) '())
       resolved)))

  ;; Writes the page of path into out-dir: one read of the file, one write of
  ;; the page, its uses and its entries kept for the references pages and its gap
  ;; for the report. Gives the record of what it wrote. A pass's `opt` becomes the
  ;; list the run folds: one of it, or none at all for a file that has none.
  (define (write-page! index chr-index root out-dir path)
    (let* ([content (file->content (string-append root "/" path))]
           [name (page-name path)]
           [output (page-output index chr-index path content)]
           [uses (cx:page_output-uses output)]
           [entries (cx:page_output-entries output)]
           [gaps (cx:page_output-gaps output)])
      (let-values ([(html hrefs page)
                    (file-page path (cx:page_output-body output)
                               (cx:page_output-info output) (depth-of path))])
        (write-utf8-file! (string-append out-dir "/" name) html)
        (make-written (list page) (links-of name (hrefs-in-order hrefs))
                      (if uses (list uses) '())
                      (if entries (list entries) '())
                      (if gaps (list gaps) '())))))

  ;;; The references pages

  ;; What the references pass wrote: the pages, whose entry anchors the
  ;; self-check reads, and their links (spec §8, §10).
  (define-record-type refs_written
    (fields pages links)
    (sealed #t))

  ;; Writes one references page per file whose page holds a definition (spec
  ;; §8), in the run's file order, after the page pass and before the report:
  ;; no other file gets one, since a file with no entry has nothing to list —
  ;; the page pass records an entry list for every file it resolves, empty for
  ;; a file that defines nothing. out-dir; file-uses: the run's
  ;; (list cx:file_uses), which the join sorts; entries: its
  ;; (list cx:file_entries). Gives the pages and the links, both in reverse
  ;; file-list order like the run's.
  (define (write-refs! out-dir file-uses entries)
    (let ([groups (uses-by-definition file-uses)])
      (fold-left
       (lambda (acc file-entries)
         (cond
           [(null? (cx:file_entries-entries file-entries)) acc]
           [else
            (let ([w (write-refs-page! out-dir (cx:file_entries-path file-entries)
                                       (refs-items file-entries groups))])
              (make-refs_written
               (append (refs_written-pages w) (refs_written-pages acc))
               (append (refs_written-links w) (refs_written-links acc))))]))
       (make-refs_written '() '())
       entries)))

  ;; Writes the references page of one file, and gives the page's record and its
  ;; links. The record carries the ids the page wrote as it wrote them, so a row
  ;; or a link that names an id the page does not hold dangles, whatever the
  ;; file's page holds (§10).
  (define (write-refs-page! out-dir path items)
    (let-values ([(html hrefs page) (refs-page path items)])
      (let ([name (refs-name path)])
        (write-utf8-file! (string-append out-dir "/" name) html)
        (make-refs_written (list page) (links-of name hrefs)))))

  ;;; The name index

  ;; Writes the name index and the search data into out-dir (spec §8, §9): one
  ;; page of every definition the run's files hold, and the same rows as the
  ;; script the search box reads. It runs after the references pages, whose
  ;; entries are the rows, and it writes both files or neither. entries: the
  ;; run's (list cx:file_entries). Gives the index's links, in the order it
  ;; wrote them, for the self-check. A run whose files define nothing writes an
  ;; empty table and not no page: every page's header links it.
  (define (write-names! out-dir entries)
    (let ([rows (names-rows entries)])
      (let-values ([(html hrefs) (names-page rows)])
        (write-utf8-file! (string-append out-dir "/" names-name) html)
        (write-utf8-file! (string-append out-dir "/" names-data-name)
                          (names-data rows))
        (links-of names-name hrefs))))

  ;;; The run

  ;; What a run gives: the links that don't resolve, none in the good case
  ;; (spec §10), and how many names the report holds (§4.7).
  (define-record-type run_result
    (fields dangling total)
    (sealed #t))

  ;; Writes every page, the unresolved report, the entry page, the tree and
  ;; the assets into out-dir. An empty file list is an error, not a run that
  ;; writes the entry page for no files. The index goes first, since a page
  ;; resolves its names against every other file (§5.2, §10).
  (define (run root list-file out-dir)
    (let* ([paths (read-paths list-file)]
           [index (build-index root paths)]
           [chr-index (build-chr-index root paths)])
      (when (null? paths)
        (error 'run (string-append "empty file list: " list-file)))
      (index-add-top-level-names! index (chr-index-names chr-index))
      ;; The schema libraries of the `.chr` files, so that a Scheme file's
      ;; `(ychr ground-types M)` import is a library with names (§5.5), and the
      ;; programs of their groups, for a `(ychr generated P)` one (§6.5). Only
      ;; the programs a file imports are kept: an import is what a program
      ;; answers, and a directory nothing imports is none.
      (index-add-schema-modules! index (chr-schema-modules chr-index))
      (index-add-programs! index (chr-programs chr-index)
                           (index-imported-programs index))
      ;; Every Note of the repo, both languages', in the one env every page
      ;; resolves against (§7): a `.chr` page's citations need the Scheme Notes
      ;; and the `.chr` ones alike, and this is the one file with both indexes
      ;; (§10, Note [The run's Notes, and who looks a title up] in (ychr
      ;; ground-types cx_page)).
      (index-add-notes! index (chr-index-notes chr-index))
      (copy-assets! root out-dir)
      (let* ([written
              (fold-left
               (lambda (acc path)
                 (let ([w (write-page! index chr-index root out-dir path)])
                   (make-written (append (written-pages w) (written-pages acc))
                                 (append (written-links w) (written-links acc))
                                 (append (written-uses w) (written-uses acc))
                                 (append (written-entries w) (written-entries acc))
                                 (append (written-gaps w) (written-gaps acc)))))
               (make-written '() '() '() '() '())
               paths)]
             [refs (write-refs! out-dir (written-uses written) (written-entries written))]
             [name-links (write-names! out-dir (written-entries written))]
             [report (write-report! index out-dir (written-gaps written))]
             [trees (append (write-entry-page! out-dir paths (report-total report))
                            (write-tree-page! out-dir paths))]
             [dangling (check-links paths (written-pages written)
                                    (refs_written-pages refs)
                                    (append name-links trees (report-links report)
                                            (refs_written-links refs)
                                            (written-links written)))])
        (make-run_result dangling (report-total report)))))

  ;;; The unresolved report

  ;; The report page and what the run says about it (spec §4.7, Q1): the
  ;; names split into the counted and the uncounted, the page written at the
  ;; output root, and its links.
  (define-record-type report
    (fields total links)
    (sealed #t))

  ;; Writes unresolved.html into out-dir from what the run's pages found, and
  ;; gives its total and its links. The total is the two counted sections'
  ;; (§4.7): the third section's citations are outside it.
  (define (write-report! index out-dir gaps)
    (let-values ([(counted uncounted) (split-unresolved index gaps)])
      (let-values ([(html hrefs) (unresolved-page counted uncounted (miss-files gaps))])
        (write-utf8-file! (string-append out-dir "/" unresolved-name) html)
        (make-report (report-count counted uncounted)
                     (links-of unresolved-name hrefs)))))

  ;; How many names the two sections hold.
  (define (report-count counted uncounted)
    (fold-left (lambda (n files)
                 (+ n (fold-left (lambda (m file)
                                   (+ m (length (cx:unresolved_file-names file))))
                                 0 files)))
               0 (list counted uncounted)))

  ;;; The report

  ;; A monotonic clock in milliseconds: the run's own wall time, which §13's
  ;; 10 s target is measured against (D36). A wall clock that NTP moves would
  ;; print a lie, and this is the clock the smoke test measures with.
  (define (now-ms)
    (let ([t (current-time 'time-monotonic)])
      (+ (* (time-second t) 1000) (quotient (time-nanosecond t) 1000000))))

  ;; Reports c on stderr, as one line.
  (define (say-error! c)
    (put-string (current-error-port) "explorer: ")
    (display-condition c (current-error-port))
    (newline (current-error-port)))

  ;; Prints the usage line on stderr.
  (define (usage)
    (put-string (current-error-port) "usage: explore.ss ROOT LIST OUT\n"))

  ;; Prints the links that don't resolve on stderr, one per line: a bug
  ;; in the generator, so the run fails.
  (define (report-dangling! dangling)
    (for-each
     (lambda (link)
       (put-string (current-error-port) "explorer: dangling link: ")
       (put-string (current-error-port) (cx:link-page link))
       (put-string (current-error-port) ": ")
       (put-string (current-error-port) (cx:link-href link))
       (newline (current-error-port)))
     dangling))

  ;; main : (list string) → number. args: the repo root, the file list
  ;; and the output dir. Writes the pages and prints the entry page, the
  ;; unresolved count and the run's time. Returns the exit status: 0 the
  ;; pages were written, 1 the run failed, 2 bad usage.
  (define (main args)
    (match args
      [(cons root (cons list-file (cons out-dir ())))
       (let* ([start (now-ms)]
              [result (guard (c [else (say-error! c) none])
                        (some (run root list-file out-dir)))]
              [seconds (/ (- (now-ms) start) 1000.0)])
         (if result
             (let ([dangling (run_result-dangling result)]
                   [total (run_result-total result)])
               (if (null? dangling)
                   (begin
                     (printf "explorer: ~a\n"
                             (string-append out-dir "/" index-name))
                     ;; The count of the report's two counted sections (§4.7,
                     ;; Q1): a name nothing places is no error, so the run says
                     ;; the number and exits 0 (D14).
                     (printf "explorer: ~a unresolved names\n" total)
                     ;; The run's wall time, one decimal (§13's 10 s target,
                     ;; D36): the hand-off reads it, and the smoke test warns
                     ;; on it.
                     (printf "explorer: ~,1f s\n" seconds)
                     0)
                   (begin (report-dangling! dangling) 1)))
             1))]
      [else
       (usage)
       2])))
