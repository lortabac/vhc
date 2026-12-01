;;; The pieces a Scheme file's page is drawn from: the source split per
;;; line, with a class on the comments, the strings, the literals, the
;;; keywords and the names, and a link on every name the resolver placed
;;; (spec §4.3, §4.4). A file the reader can't read gets the banner of D22
;;; and its plain lines (§3).
;;;
;;; A site meets its token by position, never by identity: the file is read
;;; here and resolved there, and no record of one read is compared with a
;;; record of the other (§5.1, G12).
(library (code-explorer scheme-markup)
  (export scheme-body scheme-linked-body scheme-info)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer scheme-read)
          (code-explorer page) (code-explorer link)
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
  ;; reverse, the line's own number, the name sites it has not reached yet
  ;; (in (line, col) order), and what a site's run is drawn as.
  (define-record-type markup
    (fields (mutable done) (mutable rest) (mutable col) (mutable open)
            (mutable number) (mutable sites) piece-of)
    (sealed #t))

  ;; Is token a at token b's position?
  (define (same-position? a b)
    (and (= (cs:token-line a) (cs:token-line b))
         (= (cs:token-col a) (cs:token-col b))))

  ;; Is token a strictly before token b?
  (define (before? a b)
    (or (< (cs:token-line a) (cs:token-line b))
        (and (= (cs:token-line a) (cs:token-line b))
             (< (cs:token-col a) (cs:token-col b)))))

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
          [(or (null? rest) (not (same-position? (cs:occurrence-token (car rest)) tok)))
           (cond
             [(and (pair? rest)
                   (before? (cs:occurrence-token (car rest)) tok))
              (error 'site-of "a site the markup passed: line "
                     (cs:token-line (cs:occurrence-token (car rest))) " column "
                     (cs:token-col (cs:occurrence-token (car rest))))]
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

  ;; Adds one piece per site and moves the cursor past the token. The first
  ;; site's piece holds the token's text; any other holds none, an anchor whose
  ;; name is written nowhere but here — a record's constructor and predicate
  ;; sit on the record's own name, and its default accessors on their field
  ;; (§5.3, D35). A link or an anchor holds one text, so the extra ones get a
  ;; copy of the token with no text.
  (define (add-token-pieces! m sites tok text)
    (let loop ([rest sites] [tok tok])
      (when (pair? rest)
        (markup-open-set! m (cons ((markup-piece-of m)
                                   (cs:occurrence-role (car rest))
                                   tok)
                                  (markup-open m)))
        (loop (cdr rest) (cs:token-with-text tok ""))))
    (markup-col-set! m (+ (markup-col m) (string-length text))))

  ;; Marks one token: the plain source up to it, then the piece its sites
  ;; make, or the piece its own kind makes. A token that meets no site is
  ;; what T02 drew: a comment, a string, a literal, or plain source.
  (define (mark-token! m tok)
    (advance! m (cs:token-line tok))
    (let ([line (car (markup-rest m))]
          [from (markup-col m)]
          [to (- (cs:token-col tok) 1)])
      (when (< from to)
        (add-plain! m (substring line from to)))
      (let* ([sites (site-of! m tok)]
             [text (cs:token-text tok)])
        (cond
          [(null? sites) (mark-segments! m (marked-kind tok) text)]
          [(null? (cdr (split-lines text)))
           (add-token-pieces! m sites tok text)]
          [else
           ;; A link or an anchor holds one text, and a token that crosses
           ;; lines is drawn one piece per line: the two can't both hold.
           ;; No name site crosses lines — a comment, a string, a char and
           ;; a verbatim symbol are no name — so this is a resolver bug,
           ;; and it stops here rather than drawing the name plain with no
           ;; link and no word (spec §4.4, D32).
           (error 'mark-token! "a site on a token that crosses lines: line "
                  (cs:token-line tok) " column " (cs:token-col tok))]))))

  ;; The lines of text as pieces: one piece list per line, in order.
  ;; The tokens go left to right and none starts behind the cursor: a
  ;; token's text is cut by split-lines, the same rule the page uses for
  ;; lines, so a token covering a line end leaves the cursor on that
  ;; line's end and the next token on a line at or after it. A token
  ;; behind the cursor would make advance! do nothing and mark-token! cut
  ;; the wrong line, and split-lines is what keeps that from happening.
  (define (markup-lines text tokens sites piece-of)
    (let ([m (make-markup '() (split-lines text) 0 '() 1 sites piece-of)])
      (for-each (lambda (tok) (mark-token! m tok)) tokens)
      (unless (null? (markup-sites m))
        (error 'markup-lines "sites no token met: " (length (markup-sites m))))
      (finish! m)
      (reverse (markup-done m))))

  ;;; The body of a Scheme page

  ;; The piece a token is when it meets no site: a mark for its kind.
  (define (plain-piece role tok)
    (make-piece (marked-kind tok) (cs:token-text tok)))

  ;; The body of one Scheme text: its lines as pieces, or the banner and
  ;; the plain lines of a file the reader gave up on. A `.scm` gets this
  ;; body and no site at all, so its page carries no link and no anchor
  ;; (§3, G10).
  (define (scheme-body text result)
    (match result
      [(cs:read_ok tokens _) (cx:make-code_body (markup-lines text tokens '() plain-piece))]
      [(cs:read_failed err)
       (cx:make-broken_body (banner err) (split-lines text))]))

  ;;; The body of a linked Scheme page, and what its header says

  ;; The parts of a library name, one space between them: `(vhc backend
  ;; lower)` for `(vhc backend lower)`.
  (define (library->string library)
    (call-with-string-output-port
     (lambda (port)
       (put-string port "(")
       (let loop ([parts (cs:library_name-parts library)] [first? #t])
         (unless (null? parts)
           (unless first? (put-string port " "))
           (put-string port (car parts))
           (loop (cdr parts) #f)))
       (put-string port ")"))))

  ;; Is library the file's own library? Its name in the header is plain
  ;; text: a link to the page reading it leads nowhere, and the header
  ;; already says which file this is (D32).
  (define (own-library? library own)
    (and own (equal? (cs:library_name-parts library) (cs:library_name-parts own))))

  ;; The piece a local binding is and the piece a use of it is: both a link
  ;; to the line the binder is on (spec §4.4).
  (define (local-piece binding text)
    (let ([line (cs:token-line (cs:binding-token binding))])
      (cx:make-linked cx:hl_local (string-append "#L" (number->string line))
                      (string-append "local: bound at line " (number->string line))
                      text)))

  ;; The piece a library name in an import spec is: a link to the library's
  ;; page, unless the index has no file for it (§4.7).
  (define (library-ref-piece library path depth own text)
    (cond
      [(not path) (cx:make-plain text)]
      [(own-library? library own) (cx:make-plain text)]
      [else
       (cx:make-linked cx:hl_use
                       (string-append (up-prefix depth) (page-name path))
                       (string-append "library " (library->string library))
                       text)]))

  ;; The piece a name site is: the run the page writes for it, and what its
  ;; tooltip says (spec §4.4, §4.6). A top-level definition's anchor is in
  ;; this page, a binder's is its line, and an imported name's is the other
  ;; page, reached the way the frame reaches anything outside this one.
  (define (role-piece role tok depth facts)
    (let ([text (cs:token-text tok)]
          [own (cs:page_facts-library facts)])
      (match role
        [(cs:keyword) (cx:make-marked cx:hl_keyword text)]
        [(cs:unresolved) (cx:make-marked cx:hl_unresolved text)]
        [(cs:external library) (cx:make-plain text)]
        [(cs:top def)
         (cx:make-linked cx:hl_use (string-append "#" (cs:definition-anchor def))
                         "top-level: defined in this file" text)]
        [(cs:local binding) (local-piece binding text)]
        [(cs:binder binding) (local-piece binding text)]
        [(cs:definition_name def)
         (cx:make-anchored cx:hl_def (cs:definition-anchor def) text)]
        [(cs:imported library path anchor)
         (cx:make-linked cx:hl_use
                         (string-append (up-prefix depth) (page-name path)
                                        "#" anchor)
                         (string-append (library->string library) " " path)
                         text)]
        [(cs:library_ref library path)
         (library-ref-piece library path depth own text)])))

  ;; The body of a Scheme page with its names linked and its definitions
  ;; anchored (spec §4.4): the same pieces T02 drew, plus a site per name.
  ;; text and result are one read of the file (§5.1); depth is where the
  ;; page stands in the output tree; facts is what the resolver made of it.
  (define (scheme-linked-body text result depth facts)
    (match result
      [(cs:read_ok tokens _)
       (cx:make-code_body
        (markup-lines text tokens
                      (cs:resolved-occurrences (cs:page_facts-resolved facts))
                      (lambda (role tok) (role-piece role tok depth facts))))]
      [(cs:read_failed err)
       (cx:make-broken_body (banner err) (split-lines text))]))

  ;; What the page's header and outline say (spec §4.6): the library name,
  ;; and every top-level definition in file order, exported ones marked.
  ;; The export list's own names come first in the definitions, and a header
  ;; is before the body it heads, so the list is already in file order.
  (define (scheme-info facts)
    (let* ([resolved (cs:page_facts-resolved facts)]
           [exports (cs:page_facts-exports facts)]
           [library (cs:page_facts-library facts)])
      (cx:make-page_info
       (if library (some (library->string library)) none)
       (map (lambda (def) (outline-entry def exports))
            (cs:resolved-definitions resolved)))))

  ;; One line of the outline: the definition's name, its line, whether the
  ;; header exports it, and whether it is a name the export list holds and
  ;; the file does not define — an export, which the page titles as one and
  ;; not as a definition it cannot see (§4.6, D32).
  (define (outline-entry def exports)
    (let* ([token (cs:definition-token def)]
           [name (cs:definition-name def)])
      (cx:make-outline_entry name (cs:token-line token)
                             (some? (memp (lambda (export) (string=? export name))
                                          exports))
                             (match (cs:definition-kind def)
                               [(cs:def_export) #t]
                               [else #f])))))
