;;; Tests for (checker read): positions, the syn tree, and one diag per
;;; bad file.
(import (chezscheme) (tests harness) (vhc std)
        (only (ychr runtime) ground?)
        (checker read)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types syn) syn:)
        (prefix (ychr ground-types check_diag) diag:))

;;; Helpers

;; Reads text as the file t.sls. Returns the syn (or #f) and the diags.
(define (read-text text)
  (read-library "t.sls" text))

;; The syn of text. Fails the test run when there is a diag.
(define (read-ok name text)
  (let-values ([(s diags) (read-text text)])
    (check-equal! (string-append name ": no diags") '() (map diag-summary diags))
    s))

;; (line col) of a loc.
(define (loc->list l)
  (list (sx:loc-line l) (sx:loc-col l)))

;; (line col) of a syn.
(define (pos s)
  (loc->list (syn:syn-loc s)))

;; The items of a list or vector syn.
(define (items s)
  (let ([f (syn:syn-form s)])
    (cond
      [(syn:s_list? f) (syn:s_list-items f)]
      [(syn:s_vector? f) (syn:s_vector-items f)]
      [(syn:s_dotted? f) (syn:s_dotted-items f)]
      [else (error 'items "not a list" s)])))

;; Item i of a list syn.
(define (item s i)
  (list-ref (items s) i))

;; The syn without positions: atoms as is, (list x ...),
;; (dotted (x ...) tail), (vector x ...).
(define (shape s)
  (let ([f (syn:syn-form s)])
    (cond
      [(syn:s_symbol? f) (syn:s_symbol-name f)]
      [(syn:s_number? f) (syn:s_number-value f)]
      [(syn:s_string? f) (syn:s_string-value f)]
      [(syn:s_char? f) (syn:s_char-value f)]
      [(syn:s_bool? f) (syn:s_bool-value f)]
      [(syn:s_list? f) (cons 'list (map shape (syn:s_list-items f)))]
      [(syn:s_dotted? f)
       (list 'dotted (map shape (syn:s_dotted-items f)) (shape (syn:s_dotted-tail f)))]
      [(syn:s_vector? f) (cons 'vector (map shape (syn:s_vector-items f)))]
      [else (error 'shape "not a form" f)])))

;; Every node with its position, in reading order: ((line col shape) ...).
;; Lists, dotted lists and vectors show up as list, dotted or vector.
(define (all-pos s)
  (let ([f (syn:syn-form s)])
    (cons (append (pos s)
                  (list (cond
                          [(syn:s_list? f) 'list]
                          [(syn:s_dotted? f) 'dotted]
                          [(syn:s_vector? f) 'vector]
                          [else (shape s)])))
          (apply append
                 (map all-pos
                      (cond
                        [(syn:s_dotted? f)
                         (append (syn:s_dotted-items f) (list (syn:s_dotted-tail f)))]
                        [(or (syn:s_list? f) (syn:s_vector? f)) (items s)]
                        [else '()]))))))

;; (code line col message) of a diag.
(define (diag-summary d)
  (append (list (let ([c (diag:diag-code d)])
                  (cond
                    [(diag:read_error? c) 'read_error]
                    [(diag:bad_library? c) 'bad_library]
                    [else 'other])))
          (loc->list (diag:diag-loc d))
          (list (diag:diag-message d))))

;; Checks that text gives no syn and one diag with code at line:col,
;; and that the diag is a well-formed error.
(define (check-bad! name text code line col)
  (let-values ([(s diags) (read-text text)])
    (check-equal! (string-append name ": no syn") #f s)
    (check-one-diag! name diags code line col)))

;; Checks that diags is one well-formed error diag with code at
;; line:col.
(define (check-one-diag! name diags code line col)
  (check-equal! (string-append name ": one diag") 1 (length diags))
  (unless (null? diags)
    (let ([d (car diags)])
      (check! (string-append name ": diag?") (diag:diag? d))
      (check! (string-append name ": ground?") (ground? d))
      (check! (string-append name ": error") (diag:error? (diag:diag-severity d)))
      (check-equal! (string-append name ": file") "t.sls"
                    (sx:loc-file (diag:diag-loc d)))
      (check-equal! (string-append name ": code and loc")
                    (list code line col)
                    (list-head (diag-summary d) 3)))))

;; The message of the only diag of text.
(define (message-of text)
  (let-values ([(s diags) (read-text text)])
    (diag:diag-message (car diags))))

;;; Positions

(let ([s (read-ok "nested" "(a\n  (b c)\n   (d (e)))")])
  (check-equal! "nested: positions"
                '((1 1 list) (1 2 a)
                  (2 3 list) (2 4 b) (2 6 c)
                  (3 4 list) (3 5 d) (3 7 list) (3 8 e))
                (all-pos s))
  (check! "nested: syn-type?" (syn:syn-type? s))
  (check! "nested: ground?" (ground? s)))

(let ([s (read-ok "string" "(x \"one\ntwo\n\" y\n z)")])
  (check-equal! "string with newlines"
                '((1 1 list) (1 2 x) (1 4 "one\ntwo\n") (3 3 y) (4 2 z))
                (all-pos s)))

(let ([s (read-ok "datum comment" "(a #;(b\n c) d #;\ne)")])
  (check-equal! "#; positions" '((1 1 list) (1 2 a) (2 5 d)) (all-pos s)))

(let ([s (read-ok "block comment" "(a #| x\n #| y |#\n |# b)")])
  (check-equal! "#| |# positions" '((1 1 list) (1 2 a) (3 5 b)) (all-pos s)))

(let ([s (read-ok "line comment" "; hi\n(a ; there\n b)")])
  (check-equal! "; positions" '((2 1 list) (2 2 a) (3 2 b)) (all-pos s)))

(let ([s (read-ok "brackets" "(let ([x 1])\n  x)")])
  (check-equal! "brackets: shape" '(list let (list (list x 1)) x) (shape s))
  (check-equal! "brackets: positions" '((1 7) (2 3))
                (map pos (list (item (item s 1) 0) (item s 2)))))

;; Columns count characters, not bytes.
(let ([s (read-ok "unicode" "(λ λx)")])
  (check-equal! "λ: positions" '((1 1 list) (1 2 λ) (1 4 λx)) (all-pos s)))

;; A tab is one column. In CRLF text the \r is the last char of a line.
(let ([s (read-ok "crlf" "(a\r\n\tb)")])
  (check-equal! "CRLF and tab" '((1 1 list) (1 2 a) (2 2 b)) (all-pos s)))

;;; Shapes

(let ([s (read-ok "atoms" "(a 1 2.5 \"s\" #\\c #t #f ())")])
  (check-equal! "atoms: shape" '(list a 1 2.5 "s" #\c #t #f (list)) (shape s))
  (check! "atoms: ground?" (ground? s)))

(check-equal! "vector" '(vector 1 (vector a))
              (shape (read-ok "vector" "#(1 #(a))")))

(let ([s (read-ok "dotted" "(a b . c)")])
  (check-equal! "dotted: shape" '(dotted (a b) c) (shape s))
  (check-equal! "dotted: tail position" '(1 8)
                (pos (syn:s_dotted-tail (syn:syn-form s)))))

;; An annotated cdr that holds a list is merged.
(check-equal! "(a . (b c)) is a list" '(list a b c)
              (shape (read-ok "merge" "(a . (b c))")))
(check-equal! "(a . ()) is a list" '(list a)
              (shape (read-ok "merge ()" "(a . ())")))
(check-equal! "(a . (b . c)) is one dotted" '(dotted (a b) c)
              (shape (read-ok "merge dotted" "(a . (b . c))")))
;; (a . 'b) is (a quote b): the bare quote takes the loc of the '.
(let ([s (read-ok "merge quote" "(a . 'b)")])
  (check-equal! "(a . 'b): shape" '(list a quote b) (shape s))
  (check-equal! "(a . 'b): positions"
                '((1 1 list) (1 2 a) (1 6 quote) (1 7 b))
                (all-pos s)))
;; The same for (a . ,x): unquote is an item, not the head.
(let ([s (read-ok "merge unquote" "`(a . ,x)")])
  (check-equal! "(a . ,x): shape" '(list quasiquote (list a unquote x)) (shape s))
  (check-equal! "(a . ,x): positions"
                '((1 1 list) (1 1 quasiquote) (1 2 list) (1 3 a) (1 7 unquote) (1 8 x))
                (all-pos s)))

;; The head of a quote form takes the loc of the quote char.
(let ([s (read-ok "quotes" "('x\n `y ,z ,@w #'v)")])
  (check-equal! "quotes: shape"
                '(list (list quote x) (list quasiquote y) (list unquote z)
                       (list unquote-splicing w) (list syntax v))
                (shape s))
  (check-equal! "quotes: positions"
                '((1 1 list)
                  (1 2 list) (1 2 quote) (1 3 x)
                  (2 2 list) (2 2 quasiquote) (2 3 y)
                  (2 5 list) (2 5 unquote) (2 6 z)
                  (2 8 list) (2 8 unquote-splicing) (2 10 w)
                  (2 12 list) (2 12 syntax) (2 14 v))
                (all-pos s)))

;; syn-datum is the datum without positions, at every node.
(let ([s (read-ok "datum" "(a 'b #(1 \"c\") (d . e) . (f))")])
  (check-equal! "datum: root" '(a 'b #(1 "c") (d . e) f) (syn:syn-datum s))
  (check-equal! "datum: item" ''b (syn:syn-datum (item s 1)))
  (check-equal! "datum: bare quote" 'quote (syn:syn-datum (item (item s 1) 0)))
  (check-equal! "datum: vector" '#(1 "c") (syn:syn-datum (item s 2))))

;;; One datum and nothing else

(let ([s (read-ok "spaces after" "(a)\n ; end\n")])
  (check-equal! "spaces after the form" '(list a) (shape s)))

(let-values ([(s diags) (read-text "(a)\n(b)")])
  (check-equal! "data after: the form is kept" '(list a) (shape s))
  (check-one-diag! "data after" diags 'bad_library 2 1))

;; Stops at the first trailing datum.
(let-values ([(s diags) (read-text "(a) b c")])
  (check-one-diag! "two data after" diags 'bad_library 1 5))

(let-values ([(s diags) (read-text "(a)\n  )")])
  (check-equal! "stray ): the form is kept" '(list a) (shape s))
  (check-one-diag! "stray ) after the form" diags 'read_error 2 3))

(check-equal! "data after: message" "data after the library form"
              (message-of "(a) b"))

(let-values ([(s diags) (read-text "(a)\n #| x")])
  (check-equal! "open #| after: the form is kept" '(list a) (shape s))
  (check-one-diag! "open #| after the form" diags 'read_error 2 2))

(let-values ([(s diags) (read-text "(a) #;")])
  (check-equal! "#; after: the form is kept" '(list a) (shape s))
  (check-one-diag! "#; after the form" diags 'read_error 1 5))

(check-bad! "empty" "" 'bad_library 0 0)
(check-bad! "only comments" "; a\n#| b |# #;(c)\n" 'bad_library 0 0)
(check-equal! "empty: message" "empty file" (message-of ""))

;;; Syntax errors: one diag at the reader's position

(check-bad! "unterminated list" "\n  (a (b)" 'read_error 2 3)
(check-equal! "unterminated list: message" "unexpected end-of-file reading list"
              (message-of "(a"))
(check-bad! "unterminated string" "(a\n \"bc)" 'read_error 2 2)
(check-bad! "stray )" "  )" 'read_error 1 3)
(check-bad! "two after dot" "(a . b c)" 'read_error 1 8)
;; Here Chez gives the end of the token: just after the ).
(check-bad! "nothing after dot" "(a . )" 'read_error 1 7)
(check-bad! "bad char" "(#\\xyz)" 'read_error 1 2)

;; Chez-only notation is an error: see Note [Reading as R6RS].
(check-bad! "#n=" "(a #0=(b))" 'read_error 1 4)
(check-bad! "#n#" "(a\n #0#)" 'read_error 2 2)
(check-bad! "#!eof" "(a #!eof)" 'read_error 1 4)
(check-bad! "#!eof at top" "#!eof" 'read_error 1 1)
(check-bad! "1+" "(1+ x)" 'read_error 1 2)
(check-bad! "box" "#&b" 'read_error 1 1)
(check-bad! "|sym|" "(|a b|)" 'read_error 1 2)

;; After #!chezscheme labels read again. They are caught at the #n#,
;; and a cycle doesn't hang the reader.
(check-bad! "cycle" "#!chezscheme\n#0=(a . #0#)" 'read_error 2 9)
(check-bad! "shared list" "#!chezscheme (#0=(a) #0#)" 'read_error 1 22)
(check-bad! "self in list" "#!chezscheme #0=(#0#)" 'read_error 1 18)
(check-bad! "shared vector" "#!chezscheme (#0=#(a) #0#)" 'read_error 1 23)
(check-bad! "label to itself" "#!chezscheme #0=#0#" 'read_error 1 14)
(check-equal! "cycle: message" "datum labels (#n= and #n#) are not allowed"
              (message-of "#!chezscheme #0=(a . #0#)"))
;; A repeat count is fine: the items share one loc.
(let ([s (read-ok "vector count" "#!chezscheme (#3(a))")])
  (check-equal! "vector count: positions"
                '((1 14 list) (1 15 vector) (1 18 a) (1 18 a) (1 18 a))
                (all-pos s)))
;; A label on an atom is harmless: the same atom twice.
(check-equal! "label on an atom" '(list a a)
              (shape (read-ok "label on an atom" "#!chezscheme (#0=a #0#)")))

;; Other kinds of datum have no syn form.
(check-bad! "bytevector" "(a\n #vu8(1))" 'read_error 2 2)
(check-bad! "box after #!chezscheme" "#!chezscheme (#&b)" 'read_error 1 15)
(check-equal! "bytevector: message" "this kind of datum is not supported"
              (message-of "#vu8(1)"))
;; After #!chezscheme, #!eof ends the input, as in the build.
(check-bad! "#!eof after #!chezscheme" "#!chezscheme #!eof (a)" 'bad_library 0 0)
(let-values ([(s diags) (read-text "(a) #!chezscheme #!eof (b)")])
  (check-equal! "#!eof ends the input: form" '(list a) (shape s))
  (check-equal! "#!eof ends the input: no diags" '() diags))

;;; Smoke test: our own libraries read with no diags.

;; The .sls files in dir.
(define (sls-files dir)
  (map (lambda (f) (string-append dir "/" f))
       (filter (lambda (f)
                 (let ([n (string-length f)])
                   (and (> n 4) (string=? (substring f (- n 4) n) ".sls"))))
               (directory-list dir))))

(for-each
 (lambda (path)
   (let-values ([(s diags) (read-library path (read-file->string path))])
     (check-equal! (string-append path ": reads") '() (map diag-summary diags))
     (check! (string-append path ": is a list") (syn:s_list? (syn:syn-form s)))))
 (append (sls-files "checker") (sls-files "vhc")))
