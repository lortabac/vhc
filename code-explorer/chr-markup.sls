;;; A `.chr` file's page as data: a class on the comments, the strings, the
;;; literals, the keywords, the variables, the operators and the directive
;;; heads, and the banner of a file the reader gave up on (spec §4.3, §3,
;;; D22, G8).
;;;
;;; A YCHR token's class is here; the lines the tokens come out as are
;;; (code-explorer markup)'s (G10). See Note [The language hands over values]
;;; in (code-explorer markup).
;;;
;;; A `.chr` page has no name site yet: it links nothing and anchors nothing,
;;; so the engine is handed no site at all (T03 brings them, and with them a
;;; second look at the two-word classes G9 asks for).
(library (code-explorer chr-markup)
  (export
    ;; The body of a `.chr` page
    chr-body
    ;; The banner of a broken one
    chr-banner
    ;; The class table, and the positions the directive class is decided at
    ;; with their two fields: out for the tests, and for the check that they
    ;; agree with (code-explorer chr-decl)'s until T03b draws with those
    chr-marked-kind directive-heads directive-head-line directive-head-col)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer markup) (code-explorer chr-words)
          (prefix (ychr ground-types cx_page) cx:)
          (prefix (ychr ground-types cx_chr) cr:))

  #| Note [A directive is a position, not a word]

  `module` is a field label in this corpus: `checker/scope.chr`'s
  `con(module :: symbol, …)`, `checker/ty.chr`'s `t_con(module :: symbol, …)`
  and a dozen more, in ten tracked files, and `vhc/chr/ir.chr` declares a
  type named `module`. So a class looked up by a token's text alone would
  write `class="tok directive"` over those field labels, and T03 wants
  anchors on exactly those tokens.

  The class is therefore positional: an atom is a directive when it is the
  head of a `:-` sentence — the item after a leaf that is the operator `:-`
  — and its unquoted text is one of (code-explorer chr-words)'s sixteen.
  `module` and `use_module` are in no operator table at all (§6.2): they are
  ordinary atoms that become a directive by standing there.

  The residual lie: an atom after `:-` that is a term rather than a directive
  name, `:- inline(x)` today, would be classed a directive while meaning
  nothing. It is bounded by the rule, and the fix if it matters is T03's, in
  the same file.
  |#

  ;;; The banner

  ;; The phrase a broken page shows, by the reason the reader gave: what it
  ;; found where it stopped (spec §3, D22, G8).
  (define (chr-banner err)
    (banner-line
     (cr:read_error-line err)
     (match (cr:read_error-reason err)
       [(cr:unterminated_string) "opens a string that never ends."]
       [(cr:unterminated_atom) "opens a quoted atom that never ends."]
       [(cr:unclosed_bracket) "opens a bracket that never closes."]
       [(cr:unexpected_close) "closes a bracket that was never opened."])))

  ;;; The classes

  ;; The class of a token, or none for one a page leaves plain (spec §4.3):
  ;; a comment, a string, a number, a variable, an operator, and — for an
  ;; atom — a directive head or a keyword. The three separators, the two
  ;; brackets and the clause end are plain: none of them is a value.
  (define (chr-marked-kind tok heads)
    (match (cr:token-kind tok)
      [(cr:line_comment) (some cx:hl_comment)]
      [(cr:string_lit) (some cx:hl_string)]
      [(cr:number_lit) (some cx:hl_literal)]
      [(cr:variable) (some cx:hl_variable)]
      [(cr:operator) (some cx:hl_operator)]
      [(cr:atom) (atom-kind tok heads)]
      [(cr:comma) none]
      [(cr:bar) none]
      [(cr:semicolon) none]
      [(cr:open_bracket) none]
      [(cr:close_bracket) none]
      [(cr:clause_end) none]))

  ;; Is tok a quoted atom? Its text starts with the quote, which is the flag
  ;; chr-read sets on the leaf from the same character (§6.1), so the two
  ;; can't disagree.
  (define (quoted? tok)
    (char=? (string-ref (cr:token-text tok) 0) #\'))

  ;; The class of an atom: a directive word at a directive's head, a keyword
  ;; word, or nothing. A quoted atom is never either: `'fun'(...)` is a term
  ;; named `fun` (§6.1, §6.4).
  (define (atom-kind tok heads)
    (if (quoted? tok)
        none
        (let ([name (cr:token-text tok)])
          (cond
            [(and (directive-word? name) (head? tok heads)) (some cx:hl_directive)]
            [(keyword-word? name) (some cx:hl_keyword)]
            [else none]))))

  ;;; The positions a directive head is at

  ;; A position one directive's head is at (Note [A directive is a position,
  ;; not a word]). A record and not a pair: a pair of a line and a column is
  ;; two numbers nobody can tell apart at a glance, and a record names them.
  (define-record-type directive-head
    (fields line col)
    (sealed #t))

  ;; Is tok at one of these positions?
  (define (head? tok heads)
    (some? (memp (lambda (head)
                   (and (= (directive-head-line head) (cr:token-line tok))
                        (= (directive-head-col head) (cr:token-col tok))))
                 heads)))

  ;; The positions of the atoms that head a `:-` sentence, in file order.
  (define (directive-heads sentences)
    (reverse
     (fold-left (lambda (acc sentence)
                  (let ([head (sentence-head (cr:sentence-items sentence))])
                    (if head (cons head acc) acc)))
                '()
                sentences)))

  ;; The head of one sentence's items, none when the sentence is no
  ;; directive.
  (define (sentence-head items)
    (if (directive-items? items)
        (item-head (car (cdr items)))
        none))

  ;; Is items a directive's: a `:-` and something after it?
  (define (directive-items? items)
    (and (pair? items) (pair? (cdr items)) (colon-dash? (car items))))

  ;; Is item the operator token `:-`?
  (define (colon-dash? item)
    (match item
      [(cr:leaf tok quoted)
       (and (not quoted)
            (cr:operator? (cr:token-kind tok))
            (string=? (cr:token-text tok) ":-"))]
      [(cr:group open items close) #f]))

  ;; The position of the atom this item is, or none for anything else: a
  ;; quoted atom names nothing, and a group heads nothing.
  (define (item-head item)
    (match item
      [(cr:leaf tok quoted)
       (if (and (not quoted) (cr:atom? (cr:token-kind tok)))
           (some (make-directive-head (cr:token-line tok) (cr:token-col tok)))
           none)]
      [(cr:group open items close) none]))

  ;;; What the engine is handed

  ;; A token of one read as the engine draws it, with the class of its kind
  ;; (see the markup-token record in (code-explorer markup)).
  (define (token->markup-token tok heads)
    (make-markup-token (cr:token-line tok) (cr:token-col tok)
                       (cr:token-text tok) (chr-marked-kind tok heads)))

  ;; The tokens of one read, in the engine's shape.
  (define (tokens->markup-tokens tokens heads)
    (map (lambda (tok) (token->markup-token tok heads)) tokens))

  ;;; The body of a `.chr` page

  ;; The body of one YCHR text: its lines as pieces, or the banner and the
  ;; plain lines of a file the reader gave up on. No site, so no link and no
  ;; anchor: T03 hands the engine the occurrences it resolves.
  (define (chr-body text result)
    (match result
      [(cr:read_ok tokens sentences)
       (cx:make-code_body
        (markup-lines text (tokens->markup-tokens tokens (directive-heads sentences))
                      '()))]
      [(cr:read_failed err)
       (cx:make-broken_body (chr-banner err) (split-lines text))])))
