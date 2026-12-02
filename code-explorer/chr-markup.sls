;;; A `.chr` file's page as data: a class on the comments, the strings, the
;;; literals, the keywords, the variables, the operators, the directive heads
;;; and the rule names; an anchor on every declaration that has one, and a link
;;; on every name the file itself places; the module in the header and the
;;; outline; and the banner of a file the reader gave up on (spec §4.3, §4.4,
;;; §4.6, §3, D22, G8).
;;;
;;; A YCHR token's class and a YCHR name's piece are here; the lines the tokens
;;; come out as are (code-explorer markup)'s (G10). See Note [The language
;;; hands over values] in (code-explorer markup).
;;;
;;; What a file declares is not here: (code-explorer chr-decl) walks the
;;; sentences and gives the declarations, the anchors, the sites and the
;;; positions a class depends on (§6.2). One walk, so the page cannot disagree
;;; with the anchors it writes.
(library (code-explorer chr-markup)
  (export
    ;; The body of a `.chr` page, and what its header and outline say
    chr-page-body
    ;; The banner of a broken one
    chr-banner
    ;; The class of a token at the positions chr-decl found, and the table of
    ;; those positions: out for the tests
    chr-marked-kind position-marks)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer markup) (code-explorer chr-words)
          (code-explorer chr-decl) (code-explorer chr-index)
          (prefix (ychr ground-types cx_page) cx:)
          (prefix (ychr ground-types cx_chr) cr:))

  #| Note [Two classes come from where a word stands]

  `module` is a field label in this corpus: `checker/scope.chr`'s
  `con(module :: symbol, …)`, `checker/ty.chr`'s `t_con(module :: symbol, …)`
  and a dozen more, in ten tracked files, and `vhc/chr/ir.chr` declares a type
  named `module`. A rule's name is an atom like any other: `paint` is a `rule`
  only because it stands before an `@`. So a class looked up by a token's text
  alone would mark those field labels and every rule name alike.

  Both classes are positions, therefore, and (code-explorer chr-decl) finds
  them while it walks the sentences it declares from: its `class_position`
  list is what this file marks. One walk and not two — a second one over the
  tokens would be free to disagree with the one that minted the anchors (see
  Note [A declaration is a position, too] there).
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

  ;; The class of a token, or none for one a page leaves plain (spec §4.3): a
  ;; comment, a string, a number, a variable, an operator, and — for an atom —
  ;; the position it stands at, a keyword, or nothing. The three separators,
  ;; the two brackets and the clause end are plain: none of them is a value.
  (define (chr-marked-kind tok marks)
    (match (cr:token-kind tok)
      [(cr:line_comment) (some cx:hl_comment)]
      [(cr:string_lit) (some cx:hl_string)]
      [(cr:number_lit) (some cx:hl_literal)]
      [(cr:variable) (some cx:hl_variable)]
      [(cr:operator) (some cx:hl_operator)]
      [(cr:atom) (atom-kind tok marks)]
      [(cr:comma) none]
      [(cr:bar) none]
      [(cr:semicolon) none]
      [(cr:open_bracket) none]
      [(cr:close_bracket) none]
      [(cr:clause_end) none]))

  ;; The class of every position of a file, by `line:col`: a page asks this
  ;; once per atom, so a walk over the list per atom would be quadratic
  ;; (STYLE.md; `checker/infer.chr` has 412 positions and thousands of atoms).
  ;; A position's line and column are 1-based and a column counts characters
  ;; (§3), so the two numbers spell one key.
  (define (position-marks positions)
    (let ([marks (make-hashtable string-hash string=?)])
      (for-each (lambda (position)
                  (hashtable-set! marks
                                  (position-key (cr:class_position-line position)
                                                (cr:class_position-col position))
                                  (class-mark (cr:class_position-kind position))))
                positions)
      marks))

  ;; The key a position or a token is known by, in the table above.
  (define (position-key line col)
    (string-append (number->string line) ":" (number->string col)))

  ;; Is tok a quoted atom? Its text starts with the quote, which is the flag
  ;; chr-read sets on the leaf from the same character (§6.1), so the two
  ;; can't disagree.
  (define (quoted? tok)
    (char=? (string-ref (cr:token-text tok) 0) #\'))

  ;; The class of an atom: the one the position it stands at gives it, a
  ;; keyword word, or nothing. The position comes first, quotes and all:
  ;; `'module'(m)` heads a directive (YCHR drops the quotes and reads the same
  ;; word), and a rule may be named with a keyword word.
  (define (atom-kind tok marks)
    (let ([mark (position-mark tok marks)])
      (cond
        [mark (some mark)]
        [(quoted? tok) none]
        [(keyword-word? (cr:token-text tok)) (some cx:hl_keyword)]
        [else none])))

  ;; The class of the position tok stands at, none when it stands at none.
  (define (position-mark tok marks)
    (hashtable-lookup marks (position-key (cr:token-line tok) (cr:token-col tok))))

  ;; The class one kind of position draws (§4.3, G9): a directive on the word
  ;; that heads a `:-` sentence, a rule on a rule's name.
  (define (class-mark kind)
    (match kind
      [(cr:class_directive) cx:hl_directive]
      [(cr:class_rule) cx:hl_rule]))

  ;;; What the engine is handed

  ;; A token of one read as the engine draws it, with the class of its kind and
  ;; of its position (see the markup-token record in (code-explorer markup)).
  (define (token->markup-token tok marks)
    (make-markup-token (cr:token-line tok) (cr:token-col tok)
                       (cr:token-text tok) (chr-marked-kind tok marks)))

  ;; The tokens of one read, in the engine's shape.
  (define (tokens->markup-tokens tokens marks)
    (map (lambda (tok) (token->markup-token tok marks)) tokens))

  ;; A name site as the engine draws it: the position of the token it stands
  ;; on, and the piece its kind draws (see add-token-pieces! in (code-explorer
  ;; markup) for the text that piece is given).
  (define (site->markup-site site tooltips)
    (make-markup-site (cr:site-line site) (cr:site-col site)
                      (lambda (text) (site-piece site tooltips text))))

  ;; The sites of one file, in the engine's shape.
  (define (sites->markup-sites sites tooltips)
    (map (lambda (site) (site->markup-site site tooltips)) sites))

  ;;; The pieces a name draws

  ;; The piece one name site draws (§4.4): the anchor a declaration's own name
  ;; is, a link to the declaration a type name names, or plain text for a name
  ;; this file cannot place. A `use_module`'s module name is plain text too
  ;; until the page draws the other page's link. text is what the engine hands
  ;; the piece (see add-token-pieces! in (code-explorer markup)): the token's
  ;; own text for the first site at a position and none for the rest, which is
  ;; how an unlabelled field's anchor sits on its constructor's token (§6.4,
  ;; D35).
  (define (site-piece site tooltips text)
    (match (cr:site-kind site)
      [(cr:def_site) (anchor-piece site (def-mark (cr:site-target site)) text)]
      [(cr:use_site) (use-piece site tooltips text)]
      [(cr:unplaced_site) (cx:make-plain text)]
      [(cr:module_site) (cx:make-plain text)]))

  ;; The mark a declaration's own name is drawn with (G9, D31): `def` for a
  ;; type, a constraint, a function and an export-list name, and `def schema`
  ;; for a constructor and a field label, whose generated names §6.4 hangs off
  ;; them. A def site has a row by construction: a name that lands on no
  ;; declaration of its page is a module's, and its site is no def site (§6.2).
  ;; A `none` here is a bug, and it stops the run rather than drawing a
  ;; declaration with no mark.
  (define (def-mark kind)
    (if kind
        (match kind
          [(cr:dk_type) cx:hl_def]
          [(cr:dk_constructor) cx:hl_def_schema]
          [(cr:dk_field) cx:hl_def_schema]
          [(cr:dk_constraint) cx:hl_def]
          [(cr:dk_function) cx:hl_def]
          [(cr:dk_rule) cx:hl_def]
          [(cr:dk_export) cx:hl_def])
        (error 'def-mark "a declaration's own name with no row to mark")))

  ;; A declaration's own name: the run the page anchors, or the marked run
  ;; alone when the site carries no anchor — nothing to link to, so no id.
  (define (anchor-piece site mark text)
    (let ([anchor (cr:site-anchor site)])
      (if anchor
          (cx:make-anchored mark anchor text)
          (cx:make-marked mark text))))

  ;; A use: the name itself is the link, and its tooltip says what it lands on
  ;; (§4.4, §4.6). A use whose anchor the file did not write is plain text: a
  ;; link to nowhere is worse than no link (§4.7). Every anchor a use site
  ;; carries is a declaration of this file's, so the table holds it; a miss is
  ;; a bug, and it stops the run rather than writing a sentence §4.6 has no row
  ;; for. A use the lookup placed in another file is plain text as well: its
  ;; link is that page's, and a page that wrote `#def:x` for it would link
  ;; into itself — the cross-page href is the next task's, and this is the
  ;; data it needs.
  (define (use-piece site tooltips text)
    (let ([anchor (cr:site-anchor site)])
      (cond
        [(cr:site-path site) (cx:make-plain text)]
        [anchor
         (let ([title (hashtable-lookup tooltips anchor)])
           (if title
               (cx:make-linked cx:hl_use (string-append "#" anchor) title text)
               (error 'use-piece "a use of an anchor no declaration wrote: "
                      anchor)))]
        [else (cx:make-plain text)])))

  ;;; The tooltips (spec §4.6, G5)

  ;; The tooltip of every declaration of the file, by anchor: a link's tooltip
  ;; is the one of the declaration it lands on, and a table saves a walk over
  ;; the declarations per name.
  (define (tooltips-of declarations)
    (let ([table (make-hashtable string-hash string=?)])
      (for-each
       (lambda (decl)
         (let ([anchor (cr:declaration-anchor decl)])
           (when anchor
             (hashtable-set! table anchor (declaration-tooltip decl)))))
       declarations)
      table))

  ;; What a link to this declaration says (§4.6, G5's words verbatim): the row
  ;; it is. A type is `type:` and no more; a constraint and a function say which
  ;; one they are; a constructor names the type it belongs to, and a field names
  ;; the constructor it belongs to.
  ;; Four of the seven rows reach no tooltip today, no site linking to them yet:
  ;; a rule has no anchor, an export-list name is no target, and a constructor's
  ;; and a field's callers are T06/X4's (G5). The last two strings here are
  ;; written in G5's shape so that a link to them says the same kind of thing,
  ;; and nothing writes them until then.
  (define (declaration-tooltip decl)
    (match (cr:declaration-kind decl)
      [(cr:dk_type) "type: defined in this file"]
      [(cr:dk_constructor)
       (owner-tooltip "constructor of " (cr:declaration-ty decl) decl)]
      [(cr:dk_field)
       (owner-tooltip "field of " (cr:declaration-owner decl) decl)]
      [(cr:dk_constraint) (name-arity-tooltip "constraint " decl)]
      [(cr:dk_function) (name-arity-tooltip "function " decl)]
      [(cr:dk_rule) "rule: defined in this file"]
      [(cr:dk_export) "export: defined in this file"]))

  ;; prefix, the name a row belongs to and G5's tail: `constructor of top:
  ;; defined in this file`, and `field of top: defined in this file` with `top`
  ;; the constructor the field is written in. The walk mints a constructor with
  ;; its type and a field with its type and its constructor, so a row without
  ;; one is a bug, and it stops the run.
  (define (owner-tooltip prefix owner decl)
    (if owner
        (string-append prefix owner ": defined in this file")
        (error 'owner-tooltip "a row with no owner to name: "
               (cr:declaration-name decl))))

  ;; prefix, the name and arity a constraint or a function is declared by, and
  ;; G5's tail: `constraint p/1: defined in this file`.
  (define (name-arity-tooltip prefix decl)
    (string-append prefix (cr:declaration-name decl) "/"
                   (number->string (cr:declaration-arity decl))
                   ": defined in this file"))

  ;;; The body of a `.chr` page, and what its header and outline say

  ;; What a `.chr` page is drawn from: its lines as pieces, and the record of
  ;; its header and outline; or the banner and the plain lines of a file the
  ;; reader gave up on, with no record at all — a broken file has no module
  ;; name to show, and a guess in a header would be a lie (spec §3, D22, G7).
  ;; path is the file's path in the repo: it names a readable file that has no
  ;; `:- module` (G7), and it is what §6.3 looks a module's file up from.
  ;; index holds the record the walk made of this file, so the text is walked
  ;; once for the run and not again here; a file the run's list does not name
  ;; (a test's own text) falls back to walking it.
  ;; Second value: what the header and outline say, none for a broken file.
  ;; Third: what the unresolved report gets, none for a broken file — a file
  ;; nothing read has no name to report (§4.7, G11).
  (define (chr-page-body text result path index)
    (match result
      [(cr:read_ok tokens _)
       (let* ([info (chr-place path (indexed-info result path index) index)]
              [tooltips (tooltips-of (cr:chr_info-declarations info))])
         (values (cx:make-code_body
                  (markup-lines text
                                (tokens->markup-tokens
                                 tokens
                                 (position-marks (cr:chr_info-positions info)))
                                (sites->markup-sites
                                 (cr:chr_info-sites info) tooltips)))
                 (some (page-info info))
                 (some (chr-file-gaps path info index))))]
      [(cr:read_failed err)
       (values (cx:make-broken_body (chr-banner err) (split-lines text)) none
               none)]))

  ;; The record of this file's walk: the index's, when the run's list named the
  ;; path, and otherwise the one this page's own read made.
  (define (indexed-info result path index)
    (let ([info (chr-index-info index path)])
      (if info info (chr-info result path))))

  ;; What the page's header and outline say (§4.1, §4.6): the module's name,
  ;; bare — a YCHR module is named without parentheses, `ir` and not `(ir)`
  ;; (G7) — and one entry per declaration in file order, the exported ones
  ;; marked and an export-list name titled as the export it is.
  (define (page-info info)
    (cx:make-page_info (cr:chr_info-module info)
                       (map outline-entry (cr:chr_info-declarations info))))

  ;; One line of the outline: the name as §6.2 spells it, the line it is
  ;; written on, whether the header exports it, and whether the file exports it
  ;; alone. An unlabelled field's name is generated and stands on its
  ;; constructor's token, so its line is that token's (§6.4, D35).
  (define (outline-entry decl)
    (cx:make-outline_entry (cr:declaration-name decl)
                           (cr:declaration-line decl)
                           (cr:declaration-exported decl)
                           (cr:dk_export? (cr:declaration-kind decl)))))
