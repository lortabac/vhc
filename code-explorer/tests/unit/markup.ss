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
    [(cx:linked mark href title str) (list 'linked (class-of mark) href title str)]
    [(cx:occurrence clause str) (list 'occurrence clause str)]))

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

;; A name site at (line, col) drawing the run of its token's text on line
;; run-line of that text, from from to to, all three zero-based, as an anchor
;; named anchor (§7).
(define (run-site line col run-line from to anchor)
  (make-markup-run line col run-line from to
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

;;; A site that draws a run of its token

;; One run is drawn exactly as T05 drew it: the run sits between the token's
;; own pieces, the class written before it and after it.
(check-equal! "markup: a run inside a token sits between its pieces"
              (list (list (list 'marked "comment" "#| ")
                          (list 'anchored "def" "def:note" "Note [X]")
                          (list 'marked "comment" " |#")))
              (lines-with-sites "#| Note [X] |#"
                                (list (make-markup-token 1 1 "#| Note [X] |#"
                                                         (some cx:hl_comment)))
                                (list (run-site 1 1 0 3 11 "def:note"))))

;; A run at the token's start leaves no piece before it: a piece of no text
;; is no piece.
(check-equal! "markup: a run at a token's start has no piece before it"
              (list (list (list 'anchored "def" "def:note" "Note [X]")))
              (lines-with-sites "Note [X]"
                                (list (make-markup-token 1 1 "Note [X]"
                                                         (some cx:hl_comment)))
                                (list (run-site 1 1 0 0 8 "def:note"))))

;; A run at the token's end leaves no piece after it.
(check-equal! "markup: a run at a token's end has no piece after it"
              (list (list (list 'marked "comment" "#| ")
                          (list 'anchored "def" "def:note" "Note [X]")))
              (lines-with-sites "#| Note [X]"
                                (list (make-markup-token 1 1 "#| Note [X]"
                                                         (some cx:hl_comment)))
                                (list (run-site 1 1 0 3 11 "def:note"))))

;; A run inside a token that crosses lines is drawn on the token's first line,
;; and the token's other lines follow one piece per line.
(define run-across-text "#| Note [X] ab\ncd |#")

(check-equal! "markup: a run inside a token that crosses lines"
              (list (list (list 'marked "comment" "#| ")
                          (list 'anchored "def" "def:note" "Note [X]")
                          (list 'marked "comment" " ab"))
                    (list (list 'marked "comment" "cd |#")))
              (lines-with-sites run-across-text
                                (list (make-markup-token 1 1 run-across-text
                                                         (some cx:hl_comment)))
                                (list (run-site 1 1 0 3 11 "def:note"))))

;; The same page still gives the source back.
(check-equal! "markup: a run inside a token that crosses lines keeps the text"
              (split-lines run-across-text)
              (line-texts (markup-lines run-across-text
                                        (list (make-markup-token 1 1 run-across-text
                                                                 (some cx:hl_comment)))
                                        (list (run-site 1 1 0 3 11 "def:note")))))

;; A run that ends past its own line's last character would cut text no line
;; holds: the run stops (§4.3, §7).
(check! "markup: a run past the end of its line stops the run"
        (raises? (lambda ()
                   (markup-lines "#| Note [X\nbody"
                                 (list (make-markup-token 1 1 "#| Note [X\nbody"
                                                          (some cx:hl_comment)))
                                 (list (run-site 1 1 0 3 15 "def:note"))))))

;; Two runs at one position are two runs: each site's piece takes its own run's
;; text, and the token's own class is written between them (§4.3, §7).
(check-equal! "markup: two runs in one token are drawn in order"
              (list (list (list 'marked "comment" "#| ")
                          (list 'anchored "def" "def:first" "Note [X]")
                          (list 'marked "comment" " and ")
                          (list 'anchored "def" "def:second" "Note [Y]")
                          (list 'marked "comment" " |#")))
              (lines-with-sites "#| Note [X] and Note [Y] |#"
                                (list (make-markup-token 1 1 "#| Note [X] and Note [Y] |#"
                                                         (some cx:hl_comment)))
                                (list (run-site 1 1 0 3 11 "def:first")
                                      (run-site 1 1 0 16 24 "def:second"))))

;; A run's line is a line of its token: one on the second line leaves the first
;; whole and draws inside the second (§4.3, §7).
(check-equal! "markup: a run on the token's second line"
              (list (list (list 'marked "comment" "#| first"))
                    (list (list 'marked "comment" "   ")
                          (list 'anchored "def" "def:note" "Note [X]")
                          (list 'marked "comment" " b |#")))
              (let ([text "#| first\n   Note [X] b |#"])
                (lines-with-sites text
                                  (list (make-markup-token 1 1 text
                                                           (some cx:hl_comment)))
                                  (list (run-site 1 1 1 3 11 "def:note")))))

;; Two lines of one token, each with its own run: the lines are drawn in order
;; and the token's class is written around the runs of each (§4.3, §7).
(check-equal! "markup: runs on two lines of one token"
              (list (list (list 'marked "comment" "#| ")
                          (list 'anchored "def" "def:first" "Note [X]"))
                    (list (list 'marked "comment" "   ")
                          (list 'anchored "def" "def:second" "Note [Y]")
                          (list 'marked "comment" " |#")))
              (let ([text "#| Note [X]\n   Note [Y] |#"])
                (lines-with-sites text
                                  (list (make-markup-token 1 1 text
                                                           (some cx:hl_comment)))
                                  (list (run-site 1 1 0 3 11 "def:first")
                                        (run-site 1 1 1 3 11 "def:second")))))

;; The runs come in the page's order, and a run whose text is behind the one
;; before it would write a page that is not the source: the run stops (§4.3).
(check! "markup: runs out of order stop the run"
        (raises? (lambda ()
                   (markup-lines "#| Note [X] and Note [Y] |#"
                                 (list (make-markup-token
                                        1 1 "#| Note [X] and Note [Y] |#"
                                        (some cx:hl_comment)))
                                 (list (run-site 1 1 0 16 24 "def:second")
                                       (run-site 1 1 0 3 11 "def:first"))))))

;; Two runs that overlap lose the characters between them or repeat them, and
;; the page would not be the source: the run stops (§4.3).
(check! "markup: two runs that overlap stop the run"
        (raises? (lambda ()
                   (markup-lines "#| Note [X] and Note [Y] |#"
                                 (list (make-markup-token
                                        1 1 "#| Note [X] and Note [Y] |#"
                                        (some cx:hl_comment)))
                                 (list (run-site 1 1 0 3 11 "def:first")
                                       (run-site 1 1 0 8 15 "def:second"))))))

;; A run on a line of the token that is not there is a resolver bug too: a
;; comment of one line has one line to draw a run on (§4.3).
(check! "markup: a run on a line the token has not got stops the run"
        (raises? (lambda ()
                   (markup-lines "#| Note [X] |#"
                                 (list (make-markup-token 1 1 "#| Note [X] |#"
                                                          (some cx:hl_comment)))
                                 (list (run-site 1 1 1 3 11 "def:note"))))))

;; A page draws both shapes: a token whose site has a run, and a token whose
;; site has none, which is drawn whole as it was before a run existed.
(check-equal! "markup: a site with no run still draws its token whole"
              (list (list (list 'anchored "def" "def:note" "Note [X]")
                          (list 'plain " ")
                          (list 'anchored "def" "def:x" "a")))
              (lines-with-sites "Note [X] a"
                                (list (make-markup-token 1 1 "Note [X]"
                                                         (some cx:hl_comment))
                                      (plain-token 1 10 "a"))
                                (list (run-site 1 1 0 0 8 "def:note")
                                      (anchored-site 1 10 "def:x"))))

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

;; A run is measured in split-lines' first line, so a comment whose lines end
;; with a `\r` draws no `\r` and cuts nothing by a raw newline's index.
(check-equal! "markup: a run in a comment with CRLF line ends"
              (list (list (list 'marked "comment" "#| ")
                          (list 'anchored "def" "def:note" "Note [X]"))
                    (list (list 'marked "comment" "body |#")))
              (let ([text "#| Note [X]\r\nbody |#"])
                (lines-with-sites text
                                  (list (make-markup-token 1 1 text
                                                           (some cx:hl_comment)))
                                  (list (run-site 1 1 0 3 11 "def:note")))))

;; The first site at a position takes its token's text and the others take
;; none, so a run beside a plain site would be handed nothing and the plain
;; one's piece would hold the run's characters: the run stops (§5.3, D35).
(check! "markup: a run and a plain site at one position stop the run"
        (raises? (lambda ()
                   (markup-lines "ab"
                                 (list (plain-token 1 1 "ab"))
                                 (list (anchored-site 1 1 "def:x")
                                       (run-site 1 1 0 0 1 "def:y"))))))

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
