;;; Tests for (code-explorer text): the lines of a text (the split, and one line
;;; with the lines from it on), the content of a file, and the UTF-8 write.
;;; Writes under build/explorer-test/ only.
(import (chezscheme) (code-explorer text) (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_page) cx:))

(define out-dir "build/explorer-test")
(define data-dir (string-append out-dir "/body"))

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

;;; line-and-rest

;; What line-and-rest answers, as the pair the checks compare: the line's text
;; and the lines from it on.
(define (line-and-rest-view lines n)
  (let-values ([(text rest) (line-and-rest lines n)])
    (list text rest)))

(check-equal! "line-and-rest: a line in the middle"
              (list "b" (list "b" "c")) (line-and-rest-view (list "a" "b" "c") 2))
(check-equal! "line-and-rest: the first line"
              (list "a" (list "a" "b" "c")) (line-and-rest-view (list "a" "b" "c") 1))
(check-equal! "line-and-rest: the last line"
              (list "c" (list "c")) (line-and-rest-view (list "a" "b" "c") 3))
;; Past the last line the last line stands, and the rest is that line alone.
(check-equal! "line-and-rest: a line past the last"
              (list "c" (list "c")) (line-and-rest-view (list "a" "b" "c") 9))
(check-equal! "line-and-rest: no lines at all"
              (list "" '()) (line-and-rest-view '() 1))
;; A blank line is a line: its text is empty, and the rest still starts at it.
(check-equal! "line-and-rest: a blank line"
              (list "" (list "" "c")) (line-and-rest-view (list "a" "" "c") 2))

;;; file->content

;; A content as the values the checks compare: text gives its lines (what
;; its page shows), a stub gives its reason and its size.
(define (content-view content)
  (match content
    [(cx:text_content text) (list 'text (split-lines text))]
    [(cx:stub_content reason size) (list 'stub (reason-view reason) size)]))

;; The reason as a short word, for the same.
(define (reason-view reason)
  (match reason
    [(cx:not_utf8) 'not-utf8]
    [(cx:nul_byte) 'nul-byte]))

;; The test writes the files it reads: a text one, a bad UTF-8 one, one
;; with a NUL byte in it, one that is both, and an empty one.
(define (spit-bytes path bytes)
  (call-with-binary-output-file path (lambda (p) (put-bytevector p bytes))))

(write-utf8-file! (string-append data-dir "/text.txt") "λ one\ntwo")
(spit-bytes (string-append data-dir "/bad-utf8.txt") #vu8(97 255 98))
(write-utf8-file! (string-append data-dir "/nul.txt")
                  (string-append "a" (string #\nul) "b\n"))
(spit-bytes (string-append data-dir "/both.txt") #vu8(97 255 0 98))
(write-utf8-file! (string-append data-dir "/empty.txt") "")

(check-equal! "file->content: a text file" (list 'text (list "λ one" "two"))
              (content-view (file->content (string-append data-dir "/text.txt"))))
;; Not UTF-8, and a size that is the file's bytes.
(check-equal! "file->content: not UTF-8 is a stub" (list 'stub 'not-utf8 3)
              (content-view (file->content (string-append data-dir "/bad-utf8.txt"))))
;; A file that reads as UTF-8 and holds a NUL byte is no text either: a NUL
;; is no character a page can show. One tracked file is one:
;; code-explorer/tests/fixtures/tree/nul.txt.
(check-equal! "file->content: a NUL byte is a stub" (list 'stub 'nul-byte 4)
              (content-view (file->content (string-append data-dir "/nul.txt"))))
;; A file that is both not UTF-8 and NUL-bearing gets the first reason:
;; decoding fails first, so the NUL is never looked for. No tracked file is
;; both, and the fixture that is must not change reason on a refactor.
(check-equal! "file->content: not UTF-8 wins over a NUL byte" (list 'stub 'not-utf8 4)
              (content-view (file->content (string-append data-dir "/both.txt"))))
;; An empty file is text, not a stub: it has no lines, and no reason.
(check-equal! "file->content: an empty file is text" (list 'text '())
              (content-view (file->content (string-append data-dir "/empty.txt"))))
;; A missing file raises: it is no stub, so file->content doesn't answer one
;; for it.
(check-equal! "file->content: a missing file raises" 'raised
              (guard (c [(i/o-error? c) 'raised]) (file->content "no/such.txt")))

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
