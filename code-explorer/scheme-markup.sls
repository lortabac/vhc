;;; A Scheme file's page as data: a class on the comments, the strings, the
;;; literals, the keywords and the names, and a link on every name the
;;; resolver placed (spec §4.3, §4.4). A file the reader can't read gets the
;;; banner of D22 and its plain lines (§3).
;;;
;;; What a Scheme token's class is, and what a Scheme name's piece is, is
;;; here; the lines they come out as are (code-explorer markup)'s (G10). See
;;; Note [The language hands over values] in (code-explorer markup).
(library (code-explorer scheme-markup)
  (export scheme-body scheme-linked-body scheme-info)
  (import (chezscheme) (vhc std) (vhc match)
          (code-explorer text) (code-explorer note-text)
          (code-explorer note-lookup) (code-explorer markup) (code-explorer scheme-read)
          (code-explorer scheme-resolve) (code-explorer page) (code-explorer link)
          (prefix (ychr ground-types cx_page) cx:)
          (prefix (ychr ground-types cx_scheme) cs:)
          (prefix (ychr ground-types cx_chr) cr:))

  ;;; The banner

  ;; The phrase a broken page shows, by the reason the reader gave: what it
  ;; found where it stopped (spec §3, D22, D33).
  (define (banner err)
    (banner-line
     (cs:read_error-line err)
     (match (cs:read_error-reason err)
       [(cs:unterminated_string) "opens a string that never ends."]
       [(cs:unterminated_block_comment)
        "opens a #| comment that never ends."]
       [(cs:unterminated_symbol) "opens a |…| symbol that never ends."]
       [(cs:unclosed_bracket) "opens a bracket that never closes."]
       [(cs:unexpected_close) "closes a bracket that was never opened."])))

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

  ;;; What the engine is handed

  ;; A token of this read as the engine draws it, with the class of its kind
  ;; (see the markup-token record in (code-explorer markup)).
  (define (token->markup-token tok)
    (make-markup-token (cs:token-line tok) (cs:token-col tok)
                       (cs:token-text tok) (marked-kind tok)))

  ;; The tokens of one read, in the engine's shape.
  (define (tokens->markup-tokens tokens)
    (map token->markup-token tokens))

  ;; A name site as the engine draws it: the position of the token it marks,
  ;; and the piece its role draws (see add-site-pieces! and mark-site! in
  ;; (code-explorer markup) for the text that piece is given). A Note's title
  ;; and a citation's word stand for a run of their comment's text, and every
  ;; other site for its token whole: see Note [A Note is a declaration and no
  ;; definition] and Note [A citation is a use of a Note] in (ychr ground-types
  ;; cx_scheme). path is the file the page draws, which the link a definition's
  ;; name is starts from (§8).
  (define (occurrence->markup-site occ path depth facts)
    (let* ([tok (cs:occurrence-token occ)]
           [run (role-run (cs:occurrence-role occ))]
           [piece-of (lambda (text)
                       (role-piece (cs:occurrence-role occ) text path depth
                                   facts))])
      (if run
          (make-markup-run (cs:token-line tok) (cs:token-col tok)
                           (cs:note_run-line run) (cs:note_run-from run)
                           (cs:note_run-to run) piece-of)
          (make-markup-site (cs:token-line tok) (cs:token-col tok) piece-of))))

  ;;; The body of a Scheme page

  ;; The body of one Scheme text: its lines as pieces, or the banner and
  ;; the plain lines of a file the reader gave up on. A `.scm` gets this
  ;; body and no site at all, so its page carries no link and no anchor
  ;; (§3, G10).
  (define (scheme-body text result)
    (match result
      [(cs:read_ok tokens _)
       (cx:make-code_body (markup-lines text (tokens->markup-tokens tokens) '()))]
      [(cs:read_failed err)
       (cx:make-broken_body (banner err) (split-lines text))]))

  ;;; The body of a linked Scheme page, and what its header says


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

  ;; The class a generated name's link is drawn with (spec §5.5, G9): `use
  ;; schema`, and `use schema guess` when §6.3's lookup is not sure of the file.
  (define (generated-mark guess)
    (if (some? guess) cx:hl_use_schema_guess cx:hl_use_schema))

  ;; The last part of a library name: M of `(ychr ground-types M)`, which is the
  ;; `M.chr` a guess is about (§6.4), and P of `(ychr generated P)`, which is
  ;; the directory one is about (§6.5).
  (define (last-part library)
    (let loop ([rest (cs:library_name-parts library)] [acc ""])
      (if (null? rest) acc (loop (cdr rest) (car rest)))))

  ;; Why a link is a guess, as G5's ` (guess: …)` tail, and the empty string for
  ;; a link the lookup is sure of (spec §4.6, §5.5, §7). The reason is the
  ;; entry's, put on it where the file was chosen (§6.3, code-explorer
  ;; chr-index), or a Note's when §7's lookup had to leave the citing file to
  ;; find it. A Scheme file is in no `.chr` group's directory, so the `.chr`
  ;; pages' "in this directory or chr/" would be false here: a Scheme file's
  ;; guess says what §6.3 did instead. This is chr-markup's `guess-tail` with
  ;; those sentences changed, and T08 words both.
  (define (guess-tail guess library)
    (if guess
        (match guess
          [(cr:guess_third_step count)
           (let ([module (last-part library)]
                 [program? (some? (program-name library))])
             ;; §6.3's third step chose among files for a schema and among the
             ;; directories themselves for a program (§6.5), and a program need
             ;; have no `P.chr` at all: `tests/unit/data/makerless/` has none,
             ;; so a sentence about files of that name would be false.
             (if program?
                 (if (> count 1)
                     (string-append " (guess: " (number->string count)
                                    " directories named " module ")")
                     (string-append " (guess: no " module
                                    " outside a test data directory)"))
                 (if (> count 1)
                     (string-append " (guess: " (number->string count)
                                    " files named " module ".chr)")
                     (string-append " (guess: no " module
                                    ".chr outside a test data directory)"))))]
          ;; A schema entry's reason is `chr-schema-file`'s, and that answers
          ;; with one module's file and never ties (§5.5: an import form is
          ;; written, not looked up), so this arm cannot be reached. It is here
          ;; because the match has to be total, and the sentence is the one a
          ;; `.chr` page writes for the same reason (D22).
          [(cr:guess_ambiguous) " (guess: another import provides it too)"]
          ;; A Note's reason is §7's, and its words are (code-explorer
          ;; note-text)'s: a citation of another file's Note says it the way
          ;; both languages say it.
          [(cr:guess_note_elsewhere) (note-guess-tail #t)]
          ;; No Scheme file makes a `host:` call, so this arm cannot be
          ;; reached; it is here because the match has to be total.
          [(cr:guess_one_top_level)
           " (guess: one top-level definition of that name in the repo)"])
        ""))


  ;; Is def one the references pages list (spec §8)? A name the export list
  ;; holds and the file does not define is the one definition they do not: it is
  ;; an `exp:` anchor and takes no link (cx_page's Note [A definition's name
  ;; keeps its anchor]).
  (define (entry? def)
    (not (cs:def_export? (cs:definition-kind def))))

  ;; The piece a name site is: the run the page writes for it, and what its
  ;; tooltip says (spec §4.4, §4.6). A top-level definition's anchor is in
  ;; this page, a binder's is its line, and an imported name's is the other
  ;; page, reached the way the frame reaches anything outside this one.
  ;; text is what the engine hands the piece (see add-site-pieces! in
  ;; (code-explorer markup)); path is the file the page draws, which the entry
  ;; a definition's name links to is found by (§8).
  (define (role-piece role text path depth facts)
    (let ([own (cs:page_facts-library facts)])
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
         ;; The span inside the link to its entry (§4.4, §8); the two runs that
         ;; stay bare are the Note's.
         (let ([anchor (cs:definition-anchor def)])
           (if (or (string=? text "") (not (entry? def)))
               (cx:make-anchored cx:hl_def anchor text)
               (cx:make-def_link cx:hl_def (refs-href path depth anchor) anchor
                                 text)))]
        [(cs:imported library path anchor)
         (cx:make-linked cx:hl_use (page-href path (some anchor) depth)
                         (string-append (library->string library) " " path)
                         text)]
        [(cs:generated library path anchor label guess)
         (cx:make-linked (generated-mark guess) (page-href path anchor depth)
                         (string-append label " in " (library->string library)
                                        (guess-tail guess library))
                         text)]
        [(cs:library_ref library path)
         (library-ref-piece library path depth own text)]
        ;; A citation is a link to the Note it names (§7), and a miss is the
        ;; text its comment holds: no link, and the comment's own class, since a
        ;; citation that finds no Note is still prose (§4.4).
        [(cs:citation target anchor library module guess _)
         (cx:make-linked (if guess cx:hl_use_guess cx:hl_use)
                         (note-href target anchor path depth)
                         (note-tooltip target library module path guess)
                         text)]
        [(cs:citation_miss title run) (cx:make-marked cx:hl_comment text)])))

  ;; The href that opens anchor on the page of path, from a page depth steps
  ;; below the output root (§4.4). No anchor is the whole page and no fragment,
  ;; which is `imported_generated`'s option and not a string's value: a maker
  ;; names no declaration of `P.chr`, and `page#` is a fragment no page has
  ;; (§6.5, and the type's own doc in (ychr ground-types cx_scheme)).
  (define (page-href path anchor depth)
    (let ([page (string-append (up-prefix depth) (page-name path))])
      (if anchor (string-append page "#" anchor) page)))

  ;; The href a citation's link opens (§4.4, §7): this page's own anchor when
  ;; the Note is in the file the page draws, and the Note's page otherwise.
  (define (note-href target anchor path depth)
    (if (string=? target path)
        (string-append "#" anchor)
        (page-href target (some anchor) depth)))

  ;; What a citation's tooltip says (§4.6, §7, T07's decision 5): the Note is in
  ;; this file, in a library the page names, in a module it names — a `.chr`
  ;; file declares no library — or, when the run has neither, in the file — and
  ;; a guess says why it is one, as every guess does (guess-tail).
  (define (note-tooltip target library module path guess)
    (string-append "note: defined in "
                   (cond
                     [(string=? target path) "this file"]
                     [library (library->string library)]
                     [module module]
                     [else target])
                   (note-guess-tail (some? guess))))

  ;; The body of a Scheme page with its names linked and its definitions
  ;; anchored (spec §4.4): the same pieces T02 drew, plus a site per name.
  ;; text and result are one read of the file (§5.1); path is the file the page
  ;; draws, which the entry a definition's name links to is found by (§8); depth
  ;; is where the page stands in the output tree; facts is what the resolver made
  ;; of it.
  (define (scheme-linked-body text result path depth facts)
    (match result
      [(cs:read_ok tokens _)
       (cx:make-code_body
        (markup-lines text (tokens->markup-tokens tokens)
                      (map (lambda (occ)
                             (occurrence->markup-site occ path depth facts))
                           (cs:resolved-occurrences
                            (cs:page_facts-resolved facts)))))]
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
