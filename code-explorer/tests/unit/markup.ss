;;; Tests for (code-explorer markup): the line cursor, the multi-line rule,
;;; the site cursor and the banner, against synthetic tokens and sites — the
;;; test a second copy of the engine could not have (spec §3, §5.3, D22,
;;; D35). Data only: a body is compared through the views below, never as
;;; HTML.
(import (chezscheme) (code-explorer markup) (code-explorer text)
        (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_page) cx:))

;;; Views

;; A piece as the checks compare it: plain source, or a class and its text.
(define (piece-view piece)
  (match piece
    [(cx:plain str) (list 'plain str)]
    [(cx:marked mark str) (list 'marked (class-of mark) str)]
    [(cx:anchored mark anchor str) (list 'anchored (class-of mark) anchor str)]
    [(cx:def_link mark href anchor str)
     (list 'def_link (class-of mark) href anchor str)]
    [(cx:linked mark href title str) (list 'linked (class-of mark) href title str)]))

;; A class as the word the style sheet uses (spec §4.3).
(define (class-of mark)
  (match mark
    [(cx:hl_comment) "comment"]
    [(cx:hl_string) "string"]
    [(cx:hl_literal) "literal"]
    [(cx:hl_keyword) "keyword"]
    [(cx:hl_def) "def"]
    [(cx:hl_def_schema) "def schema"]
    [(cx:hl_use) "use"]
    [(cx:hl_use_guess) "use guess"]
    [(cx:hl_use_schema) "use schema"]
    [(cx:hl_use_schema_guess) "use schema guess"]
    [(cx:hl_local) "use local"]
    [(cx:hl_unresolved) "unresolved"]
    [(cx:hl_variable) "variable"]
    [(cx:hl_directive) "directive"]
    [(cx:hl_rule) "rule"]
    [(cx:hl_operator) "operator"]))

;; The text a piece holds.
(define (piece-text piece)
  (match piece
    [(cx:plain str) str]
    [(cx:marked _ str) str]
    [(cx:anchored _ _ str) str]
    [(cx:def_link _ _ _ str) str]
    [(cx:linked _ _ _ str) str]))

;; A line as the text its pieces add up to.
(define (line-text pieces)
  (fold-left (lambda (acc piece) (string-append acc (piece-text piece)))
             "" pieces))

;; The lines of a body as one text each, in order.
(define (line-texts lines)
  (map line-text lines))

;;; The values a language would hand the engine

;; A token a page leaves plain.
(define (plain-token line col text)
  (make-markup-token line col text none))

;; A name site at (line, col) whose piece is the anchor anchor.
(define (anchored-site line col anchor)
  (make-markup-site line col
                    (lambda (text) (cx:make-anchored cx:hl_def anchor text))))

;; The pieces of text's lines, the sites drawn where they stand: each line as
;; the checks compare it.
(define (lines-with-sites text tokens sites)
  (map (lambda (pieces) (map piece-view pieces))
       (markup-lines text tokens sites)))

;; The same with no site at all: the whole page is the source.
(define (lines-of text tokens)
  (lines-with-sites text tokens '()))

;; Does thunk raise?
(define (raises? thunk)
  (guard (condition [else #t]) (thunk) #f))

;;; A token that crosses lines

;; A token whose text holds a newline is drawn on every line, from the one
;; text: its pieces are the line's.
(check-equal! "markup: a token that crosses lines is drawn on each"
              (list (list (list 'marked "comment" "ab"))
                    (list (list 'marked "comment" "cd")))
              (lines-of "ab\ncd"
                        (list (make-markup-token 1 1 "ab\ncd" (some cx:hl_comment)))))

;; A blank segment inside it is no piece, and its line is still there.
(check-equal! "markup: a blank line inside a token is no piece of its own"
              (list (list (list 'marked "comment" "ab"))
                    '()
                    (list (list 'marked "comment" "cd")))
              (lines-of "ab\n\ncd"
                        (list (make-markup-token 1 1 "ab\n\ncd" (some cx:hl_comment)))))

;; A token that covers a line end leaves the cursor on the line's end: the
;; plain source before it is one piece, and the token's own lines follow.
(check-equal! "markup: a token that covers a line end"
              (list (list (list 'plain "x") (list 'plain " ")
                          (list 'marked "string" "\"a"))
                    (list (list 'marked "string" "b"))
                    (list (list 'marked "string" "c\"")))
              (lines-of "x \"a\nb\nc\""
                        (list (plain-token 1 1 "x")
                              (make-markup-token 1 3 "\"a\nb\nc\"" (some cx:hl_string)))))

;;; The lines a page shows in full

;; No text, no line. A newline is one empty line, and a line of spaces is
;; one plain piece (spec §3).
(check-equal! "markup: no text is no line" '() (lines-of "" '()))
(check-equal! "markup: a newline is one empty line" (list '()) (lines-of "\n" '()))
(check-equal! "markup: a line of spaces is one plain piece"
              (list (list (list 'plain "  "))) (lines-of "  " '()))

;; A text with no class on any token is the source as it is: the pieces of
;; each line add up to that line, blank line and all.
(define round-trip-text "(a 1 \"s\")\n\n  b\n")
(define round-trip-tokens
  (list (plain-token 1 1 "(") (plain-token 1 2 "a") (plain-token 1 4 "1")
        (plain-token 1 6 "\"s\"") (plain-token 1 9 ")") (plain-token 3 3 "b")))

(check-equal! "markup: a token with no class is the source as it is"
              (split-lines round-trip-text)
              (line-texts (markup-lines round-trip-text round-trip-tokens '())))

;; The same with a class on every token: the page still gives the source
;; back, whatever the class says (spec §3).
(check-equal! "markup: a marked text comes back"
              (split-lines round-trip-text)
              (line-texts
               (markup-lines round-trip-text
                             (list (plain-token 1 1 "(")
                                   (make-markup-token 1 2 "a" (some cx:hl_keyword))
                                   (make-markup-token 1 4 "1" (some cx:hl_literal))
                                   (make-markup-token 1 6 "\"s\"" (some cx:hl_string))
                                   (plain-token 1 9 ")")
                                   (plain-token 3 3 "b"))
                             '())))

;; A piece of no class is plain source.
(check-equal! "markup: a piece with no class is plain"
              (list 'plain "x") (piece-view (make-piece none "x")))

;; A piece of a class is that class's.
(check-equal! "markup: a piece with a class is marked"
              (list 'marked "literal" "1")
              (piece-view (make-piece (some cx:hl_literal) "1")))

;;; A site, and a second one at the same position

;; A site's piece is drawn at its token's position, and the source around it
;; is still there.
(check-equal! "markup: a site is drawn at its token"
              (list (list (list 'plain "(")
                          (list 'anchored "def" "def:x" "a")
                          (list 'plain ")")))
              (lines-with-sites "(a)"
                                (list (plain-token 1 1 "(") (plain-token 1 2 "a")
                                      (plain-token 1 3 ")"))
                                (list (anchored-site 1 2 "def:x"))))

;; Two sites at one position: one token, one text, so the second is drawn
;; with none — an anchor whose name is written nowhere but here (§5.3, D35).
(check-equal! "markup: a second site at one position takes a copy with no text"
              (list (list (list 'plain "(")
                          (list 'anchored "def" "def:x" "a")
                          (list 'anchored "def" "def:y" "")
                          (list 'plain ")")))
              (lines-with-sites "(a)"
                                (list (plain-token 1 1 "(") (plain-token 1 2 "a")
                                      (plain-token 1 3 ")"))
                                (list (anchored-site 1 2 "def:x")
                                      (anchored-site 1 2 "def:y"))))

;; The sites are met in (line, col) order and each one is drawn once.
(check-equal! "markup: the sites of a page, in order"
              (list (list (list 'anchored "def" "def:a" "a")
                          (list 'plain " ")
                          (list 'anchored "def" "def:b" "b"))
                    (list (list 'anchored "def" "def:c" "c")))
              (lines-with-sites "a b\nc"
                                (list (plain-token 1 1 "a") (plain-token 1 3 "b")
                                      (plain-token 2 1 "c"))
                                (list (anchored-site 1 1 "def:a")
                                      (anchored-site 1 3 "def:b")
                                      (anchored-site 2 1 "def:c"))))

;;; A site no token meets stops the run (§5.1, G12)

;; A site past the last token is a name drawn nowhere: the run stops
;; instead of writing a page that has lost it.
(check! "markup: a site no token meets stops the run"
        (raises? (lambda ()
                   (markup-lines "a" (list (plain-token 1 1 "a"))
                                 (list (anchored-site 2 1 "def:x"))))))

;; A site behind the token being drawn is one the markup has passed, and
;; its name would come out wrong: the run stops too.
(check! "markup: a site behind its token stops the run"
        (raises? (lambda ()
                   (markup-lines "a b"
                                 (list (plain-token 1 1 "a") (plain-token 1 3 "b"))
                                 (list (anchored-site 1 2 "def:x"))))))

;; A site on a token that crosses lines: a link and an anchor hold one
;; text, and the token is drawn one piece per line (§4.4, D32).
(check! "markup: a site on a token that crosses lines stops the run"
        (raises? (lambda ()
                   (markup-lines "ab\ncd"
                                 (list (plain-token 1 1 "ab\ncd"))
                                 (list (anchored-site 1 1 "def:x"))))))

;;; The banner (spec §3, D22, D33)

;; The sentence's shape, asserted once: the line, the phrase the language
;; gives, and the clause that says the page is plain text. Each language's own
;; phrases are its own test's; the second language's is where the two get
;; compared.
(check-equal! "markup: the banner's sentence"
              (string-append
               "Not highlighted: line 7 opens a string that never ends."
               " The page is plain text (spec §3, D22).")
              (banner-line 7 "opens a string that never ends."))
