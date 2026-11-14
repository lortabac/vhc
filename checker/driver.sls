;;; The driver's pipeline: from source files to checked libraries and
;;; their diags (spec §2.3, The driver). No printing here: main does it.
(library (checker driver)
  (export
    ;; Pipeline
    front-end read-header
    unit-header unit-scope unit-lib unit-given?
    ;; Diags
    hide-unbound sort-diags diag->lines error-diag?
    ;; Files
    sls-files-under)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (checker read)
          (checker header)
          (checker scope)
          (checker order)
          (checker ast)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types scope) scope:)
          (prefix (ychr ground-types check_diag) diag:))

  #| Note [The pipeline]

  front-end runs these steps on the files it is given:

  1. normalize the paths, drop duplicates, sort. Only the spelling is
     normalized: an absolute and a relative path, a/../b or a symlink
     still give two files;
  2. read each file and parse its header;
  3. library-order: the project libraries to check, chased ones too, in
     dependency order;
  4. one env for all, with the same roots as library-order. It gets
     the headers library-order kept. Of two with one name, that is the
     first. It also gets the given non-project headers (std, match), so
     they are not read again. Of two of those with one name, the first
     wins too, with no diag;
  5. for each library, in order: its scope, then its AST. The AST step
     runs even after scope errors, so body errors still show;
  6. hide-unbound, then sort-diags.

  Groups are not computed here. --dump-groups computes them.
  |#

  ;; One library the driver checked. lib is its AST, or none when its
  ;; body has errors. given? is #f for a library found by the chase.
  (define-record-type unit
    (fields header scope lib given?)
    (sealed #t))

  ;;; Pipeline

  ;; The libraries to check, as units in check order, and all the
  ;; diags, sorted. paths: the files to read (no dirs). roots: the dirs
  ;; to find imported libraries in. schema-dir: where the schemas are.
  ;; Raises when a file can't be read (bad UTF-8): the caller catches
  ;; it. See Note [The pipeline].
  (define (front-end roots schema-dir paths)
    (let*-values ([(files) (unique-sorted (map normalize-path paths))]
                  [(given given-diags) (read-given files)]
                  [(ordered order-diags) (library-order roots given)]
                  [(env) (new-library-env roots schema-dir
                                          (append (non-project given) ordered))]
                  [(units unit-diags) (check-all! env (path-set files) ordered)])
      (values units
              (sort-diags (hide-unbound (append given-diags order-diags unit-diags))))))

  ;; The header of the file at path, or none, and the diags of reading
  ;; and parsing it. Raises when the file can't be read.
  ;; read-header! in (checker order) and read-lib! in (checker scope)
  ;; do the same, each with its own diags. They can't import the driver
  ;; (a cycle), so each has its own copy.
  (define (read-header path)
    (let-values ([(s read-diags) (read-library path (read-file->string path))])
      (if s
          (let-values ([(h header-diags) (parse-header path s)])
            (values h (append read-diags header-diags)))
          (values none read-diags))))

  ;; strs sorted, each once.
  (define (unique-sorted strs)
    (let loop ([xs (list-sort string<? strs)] [acc '()])
      (match xs
        [() (reverse acc)]
        [(cons x rest)
         (if (and (pair? acc) (string=? x (car acc)))
             (loop rest acc)
             (loop rest (cons x acc)))])))

  ;; The headers of files that parse, in order, and all the diags.
  (define (read-given files)
    (let loop ([files files] [headers '()] [diags '()])
      (match files
        [() (values (reverse headers) (reverse diags))]
        [(cons path rest)
         (let-values ([(h ds) (read-header path)])
           (loop rest
                 (if h (cons h headers) headers)
                 (append (reverse ds) diags)))])))

  ;; The headers that are not project libraries, for the env. Reversed:
  ;; the env keeps the last header of a name, and we want the first.
  (define (non-project headers)
    (reverse (filter (lambda (h) (not (project-name? (sx:at-node (scope:header-name h)))))
                     headers)))

  ;; The paths as a set.
  (define (path-set paths)
    (let ([t (make-hashtable string-hash string=?)])
      (for-each (lambda (p) (hashtable-set! t p #t)) paths)
      t))

  ;; The units of headers, in order, and their scope and AST diags.
  ;; given-paths: the set of given paths. Fills the cache of env.
  (define (check-all! env given-paths headers)
    (let loop ([headers headers] [units '()] [diags '()])
      (match headers
        [() (values (reverse units) (reverse diags))]
        [(cons h rest)
         (let*-values ([(sc scope-diags) (library-scope! env h)]
                       [(lib ast-diags) (header->library h sc)])
           (loop rest
                 (cons (make-unit h sc lib
                                  (hashtable-contains? given-paths (scope:header-file h)))
                       units)
                 (append (reverse ast-diags) (reverse scope-diags) diags)))])))

  ;;; Diags

  ;; diags without the unbound_name ones in a file that also has a
  ;; missing_library or any bad_import diag. The names may come from a
  ;; library that was dropped. A bad_import that drops nothing (a
  ;; missing name under except) hides them too: one rule is simpler.
  (define (hide-unbound diags)
    (let ([bad (make-hashtable string-hash string=?)])
      (for-each (lambda (d)
                  (let ([c (diag:diag-code d)])
                    (when (or (diag:missing_library? c) (diag:bad_import? c))
                      (hashtable-set! bad (diag-file d) #t))))
                diags)
      (filter (lambda (d)
                (not (and (diag:unbound_name? (diag:diag-code d))
                          (hashtable-contains? bad (diag-file d)))))
              diags)))

  (define (diag-file d)
    (sx:loc-file (diag:diag-loc d)))

  ;; diags sorted by file, then line, then col. Diags at the same place
  ;; keep their order. Notes stay with their diag.
  (define (sort-diags diags)
    (list-sort (lambda (a b) (loc<? (diag:diag-loc a) (diag:diag-loc b))) diags))

  (define (loc<? x y)
    (match x
      [(sx:loc file line col)
       (match y
         [(sx:loc file2 line2 col2)
          (cond
            [(not (string=? file file2)) (string<? file file2)]
            [(not (= line line2)) (< line line2)]
            [else (< col col2)])])]))

  ;; d as text: "path:line:col: error: message" (or warning), then one
  ;; "path:line:col: note: message" line per note.
  (define (diag->lines d)
    (match d
      [(diag:diag severity loc _ message notes)
       (cons (format-line loc (severity->string severity) message)
             (map (lambda (n)
                    (match n
                      [(diag:note note-loc note-message)
                       (format-line note-loc "note" note-message)]))
                  notes))]))

  ;; "path:line:col: kind: message".
  (define (format-line loc kind message)
    (match loc
      [(sx:loc file line col) (format "~a:~a:~a: ~a: ~a" file line col kind message)]))

  (define (severity->string s)
    (match s
      [(diag:error) "error"]
      [(diag:warning) "warning"]))

  ;; Is d an error, not a warning?
  (define (error-diag? d)
    (match (diag:diag-severity d)
      [(diag:error) #t]
      [(diag:warning) #f]))

  ;;; Files

  ;; The *.sls files under dir, at any depth, sorted. Names that start
  ;; with a dot are skipped (.git, .worktrees). A symlink to a file is
  ;; taken, a symlink to a dir is not followed (no loops).
  (define (sls-files-under dir)
    (list-sort string<? (walk-dir dir '())))

  ;; found with the *.sls files under dir in front.
  (define (walk-dir dir found)
    (fold-left (lambda (acc name)
                 (let ([path (string-append dir "/" name)])
                   (cond
                     [(dot-name? name) acc]
                     [(file-directory? path #f) (walk-dir path acc)]
                     [(and (string=? (path-extension name) "sls") (file-regular? path))
                      (cons path acc)]
                     [else acc])))
               found
               (directory-list dir)))

  (define (dot-name? name)
    (and (> (string-length name) 0) (char=? (string-ref name 0) #\.))))
