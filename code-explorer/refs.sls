;;; The references pages (spec §8, §10 step 3): the run's uses grouped by the
;;; definition they name, the entries that hold the groups, and the page they
;;; make.
;;;
;;; The join is one key, (definition path, anchor): a use is put under the
;;; definition it names and never under the file it is written in. A row quotes
;;; the using file's line, which is why the uses are listed in a page of their own
;;; (§10).
(library (code-explorer refs)
  (export
    ;; The join: the run's uses by definition, and one definition's entry with
    ;; the files that use it
    uses-by-definition refs-items
    ;; The page of one file
    refs-page)
  (import (chezscheme) (vhc std)
          (code-explorer page) (code-explorer link)
          (prefix (ychr ground-types cx_page) cx:))

  #| Note [A use with no entry is no row]

  A use names an anchor, and an anchor is `def:` for a definition or `exp:` for
  a name an export list holds alone (§4.4). An `exp:` name is no definition
  (§8), so no entry of the file holds it and a use of one has nowhere to go:
  refs-items walks the file's entries and takes the groups they hold, so a group
  no entry holds is dropped there. Silently: nothing is wrong — the anchor is
  the export list's own and the use of it is real — and a report line for it
  would be a line about a page that is not wrong. A row under no heading is the
  one thing a page cannot show.

  The same drop keeps a two-file run honest. `main.ss`'s `Makefile` and
  `vhc/std.sls` name definitions whose files this run does not read, and a use
  of one appears under no entry at all, in no page.
  |#

  ;;; The join

  ;; The run's uses grouped by the definition they name (spec §8, §10 step 3): one
  ;; group per definition and file the use is written in, the groups of one
  ;; definition together, the definitions in ascending order of the path that
  ;; defines them and then of their anchors, and each definition's groups in
  ;; ascending path order of the file that uses it. file-uses is the run's records,
  ;; one per file that holds uses, in reverse file-list order: it is sorted here,
  ;; so no page's order is git's.
  (define (uses-by-definition file-uses)
    (let ([buckets (make-hashtable string-hash string=?)])
      (for-each
       (lambda (record)
         (for-each (lambda (use) (add-use! buckets (cx:file_uses-path record) use))
                   (cx:file_uses-uses record)))
       (list-sort file-uses-before? file-uses))
      (let loop ([keys (list-sort string<? (vector->list (hashtable-keys buckets)))]
                 [done '()])
        (cond
          [(null? keys) (reverse done)]
          [else
           (loop (cdr keys)
                 (fold-left (lambda (acc group) (cons (group-in-order group) acc))
                            done
                            (reverse (table-list buckets (car keys)))))]))))

  ;; Is a before b by the path of the file whose uses it holds? Two records never
  ;; name one file, and the sort moves records and never the uses inside one, so a
  ;; group's rows keep the pass's order.
  (define (file-uses-before? a b)
    (string<? (cx:file_uses-path a) (cx:file_uses-path b)))

  ;; Puts one use in the bucket of the definition it names: a file's uses of one
  ;; definition are one group, however far apart their lines are. A bucket holds
  ;; its groups and a group its rows newest first, and both are read once, at the
  ;; end: the bucket's groups by the flush below, a group's rows by `group-in-order`.
  (define (add-use! buckets path use)
    (let* ([definition (cx:use-definition_path use)]
           [anchor (cx:use-anchor use)]
           [key (definition-key definition anchor)]
           [groups (table-list buckets key)])
      (hashtable-set!
       buckets key
       (if (and (pair? groups)
                (string=? path (cx:refs_group-path (car groups))))
           (cons (group-with-uses (car groups)
                                  (cons use (cx:refs_group-uses (car groups))))
                 (cdr groups))
           (cons (cx:make-refs_group definition anchor path (list use))
                 groups)))))

  ;; group with its rows as uses says: a group is rebuilt and not mutated, like
  ;; every record here.
  (define (group-with-uses group uses)
    (cx:make-refs_group (cx:refs_group-definition_path group)
                        (cx:refs_group-anchor group)
                        (cx:refs_group-path group)
                        uses))

  ;; group with its rows in the pass's order, which is the order they are read in:
  ;; they were consed newest first as the bucket grew.
  (define (group-in-order group)
    (group-with-uses group (reverse (cx:refs_group-uses group))))

  ;; The list a table holds for key, and its own empty for a key nothing has written
  ;; yet: (vhc std)'s hashtable-lookup, whose miss is `none`, in the two places here
  ;; where a table grows a list.
  (define (table-list table key)
    (let ([found (hashtable-lookup table key)])
      (if found found '())))

  ;; The key of a definition's bucket: the path of the file that defines it, a NUL
  ;; byte and the anchor. The NUL stands in no path a run reads (the list comes
  ;; from git, whose paths hold no NUL) and sorts before every byte an anchor is
  ;; made of, so string<? orders two keys by path first and anchor second.
  (define (definition-key definition anchor)
    (string-append definition (string #\nul) anchor))

  ;;; One definition's entry

  ;; One item per entry of the file (spec §8), in the file's order: the entry, and
  ;; the groups of the uses that name it, in the order the join left them, which is
  ;; ascending path order of the file that uses it. An entry nothing uses is still
  ;; an item, with no groups: the page says so in a sentence. The rest of the run's
  ;; groups are another file's definitions, or an anchor of this file that no entry
  ;; holds (Note [A use with no entry is no row]) — both dropped, and dropped here.
  (define (refs-items entries groups)
    (let ([path (cx:file_entries-path entries)]
          [by-anchor (make-hashtable string-hash string=?)])
      (for-each
       (lambda (group)
         (when (string=? path (cx:refs_group-definition_path group))
           (let ([anchor (cx:refs_group-anchor group)])
             (hashtable-set! by-anchor anchor
                             (cons group (table-list by-anchor anchor))))))
       groups)
      (map (lambda (entry)
             (cx:make-refs_item
              entry
              (reverse (table-list by-anchor (cx:refs_entry-anchor entry)))))
           (cx:file_entries-entries entries))))

  ;;; The page
  ;;; One document per file that has entries, shaped like a file's own page: the
  ;;; same head, foot and sidebar frame, and a header that names the file and
  ;;; links it. The sidebar opens at the file's page, since that is where its
  ;;; code is (§8).

  ;; The sentence an entry no file uses gets, where its rows would go (spec §8).
  (define no-use-sentence "No use in the repo.")

  ;; The references page of the file at path (spec §8, §10): the document, the
  ;; hrefs it wrote in the order it wrote them, and the page as the run records
  ;; it — the ids its entries anchored, which the self-check reads. items: the
  ;; file's (list cx:refs_item), in the file's order, from refs-items. Three
  ;; values, as file-page gives them.
  ;;
  ;; The style sheet, the frame's tree and the script are the three hrefs page.sls
  ;; names for this page, so they are named here and go first; every other href —
  ;; the header's and the body's — and every id is collected by the writer that
  ;; writes it, so what the run records is what the markup holds. The script is
  ;; written last, as on a file's page: a references page carries the same header,
  ;; and the box belongs to the header (§4.1, §9).
  ;;
  ;; The page hangs off `refs/` where the file's page hangs off `src/`, two
  ;; siblings: it takes the same number of steps up (spec §3).
  (define (refs-page path items)
    (let* ([up (up-prefix (depth-of path))]
           [style-href (string-append up style-name)]
           [tree (tree-href up (page-name path))]
           [script-href (string-append up script-name)])
      (let-values ([(port page-text) (open-string-output-port)])
        (put-page-head! port
                        (string-append path " - references - VHC code explorer")
                        style-href (some "file-page"))
        (put-frame! port tree)
        (let ([written (put-refs-body! port up (string-append up index-name)
                                       (string-append up names-name)
                                       (string-append up (page-name path))
                                       path items)])
          (put-script! port script-href)
          (put-page-foot! port)
          (values (page-text)
                  (append (list style-href tree) (reverse (fst written))
                          (list script-href))
                  (cx:make-refs_page path (reverse (snd written))))))))

  ;; The body of a references page: the header, the entries, and the tags around
  ;; them. Gives the pair the writers below hand on: the hrefs they wrote and the
  ;; ids they anchored, each newest first.
  (define (put-refs-body! port up home-href names-href file-href path items)
    (let ([written (put-refs-header! port home-href names-href file-href path)])
      (put-string port "<main class=\"refs\">\n")
      (let ([written (fold-left (lambda (inner item) (put-item! port up item inner))
                                written items)])
        (put-string port "</main>\n")
        written)))

  ;; The header: the two head links page.sls writes, then the file this page is
  ;; about, linking its page (spec §4.1, §8). This page has no crumbs, so the
  ;; file's h1 follows the two root links. Gives the pair with its three hrefs
  ;; on it.
  (define (put-refs-header! port home-href names-href file-href path)
    (put-string port "<header class=\"head\">")
    (put-head-links! port home-href (some names-href))
    (put-string port " <h1>References: ")
    (put-string port "<a class=\"file\" href=\"")
    (put-string port (escape-text file-href))
    (put-string port "\">")
    (put-string port (escape-text path))
    (put-string port "</a></h1></header>\n")
    (pair (list file-href names-href home-href) '()))

  ;; One entry (spec §8): its anchor as the id — the same string the file's page
  ;; holds, so a link from there lands here — then its name and the word of its
  ;; kind. Two `.chr` declarations may name one name, and the word is what tells
  ;; their entries apart. Gives the pair with the id on it, then its groups'.
  (define (put-item! port up item written)
    (let* ([entry (cx:refs_item-entry item)]
           [anchor (cx:refs_entry-anchor entry)]
           [groups (cx:refs_item-groups item)]
           [written (pair (fst written) (cons anchor (snd written)))])
      (put-string port "<h2 id=\"")
      (put-string port (escape-text anchor))
      (put-string port "\">")
      (put-string port (escape-text (cx:refs_entry-name entry)))
      (put-string port " <span class=\"kind\">")
      (put-string port (refs-kind->word (cx:refs_entry-kind entry)))
      (put-string port "</span></h2>\n")
      (cond
        [(null? groups)
         (put-string port "<p class=\"gap\">")
         (put-string port no-use-sentence)
         (put-string port "</p>\n")
         written]
        [else
         (fold-left (lambda (inner group) (put-group! port up group inner))
                    written groups)])))

  ;; One file's uses of the entry: its heading, which links its page, and its rows
  ;; in the order the page pass found them, which is the source's. The page's href
  ;; is built once and is both the heading's and the rows'.
  (define (put-group! port up group written)
    (let* ([path (cx:refs_group-path group)]
           [page-href (string-append up (page-name path))]
           [written (pair (cons page-href (fst written)) (snd written))])
      (put-string port "<h3><a class=\"file\" href=\"")
      (put-string port (escape-text page-href))
      (put-string port "\">")
      (put-string port (escape-text path))
      (put-string port "</a></h3>\n<ul>\n")
      (let ([written (fold-left
                      (lambda (inner use) (put-row! port page-href use inner))
                      written
                      (cx:refs_group-uses group))])
        (put-string port "</ul>\n")
        written)))

  ;; One use: its line number as the link's text, and the line itself in a span
  ;; the sheet sets in the code's font, its indentation kept. A guessed use carries
  ;; the second class on the link and says no more: the words for why are a code
  ;; page's (§4.6).
  (define (put-row! port page-href use written)
    (let* ([line (number->string (cx:use-line use))]
           [href (string-append page-href "#L" line)])
      (put-string port "<li><a")
      (when (cx:use-guess use) (put-string port " class=\"guess\""))
      (put-string port " href=\"")
      (put-string port (escape-text href))
      (put-string port "\">L")
      (put-string port line)
      (put-string port "</a> <span class=\"src\">")
      (put-string port (escape-text (cx:use-text use)))
      (put-string port "</span></li>\n")
      (pair (cons href (fst written)) (snd written)))))
