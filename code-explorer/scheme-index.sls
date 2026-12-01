;;; The index (spec §5.2, §5.4, §10): one interface per Scheme file of the
;;; repo, so that an import is a lookup and a re-export can be followed one
;;; step. Two stages, and one read per file: the first reads each file and
;;; keeps what its header says and the specs of its imports; the second
;;; applies those specs against the interfaces the first stage made, and
;;; finishes the re-exports, with no file read again (G12).
;;;
;;; The index keeps only strings: no token, no read result, and no cache
;;; (D12). The pages read every file again and resolve against it.
(library (code-explorer scheme-index)
  (export
    ;; Building it
    build-index
    ;; Asking it
    index-interface index-env index-top-level-name?)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer file-kind)
          (code-explorer scheme-read) (code-explorer scheme-import)
          (code-explorer scheme-resolve)
          (prefix (ychr ground-types cx_page) cx:)
          (prefix (ychr ground-types cx_scheme) cs:))

  ;;; The index

  ;; What the run knows about the repo's Scheme files (spec §5.2, §5.4): an
  ;; interface per path, those interfaces as the resolver's import_env, and
  ;; the names any file defines at the top level. The interfaces are the
  ;; finished ones, the ones the pages resolve against.
  (define-record-type index
    (fields interfaces env names)
    (sealed #t))

  ;; The interface of the file at path, or none when the index has no such
  ;; file: a library with no file in the repo has plain names (§4.7).
  (define (index-interface index path)
    (hashtable-lookup (index-interfaces index) path))

  ;; Does a file of the repo define name at the top level? T04a fills the
  ;; table and T07's unresolved report and §8's name index read it.
  (define (index-top-level-name? index name)
    (hashtable-contains? (index-names index) name))

  ;;; Building it

  ;; The index of the Scheme files among paths, read from root: one read per
  ;; file. A file the reader gives up on is present with no library and no
  ;; exports, not absent (§5.4): the repo has it, and it exports nothing.
  (define (build-index root paths)
    (let* ([files (fold-left (lambda (acc path) (read-file root path acc)) '() paths)]
           [files (reverse files)]
           [read-env (import-env-of (map raw-file-interface files))]
           [finished (map (lambda (file) (finish-interface read-env file)) files)]
           [interfaces (make-hashtable string-hash string=?)])
      (for-each (lambda (iface)
                  (hashtable-set! interfaces (cs:interface-path iface) iface))
                finished)
      ;; Nothing iterates the env: a page looks one interface up by path, so
      ;; a hashtable's order cannot reach the output (§13).
      (make-index interfaces (import-env-of finished) (top-level-names finished))))

  ;; The names any of these files defines at the top level, in one table.
  (define (top-level-names interfaces)
    (let ([names (make-hashtable string-hash string=?)])
      (for-each
       (lambda (iface)
         (for-each (lambda (name)
                     (unless (hashtable-contains? names name)
                       (hashtable-set! names name #t)))
                   (cs:interface-definitions iface)))
       interfaces)
      names))

  ;;; Stage 1: one file

  ;; One file as the first stage leaves it: its path, the interface of its
  ;; header, and the specs of its imports, which the second stage applies
  ;; once every interface exists (no token, §13).
  (define-record-type raw-file
    (fields path interface imports)
    (sealed #t))

  ;; path, read, added to the files the index has so far. A file that is no
  ;; Scheme file adds nothing: it has no page with links (spec §3, G10).
  (define (read-file root path acc)
    (let ([text (scheme-text root path)])
      (if text (cons (read->raw-file path (read-scheme text)) acc) acc)))

  ;; The raw file of one read of path. A file the reader gave up on is an
  ;; interface with no library and no exports, not none (§5.4): the repo has
  ;; the file, and it exports nothing.
  (define (read->raw-file path result)
    (let ([iface (file-interface path result)])
      (make-raw-file path
                     (if iface iface (cs:make-interface path none '() '()))
                     (file-imports result))))

  ;; The text of path when the file is Scheme code (spec §3), or none. The
  ;; extension decides, and only a file with no extension at all costs a
  ;; read to find out, because its shebang is its whole test. A .scm is no
  ;; Scheme file here: no page of it has a link (G10).
  (define (scheme-text root path)
    (cond
      [(or (ends-with? path ".sls") (ends-with? path ".ss"))
       (text-of (file->content (string-append root "/" path)))]
      [(has-extension? path) none]
      [else
       (let ([text (text-of (file->content (string-append root "/" path)))])
         (cond
           [(not text) none]
           [else
            (match (file-kind path text)
              [(cx:scheme_code) (some text)]
              [else none])]))]))

  ;; The text of a file's content, or none for a file that is no text.
  (define (text-of content)
    (match content
      [(cx:text_content text) (some text)]
      [(cx:stub_content _ _) none]))

  ;; Does path end with suffix?
  (define (ends-with? path suffix)
    (let ([n (string-length path)] [m (string-length suffix)])
      (and (>= n m) (string=? (substring path (- n m) n) suffix))))

  ;; Does the last part of path hold a dot? A dot in a directory name is no
  ;; extension (spec §3).
  (define (has-extension? path)
    (let loop ([i (string-length path)])
      (cond
        [(= i 0) #f]
        [(char=? (string-ref path (- i 1)) #\/) #f]
        [(char=? (string-ref path (- i 1)) #\.) #t]
        [else (loop (- i 1))])))

  ;;; Stage 2: the imports and the re-exports

  ;; One file's finished interface (spec §5.4): the names it exports, each a
  ;; re-export followed one step through the names its imports bring in, and
  ;; the names it defines. The interfaces read-env has are stage 1's, so a
  ;; chain of re-exports stops at the first library that exports the name.
  (define (finish-interface read-env file)
    (let* ([iface (raw-file-interface file)]
           [path (raw-file-path file)]
           [definitions (cs:interface-definitions iface)]
           [imports (apply-imports read-env path (raw-file-imports file))])
      (cs:make-interface path
                         (cs:interface-library iface)
                         (map (lambda (export)
                                (cond
                                  [(defined-in? definitions (cs:export-name export)) export]
                                  [else (followed-export read-env path imports export)]))
                              (cs:interface-exports iface))
                         definitions)))

  ;; Does a file define name at the top level?
  (define (defined-in? definitions name)
    (some? (memp (lambda (d) (string=? d name)) definitions)))

  ;; The export a re-export goes to, or the export list's own when none of
  ;; the file's imports brings the name in (§5.4).
  (define (followed-export read-env path imports export)
    (let ([found (imported-definition read-env path imports (cs:export-name export))])
      (if found found export))))
