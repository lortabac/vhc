;;; The engine that draws one file's page: the source split per line, its
;;; tokens as pieces, and its name sites where they stand (spec §3). A
;;; language brings what a token's class is and what a name's piece is; the
;;; line cursor, the multi-line rule and the site cursor are the shared half
;;; (§10). A site stands for its token's whole text, or for one run of it —
;;; see Note [A Note is a declaration and no definition] in (ychr ground-types
;;; cx_scheme).
;;;
;;; A site meets its token by position, never by identity: the language's
;;; reader and its resolver hand this library two lists, and no record of one
;;; read is compared with a record of the other (§5.1, G12).
(library (code-explorer markup)
  (export
    ;; The lines of a page, and its banner
    markup-lines banner-line
    ;; What a language hands over
    make-markup-token make-markup-site make-markup-run
    ;; A piece: the tests draw with it
    make-piece)
  (import (chezscheme) (vhc std) (code-explorer text)
          (prefix (ychr ground-types cx_page) cx:))

  #| Note [A token crosses lines]

  A token's text may hold newlines (see Note [A token spans its whole
  text] in (code-explorer scheme-read)): a block comment, a string and a
  char literal can each run over several lines. The page draws it on
  every one of them, from the one text, so a line's pieces always add up
  to the source line and a copy of the page takes the source as it is.

  A line with no token on it is a piece list of its own: empty when the
  line is empty, one plain piece for its trailing spaces otherwise.
  |#

  #| Note [The language hands over values]

  One engine serves the languages, and it is typed in one library. A token
  of one language's reader and a token of another's are two types, and the
  checker gives a define-record-type one non-generalized type variable per
  field (VHC docs/spec.md D71, D142): a record here that held one
  language's own token, or a function from it, would end the library with a
  field type nothing here could solve, and it would fix the engine to that
  language anyway. A chr_type parameterised by the token is the alternative
  this did not take: a chr_type's fields are data, and half of what the
  engine asks of a token is a function of it (its line, the piece a site
  draws), which a schema cannot spell — and it would still have to name one
  language's token, of which each reader has its own.

  So the language converts instead, once per file: its tokens to
  markup-tokens, its sites to markup-sites. What a token's class is, the
  conversion works out where the token is converted; what a site's piece
  is, it works out where the site is made. The two records below hold
  what both pages agree on — a position in the file, and the pieces a
  page writes — and nothing of either language.
  |#

  ;;; What a language hands over

  ;; One token as the engine draws it: where it starts, its spelling, and
  ;; the class the language gives it, none for a token the page leaves
  ;; plain.
  (define-record-type markup-token
    (fields line col text mark)
    (sealed #t))

  ;; One name site the engine has not reached yet: the position it is at, the
  ;; run of its token's text it stands for — from its start to its end, and
  ;; (0, none) for the token's whole text — and the piece it draws, which
  ;; takes the text the run holds (see add-site-pieces!).
  (define-record-type site
    (fields line col from end piece-of)
    (sealed #t))

  ;; The site at a token's own position, drawing the token's whole text: what
  ;; every page but the Notes' draws, and what a token of several lines is
  ;; drawn by, one piece per line.
  (define (make-markup-site line col piece-of)
    (make-site line col 0 none piece-of))

  ;; The site at a token's own position, drawing the run of its text from from
  ;; to to, both zero-based characters within that text (§4.3, §7). The run
  ;; lies within the token's first line (see mark-site!).
  (define (make-markup-run line col from to piece-of)
    (make-site line col from (some to) piece-of))

  ;;; The pieces and the banner

  ;; The piece of text, marked when mark says so.
  (define (make-piece mark text)
    (if mark (cx:make-marked mark text) (cx:make-plain text)))

  ;; The sentence a broken page shows (spec §3, D22, D33): the line where
  ;; the token the reader could not finish, or the bracket it could not
  ;; match, starts, and the phrase the language gives what it found there.
  ;; The column a reader also knows is not in the sentence.
  (define (banner-line line phrase)
    (string-append "Not highlighted: line " (number->string line) " " phrase
                   " The page is plain text (spec §3, D22)."))

  ;;; Marking the lines up

  ;; What one pass over the tokens has built (see Note [A token crosses
  ;; lines]): the finished lines in reverse, the source lines it has not
  ;; reached yet (the first of them is the one the cursor is on), where
  ;; the next plain run starts in that line, the pieces of that line in
  ;; reverse, the line's own number, and the name sites it has not reached
  ;; yet (in (line, col) order).
  (define-record-type markup
    (fields (mutable done) (mutable rest) (mutable col) (mutable open)
            (mutable number) (mutable sites))
    (sealed #t))

  ;; Is site at tok's position?
  (define (same-position? site tok)
    (and (= (site-line site) (markup-token-line tok))
         (= (site-col site) (markup-token-col tok))))

  ;; Is site strictly before tok?
  (define (before? site tok)
    (or (< (site-line site) (markup-token-line tok))
        (and (= (site-line site) (markup-token-line tok))
             (< (site-col site) (markup-token-col tok)))))

  ;; The sites at the token's own position, in order, the cursor moved past
  ;; them. The sites come in (line, col) order and each one is at the start of
  ;; a token of this read, so the cursor only moves forward. One token holds
  ;; one site, except a record's name: its constructor and predicate are
  ;; written nowhere else, so their sites share its position (§5.3, D35). A
  ;; site behind the token being marked would be marked nowhere and its name
  ;; would come out wrong: the run stops instead of writing a page that lies.
  (define (site-of! m tok)
    (let loop ([found '()])
      (let ([rest (markup-sites m)])
        (cond
          [(or (null? rest) (not (same-position? (car rest) tok)))
           (cond
             [(and (pair? rest) (before? (car rest) tok))
              (error 'site-of "a site the markup passed: line "
                     (site-line (car rest)) " column "
                     (site-col (car rest)))]
             [else (reverse found)])]
          [else
           (markup-sites-set! m (cdr rest))
           (loop (cons (car rest) found))]))))

  ;; Ends the line the cursor is on: its tail from the cursor is plain
  ;; source, and the line is done.
  (define (close-line! m)
    (let ([line (car (markup-rest m))]
          [col (markup-col m)])
      (unless (= col (string-length line))
        (markup-open-set! m (cons (cx:make-plain (substring line col
                                                             (string-length line)))
                                  (markup-open m))))
      (markup-done-set! m (cons (reverse (markup-open m)) (markup-done m)))
      (markup-rest-set! m (cdr (markup-rest m)))
      (markup-open-set! m '())
      (markup-col-set! m 0)
      (markup-number-set! m (+ (markup-number m) 1))))

  ;; Ends the line the cursor is on, and every line the tokens never
  ;; reached: a page shows the source in full (spec §3).
  (define (finish! m)
    (when (pair? (markup-rest m))
      (close-line! m)
      (finish! m)))

  ;; Moves the cursor down to the line numbered number, at its first
  ;; column, ending the lines it passes.
  (define (advance! m number)
    (when (and (< (markup-number m) number) (pair? (markup-rest m)))
      (close-line! m)
      (advance! m number)))

  ;; Adds text as one piece of class mark — none for plain source — and moves
  ;; the cursor past it.
  (define (add-text! m mark text)
    (unless (string=? text "")
      (markup-open-set! m (cons (make-piece mark text) (markup-open m)))
      (markup-col-set! m (+ (markup-col m) (string-length text)))))

  ;; Adds the lines of one token, a marked piece per line when it has a class,
  ;; and leaves the cursor at the end of the last of them. A line with nothing
  ;; in it (a blank line inside a block comment) is no piece, but its line is
  ;; still there and still counted. The lines are split-lines', the one rule for
  ;; where a line ends (see Note [A token crosses lines]), so no `\r` reaches a
  ;; piece and the last line is no empty string the caller has to guard.
  (define (mark-lines! m mark lines)
    (unless (null? lines)
      (let ([line (car lines)])
        (unless (string=? line "")
          (markup-open-set! m (cons (make-piece mark line) (markup-open m)))
          (markup-col-set! m (+ (markup-col m) (string-length line)))))
      (when (pair? (cdr lines))
        (close-line! m)
        (mark-lines! m mark (cdr lines)))))

  ;; Adds one piece per site and moves the cursor past text. The first site's
  ;; piece holds the text; any other holds none, an anchor whose name is
  ;; written nowhere but here — a record's constructor and predicate sit on the
  ;; record's own name, and its default accessors on their field (§5.3, D35).
  ;; A link or an anchor holds one text, so the extra ones are drawn with none.
  (define (add-site-pieces! m sites text)
    (let loop ([rest sites] [piece-text text])
      (when (pair? rest)
        (markup-open-set! m (cons ((site-piece-of (car rest)) piece-text)
                                  (markup-open m)))
        (loop (cdr rest) "")))
    (markup-col-set! m (+ (markup-col m) (string-length text))))

  ;; Marks one token: the plain source up to it, then the pieces its sites
  ;; make, or the piece its own class makes. A token that meets no site is what
  ;; T02 drew: a comment, a string, a literal, or plain source.
  (define (mark-token! m tok)
    (advance! m (markup-token-line tok))
    (let ([line (car (markup-rest m))]
          [from (markup-col m)]
          [to (- (markup-token-col tok) 1)])
      (when (< from to)
        (add-text! m none (substring line from to)))
      (let ([sites (site-of! m tok)])
        (if (null? sites)
            (mark-lines! m (markup-token-mark tok) (split-lines (markup-token-text tok)))
            (mark-site! m tok sites (markup-token-text tok))))))

  ;; Does one of the sites hold a run? Only the first site at a position is
  ;; drawn with its token's text, so a run on any other would be drawn with
  ;; none (see add-site-pieces!).
  (define (any-run? sites)
    (cond
      [(null? sites) #f]
      [(site-end (car sites)) #t]
      [else (any-run? (cdr sites))]))

  ;; Marks the text of the token tok as the sites at its position draw it. A
  ;; site with no run stands for the token whole, and the first of them holds
  ;; its text (§5.3, D35); a site with a run stands for the characters from its
  ;; start to its end, the token's own class written before that run and after
  ;; it, and the token's other lines coming after it one piece per line (§4.3,
  ;; §7). Every cut is one of split-lines' lines, so a `\r` before a `\n` is in
  ;; no piece and no piece is cut from an index into the raw text.
  (define (mark-site! m tok sites text)
    (let* ([lines (split-lines text)]
           ;; A token's text is never empty — a token is characters of the
           ;; source — but the cuts below read its first line, so the empty
           ;; text reads as no line instead of stopping the run in the reader.
           [first-line (if (null? lines) "" (car lines))]
           [run (car sites)]
           [end (site-end run)])
      ;; The first site at a position takes the text and the others take none:
      ;; a run on any but the first would be handed none, and an anchor with no
      ;; text is a name drawn nowhere. A resolver bug, and it stops here (§5.3,
      ;; D35).
      (when (any-run? (cdr sites))
        (error 'mark-site! "a run that is not the first site at its position: line "
               (markup-token-line tok) " column " (markup-token-col tok)))
      (cond
        [(not end)
         ;; A link and an anchor hold one text, and a token that crosses lines
         ;; is drawn one piece per line: the two can't both hold. No name site
         ;; crosses lines — a comment, a string, a char and a verbatim symbol
         ;; are no name — so this is a resolver bug, and it stops here rather
         ;; than drawing the name plain with no link and no word (§4.4, D32).
         (if (null? (cdr lines))
             (add-site-pieces! m sites text)
             (error 'mark-site! "a site on a token that crosses lines: line "
                    (markup-token-line tok) " column " (markup-token-col tok)))]
        [else
         (when (> end (string-length first-line))
           (error 'mark-site! "a run past the first line of a token: line "
                  (markup-token-line tok) " column " (markup-token-col tok)))
         (let ([from (site-from run)])
           (add-text! m (markup-token-mark tok) (substring first-line 0 from))
           (add-site-pieces! m sites (substring first-line from end))
           (add-text! m (markup-token-mark tok)
                      (substring first-line end (string-length first-line))))
         (when (pair? (cdr lines))
           (close-line! m))
         (mark-lines! m (markup-token-mark tok) (cdr lines))])))

  ;; The lines of text as pieces: one piece list per line, in order.
  ;; The tokens go left to right and none starts behind the cursor: a
  ;; token's text is cut by split-lines, the same rule the page uses for
  ;; lines, so a token covering a line end leaves the cursor on that
  ;; line's end and the next token on a line at or after it. A token
  ;; behind the cursor would make advance! do nothing and mark-token! cut
  ;; the wrong line, and split-lines is what keeps that from happening.
  (define (markup-lines text tokens sites)
    (let ([m (make-markup '() (split-lines text) 0 '() 1 sites)])
      (for-each (lambda (tok) (mark-token! m tok)) tokens)
      (unless (null? (markup-sites m))
        (error 'markup-lines "sites no token met: " (length (markup-sites m))))
      (finish! m)
      (reverse (markup-done m)))))
