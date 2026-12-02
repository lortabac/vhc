;;; The Scheme reader: the tokens of a file with their positions, and its
;;; forms (spec §5.1). Two passes: the scanner, which knows nothing of
;;; brackets, and the form builder, which does.
;;;
;;; It keeps every token and every comment. A page draws the source from
;;; the tokens (§4.3), and a Note is a block comment's text (§7). It
;;; never stops at the first thing it doesn't know: a Chez-only literal
;;; in an unchecked file is read as an other literal and the scan goes
;;; on, because the explorer never runs the checker (D3) and cannot know
;;; that the form it does not know is a mistake.
;;;
;;; Errors are data (§5.1, G8, D22): read-scheme gives a read_failed
;;; where a page puts the banner, and nothing in this file raises.
(library (code-explorer scheme-read)
  (export read-scheme)
  (import (chezscheme) (vhc std) (vhc match)
          (prefix (ychr ground-types cx_scheme) cs:))

  #| Note [A token spans its whole text]

  A block comment, a string, a verbatim symbol and a char literal are
  one token each, whatever lines they run over, and a token's line is
  the line it starts on. The renderer needs the text whole: §7's Note
  holds paragraphs of its own, and a page draws the source line by
  line, so a token that crossed a line is drawn on each of them from
  the one text. Everyone downstream works from token-line and
  token-text; nothing else knows how the text was split.
  |#

  ;;; Characters

  ;; A character that ends an atom: whitespace, a bracket, and everything
  ;; that starts a token of its own. `|` is a delimiter everywhere: no
  ;; tracked file has one inside a name, and |…| covers that case.
  (define (delimiter? ch)
    (or (char-whitespace? ch)
        (case ch
          [(#\( #\) #\[ #\] #\{ #\} #\" #\; #\| #\' #\` #\,) #t]
          [else #f])))

  ;; The kind of the bracket ch, or none when ch is no bracket. Any close
  ;; matches the innermost open: VHC mixes [ ] with ( ) in one form.
  (define (bracket-kind ch)
    (case ch
      [(#\( #\[ #\{) (some cs:open_bracket)]
      [(#\) #\] #\}) (some cs:close_bracket)]
      [else none]))

  ;; Whether str is at i in text, bounds checked: a str that would run
  ;; past the end of text matches nothing.
  (define (at? text i str)
    (let ([n (string-length str)])
      (and (<= (+ i n) (string-length text))
           (string=? (substring text i (+ i n)) str))))

  ;; Is j the end of text, or a delimiter? A `.` there is the dot token.
  (define (atom-end? text j len)
    (or (>= j len) (delimiter? (string-ref text j))))

  ;; A character a char literal's name is made of: #\space, #\x3bb.
  (define (name-char? ch)
    (or (char-alphabetic? ch) (char-numeric? ch)))

  ;;; Scanners
  ;; Each takes the text it scans and the index it starts at and gives the
  ;; index one past the token, plus whether it found the end when it can
  ;; run into it.

  ;; The end of the `;` comment at start: the end of its line, so the
  ;; newline stays out of it (it is whitespace, not text).
  (define (scan-line-comment text start len)
    (let loop ([j start])
      (cond
        [(>= j len) len]
        [(char=? (string-ref text j) #\newline) j]
        [else (loop (+ j 1))])))

  ;; The end of the #| … |# at start, or (values len #f) when it never
  ;; closes. Comments nest, so a depth counts them.
  (define (scan-block-comment text start len)
    (let loop ([j (+ start 2)] [depth 1])
      (cond
        [(= depth 0) (values j #t)]
        [(>= j len) (values len #f)]
        [(at? text j "#|") (loop (+ j 2) (+ depth 1))]
        [(at? text j "|#") (loop (+ j 2) (- depth 1))]
        [else (loop (+ j 1) depth)])))

  ;; The end of the string at start, or (values len #f) when it never
  ;; closes. A backslash takes the character after it, so \" and \\ do
  ;; not end the string.
  (define (scan-string text start len)
    (let loop ([j (+ start 1)])
      (cond
        [(>= j len) (values len #f)]
        [(char=? (string-ref text j) #\\) (loop (+ j 2))]
        [(char=? (string-ref text j) #\") (values (+ j 1) #t)]
        [else (loop (+ j 1))])))

  ;; The end of the |…| symbol at start, or (values len #f) when it never
  ;; closes. A backslash takes the character after it, so \| stays in the
  ;; name.
  (define (scan-verbatim-symbol text start len)
    (let loop ([j (+ start 1)])
      (cond
        [(>= j len) (values len #f)]
        [(char=? (string-ref text j) #\\) (loop (+ j 2))]
        [(char=? (string-ref text j) #\|) (values (+ j 1) #t)]
        [else (loop (+ j 1))])))

  ;; The end of the run of letters and digits at j.
  (define (scan-name text j len)
    (let loop ([k j])
      (cond
        [(>= k len) len]
        [(name-char? (string-ref text k)) (loop (+ k 1))]
        [else k])))

  ;; The end of the run of digits at j.
  (define (scan-digits text j len)
    (let loop ([k j])
      (cond
        [(>= k len) len]
        [(char-numeric? (string-ref text k)) (loop (+ k 1))]
        [else k])))

  ;; The end of the #n( vector opener at start, or none when no digit
  ;; comes before the bracket: #3(1 2 3) is one open bracket.
  (define (scan-vector-open text start len)
    (let ([j (scan-digits text (+ start 1) len)])
      (cond
        [(= j (+ start 1)) none]
        [(and (< j len) (char=? (string-ref text j) #\()) (some (+ j 1))]
        [else none])))

  ;; The end of the char literal at start: #\ and one character, or a
  ;; name of letters and digits (#\space, #\x3bb). The character may be a
  ;; newline, which the token then holds. A #\ and nothing at all is the
  ;; whole token: no reason covers a missing character.
  (define (scan-char-literal text start len)
    (let ([j (+ start 2)])
      (cond
        [(>= j len) len]
        [(name-char? (string-ref text j)) (scan-name text j len)]
        [else (+ j 1)])))

  ;; The end of the atom at start: the next delimiter, or the end.
  (define (scan-atom text start len)
    (let loop ([j start])
      (cond
        [(>= j len) len]
        [(delimiter? (string-ref text j)) j]
        [else (loop (+ j 1))])))

  ;;; Tokens

  ;; What an atom is: a number when it reads as one, an other literal
  ;; when it starts with #, an identifier otherwise. string->number is
  ;; the whole number rule, so #x1f, 1/2, 1e3 and +inf.0 need no grammar
  ;; and `...`, `+` and `-` stay identifiers.
  (define (classify-atom str)
    (cond
      [(some? (string->number str)) cs:number_lit]
      [(char=? (string-ref str 0) #\#) cs:other_lit]
      [else cs:identifier]))

  ;; The line and column after the slice text[start, end), read from the
  ;; one of text[start]. A newline ends its line, so the character after
  ;; it is at column 1; every other character is one column.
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
    (let ([tok (cs:make-token kind (substring text start end) line col)])
      (scanner-tokens-set! sc (cons tok (scanner-tokens sc)))))

  ;; The token of a #: a bracket opener (#(, #vu8(, #n(), a block
  ;; comment, a char literal, the #! line of a script, or an other
  ;; literal. An other literal is #t, #!eof, #<void>, #%foo, #;, or one
  ;; of the four #' #` #, #,@ marks: a token each, so that the mark in
  ;; one of them is not read as a quote of its own. #; is a token and not
  ;; a comment: no tracked file has one. A #! counts only at i = 0, since
  ;; column 1 of line 1 is the first character, and there it is a line
  ;; comment whatever follows it (D41): a script's first line is
  ;; `#!/usr/bin/env scheme`, `#!r6rs` or `#!chezscheme`, which is not a
  ;; datum and not a token the resolver could place.
  (define (scan-hash-token text i len)
    (cond
      [(at? text i "#vu8(") (values cs:open_bracket (+ i 5) none)]
      [(scan-vector-open text i len)
       => (lambda (end) (values cs:open_bracket end none))]
      [(at? text i "#(") (values cs:open_bracket (+ i 2) none)]
      [(at? text i "#|")
       (let-values ([(end ok?) (scan-block-comment text i len)])
         (if ok?
             (values cs:block_comment end none)
             (values cs:block_comment end (some cs:unterminated_block_comment))))]
      [(at? text i "#\\") (values cs:char_lit (scan-char-literal text i len) none)]
      [(and (= i 0) (at? text i "#!"))
       (values cs:line_comment (scan-line-comment text i len) none)]
      [(at? text i "#,@") (values cs:other_lit (+ i 3) none)]
      [(at? text i "#'") (values cs:other_lit (+ i 2) none)]
      [(at? text i "#`") (values cs:other_lit (+ i 2) none)]
      [(at? text i "#,") (values cs:other_lit (+ i 2) none)]
      [(at? text i "#;") (values cs:other_lit (+ i 2) none)]
      [else
       (let ([end (scan-atom text i len)])
         (values (classify-atom (substring text i end)) end none))]))

  ;; The token at i: its kind, the index one past it, and the reason it
  ;; never ended (none when it did). What starts a token of its own is
  ;; tried first and the atom is last, so only the end of the file stops
  ;; the scan.
  (define (scan-token text i len)
    (let ([ch (string-ref text i)])
      (cond
        [(bracket-kind ch) => (lambda (kind) (values kind (+ i 1) none))]
        [(char=? ch #\;) (values cs:line_comment (scan-line-comment text i len) none)]
        [(char=? ch #\")
         (let-values ([(end ok?) (scan-string text i len)])
           (if ok?
               (values cs:string_lit end none)
               (values cs:string_lit end (some cs:unterminated_string))))]
        [(char=? ch #\|)
         (let-values ([(end ok?) (scan-verbatim-symbol text i len)])
           (if ok?
               (values cs:identifier end none)
               (values cs:identifier end (some cs:unterminated_symbol))))]
        [(char=? ch #\') (values cs:quote_mark (+ i 1) none)]
        [(char=? ch #\`) (values cs:quasiquote_mark (+ i 1) none)]
        [(char=? ch #\,)
         (if (and (< (+ i 1) len) (char=? (string-ref text (+ i 1)) #\@))
             (values cs:unquote_splice_mark (+ i 2) none)
             (values cs:unquote_mark (+ i 1) none))]
        [(char=? ch #\#) (scan-hash-token text i len)]
        [(and (char=? ch #\.) (atom-end? text (+ i 1) len))
         (values cs:dot (+ i 1) none)]
        [else
         (let ([end (scan-atom text i len)])
           (values (classify-atom (substring text i end)) end none))])))

  ;; The tokens of text in file order, and the error that stopped the
  ;; scan, none when it reached the end.
  (define (tokenize! sc text)
    (let ([len (string-length text)])
      (let loop ([i 0] [line 1] [col 1])
        (cond
          [(>= i len) (values (reverse (scanner-tokens sc)) none)]
          [else
           (let ([ch (string-ref text i)])
             (cond
               [(char-whitespace? ch)
                (let-values ([(line col) (advance text i (+ i 1) line col)])
                  (loop (+ i 1) line col))]
               [else
                (let-values ([(kind end reason) (scan-token text i len)])
                  (cond
                    [reason
                     (values (reverse (scanner-tokens sc))
                             (some (cs:make-read_error reason line col)))]
                    [else
                     (emit! sc kind text i end line col)
                     (let-values ([(line col) (advance text i end line col)])
                       (loop end line col))]))]))]))))

  ;;; Forms

  ;; A level of nesting while the forms are built: the bracket that
  ;; opened it, and its items in reverse.
  (define-record-type frame
    (fields open (mutable items))
    (sealed #t))

  ;; What the form pass has built so far: the levels still open, the
  ;; finished forms in reverse, and the error that stopped it (an opt:
  ;; the field holds one, so a read and a write have one type).
  (define-record-type builder
    (fields (mutable stack) (mutable done) (mutable error))
    (sealed #t))

  ;; Adds a form to the innermost open level, or to the finished forms.
  (define (add! b form)
    (let ([stack (builder-stack b)])
      (cond
        [(null? stack) (builder-done-set! b (cons form (builder-done b)))]
        [else
         (let ([frame (car stack)])
           (frame-items-set! frame (cons form (frame-items frame))))])))

  ;; The error of a level still open at the end: at its own bracket.
  (define (unclosed-error frame)
    (let ([open (frame-open frame)])
      (cs:make-read_error cs:unclosed_bracket
                          (cs:token-line open)
                          (cs:token-col open))))

  ;; Is kind one of the marks that quote the form after it?
  (define (mark-kind? kind)
    (or (cs:quote_mark? kind) (cs:quasiquote_mark? kind)
        (cs:unquote_mark? kind) (cs:unquote_splice_mark? kind)))

  ;; The forms of one level, from its items in reverse: a mark quotes the
  ;; form on its right, so the marks fold from there. A mark with no form
  ;; after it stays an atom: (a ') is read, not refused.
  (define (fold-marks reversed)
    (let loop ([items reversed] [acc '()])
      (cond
        [(null? items) acc]
        [else
         (let ([item (car items)])
           (match item
             [(cs:atom mark)
              (cond
                [(not (mark-kind? (cs:token-kind mark)))
                 (loop (cdr items) (cons item acc))]
                [(null? acc) (loop (cdr items) (cons item acc))]
                [else
                 (loop (cdr items)
                       (cons (cs:make-quoted mark (car acc)) (cdr acc)))])]
             [(cs:group _ _ _) (loop (cdr items) (cons item acc))]
             [(cs:quoted _ _) (loop (cdr items) (cons item acc))]))])))

  ;; Closes the innermost level at the bracket tok: its items become a
  ;; group, which goes into the level above. A close with no open level
  ;; is the reader's first error.
  (define (close-level! b tok)
    (let ([stack (builder-stack b)])
      (cond
        [(null? stack)
         (builder-error-set! b
                             (some (cs:make-read_error
                                    cs:unexpected_close
                                    (cs:token-line tok)
                                    (cs:token-col tok))))]
        [else
         (let ([frame (car stack)])
           (builder-stack-set! b (cdr stack))
           (add! b (cs:make-group (frame-open frame)
                                  (fold-marks (frame-items frame))
                                  tok)))])))

  ;; Adds the form of one token to the builder: a bracket opens or closes
  ;; a level, a comment is no form, and every other token is an atom of
  ;; the level it is in.
  (define (place-form! b tok)
    (let ([kind (cs:token-kind tok)])
      (match kind
        [(cs:open_bracket)
         (builder-stack-set! b (cons (make-frame tok '()) (builder-stack b)))]
        [(cs:close_bracket) (close-level! b tok)]
        [(cs:line_comment) (void)]
        [(cs:block_comment) (void)]
        [(cs:string_lit) (add! b (cs:make-atom tok))]
        [(cs:char_lit) (add! b (cs:make-atom tok))]
        [(cs:number_lit) (add! b (cs:make-atom tok))]
        [(cs:other_lit) (add! b (cs:make-atom tok))]
        [(cs:identifier) (add! b (cs:make-atom tok))]
        [(cs:dot) (add! b (cs:make-atom tok))]
        [(cs:quote_mark) (add! b (cs:make-atom tok))]
        [(cs:quasiquote_mark) (add! b (cs:make-atom tok))]
        [(cs:unquote_mark) (add! b (cs:make-atom tok))]
        [(cs:unquote_splice_mark) (add! b (cs:make-atom tok))])))

  ;; The forms of tokens: one pass with a stack of open brackets. The
  ;; first error wins. An opener still open at the end is reported at the
  ;; innermost one, the last pushed, which is the head of the stack. The
  ;; top level's items are the finished forms, in reverse: their marks
  ;; fold like the ones inside a group.
  (define (build-forms tokens)
    (let ([b (make-builder '() '() none)])
      (let loop ([left tokens])
        (unless (or (null? left) (some? (builder-error b)))
          (place-form! b (car left))
          (loop (cdr left))))
      (let ([err (builder-error b)])
        (cond
          [err (cs:make-read_failed err)]
          [(null? (builder-stack b))
           (cs:make-read_ok tokens (fold-marks (builder-done b)))]
          [else (cs:make-read_failed (unclosed-error (car (builder-stack b))))]))))

  ;;; The reader

  ;; The tokens and the forms of a Scheme text, or the first error that
  ;; stopped them. Pure: no I/O, no state outside the call.
  (define (read-scheme text)
    (let ([sc (make-scanner '())])
      (let-values ([(tokens err) (tokenize! sc text)])
        (if err
            (cs:make-read_failed err)
            (build-forms tokens))))))
