;;; Helpers for tests that run other processes and read their output.
(library (tests unit-util)
  (export slurp read-all contains? starts-with? split-lines split-tabs scheme-bin
          scheme-command ghc-bin ghc-pkg-bin run-capture)
  (import (chezscheme))

  ;; The whole text of a file. "" for an empty file.
  (define (slurp path)
    (call-with-input-file path
      (lambda (p)
        (let ([s (get-string-all p)])
          (if (eof-object? s) "" s)))))

  ;; Every datum in a file, read with read.
  (define (read-all path)
    (call-with-input-file path
      (lambda (p)
        (let loop ([acc '()])
          (let ([d (read p)])
            (if (eof-object? d) (reverse acc) (loop (cons d acc))))))))

  ;; Does str have sub in it?
  (define (contains? str sub)
    (let ([n (string-length str)] [m (string-length sub)])
      (let loop ([i 0])
        (cond
          [(> (+ i m) n) #f]
          [(string=? (substring str i (+ i m)) sub) #t]
          [else (loop (+ i 1))]))))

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

  ;; Runs cmd with sh. Returns its exit status, stdout and stderr. The
  ;; output goes through build/capture-out.txt and build/capture-err.txt.
  (define (run-capture cmd)
    (let ([status (system (string-append "(" cmd ") >build/capture-out.txt"
                                         " 2>build/capture-err.txt"))])
      (values status
              (slurp "build/capture-out.txt")
              (slurp "build/capture-err.txt")))))
