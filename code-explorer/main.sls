;;; The code explorer's generator: writes build/explorer/ (spec §2).
;;; Only the entry page for now.
(library (code-explorer main)
  (export main)
  (import (chezscheme)
          (vhc std)
          (vhc match))

  ;;; The file list
  ;;; The Makefile writes it with git ls-files: one path per line.

  ;; The lines of str, without the newlines. An empty line is not a path.
  (define (split-lines str)
    (let loop ([start 0] [end 0] [lines '()])
      (cond
        [(= end (string-length str))
         (reverse (if (> end start) (cons (substring str start end) lines) lines))]
        [(char=? (string-ref str end) #\newline)
         (loop (+ end 1)
               (+ end 1)
               (if (> end start) (cons (substring str start end) lines) lines))]
        [else (loop start (+ end 1) lines)])))

  ;; The paths of the list file, in order. Raises on a missing file or
  ;; one that is not UTF-8.
  (define (read-path-list path)
    (split-lines (read-file->string path)))

  ;;; HTML

  ;; str with the characters that would end an element escaped. Every
  ;; path in the page goes through it.
  (define (escape-text str)
    (call-with-string-output-port
     (lambda (port)
       (string-for-each
        (lambda (ch)
          (case ch
            [(#\&) (put-string port "&amp;")]
            [(#\<) (put-string port "&lt;")]
            [else (write-char ch port)]))
        str))))

  ;; The entry page: the count and the paths, one per line.
  (define (entry-page paths)
    (call-with-string-output-port
     (lambda (port)
       (put-string port "<!DOCTYPE html>\n")
       (put-string port "<html lang=\"en\">\n<head>\n")
       (put-string port "<meta charset=\"utf-8\">\n")
       (put-string port "<title>VHC code explorer</title>\n")
       (put-string port "</head>\n<body>\n")
       (put-string port "<h1>VHC code explorer</h1>\n")
       (put-string port (format "<p>~a files.</p>\n" (length paths)))
       (put-string port "<pre>\n")
       (for-each
        (lambda (path)
          (put-string port (escape-text path))
          (newline port))
        paths)
       (put-string port "</pre>\n</body>\n</html>\n"))))

  ;; The path of the entry page in out-dir.
  (define (entry-path out-dir)
    (string-append out-dir "/index.html"))

  ;; Writes the entry page of the paths into out-dir. One binary write:
  ;; a transcoded port would encode the page byte by byte (spec §13).
  (define (write-entry-page! out-dir paths)
    (ensure-directory! out-dir)
    (call-with-binary-output-file
     (entry-path out-dir)
     (lambda (port)
       (put-bytevector port (string->utf8 (entry-page paths))))))

  ;;; The run

  ;; Reports c on stderr, as one line.
  (define (say-error! c)
    (put-string (current-error-port) "explorer: ")
    (display-condition c (current-error-port))
    (newline (current-error-port)))

  ;; Prints the usage line on stderr.
  (define (usage)
    (put-string (current-error-port) "usage: explore.ss ROOT LIST OUT\n"))

  ;; Writes the pages of the list file's paths into out-dir, and returns
  ;; the entry page's path. none when the run failed: a list file that is
  ;; missing or not UTF-8, a page that can't be written.
  (define (write-pages! list-file out-dir)
    (guard (c [else (say-error! c) none])
      (let ([paths (read-path-list list-file)])
        (write-entry-page! out-dir paths)
        (some (entry-path out-dir)))))

  ;; main : (list string) → number. args: the repo root, the file list
  ;; and the output dir. The root is not used: the entry page lists the
  ;; paths as given. Writes the pages and prints the entry page and the
  ;; unresolved count. Returns the exit status: 0 pages written, 1 the
  ;; run failed, 2 bad usage.
  (define (main args)
    (match args
      [(cons _ (cons list-file (cons out-dir ())))
       (let ([entry (write-pages! list-file out-dir)])
         (if entry
             (begin
               (printf "explorer: ~a\n" entry)
               ;; A placeholder: the link step counts the unresolved
               ;; names (X1).
               (printf "explorer: 0 unresolved names\n")
               0)
             1))]
      [else
       (usage)
       2])))
