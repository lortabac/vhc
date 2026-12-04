;;; The YCHR reader: the tokens of a `.chr` file with their positions, and
;;; its sentences (spec §6.1). Two passes, the Scheme reader's two: the
;;; scanner, which knows nothing of brackets, and the sentence builder,
;;; which does.
;;;
;;; It keeps every token and every comment. A page draws the source from
;;; the tokens (§4.3), and a `%` comment is a token the page shows as it
;;; is, with its `%`, so the page's bytes add up to the source line (§7
;;; quotes one later). It never raises and never loops: a character it does
;;; not know is an operator of its own, so an odd byte cannot blank a page
;;; (D22) and a bad file fails with its path in the failure, not with a
;;; hang.
;;;
;;; Errors are data (§6.1, G8, D22): read-chr gives a read_failed where a
;;; page puts the banner, and nothing in this file raises.
(library (code-explorer chr-read)
  (export read-chr atom-name)
  (import (chezscheme) (vhc std) (vhc match)
          (prefix (ychr ground-types cx_chr) cr:))

  #| Note [The sign of a number]

  §6.1 says a `-` right before a number makes it negative, and that is a
  parser rule: YCHR's own numberP takes the sign where a term may start,
  so it reads `X-3` as an operator and a number and `S is -1` as a
  negative literal. A tokenizer has no terms, only what came before: so a
  `-` takes the digits after it when the previous token is none (the start
  of the file), an operator, a `,`, a `|`, a `;`, an open bracket or a
  clause end. That agrees with YCHR's reading except after a word operator,
  which is an atom here (the paragraph below, and §6.1 has no keyword
  kind): `-3` at the start of a file is the number §6.1 promises.
  A comment changes nothing: it is no token of a parser's, so it leaves
  the previous token as it was, and a `-3` after a comment at the start of
  a file is still one number.
  A word operator is a token kind YCHR's own reading needs and §6.1 has
  none of: `is`, `when`, `fun` and `end` are atoms here, so `S is -1` is
  an operator and a number rather than the negative number YCHR reads. No
  §6.2 or §6.4 parser reads a number, and the page draws the same bytes.

  The one cost is the `prev` argument this file threads through the scan,
  and the one place a decision could move: `-3` after an atom is an
  operator and a number, which is how YCHR reads `X-3` too.
  |#

  #| Note [A leaf is an item]

  Items are flat: a leaf token, or one bracket pair with its items. There
  is no expression tree, because there is nothing for one to mean. Nothing
  inside a rule body or an equation resolves below the level of a
  constraint application (§6.3, G2), every parser of §6.2 and §6.4 walks
  one sentence in order and descends into a group where a declaration puts
  one, and YCHR's fixity table (its `builtinOps`) would be needed to build
  a tree that nothing would read.
  So `fun(T) -> R end` is an atom-and-group run that a declaration parser
  ends at the atom `end`, and `(fun(T) -> R)` is the same run inside one
  group: the two spellings §6.2 gives a function type, without a rule of
  their own.
  |#

  #| Note [An unknown character is an operator]

  A character that starts no token — a `{`, a `$`, a `→` outside a
  comment — becomes a one-character operator token, at its own position.
  The alternatives are worse: a raise stops the whole page, and YCHR would
  be right to reject the file, but the explorer draws files it cannot
  check (D3) and a page must never be blank because of one odd byte (D22).
  A skip is no better: a token that vanished would break the invariant
  that every token is one leaf, which is what a renderer walks.
  A loop is the worst of them: it would hang the test run instead of
  naming the file it could not read.
  |#

  ;;; Characters

  ;; A character that ends a name: everything that is not one of the
  ;; letters, digits and `_` a YCHR name is made of. YCHR takes Parsec's
  ;; alphanumeric, so a letter outside ASCII counts as one; every such
  ;; letter in the repo today is in a comment. So `.`, `,`, `(`, `'` and a
  ;; space all end an atom, and a scan of a name never asks the token table
  ;; where it stops.
  (define (delimiter? ch)
    (not (or (char-alphabetic? ch) (char-numeric? ch) (char=? ch #\_))))

  ;; The kind of the bracket ch, or none when ch is no bracket. Any close
  ;; matches the innermost open: `[a, b]` and `f(a)` are both groups, and
  ;; the corpus mixes the two in one sentence.
  (define (bracket-kind ch)
    (case ch
      [(#\( #\[) (some cr:open_bracket)]
      [(#\) #\]) (some cr:close_bracket)]
      [else none]))

  ;; Is ch one of the characters an operator is made of (spec §6.1)? `,`,
  ;; `|` and `;` are not among them: they are tokens of their own.
  (define (operator-char? ch)
    (case ch
      [(#\\ #\: #\= #\< #\> #\+ #\- #\* #\/ #\# #\@ #\^ #\~ #\! #\& #\?)
       #t]
      [else #f]))

  ;;; Scanners
  ;; Each takes the text it scans and the index it starts at, and gives the
  ;; index one past the token. scan-string and scan-quoted-atom give a
  ;; second value, whether they found the end, because they can run into
  ;; it.

  ;; The end of the `%` comment at start: the end of its line, so neither
  ;; the newline nor the `\r` of a CRLF line end is in it. Both are
  ;; whitespace and no text, and (code-explorer text)'s split-lines drops
  ;; that `\r`: a comment that kept it would be one character longer than
  ;; the line a page draws it on. A `\r` anywhere else is an ordinary
  ;; character, as it is in split-lines.
  (define (scan-line-comment text start len)
    (let loop ([j start])
      (cond
        [(>= j len) len]
        [(char=? (string-ref text j) #\newline) j]
        [(and (char=? (string-ref text j) #\return)
              (< (+ j 1) len)
              (char=? (string-ref text (+ j 1)) #\newline))
         j]
        [else (loop (+ j 1))])))

  ;; The end of the string at start, or (values len #f) when it never
  ;; closes. A backslash takes the character after it, so \" and \\ do not
  ;; end the string; a newline inside is an ordinary character, since
  ;; YCHR's string syntax takes one (D22: the token is one, and its text
  ;; holds the newline).
  (define (scan-string text start len)
    (let loop ([j (+ start 1)])
      (cond
        [(>= j len) (values len #f)]
        [(char=? (string-ref text j) #\\) (loop (+ j 2))]
        [(char=? (string-ref text j) #\") (values (+ j 1) #t)]
        [else (loop (+ j 1))])))

  ;; The end of the quoted atom at start, or (values len #f) when it never
  ;; closes. An atom has an escape of its own: `''` is one quote, so a
  ;; quote with another after it continues the atom instead of closing it
  ;; (YCHR's quotedAtomP takes both `''` and `\'`). The backslash escapes
  ;; are the string's.
  (define (scan-quoted-atom text start len)
    (let loop ([j (+ start 1)])
      (cond
        [(>= j len) (values len #f)]
        [(char=? (string-ref text j) #\\)
         (if (< (+ j 1) len) (loop (+ j 2)) (values len #f))]
        [(char=? (string-ref text j) #\')
         (if (and (< (+ j 1) len) (char=? (string-ref text (+ j 1)) #\'))
             (loop (+ j 2))
             (values (+ j 1) #t))]
        [else (loop (+ j 1))])))

  ;; The end of the run of digits at j.
  (define (scan-digits text j len)
    (let loop ([k j])
      (cond
        [(>= k len) len]
        [(char-numeric? (string-ref text k)) (loop (+ k 1))]
        [else k])))

  ;; The end of the number at start: digits, or digits.digits, with the
  ;; `-` in front when the caller has decided the sign is the number's
  ;; (Note [The sign of a number]). A `.` with no digit after it is no part
  ;; of a number, so `1.` is the number 1 and a clause end, and `1.5.6` is
  ;; the number 1.5, a clause end, and the number 6.
  (define (scan-number text start len)
    (let* ([signed? (char=? (string-ref text start) #\-)]
           [whole-end (scan-digits text (if signed? (+ start 1) start) len)])
      (if (and (< whole-end len)
               (char=? (string-ref text whole-end) #\.)
               (< (+ whole-end 1) len)
               (char-numeric? (string-ref text (+ whole-end 1))))
          (scan-digits text (+ whole-end 1) len)
          whole-end)))

  ;; The end of the run of operator characters at j.
  (define (scan-operator text j len)
    (let loop ([k j])
      (cond
        [(>= k len) len]
        [(operator-char? (string-ref text k)) (loop (+ k 1))]
        [else k])))

  ;; The end of the run of name characters at start. An atom and a
  ;; variable are one run; the character that starts it says which they
  ;; are.
  (define (scan-name text start len)
    (let loop ([k start])
      (cond
        [(>= k len) len]
        [(delimiter? (string-ref text k)) k]
        [else (loop (+ k 1))])))

  ;; Is a `-` here the sign of a number rather than an operator (Note [The
  ;; sign of a number])? It is, when the last token before it is no token
  ;; of a parser's, and when a digit follows.
  (define (sign? text i len prev)
    (and (char=? (string-ref text i) #\-)
         (term-start? prev)
         (< (+ i 1) len)
         (char-numeric? (string-ref text (+ i 1)))))

  ;; Does a term start after the previous token kind prev (an opt: none at
  ;; the start of the file)?
  (define (term-start? prev)
    (if prev
        (or (cr:operator? prev) (cr:comma? prev) (cr:bar? prev)
            (cr:semicolon? prev) (cr:open_bracket? prev) (cr:clause_end? prev))
        #t))

  ;;; Tokens

  ;; The line and column that come after the slice text[start, end). A
  ;; newline ends its line, so the character after it is at column 1; every
  ;; other character is one column, a `\r` and a `→` included: columns
  ;; count characters, not bytes, because a column is what a page draws.
  (define (advance text start end line col)
    (let loop ([i start] [line line] [col col])
      (cond
        [(>= i end) (values line col)]
        [(char=? (string-ref text i) #\newline) (loop (+ i 1) (+ line 1) 1)]
        [else (loop (+ i 1) line (+ col 1))])))

  ;;; Tokenizing

  ;; The tokens read so far, in reverse. One per call of tokenize!: it
  ;; mutates the record it is given.
  (define-record-type scanner
    (fields (mutable tokens))
    (sealed #t))

  ;; Adds the token of kind for the source slice text[start, end).
  (define (emit! sc kind text start end line col)
    (let ([tok (cr:make-token kind (substring text start end) line col)])
      (scanner-tokens-set! sc (cons tok (scanner-tokens sc)))))

  ;; The token at i: its kind, the index one past it, and the reason it
  ;; never ended (none when it did). What starts a token of its own is
  ;; tried first and the atom is last, so only a character with no token of
  ;; its own reaches the fallback. The atom being last is also what makes
  ;; `%` a comment rather than a character of the atom before it.
  (define (scan-token text i len prev)
    (let ([ch (string-ref text i)])
      (cond
        [(char=? ch #\%) (values cr:line_comment (scan-line-comment text i len) none)]
        [(char=? ch #\")
         (let-values ([(end ok?) (scan-string text i len)])
           (if ok?
               (values cr:string_lit end none)
               (values cr:string_lit end (some cr:unterminated_string))))]
        [(char=? ch #\')
         (let-values ([(end ok?) (scan-quoted-atom text i len)])
           (if ok?
               (values cr:atom end none)
               (values cr:atom end (some cr:unterminated_atom))))]
        [(sign? text i len prev) (values cr:number_lit (scan-number text i len) none)]
        [(char-numeric? ch) (values cr:number_lit (scan-number text i len) none)]
        [(char=? ch #\_) (values cr:variable (scan-name text i len) none)]
        [(char-upper-case? ch) (values cr:variable (scan-name text i len) none)]
        [(char-alphabetic? ch) (values cr:atom (scan-name text i len) none)]
        [(char=? ch #\,) (values cr:comma (+ i 1) none)]
        [(char=? ch #\|) (values cr:bar (+ i 1) none)]
        [(char=? ch #\;) (values cr:semicolon (+ i 1) none)]
        [(bracket-kind ch) => (lambda (kind) (values kind (+ i 1) none))]
        [(char=? ch #\.) (values cr:clause_end (+ i 1) none)]
        [(operator-char? ch) (values cr:operator (scan-operator text i len) none)]
        [else (values cr:operator (+ i 1) none)])))

  ;; The tokens of text in file order, and the error that stopped the
  ;; scan, none when it reached the end. prev is the kind of the last token
  ;; a parser would see: a comment leaves it as it was, since it is no
  ;; token of a parser's.
  (define (tokenize! sc text)
    (let ([len (string-length text)])
      (let loop ([i 0] [line 1] [col 1] [prev none])
        (cond
          [(>= i len) (values (reverse (scanner-tokens sc)) none)]
          [else
           (let ([ch (string-ref text i)])
             (cond
               [(char-whitespace? ch)
                (let-values ([(line col) (advance text i (+ i 1) line col)])
                  (loop (+ i 1) line col prev))]
               [else
                (let-values ([(kind end reason) (scan-token text i len prev)])
                  (cond
                    [reason
                     (values (reverse (scanner-tokens sc))
                             (some (cr:make-read_error reason line col)))]
                    [else
                     (emit! sc kind text i end line col)
                     (let-values ([(line col) (advance text i end line col)])
                       (loop end line col
                             (if (cr:line_comment? kind) prev (some kind))))]))]))]))))

  ;;; Sentences

  ;; A level of nesting while the sentences are built: the bracket that
  ;; opened it, and its items in reverse.
  (define-record-type frame
    (fields open (mutable items))
    (sealed #t))

  ;; What the sentence pass has built so far: the levels still open; the
  ;; items of the sentence being built, in reverse; the finished sentences
  ;; in reverse; and the error that stopped it (an opt: the field holds
  ;; one, so a read and a write have one type).
  (define-record-type builder
    (fields (mutable stack) (mutable current) (mutable done) (mutable error))
    (sealed #t))

  ;; Adds an item to the innermost open level, or to the sentence being
  ;; built.
  (define (add! b item)
    (let ([stack (builder-stack b)])
      (cond
        [(null? stack) (builder-current-set! b (cons item (builder-current b)))]
        [else
         (let ([frame (car stack)])
           (frame-items-set! frame (cons item (frame-items frame))))])))

  ;; Is tok a quoted atom? An atom token is a lower-case word or a `'…'`,
  ;; so its first character says which (§6.1). The flag is the whole of
  ;; §6.1's last paragraph: a keyword is a keyword only when it is not
  ;; quoted.
  (define (quoted-atom? tok)
    (and (cr:atom? (cr:token-kind tok))
         (char=? (string-ref (cr:token-text tok) 0) #\')))

  ;; The leaf item of one token that is no bracket, with §6.1's flag.
  (define (token->leaf tok)
    (cr:make-leaf tok (quoted-atom? tok)))

  ;; The error of a level still open at the end: at its own bracket.
  (define (unclosed-error frame)
    (let ([open (frame-open frame)])
      (cr:make-read_error cr:unclosed_bracket
                          (cr:token-line open)
                          (cr:token-col open))))

  ;; Closes the innermost level at the bracket tok: its items become a
  ;; group, which goes into the level above. A close with no open level is
  ;; the reader's first bracket error.
  (define (close-level! b tok)
    (let ([stack (builder-stack b)])
      (cond
        [(null? stack)
         (builder-error-set! b
                             (some (cr:make-read_error
                                    cr:unexpected_close
                                    (cr:token-line tok)
                                    (cr:token-col tok))))]
        [else
         (let ([frame (car stack)])
           (builder-stack-set! b (cdr stack))
           (add! b (cr:make-group (frame-open frame)
                                  (reverse (frame-items frame))
                                  tok)))])))

  ;; Ends the sentence being built. Its items become a sentence when it has
  ;; any; a `.` with nothing to close makes none, so `f..` is one sentence.
  (define (sentence! b)
    (let ([items (builder-current b)])
      (unless (null? items)
        (builder-done-set! b
                           (cons (cr:make-sentence (reverse items))
                                 (builder-done b))))
      (builder-current-set! b '())))

  ;; Adds the item of one token: a bracket opens or closes a level, a
  ;; comment and a clause end are no item, and every other token is a leaf
  ;; of the level it is in.
  ;; A `.` inside a bracket is in no reading of YCHR's: it rejects the file.
  ;; The reader drops it rather than end a level at a token that is no
  ;; bracket, so the group it was in is still the sentence's when the
  ;; bracket closes, and the page goes on (D22).
  (define (place-item! b tok)
    (match (cr:token-kind tok)
      [(cr:open_bracket)
       (builder-stack-set! b (cons (make-frame tok '()) (builder-stack b)))]
      [(cr:close_bracket) (close-level! b tok)]
      [(cr:line_comment) (void)]
      [(cr:clause_end)
       (when (null? (builder-stack b)) (sentence! b))]
      [(cr:string_lit) (add! b (token->leaf tok))]
      [(cr:number_lit) (add! b (token->leaf tok))]
      [(cr:atom) (add! b (token->leaf tok))]
      [(cr:variable) (add! b (token->leaf tok))]
      [(cr:operator) (add! b (token->leaf tok))]
      [(cr:comma) (add! b (token->leaf tok))]
      [(cr:bar) (add! b (token->leaf tok))]
      [(cr:semicolon) (add! b (token->leaf tok))]))

  ;; The sentences of tokens: one pass with a stack of open brackets. The
  ;; first error wins. An opener still open at the end is reported at the
  ;; innermost one, the last pushed, which is the head of the stack: the
  ;; line the file had already reached is no use to a reader who wants to
  ;; know which bracket never closed.
  (define (build-sentences tokens)
    (let ([b (make-builder '() '() '() none)])
      (let loop ([left tokens])
        (unless (or (null? left) (some? (builder-error b)))
          (place-item! b (car left))
          (loop (cdr left))))
      (let ([err (builder-error b)])
        (cond
          [err (cr:make-read_failed err)]
          [(null? (builder-stack b))
           (sentence! b)
           (cr:make-read_ok tokens (reverse (builder-done b)))]
          [else (cr:make-read_failed (unclosed-error (car (builder-stack b))))]))))

  ;;; The reader

  ;; The tokens and the sentences of a YCHR text, or the first error that
  ;; stopped them. Pure: no I/O, no state outside the call. The scan's
  ;; error is the first one, since tokenizing finishes before the sentences
  ;; are built: a file that ends inside a string says so rather than
  ;; blaming the bracket that was open at the time.
  (define (read-chr text)
    (let ([sc (make-scanner '())])
      (let-values ([(tokens err) (tokenize! sc text)])
        (if err
            (cr:make-read_failed err)
            (build-sentences tokens)))))

  ;;; Names

  ;; The character an escape stands for after its backslash: `n` and `t`
  ;; are the two §6.1 names, and any other character is itself.
  (define (unescaped ch)
    (case ch
      [(#\n) #\newline]
      [(#\t) #\tab]
      [else ch]))

  ;; The name of the quoted atom whose text is text[start, end): its
  ;; escapes undone. `''` and `\'` are one quote, `\\` one backslash, and
  ;; any other `\c` is c (§6.1, YCHR's quotedAtomP).
  (define (quoted-name text start end)
    (call-with-string-output-port
     (lambda (port)
       (let loop ([j start])
         (cond
           [(>= j end) (void)]
           [else
            (let ([ch (string-ref text j)])
              (cond
                [(char=? ch #\\)
                 (put-char port
                           (if (< (+ j 1) end)
                               (unescaped (string-ref text (+ j 1)))
                               ch))
                 (loop (+ j 2))]
                [(and (char=? ch #\')
                      (< (+ j 1) end)
                      (char=? (string-ref text (+ j 1)) #\'))
                 (put-char port #\')
                 (loop (+ j 2))]
                [else
                 (put-char port ch)
                 (loop (+ j 1))]))])))))

  ;; The source name of an atom token (spec §6.1, §6.2, §6.4): a quoted
  ;; atom's text without its quotes and with its escapes undone, an
  ;; unquoted atom's text as it is. This is the one place that rule lives,
  ;; so that 'vhc-core' and vhc-core cannot be spelled two ways.
  ;; Deriving the quotes from the text agrees with the leaf's `quoted` flag,
  ;; which the reader sets from the same first character, so the two can
  ;; never disagree.
  ;; YCHR's atomP also rejects `__` and `%%u` and reserves its fourteen
  ;; prefix words. That is a validity rule, and §6.4's escaping puts it out
  ;; of the reader's scope: atom-name keeps whatever name the text spells,
  ;; and a name YCHR would refuse is a name the page shows and the report
  ;; counts.
  (define (atom-name tok)
    (let* ([text (cr:token-text tok)]
           [len (string-length text)]
           [quoted (and (> len 1)
                        (char=? (string-ref text 0) #\')
                        (char=? (string-ref text (- len 1)) #\'))])
      (if quoted
          (quoted-name text 1 (- len 1))
          text))))
