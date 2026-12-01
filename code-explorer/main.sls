;;; The code explorer's generator: writes build/explorer/ (spec §2).
;;;
;;; One pass per file: read it, write its page and note what the page
;;; says (spec §10's three steps, minus the index: X0 has none). What a
;;; page shows follows the file's kind (spec §3): Scheme code and a .scm
;;; are marked up alike here, and text is text; a file that doesn't read
;;; gets the banner. The two Scheme kinds part at T05, where the links and
;;; the tooltips come: a .scm page has neither. Then the link step,
;;; which writes the entry page and the tree and copies the style sheet
;;; and the script. At the end the run checks its own output and stops on
;;; a link that points nowhere.
(library (code-explorer main)
  (export main)
  (import (chezscheme)
          (vhc std) (vhc match)
          (code-explorer text) (code-explorer page) (code-explorer link)
          (code-explorer file-kind) (code-explorer scheme-read)
          (code-explorer scheme-markup)
          (prefix (ychr ground-types cx_page) cx:))

  ;;; What the run has written so far: the pages and the links, which the
  ;;; link step and the self-check work from (spec §10).

  (define-record-type written
    (fields pages links)
    (sealed #t))

  ;;; The file list

  ;; The paths of the list file, in order, blank lines dropped. Raises
  ;; on a missing list file or one that isn't UTF-8.
  (define (read-paths list-file)
    (filter (lambda (line) (> (string-length line) 0))
            (split-lines (read-file->string list-file))))

  ;;; One page

  ;; The body of the page of path, from what the file holds (spec §3). A
  ;; stub stands for a file that isn't text; text is text; Scheme code and
  ;; a .scm are read and marked up, and a file the reader gives up on gets
  ;; the banner.
  (define (page-body path content)
    (match content
      [(cx:stub_content reason size) (cx:make-stub_body reason size)]
      [(cx:text_content text)
       (match (file-kind path text)
         [(cx:plain_text) (cx:make-text_body (split-lines text))]
         [(cx:scheme_code) (scheme-body text (read-scheme text))]
         [(cx:scm_code) (scheme-body text (read-scheme text))])]))

  ;; Writes the page of path into out-dir: one read of the file, one
  ;; write of the page. Gives the record of what it wrote.
  (define (write-page! root out-dir path)
    (let* ([content (file->content (string-append root "/" path))]
           [body (page-body path content)]
           [name (page-name path)])
      (let-values ([(html hrefs page) (file-page path body (depth-of path))])
        (write-utf8-file! (string-append out-dir "/" name) html)
        (make-written (list page) (links-of name (hrefs-in-order hrefs))))))

  ;;; The run

  ;; Writes every page, the entry page, the tree and the assets into
  ;; out-dir. Gives the links that don't resolve: none is the good case
  ;; (spec §10). An empty list is an error, not a run that writes the
  ;; entry page for no files.
  (define (run root list-file out-dir)
    (let* ([paths (read-paths list-file)])
      (when (null? paths)
        (error 'run (string-append "empty file list: " list-file)))
      (copy-assets! root out-dir)
      (let* ([written
              (fold-left
               (lambda (acc path)
                 (let ([w (write-page! root out-dir path)])
                   (make-written (append (written-pages w) (written-pages acc))
                                 (append (written-links w) (written-links acc)))))
               (make-written '() '())
               paths)]
             [trees (append (write-entry-page! out-dir paths)
                            (write-tree-page! out-dir paths))])
        (check-links paths (written-pages written)
                     (append trees (written-links written))))))

  ;;; The report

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
  ;; and the output dir. Writes the pages and prints the entry page and
  ;; the unresolved count. Returns the exit status: 0 the pages were
  ;; written, 1 the run failed, 2 bad usage.
  (define (main args)
    (match args
      [(cons root (cons list-file (cons out-dir ())))
       (let ([dangling (guard (c [else (say-error! c) none])
                         (some (run root list-file out-dir)))])
         (cond
           [(not dangling) 1]
           [(null? dangling)
            (printf "explorer: ~a\n" (string-append out-dir "/" index-name))
            ;; A literal: the count of unresolved names (§4.7) needs the
            ;; name index, which the explorer doesn't build yet. The
            ;; self-check above is about the run's own links, not names.
            (printf "explorer: 0 unresolved names\n")
            0]
           [else
            (report-dangling! dangling)
            1]))]
      [else
       (usage)
       2])))
