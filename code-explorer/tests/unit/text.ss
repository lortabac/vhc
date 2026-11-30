;;; Tests for (code-explorer text): lines, the opt of file->lines, and
;;; the UTF-8 write. Writes under build/explorer-test/ only.
(import (chezscheme) (code-explorer text) (code-explorer tests harness)
        (vhc std))

(define out-dir "build/explorer-test")

;;; split-lines

;; A line ends at a newline and one trailing return goes with it.
(check-equal! "split-lines: trailing newline"
              (list "a" "b") (split-lines "a\nb\n"))
(check-equal! "split-lines: no trailing newline"
              (list "a" "b") (split-lines "a\nb"))
(check-equal! "split-lines: empty line in the middle"
              (list "a" "" "b") (split-lines "a\n\nb"))
(check-equal! "split-lines: one line without a newline"
              (list "a") (split-lines "a"))
(check-equal! "split-lines: one line with its newline"
              (list "a") (split-lines "a\n"))
;; The last newline ends a line, so there is one empty line after "a".
(check-equal! "split-lines: two trailing newlines"
              (list "a" "") (split-lines "a\n\n"))
;; No text, no lines. A newline alone is one empty line.
(check-equal! "split-lines: empty text" '() (split-lines ""))
(check-equal! "split-lines: a newline" (list "") (split-lines "\n"))
(check-equal! "split-lines: a lone CRLF" (list "") (split-lines "\r\n"))
(check-equal! "split-lines: CRLF" (list "a" "b") (split-lines "a\r\nb\r\n"))
(check-equal! "split-lines: a trailing return" (list "a") (split-lines "a\r"))
;; Only a return before the newline goes; one inside the line stays.
(check-equal! "split-lines: a return inside a line"
              (list "a\rb") (split-lines "a\rb"))
(check-equal! "split-lines: a tab stays" (list "\ta") (split-lines "\ta\n"))

;;; file->lines

;; The whole file: a UTF-8 file's lines, or none.
(check-equal! "file->lines: a text file"
              (list "λ one" "two") (file->lines "tests/unit/data/std-text.txt"))
(check-equal! "file->lines: not UTF-8"
              #f (file->lines "tests/unit/data/bad-utf8.txt"))
;; A missing file raises: it is no binary file, so file->lines doesn't
;; give none for it.
(check-equal! "file->lines: a missing file raises"
              'raised (guard (c [(i/o-error? c) 'raised]) (file->lines "no/such.txt")))

;;; write-utf8-file!

(define written (string-append out-dir "/utf8/text.txt"))

(write-utf8-file! written "é\n")
(check-equal! "write-utf8-file!: UTF-8 bytes" 3
              (bytevector-length (read-file->bytevector written)))

;;; char-index

(check-equal! "char-index: found" 1 (char-index #\/ "a/b"))
(check-equal! "char-index: not found" #f (char-index #\/ "ab"))

;;; starts-with?

(check-equal! "starts-with?: a prefix and a longer one" (list #t #f #t #f)
              (list (starts-with? "src/a.html" "src/")
                    (starts-with? "src/a.html" "tree/")
                    (starts-with? "src/a.html" "")
                    (starts-with? "a" "aa")))
