;;; Tests for (code-explorer chr-read): the tokens of a `.chr` text with
;;; their positions, its sentences, and atom-name (spec §6.1). Every case is
;;; a string in this file: a fixture under tests/fixtures/ would move the
;;; goldens.
;;;
;;; One check per bullet of §6.1, then the model's own shapes (the corpus's
;;; hardest lines, as data), then the four errors, then a pass over every
;;; tracked `.chr` file.
;;;
;;; Everything is local to the let: run.ss loads every test file into one
;;; process, so a top-level define here would shadow another file's.
(import (chezscheme) (code-explorer chr-read) (code-explorer text)
        (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_chr) cr:))

(let ()

  ;;; Views. A token is a record, so the checks compare its four fields, and
  ;;; a kind compares as the symbol the generated library defines.

  (define (token-view tok)
    (list (cr:token-kind tok) (cr:token-text tok)
          (cr:token-line tok) (cr:token-col tok)))

  ;; An item as the checks compare it: its text, a leaf's quoted flag, and a
  ;; group's brackets around its items.
  (define (item-view item)
    (match item
      [(cr:leaf tok quoted) (list 'leaf (cr:token-text tok) quoted)]
      [(cr:group open items close)
       (list 'group (cr:token-text open) (map item-view items)
             (cr:token-text close))]))

  ;; An item of an expected sentence, and one of a group's items: the same
  ;; shape item-view gives, built a word at a time, so that a long expected
  ;; sentence stays readable. They are expectations and not the schema's
  ;; constructors, hence the names.
  (define (expected-leaf text) (list 'leaf text #f))
  (define (expected-quoted-leaf text) (list 'leaf text #t))
  (define (expected-group open items close) (list 'group open items close))

  ;; A run of unquoted leaves: most expected sentences are runs of atoms and
  ;; operators, and (leaves "f" "a") says so in one line.
  (define (leaves . texts) (map expected-leaf texts))

  ;; The tokens of a text, or ('error reason line col) instead of raising: a
  ;; reader that raises crashes the whole test file, and run.ss counts a
  ;; crash, not a check.
  (define (tokens-of text)
    (match (read-chr text)
      [(cr:read_ok tokens _) (map token-view tokens)]
      [(cr:read_failed (cr:read_error reason line col))
       (list 'error reason line col)]))

  ;; The sentence views of a text, and the same ('error …) for one that does
  ;; not read.
  (define (sentences-of text)
    (match (read-chr text)
      [(cr:read_ok _ sentences) (map (lambda (s) (map item-view (cr:sentence-items s)))
                                     sentences)]
      [(cr:read_failed (cr:read_error reason line col))
       (list 'error reason line col)]))

  ;; The tokens of a text that reads, and its kinds and texts alone: for the
  ;; checks that are about one of the two.
  (define (tokens-read text)
    (match (read-chr text)
      [(cr:read_ok tokens _) tokens]
      [(cr:read_failed _) '()]))

  (define (kinds-of text) (map cr:token-kind (tokens-read text)))
  (define (texts-of text) (map cr:token-text (tokens-read text)))

  ;; The token views of text that are of kind: for the checks that are about
  ;; every number or every comment of a text.
  (define (views-of-kind text kind)
    (filter (lambda (view) (eq? (car view) kind)) (tokens-of text)))

  ;; The source name of the first atom token of text, or 'no-atom: what
  ;; §6.2 and §6.4 read a quoted atom's name through.
  (define (atom-name-of text)
    (match (read-chr text)
      [(cr:read_ok (cons tok _) _) (atom-name tok)]
      [(cr:read_ok _ _) 'no-atom]
      [(cr:read_failed _) 'failed]))

  ;; The texts of the leaves of a list of items, in order, once each: a group
  ;; adds its own two brackets. leaves-agree? is the comparison this serves.
  (define (leaf-texts items acc)
    (cond
      [(null? items) acc]
      [else
       (match (car items)
         [(cr:leaf tok _)
          (leaf-texts (cdr items) (cons (cr:token-text tok) acc))]
         [(cr:group open contents close)
          (leaf-texts (cdr items)
                      (cons (cr:token-text close)
                            (leaf-texts contents
                                        (cons (cr:token-text open) acc))))])]))

  ;; The texts every leaf should spell, in file order: the tokens that are no
  ;; comment and no clause end.
  (define (leaf-token-texts tokens)
    (map cr:token-text
         (filter (lambda (tok)
                   (not (or (cr:line_comment? (cr:token-kind tok))
                            (cr:clause_end? (cr:token-kind tok)))))
                 tokens)))

  ;; Do the sentences' leaves spell the tokens, in order, once each?
  (define (leaves-agree? tokens sentences)
    (equal? (leaf-token-texts tokens)
            (reverse (fold-left (lambda (acc s)
                                  (leaf-texts (cr:sentence-items s) acc))
                                '() sentences))))

  ;; The same over a hand-written text, and #f for a text that does not read.
  (define (text-leaves-agree? text)
    (match (read-chr text)
      [(cr:read_ok tokens sentences) (leaves-agree? tokens sentences)]
      [(cr:read_failed _) #f]))

  ;; Does atom-name of tok agree with the leaf's quoted flag? A quoted atom's
  ;; text keeps its quotes, so its name differs from it; an unquoted atom's
  ;; name is its text. A leaf that is no atom has no name of its own, and
  ;; atom-name gives its text back.
  (define (atom-name-agrees? tok quoted)
    (if (cr:atom? (cr:token-kind tok))
        (if quoted
            (not (string=? (atom-name tok) (cr:token-text tok)))
            (string=? (atom-name tok) (cr:token-text tok)))
        #t))

  ;; The atom leaves of a list of items that break that pair, as
  ;; (text name quoted): the invariant T03 and T05 rely on (§6.1, §6.4).
  (define (atom-name-disagreements items acc)
    (cond
      [(null? items) acc]
      [else
       (match (car items)
         [(cr:leaf tok quoted)
          (atom-name-disagreements
           (cdr items)
           (if (atom-name-agrees? tok quoted)
               acc
               (cons (list (cr:token-text tok) (atom-name tok) quoted) acc)))]
         [(cr:group open contents close)
          (atom-name-disagreements (cdr items)
                                   (atom-name-disagreements contents acc))])]))

  ;;; The corpus pass (spec §12, D41): every tracked .chr file, read once

  ;; The tracked paths, git's answer: the corpus pass sees the repo, not a
  ;; list a test kept. build/ is there: explorer-test depends on
  ;; explorer-build.
  (define (tracked-paths!)
    (let ([status (system (string-append
                           "git -c core.quotePath=false ls-files > "
                           "build/explorer-chr-files.txt"))])
      (if (= 0 status)
          (filter (lambda (path) (> (string-length path) 0))
                  (split-lines
                   (read-file->string "build/explorer-chr-files.txt")))
          '())))

  ;; Does path name a YCHR file?
  (define (chr-path? path)
    (let ([len (string-length path)])
      (and (>= len 4) (string=? (substring path (- len 4) len) ".chr"))))

  ;; The line at n of lines (1-based), or "" when there is none.
  (define (line-at lines n)
    (if (and (>= n 1) (<= n (length lines))) (list-ref lines (- n 1)) ""))

  ;; Is text at position col of line? col is 1-based and counts characters,
  ;; which is what the page draws.
  (define (text-at? line text col)
    (let ([len (string-length line)] [n (string-length text)])
      (and (>= col 1)
           (<= (+ (- col 1) n) len)
           (string=? (substring line (- col 1) (+ (- col 1) n)) text))))

  ;; Does the token's text run over more than one line? A string may, and no
  ;; line of a page holds it whole.
  (define (crosses-line? tok)
    (some? (char-index #\newline (cr:token-text tok))))

  ;; The first token of a file that is not the source at its position, as
  ;; (line col text), or '() when every one is. This is the only check that
  ;; can catch an off-by-one in the column count: a `\r`, a tab, a `→`.
  (define (first-bad-position lines tokens)
    (let loop ([rest tokens])
      (cond
        [(null? rest) '()]
        [else
         (let ([tok (car rest)])
           (if (or (crosses-line? tok)
                   (text-at? (line-at lines (cr:token-line tok))
                             (cr:token-text tok)
                             (cr:token-col tok)))
               (loop (cdr rest))
               (list (cr:token-line tok) (cr:token-col tok) (cr:token-text tok))))])))

  ;; What one tracked file gave the pass: whether the read raised, the
  ;; failure's reason and position (or '()), its token, sentence and line
  ;; counts, the first token that is not at its position (or '()), whether
  ;; the sentences disagree with the tokens, and the atom leaves whose name
  ;; and flag disagree. Every read is inside the guard, so a raise is a value
  ;; with the path in it, not the end of the pass (D41).
  (define (corpus-read path)
    (guard (c [else (values #t '() 0 0 0 '() #f '())])
      (let* ([text (read-file->string path)]
             [lines (split-lines text)])
        (match (read-chr text)
          [(cr:read_failed (cr:read_error reason line col))
           (values #f (list reason line col) 0 0 (length lines) '() #f '())]
          [(cr:read_ok tokens sentences)
           (values #f '()
                   (length tokens) (length sentences) (length lines)
                   (first-bad-position lines tokens)
                   (not (leaves-agree? tokens sentences))
                   (fold-left (lambda (acc s)
                                (atom-name-disagreements (cr:sentence-items s) acc))
                              '() sentences))]))))

  (define corpus-files (filter chr-path? (tracked-paths!)))
  (define raises '())
  (define failures '())
  (define empties '())
  (define bad-positions '())
  (define bad-leaves '())
  (define bad-atom-names '())
  (define corpus-lines 0)
  (define corpus-tokens 0)
  (define corpus-sentences 0)

  ;; The pass over every tracked .chr file, run here and nowhere else. It is
  ;; a definition and not a bare expression: a let body defines before it
  ;; checks, so everything the checks read has to be defined first.
  (define corpus-count
    (begin
      (for-each
       (lambda (path)
         (let-values ([(crashed? failure tokens sentences lines bad-position
                         bad-leaf atom-flags)
                       (corpus-read path)])
           (set! corpus-lines (+ corpus-lines lines))
           (set! corpus-tokens (+ corpus-tokens tokens))
           (set! corpus-sentences (+ corpus-sentences sentences))
           (when crashed? (set! raises (cons path raises)))
           (unless (null? failure)
             (set! failures (cons (cons path failure) failures)))
           (when (or (= tokens 0) (= sentences 0))
             (set! empties (cons path empties)))
           (unless (null? bad-position)
             (set! bad-positions (cons (cons path bad-position) bad-positions)))
           (when bad-leaf (set! bad-leaves (cons path bad-leaves)))
           (unless (null? atom-flags)
             (set! bad-atom-names (cons (cons path atom-flags) bad-atom-names)))))
       corpus-files)
      (length corpus-files)))

  ;;; The two fixtures broken on purpose (§3, D22, G8)

  ;; What the corpus pass must find and nothing else: the path, the reason
  ;; and the line the bad token or bracket starts on. The column the reader
  ;; also gives is no part of it: the errors above pin that, on texts that
  ;; do not move when a fixture gains a line.
  ;; The order is reverse `git ls-files` order, because the pass conses its
  ;; failures as it walks the corpus.
  (define expected-failures
    (list (cons "code-explorer/tests/fixtures/tree/nested/broken.chr"
                (list cr:unclosed_bracket 3))
          (cons "code-explorer/tests/fixtures/tree/nested/broken-string.chr"
                (list cr:unterminated_string 3))))

  ;; A corpus failure as the list above holds it: the path, the reason and
  ;; the line, with the column dropped.
  (define (failure-view failure)
    (cons (car failure) (list-head (cdr failure) 2)))

  ;; Is path one of the two broken on purpose?
  (define (expected-failure? path)
    (some? (memp (lambda (failure) (string=? path (car failure)))
                 expected-failures)))

  ;;; Comments (spec §6.1, "Comments")

  (check-equal! "chr-read: a comment runs from its % to the end of the line"
                (list (list cr:atom "foo" 1 1)
                      (list cr:line_comment "% bar" 1 5)
                      (list cr:atom "baz" 2 1))
                (tokens-of "foo % bar\nbaz"))

  ;; A comment is a token and no item, so a file of one comment is no
  ;; sentence at all.
  (check-equal! "chr-read: a file of one comment has a token and no sentence"
                (list (list (list cr:line_comment "% only" 1 1)) '())
                (list (tokens-of "% only\n") (sentences-of "% only\n")))

  ;; A `%` between two arguments is invisible to the sentence: one sentence,
  ;; two items, and the comment a token of its own.
  (check-equal! "chr-read: a comment inside brackets is no item and no break"
                (list (list (list (expected-leaf "f")
                                  (expected-group "(" (leaves "a" "," "b") ")")))
                      8)
                (list (sentences-of "f(a,\n  % why\n  b).")
                      (length (tokens-read "f(a,\n  % why\n  b)."))))

  ;; There are no block comments: `#| x |#` is five tokens of the ordinary
  ;; kinds.
  (check-equal! "chr-read: #| is no block comment"
                (list (list cr:operator cr:bar cr:atom cr:bar cr:operator)
                      (list "#" "|" "x" "|" "#"))
                (list (kinds-of "#| x |#") (texts-of "#| x |#")))

  ;; A quote and a `%` inside a string or a comment are text, not delimiters.
  (check-equal! "chr-read: a % inside a string is text"
                (list (list cr:string_lit "\"a % b\"" 1 1)
                      (list cr:line_comment "% c" 1 9))
                (tokens-of "\"a % b\" % c"))
  (check-equal! "chr-read: an apostrophe inside a comment is text"
                (list (list cr:line_comment "% it's" 1 1)
                      (list cr:atom "x" 2 1))
                (tokens-of "% it's\nx"))

  ;; A CRLF file: (code-explorer text)'s split-lines drops the \r, so a
  ;; comment that kept it would be one character longer than the line a page
  ;; draws it on, and §4.3's markup would substring past the line's end.
  (check-equal! "chr-read: a comment stops at the \r of a CRLF line end"
                (list (list (list cr:line_comment "% c" 1 7))
                      (list (list cr:atom "f" 1 1) (list cr:atom "a" 1 3)
                            (list cr:atom "x" 2 1)))
                (list (views-of-kind "f(a). % c\r\nx." cr:line_comment)
                      (views-of-kind "f(a). % c\r\nx." cr:atom)))

  ;; A comment leaves the token before it where it was, since it is no token
  ;; of a parser's: the `,` here is what makes the `-3` a number.
  (check-equal! "chr-read: a comment does not change the token before it"
                (list (list cr:atom "x" 1 1)
                      (list cr:comma "," 1 2)
                      (list cr:line_comment "% c" 1 3)
                      (list cr:number_lit "-3" 2 1)
                      (list cr:clause_end "." 2 3))
                (tokens-of "x,% c\n-3."))

  ;;; Numbers (spec §6.1, "Numbers")

  (check-equal! "chr-read: an integer, a float and a padded integer"
                (list (list cr:number_lit "12" 1 1)
                      (list cr:number_lit "1.5" 1 4)
                      (list cr:number_lit "007" 1 8))
                (tokens-of "12 1.5 007"))

  ;; The sign of a number is the one lookbehind in the scanner (the reader's
  ;; Note [The sign of a number]): a `-` at a term position takes the digits
  ;; after it.
  (check-equal! "chr-read: -3 at the start of a file is one number"
                (list (list cr:number_lit "-3" 1 1))
                (tokens-of "-3"))
  (check-equal! "chr-read: a - after an atom is an operator"
                (list (list cr:atom "x" 1 1)
                      (list cr:operator "-" 1 3)
                      (list cr:number_lit "3" 1 5))
                (tokens-of "x - 3"))
  (check-equal! "chr-read: a - with no space after an atom is an operator"
                (list (list cr:atom "x" 1 1)
                      (list cr:operator "-" 1 2)
                      (list cr:number_lit "3" 1 3))
                (tokens-of "x-3"))
  ;; `is` is an atom: §6.1's kinds have no keyword, so the token before the
  ;; `-` is no operator and the sign is not the number's. YCHR, where `is`
  ;; is an infix operator, reads this as one negative number; nothing of
  ;; §6.2 or §6.4 reads a number, and the drawn bytes are the same either
  ;; way.
  (check-equal! "chr-read: a - after the atom `is` is an operator"
                (list cr:variable cr:atom cr:operator cr:number_lit)
                (kinds-of "S is -1"))
  (check-equal! "chr-read: a - after an operator takes the number"
                (list (list cr:variable "A" 1 1)
                      (list cr:operator "=" 1 3)
                      (list cr:number_lit "-1.5" 1 5))
                (tokens-of "A = -1.5"))
  ;; And at the other term positions: after an open bracket, a `,`, a `|` or
  ;; a clause end. One number each, at its own column.
  (check-equal! "chr-read: the sign takes a number at every term position"
                (list (list (list cr:number_lit "-3" 1 3))
                      (list (list cr:number_lit "-3" 1 3))
                      (list (list cr:number_lit "-3" 1 3))
                      (list (list cr:number_lit "-3" 1 4)))
                (list (views-of-kind "f(-3)" cr:number_lit)
                      (views-of-kind "x,-3" cr:number_lit)
                      (views-of-kind "x|-3" cr:number_lit)
                      (views-of-kind "a. -3" cr:number_lit)))

  (check-equal! "chr-read: a.b is no float"
                (list (list cr:atom "a" 1 1)
                      (list cr:clause_end "." 1 2)
                      (list cr:atom "b" 1 3))
                (tokens-of "a.b"))

  (check-equal! "chr-read: 1. is a number and a clause end"
                (list (list cr:number_lit "1" 1 1)
                      (list cr:clause_end "." 1 2))
                (tokens-of "1."))
  (check-equal! "chr-read: 1.5.6 is a number, an end and a number"
                (list (list cr:number_lit "1.5" 1 1)
                      (list cr:clause_end "." 1 4)
                      (list cr:number_lit "6" 1 5))
                (tokens-of "1.5.6"))

  ;; No hex, no exponent, no char literal: each is the tokens of what it is
  ;; spelled of.
  (check-equal! "chr-read: #x1f is a # and an atom"
                (list (list cr:operator "#" 1 1)
                      (list cr:atom "x1f" 1 2))
                (tokens-of "#x1f"))
  (check-equal! "chr-read: 1e3 is a number and an atom"
                (list (list cr:number_lit "1" 1 1)
                      (list cr:atom "e3" 1 2))
                (tokens-of "1e3"))
  (check-equal! "chr-read: 0'c' is a number and a quoted atom"
                (list (list (list cr:number_lit "0" 1 1)
                            (list cr:atom "'c'" 1 2))
                      (list (list (expected-leaf "0") (expected-quoted-leaf "'c'"))))
                (list (tokens-of "0'c'") (sentences-of "0'c'")))

  ;; The operator run wins over the number rule: `--->` is one operator.
  (check-equal! "chr-read: ---> is one operator"
                (list (list cr:operator "--->" 1 1))
                (tokens-of "--->"))

  ;;; Strings (spec §6.1, "Strings")

  (check-equal! "chr-read: an escaped quote does not close a string"
                (list (list cr:string_lit "\"a\\\"b\"" 1 1))
                (tokens-of "\"a\\\"b\""))
  (check-equal! "chr-read: an escaped backslash does not close a string"
                (list (list cr:string_lit "\"a\\\\\"" 1 1))
                (tokens-of "\"a\\\\\""))
  (check-equal! "chr-read: a backslash-n is two source characters"
                (list (list cr:string_lit "\"a\\nb\"" 1 1))
                (tokens-of "\"a\\nb\""))

  ;; A real newline inside a string is one token, at its first line, whose
  ;; text holds the newline: the one place a YCHR token crosses a line.
  (check-equal! "chr-read: a real newline inside a string keeps one token"
                (list (list cr:string_lit "\"a\nb\"" 1 1)
                      (list cr:atom "x" 2 4))
                (tokens-of "\"a\nb\" x"))

  ;; Any other \c is c, in a string and in a quoted atom; atom-name is the
  ;; only place the second is undone.
  (check-equal! "chr-read: an unknown escape is the character it names"
                (list (list (list cr:string_lit "\"a\\qb\"" 1 1))
                      (list (list cr:atom "'a\\qb'" 1 1))
                      "aqb")
                (list (tokens-of "\"a\\qb\"")
                      (tokens-of "'a\\qb'")
                      (atom-name-of "'a\\qb'")))

  ;;; Atoms (spec §6.1, "Atoms")

  (check-equal! "chr-read: an atom is a lower-case word with _ and digits"
                (list (list cr:atom "foo" 1 1)
                      (list cr:atom "bar_baz" 1 5)
                      (list cr:atom "x2" 1 13))
                (tokens-of "foo bar_baz x2"))

  ;; A quoted atom is one token whose text keeps its quotes, and the flag §6.1
  ;; asks for is on the item.
  (check-equal! "chr-read: a quoted atom keeps its quotes and sets the flag"
                (list (list (list cr:atom "'fun'" 1 1))
                      (list (list (expected-quoted-leaf "'fun'"))))
                (list (tokens-of "'fun'") (sentences-of "'fun'")))

  (check-equal! "chr-read: atom-name takes a quoted atom's quotes off"
                (list "vhc-core" "it's" "a'b")
                (list (atom-name-of "'vhc-core'")
                      (atom-name-of "'it''s'")
                      (atom-name-of "'a\\'b'")))
  (check-equal! "chr-read: atom-name leaves an unquoted atom alone"
                "foo" (atom-name-of "foo"))

  ;; The escapes §6.1 says a quoted atom holds: \\, \n, \t, and '' for a
  ;; quote. One pair per escape, undone by atom-name and by nobody else.
  (check-equal! "chr-read: atom-name undoes a quoted atom's escapes"
                (list "a\\b" "a\nb" "a\tb" "a\\'")
                (list (atom-name-of "'a\\\\b'")
                      (atom-name-of "'a\\nb'")
                      (atom-name-of "'a\\tb'")
                      (atom-name-of "'a\\\\'''")))

  ;; Qualification is an operator and no part of a name; a capital starts a
  ;; variable.
  (check-equal! "chr-read: a:b is an atom, an operator and an atom"
                (list (list cr:atom "a" 1 1)
                      (list cr:operator ":" 1 2)
                      (list cr:atom "b" 1 3))
                (tokens-of "a:b"))
  (check-equal! "chr-read: a capital starts a variable, not an atom"
                (list (list cr:variable "Foo" 1 1))
                (tokens-of "Foo"))

  ;;; Variables (spec §6.1, "Variables")

  ;; `_` alone is a variable of its own (§6.3), and X2 resolves no variable
  ;; at all (G2): the reader says what it sees and no more.
  (check-equal! "chr-read: a capital or _ starts a variable"
                (list (list cr:variable "X" 1 1)
                      (list cr:variable "_Y" 1 3)
                      (list cr:variable "_" 1 6)
                      (list cr:variable "Z" 1 8))
                (tokens-of "X _Y _ Z"))

  ;;; Operators (spec §6.1, "Operators")

  ;; The longest run of the sixteen characters, each of these one token.
  (check-equal! "chr-read: every operator character and run is an operator"
                (list (make-list 22 cr:operator)
                      (list ":-" "::" "--->" "<=>" "==>" "->" "\\" "=" "==" "=<"
                            ">=" "+" "-" "*" "/" "#" "@" "^" "~" "!" "&" "?"))
                (list (kinds-of
                       ":- :: ---> <=> ==> -> \\ = == =< >= + - * / # @ ^ ~ ! & ?")
                      (texts-of
                       ":- :: ---> <=> ==> -> \\ = == =< >= + - * / # @ ^ ~ ! & ?")))

  ;; `,`, `|` and `;` are kinds of their own (spec §6.1), and each ends an
  ;; operator run.
  (check-equal! "chr-read: , | and ; are kinds of their own"
                (list (list cr:comma cr:bar cr:semicolon))
                (list (kinds-of ",|;")))
  (check-equal! "chr-read: a separator ends an operator run"
                (list (list cr:operator cr:comma cr:bar cr:semicolon)
                      (list "=" "," "|" ";"))
                (list (kinds-of "=,|;") (texts-of "=,|;")))

  (check-equal! "chr-read: . is no operator"
                (list (list cr:operator "=" 1 1)
                      (list cr:clause_end "." 1 2))
                (tokens-of "=."))

  ;;; The clause end (spec §6.1, "A . ends a clause")

  ;; The clause end is a token and no item, and it splits the sentences.
  (check-equal! "chr-read: two sentences and four tokens"
                (list (list (list (expected-leaf "f")) (list (expected-leaf "g")))
                      (list (list cr:atom "f" 1 1)
                            (list cr:clause_end "." 1 2)
                            (list cr:atom "g" 1 4)
                            (list cr:clause_end "." 1 5)))
                (list (sentences-of "f. g.") (tokens-of "f. g.")))
  (check-equal! "chr-read: a . with no space after it ends a clause"
                (list (list (expected-leaf "f")) (list (expected-leaf "g")))
                (sentences-of "f.g"))
  (check-equal! "chr-read: the . of a float ends no clause"
                (list (list (expected-leaf "1.5")))
                (sentences-of "1.5."))
  (check-equal! "chr-read: a . after a group ends its sentence"
                (list (append (leaves "f")
                              (list (expected-group "(" (leaves "a") ")"))))
                (sentences-of "f(a)."))
  (check-equal! "chr-read: a . inside a quoted atom or a string is text"
                (list (list (list (expected-quoted-leaf "'a.b'")))
                      (list (list (expected-leaf "\"a.b\""))))
                (list (sentences-of "'a.b'") (sentences-of "\"a.b\"")))

  ;; A `.` inside an open bracket is not YCHR's, which rejects the file: the
  ;; reader drops it rather than end a level at a token that is no bracket
  ;; (the reader's place-item!). This pins the drop, so that a change to it
  ;; is a decision and not a silence.
  (check-equal! "chr-read: the . inside a bracket is dropped"
                (list (append (leaves "f")
                              (list (expected-group "(" (leaves "a" "b") ")"))))
                (sentences-of "f(a. b)."))

  ;;; Keywords and the quoted flag (spec §6.1, last bullet)

  ;; §6.1's kinds have no keyword: `is`, `when`, `fun` and `end` are atoms,
  ;; and what a quoted atom is not is the whole of the rule.
  (check-equal! "chr-read: the word operators are atoms, all unquoted"
                (list (make-list 9 cr:atom)
                      (list "is" "when" "mod" "div" "rem" "fun" "end" "requiring"
                            "refining"))
                (list (kinds-of "is when mod div rem fun end requiring refining")
                      (texts-of "is when mod div rem fun end requiring refining")))
  (check-equal! "chr-read: a quoted keyword is no keyword"
                (list (list (expected-quoted-leaf "'is'")))
                (sentences-of "'is'"))

  ;; The case §6.1 ends on, and the one §6.4's make-… names rest on: a quoted
  ;; `fun` with a bracketed argument list is a term, not a lambda.
  (let ([param (expected-group "(" (leaves "var") ")")])
    (check-equal! "chr-read: 'fun'(...) is a quoted leaf and one group"
                  (list (append (list (expected-quoted-leaf "'fun'"))
                                (list (expected-group
                                       "(" (append (leaves "params" "::" "list")
                                                   (list param)
                                                   (leaves "," "body" "::" "expr"))
                                       ")"))))
                  (sentences-of "'fun'(params :: list(var), body :: expr)")))

  ;; Four of YCHR's fourteen prefix words are here (chr_type, opaque_type,
  ;; function, chr_constraint) and two directive heads that are no operator
  ;; (module, use_module): all six are atoms.
  (check-equal! "chr-read: the directive words are atoms"
                (list (list cr:atom cr:atom cr:atom cr:atom cr:atom cr:atom))
                (list (kinds-of
                       "chr_type opaque_type module use_module chr_constraint function")))

  ;;; The model's own shapes: the corpus's hardest lines, as data

  ;; tests/unit/chr/shapes.chr's `shape`: one sentence, and the second
  ;; constructor's fields in one group of seven items.
  (check-equal! "chr-read: shapes.chr's shape is one sentence"
                (list (append (leaves ":-" "chr_type" "shape" "--->" "dot" ";"
                                      "circle")
                              (list (expected-group
                                     "(" (leaves "center" "::" "point" "," "r"
                                                 "::" "int")
                                     ")"))))
                (sentences-of
                 ":- chr_type shape ---> dot ; circle(center :: point, r :: int)."))

  ;; An export list is a group of groups, and `fun f/2` is three leaves of it.
  (check-equal! "chr-read: a module's export list is a group of groups"
                (list (append (leaves ":-" "module")
                              (list (expected-group
                                     "(" (append (leaves "m" ",")
                                                 (list
                                                  (expected-group
                                                   "[" (append
                                                        (leaves "type")
                                                        (list
                                                         (expected-group
                                                          "(" (leaves "t" "/" "0") ")"))
                                                        (leaves "," "c" "/" "1" ",")
                                                        (leaves "fun" "f" "/" "2"))
                                                   "]")))
                                     ")"))))
                (sentences-of ":- module(m, [type(t/0), c/1, fun f/2])."))

  ;; A function declaration is a comma chain of groups, and `g()` is a group
  ;; with no items.
  (let ([one (expected-group "(" (leaves "A") ")")]
        [none (expected-group "(" '() ")")])
    (check-equal! "chr-read: a function declaration is two groups"
                  (list (append (leaves ":-" "function")
                                (list (expected-group
                                       "(" (append (leaves "f") (list one)
                                                   (leaves "->" "R"))
                                       ")"))
                                (list (expected-leaf ","))
                                (list (expected-group
                                       "(" (append (leaves "g") (list none)
                                                   (leaves "->" "S"))
                                       ")"))))
                  (sentences-of ":- function (f(A) -> R), (g() -> S).")))

  ;; The two rule shapes: the bar of a guard and the \ of a simpagation are
  ;; top-level items.
  (check-equal! "chr-read: a simplification rule is one sentence"
                (list (append (leaves "n" "@" "a")
                              (list (expected-group "(" (leaves "X") ")"))
                              (leaves "<=>" "X" ">" "1" "|" "b")
                              (list (expected-group "(" (leaves "X") ")"))))
                (sentences-of "n @ a(X) <=> X > 1 | b(X)."))
  (check-equal! "chr-read: a simpagation rule's backslash is top level"
                (list (leaves "k" "@" "a" "\\" "b" "<=>" "true"))
                (sentences-of "k @ a \\ b <=> true."))

  ;; infer.chr's `fits_any`: `[T | _]` is a group holding T, the bar and the
  ;; wildcard.
  (check-equal! "chr-read: a list pattern is a group with a bar in it"
                (list (append (leaves "f")
                              (list (expected-group
                                     "(" (append (list (expected-group
                                                        "[" (leaves "T" "|" "_") "]"))
                                                 (leaves "," "N"))
                                     ")"))
                              (leaves "when" "fits")
                              (list (expected-group "(" (leaves "T" "," "N") ")"))
                              (leaves "->" "true")))
                (sentences-of "f([T | _], N) when fits(T, N) -> true."))

  ;; sig_shapes.chr's `hook`: the parenthesised function type is the second
  ;; spelling §6.2 gives, and it is a group.
  (let* ([args (expected-group "(" (leaves "int" "," "string") ")")]
         [fun (expected-group "(" (append (leaves "fun") (list args)
                                          (leaves "->" "bool"))
                               ")")]
         [run (expected-group "(" (append (leaves "run" "::") (list fun)) ")")])
    (check-equal! "chr-read: a parenthesised function type is a group"
                  (list (append (leaves ":-" "chr_type" "hook" "--->" "hook")
                                (list run)))
                  (sentences-of
                   ":- chr_type hook ---> hook(run :: (fun(int, string) -> bool)).")))

  ;; An empty group is a group of no items, and an empty file is no sentence.
  (check-equal! "chr-read: an empty group holds no items"
                (list (list (expected-group "[" '() "]")))
                (sentences-of "[]"))
  (check-equal! "chr-read: an empty text has no token and no sentence"
                (list '() '()) (list (tokens-of "") (sentences-of "")))

  ;; shapes.chr's `tree(A)`: a type parameter is a group after the name.
  (check-equal! "chr-read: a type parameter is a group"
                (list (append (leaves ":-" "chr_type" "tree")
                              (list (expected-group "(" (leaves "A") ")"))
                              (leaves "--->" "leaf")))
                (sentences-of ":- chr_type tree(A) ---> leaf."))

  ;;; Errors (spec §6.1, D22): four reasons, the first one only

  (check-equal! "chr-read: a string that never closes"
                (list 'error cr:unterminated_string 1 1) (tokens-of "\"abc"))
  (check-equal! "chr-read: an atom that never closes"
                (list 'error cr:unterminated_atom 1 1) (tokens-of "'ab"))
  (check-equal! "chr-read: an opener with no close is reported at the opener"
                (list 'error cr:unclosed_bracket 1 10) (tokens-of ":- module(m"))
  (check-equal! "chr-read: a close with no open"
                (list 'error cr:unexpected_close 1 5) (tokens-of "f(a))"))
  (check-equal! "chr-read: the innermost opener is the one reported"
                (list 'error cr:unclosed_bracket 2 1) (tokens-of "(a\n(b"))
  (check-equal! "chr-read: the scan's error wins over the bracket's"
                (list 'error cr:unterminated_string 1 4) (tokens-of "(a \"x"))
  ;; The position is the one of the token it could not finish, not the line
  ;; the file ends on.
  (check-equal! "chr-read: an unterminated token is reported where it starts"
                (list 'error cr:unterminated_atom 3 1) (tokens-of "a.\nb.\n'x"))
  ;; A failed read hands back nothing else: no token list to leak into a
  ;; page.
  (check-equal! "chr-read: a failed read is only an error"
                (list #t #f)
                (list (cr:read_failed? (read-chr "\"abc"))
                      (cr:read_ok? (read-chr "\"abc"))))

  ;; The invariant a builder bug cannot survive: every token that is no
  ;; comment and no clause end is exactly one leaf, in file order, once.
  ;; Two hand texts first, then the corpus below runs the same check over
  ;; every tracked file.
  (check-equal! "chr-read: every token is one leaf, once, in file order"
                (list #t #t)
                (list (text-leaves-agree? "f(a, % c\n  [b | _]). % trailing")
                      (text-leaves-agree? "a \"b\" 'c' 1\n% x\n-2. g([].)")))

  ;; The pass's own numbers, printed like the Scheme one's: a check that says
  ;; how much it read cannot pass on nothing.
  (printf "chr-read: ~a tracked YCHR files, ~a lines, ~a tokens, ~a sentences\n"
          corpus-count corpus-lines corpus-tokens corpus-sentences)

  ;; A raise is a bug in the reader, and its path has to be in the failure:
  ;; a pass that stopped at the first one would name nothing (D41).
  (check-equal! "chr-read: no tracked YCHR file makes the reader raise"
                '() raises)
  ;; The two files that do not read, and why: a `.chr` fixture broken on
  ;; purpose is still a tracked `.chr` file, so the page must draw it (its
  ;; banner) and the corpus pass must expect it (§3, D22, G8). The pair is
  ;; the path, the reason, and the line the bad token or bracket starts on.
  (check-equal! "chr-read: only the two broken fixtures fail to read"
                expected-failures
                (map failure-view failures))
  ;; A file that did not read has no token and no sentence either, so it
  ;; lands here as well as in its own check above: its name says both.
  (check-equal! "chr-read: no other tracked YCHR file is unread or empty"
                '()
                (filter (lambda (path) (not (expected-failure? path))) empties))
  (check-equal! "chr-read: every token's text is the source at its position"
                '() bad-positions)
  (check-equal! "chr-read: every token of the corpus is one leaf, once"
                '() bad-leaves)
  ;; The pair T03 and T05 rely on: a quoted leaf's name is not its text, and
  ;; an unquoted atom's name is (§6.1, §6.4).
  (check-equal! "chr-read: atom-name agrees with the quoted flag, over the corpus"
                '() bad-atom-names)
  ;; A floor and not an equality: a new .chr file must not turn a green suite
  ;; red.
  (check-equal! "chr-read: the corpus is at least 37 files and 5,247 lines"
                (list #t #t)
                (list (>= corpus-count 37) (>= corpus-lines 5247))))
