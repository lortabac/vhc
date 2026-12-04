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
  ;; run of its token's text it stands for — the line of that text it is on, its
  ;; start and its end in that line, and (0, 0, none) for the token's whole text
  ;; — and the piece it draws, which takes the text the run holds (see
  ;; mark-site!).
  (define-record-type site
    (fields line col run-line from end piece-of)
    (sealed #t))

  ;; The site at a token's own position, drawing the token's whole text: what
  ;; every page but the Notes' draws, and what a token of several lines is
  ;; drawn by, one piece per line.
  (define (make-markup-site line col piece-of)
    (make-site line col 0 0 none piece-of))

  ;; The site at a token's own position, drawing the run of its text on line
  ;; run-line of that text, from from to to, all three zero-based (§4.3, §7).
  ;; Several sites at one position are several runs, drawn in order (see
  ;; mark-runs!).
  (define (make-markup-run line col run-line from to piece-of)
    (make-site line col run-line from (some to) piece-of))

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

  ;; Adds one line of a token as one piece of class mark, and moves the cursor
  ;; past it. A line with nothing in it (a blank line inside a block comment) is
  ;; no piece, but its line is still there and still counted.
  (define (mark-whole-line! m mark line)
    (unless (string=? line "")
      (markup-open-set! m (cons (make-piece mark line) (markup-open m)))
      (markup-col-set! m (+ (markup-col m) (string-length line)))))

  ;; Adds the lines of one token, a marked piece per line when it has a class,
  ;; and leaves the cursor at the end of the last of them. The lines are
  ;; split-lines', the one rule for where a line ends (see Note [A token crosses
  ;; lines]), so no `\r` reaches a piece and the last line is no empty string
  ;; the caller has to guard.
  (define (mark-lines! m mark lines)
    (unless (null? lines)
      (mark-whole-line! m mark (car lines))
      (when (pair? (cdr lines))
        (close-line! m)
        (mark-lines! m mark (cdr lines)))))

  ;; Adds one site's piece, holding text, and moves the cursor past it.
  (define (add-site-piece! m site text)
    (markup-open-set! m (cons ((site-piece-of site) text) (markup-open m)))
    (markup-col-set! m (+ (markup-col m) (string-length text))))

  ;; Adds one piece per site and moves the cursor past text. The first site's
  ;; piece holds the text; any other holds none, an anchor whose name is
  ;; written nowhere but here — a record's constructor and predicate sit on the
  ;; record's own name, and its default accessors on their field (§5.3, D35).
  ;; A link or an anchor holds one text, so the extra ones are drawn with none.
  (define (add-site-pieces! m sites text)
    (let loop ([rest sites] [piece-text text])
      (when (pair? rest)
        (add-site-piece! m (car rest) piece-text)
        (loop (cdr rest) ""))))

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

  ;; The end of the run a site draws. A site with no run where the others have
  ;; one is the mixed case: the first site at a position takes its token's text
  ;; and the others take none, so a run beside a plain site would lose the text
  ;; its piece stands for, and the run stops here (§5.3, D35).
  (define (run-end tok site)
    (let ([end (site-end site)])
      (cond
        [end end]
        [else
         (error 'mark-site! "a run and a plain site at one position: line "
                (markup-token-line tok) " column " (markup-token-col tok))])))

  ;; Adds one line of the token as the runs on it draw it: each site's piece
  ;; takes its own run's text, and the token's own class is written before the
  ;; first run, between two runs, and after the last one (§4.3, §7).
  (define (mark-line-runs! m tok line sites)
    (let loop ([rest sites] [col 0])
      (cond
        [(null? rest) (add-text! m (markup-token-mark tok)
                                 (substring line col (string-length line)))]
        [else
         (let* ([site (car rest)]
                [from (site-from site)]
                [end (run-end tok site)])
           (add-text! m (markup-token-mark tok) (substring line col from))
           (add-site-piece! m site (substring line from end))
           (loop (cdr rest) end))])))

  ;; The sites on line number of the token, and the sites after them: a run's
  ;; line is inside the token's text and the sites come in drawing order.
  (define (sites-on-line sites number)
    (let loop ([rest sites] [here '()])
      (cond
        [(null? rest) (values (reverse here) '())]
        [(< number (site-run-line (car rest))) (values (reverse here) rest)]
        [else (loop (cdr rest) (cons (car rest) here))])))

  ;; Checks the runs at one position before any is drawn: each lies within its
  ;; own line of the token, and they come in the page's order — by line, then by
  ;; start — and overlap nowhere. A page whose text is not the source is what a
  ;; resolver bug would write, and the run stops here instead (§4.3, §7).
  (define (check-runs! tok sites lines)
    (let loop ([rest sites] [line-number -1] [col -1])
      (unless (null? rest)
        (let* ([site (car rest)]
               [number (site-run-line site)]
               [from (site-from site)])
          (when (or (< number line-number)
                    (and (= number line-number) (< from col)))
            (error 'mark-site! "runs out of order or overlapping: line "
                   (markup-token-line tok) " column " (markup-token-col tok)))
          (when (or (< number 0) (>= number (length lines)))
            (error 'mark-site! "a run on a line the token has not got: line "
                   (markup-token-line tok) " column " (markup-token-col tok)))
          (let ([end (run-end tok site)])
            (when (> end (string-length (list-ref lines number)))
              (error 'mark-site! "a run past the end of its line: line "
                     (markup-token-line tok) " column " (markup-token-col tok)))
            (loop (cdr rest) number end))))))

  ;; Adds the token's text as the runs at its position draw it (§4.3, §7): every
  ;; line of the token in order, each drawn as the runs on it or whole when it
  ;; holds none, and every line but the last closed. The runs come in the page's
  ;; order and no two overlap, which check-runs! settles before a piece is
  ;; written.
  (define (mark-runs! m tok sites lines)
    (check-runs! tok sites lines)
    (let loop ([number 0] [rest lines] [rest-sites sites])
      (unless (null? rest)
        (let-values ([(on-line after) (sites-on-line rest-sites number)])
          (if (null? on-line)
              (mark-whole-line! m (markup-token-mark tok) (car rest))
              (mark-line-runs! m tok (car rest) on-line))
          (when (pair? (cdr rest))
            (close-line! m))
          (loop (+ number 1) (cdr rest) after)))))

  ;; Marks the text of the token tok as the sites at its position draw it. With
  ;; no run among them, a site stands for the token whole and the first of them
  ;; holds its text (§5.3, D35); with runs, each site's piece takes its own run's
  ;; text and the token's class is written around them (§4.3, §7); with one run
  ;; and one plain site, the run stops (see run-end). Every cut is one of
  ;; split-lines' lines, so a `\r` before a `\n` is in no piece and no piece is
  ;; cut from an index into the raw text. A token's text is never empty — a token
  ;; is characters of the source — so its lines always hold one.
  (define (mark-site! m tok sites text)
    (let ([lines (split-lines text)])
      (cond
        [(not (any-run? sites))
         ;; A link and an anchor hold one text, and a token that crosses lines
         ;; is drawn one piece per line: the two can't both hold. No name site
         ;; crosses lines — a comment, a string, a char and a verbatim symbol
         ;; are no name — so this is a resolver bug, and it stops here rather
         ;; than drawing the name plain with no link and no word (§4.4, D32).
         (if (null? (cdr lines))
             (add-site-pieces! m sites text)
             (error 'mark-site! "a site on a token that crosses lines: line "
                    (markup-token-line tok) " column " (markup-token-col tok)))]
        [else (mark-runs! m tok sites lines)])))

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
