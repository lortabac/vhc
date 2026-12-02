;;; What a file is, which decides its page (spec §3, D18, G10): Scheme
;;; code with links, a .scm with highlighting only, YCHR code, or plain text.
;;;
;;; The path decides, except for a file with no extension at all: then
;;; its first line does (spec §3's shebang row).
(library (code-explorer file-kind)
  (export file-kind)
  (import (chezscheme) (vhc std)
          (code-explorer text)
          (prefix (ychr ground-types cx_page) cx:))

  ;;; Paths

  ;; The part of path after its last "/": "a/b/c.sls" gives "c.sls".
  (define (basename path)
    (let ([len (string-length path)])
      (let loop ([i len])
        (cond
          [(= i 0) path]
          [(char=? (string-ref path (- i 1)) #\/) (substring path i len)]
          [else (loop (- i 1))]))))

  ;; The extension of base without its dot, or none when base has no dot.
  ;; A leading dot counts: a dotfile is no extensionless file, so its
  ;; text is never read for a shebang.
  (define (extension base)
    (let ([len (string-length base)])
      (let loop ([i len])
        (cond
          [(= i 0) none]
          [(char=? (string-ref base (- i 1)) #\.) (some (substring base i len))]
          [else (loop (- i 1))]))))

  ;;; Text

  ;; Does str hold sub? A hand loop: string-search-forward is not in the
  ;; checker's table of primitives.
  (define (contains? str sub)
    (let ([len (string-length str)]
          [m (string-length sub)])
      (let loop ([i 0])
        (cond
          [(> (+ i m) len) #f]
          [(string=? (substring str i (+ i m)) sub) #t]
          [else (loop (+ i 1))]))))

  ;; The first line of text, its line end dropped, or none for a text with
  ;; no line at all.
  (define (first-line text)
    (let ([lines (split-lines text)])
      (if (null? lines) none (some (car lines)))))

  ;; Is text's first line Chez's script line (spec §3)? That is a #! line
  ;; that names scheme and holds --script: a #! line of another language,
  ;; whether or not it takes a --script, is no Scheme file.
  (define (scheme-script? text)
    (let ([line (first-line text)])
      (if line
          (and (starts-with? line "#!")
               (contains? line "scheme")
               (contains? line "--script"))
          #f)))

  ;;; The kind

  ;; The kind of the file at path, whose text is text. The extension
  ;; decides first, and it is the basename's: a dot in a directory name
  ;; is no extension, so "a.b/c" is judged by "c". A basename with no dot
  ;; is the one case that reads the text. The suffix is case-sensitive:
  ;; ".SLS" is no Scheme file.
  (define (file-kind path text)
    (let* ([base (basename path)]
           [ext (extension base)])
      (cond
        [(not ext) (if (scheme-script? text) cx:scheme_code cx:plain_text)]
        [(or (string=? ext "sls") (string=? ext "ss")) cx:scheme_code]
        [(string=? ext "scm") cx:scm_code]
        [(string=? ext "chr") cx:chr_code]
        [else cx:plain_text]))))
