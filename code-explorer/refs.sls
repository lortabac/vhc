;;; The references pages' data: the run's uses grouped by the definition they
;;; name, and the entries that hold the groups (spec §8, §10 step 3).
;;;
;;; The join is one key, (definition path, anchor): a use is put under the
;;; definition it names and never under the file it is written in. A row quotes
;;; the using file's line, which is why the uses are listed in a page of their own
;;; (§10).
(library (code-explorer refs)
  (export
    ;; The join: the run's uses by definition, and one definition's entry with
    ;; the files that use it
    uses-by-definition refs-items)
  (import (chezscheme) (vhc std)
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
           (cx:file_entries-entries entries)))))
