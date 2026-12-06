;;; Tests for (code-explorer refs): the join of the run's uses to the entries of
;;; the files that define them, the words a references entry shows for its kind,
;;; and the page they make (spec §8, §10 step 3).
;;;
;;; The run hands its records over in reverse file-list order, so the checks
;;; below feed them the way a run's `written` has them — the other way round, and
;;; the order the sort exists for.
;;;
;;; Everything is local to the let: run.ss loads every test file into one
;;; process, so a top-level define here would shadow another file's.
(import (chezscheme) (code-explorer refs) (code-explorer page)
        (code-explorer scheme-read) (code-explorer scheme-resolve)
        (code-explorer scheme-index) (code-explorer chr-index)
        (code-explorer text) (code-explorer tests harness) (vhc std)
        (prefix (ychr ground-types cx_page) cx:))

(let ()

  ;;; Uses made by hand

  ;; One use of `x/base.sls`'s `twice` on line, whose text is text: the two are
  ;; what a check reads back, so they are named here and nowhere else.
  (define (use line text)
    (cx:make-use "x/base.sls" "def:twice" line text #f))

  ;; One use of `x/base.sls`'s `missing`, which the file exports and does not
  ;; define: an `exp:` anchor, which no entry holds (§4.4, §8, D32).
  (define (exp-use line text)
    (cx:make-use "x/base.sls" "exp:missing" line text #f))

  ;; One use of `x/base.sls`'s `twice` that the resolver guessed: the second
  ;; class a row's link can carry (spec §4.4).
  (define (guessed-use line text)
    (cx:make-use "x/base.sls" "def:twice" line text #t))

  ;;; Reading a page

  ;; Does str hold sub? A page is one string here, and a check reads the piece it
  ;; names in it.
  (define (contains? str sub)
    (let ([len (string-length str)] [m (string-length sub)])
      (let loop ([i 0])
        (cond
          [(> (+ i m) len) #f]
          [(string=? (substring str i (+ i m)) sub) #t]
          [else (loop (+ i 1))]))))

  ;; How many times sub occurs in str.
  (define (count-of str sub)
    (let loop ([from 0] [n 0])
      (let ([at (position-of str sub from)])
        (cond
          [(not at) n]
          [else (loop (+ at 1) (+ n 1))]))))

  ;; Where sub starts in str at or after from, or #f.
  (define (position-of str sub from)
    (let ([len (string-length str)] [m (string-length sub)])
      (let loop ([i from])
        (cond
          [(> (+ i m) len) #f]
          [(string=? (substring str i (+ i m)) sub) i]
          [else (loop (+ i 1))]))))

  ;;; Views

  ;; The rows of one group, as the checks compare them: (line text) per use, in the
  ;; order the group holds them.
  (define (rows-view group)
    (map (lambda (u) (list (cx:use-line u) (cx:use-text u)))
         (cx:refs_group-uses group)))

  ;; One group as the checks compare it: the definition it is a group of, the file
  ;; its rows are written in, and its rows.
  (define (group-view group)
    (list (cx:refs_group-definition_path group) (cx:refs_group-anchor group)
          (cx:refs_group-path group) (rows-view group)))

  ;; One group as a page draws it: the file the rows are written in and its rows,
  ;; which is all the outside of a (definition, file) group says.
  (define (file-rows-view group)
    (list (cx:refs_group-path group) (rows-view group)))

  ;; One item as the checks compare it: the entry's anchor, its name, its kind and
  ;; the groups under it.
  (define (item-view item)
    (let ([e (cx:refs_item-entry item)])
      (list (cx:refs_entry-anchor e) (cx:refs_entry-name e) (cx:refs_entry-kind e)
            (map group-view (cx:refs_item-groups item)))))

  ;; What a join of one file's entries gives, as a list of items.
  (define (items-of file-entries groups)
    (map item-view (refs-items file-entries groups)))

  ;; The groups under one item, as the checks compare them.
  (define (groups-of item)
    (map group-view (cx:refs_item-groups item)))

  ;;; The join

  ;; The entries of `x/base.sls` that hold one anchor, which is the entry of a
  ;; definition named `twice`.
  (define twice-entry
    (cx:make-file_entries
     "x/base.sls"
     (list (cx:make-refs_entry "def:twice" "twice" cx:rk_definition 1))))

  ;; The entries of a file whose one definition nothing uses: the page check below
  ;; reads the sentence its page writes where its rows would go (§8).
  (define bump-entry
    (cx:make-file_entries
     "x/base.sls"
     (list (cx:make-refs_entry "def:bump" "bump" cx:rk_definition 1))))

  ;; `x/a.sls` uses the definition and the export, `x/b.sls` the definition; the
  ;; run gives the two records in reverse file-list order, b before a.
  (let* ([b (cx:make-file_uses "x/b.sls" (list (use 5 "(twice n)")))]
         [a (cx:make-file_uses "x/a.sls" (list (use 3 "(twice 1)")
                                               (exp-use 4 "(missing 1)")))]
         [groups (uses-by-definition (list b a))]
         [items (refs-items twice-entry groups)])
    ;; A definition's uses land under the entry that names it, not under the file
    ;; they are written in: the key is (definition path, anchor) (§8).
    (check-equal! "refs: a use lands under the entry it names"
                  (list (list "def:twice" "twice" cx:rk_definition
                              (list (list "x/base.sls" "def:twice" "x/a.sls"
                                          (list (list 3 "(twice 1)")))
                                    (list "x/base.sls" "def:twice" "x/b.sls"
                                          (list (list 5 "(twice n)"))))))
                  (map item-view items))

    ;; Fed in reverse, the groups come out in ascending path order: the sort is
    ;; the sort, and not the order `written` has (§8).
    (check-equal! "refs: the groups come in path order"
                  (list "x/a.sls" "x/b.sls")
                  (map cx:refs_group-path (cx:refs_item-groups (car items))))

    ;; A use of an anchor no entry holds is dropped in the join: the join makes
    ;; three groups — `twice`'s two files and `missing`'s one — and the entry takes
    ;; two, and nothing raises (Note [A use with no entry is no row]).
    (check-equal! "refs: a use of an anchor no entry holds is dropped"
                  (list 3 2)
                  (list (length groups)
                        (length (cx:refs_item-groups (car items)))))

    ;; The entry itself is untouched by the drop: the one the check above reads is
    ;; the one the first check reads.
    (check-equal! "refs: the drop leaves the entry untouched"
                  (list (list "x/base.sls" "def:twice" "x/a.sls"
                              (list (list 3 "(twice 1)")))
                        (list "x/base.sls" "def:twice" "x/b.sls"
                              (list (list 5 "(twice n)"))))
                  (groups-of (car items))))

  ;; A group's rows keep the pass's order, which is the source's, and not the line
  ;; order: the join does not sort a group (cx_page's Note [A use is what the
  ;; references pages need]).
  (let* ([a (cx:make-file_uses "x/a.sls" (list (use 9 "(twice 3)")
                                               (use 7 "(twice 2)")))]
         [items (refs-items twice-entry (uses-by-definition (list a)))])
    (check-equal! "refs: a group's rows are in the pass's order"
                  (list (list "x/a.sls" (list (list 9 "(twice 3)")
                                              (list 7 "(twice 2)"))))
                  (map file-rows-view (cx:refs_item-groups (car items)))))

  ;; Two uses of one anchor on one line are two rows, and they render alike: a use
  ;; has no column, so one line of a file that names a definition twice gives two
  ;; rows of one line and one text.
  (let* ([a (cx:make-file_uses "x/a.sls" (list (use 7 "(twice (twice 2))")
                                               (use 7 "(twice (twice 2))")))]
         [items (refs-items twice-entry (uses-by-definition (list a)))])
    (check-equal! "refs: two uses on one line are two identical rows"
                  (list (list 7 "(twice (twice 2))") (list 7 "(twice (twice 2))"))
                  (rows-view (car (cx:refs_item-groups (car items))))))

  ;; An entry nothing uses keeps its place in the file's order, with no group: a
  ;; page says "No use in the repo." where the entry is, and losing the entry
  ;; would drop the definition from the page (§8).
  (let* ([a (cx:make-file_uses "x/a.sls" (list (use 3 "(twice 1)")))]
         [the-entries (cx:make-file_entries
                       "x/base.sls"
                       (list (cx:make-refs_entry "def:bump" "bump"
                                                 cx:rk_definition 1)
                             (cx:make-refs_entry "def:twice" "twice"
                                                 cx:rk_definition 4)
                             (cx:make-refs_entry "def:secret" "secret"
                                                 cx:rk_record 8)))])
    (check-equal! "refs: an entry with no use keeps its place and says so"
                  (list (list "def:bump" "bump" cx:rk_definition '())
                        (list "def:twice" "twice" cx:rk_definition
                              (list (list "x/base.sls" "def:twice" "x/a.sls"
                                          (list (list 3 "(twice 1)")))))
                        (list "def:secret" "secret" cx:rk_record '()))
                  (items-of the-entries (uses-by-definition (list a)))))

  ;; Two files that define one name are two entries with a group each: a use's
  ;; definition path is half the key, so a use of `x/other.sls`'s `twice` is no row
  ;; of `x/base.sls`'s entry, and the anchor alone would have made it one.
  (let* ([other (cx:make-use "x/other.sls" "def:twice" 11 "(twice 4)" #f)]
         [a (cx:make-file_uses "x/a.sls" (list (use 3 "(twice 1)") other))]
         [groups (uses-by-definition (list a))]
         [other-entry (cx:make-file_entries
                       "x/other.sls"
                       (list (cx:make-refs_entry "def:twice" "twice"
                                                 cx:rk_definition 2)))])
    (check-equal! "refs: a namesake in another file is another entry's group"
                  (list (list (list "x/a.sls" (list (list 3 "(twice 1)"))))
                        (list (list "x/a.sls" (list (list 11 "(twice 4)")))))
                  (list (map file-rows-view
                             (cx:refs_item-groups (car (refs-items twice-entry groups))))
                        (map file-rows-view
                             (cx:refs_item-groups
                              (car (refs-items other-entry groups)))))))

  ;; A run with no use at all still gives every entry its item: a file nothing
  ;; uses is a page of entries that say so, and no group.
  (check-equal! "refs: a file whose definitions nothing uses has no group"
                (list (list "def:twice" "twice" cx:rk_definition '()) '())
                (list (car (items-of twice-entry (uses-by-definition '())))
                      (uses-by-definition '())))

  ;;; The kinds

  ;; The ten words, one per kind, in the closed list cx_page declares (§8): a
  ;; Scheme file's four, a `.chr` file's five, and a Note's. The check is the whole
  ;; list, so a kind with no word and two kinds with one fail here, and page.sls's
  ;; match is the list.
  (check-equal! "refs: a kind is one word from the closed list"
                (list "definition" "record" "condition" "syntax" "type"
                      "constructor" "field" "constraint" "function" "note")
                (list (refs-kind->word cx:rk_definition)
                      (refs-kind->word cx:rk_record)
                      (refs-kind->word cx:rk_condition)
                      (refs-kind->word cx:rk_syntax)
                      (refs-kind->word cx:rk_type)
                      (refs-kind->word cx:rk_constructor)
                      (refs-kind->word cx:rk_field)
                      (refs-kind->word cx:rk_constraint)
                      (refs-kind->word cx:rk_function)
                      (refs-kind->word cx:rk_note)))

  ;;; The page

  ;; The page of `x/base.sls`, a file one directory down, and what it wrote:
  ;; `x/a.sls` uses `twice` twice, once sure and once guessed.
  (let* ([a (cx:make-file_uses "x/a.sls" (list (use 5 "  (twice 1)")
                                               (guessed-use 6 "  (twice 2)")))]
         [items (refs-items twice-entry (uses-by-definition (list a)))])
    (let-values ([(html hrefs page) (refs-page "x/base.sls" items)])

      ;; The id is the anchor the file's page holds, so a link from that page
      ;; lands here (§8).
      (check! "refs: an entry is anchored by its definition's anchor"
              (contains? html
                         (string-append "<h2 id=\"def:twice\">twice "
                                        "<span class=\"kind\">definition</span></h2>")))

      ;; The page names its file, links it, and opens the sidebar at it: two
      ;; steps up from `refs/x/`, which is the depth the page sits at (§8).
      (check! "refs: the page names its file and opens the tree at it"
              (and (contains? html "src=\"../../tree.html?current=src/x/base.sls.html\"")
                   (contains? html
                              (string-append
                               "<a class=\"file\" href=\"../../src/x/base.sls.html\">"
                               "x/base.sls</a>"))))

      ;; A row links the line it quotes, at the page's own depth, and shows the
      ;; line in a span the sheet sets in the code's font (§8).
      (check! "refs: a row links its line at the page's depth"
              (contains? html
                         (string-append
                          "<li><a href=\"../../src/x/a.sls.html#L5\">L5</a> "
                          "<span class=\"src\">  (twice 1)</span></li>")))

      ;; The guess is the link's second class and nothing else: no code page's
      ;; `use` word reaches a references page (§4.4).
      (check! "refs: a guessed row's link carries the guess class"
              (and (contains? html
                              (string-append
                               "<li><a class=\"guess\" "
                               "href=\"../../src/x/a.sls.html#L6\">"))
                   (not (contains? html "class=\"use"))))

      ;; What the self-check reads: every href the page wrote, in the order it
      ;; wrote them — the head's, the frame's, the header's, the using file's
      ;; heading, each row's, and the script's last (§8, §9, §10).
      (check-equal! "refs: the page's hrefs are the ones it wrote, in order"
                    (list "../../assets/style.css"
                          "../../tree.html?current=src/x/base.sls.html"
                          "../../index.html"
                          "../../names.html"
                          "../../src/x/base.sls.html"
                          "../../src/x/a.sls.html"
                          "../../src/x/a.sls.html#L5"
                          "../../src/x/a.sls.html#L6"
                          "../../assets/script.js")
                    hrefs)

      ;; The name index sits in the head beside the home link, at this page's
      ;; depth, and there is one of it (§8, D38): a references page has no
      ;; crumbs, so the file's h1 follows the two root links.
      (check! "refs: the header links the name index at its depth"
              (and (contains? html
                              (string-append
                               "<a class=\"home\" href=\"../../index.html\">"
                               "VHC code explorer</a> "
                               "<a class=\"index\" href=\"../../names.html\">"
                               "names</a> <h1>References: "))
                   (= 1 (count-of html "<a class=\"index\""))))

      ;; The record carries the ids the page wrote, which are the entry's anchor
      ;; and nothing else: the self-check fails a row that names any other (§10).
      (check-equal! "refs: the run records the entry's id the page wrote"
                    (list "x/base.sls" (list "def:twice"))
                    (list (cx:refs_page-path page) (cx:refs_page-anchors page)))

      ;; One document, shaped like a file's page: a head, the sidebar's frame, a
      ;; header that links home, the entries, and the foot (§3, §8).
      (check! "refs: the page is one document with the sidebar"
              (and (contains? html "<!DOCTYPE html>\n<html lang=\"en\">\n")
                   (contains? html
                              "<iframe class=\"tree-frame\" title=\"File tree\" src=")
                   (contains? html "<main class=\"refs\">\n")
                   (contains? html
                              (string-append "</main>\n<script src=\""
                                             "../../assets/script.js\"></script>"
                                             "\n</body>\n</html>\n"))))

      ;; The box is the script's work and the header's, so the page a reader
      ;; reaches one click from a definition holds none of it in its markup
      ;; (§4.1, §9, D15) and loads the script once, at its own depth.
      (check-equal! "refs: the page loads the script and holds no box"
                    (list 1 0 0)
                    (list (count-of html "<script")
                          (count-of html "<input")
                          (count-of html "class=\"box\""))))

  ;; An entry nothing uses keeps its heading and gets the report's sentence where
  ;; its rows would go (§8).
  (let-values ([(html hrefs page)
                (refs-page "x/base.sls"
                           (refs-items bump-entry (uses-by-definition '())))])
    (check! "refs: a definition nothing uses says so on the page"
            (contains? html
                       (string-append "<h2 id=\"def:bump\">bump "
                                      "<span class=\"kind\">definition</span></h2>"
                                      "\n<p class=\"gap\">No use in the repo.</p>\n")))))
  ;;; A program's names on the references pages (spec §6.5, §8)

  (let ()
    ;; The two files of the repo that use `checker/checker.chr`'s
    ;; `check_library/4` through a `(ychr generated checker)` import: session.sls
    ;; opens a session with it, and tests/unit/infer.ss calls it. The index is
    ;; built here with the program's names added, as the run adds them
    ;; (code-explorer main).
    (define chr-index
      (build-chr-index "."
                       (list "checker/check_diag.chr" "checker/checker.chr"
                             "checker/check_schema.chr" "checker/cli.chr"
                             "checker/infer.chr" "checker/scope.chr"
                             "checker/sigs.chr" "checker/sx.chr"
                             "checker/syn.chr" "checker/ty.chr"
                             "checker/ty_print.chr" "checker/unify.chr"
                             "checker/xpat.chr" "chr/scheme.chr")))

    (define index
      (let ([built (build-index "." '("checker/session.sls" "tests/unit/infer.ss"))])
        (index-add-programs! built (chr-programs chr-index)
                             (index-imported-programs built))
        built))

    ;; One file's uses, as the page pass collects them: its text read and
    ;; resolved against the run's env.
    (define (uses-of path)
      (let* ([text (read-file->string path)]
             [result (read-scheme text)])
        (file-uses path (split-lines text) (resolve-file (index-env index) path result))))

    ;; The entries of `checker/checker.chr`'s page, and the uses of the two
    ;; files joined to them as the references pass joins them: the file uses in
    ;; reverse path order, so that a group's rows come out in path order.
    (define items
      (refs-items (chr-file-entries "checker/checker.chr"
                                    (chr-index-info chr-index "checker/checker.chr"))
                  (uses-by-definition (list (uses-of "tests/unit/infer.ss")
                                            (uses-of "checker/session.sls")))))

    ;; One item as the checks compare it: its anchor and the files its groups are
    ;; written in, in order.
    (define (item-files item)
      (list (cx:refs_entry-anchor (cx:refs_item-entry item))
            (map (lambda (group) (cx:refs_group-path group))
                 (cx:refs_item-groups item))))

    ;; How many rows of an item's groups have an empty anchor, which only a
    ;; maker's do: it names no declaration, so its use has no entry to be a row
    ;; under (§6.5).
    (define (empty-anchor-rows item)
      (fold-left (lambda (n group)
                   (+ n (length (filter (lambda (u) (string=? (cx:use-anchor u) ""))
                                        (cx:refs_group-uses group)))))
                 0
                 (cx:refs_item-groups item)))

    ;; `def:check_library/4` lists the two files that use it, session.sls first:
    ;; the names the program brings in are ordinary uses (spec §8).
    (check-equal! "refs: a program's name lists the files that use it"
                  (list "def:check_library/4"
                        (list "checker/session.sls" "tests/unit/infer.ss"))
                  (item-files (find (lambda (item)
                                      (string=? (cx:refs_entry-anchor
                                                 (cx:refs_item-entry item))
                                                "def:check_library/4"))
                                    items)))

    ;; The maker is no declaration of any file (§6.5): its use names an anchor no
    ;; entry holds, so no item lists it and the file whose page has no `checker`
    ;; declaration gains no heading — the drop an `exp:` anchor gets (Note [A use
    ;; with no entry is no row]).
    (check-equal! "refs: a program's maker adds no row and no item"
                  (list 0 0 #f)
                  (list (fold-left (lambda (n item) (+ n (empty-anchor-rows item)))
                                   0 items)
                        (fold-left (lambda (n item)
                                     (+ n (length (cx:refs_item-groups item))))
                                   0
                                   (filter (lambda (item)
                                             (string=? (cx:refs_entry-name
                                                        (cx:refs_item-entry item))
                                                       "checker"))
                                           items))
                        (some? (memp (lambda (item)
                                       (string=? (cx:refs_entry-name
                                                  (cx:refs_item-entry item))
                                                 "checker"))
                                     items))))))
