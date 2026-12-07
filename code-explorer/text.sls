;;; Reading a file as text or as a stub when it holds none, and writing
;;; text back out. The Scheme reader of X1 and the YCHR reader of X2 sit on
;;; top of this.
;;;
;;; split-lines is the one rule for line ends (spec §3): a line ends at
;;; #\newline, and one #\return before it is dropped. So a CRLF file
;;; gives the same lines as an LF file, and a text that ends with a
;;; newline has no empty last line. A file's page copies the lines as
;;; they are here.
(library (code-explorer text)
  (export
    ;; Strings
    char-index starts-with? ends-with?
    ;; A name and an arity, as §6.2 spells a pair
    name-arity
    ;; Lines
    split-lines line-and-rest
    ;; A file's content
    file->content
    ;; Writing
    write-utf8-file!)
  (import (chezscheme) (vhc std)
          (prefix (ychr ground-types cx_page) cx:))

  ;;; Strings

  ;; The position of ch in str, or none.
  (define (char-index ch str)
    (let ([len (string-length str)])
      (let loop ([i 0])
        (cond
          [(= i len) none]
          [(char=? (string-ref str i) ch) (some i)]
          [else (loop (+ i 1))]))))

  ;; Does str start with prefix? A prefix longer than str matches nothing.
  (define (starts-with? str prefix)
    (let ([len (string-length prefix)])
      (and (>= (string-length str) len)
           (string=? (substring str 0 len) prefix))))

  ;; Does str end with suffix? A suffix longer than str matches nothing.
  (define (ends-with? str suffix)
    (let ([n (string-length str)] [m (string-length suffix)])
      (and (>= n m) (string=? (substring str (- n m) n) suffix))))

  ;; name/arity: §6.2's spelling of a constraint or a function, which is the key
  ;; YCHR's tables are kept by and the anchor half of a name (chr-builtins,
  ;; chr-decl, chr-program).
  (define (name-arity name arity)
    (string-append name "/" (number->string arity)))

  ;;; Lines

  ;; line with one trailing #\return dropped.
  (define (no-cr line)
    (let ([len (string-length line)])
      (if (and (> len 0) (char=? (string-ref line (- len 1)) #\return))
          (substring line 0 (- len 1))
          line)))

  ;; The lines of str, line ends dropped: "" has none, "\n" has one
  ;; empty line. A #\return that isn't before a #\newline stays in the
  ;; line (no tracked file has one).
  (define (split-lines str)
    (let ([len (string-length str)])
      (let loop ([start 0] [end 0] [lines '()])
        (cond
          [(= end len)
           (reverse (if (> end start)
                        (cons (no-cr (substring str start end)) lines)
                        lines))]
          [(char=? (string-ref str end) #\newline)
           (loop (+ end 1) (+ end 1) (cons (no-cr (substring str start end)) lines))]
          [else (loop start (+ end 1) lines)]))))

  ;; The text of line n of lines, and the lines from n on. n counts from 1; a
  ;; line past the last one answers the last line's text and an empty list, and
  ;; an empty list answers "" and '().
  (define (line-and-rest lines n)
    (cond
      [(null? lines) (values "" '())]
      [(or (<= n 1) (null? (cdr lines))) (values (car lines) lines)]
      [else (line-and-rest (cdr lines) (- n 1))]))

  ;;; A file's content

  ;; What the file at path holds, from one read of its bytes (spec §3,
  ;; D21, D28): its text, or a stub. A file that isn't UTF-8, or that
  ;; holds a NUL byte, gets a stub: a NUL is no character a page can show.
  ;; A file that is both gets the first reason. The text comes back whole,
  ;; because a Scheme page needs its lines and its tokens from one read.
  ;; Any other i/o error, a missing file say, raises: the driver catches
  ;; it once.
  (define (file->content path)
    (let* ([bytes (read-file->bytevector path)]
           [size (bytevector-length bytes)]
           [text (guard (c [(i/o-decoding-error? c) none])
                   (some (bytevector->string/strict bytes path)))])
      (cond
        [(not text) (cx:make-stub_content cx:not_utf8 size)]
        [(some? (char-index #\nul text)) (cx:make-stub_content cx:nul_byte size)]
        [else (cx:make-text_content text)])))

  ;;; Writing

  ;; Writes text to path as UTF-8, making the parent directory. One
  ;; write: a transcoded port would encode the page byte by byte
  ;; (spec §13).
  (define (write-utf8-file! path text)
    (ensure-directory! (path-parent path))
    (call-with-binary-output-file
     path
     (lambda (port) (put-bytevector port (string->utf8 text))))))
