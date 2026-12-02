;;; Tests for (code-explorer chr-markup) and (code-explorer chr-words): the
;;; class of a `.chr` token, the positional directive rule, the banner's four
;;; sentences, and the word lists T03 will share (spec §4.3, §3, §6.1, §6.2,
;;; D22, G8, D31). Data only: a body is compared through the views below,
;;; never as HTML.
(import (chezscheme) (code-explorer chr-markup) (code-explorer chr-read)
        (code-explorer chr-words) (code-explorer tests harness)
        (vhc match) (prefix (ychr ground-types cx_page) cx:)
        (prefix (ychr ground-types cx_chr) cr:))

;;; Views

;; A class as the word a page writes (spec §4.3).
(define (class-of mark)
  (match mark
    [(cx:hl_comment) "comment"]
    [(cx:hl_string) "string"]
    [(cx:hl_literal) "literal"]
    [(cx:hl_keyword) "keyword"]
    [(cx:hl_variable) "variable"]
    [(cx:hl_directive) "directive"]
    [(cx:hl_operator) "operator"]
    [(cx:hl_def) "def"]
    [(cx:hl_use) "use"]
    [(cx:hl_local) "use local"]
    [(cx:hl_unresolved) "unresolved"]))

;; A piece as the checks compare it: plain source, or a class and its text.
(define (piece-view piece)
  (match piece
    [(cx:plain str) (list 'plain str)]
    [(cx:marked mark str) (list 'marked (class-of mark) str)]
    [(cx:anchored mark anchor str) (list 'anchored (class-of mark) anchor str)]
    [(cx:linked mark href title str) (list 'linked (class-of mark) href title str)]))

;; The classes of a text's tokens, in file order, as (text . class) pairs:
;; the word a page writes, or "plain" for a token it leaves alone. The
;; directive heads come from the sentences, as chr-body works them out.
(define (classes-of text)
  (match (read-chr text)
    [(cr:read_ok tokens sentences)
     (let ([heads (directive-heads sentences)])
       (map (lambda (tok)
              (cons (cr:token-text tok)
                    (let ([mark (chr-marked-kind tok heads)])
                      (if mark (class-of mark) "plain"))))
            tokens))]
    [(cr:read_failed (cr:read_error reason line col))
     (list 'error reason line col)]))

;; The tokens a page marks, as the entries classes-of gives for them alone.
(define (marked-of text)
  (filter (lambda (entry) (not (string=? (cdr entry) "plain"))) (classes-of text)))

;; The pieces of a text's lines, as the checks compare them, or its banner
;; and its plain lines when it does not read.
(define (lines-of text)
  (match (chr-body text (read-chr text))
    [(cx:code_body lines) (map (lambda (pieces) (map piece-view pieces)) lines)]
    [(cx:broken_body banner lines) (list 'broken banner lines)]
    [(cx:text_body lines) (list 'text lines)]
    [(cx:stub_body reason size) (list 'stub reason size)]))

;; The sentence a broken text's page shows.
(define (banner-of text)
  (match (chr-body text (read-chr text))
    [(cx:broken_body banner lines) banner]
    [(cx:code_body lines) 'read]
    [(cx:text_body lines) 'read]
    [(cx:stub_body reason size) 'read]))

;;; The class table (spec §4.3), as data

;; One token of each kind, and the word a page gives it: a comment, a string
;; and a number, the operators, the variables, and an atom that is neither a
;; directive head nor a keyword. The separators, the brackets and the clause
;; end are plain: none of them is a value.
(check-equal! "chr-markup: the class table"
              (list (cons "% c" "comment")
                    (cons "\"s\"" "string")
                    (cons "12" "literal")
                    (cons "--->" "operator")
                    (cons "::" "operator")
                    (cons "<=>" "operator")
                    (cons "->" "operator")
                    (cons "X" "variable")
                    (cons "_" "variable")
                    (cons "foo" "plain")
                    (cons "(" "plain")
                    (cons ")" "plain")
                    (cons "[" "plain")
                    (cons "]" "plain")
                    (cons "," "plain")
                    (cons "|" "plain")
                    (cons ";" "plain")
                    (cons "." "plain"))
              (classes-of "% c\n\"s\" 12 ---> :: <=> -> X _ foo ( ) [ ] , | ; ."))

;; A class reaches the piece the engine draws: the page's line, one piece.
(check-equal! "chr-markup: the class of a piece"
              (list (list (list 'marked "literal" "12")))
              (lines-of "12"))

;;; The directive class is positional (Note [A directive is a position, not a
;;; word] in (code-explorer chr-markup), plan finding 3)

(check-equal! "chr-markup: :- module puts directive on module"
              (list (cons ":-" "operator")
                    (cons "module" "directive")
                    (cons "/" "operator")
                    (cons "0" "literal"))
              (marked-of ":- module(deep, [type(flag/0)])."))

(check-equal! "chr-markup: :- chr_type puts directive on chr_type"
              (list (cons ":-" "operator")
                    (cons "chr_type" "directive")
                    (cons "--->" "operator"))
              (marked-of ":- chr_type flag ---> yes ; no."))

(check-equal! "chr-markup: :- use_module puts directive on use_module"
              (list (cons ":-" "operator") (cons "use_module" "directive"))
              (marked-of ":- use_module(scheme)."))

;; The corpus's own counter-case: `module` is a field label in ten tracked
;; files — `checker/{check_schema,scope,sigs,sx,ty,xpat}.chr`,
;; `vhc/chr/{core,iface,ir}.chr` and `code-explorer/chr/cx_chr.chr`, fifteen
;; occurrences — and a field label is no directive. This is the check that
;; fails the day someone turns the class into a lookup by text.
(check-equal! "chr-markup: a field label named module is no directive"
              (list (cons ":-" "operator")
                    (cons "chr_type" "directive")
                    (cons "--->" "operator")
                    (cons "::" "operator"))
              (marked-of ":- chr_type con ---> con(module :: symbol)."))

;; A quoted atom names a term, so it heads nothing: the rule asks the flag
;; first and the words never.
(check-equal! "chr-markup: a quoted atom after :- heads no directive"
              (list (cons ":-" "operator") (cons "'chr_type'" "plain")
                    (cons "." "plain"))
              (classes-of ":- 'chr_type'."))

;;; Keywords, and the quoted flag (spec §6.1, last paragraph)

(check-equal! "chr-markup: the word operators are keywords"
              (make-list 9 "keyword")
              (map cdr (classes-of "fun end is when requiring refining mod div rem")))

(check-equal! "chr-markup: a quoted atom is no keyword"
              (list (cons "'fun'" "plain")
                    (cons "(" "plain")
                    (cons "X" "variable")
                    (cons ")" "plain")
                    (cons "'chr_type'" "plain"))
              (classes-of "'fun'(X) 'chr_type'"))

;;; The banner (spec §3, D22, G8)

;; G8's four sentences, verbatim, and at the line the bad token or bracket
;; starts on: the column the reader also knows is not in the sentence.
(check-equal! "chr-markup: G8's four sentences"
              (list (string-append
                     "Not highlighted: line 1 opens a string that never ends."
                     " The page is plain text (spec §3, D22).")
                    (string-append
                     "Not highlighted: line 1 opens a quoted atom that never ends."
                     " The page is plain text (spec §3, D22).")
                    (string-append
                     "Not highlighted: line 1 opens a bracket that never closes."
                     " The page is plain text (spec §3, D22).")
                    (string-append
                     "Not highlighted: line 1 closes a bracket that was never opened."
                     " The page is plain text (spec §3, D22)."))
              (list (banner-of "\"abc")
                    (banner-of "'ab")
                    (banner-of ":- module(m")
                    (banner-of "f(a))")))

;; N is the line the token starts on, not the line the file ends on.
(check-equal! "chr-markup: the banner names the token's own line"
              (string-append
               "Not highlighted: line 3 opens a quoted atom that never ends."
               " The page is plain text (spec §3, D22).")
              (banner-of "a.\nb.\n'x"))

;; A failed read is the banner over plain lines: no line of it is a piece,
;; so nothing in it can carry a class or a class's lie.
(check-equal! "chr-markup: a failed read is the banner and plain lines"
              (list 'broken
                    (string-append
                     "Not highlighted: line 1 opens a bracket that never closes."
                     " The page is plain text (spec §3, D22).")
                    (list ":- module(m" "x"))
              (lines-of ":- module(m\nx"))

;;; The words (spec §6.1, §6.2; Note [Which words are directives] in
;;; (code-explorer chr-words))

;; The sixteen a directive may head with: §6.2's table and the fourteen
;; prefix words of YCHR's builtinOps at the pin.
(define directive-spellings
  (list "module" "use_module" "chr_constraint" "chr_type" "opaque_type"
        "function" "open_function" "class" "open_class" "extend_class_type"
        "extend_class" "extend_function" "inline" "constraint_use" "macro"
        "macro_decls"))

;; The six §6.2 gives a row: the four that declare a type or a name, module,
;; and use_module.
(define declaring-spellings
  (list "module" "use_module" "chr_type" "opaque_type" "chr_constraint"
        "function"))

(check-equal! "chr-words: the sixteen directive words"
              (make-list 16 #t)
              (map directive-word? directive-spellings))

(check-equal! "chr-words: no other word is a directive"
              (list #f #f #f #f #f)
              (list (directive-word? "type")
                    (directive-word? "modules")
                    (directive-word? "fun")
                    (directive-word? "Module")
                    (directive-word? "")))

(check-equal! "chr-words: the nine keyword words"
              (make-list 9 #t)
              (map keyword-word?
                   (list "is" "when" "requiring" "refining" "fun" "end"
                         "mod" "div" "rem")))

(check-equal! "chr-words: no other word is a keyword"
              (list #f #f #f)
              (list (keyword-word? "chrs") (keyword-word? "op") (keyword-word? "")))

;; The pin between T02's class and T03's parser: every declaring word is a
;; directive word, and strictly fewer of them, so the two lists cannot drift
;; apart in silence.
(check-equal! "chr-words: the declaring words are directive words"
              (list 6 (make-list 6 #t))
              (list (length declaring-spellings)
                    (map (lambda (name)
                           (and (declaring-directive-word? name)
                                (directive-word? name)))
                         declaring-spellings)))

(check-equal! "chr-words: ten of the sixteen declare nothing"
              (list 10 '())
              (list (length
                     (filter (lambda (name) (not (declaring-directive-word? name)))
                             directive-spellings))
                    (filter declaring-directive-word?
                            (list "inline" "class" "macro" "macro_decls"))))
