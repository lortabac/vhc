;;; The --pretty layout of Core text: one canonical entry line, indented
;;; for humans. It works on the text only, not on the schema. Its output
;;; is never compared with anything (spec §6.1).
(library (vhc core pretty)
  (export pretty-entry pretty-width)
  (import (chezscheme))

  #| Note [Pretty layout]

  The rule is the one of datum->text in (checker dump), so the project
  has one layout:

  - a list fits when its indent plus its flat width is at most the
    width (the )s after it are not counted). Then it stays on one line;
  - else the head and the atoms right after it stay on the ( line, and
    each other item goes on its own line at indent + 2;
  - a list with no leading atom, like a binder list ((id …) (id …)),
    keeps its first item on the ( line and the others go under it, at
    indent + 1;
  - the ) goes on the line of the last item.

  An atom is a symbol, a number, a string, #t/#f, #vu8(…) or ().
  Canonical text is its own flat form, so the flat width of a list is
  just the length of its text.

  Each line break takes the place of exactly one space of the input
  (there is never a break right after a (). So putting one space back
  for each LF and its indent gives back the canonical line. The tests
  use this.

  The output grows with indent x lines, so it is quadratic in the
  nesting: a nest of 3000 lets (500 KB) gives about 100 MB. Not for
  big modules.
  |#

  ;; The width of --pretty: the same as (checker dump).
  (define pretty-width 90)

  ;;; Scanning

  ;; The end (index after the last character) of the token at each
  ;; token start of line. A list's token is the whole list. Other
  ;; indexes hold 0.
  (define (token-ends line)
    (let* ([len (string-length line)]
           [ends (make-vector len 0)])
      ;; The index after the atom that starts at i. A ( inside an atom
      ;; is unbalanced text.
      (define (atom-end i)
        (cond
          [(= i len) i]
          [(char=? (string-ref line i) #\space) i]
          [(char=? (string-ref line i) #\)) i]
          [(char=? (string-ref line i) #\() (error 'token-ends "unbalanced text" line)]
          [else (atom-end (+ i 1))]))
      ;; The index after the string whose " is at i - 1.
      (define (string-end i)
        (cond
          [(>= i len) (error 'token-ends "unterminated string" line)]
          [(char=? (string-ref line i) #\") (+ i 1)]
          [(char=? (string-ref line i) #\\) (string-end (+ i 2))]
          [else (string-end (+ i 1))]))
      ;; The index after the ) at or after i.
      (define (close-end i)
        (cond
          [(>= i len) (error 'token-ends "unbalanced text" line)]
          [(char=? (string-ref line i) #\)) (+ i 1)]
          [else (close-end (+ i 1))]))
      (define (bytes-at? i)
        (and (<= (+ i 5) len) (string=? (substring line i (+ i 5)) "#vu8(")))
      ;; opens: the indexes of the ( not closed yet.
      (let loop ([i 0] [opens '()])
        (cond
          [(= i len)
           (unless (null? opens) (error 'token-ends "unbalanced text" line))
           ends]
          [else
           (let ([c (string-ref line i)])
             (cond
               [(char=? c #\space) (loop (+ i 1) opens)]
               [(char=? c #\()
                (loop (+ i 1) (cons i opens))]
               [(char=? c #\))
                (when (null? opens) (error 'token-ends "unbalanced text" line))
                (vector-set! ends (car opens) (+ i 1))
                (loop (+ i 1) (cdr opens))]
               [else
                (let ([end (cond
                             [(char=? c #\") (string-end (+ i 1))]
                             [(bytes-at? i) (close-end (+ i 5))]
                             [else (atom-end i)])])
                  (vector-set! ends i end)
                  (loop end opens))]))]))))

  ;;; Layout

  ;; Writes a LF and n spaces.
  (define (put-break! out n)
    (newline out)
    (let loop ([k 0])
      (when (< k n)
        (put-char out #\space)
        (loop (+ k 1)))))

  ;; Writes the token of line from i to end.
  (define (put-token! out line i end)
    (put-string out line i (- end i)))

  ;; Is the token at i a list with items?
  (define (list-at? line ends i)
    (and (char=? (string-ref line i) #\()
         (> (vector-ref ends i) (+ i 2))))

  ;; The starts of the items of the list at i.
  (define (item-starts line ends i)
    (let loop ([j (+ i 1)])
      (if (char=? (string-ref line j) #\))
          '()
          (let ([end (vector-ref ends j)])
            (cons j (loop (if (char=? (string-ref line end) #\space) (+ end 1) end)))))))

  ;; The items that are atoms at the start of items, and the others.
  (define (split-atoms line ends items)
    (let loop ([xs items] [atoms '()])
      (cond
        [(and (pair? xs) (not (list-at? line ends (car xs))))
         (loop (cdr xs) (cons (car xs) atoms))]
        [else (values (reverse atoms) xs)])))

  ;; Writes the token at i, which starts at column indent. See Note
  ;; [Pretty layout].
  (define (put-node! out line ends i indent width)
    (let ([end (vector-ref ends i)])
      (cond
        [(or (not (list-at? line ends i)) (<= (+ indent (- end i)) width))
         (put-token! out line i end)]
        [else
         (let-values ([(atoms more) (split-atoms line ends (item-starts line ends i))])
           (put-char out #\()
           (cond
             [(null? atoms)
              (put-node! out line ends (car more) (+ indent 1) width)
              (for-each (lambda (j)
                          (put-break! out (+ indent 1))
                          (put-node! out line ends j (+ indent 1) width))
                        (cdr more))]
             [else
              ;; The atoms with their single spaces, as they are.
              (let ([last (list-ref atoms (- (length atoms) 1))])
                (put-token! out line (+ i 1) (vector-ref ends last)))
              (for-each (lambda (j)
                          (put-break! out (+ indent 2))
                          (put-node! out line ends j (+ indent 2) width))
                        more)])
           (put-char out #\)))])))

  ;; Writes line, the canonical text of one entry, laid out for width,
  ;; with a final LF. Raises an error on text that is not balanced.
  (define (pretty-entry out line width)
    (let ([ends (token-ends line)])
      (unless (and (> (string-length line) 0)
                   (= (vector-ref ends 0) (string-length line)))
        (error 'pretty-entry "not one entry" line))
      (put-node! out line ends 0 0 width)
      (newline out))))
