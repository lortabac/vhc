;;; vhc-check's main: reads the command line, runs the driver, prints
;;; the diags and the dumps (spec §2.3, The driver). bin/vhc-check sets
;;; the library paths and calls main.
(library (checker main)
  (export main)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (checker driver)
          (checker scope)
          (checker scc)
          (checker dump)
          (checker stats)
          (only (checker sigs) load-sig-tables)
          (checker util)
          (prefix (ychr ground-types sx) sx:)
          (prefix (ychr ground-types scope) scope:)
          (prefix (ychr ground-types ty) ty:)
          (prefix (ychr ground-types cli) cli:))

  ;; What the command line asks for. schema-dir is none when not given.
  ;; types? is #f with --no-types. max-type-errors: the most type diags
  ;; per library, 0 = no cap. stats? is #t with --stats.
  (define-record-type options
    (fields mode types? max-type-errors stats? schema-dir paths)
    (sealed #t))

  ;; Runs vhc-check. args: the command-line arguments. roots: the dirs
  ;; to find libraries in. schema-dir: the default for --schema-dir.
  ;; prims-dir: where the signature tables are. Returns the exit status:
  ;; 0 no errors, 1 errors, 2 bad usage, a missing path, a bad schema
  ;; dir, a file that can't be read or isn't UTF-8, a bad signature
  ;; table, or an internal error.
  (define (main args roots schema-dir prims-dir)
    (let ([opts (parse-args! args)])
      (cond
        [(not opts) 2]
        [else
         (let ([dir (or (options-schema-dir opts) schema-dir)])
           (cond
             [(not (paths-exist! (options-paths opts))) 2]
             [(not (file-directory? dir))
              (say! (string-append dir ": not a directory"))
              2]
             [else (run! opts (map normalize-path roots) dir prims-dir)]))])))

  ;;; Command line

  (define usage-line
    (string-append "usage: vhc-check"
                   " [--dump-ast|--dump-scope|--dump-groups|--dump-interface]"
                   " [--no-types] [--max-type-errors N] [--stats] [--schema-dir DIR]"
                   " PATH..."))

  ;; The options in args, or none (and a message) on bad usage. Options
  ;; may come anywhere.
  (define (parse-args! args)
    (let loop ([args args] [mode none] [types? #t] [cap none] [stats? #f] [dir none]
               [paths '()])
      (match args
        [()
         (cond
           [(null? paths) (usage! "no PATH given")]
           [else (some (make-options (or mode cli:check_only) types?
                                     (or cap default-max-type-diags) stats? dir
                                     (reverse paths)))])]
        [(cons arg rest)
         (let ([dump (dump-mode arg)])
           (cond
             [dump
              (if mode
                  (usage! "only one dump option")
                  (loop rest (some dump) types? cap stats? dir paths))]
             [(string=? arg "--no-types")
              (if types?
                  (loop rest mode #f cap stats? dir paths)
                  (usage! "--no-types given twice"))]
             [(string=? arg "--stats")
              (if stats?
                  (usage! "--stats given twice")
                  (loop rest mode types? cap #t dir paths))]
             [(string=? arg "--max-type-errors")
              (cond
                [cap (usage! "--max-type-errors given twice")]
                [(or (null? rest) (string=? (car rest) ""))
                 (usage! "--max-type-errors needs a number")]
                [(count-arg (car rest))
                 => (lambda (n)
                      (loop (cdr rest) mode types? (some n) stats? dir paths))]
                [else
                 (usage! (string-append "--max-type-errors needs a number, got "
                                        (car rest)))])]
             [(string=? arg "--schema-dir")
              (cond
                [dir (usage! "--schema-dir given twice")]
                [(or (null? rest) (option-arg? (car rest)))
                 (usage! "--schema-dir needs a directory")]
                [else
                 (loop (cdr rest) mode types? cap stats? (some (car rest)) paths)])]
             [(option-arg? arg) (usage! (string-append "unknown option " arg))]
             [else (loop rest mode types? cap stats? dir (cons arg paths))]))])))

  ;; The number arg spells, or none. Digits only: no sign, no dot.
  (define (count-arg arg)
    (if (and (> (string-length arg) 0)
             (for-all (lambda (c) (char<=? #\0 c #\9))
                      (string->list arg)))
        (string->number arg)
        none))

  ;; The mode of a dump option, or none.
  (define (dump-mode arg)
    (cond
      [(string=? arg "--dump-ast") (some cli:dump_ast)]
      [(string=? arg "--dump-scope") (some cli:dump_scope)]
      [(string=? arg "--dump-groups") (some cli:dump_groups)]
      [(string=? arg "--dump-interface") (some cli:dump_iface)]
      [else none]))

  ;; Does arg look like an option? Any arg that starts with - and is
  ;; longer than one char does. A path -x is given as ./-x.
  (define (option-arg? arg)
    (and (> (string-length arg) 1) (char=? (string-ref arg 0) #\-)))

  ;; Prints the problem and the usage. Returns none: no options.
  (define (usage! problem)
    (say! problem)
    (display (string-append usage-line "\n") (current-error-port))
    none)

  ;; Do all the paths exist? Prints a message for each one that doesn't.
  (define (paths-exist! paths)
    (fold-left (lambda (ok? path)
                 (cond
                   [(file-exists? path) ok?]
                   [else
                    (say! (string-append path ": no such file or directory"))
                    #f]))
               #t
               paths))

  ;;; Run

  #| Note [Unreadable files are tool errors]

  A file that can't be read or isn't UTF-8 is not a diag. Reading
  raises, run! catches it, prints one vhc-check: line and returns 2.
  The diags found before it are not printed. A bad signature table is
  the same: it is our file, so it's a tool error, not a diag.

  Why: the file may be one the chase found, read deep inside library
  order or scope. A diag from every read there is a lot of code for a
  rare case. And exit 2 says "the tool couldn't run", not "your code
  has errors".
  |#

  ;; Checks the files in opts' paths, types them unless --no-types,
  ;; prints the diags (and the dump of the mode, then the stats with
  ;; --stats).
  ;; Returns the exit status. Here is the one guard of the checker (the
  ;; reader has its own for Chez's reader). See Note [Unreadable files
  ;; are tool errors].
  (define (run! opts roots schema-dir prims-dir)
    (guard (c [(i/o-decoding-error? c)
               (say! (format "~a: not valid UTF-8" (port-name (i/o-error-port c))))
               2]
              [(i/o-error? c)
               (say! (string-append "i/o error: " (condition->string c)))
               2]
              [else
               (say! (string-append "internal error: " (condition->string c)))
               2])
      (let*-values ([(st) (if (options-stats? opts) (some (start-stats)) none)]
                    [(tables) (if (options-types? opts)
                                  (some (load-sig-tables prims-dir))
                                  none)]
                    [(files) (expand-paths (options-paths opts))]
                    [(m) (stats-mark st)]
                    [(untyped?) (not (options-types? opts))]
                    [(units front-diags)
                     (front-end/stats roots schema-dir files untyped? st)])
        (stats-window! m)
        (let*-values ([(type-diags ifaces)
                       (if tables
                           (type-units/stats tables units front-diags
                                             (options-max-type-errors opts) st)
                           (values '() (make-hashtable equal-hash equal?)))]
                      [(diags) (sort-diags (append front-diags type-diags))])
          (display (dump-text (options-mode opts) ifaces (filter unit-given? units)))
          (flush-output-port (current-output-port))
          (print-lines! (current-error-port) (diags->lines diags))
          (when st
            (print-lines! (current-output-port)
                          (stats->lines st (map unit-path units) read-file->string)))
          (if (exists error-diag? diags) 1 0)))))

  ;; The file of u.
  (define (unit-path u)
    (scope:header-file (unit-header u)))

  ;; The files of paths: a dir gives the *.sls files under it. Reads
  ;; the dirs in order.
  (define (expand-paths paths)
    (reverse
     (fold-left (lambda (acc p)
                  (if (file-directory? p)
                      (append (reverse (sls-files-under p)) acc)
                      (cons p acc)))
                '()
                paths)))

  (define (diags->lines diags)
    (append-lists (map diag->lines diags)))

  ;; The dump of the units, in order. "" for check_only. A unit whose
  ;; body has errors has no AST and no groups, so it gives nothing
  ;; there: its diags say why. ifaces: the iface of each typed library,
  ;; by name.
  (define (dump-text mode ifaces units)
    (call-with-string-output-port
     (lambda (port)
       (let loop ([units units])
         (match units
           [() (void)]
           [(cons u rest)
            (dump-unit! mode ifaces u port)
            (loop rest)])))))

  ;; Writes the dump of u to port.
  (define (dump-unit! mode ifaces u port)
    (let ([lib (unit-lib u)])
      (match mode
        [(cli:check_only) (void)]
        [(cli:dump_ast)
         (if lib
             (display (datum->text (library->datum lib)) port)
             (void))]
        [(cli:dump_scope)
         (print-lines! port (cons (library-line u) (scope->lines (unit-scope u))))]
        [(cli:dump_groups)
         (if lib
             (print-lines! port (cons (library-line u)
                                      (groups->lines (library-groups lib))))
             (void))]
        [(cli:dump_iface)
         (let ([iface (hashtable-lookup ifaces (unit-name u))])
           (print-lines! port
                         (cons (library-line u)
                               (if iface (iface->lines iface) (list "(not typed)")))))])))

  ;; "name : scheme", per exported value, in export order. Then "record
  ;; name = (field : type, ...)", per record, in source order.
  (define (iface->lines iface)
    (append
     (map (lambda (s)
            (format "~a : ~a" (ty:iface_sig-name s) (ty:iface_sig-text s)))
          (ty:iface-sigs iface))
     (map (lambda (r)
            (format "record ~a = ~a" (ty:iface_rec-name r) (ty:iface_rec-text r)))
          (ty:iface-records iface))))

  ;; "library (a b c)": the header of a scope, groups or interface dump.
  (define (library-line u)
    (format "library ~s" (unit-name u)))

  ;; The library name of u.
  (define (unit-name u)
    (sx:at-node (scope:header-name (unit-header u))))

  ;;; Printing

  ;; Writes "vhc-check: msg" to stderr.
  (define (say! msg)
    (display (string-append "vhc-check: " msg "\n") (current-error-port)))

  ;; Writes each line, with a newline, in order.
  (define (print-lines! port lines)
    (let loop ([lines lines])
      (match lines
        [() (flush-output-port port)]
        [(cons line rest)
         (display line port)
         (newline port)
         (loop rest)])))

  ;; What Chez would print for the condition c.
  (define (condition->string c)
    (call-with-string-output-port
     (lambda (p) (display-condition c p)))))
