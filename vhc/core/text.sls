;;; The text level of the Core format (spec §6.1, D163), both ways:
;;; lines, a cursor over one line, the tokens of canonical text, diags,
;;; and the writers of the atoms. The Core reader (vhc core read) and
;;; printer (vhc core print) are built on it.
(library (vhc core text)
  (export
    ;; Lines
    split-lines text-line-number text-line-problem line-cursor string-cursor
    ;; Position
    cursor-col at-open? at-close? at-end? at-symbol?
    ;; Test hooks (tests/unit/core-text.ss only)
    cursor-line-number at-space?
    ;; Punctuation
    expect-open! expect-close! expect-space! next-field! close-form! expect-end!
    ;; Atoms
    read-symbol! peek-head! open-head! read-int! read-number! read-string!
    read-bool! take-false! read-bytes!
    ;; Failure
    fail! fail-here! try-line diag-at diag->line
    ;; Positions of data
    path-column
    ;; Writing atoms
    put-int! put-number! put-string-atom! put-bool! put-bytes!
    ;; Format line
    format-head format-version read-format! put-format!
    put-format-line!)
  (import (chezscheme)
          (vhc std)
          (prefix (ychr ground-types diag) diag:)
          (prefix (ychr ground-types core) core:))

  #| Note [Failing out of an entry]

  A reader of one entry is a deep group of readers, one per schema
  type. When one of them finds bad text, it calls fail!, which stores
  the diag in the cursor and raises a condition. try-line is the only
  guard: it catches the raise and gives the stored diag. The entry
  loop then goes on at the next line.

  STYLE says guard is for the edges only. Here it is control flow, on
  purpose (D163: one diag per entry, then the next line):

  - threading an opt through some 60 readers that call each other is
    unreadable;
  - call/cc is not in the checked subset.

  The guard tests the cursor, not the condition: a raise is ours only
  if the cursor holds a diag. Anything else (a bug, an i/o error)
  finds the failure field still none, and guard raises it again. So
  never reuse a cursor after a failed try-line: make one per line.
  try-line resets the field to none anyway, so a stale diag can't
  swallow a later raise.
  |#

  ;;; Lines

  ;; One line of the file. start is the index of its first character,
  ;; end the index of its LF (or of the text end). problem is a diag
  ;; when the line breaks the line rules (empty, CR, no final LF).
  (define-record-type text-line
    (fields number start end problem)
    (sealed #t))

  ;; The lines of text, in order. '() for "". Each line that is empty,
  ;; holds a CR or is the last one with no LF gets its problem (the
  ;; first one, by column).
  (define (split-lines path text)
    (let ([len (string-length text)])
      (define (line-end i)
        (cond
          [(= i len) i]
          [(char=? (string-ref text i) #\newline) i]
          [else (line-end (+ i 1))]))
      (define (cr-index i end)
        (cond
          [(= i end) none]
          [(char=? (string-ref text i) #\return) (some i)]
          [else (cr-index (+ i 1) end)]))
      (define (problem number start end)
        (let ([cr (cr-index start end)])
          (cond
            [(= start end) (some (diag-at path number 1 "empty line"))]
            [cr (some (diag-at path number (+ (- cr start) 1)
                               "CR character: lines end with LF only"))]
            [(= end len) (some (diag-at path number (+ (- end start) 1)
                                        "missing newline at the end of the file"))]
            [else none])))
      (let loop ([i 0] [number 1] [acc '()])
        (cond
          [(>= i len) (reverse acc)]
          [else
           (let ([end (line-end i)])
             (loop (+ end 1) (+ number 1)
                   (cons (make-text-line number i end (problem number i end)) acc)))]))))

  ;; The position in one line of text. text is the whole file; the line
  ;; is the characters from start to end. failure is set by fail!: see
  ;; Note [Failing out of an entry].
  (define-record-type cursor
    (fields path text line-number start end (mutable pos) (mutable failure))
    (sealed #t))

  ;; A cursor at the start of line, a text-line of text.
  (define (line-cursor path text line)
    (make-cursor path text (text-line-number line) (text-line-start line)
                 (text-line-end line) (text-line-start line) none))

  ;; A cursor over the whole of text, as line 1. For fragments and tests.
  (define (string-cursor path text)
    (make-cursor path text 1 0 (string-length text) 0 none))

  ;;; Position

  ;; The column of the cursor, from 1, in characters.
  (define (cursor-col cur)
    (+ (- (cursor-pos cur) (cursor-start cur)) 1))

  ;; Is the cursor at the line end? The peeks below consume nothing.
  (define (at-end? cur)
    (>= (cursor-pos cur) (cursor-end cur)))

  ;; Is the character at offset k from the cursor ch?
  (define (char-at? cur k ch)
    (let ([i (+ (cursor-pos cur) k)])
      (and (< i (cursor-end cur))
           (char=? (string-ref (cursor-text cur) i) ch))))

  ;; Is the cursor at a (?
  (define (at-open? cur) (char-at? cur 0 #\())

  ;; Is the cursor at a )?
  (define (at-close? cur) (char-at? cur 0 #\)))

  ;; Is the cursor at a space?
  (define (at-space? cur) (char-at? cur 0 #\space))

  ;; Can a symbol start at the cursor ([a-z0-9-])?
  (define (at-symbol? cur)
    (and (not (at-end? cur)) (symbol-char? (peek cur))))

  ;; The character at the cursor. Not at the line end.
  (define (peek cur)
    (string-ref (cursor-text cur) (cursor-pos cur)))

  (define (advance! cur n)
    (cursor-pos-set! cur (+ (cursor-pos cur) n)))

  ;; Does a token end here: a space, a ) or the line end?
  (define (at-delimiter? cur)
    (or (at-end? cur) (at-space? cur) (at-close? cur)))

  ;;; Failure

  ;; The diag at path, line and col, with message.
  (define (diag-at path line col message)
    (diag:make-diag (diag:make-loc path line col) message))

  ;; "path:line:col: error: message", as diag->lines of (checker driver).
  (define (diag->line d)
    (let ([loc (diag:diag-loc d)])
      (format "~a:~a:~a: error: ~a" (diag:loc-path loc) (diag:loc-line loc)
              (diag:loc-col loc) (diag:diag-message d))))

  ;; c as it goes in a message: as is in 0x21-0x7E, else U+XXXX
  ;; (uppercase hex, at least 4 digits), so a diag line never holds a
  ;; control character.
  (define (char-text c)
    (let ([n (char->integer c)])
      (if (<= #x21 n #x7E)
          (string c)
          (let ([hex (string-upcase (number->string n 16))])
            (string-append "U+"
                           (make-string (max 0 (- 4 (string-length hex))) #\0)
                           hex)))))

  ;; Fails the entry with message at column col of the cursor's line.
  ;; Never returns. See Note [Failing out of an entry].
  (define (fail! cur col message)
    (cursor-failure-set! cur (some (diag-at (cursor-path cur) (cursor-line-number cur)
                                            col message)))
    (error 'fail! message))

  ;; fail! at the cursor's column.
  (define (fail-here! cur message)
    (fail! cur (cursor-col cur) message))

  ;; Runs (f cur), then checks that the line ends there. Gives the diag
  ;; of a fail! on the way, or none. Other conditions go through. See
  ;; Note [Failing out of an entry].
  (define (try-line cur f)
    (cursor-failure-set! cur none)
    (guard (c [(cursor-failure cur) => some])
      (f cur)
      (expect-end! cur)
      none))

  ;;; Punctuation

  ;; Fails unless a token ends here.
  (define (end-token! cur)
    (unless (at-delimiter? cur)
      (fail-here! cur (format "unexpected character ~a" (char-text (peek cur))))))

  ;; Fails at a space right after the one just read (at column col).
  (define (check-after-space! cur col)
    (cond
      [(at-end? cur) (fail! cur col "trailing space")]
      [(at-space? cur) (fail-here! cur "two spaces")]
      [(at-close? cur) (fail! cur col "space before )")]
      [else (void)]))

  ;; Reads a (. No space may follow.
  (define (expect-open! cur)
    (unless (at-open? cur) (fail-here! cur "expected ("))
    (advance! cur 1)
    (when (at-space? cur) (fail-here! cur "space after (")))

  ;; Reads a ).
  (define (expect-close! cur)
    (unless (at-close? cur) (fail-here! cur "expected )"))
    (advance! cur 1))

  ;; Reads exactly one space, with something other than ) after it.
  (define (expect-space! cur)
    (unless (at-space? cur) (fail-here! cur "expected a space"))
    (let ([col (cursor-col cur)])
      (advance! cur 1)
      (check-after-space! cur col)))

  ;; Reads the space before the next field of a head form. A ) here
  ;; means the form has too few fields.
  (define (next-field! cur head)
    (when (at-close? cur)
      (fail-here! cur (format "too few fields in ~a" head)))
    (expect-space! cur))

  ;; Reads the ) of a head form. A space and one more field here means
  ;; the form has too many fields: the diag is at that field.
  (define (close-form! cur head)
    (when (at-space? cur)
      (let ([col (cursor-col cur)])
        (advance! cur 1)
        (check-after-space! cur col)
        (fail-here! cur (format "too many fields in ~a" head))))
    (expect-close! cur))

  ;; Checks that the entry ends the line.
  (define (expect-end! cur)
    (unless (at-end? cur)
      (let ([col (cursor-col cur)])
        (let loop ()
          (when (at-space? cur)
            (advance! cur 1)
            (loop)))
        (if (at-end? cur)
            (fail! cur col "trailing space")
            (fail-here! cur "text after the entry")))))

  ;;; Atoms

  (define (symbol-char? c)
    (or (char<=? #\a c #\z) (char<=? #\0 c #\9) (char=? c #\-)))

  ;; Reads a symbol: [a-z0-9-]+.
  (define (read-symbol! cur)
    (let ([start (cursor-pos cur)])
      (let loop ()
        (when (at-symbol? cur)
          (advance! cur 1)
          (loop)))
      (when (= (cursor-pos cur) start)
        (fail-here! cur "expected a symbol"))
      (let ([sym (string->symbol (substring (cursor-text cur) start (cursor-pos cur)))])
        (end-token! cur)
        sym)))

  ;; Reads ( and the head symbol of a form.
  (define (open-head! cur)
    (expect-open! cur)
    (read-symbol! cur))

  ;; The head symbol of the form at the cursor. Consumes nothing when
  ;; there is a head; fails when there is none (and then the position
  ;; has moved).
  (define (peek-head! cur)
    (let* ([pos (cursor-pos cur)]
           [head (open-head! cur)])
      (cursor-pos-set! cur pos)
      head))

  (define (digit-at? cur k)
    (let ([i (+ (cursor-pos cur) k)])
      (and (< i (cursor-end cur))
           (char<=? #\0 (string-ref (cursor-text cur) i) #\9))))

  (define (digit-value c)
    (- (char->integer c) (char->integer #\0)))

  ;; Reads [0-9]+ with no leading zero. The value.
  (define (lex-digits! cur)
    (unless (digit-at? cur 0) (fail-here! cur "expected an integer"))
    (when (and (char=? (peek cur) #\0) (digit-at? cur 1))
      (fail-here! cur "leading zero in a number"))
    (let loop ([n 0])
      (cond
        [(digit-at? cur 0)
         (let ([d (digit-value (peek cur))])
           (advance! cur 1)
           (loop (+ (* n 10) d)))]
        [else n])))

  ;; Reads -?(0|[1-9][0-9]*), not -0. The value. No delimiter check.
  (define (lex-integer! cur)
    (let ([col (cursor-col cur)])
      (when (char-at? cur 0 #\+) (fail-here! cur "a + sign is not allowed"))
      (let ([neg? (char-at? cur 0 #\-)])
        (when neg?
          (advance! cur 1)
          (unless (digit-at? cur 0) (fail! cur col "expected an integer")))
        (let ([n (lex-digits! cur)])
          (when (and neg? (= n 0))
            (fail! cur col "-0 is not canonical: write 0"))
          (if neg? (- n) n)))))

  ;; Fails at col if a flonum goes on at the cursor.
  (define (check-flonum! cur col)
    (when (or (char-at? cur 0 #\.) (char-at? cur 0 #\e) (char-at? cur 0 #\E))
      (fail! cur col "a flonum is not allowed")))

  ;; Reads an integer (int fields).
  (define (read-int! cur)
    (let* ([col (cursor-col cur)]
           [n (lex-integer! cur)])
      (when (char-at? cur 0 #\/)
        (fail! cur col "expected an integer, found a fraction"))
      (check-flonum! cur col)
      (end-token! cur)
      n))

  ;; Reads a number (number fields): an integer, or N/D in lowest terms
  ;; with D > 1.
  (define (read-number! cur)
    (let* ([col (cursor-col cur)]
           [n (lex-integer! cur)])
      (check-flonum! cur col)
      (cond
        [(char-at? cur 0 #\/)
         (advance! cur 1)
         (when (or (char-at? cur 0 #\+) (char-at? cur 0 #\-))
           (fail-here! cur "a sign is not allowed in the denominator"))
         (let ([d (lex-digits! cur)])
           (check-flonum! cur col)
           (when (<= d 1)
             (fail! cur col "the denominator must be greater than 1"))
           (unless (= (gcd n d) 1)
             (fail! cur col "fraction not in lowest terms"))
           (end-token! cur)
           (/ n d))]
        [else
         (end-token! cur)
         n])))

  ;; Can c be in a string as is?
  (define (plain-char? c)
    (and (char<=? #\space c #\~) (not (char=? c #\")) (not (char=? c #\\))))

  (define (hex-value c)
    (cond
      [(char<=? #\0 c #\9) (some (digit-value c))]
      [(char<=? #\a c #\f) (some (+ (- (char->integer c) (char->integer #\a)) 10))]
      [else none]))

  ;; The escape whose \ is at index i of the cursor's text, read up to
  ;; end. Gives the character and the index after the escape. Fails on
  ;; any escape that §6.1 doesn't allow.
  (define (lex-escape! cur i end quote-col)
    (let ([text (cursor-text cur)]
          [col (+ (- i (cursor-start cur)) 1)])
      (define (bad! message) (fail! cur col message))
      ;; The hex digits from j on: n is the value so far, count the
      ;; digits read.
      (define (hex! j n count)
        (if (>= j end)
            (bad! "bad \\x escape")
            (let ([c (string-ref text j)])
              (cond
                [(char<=? #\A c #\F) (bad! "uppercase hex digit in \\x escape")]
                [(char=? c #\;)
                 (if (= count 0)
                     (bad! "bad \\x escape")
                     (finish! n count (+ j 1)))]
                [(hex-value c) => (lambda (v) (hex! (+ j 1) (+ (* n 16) v) (+ count 1)))]
                [else (bad! "bad \\x escape")]))))
      (define (finish! n count next)
        (cond
          [(and (> count 1) (char=? (string-ref text (+ i 2)) #\0))
           (bad! "leading zero in \\x escape")]
          [(or (> n #x10FFFF) (<= #xD800 n #xDFFF)) (bad! "\\x escape out of range")]
          [(<= #x20 n #x7E) (bad! "\\x escape of a printable character")]
          [(= n 10) (bad! "write \\n, not \\xa;")]
          [(= n 9) (bad! "write \\t, not \\x9;")]
          [else (pair (integer->char n) next)]))
      (if (>= (+ i 1) end)
          (fail! cur quote-col "unterminated string")
          (let ([c (string-ref text (+ i 1))])
            (case c
              [(#\") (pair #\" (+ i 2))]
              [(#\\) (pair #\\ (+ i 2))]
              [(#\n) (pair #\newline (+ i 2))]
              [(#\t) (pair #\tab (+ i 2))]
              [(#\x) (hex! (+ i 2) 0 0)]
              [else (bad! (format "unknown escape \\~a" (char-text c)))])))))

  ;; Reads a string with §6.1's escapes only.
  (define (read-string! cur)
    (unless (char-at? cur 0 #\") (fail-here! cur "expected a string"))
    (let ([text (cursor-text cur)]
          [end (cursor-end cur)]
          [quote-col (cursor-col cur)]
          [from (+ (cursor-pos cur) 1)])
      ;; Checks the string and finds its closing quote. Gives the index
      ;; of the quote, and whether an escape was seen.
      (define (scan! i escaped?)
        (cond
          [(>= i end) (fail! cur quote-col "unterminated string")]
          [(char=? (string-ref text i) #\") (pair i escaped?)]
          [(char=? (string-ref text i) #\\)
           (scan! (snd (lex-escape! cur i end quote-col)) #t)]
          [(plain-char? (string-ref text i)) (scan! (+ i 1) escaped?)]
          [else
           (fail! cur (+ (- i (cursor-start cur)) 1) "this character must be escaped")]))
      ;; The value of the checked string, up to the quote at close.
      (define (decode! close)
        (call-with-string-output-port
          (lambda (out)
            (let loop ([i from])
              (when (< i close)
                (let ([c (string-ref text i)])
                  (if (char=? c #\\)
                      (let ([e (lex-escape! cur i end quote-col)])
                        (put-char out (fst e))
                        (loop (snd e)))
                      (begin
                        (put-char out c)
                        (loop (+ i 1))))))))))
      (let* ([found (scan! from #f)]
             [close (fst found)]
             [str (if (snd found) (decode! close) (substring text from close))])
        (cursor-pos-set! cur (+ close 1))
        (end-token! cur)
        str)))

  ;; Reads #t or #f.
  (define (read-bool! cur)
    (let* ([col (cursor-col cur)]
           [b (cond
                [(and (char-at? cur 0 #\#) (char-at? cur 1 #\t)) #t]
                [(and (char-at? cur 0 #\#) (char-at? cur 1 #\f)) #f]
                [else (fail-here! cur "expected #t or #f")])])
      (advance! cur 2)
      (unless (at-delimiter? cur) (fail! cur col "expected #t or #f"))
      b))

  ;; Reads #f if it is here, for an absent opt field. #t if it was
  ;; read; #f, and nothing consumed, if not.
  (define (take-false! cur)
    (cond
      [(and (char-at? cur 0 #\#) (char-at? cur 1 #\f))
       (advance! cur 2)
       (cond
         [(at-delimiter? cur) #t]
         [else
          (advance! cur -2)
          #f])]
      [else #f]))

  ;; Reads #vu8(B …), each B an integer in 0..255.
  (define (read-bytes! cur)
    (define (byte!)
      (let* ([col (cursor-col cur)]
             [b (read-int! cur)])
        (unless (<= 0 b 255) (fail! cur col "byte out of range 0..255"))
        b))
    (unless (and (char-at? cur 0 #\#) (char-at? cur 1 #\v) (char-at? cur 2 #\u)
                 (char-at? cur 3 #\8) (char-at? cur 4 #\())
      (fail-here! cur "expected #vu8("))
    (advance! cur 4)
    (expect-open! cur)
    (let loop ([acc '()])
      (cond
        [(at-close? cur)
         (advance! cur 1)
         (end-token! cur)
         (u8-list->bytevector (reverse acc))]
        [(at-end? cur) (fail-here! cur "expected )")]
        [(null? acc) (loop (list (byte!)))]
        [else
         (expect-space! cur)
         (loop (cons (byte!) acc))])))

  ;;; Positions of data

  ;; The column (from 1) of the datum at path in line. line is the
  ;; canonical text of one entry. path is a list of child indices, root
  ;; first; '() is the entry itself. The children of a datum:
  ;; - a form's head is child 0, its field i is child i;
  ;; - a spliced tail's items follow the fields;
  ;; - a list's items are its children, from 0;
  ;; - an opt field is its value, or the atom #f.
  ;; Lint uses it for its diags (D171).
  ;;
  ;; Canonical text has one space after each child but the last, and
  ;; only ASCII (strings escape the rest), so an index + 1 is the
  ;; column. A path that is not in line is a bug of the caller: an
  ;; error.
  (define (path-column line path)
    (let ([len (string-length line)])
      (let loop ([i 0] [path path])
        (cond
          [(null? path) (+ i 1)]
          [(not (and (< i len) (char=? (string-ref line i) #\()))
           (error 'path-column "no form at this index" line i)]
          [else
           (let ([j (skip-children line (+ i 1) (car path))])
             (when (or (>= j len) (char=? (string-ref line j) #\)))
               (error 'path-column "no such child" line (car path)))
             (loop j (cdr path)))]))))

  ;; The index of child k of the form whose first child is at i.
  (define (skip-children line i k)
    (cond
      [(= k 0) i]
      [else
       (let ([j (skip-datum line i)])
         (unless (and (< j (string-length line)) (char=? (string-ref line j) #\space))
           (error 'skip-children "no such child" line k))
         (skip-children line (+ j 1) (- k 1)))]))

  ;; The index after the datum at i: a list, a string, #vu8(…) or an
  ;; atom.
  (define (skip-datum line i)
    (let ([len (string-length line)])
      (cond
        [(>= i len) i]
        [(char=? (string-ref line i) #\() (skip-list line i)]
        [(char=? (string-ref line i) #\") (skip-string line i)]
        [(and (char=? (string-ref line i) #\#) (< (+ i 4) len)
              (string=? (substring line i (+ i 5)) "#vu8("))
         (skip-list line (+ i 4))]
        [else
         (let loop ([j i])
           (if (or (>= j len)
                   (char=? (string-ref line j) #\space)
                   (char=? (string-ref line j) #\)))
               j
               (loop (+ j 1))))])))

  ;; The index after the ) that closes the ( at i.
  (define (skip-list line i)
    (let ([len (string-length line)])
      (let loop ([j (+ i 1)] [depth 1])
        (cond
          [(>= j len) (error 'skip-list "unclosed (" line i)]
          [(char=? (string-ref line j) #\() (loop (+ j 1) (+ depth 1))]
          [(char=? (string-ref line j) #\))
           (if (= depth 1) (+ j 1) (loop (+ j 1) (- depth 1)))]
          [(char=? (string-ref line j) #\") (loop (skip-string line j) depth)]
          [else (loop (+ j 1) depth)]))))

  ;; The index after the string whose " is at i. A \ escapes the next
  ;; character (\" and \\ included).
  (define (skip-string line i)
    (let ([len (string-length line)])
      (let loop ([j (+ i 1)])
        (cond
          [(>= j len) (error 'skip-string "unterminated string" line i)]
          [(char=? (string-ref line j) #\\) (loop (+ j 2))]
          [(char=? (string-ref line j) #\") (+ j 1)]
          [else (loop (+ j 1))]))))

  ;;; Writing atoms

  ;; The writers of §6.1's atoms, the other way round from the readers
  ;; above. No write or display, and no symbols: Chez's escapes are not
  ;; ours, and its hex digits are uppercase.

  ;; Up to here an int is written with put-digits!; bigger ones with
  ;; number->string. Hand digits skip number->string's format call and
  ;; its new string port, and ints are on the hot path (every serial).
  ;; Not measured alone; print is 1.2-1.9x the baseline in
  ;; spikes/core-size/README.md.
  (define small-int-limit (expt 10 18))

  ;; The digits of n >= 0.
  (define (put-digits! out n)
    (when (>= n 10) (put-digits! out (quotient n 10)))
    (put-char out (integer->char (+ (char->integer #\0) (remainder n 10)))))

  ;; Writes an int field: decimal, - sign. n must be an exact integer.
  (define (put-int! out n)
    (unless (and (exact? n) (integer? n))
      (error 'put-int! "not an exact integer" n))
    (cond
      [(< (abs n) small-int-limit)
       (when (< n 0) (put-char out #\-))
       (put-digits! out (abs n))]
      [else (put-string out (number->string n))]))

  ;; Writes a number field: an integer, or N/D (sign on N). n must be
  ;; exact: a flonum has no spelling.
  (define (put-number! out n)
    (unless (exact? n) (error 'put-number! "not an exact number" n))
    (cond
      [(integer? n) (put-int! out n)]
      [else
       (put-int! out (numerator n))
       (put-char out #\/)
       (put-int! out (denominator n))]))

  (define hex-digits "0123456789abcdef")

  ;; The lowercase hex digits of n >= 0, no leading zero.
  (define (put-hex! out n)
    (when (>= n 16) (put-hex! out (quotient n 16)))
    (put-char out (string-ref hex-digits (remainder n 16))))

  ;; Writes c as it goes inside a string.
  (define (put-string-char! out c)
    (case c
      [(#\") (put-string out "\\\"")]
      [(#\\) (put-string out "\\\\")]
      [(#\newline) (put-string out "\\n")]
      [(#\tab) (put-string out "\\t")]
      [else
       (cond
         [(plain-char? c) (put-char out c)]
         [else
          (put-string out "\\x")
          (put-hex! out (char->integer c))
          (put-char out #\;)])]))

  ;; Is every character of s a plain-char?
  (define (plain-string? s)
    (let ([len (string-length s)])
      (let loop ([i 0])
        (cond
          [(= i len) #t]
          [(plain-char? (string-ref s i)) (loop (+ i 1))]
          [else #f]))))

  ;; Writes a string with §6.1's escapes.
  (define (put-string-atom! out s)
    (put-char out #\")
    (if (plain-string? s)
        (put-string out s)
        (string-for-each (lambda (c) (put-string-char! out c)) s))
    (put-char out #\"))

  ;; Writes #t or #f. b must be a boolean.
  (define (put-bool! out b)
    (cond
      [(eq? b #t) (put-string out "#t")]
      [(eq? b #f) (put-string out "#f")]
      [else (error 'put-bool! "not a boolean" b)]))

  ;; Writes #vu8(B …), decimal bytes.
  (define (put-bytes! out bv)
    (let ([len (bytevector-length bv)])
      (put-string out "#vu8(")
      (let loop ([i 0])
        (when (< i len)
          (when (> i 0) (put-char out #\space))
          (put-digits! out (bytevector-u8-ref bv i))
          (loop (+ i 1))))
      (put-char out #\))))

  ;;; Format line

  ;; The only place that knows the head and the version, and that
  ;; makes or takes apart a core:vhc-core.

  ;; The head of the format line, as text.
  (define format-head-text "vhc-core")

  ;; The head of the format line, as a symbol.
  (define format-head (string->symbol format-head-text))

  ;; The format version this reader reads and the printer writes.
  (define format-version 1)

  ;; Reads the format line's form, (vhc-core 1).
  (define (read-format! cur)
    (let* ([col (cursor-col cur)]
           [head (open-head! cur)])
      (unless (eq? head format-head)
        (fail! cur col (format "expected the format line (~a ~a)"
                               format-head format-version)))
      (next-field! cur head)
      (let* ([vcol (cursor-col cur)]
             [v (read-int! cur)])
        (unless (= v format-version)
          (fail! cur vcol (format "unsupported format version ~a (expected ~a)"
                                  v format-version)))
        (close-form! cur head)
        (core:make-vhc-core v))))

  ;; Writes (vhc-core V).
  (define (put-format-form! out v)
    (put-char out #\()
    (put-string out format-head-text)
    (put-char out #\space)
    (put-int! out v)
    (put-char out #\)))

  ;; Writes the format line's form fmt as it is, whatever its version.
  (define (put-format! out fmt)
    (put-format-form! out (core:vhc-core-version fmt)))

  ;; Writes the format line of this printer, (vhc-core 1), with no LF.
  (define (put-format-line! out)
    (put-format-form! out format-version)))
