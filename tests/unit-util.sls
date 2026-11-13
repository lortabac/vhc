;;; Helpers for tests that run other processes and read their output.
(library (tests unit-util)
  (export slurp contains? scheme-command)
  (import (chezscheme))

  ;; The whole text of a file. "" for an empty file.
  (define (slurp path)
    (call-with-input-file path
      (lambda (p)
        (let ([s (get-string-all p)])
          (if (eof-object? s) "" s)))))

  ;; Does str have sub in it?
  (define (contains? str sub)
    (let ([n (string-length str)] [m (string-length sub)])
      (let loop ([i 0])
        (cond
          [(> (+ i m) n) #f]
          [(string=? (substring str i (+ i m)) sub) #t]
          [else (loop (+ i 1))]))))

  ;; "scheme --libdirs ... --libexts .sls", as the Makefile runs it.
  ;; The Makefile passes SCHEME and VHC_LIBDIRS in the environment.
  (define (scheme-command)
    (string-append (or (getenv "SCHEME") "scheme")
                   " --libdirs '" (or (getenv "VHC_LIBDIRS") ".")
                   "' --libexts .sls")))
