;;; The unresolved report (spec §4.7, §2, Q1): the names that resolve to
;;; nothing, split into the counted ones — the gaps the page exists for — and
;;; the ones no count can judge, a file's names beside a library the index has
;;; no list for. The split is a pure function of the gaps the page pass built
;;; and of the index — not of the resolutions themselves, which only the page
;;; pass holds (G11). The page is one HTML document at the output root,
;;; written by the link step beside the entry page and the tree.
;;;
;;; Its third section is the citations that find no Note, outside the total the
;;; other two sections add up to (§7): see Note [A citation is a use of a Note]
;;; in (ychr ground-types cx_scheme).
(library (code-explorer unresolved)
  (export
    ;; A resolution's unresolved names, as the report's records
    unresolved-names
    ;; The split
    split-unresolved
    ;; The third section's rows: a file's citations that find no Note, and the
    ;; same for the run
    citation-misses miss-files
    ;; Whether a file's resolution leans on a library without a source here
    leans-outside?
    ;; The page
    unresolved-page)
  (import (chezscheme)
          (vhc std) (vhc match)
          (code-explorer text) (code-explorer page) (code-explorer link)
          (code-explorer scheme-resolve) (code-explorer scheme-index)
          (prefix (ychr ground-types cx_page) cx:)
          (prefix (ychr ground-types cx_scheme) cs:))

  ;;; The split

  ;; The run's unresolved names in two lists (spec §4.7, Q1): the counted
  ;; ones, and the ones a file that leans cannot settle — a file with a name
  ;; in a library the index has no list for, which the repo may define
  ;; elsewhere or may not, so a name no file of the repo defines beside it
  ;; may be that library's as easily as a typo. Both are
  ;; (list cx:unresolved_file) in path order, each file's names in line
  ;; order. gaps: the run's (list cx:file_gaps), which the run builds in path
  ;; order by prepending, so the loop prepends too and the two agree without
  ;; a sort; index: the run's index, and the one question a whole repo
  ;; answers (does any file define this name). What leans is the page's own
  ;; record: the pass that resolved the names asked it (G11).
  ;; A `host:` call is counted whatever the file leans on (§6.3's last bullet):
  ;; its only possible answer is a Scheme definition, and no Scheme use of a name
  ;; nothing defines is reported anywhere else, so the leaning question would
  ;; hide a name the repo has nowhere. The record keeps those apart from the
  ;; names for this reason, and both lists are read here.
  (define (split-unresolved index gaps)
    (let loop ([rest gaps] [counted '()] [uncounted '()])
      (cond
        [(null? rest) (values counted uncounted)]
        [else
         (let* ([gap (car rest)]
                [path (cx:file_gaps-path gap)]
                [names (cx:file_gaps-names gap)]
                [hosts (cx:file_gaps-hosts gap)]
                [judged? (cx:file_gaps-leans gap)])
           (cond
             [(and (null? names) (null? hosts)) (loop (cdr rest) counted uncounted)]
             [judged?
              (let-values ([(mine theirs)
                            (partition (lambda (name)
                                         (index-top-level-name?
                                          index (cx:unresolved_name-name name)))
                                       names)])
                (loop (cdr rest)
                      (add-file path (names-with-hosts mine hosts) counted)
                      (add-file path theirs uncounted)))]
             [else (loop (cdr rest)
                         (add-file path (names-with-hosts names hosts) counted)
                         uncounted)]))])))

  ;; One file's names in line order, its unplaced ones and its `host:` calls'
  ;; alike (§4.7): both lists are in line order and neither is sorted again, so
  ;; a name that comes first in the file comes first here. A line may hold both,
  ;; which is why the two are merged and not appended.
  (define (names-with-hosts names hosts)
    (cond
      [(null? hosts) names]
      [(null? names) hosts]
      [(<= (cx:unresolved_name-line (car hosts)) (cx:unresolved_name-line (car names)))
       (cons (car hosts) (names-with-hosts names (cdr hosts)))]
      [else (cons (car names) (names-with-hosts (cdr names) hosts))]))

  ;; A file's names added to the report's list, when it has any: a file with
  ;; no unresolved name is in no section.
  (define (add-file path names files)
    (if (null? names)
        files
        (cons (cx:make-unresolved_file path names) files)))

  ;;; What a file gives the report

  ;; Does the file take names from a library whose names nobody has? An
  ;; external role is the one sign of it — no file of the repo claimed the
  ;; name, and no import of the file said which library it is (§4.7) — but a
  ;; library the index can judge every name of is no such library: the two
  ;; lists it has (D30), and a program of the run, which exports the
  ;; constraints its modules declare and no other name (§6.5). A name of one of
  ;; those is no name the explorer cannot judge, so a typo beside it is a typo.
  ;; The test is an external role of a library the index has no list and no
  ;; program for, which is what keeps a file with no import counting its typos
  ;; (D29).
  ;; The page pass that resolved the file asks this, and its gap carries the
  ;; answer (G11): that is why this is out here and not a step of the split.
  (define (leans-outside? index resolved)
    (some? (memp (lambda (occ)
                   (match (cs:occurrence-role occ)
                     [(cs:external library)
                      (not (index-judged-library? index library))]
                     [else #f]))
                 (cs:resolved-occurrences resolved))))

  ;; One resolution's records, in line order: extract asks each name site for
  ;; the list it adds to, and the walk is this and no caller's (§4.7, §7).
  (define (records-of resolved extract)
    (reverse
     (fold-left (lambda (acc occ) (extract occ acc))
                '()
                (cs:resolved-occurrences resolved))))

  ;; The unresolved names of a resolution, in line order, as the report's
  ;; records: the page pass asks this of every file it resolved, and a test
  ;; asks it of a resolution it made itself, so it is here and not in the
  ;; pass.
  (define (unresolved-names resolved)
    (records-of
     resolved
     (lambda (occ acc)
       (match (cs:occurrence-role occ)
         [(cs:unresolved)
          (cons (cx:make-unresolved_name
                 (cs:token-text (cs:occurrence-token occ))
                 (cs:token-line (cs:occurrence-token occ)))
                acc)]
         [else acc]))))

  ;;; The report's third section

  ;; The citations of one resolution that found no Note (§7), in line order, as
  ;; the report's records: the page pass asks this of every file it resolved, so
  ;; that the row a citation gets and the class its page draws it with are one
  ;; answer. Its name is the title the citation spells, and its line the line of
  ;; the comment the word is on.
  (define (citation-misses resolved)
    (records-of
     resolved
     (lambda (occ acc)
       (match (cs:occurrence-role occ)
         [(cs:citation_miss title run)
          (cons (cx:make-unresolved_name
                 title (+ (cs:token-line (cs:occurrence-token occ))
                          (cs:note_run-line run)))
                acc)]
         [else acc]))))

  ;; The run's misses as the third section's files, in path order like the other
  ;; two sections' (§4.7): a file with no miss is in no file of the list.
  ;; gaps is the run's (list cx:file_gaps), which the run builds in path order
  ;; by prepending, so the loop prepends too and the two agree without a sort.
  (define (miss-files gaps)
    (let loop ([rest gaps] [found '()])
      (if (null? rest)
          found
          (let ([gap (car rest)])
            (loop (cdr rest)
                  (add-file (cx:file_gaps-path gap) (cx:file_gaps-citations gap)
                            found))))))

  ;;; The page

  ;; The page of the report (spec §4.7): its total, the counted names by file
  ;; with a link to each line, and the names no count can judge by file. It
  ;; sits at the output root, so its hrefs are root-relative like the two
  ;; trees' and it has no sidebar (G9). Second value: the hrefs it wrote, in
  ;; order: the style sheet's, the entry page's, then every file and line it
  ;; links.
  (define (unresolved-page counted uncounted misses)
    (let-values ([(body hrefs) (report-body counted uncounted misses)])
      (values
       (call-with-string-output-port
        (lambda (port)
          (put-page-head! port "VHC code explorer: unresolved names" style-name none)
          (put-string port "<header class=\"head\"><a class=\"home\" href=\"")
          (put-string port index-name)
          (put-string port "\">VHC code explorer</a> <h1>Unresolved names</h1></header>\n")
          (put-string port "<main>\n")
          (put-string port body)
          (put-string port "</main>\n")
          (put-page-foot! port)))
       (cons style-name (cons index-name hrefs)))))

  ;; The body of the report and the hrefs it holds: the total, which is the two
  ;; counted sections' and no third's, and the three sections (§4.7, §7).
  (define (report-body counted uncounted misses)
    (let-values ([(counted-html counted-hrefs)
                  (section "counted" "Counted" counted-words counted-empty counted)])
      (let-values ([(uncounted-html uncounted-hrefs)
                    (section "uncounted" "Not counted" uncounted-words
                             uncounted-empty uncounted)])
        (let-values ([(miss-html miss-hrefs)
                      (section "citations" "Citations that find no Note" miss-words
                               miss-empty misses)])
          (values
           (string-append
            "<p class=\"total\">" (number->string (total-of counted uncounted))
            " unresolved names: " (number->string (names-of counted)) " counted, "
            (number->string (names-of uncounted)) " not counted.</p>\n"
            counted-html uncounted-html miss-html)
           (append counted-hrefs uncounted-hrefs miss-hrefs))))))

  ;; The counted section's words, and the uncounted one's (spec §4.7, Q1).
  ;; A pattern head is the one gap that says no more than its own spelling
  ;; allows: it is a constructor's name, so a builtin of that spelling is
  ;; nobody's and is here too (D44).
  (define counted-words
    (string-append "A name here resolves to nothing: no binding of its file, "
                   "no definition in the repo, and no import placed it. A "
                   "match pattern's head is a constructor's name, so a builtin "
                   "of that spelling is nobody's and is here too. It is a gap "
                   "in the resolver or a name nothing defines."))

  ;; Q1's sentence: the page says what the second section cannot judge.
  (define uncounted-words
    (string-append "These files import libraries the repo has no source for, "
                   "so a name here may be one of theirs: a typo in such a file "
                   "is invisible."))

  ;; The third section's sentence: most of its rows are no error, and saying so
  ;; is what keeps a reader from reading the list as a bug (§7, §8 item 3).
  (define miss-words
    (string-append "A citation here names a Note the repo has not got: GHC's and "
                   "the plugin's are cited too, and this is not an error."))

  ;; The sentence a section shows instead of an empty list.
  (define counted-empty "No counted name: every name of every file resolves.")
  (define uncounted-empty "No uncounted name: no file leans on a library the repo has no source for.")
  (define miss-empty "No citation is missing its Note.")

  ;; One section: its class, its heading and count, the sentence it shows, the
  ;; sentence it shows instead when it has no file, and its files. The hrefs are
  ;; the file links and the line links, in order.
  (define (section class heading words empty files)
    (let ([n (names-of files)])
      (values
       (string-append
        "<section class=\"" class "\">\n<h2>" heading ": "
        (number->string n) "</h2>\n<p class=\"gap\">"
        (escape-text (if (= n 0) empty words))
        "</p>\n"
        (files-html files)
        "</section>\n")
       (files-hrefs files))))

  ;; The files of a section: each a heading linking its page, and its names
  ;; as a list of links to their lines. A section with no file writes nothing.
  (define (files-html files)
    (call-with-string-output-port
     (lambda (port)
       (for-each
        (lambda (file)
          (let ([path (cx:unresolved_file-path file)])
            (put-string port "<h3><a class=\"file\" href=\"")
            (put-string port (escape-text (page-name path)))
            (put-string port "\">")
            (put-string port (escape-text path))
            (put-string port "</a></h3>\n<ul class=\"unresolved-list\">\n")
            (for-each
             (lambda (name)
               (put-string port "<li><a href=\"")
               (put-string port (escape-text (line-href path name)))
               (put-string port "\">")
               (put-string port (escape-text (cx:unresolved_name-name name)))
               (put-string port "</a></li>\n"))
             (cx:unresolved_file-names file))
            (put-string port "</ul>\n")))
        files))))

  ;; The href of a name: its file's page and its line (spec §4.2).
  (define (line-href path name)
    (string-append (page-name path) "#L"
                   (number->string (cx:unresolved_name-line name))))

  ;; The hrefs of a section's files, in order: each file's page and then its
  ;; names' lines. The loop builds the list backwards — a file's block
  ;; reversed, in front — and one `reverse` at the end turns it round, so the
  ;; copying is that block's alone and never the list built so far, which
  ;; would be quadratic in the report's links (spec §13).
  (define (files-hrefs files)
    (reverse
     (fold-left
      (lambda (acc file)
        (let* ([path (cx:unresolved_file-path file)]
               [block (cons (page-name path)
                            (map (lambda (name) (line-href path name))
                                 (cx:unresolved_file-names file)))])
          (append (reverse block) acc)))
      '()
      files)))

  ;; The names of a section's files.
  (define (names-of files)
    (fold-left (lambda (n file) (+ n (length (cx:unresolved_file-names file))))
               0 files))

  ;; The names of both sections.
  (define (total-of counted uncounted)
    (+ (names-of counted) (names-of uncounted))))
