;;; A `.chr` file's page as data: a class on the comments, the strings, the
;;; literals, the keywords, the variables, the operators, the directive heads
;;; and the rule names; the module in the header and the outline; the two
;;; records the references pages are built from — the uses of declarations its
;;; sites hold and the entries of its own declarations (§8) — and the banner of
;;; a file the reader gave up on (spec §4.3, §4.6, §8, §3, D22, G8).
;;;
;;; A name is an anchor on every declaration that has one, and a link on every
;;; name the run places — this file's or another module's (§6.3) — with the
;;; guess class on the links the lookup is not sure of (D32, §4.4, D22). A
;;; declaration's own name is both: the anchor stays on the run, inside the link
;;; to the entry the name has on its file's references page (§8), but for the two
;;; runs cx_page's Note [A definition's name keeps its anchor] leaves bare.
;;;
;;; A YCHR token's class and a YCHR name's piece are here; the lines the tokens
;;; come out as are (code-explorer markup)'s (G10). See Note [The language
;;; hands over values] in (code-explorer markup).
;;;
;;; What a file declares is not here: (code-explorer chr-decl) walks the
;;; sentences and gives the declarations, the anchors, the sites and the
;;; positions a class depends on (§6.2). One walk, so the page cannot disagree
;;; with the anchors it writes. Nor is what another module's name lands on:
;;; §6.3's lookup is (code-explorer chr-index)'s, and this file draws what it
;;; placed.
(library (code-explorer chr-markup)
  (export
    ;; What a `.chr` page pass gives the run (a cx_page page_output)
    chr-page-output
    ;; The class of a token at the positions chr-decl found, and the table of
    ;; those positions: out for the tests
    chr-marked-kind position-marks)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer markup) (code-explorer chr-words)
          (code-explorer page) (code-explorer link) (code-explorer chr-decl)
          (code-explorer chr-index) (code-explorer note-text)
          (code-explorer note-lookup)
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

  ;; What a name's piece is drawn from, beyond the site itself (§4.4, §4.6,
  ;; §6.3): the path of the file the page draws — §6.3's steps start from its
  ;; directory — where its page stands in the output tree, which a link to
  ;; another page walks up from (G13), the run's index, which answers what such
  ;; a link lands on, the run's env, which says which library a Note another
  ;; file defines is in (§7), and the three things the page's own work fills as
  ;; it goes: its declarations' tooltips by anchor, its imports, which say
  ;; whether a site is an entry of one, and the owners of the rows its links
  ;; land on, by file and anchor.
  (define-record-type piece-context
    (fields path depth index env tooltips imports owners)
    (sealed #t))

  ;; A name site as the engine draws it: the position of the token it stands
  ;; on, and the piece its kind draws (see add-site-pieces! and mark-run! in
  ;; (code-explorer markup) for the text that piece is given). A Note's title and
  ;; a citation's word stand for a run of their comment's text, and every other
  ;; site for its token whole: see Note [A Note and a citation are a run of a
  ;; comment] in (ychr ground-types cx_chr).
  (define (site->markup-site site context)
    (let ([run (cr:site-run site)]
          [piece-of (lambda (text) (site-piece site context text))])
      (if run
          (make-markup-run (cr:site-line site) (cr:site-col site)
                           (cr:comment_run-line run) (cr:comment_run-from run)
                           (cr:comment_run-to run) piece-of)
          (make-markup-site (cr:site-line site) (cr:site-col site) piece-of))))

  ;; The sites of one file, in the engine's shape.
  (define (sites->markup-sites sites context)
    (map (lambda (site) (site->markup-site site context)) sites))

  #| Note [A variable's occurrences are a second list of positions]

  A variable is no site: §6.3 resolves no variable, so (code-explorer chr-decl)
  keeps its occurrences in a list of their own, next to the sites (Note [A
  clause and its variables] there). The engine wants one list of positions and
  moves forward only, so the two are merged here, in (line, col) order,
  converting as they go: the chr-side records are the ones whose `line` and
  `col` this library can read, and a markup-site's fields have no readers
  outside (code-explorer markup).

  A merge and not an append: a rule with a site after a variable on one line
  would put the site behind the cursor, `site-of!` raises, and the run stops.
  No position is both — a site stands on an atom or a comment token, an
  occurrence on a variable — so nothing is drawn twice.

  Were one position ever both, the tie-break is the `else` branch's: the site
  first. A link must keep its text, and the occurrence's zero-width span keeps
  its `<span data-occ>` either way.

  T04 must not put a body site on a variable token. It may put one before or
  after an occurrence on the same line, which this merge already orders.
  |#

  ;; A variable's occurrence as the engine draws it: the position it stands on
  ;; and the piece its clause number draws. It needs no context: a variable is
  ;; no link and has no tooltip (§6.3).
  (define (variable->markup-site occurred)
    (make-markup-site (cr:variable_occurrence-line occurred)
                      (cr:variable_occurrence-col occurred)
                      (lambda (text)
                        (cx:make-occurrence (cr:variable_occurrence-clause occurred)
                                            text))))

  ;; Is the occurrence before the site, in (line, col) order?
  (define (occurrence-before-site? occurred site)
    (or (< (cr:variable_occurrence-line occurred) (cr:site-line site))
        (and (= (cr:variable_occurrence-line occurred) (cr:site-line site))
             (< (cr:variable_occurrence-col occurred) (cr:site-col site)))))

  ;; The file's name sites and its variable occurrences as one list for the
  ;; engine, in (line, col) order: its cursor only moves forward (Note [A
  ;; variable's occurrences are a second list of positions]).
  (define (merge-sites sites occurrences context)
    (cond
      [(null? occurrences) (sites->markup-sites sites context)]
      [(null? sites) (map variable->markup-site occurrences)]
      [(occurrence-before-site? (car occurrences) (car sites))
       (cons (variable->markup-site (car occurrences))
             (merge-sites sites (cdr occurrences) context))]
      [else
       (cons (site->markup-site (car sites) context)
             (merge-sites (cdr sites) occurrences context))]))

  ;;; The pieces a name draws

  #| Note [The page and the report agree on what is no gap]

  Both ask one question of one site: a name nothing places is a gap the report
  counts (§4.7, G11) and `tok unresolved` on the page. Two names are neither.
  An entry of an import list names another module's declaration, and a page can
  say nothing about a declaration no file of the run has. A body name the
  file's own two rows left is the language's when a reserved name, the prelude
  or an imported library answers it (§6.3's miss rule), and that makes it plain
  text and no row at all.

  Both places ask the same three questions — `import-entry-site?` and
  `body-site?` (code-explorer chr-decl), then chr-index's `builtin-body-name?` —
  so the page cannot mark a name the report leaves out, nor leave plain one it
  counts. The last of the three is asked in one place and called twice: a copy
  would keep the two in step only while nobody edited one of them.
  |#

  ;; The piece one name site draws (Note [A name is a link, a guess, or
  ;; nothing]). text is what the engine hands the piece (see add-site-pieces!
  ;; in (code-explorer markup)): the token's own text for the first site at a
  ;; position and none for the rest, which is how an unlabelled field's anchor
  ;; sits on its constructor's token (§6.4, D35).
  (define (site-piece site context text)
    (match (cr:site-kind site)
      [(cr:def_site) (def-piece site context text)]
      [(cr:use_site) (use-piece site context text)]
      [(cr:unplaced_site) (unplaced-piece site context text)]
      [(cr:host_site) (host-piece site context text)]
      [(cr:module_site) (module-piece site context text)]
      [(cr:note_site) (def-piece site context text)]
      [(cr:citation_site) (citation-piece site context text)]))

  ;; The row a def site declares (spec §6.2): every def site has one — a name
  ;; that lands on no declaration of its page is a module's, and its site is no
  ;; def site. A `none` here is a bug, and it stops the run, here and nowhere
  ;; else, rather than drawing a declaration with no row to mark and no entry to
  ;; ask about. The seven arms are the rows, so a row the checker has never seen
  ;; is an error too.
  (define (def-row kind)
    (if kind
        (match kind
          [(cr:dk_type) cr:dk_type]
          [(cr:dk_constructor) cr:dk_constructor]
          [(cr:dk_field) cr:dk_field]
          [(cr:dk_constraint) cr:dk_constraint]
          [(cr:dk_function) cr:dk_function]
          [(cr:dk_rule) cr:dk_rule]
          [(cr:dk_export) cr:dk_export]
          [(cr:dk_note) cr:dk_note])
        (error 'def-row "a declaration's own name with no row")))

  ;; The mark a declaration's own name is drawn with (G9, D31): `def` for a
  ;; type, a constraint, a function and an export-list name, and `def schema`
  ;; for a constructor and a field label, whose generated names §6.4 hangs off
  ;; them. Total on the seven rows, because def-row has already refused a name
  ;; with no row.
  (define (def-mark kind)
    (match kind
      [(cr:dk_type) cx:hl_def]
      [(cr:dk_constructor) cx:hl_def_schema]
      [(cr:dk_field) cx:hl_def_schema]
      [(cr:dk_constraint) cx:hl_def]
      [(cr:dk_function) cx:hl_def]
      [(cr:dk_rule) cx:hl_def]
      [(cr:dk_export) cx:hl_def]
      [(cr:dk_note) cx:hl_def]))

  ;; Is the row this site declares one the references pages list (spec §8)? The
  ;; rule is the index's (chr-index's entry-kind-of), so the page asks it instead
  ;; of reading the seven rows a third time; a name that is no entry takes no
  ;; link (cx_page's Note [A definition's name keeps its anchor]).
  (define (entry? kind)
    (some? (entry-kind-of kind)))

  ;; A declaration's own name (spec §4.3, §4.4, §8): the run the page anchors,
  ;; inside the link to the entry the name has on its file's references page, or
  ;; the marked run alone when the site carries no anchor — nothing to link to,
  ;; so no id. The two runs that stay bare are the Note's.
  (define (def-piece site context text)
    (let* ([anchor (cr:site-anchor site)]
           [kind (def-row (cr:site-target site))])
      (cond
        [(not anchor) (cx:make-marked (def-mark kind) text)]
        [(or (string=? text "") (not (entry? kind)))
         (cx:make-anchored (def-mark kind) anchor text)]
        [else
         (cx:make-def_link (def-mark kind)
                           (refs-href (piece-context-path context)
                                      (piece-context-depth context)
                                      anchor)
                           anchor
                           text)])))

  ;; A citation: a link to the Note it names (§7) — this page's own anchor when
  ;; the Note is the file's own, the Note's page when it is another file's — and
  ;; a citation that found no Note is the text its comment holds: no link, and
  ;; the comment's own class, since a citation that finds nothing is still prose
  ;; (§4.4, Note [A citation is a use of a Note] in (ychr ground-types
  ;; cx_scheme)).
  (define (citation-piece site context text)
    (let ([anchor (cr:site-anchor site)]
          [path (cr:site-path site)])
      (if anchor
          (if path
              (if (string=? path (piece-context-path context))
                  (own-note-link site anchor text)
                  (other-note-link site anchor path context text))
              (own-note-link site anchor text))
          (cx:make-marked cx:hl_comment text))))

  ;; The link a citation of a Note this page holds is: this page's own anchor,
  ;; and the words that say the Note is this file's (§4.4, §4.6).
  (define (own-note-link site anchor text)
    (cx:make-linked (use-mark site) (string-append "#" anchor)
                    (note-tooltip site "this file") text))

  ;; The link a citation of another file's Note is: that file's page, walked up
  ;; from this one, at the anchor the Note minted (§4.4, G13, §7).
  (define (other-note-link site anchor path context text)
    (cx:make-linked (use-mark site) (link-href context path (some anchor))
                    (note-tooltip site (note-place-of path context)) text))

  ;; A name nothing placed (§4.7): `tok unresolved`, the mark of a name that
  ;; resolves to nothing, which is what the report counts (G11). Two names stay
  ;; plain instead: an entry of an import list, which names another module's
  ;; declaration, and a body name the language has, which §6.3's miss rule puts
  ;; to the built-in tables rather than to the run (§6.3, Note [The page and the
  ;; report agree on what is no gap]).
  (define (unplaced-piece site context text)
    (cond
      [(import-entry-site? site (piece-context-imports context))
       (cx:make-plain text)]
      [(builtin-body-name? site (piece-context-imports context)
                           (piece-context-index context))
       (cx:make-plain text)]
      [else (cx:make-marked cx:hl_unresolved text)]))

  ;; A `host:` call's procedure (§6.3): a link to the definition the run has for
  ;; it, which is always a guess, and `tok unresolved` for a name it has none of
  ;; (§4.7).
  (define (host-piece site context text)
    (let ([path (cr:site-path site)]
          [anchor (cr:site-anchor site)])
      (if (and path anchor)
          (cx:make-linked (use-mark site)
                          (link-href context path (some anchor))
                          (host-tooltip site path context)
                          text)
          (cx:make-marked cx:hl_unresolved text))))

  ;; A `use_module`'s module name (§4.4, §6.3): `M.chr` is a page like any
  ;; other, so the name is a link to it; a module whose file the run has not
  ;; stays plain text (§4.7).
  (define (module-piece site context text)
    (let ([path (cr:site-path site)])
      (if path
          (cx:make-linked (use-mark site)
                          (link-href context path (cr:site-anchor site))
                          (module-tooltip site path)
                          text)
          (cx:make-plain text))))

  ;; A use: the name itself is the link, and its tooltip says what it lands on
  ;; (§4.4, §4.6). A use §6.3 placed in another module links across pages; one
  ;; of this file's links to its own anchor. An anchor no declaration wrote is
  ;; plain text — a link to nowhere is worse than no link (§4.7) — and so is a
  ;; use with no anchor at all. Every anchor a use site of this file carries is
  ;; a declaration of this file's, so the table holds it; a miss is a bug, and
  ;; it stops the run rather than writing a sentence §4.6 has no row for.
  (define (use-piece site context text)
    (let ([path (cr:site-path site)]
          [anchor (cr:site-anchor site)])
      (cond
        [path
         (if anchor
             (cx:make-linked (use-mark site)
                             (link-href context path (some anchor))
                             (foreign-tooltip site path context)
                             text)
             (cx:make-plain text))]
        [anchor
         (let ([title (hashtable-lookup (piece-context-tooltips context) anchor)])
           (if title
               (cx:make-linked cx:hl_use (string-append "#" anchor) title text)
               (error 'use-piece "a use of an anchor no declaration wrote: "
                      anchor)))]
        [else (cx:make-plain text)])))

  ;; The class a link is drawn with (D32): `use`, or `use guess` when the
  ;; lookup is not sure of the file — a type's link and a module's alike
  ;; (§4.4, D22).
  (define (use-mark site)
    (if (cr:site-guess site) cx:hl_use_guess cx:hl_use))

  ;; The href of a link that leaves this page: the other file's page, reached
  ;; from this page's directory, and its anchor when the link lands on one
  ;; (§4.4, G13). A module's link lands on no anchor: a module is nothing a
  ;; page anchors (§6.2).
  (define (link-href context path anchor)
    (string-append (up-prefix (piece-context-depth context)) (page-name path)
                   (if anchor (string-append "#" anchor) "")))

  ;;; The tooltips of a link that leaves the page (spec §4.6, G5)

  ;; What a link to a module's page says (§4.6, G5's words verbatim): the
  ;; module's name and the file its page is, and — for a guess — why the file
  ;; is one. The name is the one that found the file, which is the file's own
  ;; declared name wherever it declares one, §6.3's steps requiring it; a file
  ;; the reader gave up on declares none and is found by its path alone.
  (define (module-tooltip site path)
    (let ([name (cr:site-name site)])
      (string-append "module " name ": " path (guess-tail site name))))

  ;; What a link to another module's declaration says (§4.6, G5's rows and
  ;; their `.chr` siblings): the row it lands on, the module it is defined in —
  ;; the target file's own declared name, which is also the name the import
  ;; spells (§6.3) — and, for a guess, why it is one.
  (define (foreign-tooltip site path context)
    (let ([module (target-module path context)])
      (string-append (row-words site context) module (guess-tail site module))))

  ;; The words a citation's tooltip says (§4.6, §7, T07's decision 5): where the
  ;; Note is — this file, the library whose file it is, or the module whose file
  ;; it is — and, for a guess, why it is one (guess-tail).
  (define (note-tooltip site place)
    (string-append "note: defined in " place (guess-tail site "")))

  ;; The place a Note another file defines is named by: the library its file
  ;; declares, or — a `.chr` file, which declares a module — the module's name.
  (define (note-place-of path context)
    (let ([library (path-library (piece-context-env context) path)])
      (if library (library->string library) (target-module path context))))

  ;; What a link to a top-level Scheme definition says (§4.6, §6.3): `top-level:`,
  ;; the library the definition's file declares, and the guess's tail, which such
  ;; a link always has. A file that declares no library is named by its path.
  (define (host-tooltip site path context)
    (let ([library (path-library (piece-context-env context) path)])
      (string-append "top-level: defined in "
                     (if library (library->string library) path)
                     (guess-tail site ""))))

  ;; The words a row is named by, before `defined in` (§4.6): `type:` and no
  ;; more for a type, a constraint's or a function's own name and arity — one
  ;; namespace holds the two (§6.3), so the words say which one this is — and
  ;; the owner of a constructor, which is the one fact about the row the site
  ;; does not hold (§6.4). A field's arm names its owner too, read from the
  ;; target file the same way; no link lands on a field, since a field's own
  ;; name is no site anywhere (D45), and the arm is here so that the match says
  ;; something true of every row. A rule, an export-list name and a Note are
  ;; the three rows no link across files lands on.
  (define (row-words site context)
    (let ([kind (cr:site-target site)])
      (if kind
          (match kind
            [(cr:dk_type) "type: defined in "]
            [(cr:dk_constraint)
             (name-arity-words "constraint " (cr:site-name site)
                               (cr:site-arity site))]
            [(cr:dk_function)
             (name-arity-words "function " (cr:site-name site)
                               (cr:site-arity site))]
            [(cr:dk_constructor)
             (owner-words "constructor of "
                          (target-owner site context cr:declaration-ty)
                          (cr:site-name site))]
            [(cr:dk_field)
             (owner-words "field of "
                          (target-owner site context cr:declaration-owner)
                          (cr:site-name site))]
            [(cr:dk_rule) (stop-unnameable-row site)]
            [(cr:dk_export) (stop-unnameable-row site)]
            [(cr:dk_note) (stop-unnameable-row site)])
          (stop-unnameable-row site))))

  ;; The owner of the row a link lands on, read by reader: a constructor's type,
  ;; or a field's constructor (§6.4). No site holds it, so it comes from the
  ;; target file's own record, by the anchor the site carries.
  (define (target-owner site context reader)
    (let ([path (cr:site-path site)]
          [anchor (cr:site-anchor site)])
      (let ([decl (if (and path anchor)
                      (context-owner context path anchor)
                      none)])
        (if decl
            (reader decl)
            (error 'target-owner "a link to a row the target file has not: "
                   (cr:site-name site))))))

  ;; The declaration of another file that an anchor names: the page's table
  ;; first, and the index's scan only for an anchor the page has not asked for
  ;; yet, so that a page of many links to one file reads its declarations once.
  (define (context-owner context path anchor)
    (let* ([table (piece-context-owners context)]
           [key (string-append path " " anchor)]
           [found (hashtable-lookup table key)])
      (if found
          (some found)
          (let ([decl (chr-index-declaration-at (piece-context-index context)
                                                path anchor)])
            (when decl (hashtable-set! table key decl))
            decl))))

  ;; A link to a row no import can name — one of §6.2's other three rows, or a
  ;; site with no row at all: a bug. It stops the run rather than writing a
  ;; tooltip §4.6 has no row for, so it is called by the three arms above and by
  ;; the one that has no kind to match.
  (define (stop-unnameable-row site)
    (error 'row-words "a cross-module link to no nameable row: "
           (cr:site-name site)))

  ;; prefix, a name and its arity, and G5's tail up to the place: `constraint
  ;; p/1: defined in `. The caller adds the place, this file or the module a
  ;; link lands in (§4.6).
  (define (name-arity-words prefix name arity)
    (string-append prefix name "/" (number->string arity) ": defined in "))

  ;; The module a link lands in: the target file's own declared name, or its
  ;; path's when the file has no `:- module` (G7). A path the run's list has
  ;; not is read by the page's own walk, which knows the same rule; the index
  ;; is asked first because it read every `.chr` of the run once (§6.3).
  (define (target-module path context)
    (let ([module (chr-index-module (piece-context-index context) path)])
      (if module module (module-from-path path))))

  ;; Why a link is a guess, as G5's ` (guess: …)` tail, and the empty string
  ;; for a link the lookup is sure of (§4.6). The reason is the lookup's, put
  ;; on the site when it placed it (§6.3, code-explorer chr-index), so this
  ;; file only spells it: module is the name a third step could not find.
  (define (guess-tail site module)
    (let ([reason (cr:site-guess site)])
      (if reason
          (match reason
            [(cr:guess_third_step count)
             (if (> count 1)
                 (string-append " (guess: " (number->string count)
                                " files named " module ".chr)")
                 (string-append " (guess: no " module
                                ".chr in this directory or chr/)"))]
            [(cr:guess_ambiguous) " (guess: another import provides it too)"]
            [(cr:guess_one_top_level)
             " (guess: one top-level definition of that name in the repo)"]
            ;; A Note's reason is §7's, and its words are (code-explorer
            ;; note-text)'s, so a citation of another file's Note says it the
            ;; way both languages say it.
            [(cr:guess_note_elsewhere) (note-guess-tail #t)])
          "")))

  ;;; The tooltips of this file's own declarations (spec §4.6, G5)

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
  ;; the constructor it belongs to. Every row but a rule is something a link
  ;; lands on — a rule has no anchor — and its words are here so that no row is
  ;; left without them. What a *schema* link shows is `chr-schema`'s set, which
  ;; is a different one (D42).
  (define (declaration-tooltip decl)
    (match (cr:declaration-kind decl)
      [(cr:dk_type) "type: defined in this file"]
      [(cr:dk_constructor)
       (owner-tooltip "constructor of " (cr:declaration-ty decl) decl)]
      [(cr:dk_field)
       (owner-tooltip "field of " (cr:declaration-owner decl) decl)]
      [(cr:dk_constraint)
       (string-append (name-arity-words "constraint " (cr:declaration-name decl)
                                        (cr:declaration-arity decl))
                      "this file")]
      [(cr:dk_function)
       (string-append (name-arity-words "function " (cr:declaration-name decl)
                                        (cr:declaration-arity decl))
                      "this file")]
      [(cr:dk_rule) "rule: defined in this file"]
      [(cr:dk_export) "export: defined in this file"]
      [(cr:dk_note) "note: defined in this file"]))

  ;; prefix, the owner a row belongs to and G5's tail up to the place:
  ;; `constructor of top: defined in ` and `field of top: defined in `, with `top`
  ;; the type a constructor belongs to or the constructor a field is written in.
  ;; These stop before the place, which is one page's or another's (§4.6).
  (define (owner-words prefix owner name)
    (if owner
        (string-append prefix owner ": defined in ")
        (error 'owner-words "a row with no owner to name: " name)))

  ;; The same words with this page as the place: `constructor of top: defined in
  ;; this file`. A constructor's declaration says its type and a field's says its
  ;; constructor, so a row without an owner is a bug, and it stops the run.
  (define (owner-tooltip prefix owner decl)
    (string-append (owner-words prefix owner (cr:declaration-name decl))
                   "this file"))

  ;;; The body of a `.chr` page, and what its header and outline say

  ;; What a `.chr` page is drawn from: its lines as pieces, and the record of
  ;; its header and outline; or the banner and the plain lines of a file the
  ;; reader gave up on, with no record at all — a broken file has no module
  ;; name to show, and a guess in a header would be a lie (spec §3, D22, G7).
  ;; path is the file's path in the repo: it names a readable file that has no
  ;; `:- module` (G7), and it is what §6.3 looks a module's file up from.
  ;; depth is where its page stands in the output tree, which a link to another
  ;; file's page walks up from (§4.4, G13).
  ;; index holds the record the walk made of this file, so the text is walked
  ;; once for the run and not again here; a file the run's list does not name
  ;; (a test's own text) falls back to walking it.
  ;; One record of five, the run's (cx_page's Note [The page pass hands the run
  ;; one record]): the body, what the header and outline say, the uses of
  ;; declarations the file's sites hold and the entries of its own declarations —
  ;; both for the references pages (§8) — and what the unresolved report gets
  ;; (§4.7, G11). A broken file holds none of the four: its lines are plain text,
  ;; it has no site and no declaration, and a file nothing read has no name to
  ;; report.
  (define (chr-page-output text result path depth index env)
    (match result
      [(cr:read_ok tokens _)
       (let* ([info (chr-place path (indexed-info text result path index)
                               index env)]
              [lines (split-lines text)]
              [context (make-piece-context
                        path depth index env
                        (tooltips-of (cr:chr_info-declarations info))
                        (cr:chr_info-imports info)
                        (make-hashtable string-hash string=?))])
         (cx:make-page_output
          (cx:make-code_body
           (markup-lines text
                         (tokens->markup-tokens
                          tokens
                          (position-marks (cr:chr_info-positions info)))
                         (merge-sites
                          (cr:chr_info-sites info)
                          (cr:chr_info-variables info)
                          context)))
          (some (page-info info))
          (some (chr-file-uses path lines info))
          (some (chr-file-entries path info))
          (some (chr-file-gaps path info index))))]
      [(cr:read_failed err)
       (cx:make-page_output
        (cx:make-broken_body (chr-banner err) (split-lines text))
        none none none none)]))

  ;; The record of this file's walk: the index's, when the run's list named the
  ;; path, and otherwise the one this page's own read made, slicing a field's
  ;; type text out of text.
  (define (indexed-info text result path index)
    (let ([info (chr-index-info index path)])
      (if info info (chr-info text result path))))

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
