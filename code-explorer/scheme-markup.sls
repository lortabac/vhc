;;; The pieces a Scheme file's page is drawn from: the source split per
;;; line, with a class on the comments, the strings and the literals
;;; (spec §4.3). A file the reader can't read gets the banner of D22 and
;;; its plain lines (§3).
;;;
;;; Only those three classes exist yet: the keyword class and the name at
;;; a definition come with T05's resolver, and the links are T05's page
;;; glue (spec §4.3).
(library (code-explorer scheme-markup)
  (export scheme-body)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer scheme-read)
          (prefix (ychr ground-types cx_page) cx:)
          (prefix (ychr ground-types cx_scheme) cs:))

  #| Note [A token crosses lines]

  A token's text may hold newlines (see Note [A token spans its whole
  text] in (code-explorer scheme-read)): a block comment, a string and a
  char literal can each run over several lines. The page draws it on
  every one of them, from the one text, so a line's pieces always add up
  to the source line and a copy of the page takes the source as it is.

  A line with no token on it is a piece list of its own: empty when the
  line is empty, one plain piece for its trailing spaces otherwise.
  |#

  ;;; The banner

  ;; The sentence a broken page shows (spec §3, D22, D33): the line where
  ;; the token the reader could not finish, or the bracket it could not
  ;; match, starts, and what it found there. The column it also knows is
  ;; not in the sentence, and the sentence says the page is plain text.
  (define (banner err)
    (let ([line (cs:read_error-line err)])
      (string-append
       "Not highlighted: line " (number->string line) " "
       (match (cs:read_error-reason err)
         [(cs:unterminated_string) "opens a string that never ends."]
         [(cs:unterminated_block_comment)
          "opens a #| comment that never ends."]
         [(cs:unterminated_symbol) "opens a |…| symbol that never ends."]
         [(cs:unclosed_bracket) "opens a bracket that never closes."]
         [(cs:unexpected_close) "closes a bracket that was never opened."])
       " The page is plain text (spec §3, D22).")))

  ;;; The classes

  ;; Is text one of the five marks T01 files under other literals: #' #`
  ;; #, #,@ and #;? A page leaves them plain: none of them is a value, so
  ;; none of them is a literal (D33).
  (define (mark-literal? text)
    (or (string=? text "#'") (string=? text "#`") (string=? text "#,")
        (string=? text "#,@") (string=? text "#;")))

  ;; The class of a token, or none for a token a page leaves plain (spec
  ;; §4.3, D33). A char literal is a literal: §4.3 names no char, so a
  ;; char takes the literal class. An other literal is one unless it is
  ;; one of the five marks above: #t, #!eof, #<void> and #%foo are
  ;; literals. The rest of §4.3's classes are the resolver's work.
  (define (marked-kind tok)
    (match (cs:token-kind tok)
      [(cs:line_comment) (some cx:hl_comment)]
      [(cs:block_comment) (some cx:hl_comment)]
      [(cs:string_lit) (some cx:hl_string)]
      [(cs:char_lit) (some cx:hl_literal)]
      [(cs:number_lit) (some cx:hl_literal)]
      [(cs:other_lit)
       (if (mark-literal? (cs:token-text tok)) none (some cx:hl_literal))]
      [(cs:open_bracket) none]
      [(cs:close_bracket) none]
      [(cs:identifier) none]
      [(cs:dot) none]
      [(cs:quote_mark) none]
      [(cs:quasiquote_mark) none]
      [(cs:unquote_mark) none]
      [(cs:unquote_splice_mark) none]))

  ;; The piece of text, marked when mark says so.
  (define (make-piece mark text)
    (if mark (cx:make-marked mark text) (cx:make-plain text)))

  ;;; Marking the lines up

  ;; What one pass over the tokens has built (see Note [A token crosses
  ;; lines]): the finished lines in reverse, the source lines it has not
  ;; reached yet (the first of them is the one the cursor is on), where
  ;; the next plain run starts in that line, the pieces of that line in
  ;; reverse, and the line's own number.
  (define-record-type markup
    (fields (mutable done) (mutable rest) (mutable col) (mutable open)
            (mutable number))
    (sealed #t))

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

  ;; Adds text as one plain piece and moves the cursor past it.
  (define (add-plain! m text)
    (unless (string=? text "")
      (markup-open-set! m (cons (cx:make-plain text) (markup-open m)))
      (markup-col-set! m (+ (markup-col m) (string-length text)))))

  ;; Adds the text of one token, a marked piece per line when it has an
  ;; class, and leaves the cursor at its end. A segment with nothing in it
  ;; (a blank line inside a block comment) is no piece, but its line is
  ;; still there and still counted.
  (define (mark-segments! m mark text)
    (let loop ([segments (split-lines text)])
      (let ([segment (car segments)])
        (unless (string=? segment "")
          (markup-open-set! m (cons (make-piece mark segment) (markup-open m)))
          (markup-col-set! m (+ (markup-col m) (string-length segment))))
        (when (pair? (cdr segments))
          (close-line! m)
          (loop (cdr segments))))))

  ;; Marks one token: the plain source up to it, then its own text.
  (define (mark-token! m tok)
    (advance! m (cs:token-line tok))
    (let ([line (car (markup-rest m))]
          [from (markup-col m)]
          [to (- (cs:token-col tok) 1)])
      (when (< from to)
        (add-plain! m (substring line from to)))
      (mark-segments! m (marked-kind tok) (cs:token-text tok))))

  ;; The lines of text as pieces: one piece list per line, in order.
  ;; The tokens go left to right and none starts behind the cursor: a
  ;; token's text is cut by split-lines, the same rule the page uses for
  ;; lines, so a token covering a line end leaves the cursor on that
  ;; line's end and the next token on a line at or after it. A token
  ;; behind the cursor would make advance! do nothing and mark-token! cut
  ;; the wrong line, and split-lines is what keeps that from happening.
  (define (markup-lines text tokens)
    (let ([m (make-markup '() (split-lines text) 0 '() 1)])
      (for-each (lambda (tok) (mark-token! m tok)) tokens)
      (finish! m)
      (reverse (markup-done m))))

  ;;; The body of a Scheme page

  ;; The body of one Scheme text: its lines as pieces, or the banner and
  ;; the plain lines of a file the reader gave up on.
  (define (scheme-body text result)
    (match result
      [(cs:read_ok tokens _) (cx:make-code_body (markup-lines text tokens))]
      [(cs:read_failed err)
       (cx:make-broken_body (banner err) (split-lines text))])))
