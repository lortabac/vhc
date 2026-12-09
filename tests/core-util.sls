;;; Helpers for the Core fixture corpus (tests/core) and its golden
;;; tests (tests/unit/export.ss), and for the reader and printer tests
;;; (term->datum, undo-pretty). See tests/core/README.md.
(library (tests core-util)
  (export
    ;; Paths
    fixture-dir golden-dir export-dir plugin-so plugin-options plugin-flag plugin-flag-at
    ;; Fixtures and their first line
    core-fixtures bad-fixture-files fixture-name? fixture-flags words
    fixture-command ghc-export-command ghc-export-command-at export-fixture! vcore-files
    make-result result-name result-status result-rels module-owners
    module-conflicts
    ;; Goldens
    read-bytes golden-mismatch update-golden? write-golden! stray-goldens
    check-golden!
    ;; The CLI
    vhc-core
    ;; Core terms and pretty text
    term->datum undo-pretty)
  (import (chezscheme) (tests harness) (tests unit-util)
          (only (ychr var) compound? term-functor term-args))

  ;; The fixtures, the goldens and the output of a test run. All
  ;; relative to the repo root. plugin-so is (tests unit-util)'s,
  ;; exported here too.
  (define fixture-dir "tests/core/hs")

  (define golden-dir "tests/core/golden")

  (define export-dir "build/test-core")

  ;; Runs bin/vhc-core with args (a string). Returns the exit status,
  ;; stdout and stderr.
  (define (vhc-core args)
    (run-capture (string-append (scheme-bin) " --script bin/vhc-core " args)))

  ;; The plugin's argument list for a fixture, in Haskell syntax. The
  ;; externals are always written for the fixtures (D162).
  (define (plugin-options name)
    (out-options (string-append export-dir "/out/" name)))

  ;; The plugin's argument list that writes into out, with externals.
  (define (out-options out)
    (string-append "[\"" out "\",\"externals\"]"))

  ;; The -fplugin-library flag with the given option list (Haskell
  ;; syntax), quoted for sh. GHC dlopens the path, so it is absolute.
  (define (plugin-flag options)
    (plugin-flag-at (string-append (current-directory) "/" plugin-so) options))

  ;; plugin-flag for the plugin at path (absolute, with no ;).
  (define (plugin-flag-at path options)
    (sh-quote (string-append "-fplugin-library=" path
                             ";vhc-export;VHC.Export.Plugin;" options)))

  ;; Is c an ASCII letter, digit or underscore?
  (define (ascii-word? c)
    (or (char<=? #\a c #\z) (char<=? #\A c #\Z) (char<=? #\0 c #\9)
        (char=? c #\_)))

  ;; Is name a fixture name? It looks like a module name, so it is safe
  ;; in a sh command.
  (define (fixture-name? name)
    (and (> (string-length name) 0)
         (char<=? #\A (string-ref name 0) #\Z)
         (for-all ascii-word? (string->list name))))

  ;; The top-level .hs files of the fixture dir, sorted.
  (define (hs-files)
    (list-sort string<?
               (filter (lambda (f)
                         (and (string=? (path-extension f) "hs")
                              (not (starts-with? f "."))))
                       (directory-list fixture-dir))))

  ;; Sorted fixture names: the top-level *.hs files, without extension.
  ;; Files in subdirectories are helpers.
  (define (core-fixtures)
    (filter fixture-name? (map path-root (hs-files))))

  ;; Top-level .hs files that are not fixtures: bad names. Dotfiles
  ;; (editor lock files) are skipped.
  (define (bad-fixture-files)
    (filter (lambda (f) (not (fixture-name? (path-root f)))) (hs-files)))

  ;; The first line of a file, "" if it is empty.
  (define (fixture-first-line path)
    (call-with-input-file path
      (lambda (p)
        (let ([l (get-line p)])
          (if (eof-object? l) "" l)))))

  ;; Words of str, split on blanks.
  (define (words str)
    (let loop ([cs (string->list str)] [w '()] [ws '()])
      (define (flush) (if (null? w) ws (cons (list->string (reverse w)) ws)))
      (cond
        [(null? cs) (reverse (flush))]
        [(memv (car cs) '(#\space #\tab)) (loop (cdr cs) '() (flush))]
        [else (loop (cdr cs) (cons (car cs) w) ws)])))

  ;; Can the flag go in a sh command without quoting?
  (define (plain-flag? f)
    (and (> (string-length f) 0)
         (for-all (lambda (c)
                    (or (ascii-word? c) (memv c (string->list "=.,:+/-"))))
                  (string->list f))))

  ;; Flags that the harness sets itself.
  (define (harness-flag? f)
    (or (member f '("-o" "-c" "--make" "-no-link" "-i"))
        (starts-with? f "-fplugin") (starts-with? f "-outputdir")
        (starts-with? f "-odir") (starts-with? f "-hidir")
        (starts-with? f "-dumpdir") (starts-with? f "-stubdir")
        (starts-with? f "-hiedir") (starts-with? f "-tmpdir")
        (starts-with? f "-package-env")
        (and (starts-with? f "-i")
             (not (starts-with? f "-ignore-"))
             (not (starts-with? f "-include-")))))

  ;; Removes a UTF-8 BOM at the start and a CR at the end.
  (define (clean-line line)
    (let* ([n (string-length line)]
           [s (if (and (> n 0) (char=? (string-ref line 0) #\xFEFF))
                  (substring line 1 n)
                  line)]
           [m (string-length s)])
      (if (and (> m 0) (char=? (string-ref s (- m 1)) #\return))
          (substring s 0 (- m 1))
          s)))

  ;; Parses the first line of a fixture. Returns the level flag (default
  ;; "-O1") and the other flags, in the order written. Raises on a bad
  ;; line. A line that looks like a vhc line but is not exact is an
  ;; error, so a typo can't fall back to -O1 without notice.
  (define (fixture-flags raw-line)
    (define line (clean-line raw-line))
    (cond
      [(starts-with? line "-- vhc:")
       (let loop ([ws (words (substring line 7 (string-length line)))]
                  [level #f] [others '()])
         (cond
           [(null? ws) (values (or level "-O1") (reverse others))]
           [(not (plain-flag? (car ws)))
            (error 'fixture-flags "flag needs quoting" (car ws))]
           [(harness-flag? (car ws))
            (error 'fixture-flags "flag is set by the harness" (car ws))]
           [(starts-with? (car ws) "-O")
            (cond
              [(not (member (car ws) '("-O0" "-O1" "-O2")))
               (error 'fixture-flags "bad level" (car ws))]
              [level (error 'fixture-flags "two levels" (car ws))]
              [else (loop (cdr ws) (car ws) others)])]
           [else (loop (cdr ws) level (cons (car ws) others))]))]
      [(and (starts-with? line "--") (contains? (string-downcase line) "vhc"))
       (error 'fixture-flags "bad vhc line" line)]
      [else (values "-O1" '())]))

  ;; The ghc command for a fixture whose first line is line. Paths are
  ;; relative to the repo root, so no absolute path gets into the Core.
  ;; Only the plugin path is absolute: GHC dlopens it. The level goes
  ;; first, because -O1 turns on flags that an earlier -fno-... turned
  ;; off.
  (define (fixture-command name line)
    (let-values ([(level others) (fixture-flags line)])
      (ghc-export-command fixture-dir name (string-append export-dir "/out/" name)
                          (string-append export-dir "/obj/" name)
                          (cons level others))))

  ;; The ghc command that exports src-dir/NAME.hs with the plugin into
  ;; out (the .vcore lands in out/<unit>/NAME.vcore), GHC's own files
  ;; in obj-dir. flags: plain flags, level first, one word each. Each
  ;; path and flag is quoted for sh. Use relative paths,
  ;; so none gets into the Core.
  (define (ghc-export-command src-dir name out obj-dir flags)
    (ghc-export-command-at (string-append (current-directory) "/" plugin-so)
                           src-dir name out obj-dir flags))

  ;; ghc-export-command with the plugin at plugin (absolute, with no ;).
  (define (ghc-export-command-at plugin src-dir name out obj-dir flags)
    (call-with-string-output-port
     (lambda (p)
       (put-string p (ghc-bin))
       (put-string p " -package-env - --make -no-link ")
       (put-string p (sh-quote (string-append "-i" src-dir)))
       (put-string p " -outputdir ")
       (put-string p (sh-quote obj-dir))
       (put-string p " ")
       (put-string p (plugin-flag-at plugin (out-options out)))
       (for-each (lambda (f) (put-string p " ") (put-string p (sh-quote f))) flags)
       (put-string p " ")
       (put-string p (sh-quote (string-append src-dir "/" name ".hs"))))))

  ;; The .vcore files under dir, as paths relative to dir, sorted.
  (define (vcore-files dir)
    (define (walk rel)
      (let ([full (if (string=? rel "") dir (string-append dir "/" rel))])
        (apply append
               (map (lambda (f)
                      (let ([r (if (string=? rel "") f (string-append rel "/" f))])
                        (cond
                          [(file-directory? (string-append dir "/" r)) (walk r)]
                          [(string=? (path-extension f) "vcore") (list r)]
                          [else '()])))
                    (directory-list full)))))
    (if (file-directory? dir)
        (list-sort string<? (walk ""))
        '()))

  ;; Compiles a fixture with the plugin. Returns the exit status, the
  ;; stderr, the relative paths of the .vcore files it wrote (under
  ;; export-dir/out/NAME) and the command. Raises on a bad first line.
  (define (export-fixture! name)
    (let* ([out (string-append export-dir "/out/" name)]
           [cmd (fixture-command
                 name (fixture-first-line
                       (string-append fixture-dir "/" name ".hs")))])
      (system (string-append "rm -rf " out))
      (system (string-append "mkdir -p " out))
      (let-values ([(status stdout stderr) (run-capture cmd)])
        (values status stderr (vcore-files out) cmd))))

  ;; The result of compiling one fixture. status is the exit status of
  ;; ghc, or -1 when it did not run. rels are the relative paths of the
  ;; .vcore files it wrote.
  (define-record-type result
    (fields name status rels))

  ;; The first fixture that wrote each module (rel), in order, among
  ;; the results with status 0. Pairs of (rel . fixture name).
  (define (module-owners results)
    (reverse
     (fold-left
      (lambda (acc r)
        (if (= (result-status r) 0)
            (fold-left (lambda (acc2 rel)
                         (if (assoc rel acc2)
                             acc2
                             (cons (cons rel (result-name r)) acc2)))
                       acc
                       (result-rels r))
            acc))
      '()
      results)))

  ;; The modules that two fixtures wrote with different bytes, as lists
  ;; (rel owner other). out-path maps a fixture name and a rel to the
  ;; file.
  (define (module-conflicts owners results out-path)
    (apply
     append
     (map (lambda (entry)
            (let ([rel (car entry)] [owner (cdr entry)])
              (let loop ([rs results])
                (cond
                  [(null? rs) '()]
                  [(and (= (result-status (car rs)) 0)
                        (member rel (result-rels (car rs)))
                        (not (string=? owner (result-name (car rs))))
                        (not (bytevector=?
                              (read-bytes (out-path owner rel))
                              (read-bytes (out-path (result-name (car rs)) rel)))))
                   (list (list rel owner (result-name (car rs))))]
                  [else (loop (cdr rs))]))))
          owners)))

  ;; The bytes of a file.
  (define (read-bytes path)
    (let* ([p (open-file-input-port path)]
           [b (get-bytevector-all p)])
      (close-port p)
      (if (eof-object? b) (bytevector) b)))

  ;; Line and column (from 1) of the first difference of two
  ;; bytevectors.
  (define (first-difference a b)
    (let ([n (min (bytevector-length a) (bytevector-length b))])
      (let loop ([i 0] [line 1] [col 1])
        (cond
          [(or (= i n) (not (= (bytevector-u8-ref a i) (bytevector-u8-ref b i))))
           (values line col)]
          [(= (bytevector-u8-ref a i) 10) (loop (+ i 1) (+ line 1) 1)]
          [else (loop (+ i 1) line (+ col 1))]))))

  ;; A long text cut to a window of 200 characters around column col
  ;; (from 1). Short text stays as it is.
  (define (window text col)
    (let ([n (string-length text)])
      (if (<= n 300)
          text
          (let* ([s (max 0 (min (- col 100) (- n 200)))]
                 [e (min n (+ s 200))])
            (string-append (if (> s 0) "..." "")
                           (substring text s e)
                           (if (< e n) "..." ""))))))

  ;; The first n lines of a diff. Long lines are cut to a window around
  ;; col: entries are one per line and can be very long. The first
  ;; character of a diff line is its +, - or space.
  (define (cut-lines text n col)
    (let* ([ls (split-lines text)]
           [shown (if (> (length ls) n) (list-head ls n) ls)]
           [cut (map (lambda (l)
                       (if (> (string-length l) 300)
                           (string-append (substring l 0 1)
                                          (window (substring l 1 (string-length l))
                                                  (- col 1)))
                           l))
                     shown)])
      (apply string-append
             (append (map (lambda (l) (string-append l "\n")) cut)
                     (if (> (length ls) n)
                         (list (format "(~a more lines)\n" (- (length ls) n)))
                         '())))))

  ;; #f if the two files have the same bytes, else a report: where they
  ;; differ and a unified diff.
  (define (golden-mismatch golden output)
    (let ([a (read-bytes golden)] [b (read-bytes output)])
      (if (bytevector=? a b)
          #f
          (let-values ([(status out err)
                        (run-capture (string-append "diff -u " golden " " output))]
                       [(line col) (first-difference a b)])
            (string-append "differs at line " (number->string line)
                           ", column " (number->string col) "\n"
                           (cut-lines out 60 col))))))

  ;; Is this an update run? The Makefile passes UPDATE_GOLDEN.
  (define (update-golden?)
    (equal? (getenv "UPDATE_GOLDEN") "1"))

  ;; Copies output over golden, through a .tmp file. Makes the dir.
  (define (write-golden! golden output)
    (let ([tmp (string-append golden ".tmp")])
      (system (string-append "mkdir -p " (path-parent golden)))
      (let ([p (open-file-output-port tmp (file-options no-fail))])
        (put-bytevector p (read-bytes output))
        (close-port p))
      (rename-file tmp golden)))

  ;; Goldens (relative paths) that are not in produced.
  (define (stray-goldens produced)
    (filter (lambda (r) (not (member r produced))) (vcore-files golden-dir)))

  ;; The check for one output: it matches its golden. In an update run it
  ;; writes the golden when it is missing or different, and passes.
  (define (check-golden! name rel output)
    (let ([golden (string-append golden-dir "/" rel)])
      (cond
        [(and (update-golden?)
              (or (not (file-exists? golden)) (golden-mismatch golden output)))
         (printf "golden ~a: ~a\n"
                 (if (file-exists? golden) "updated" "created") golden)
         (write-golden! golden output)
         (check! name #t)]
        [(not (file-exists? golden))
         (printf "no golden: ~a\n" output)
         (printf "run: make test TESTS=tests/unit/export.ss UPDATE_GOLDEN=1\n")
         (check! name #f)]
        [else
         (let ([report (golden-mismatch golden output)])
           (when report
             (printf "~a vs ~a: ~a" golden output report))
           (check! name (not report)))])))

  ;; sym without its core__ prefix.
  (define (strip-core-prefix sym)
    (let ([s (symbol->string sym)])
      (if (starts-with? s "core__")
          (string->symbol (substring s 6 (string-length s)))
          sym)))

  ;; The value of a term as a datum: (tv (l "a" 0)), with the core__
  ;; prefix dropped. Lists stay lists.
  (define (term->datum v)
    (cond
      [(compound? v)
       (cons (strip-core-prefix (term-functor v))
             (map term->datum (vector->list (term-args v))))]
      [(pair? v) (map term->datum v)]
      [(symbol? v) (strip-core-prefix v)]
      [else v]))

  ;; The pretty text back on one line per entry: a LF followed by
  ;; spaces becomes one space. Other LFs stay.
  (define (undo-pretty text)
    (call-with-string-output-port
     (lambda (out)
       (let copy ([i 0])
         (when (< i (string-length text))
           (let ([c (string-ref text i)])
             (cond
               [(and (char=? c #\newline)
                     (< (+ i 1) (string-length text))
                     (char=? (string-ref text (+ i 1)) #\space))
                (put-char out #\space)
                (let skip-indent ([j (+ i 1)])
                  (if (and (< j (string-length text))
                           (char=? (string-ref text j) #\space))
                      (skip-indent (+ j 1))
                      (copy j)))]
               [else
                (put-char out c)
                (copy (+ i 1))]))))))))
