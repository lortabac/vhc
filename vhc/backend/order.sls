;;; The order in which compile takes its files (spec §9.2, D217): each
;;; file's header is read first (line 2 only), then the files are
;;; sorted so that a file comes after the given files it imports. See
;;; Note [Compile order].
(library (vhc backend order)
  (export
    ;; Entries
    make-entry entry-path entry-header
    ;; Header pre-read
    read-entry read-header-line
    ;; Order
    compile-order duplicate-modules)
  (import (chezscheme)
          (vhc std)
          (only (vhc core read) read-fragment read-header)
          (only (vhc backend names) module-key)
          (prefix (ychr ground-types core) core:))

  #| Note [Compile order]

  compile reads line 2 of each file first: the header. Its deps that
  name another given module are the file's deps. A file with no
  header that parses (a bad file: its read reports it later) has no
  deps and is no file's dep. It is no given module either: a file
  that imports its module finds that module's .vbi on disk (an old
  one in --out, or a stub), which may be stale. The run still exits
  non-zero, since the bad file's full read fails too: the pre-read
  uses the same line rules (D217 (1)).

  The walk: for each file in command-line order, if not seen yet,
  visit its deps first, then emit it. Deps are visited in command-
  line order too, depth first. So an order that already puts deps
  first is kept as is.

  No SCC pass. In a cycle (hs-boot) the walk skips a file it is
  still visiting, so the file reached first is compiled last. That is
  fine: a given module not compiled yet is served by its Core-only
  interface (Note [Given modules] in (vhc backend imports)).

  Two files with the same unit and module are an error, found up
  front (duplicate-modules): nothing is compiled.
  |#

  ;; A file given to compile: its path and its header, if line 2
  ;; parses.
  (define-record-type entry
    (fields path header)
    (sealed #t))

  (define (entry-key e)
    (let ([h (entry-header e)])
      (if h (some (module-key (core:header-unit h) (core:header-module h))) none)))

  ;;; Header pre-read

  ;; The entry of the file at path, with the header of its line 2.
  (define (read-entry path)
    (make-entry path (read-header-line path)))

  ;; The header of the .vcore at path, read from line 2 alone, or none
  ;; when that line is missing, isn't UTF-8 or doesn't parse. An i/o
  ;; error (bad UTF-8 included) gives none too: this is only a
  ;; pre-read, and the file's own read reports the problem at its
  ;; turn. A bad header is a diag of read-fragment, not a raise.
  (define (read-header-line path)
    (guard (c [(i/o-error? c) none])
      (let* ([bv (second-line-bytes path)]
             [text (if bv (some (bytevector->string/strict bv path)) none)])
        (cond
          [(not text) none]
          [(not (good-line? text)) none]
          [else
           (let-values ([(h diags) (read-fragment read-header text)])
             h)]))))

  ;; The bytes of line 2 of the file at path, without its LF, or none
  ;; when there is no LF after it. Reads no further.
  (define (second-line-bytes path)
    (call-with-binary-input-file path
      (lambda (p)
        (let loop ([lfs 0] [acc '()])
          (let ([b (get-u8-opt p)])
            (cond
              [(not b) none]
              [(and (= b 10) (= lfs 1)) (some (u8-list->bytevector (reverse acc)))]
              [(= b 10) (loop (+ lfs 1) acc)]
              [(= lfs 1) (loop lfs (cons b acc))]
              [else (loop lfs acc)]))))))

  ;; Does the line follow the line rules of (vhc core text): not
  ;; empty, no CR?
  (define (good-line? text)
    (and (> (string-length text) 0)
         (not (exists (lambda (c) (char=? c #\return)) (string->list text)))))

  ;;; Order

  ;; The entries in compile order (Note [Compile order]).
  (define (compile-order entries)
    (let* ([vec (list->vector entries)]
           [n (vector-length vec)]
           [index (make-hashtable string-hash string=?)]
           [color (make-vector n 0)])
      ;; The indexes of the given deps of entry e, in command-line
      ;; order.
      (define (dep-indexes e)
        (let ([h (entry-header e)])
          (if h
              (list-sort < (fold-left (lambda (acc d)
                                        (let ([i (dep-index index d)])
                                          (if i (cons i acc) acc)))
                                      '()
                                      (core:header-deps h)))
              '())))
      ;; Visits entry i: its white deps, then i. acc: the emitted
      ;; entries, newest first. 0 white, 1 being visited, 2 done.
      (define (visit! i acc)
        (cond
          [(not (= (vector-ref color i) 0)) acc]
          [else
           (vector-set! color i 1)
           (let ([acc2 (fold-left (lambda (a d) (visit! d a))
                                  acc
                                  (dep-indexes (vector-ref vec i)))])
             (vector-set! color i 2)
             (cons (vector-ref vec i) acc2))]))
      ;; The first file of each key wins (duplicates are rejected
      ;; before).
      (for-each (lambda (i)
                  (let ([k (entry-key (vector-ref vec i))])
                    (when (and k (not (hashtable-contains? index k)))
                      (hashtable-set! index k i))))
                (iota n))
      (reverse (fold-left (lambda (acc i) (visit! i acc)) '() (iota n)))))

  ;; The index of the file of the dep d in index (key to index), or
  ;; none when d is not given.
  (define (dep-index index d)
    (hashtable-lookup index (module-key (core:dep-unit d) (core:dep-module d))))

  ;; The first two entries with the same unit and module, in command-
  ;; line order (by the second one), or none.
  (define (duplicate-modules entries)
    (let ([seen (make-hashtable string-hash string=?)])
      (let loop ([es entries])
        (cond
          [(null? es) none]
          [(entry-key (car es))
           => (lambda (k)
                (cond
                  [(hashtable-lookup seen k)
                   => (lambda (first) (some (pair first (car es))))]
                  [else
                   (hashtable-set! seen k (car es))
                   (loop (cdr es))]))]
          [else (loop (cdr es))])))))
