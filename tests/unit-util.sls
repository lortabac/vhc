;;; Helpers for tests that run other processes and read their output.
(library (tests unit-util)
  (export slurp slurp-or-empty read-all read-datums contains? starts-with? ends-with?
          string-in? split-lines split-tabs
          tagged join-with ir-schema-path
          scheme-bin scheme-command ghc-bin ghc-pkg-bin run-capture root? bench-clean-env
          pad-left pad-right sh-quote plugin-so fasl-entry-kinds vfasl-object?)
  (import (chezscheme))

  ;; The plugin library of make plugin, relative to the repo root.
  (define plugin-so "build/plugin/libvhc-export.so")

  ;; The generated schema of vhc/chr/ir.chr (make build writes it).
  (define ir-schema-path "build/gen/ychr/ground-types/ir.schema.scm")

  ;; The whole text of a file. "" for an empty file.
  (define (slurp path)
    (call-with-input-file path
      (lambda (p)
        (let ([s (get-string-all p)])
          (if (eof-object? s) "" s)))))

  ;; The text of a file, "" if it is not there.
  (define (slurp-or-empty path)
    (if (file-exists? path) (slurp path) ""))

  ;; Every datum in a file, read with read.
  (define (read-all path)
    (call-with-input-file path
      (lambda (p)
        (let loop ([acc '()])
          (let ([d (read p)])
            (if (eof-object? d) (reverse acc) (loop (cons d acc))))))))

  ;; Does str have sub in it?
  ;; Each datum of text, read with Chez's read.
  (define (read-datums text)
    (let ([p (open-string-input-port text)])
      (let loop ([acc '()])
        (let ([x (read p)])
          (if (eof-object? x) (reverse acc) (loop (cons x acc)))))))

  ;; Does str end with suffix?
  (define (ends-with? str suffix)
    (let ([n (string-length str)] [m (string-length suffix)])
      (and (>= n m) (string=? (substring str (- n m) n) suffix))))

  (define (contains? str sub)
    (let ([n (string-length str)] [m (string-length sub)])
      (let loop ([i 0])
        (cond
          [(> (+ i m) n) #f]
          [(string=? (substring str i (+ i m)) sub) #t]
          [else (loop (+ i 1))]))))

  ;; Is s one of xs?
  (define (string-in? s xs)
    (if (memp (lambda (x) (string=? x s)) xs) #t #f))

  ;; Does str start with prefix?
  (define (starts-with? str prefix)
    (let ([n (string-length str)] [m (string-length prefix)])
      (and (>= n m) (string=? (substring str 0 m) prefix))))

  ;; The lines of text, without the newlines.
  (define (split-lines text)
    (let loop ([cs (string->list text)] [line '()] [lines '()])
      (cond
        [(null? cs)
         (reverse (if (null? line) lines (cons (list->string (reverse line)) lines)))]
        [(char=? (car cs) #\newline)
         (loop (cdr cs) '() (cons (list->string (reverse line)) lines))]
        [else (loop (cdr cs) (cons (car cs) line) lines)])))

  ;; The fields of a line, split on tabs.
  (define (split-tabs line)
    (let loop ([cs (string->list line)] [field '()] [fields '()])
      (cond
        [(null? cs) (reverse (cons (list->string (reverse field)) fields))]
        [(char=? (car cs) #\tab)
         (loop (cdr cs) '() (cons (list->string (reverse field)) fields))]
        [else (loop (cdr cs) (cons (car cs) field) fields)])))

  ;; The rows of text whose first field is tag, as fields.
  (define (tagged text tag)
    (filter (lambda (f) (string=? (car f) tag)) (map split-tabs (split-lines text))))

  ;; The strings joined with sep.
  (define (join-with strs sep)
    (if (null? strs)
        ""
        (fold-left (lambda (acc s) (string-append acc sep s)) (car strs) (cdr strs))))

  ;; The Scheme binary. The Makefile passes SCHEME in the environment.
  (define (scheme-bin)
    (or (getenv "SCHEME") "scheme"))

  ;; The GHC binary. The Makefile passes GHC in the environment.
  (define (ghc-bin)
    (or (getenv "GHC") "ghc"))

  ;; The ghc-pkg binary. The Makefile passes GHC_PKG in the environment.
  (define (ghc-pkg-bin)
    (or (getenv "GHC_PKG") "ghc-pkg"))

  ;; "scheme --libdirs ... --libexts .sls", as the Makefile runs it.
  ;; The Makefile also passes VHC_LIBDIRS.
  (define (scheme-command)
    (string-append (scheme-bin)
                   " --libdirs '" (or (getenv "VHC_LIBDIRS") ".")
                   "' --libexts .sls"))

  ;; For the tests of tools/bench-suite.sh: an env command that drops
  ;; the user's settings (make passes its variables to the recipe's env).
  (define bench-clean-env
    (string-append
     "env -u BENCH_HC -u BENCH_HC_OPTS -u BENCH_RUNS -u BENCH_BUILD_RUNS"
     " -u BENCH_MODE -u BENCH_TIMEOUT -u BENCH_OUT -u BENCH_CABAL_DIR"
     " -u BENCH_ROOT -u BENCH_OFFLINE -u BENCH_RUN_PREFIX"
     " -u BENCH_REF -u BENCH_BUILD_DIR -u BENCH_TIMEOUT_CMD -u GHCRTS"
     " -u BENCH_JOBS -u BENCH_FETCH_TIMEOUT -u CABAL_DIR -u CABAL_CONFIG"
     " -u GROUP -u PROGS -u YCHR_DIR"))

  ;; s as one sh word.
  (define (sh-quote s)
    (call-with-string-output-port
     (lambda (p)
       (put-char p #\')
       (string-for-each (lambda (c)
                          (if (char=? c #\') (put-string p "'\\''") (put-char p c)))
                        s)
       (put-char p #\'))))

  ;; Pads s with spaces on the left to n columns.
  (define (pad-left s n)
    (if (< (string-length s) n)
        (string-append (make-string (- n (string-length s)) #\space) s)
        s))

  ;; Pads s with spaces on the right to n columns.
  (define (pad-right s n)
    (if (< (string-length s) n)
        (string-append s (make-string (- n (string-length s)) #\space))
        s))

  ;; Runs cmd with sh. Returns its exit status, stdout and stderr. The
  ;; output goes through build/capture-out.txt and build/capture-err.txt.
  (define (run-capture cmd)
    (let ([status (system (string-append "(" cmd ") >build/capture-out.txt"
                                         " 2>build/capture-err.txt"))])
      (values status
              (slurp "build/capture-out.txt")
              (slurp "build/capture-err.txt"))))

  ;; What a Chez object file (or an exe) holds, in order, one symbol
  ;; each: header (a fasl header), fasl or vfasl (an entry of that
  ;; kind), other (an entry of another kind). A #! line first is
  ;; skipped. The layout, from c/fasl.c and s/strip.ss of the pinned
  ;; Chez 10.4.1:
  ;; - header: byte 0, "\0\0\0chez", version (uptr), machine (uptr),
  ;;   then "(...)";
  ;; - entry: situation byte, size (uptr), then size bytes: the
  ;;   compression byte, the kind byte (100 fasl, 101 vfasl), the rest.
  ;; A Chez upgrade that changes this breaks the tests loudly.
  (define (fasl-entry-kinds path)
    (define (uptr p)
      (let loop ([n 0])
        (let ([k (get-u8 p)])
          (let ([n (+ (* n 128) (mod k 128))])
            (if (>= k 128) (loop n) n)))))
    (call-with-port (open-file-input-port path)
      (lambda (p)
        (when (eqv? (lookahead-u8 p) (char->integer #\#))
          (let skip-line () (unless (eqv? (get-u8 p) 10) (skip-line))))
        (let loop ([acc '()])
          (let ([ty (get-u8 p)])
            (cond
              [(eof-object? ty) (reverse acc)]
              [(= ty 0)
               (get-bytevector-n p 7)
               (uptr p)
               (uptr p)
               (let skip-to-paren ()
                 (unless (eqv? (get-u8 p) (char->integer #\))) (skip-to-paren)))
               (loop (cons 'header acc))]
              [else
               (let* ([size (uptr p)]
                      [bv (get-bytevector-n p size)]
                      [kind (bytevector-u8-ref bv 1)])
                 (loop (cons (case kind [(100) 'fasl] [(101) 'vfasl] [else 'other])
                             acc)))]))))))

  ;; Is the file at path a vhc-backend object: one fasl header, then
  ;; vfasl entries only (at least one)?
  (define (vfasl-object? path)
    (let ([ks (fasl-entry-kinds path)])
      (and (pair? ks) (eq? (car ks) 'header) (pair? (cdr ks))
           (for-all (lambda (k) (eq? k 'vfasl)) (cdr ks)))))

  ;; Are we root? Root reads a chmod 000 file or dir, and the CI
  ;; container runs as root.
  (define (root?)
    (let-values ([(status out err) (run-capture "id -u")])
      (string=? out "0\n"))))
