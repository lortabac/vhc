;;; Tests for (code-explorer refs): the join of the run's uses to the entries of
;;; the files that define them, and the words a references entry shows for its
;;; kind (spec §8, §10 step 3).
;;;
;;; The run hands its records over in reverse file-list order, so the checks
;;; below feed them the way a run's `written` has them — the other way round, and
;;; the order the sort exists for.
;;;
;;; Everything is local to the let: run.ss loads every test file into one
;;; process, so a top-level define here would shadow another file's.
(import (chezscheme) (code-explorer refs) (code-explorer page)
        (code-explorer tests harness) (prefix (ychr ground-types cx_page) cx:))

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
                      (refs-kind->word cx:rk_note))))
