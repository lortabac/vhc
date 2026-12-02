;;; Tests for (code-explorer scheme-read): the tokens of a text with
;;; their positions, and its forms (spec §5.1). Every case is a string in
;;; this file: a fixture under tests/fixtures/ would move the goldens.
(import (chezscheme) (code-explorer scheme-read) (code-explorer tests harness)
        (vhc std) (vhc match) (prefix (ychr ground-types cx_scheme) cs:))

;;; Views. A token is a record, so the checks compare its four fields, and
;;; the kind compares as the symbol the generated library defines.

(define (token-view tok)
  (list (cs:token-kind tok) (cs:token-text tok)
        (cs:token-line tok) (cs:token-col tok)))

;; The shape of one form: atoms by text, groups with their brackets and
;; their items, quoted with its mark.
(define (form-view form)
  (match form
    [(cs:atom tok) (list 'atom (cs:token-text tok))]
    [(cs:group open items close)
     (list 'group (cs:token-text open) (map form-view items)
           (cs:token-text close))]
    [(cs:quoted mark inner) (list 'quoted (cs:token-text mark)
                                  (form-view inner))]))

;; The tokens of a text, or ('error reason line col).
(define (tokens-of text)
  (match (read-scheme text)
    [(cs:read_ok tokens _) (map token-view tokens)]
    [(cs:read_failed (cs:read_error reason line col))
     (list 'error reason line col)]))

;; The forms of a text, or ('error reason line col).
(define (forms-of text)
  (match (read-scheme text)
    [(cs:read_ok _ forms) (map form-view forms)]
    [(cs:read_failed (cs:read_error reason line col))
     (list 'error reason line col)]))

;; The bracket tokens of the first form of a text, or 'no-group when there
;; is no such form: a check prints that instead of raising.
(define (first-group-brackets text)
  (match (read-scheme text)
    [(cs:read_ok _ (cons (cs:group open _ close) _))
     (list (token-view open) (token-view close))]
    [(cs:read_ok _ _) 'no-group]
    [(cs:read_failed (cs:read_error reason line col))
     (list 'error reason line col)]))

;;; Tokens

(check-equal! "read: empty text has no tokens and no forms"
              (list '() '()) (list (tokens-of "") (forms-of "")))
(check-equal! "read: one identifier"
              (list (list cs:identifier "foo" 1 1)) (tokens-of "foo"))
(check-equal! "read: a line comment goes to the end of its line"
              (list (list cs:identifier "foo" 1 1)
                    (list cs:line_comment "; bar" 1 5)
                    (list cs:identifier "baz" 2 1))
              (tokens-of "foo ; bar\nbaz"))
(check-equal! "read: a block comment nests"
              (list (list cs:block_comment "#| a #| b |# c |#" 1 1)
                    (list cs:identifier "x" 1 19))
              (tokens-of "#| a #| b |# c |# x"))
(check-equal! "read: a block comment over two lines is one token"
              (list (list cs:block_comment "#| a\nb |#" 1 1)
                    (list cs:identifier "x" 2 6))
              (tokens-of "#| a\nb |# x"))
(check-equal! "read: a string over two lines is one token"
              (list (list cs:string_lit "\"a\nb\"" 1 1)
                    (list cs:identifier "x" 2 4))
              (tokens-of "\"a\nb\" x"))
(check-equal! "read: a verbatim symbol over two lines is one token"
              (list (list cs:identifier "|a\nb|" 1 1)
                    (list cs:identifier "x" 2 4))
              (tokens-of "|a\nb| x"))
(check-equal! "read: a shebang line is a line comment"
              (list (list cs:line_comment "#!/usr/bin/env -S scheme --script" 1 1)
                    (list cs:open_bracket "(" 2 1)
                    (list cs:identifier "x" 2 2)
                    (list cs:close_bracket ")" 2 3))
              (tokens-of "#!/usr/bin/env -S scheme --script\n(x)"))
;; A script's first line is a line comment whatever follows the #! (D41):
;; Chez's own scripts open with #!r6rs, #!chezscheme or a #!/usr/bin/env
;; line, and a tracked spike opens with #!chezscheme. A #! anywhere else is
;; still an other literal.
(check-equal! "read: a #!chezscheme first line is a line comment"
              (list (list cs:line_comment "#!chezscheme" 1 1)
                    (list cs:open_bracket "(" 2 1)
                    (list cs:identifier "x" 2 2)
                    (list cs:close_bracket ")" 2 3))
              (tokens-of "#!chezscheme\n(x)"))
(check-equal! "read: a #!r6rs first line is a line comment"
              (list (list cs:line_comment "#!r6rs" 1 1))
              (tokens-of "#!r6rs\n"))
(check-equal! "read: a #! at 1,3 is an other literal"
              (list (list cs:identifier "x" 1 1)
                    (list cs:other_lit "#!eof" 1 3))
              (tokens-of "x #!eof"))
(check-equal! "read: a #! on the first character is the only shebang"
              (list (list cs:identifier "x" 1 1)
                    (list cs:other_lit "#!/foo" 2 1))
              (tokens-of "x\n#!/foo"))
(check-equal! "read: char literals, a name or one character"
              (list (list cs:char_lit "#\\(" 1 1)
                    (list cs:char_lit "#\\space" 1 5)
                    (list cs:char_lit "#\\\"" 1 13)
                    (list cs:char_lit "#\\\\" 1 17))
              (tokens-of "#\\( #\\space #\\\" #\\\\"))
(check-equal! "read: a #\\ and the newline after it is that character"
              (list (list cs:char_lit "#\\\n" 1 1)
                    (list cs:open_bracket "(" 2 1)
                    (list cs:identifier "x" 2 2)
                    (list cs:close_bracket ")" 2 3))
              (tokens-of "#\\\n(x)"))
(check-equal! "read: a #\\ at the end of the file is the whole token"
              (list (list cs:char_lit "#\\" 1 1))
              (tokens-of "#\\"))
(check-equal! "read: a string keeps its escapes, its ; and its ("
              (list (list cs:string_lit "\"a\\\"b;(\"" 1 1))
              (tokens-of "\"a\\\"b;(\""))
(check-equal! "read: a verbatim symbol is one identifier"
              (list (list cs:identifier "|sym with spaces|" 1 1))
              (tokens-of "|sym with spaces|"))
(check-equal! "read: a verbatim symbol takes an escaped |"
              (list (list cs:identifier "|a\\|b|" 1 1)
                    (list cs:identifier "x" 1 8))
              (tokens-of "|a\\|b| x"))
(check-equal! "read: a number is whatever string->number reads"
              (list (list cs:number_lit "#x1f" 1 1)
                    (list cs:number_lit "1/2" 1 6)
                    (list cs:number_lit "1e3" 1 10)
                    (list cs:number_lit "+inf.0" 1 14))
              (tokens-of "#x1f 1/2 1e3 +inf.0"))
(check-equal! "read: ... + and - are identifiers"
              (list (list cs:identifier "..." 1 1)
                    (list cs:identifier "+" 1 5)
                    (list cs:identifier "-" 1 7))
              (tokens-of "... + -"))
(check-equal! "read: a lone . is the dot token"
              (list (list cs:dot "." 1 1)) (tokens-of "."))
(check-equal! "read: the quasiquote and unquote marks"
              (list (list cs:quasiquote_mark "`" 1 1)
                    (list cs:open_bracket "(" 1 2)
                    (list cs:identifier "a" 1 3)
                    (list cs:unquote_mark "," 1 5)
                    (list cs:identifier "b" 1 6)
                    (list cs:unquote_splice_mark ",@" 1 8)
                    (list cs:identifier "c" 1 10)
                    (list cs:close_bracket ")" 1 11))
              (tokens-of "`(a ,b ,@c)"))
(check-equal! "read: #( is an open bracket"
              (list (list cs:open_bracket "#(" 1 1)
                    (list cs:number_lit "1" 1 3)
                    (list cs:number_lit "2" 1 5)
                    (list cs:close_bracket ")" 1 6))
              (tokens-of "#(1 2)"))
(check-equal! "read: #vu8( is one open bracket"
              (list (list cs:open_bracket "#vu8(" 1 1)
                    (list cs:number_lit "1" 1 6)
                    (list cs:number_lit "2" 1 8)
                    (list cs:close_bracket ")" 1 9))
              (tokens-of "#vu8(1 2)"))
(check-equal! "read: #3( is one open bracket"
              (list (list cs:open_bracket "#3(" 1 1)
                    (list cs:number_lit "1" 1 4)
                    (list cs:number_lit "2" 1 6)
                    (list cs:number_lit "3" 1 8)
                    (list cs:close_bracket ")" 1 9))
              (tokens-of "#3(1 2 3)"))
(check-equal! "read: #' #` #, #,@ are one mark token each"
              (list (list cs:other_lit "#'" 1 1)
                    (list cs:other_lit "#`" 1 4)
                    (list cs:other_lit "#," 1 7)
                    (list cs:other_lit "#,@" 1 10)
                    (list cs:identifier "x" 1 14))
              (tokens-of "#' #` #, #,@ x"))
;; The case that fails if the scan ever stops at a form it doesn't know.
(check-equal! "read: an unknown form does not stop the scan"
              (list (list cs:other_lit "#<void>" 1 1)
                    (list cs:other_lit "#%foo" 1 9)
                    (list cs:other_lit "#!eof" 1 15)
                    (list cs:other_lit "#;" 1 21)
                    (list cs:open_bracket "(" 1 24)
                    (list cs:identifier "a" 1 25)
                    (list cs:close_bracket ")" 1 26)
                    (list cs:line_comment "; c" 1 28))
              (tokens-of "#<void> #%foo #!eof #; (a) ; c"))
(check-equal! "read: CRLF and a tab count one character each"
              (list (list cs:identifier "foo" 1 1)
                    (list cs:identifier "bar" 2 2))
              (tokens-of "foo\r\n\tbar"))

;;; Forms

(check-equal! "forms: a group holds its items"
              (list (list 'group "("
                          (list (list 'atom "a")
                                (list 'group "(" (list (list 'atom "b")) ")")
                                (list 'atom "1"))
                          ")"))
              (forms-of "(a (b) 1)"))
(check-equal! "forms: a group keeps its bracket tokens"
              (list (list cs:open_bracket "(" 1 1)
                    (list cs:close_bracket ")" 1 9))
              (first-group-brackets "(a (b) 1)"))
(check-equal! "forms: a comment is a token, not a form"
              (list (list 'atom "foo") (list 'atom "baz"))
              (forms-of "foo ; bar\nbaz"))
(check-equal! "forms: a string and a char are atoms"
              (list (list 'group "("
                          (list (list 'atom "f") (list 'atom "\"s\"")
                                (list 'atom "#\\a"))
                          ")"))
              (forms-of "(f \"s\" #\\a)"))
(check-equal! "forms: any close bracket closes the innermost open"
              (list (list 'group "(" (list (list 'atom "a")) "]"))
              (forms-of "(a]"))
(check-equal! "forms: a mark inside a group quotes what follows"
              (list (list 'group "("
                          (list (list 'atom "f")
                                (list 'quoted "'" (list 'atom "x")))
                          ")"))
              (forms-of "(f 'x)"))
(check-equal! "forms: every quoting mark folds onto what follows"
              (list (list 'quoted "`"
                          (list 'group "("
                                (list (list 'atom "a")
                                      (list 'quoted "," (list 'atom "b"))
                                      (list 'quoted ",@" (list 'atom "c")))
                                ")")))
              (forms-of "`(a ,b ,@c)"))
(check-equal! "forms: a quote marks the group after it"
              (list (list 'quoted "'"
                          (list 'group "("
                                (list (list 'atom "a") (list 'atom "b")) ")")))
              (forms-of "'(a b)"))
(check-equal! "forms: two quotes nest"
              (list (list 'quoted "'" (list 'quoted "'" (list 'atom "a"))))
              (forms-of "''a"))
(check-equal! "forms: a mark with nothing after it stays an atom"
              (list (list 'atom "'")) (forms-of "'"))
(check-equal! "forms: a mark that closes a group stays an atom"
              (list (list 'group "("
                          (list (list 'atom "a") (list 'atom "'")) ")"))
              (forms-of "(a ')"))

;;; Errors

(check-equal! "errors: an unterminated string"
              (list 'error cs:unterminated_string 1 1) (tokens-of "\"abc"))
(check-equal! "errors: an unterminated block comment"
              (list 'error cs:unterminated_block_comment 1 1) (tokens-of "#| a"))
(check-equal! "errors: an unterminated verbatim symbol"
              (list 'error cs:unterminated_symbol 1 1) (tokens-of "|a"))
(check-equal! "errors: a close with no open"
              (list 'error cs:unexpected_close 1 4) (forms-of "(a))"))
(check-equal! "errors: the innermost opener that never closed"
              (list 'error cs:unclosed_bracket 2 1) (forms-of "(a\n(b"))

;;; Real files

;; The tokens of a text, or '() when it doesn't read: for counting the
;; kinds of one real file.
(define (token-list text)
  (match (read-scheme text)
    [(cs:read_ok tokens _) tokens]
    [(cs:read_failed _) '()]))

;; The texts of the tokens of text that are of that kind, in file order.
(define (texts-of-kind text kind)
  (map cs:token-text
       (filter (lambda (tok) (eq? (cs:token-kind tok) kind))
               (token-list text))))

;; Does the whole text read?
(define (reads-ok? text)
  (match (read-scheme text)
    [(cs:read_ok _ _) #t]
    [(cs:read_failed _) #f]))

;; The first line of str, its newline dropped.
(define (first-line str)
  (let loop ([i 0])
    (cond
      [(>= i (string-length str)) str]
      [(char=? (string-ref str i) #\newline) (substring str 0 i)]
      [else (loop (+ i 1))])))

;; The first token of text as the checks compare it, or 'no-first-token
;; when the text has no token or the read failed: a check prints that
;; instead of raising on the fields of a token that is not there.
(define (first-token-view text)
  (match (read-scheme text)
    [(cs:read_ok (cons tok _) _) (token-view tok)]
    [(cs:read_ok _ _) 'no-first-token]
    [(cs:read_failed _) 'no-first-token]))

(check! "read: code-explorer/text.sls reads"
        (reads-ok? (read-file->string "code-explorer/text.sls")))
(check! "read: checker/prims/chez.scm reads"
        (reads-ok? (read-file->string "checker/prims/chez.scm")))
(check! "read: bin/vhc-check reads" (reads-ok? (read-file->string "bin/vhc-check")))
(check! "read: vhc/match.sls reads" (reads-ok? (read-file->string "vhc/match.sls")))
;; vhc/match.sls is the file the #' rule came from: every one of its #' is
;; one other literal, and no bare # token is left over from a split.
(check-equal! "read: vhc/match.sls has no bare # token"
              '()
              (filter (lambda (str) (string=? str "#"))
                      (texts-of-kind (read-file->string "vhc/match.sls")
                                     cs:other_lit)))
(check! "read: vhc/match.sls holds its #' as one other literal"
        (let ([texts (texts-of-kind (read-file->string "vhc/match.sls")
                                    cs:other_lit)])
          (> (length (filter (lambda (str) (string=? str "#'")) texts)) 0)))
(let ([text (read-file->string "bin/vhc-check")])
  ;; The whole first line, #! and all, is one comment token at 1,1.
  (check-equal! "read: bin/vhc-check starts with its shebang comment"
                (list cs:line_comment (first-line text) 1 1)
                (first-token-view text)))
