;;; Tests for (code-explorer scheme-markup): the pieces of a Scheme file's
;;; page, the banner of a broken file, and the invariant that the pieces
;;; give the source back (spec §3, §4.3, D22, D33). Data only: a body is
;;; compared through the views below, never as HTML.
(import (chezscheme) (code-explorer scheme-markup) (code-explorer scheme-read)
        (code-explorer text) (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_page) cx:)
        (prefix (ychr ground-types cx_scheme) cs:))

;;; Views

;; A piece as the checks compare it: plain source, or a class and its
;; text. The class is the word the style sheet uses (spec §4.3).
(define (piece-view piece)
  (match piece
    [(cx:plain str) (list 'plain str)]
    [(cx:marked mark str) (list 'marked (class-of mark) str)]))

;; A highlight as its class name.
(define (class-of mark)
  (match mark
    [(cx:hl_comment) "comment"]
    [(cx:hl_string) "string"]
    [(cx:hl_literal) "literal"]))

;; The pieces of a text that reads, one piece list per line.
(define (lines-of text)
  (match (scheme-body text (read-scheme text))
    [(cx:code_body lines) (map (lambda (pieces) (map piece-view pieces)) lines)]
    [(cx:broken_body banner lines) (list 'broken banner lines)]))

;; The text a piece holds.
(define (piece-text piece)
  (match piece
    [(cx:plain str) str]
    [(cx:marked mark str) str]))

;; A line's pieces as the source line again.
(define (pieces-text pieces)
  (apply string-append (map piece-text pieces)))

;;; One line, every kind of token

(check-equal! "scheme-markup: one line, every class"
              (list (list (list 'plain "(")
                          (list 'plain "f")
                          (list 'plain " ")
                          (list 'plain "'")
                          (list 'plain "q")
                          (list 'plain " ")
                          (list 'plain "`")
                          (list 'plain "r")
                          (list 'plain " ")
                          (list 'plain ",")
                          (list 'plain "s")
                          (list 'plain " ")
                          (list 'plain ",@")
                          (list 'plain "t")
                          (list 'plain " ")
                          (list 'marked "string" "\"x\"")
                          (list 'plain " ")
                          (list 'marked "literal" "1")
                          (list 'plain " ")
                          (list 'marked "literal" "#\\c")
                          (list 'plain " ")
                          (list 'marked "literal" "#t")
                          (list 'plain " ")
                          (list 'plain ".")
                          (list 'plain ")")
                          (list 'plain " ")
                          (list 'marked "comment" "; c")))
              (lines-of "(f 'q `r ,s ,@t \"x\" 1 #\\c #t .) ; c"))

;; The T01 reader files the four marks and #; as other literals, so #' is
;; a token and the x after it another. None of the five is a value, so a
;; page leaves it plain, like the ' and , it pairs with (D33).
(check-equal! "scheme-markup: #'x is two plain pieces"
              (list (list (list 'plain "#'") (list 'plain "x")))
              (lines-of "#'x"))
(check-equal! "scheme-markup: a datum comment and a boolean"
              (list (list (list 'plain "#;") (list 'plain " ")
                          (list 'marked "literal" "#t")))
              (lines-of "#; #t"))
;; All five, side by side: the reader files each one as an other literal,
;; and a page leaves each one plain (D33).
(check-equal! "scheme-markup: the five marks T01 files as literals are plain"
              (list (list (list 'plain "#'") (list 'plain " ")
                          (list 'plain "#`") (list 'plain " ")
                          (list 'plain "#,") (list 'plain " ")
                          (list 'plain "#,@") (list 'plain " ")
                          (list 'plain "#;")))
              (lines-of "#' #` #, #,@ #;"))

;;; Tokens that cross lines

(check-equal! "scheme-markup: a block comment over two lines"
              (list (list (list 'marked "comment" "#| a"))
                    (list (list 'marked "comment" "b |#")
                          (list 'plain " ")
                          (list 'plain "x")))
              (lines-of "#| a\nb |# x"))
(check-equal! "scheme-markup: a string over two lines"
              (list (list (list 'marked "string" "\"a"))
                    (list (list 'marked "string" "b\"")))
              (lines-of "\"a\nb\""))
;; A verbatim symbol is an identifier, so its pieces are plain: only the
;; three classes are marked this task.
(check-equal! "scheme-markup: a verbatim symbol over two lines"
              (list (list (list 'plain "|a")) (list (list 'plain "b|")))
              (lines-of "|a\nb|"))
(check-equal! "scheme-markup: a #\\ and the newline after it"
              (list (list (list 'marked "literal" "#\\"))
                    (list (list 'plain "(") (list 'plain "x") (list 'plain ")")))
              (lines-of "#\\\n(x)"))
;; The empty middle line is a line with no piece, and no empty span.
(check-equal! "scheme-markup: a blank line inside a block comment"
              (list (list (list 'marked "comment" "#| a"))
                    '()
                    (list (list 'marked "comment" " b |#")))
              (lines-of "#| a\n\n b |#"))

;;; Lines with no token, and no text

;; The tail of a line is plain source, trailing spaces and all (spec §3).
(check-equal! "scheme-markup: trailing spaces and a blank line"
              (list (list (list 'plain "x") (list 'plain "  "))
                    '()
                    (list (list 'plain "y")))
              (lines-of "x  \n\ny"))
(check-equal! "scheme-markup: an empty text has no line" '()
              (lines-of ""))
(check-equal! "scheme-markup: a text of one newline has one empty line" (list '())
              (lines-of "\n"))

;;; The source comes back

;; Does the markup keep text: one piece list per source line, and each
;; line's pieces give the line back. This is what a page copies (§3).
(define (keeps-text? text)
  (let ([lines (split-lines text)])
    (match (scheme-body text (read-scheme text))
      [(cx:code_body pieces)
       (and (= (length pieces) (length lines))
            (for-all (lambda (one-line source) (string=? (pieces-text one-line)
                                                         source))
                     pieces lines))]
      [(cx:broken_body _ _) #f])))

(check! "scheme-markup: vhc/backend/lower.sls comes back"
        (keeps-text? (read-file->string "vhc/backend/lower.sls")))
(check! "scheme-markup: bin/vhc-check comes back"
        (keeps-text? (read-file->string "bin/vhc-check")))
(check! "scheme-markup: checker/prims/chez.scm comes back"
        (keeps-text? (read-file->string "checker/prims/chez.scm")))
(check! "scheme-markup: a text with no line end comes back"
        (keeps-text? "x"))
(check! "scheme-markup: a text of blank lines comes back" (keeps-text? "\n\n\na"))
(check! "scheme-markup: a block comment at the end comes back"
        (keeps-text? "(a)\n#| b\n c |#\n"))

;;; The classes

;; The class names the markup of text uses, each once, in the order the
;; page meets them.
(define (classes-of text)
  (let ([all (match (scheme-body text (read-scheme text))
               [(cx:code_body lines) (apply append lines)]
               [(cx:broken_body banner lines) '()])])
    (let loop ([pieces all] [seen '()])
      (cond
        [(null? pieces) (reverse seen)]
        [else
         (match (car pieces)
           [(cx:plain str) (loop (cdr pieces) seen)]
           [(cx:marked mark str)
            (let ([class (class-of mark)])
              (if (memp (lambda (s) (string=? s class)) seen)
                  (loop (cdr pieces) seen)
                  (loop (cdr pieces) (cons class seen))))])]))))

;; Only three classes this task (spec §4.3): the keyword class and the
;; name at a definition come with T05's resolver.
(check-equal! "scheme-markup: the classes are comment, string and literal"
              (list "comment" "string" "literal")
              (classes-of "#| c |# ; d\n\"s\" 1 #\\a #t foo (bar) .\n"))

;;; Broken files

;; The banner and the plain lines of a text the reader gives up on.
(define (broken-view text)
  (match (scheme-body text (read-scheme text))
    [(cx:broken_body banner lines) (list banner lines)]
    [(cx:code_body _) (list 'read-ok)]))

(check-equal! "scheme-markup: the banner of an unterminated string"
              (list (string-append
                     "Not highlighted: line 1 opens a string that never ends."
                     " The page is plain text (spec §3, D22).")
                    (list "\"abc"))
              (broken-view "\"abc"))
(check-equal! "scheme-markup: the banner of an unterminated block comment"
              (list (string-append
                     "Not highlighted: line 1 opens a #| comment that never ends."
                     " The page is plain text (spec §3, D22).")
                    (list "#| a"))
              (broken-view "#| a"))
(check-equal! "scheme-markup: the banner of an unterminated verbatim symbol"
              (list (string-append
                     "Not highlighted: line 1 opens a |…| symbol that never ends."
                     " The page is plain text (spec §3, D22).")
                    (list "|a"))
              (broken-view "|a"))
(check-equal! "scheme-markup: the banner of a bracket that never closes"
              (list (string-append
                     "Not highlighted: line 1 opens a bracket that never closes."
                     " The page is plain text (spec §3, D22).")
                    (list "(a"))
              (broken-view "(a"))
(check-equal! "scheme-markup: the banner of a bracket never opened"
              (list (string-append
                     "Not highlighted: line 1 closes a bracket that was never opened."
                     " The page is plain text (spec §3, D22).")
                    (list ")"))
              (broken-view ")"))
;; The line is the one the token starts on, and the column is not in the
;; sentence: a broken page on line 2 says 2 (spec §17 D33).
(check-equal! "scheme-markup: the banner names the line the token starts on"
              (list (string-append
                     "Not highlighted: line 2 opens a string that never ends."
                     " The page is plain text (spec §3, D22).")
                    (list "x" "\"abc"))
              (broken-view "x\n\"abc"))
;; A token that crosses lines: this string starts on line 1 and the
;; reader meets the end of the file on line 2, and the banner says 1.
(check-equal! "scheme-markup: a string the file ends inside says its first line"
              (list (string-append
                     "Not highlighted: line 1 opens a string that never ends."
                     " The page is plain text (spec §3, D22).")
                    (list "\"a" " b"))
              (broken-view "\"a\n b"))
;; A whole file of the repo, broken on purpose: a banner and its lines.
(check! "scheme-markup: a broken fixture gets the banner and its lines"
        (let ([text (read-file->string
                     "tests/checker/fail/syntax-read-unbalanced.sls")])
          (match (scheme-body text (read-scheme text))
            [(cx:broken_body banner lines)
             (and (string=? banner
                            (string-append
                             "Not highlighted: line 2 opens a bracket that never closes."
                             " The page is plain text (spec §3, D22)."))
                  (equal? lines (split-lines text)))]
            [(cx:code_body lines) #f])))
