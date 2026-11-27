;;; Tests for (vhc core text): lines, the cursor, the tokens of
;;; canonical text and their diags (spec §6.1, D163), and the diag and
;;; core_file schemas.
(import (chezscheme) (tests harness) (vhc std)
        (vhc core text)
        (only (checker driver) diag->lines)
        (prefix (ychr ground-types diag) diag:)
        (prefix (ychr ground-types core) core:)
        (prefix (ychr ground-types core_file) cf:)
        (prefix (ychr ground-types sx) sx:)
        (prefix (ychr ground-types check_diag) cd:))

;;; Helpers

;; (ok VALUE), or the diag line of f on text. One value always, so a
;; test can't pass with no real check.
(define (run f text)
  (let* ([cur (string-cursor "<fragment>" text)]
         [out (box #f)]
         [d (try-line cur (lambda (c) (set-box! out (f c))))])
    (if d (diag->line d) (list 'ok (unbox out)))))

;; The diag line for col and message on <fragment> line 1.
(define (at col message)
  (format "<fragment>:1:~a: error: ~a" col message))

;; Checks that f on text gives the diag (at col message), and that f on
;; good gives (ok value): the valid twin.
(define (reject name f text col message good value)
  (check-equal! (string-append name ": rejected") (at col message) (run f text))
  (check-equal! (string-append name ": twin") (list 'ok value) (run f good)))

;; f's value on a fresh cursor over text, with no try-line: for
;; peeks, which never fail.
(define (probe f text)
  (f (string-cursor "<fragment>" text)))

(define (problems path text)
  (map (lambda (ln)
         (let ([p (text-line-problem ln)])
           (list (text-line-number ln) (if p (diag->line p) 'ok))))
       (split-lines path text)))

;;; Schemas

(define (schema-of name)
  (call-with-input-file
    (string-append "build/gen/ychr/ground-types/" name ".schema.scm") read))

;; The field labels of the first constructor of the type named type.
(define (field-labels schema type)
  (let* ([t (find (lambda (x) (and (pair? x) (eq? (car x) 'type) (eq? (cadr x) type)))
                  schema)]
         [ctor (find (lambda (x) (and (pair? x) (eq? (car x) 'constructor))) (cdddr t))])
    (map cadr (cddddr ctor))))

(check-equal! "core_file: vcore fields in order"
              '(header decls extids extdecls dictsels binds rules specs fexports
                fwrappers)
              (field-labels (schema-of "core_file") 'vcore))

(check-equal! "diag: loc fields" '(path line col) (field-labels (schema-of "diag") 'loc))
(check-equal! "diag: diag fields" '(loc message) (field-labels (schema-of "diag") 'diag))

(define hdr
  (core:make-header "main" "M" (core:make-flags 1 '() '()) '() '() #f))

(define vc (cf:make-vcore hdr '() '() '() '() '() '() '() '() '()))

(check! "core_file: vcore keeps its header" (eq? hdr (cf:vcore-header vc)))
(check-equal! "core_file: header unit" "main" (core:header-unit (cf:vcore-header vc)))
(check-equal! "core_file: fwrappers" '() (cf:vcore-fwrappers vc))

(let ([d (diag-at "a.vcore" 3 7 "boom")])
  (check-equal! "diag: fields"
                '("a.vcore" 3 7 "boom")
                (list (diag:loc-path (diag:diag-loc d)) (diag:loc-line (diag:diag-loc d))
                      (diag:loc-col (diag:diag-loc d)) (diag:diag-message d))))

;;; diag->line

(check-equal! "diag->line: the text" "a.vcore:3:7: error: boom"
              (diag->line (diag-at "a.vcore" 3 7 "boom")))

(check-equal! "diag->line: same as (checker driver)"
              (diag->lines (cd:make-diag cd:error (sx:make-loc "a.vcore" 3 7)
                                         cd:read_error "boom" '()))
              (list (diag->line (diag-at "a.vcore" 3 7 "boom"))))

;;; split-lines

(check-equal! "split-lines: two good lines" '((1 ok) (2 ok)) (problems "f" "a\nb\n"))
(check-equal! "split-lines: empty text" '() (problems "f" ""))
(check-equal! "split-lines: no final LF"
              '((1 "f:1:2: error: missing newline at the end of the file"))
              (problems "f" "a"))
(check-equal! "split-lines: no final LF on line 2"
              '((1 ok) (2 "f:2:3: error: missing newline at the end of the file"))
              (problems "f" "a\nbc"))
(check-equal! "split-lines: empty line"
              '((1 ok) (2 "f:2:1: error: empty line") (3 ok))
              (problems "f" "a\n\nb\n"))
(check-equal! "split-lines: CR"
              '((1 "f:1:3: error: CR character: lines end with LF only"))
              (problems "f" "ab\r\n"))
(check-equal! "split-lines: lone LF" '((1 "f:1:1: error: empty line"))
              (problems "f" "\n"))

;; A line cursor reads only its own line.
(let* ([text "(a)\n(bc)\n"]
       [ln (cadr (split-lines "f" text))]
       [cur (line-cursor "f" text ln)])
  (check-equal! "line-cursor: line 2" '(2 1 bc)
                (let* ([n (cursor-line-number cur)]
                       [c (cursor-col cur)]
                       [h (open-head! cur)])
                  (list n c h)))
  (check-equal! "line-cursor: ends at the LF" #f
                (try-line cur (lambda (c) (expect-close! c)))))

(let* ([text "(a)\n(bc) x\n"]
       [ln (cadr (split-lines "f" text))])
  (check-equal! "line-cursor: diag on line 2" "f:2:6: error: text after the entry"
                (diag->line (try-line (line-cursor "f" text ln)
                                      (lambda (c) (open-head! c) (expect-close! c))))))

;;; Symbols

(check-equal! "symbol: tv" '(ok tv) (run read-symbol! "tv"))
(check-equal! "symbol: int8" '(ok int8) (run read-symbol! "int8"))
(check-equal! "symbol: vhc-core" '(ok vhc-core) (run read-symbol! "vhc-core"))
(reject "symbol: uppercase" read-symbol! "Tv" 1 "expected a symbol" "tv" 'tv)
(reject "symbol: _" read-symbol! "tv_x" 3 "unexpected character _" "tv-x" 'tv-x)
(reject "symbol: empty" read-symbol! "" 1 "expected a symbol" "a" 'a)

;;; Integers

(check-equal! "int: 0" '(ok 0) (run read-int! "0"))
(check-equal! "int: -1" '(ok -1) (run read-int! "-1"))
(check-equal! "int: word max" '(ok 18446744073709551615)
              (run read-int! "18446744073709551615"))
(check-equal! "int: int min" '(ok -9223372036854775808)
              (run read-int! "-9223372036854775808"))
(reject "int: +1" read-int! "+1" 1 "a + sign is not allowed" "1" 1)
(reject "int: 01" read-int! "01" 1 "leading zero in a number" "1" 1)
(reject "int: -01" read-int! "-01" 2 "leading zero in a number" "-1" -1)
(reject "int: -0" read-int! "-0" 1 "-0 is not canonical: write 0" "0" 0)
(reject "int: not one" read-int! "x" 1 "expected an integer" "7" 7)
(reject "int: lone -" read-int! "-" 1 "expected an integer" "-7" -7)
(reject "int: fraction" read-int! "1/2" 1 "expected an integer, found a fraction" "12" 12)
(reject "int: 1.5" read-int! "1.5" 1 "a flonum is not allowed" "15" 15)
(reject "int: 1e3" read-int! "1e3" 1 "a flonum is not allowed" "13" 13)
(reject "int: bad delimiter" read-int! "12x" 3 "unexpected character x" "12" 12)

;;; Numbers

(check-equal! "number: 1/2" '(ok 1/2) (run read-number! "1/2"))
(check-equal! "number: -3/4" '(ok -3/4) (run read-number! "-3/4"))
(check-equal! "number: 5" '(ok 5) (run read-number! "5"))
(check-equal! "number: 0" '(ok 0) (run read-number! "0"))
(reject "number: 2/4" read-number! "2/4" 1 "fraction not in lowest terms" "1/2" 1/2)
(reject "number: -2/4" read-number! "-2/4" 1 "fraction not in lowest terms" "-1/2" -1/2)
(reject "number: 4/1" read-number! "4/1" 1 "the denominator must be greater than 1" "4" 4)
(reject "number: 1/0" read-number! "1/0" 1 "the denominator must be greater than 1"
        "1/3" 1/3)
(reject "number: 0/5" read-number! "0/5" 1 "fraction not in lowest terms" "0" 0)
(reject "number: 1/02" read-number! "1/02" 3 "leading zero in a number" "1/2" 1/2)
(reject "number: 1/-2" read-number! "1/-2" 3 "a sign is not allowed in the denominator"
        "-1/2" -1/2)
(reject "number: 1.5" read-number! "1.5" 1 "a flonum is not allowed" "3/2" 3/2)
(reject "number: 1/2.5" read-number! "1/2.5" 1 "a flonum is not allowed" "1/2" 1/2)
(reject "number: 1e3" read-number! "1e3" 1 "a flonum is not allowed" "1000" 1000)
(reject "number: +1/2" read-number! "+1/2" 1 "a + sign is not allowed" "1/2" 1/2)
(reject "number: -0" read-number! "-0" 1 "-0 is not canonical: write 0" "0" 0)
(reject "number: --1" read-number! "--1" 1 "expected an integer" "-1" -1)
(reject "number: 1/" read-number! "1/" 3 "expected an integer" "1/2" 1/2)
(reject "number: /2" read-number! "/2" 1 "expected an integer" "2" 2)
(reject "number: 0/1" read-number! "0/1" 1 "the denominator must be greater than 1" "0" 0)
(reject "number: -0/1" read-number! "-0/1" 1 "-0 is not canonical: write 0" "0" 0)
(reject "number: 1/1" read-number! "1/1" 1 "the denominator must be greater than 1" "1" 1)
(reject "number: -1/1" read-number! "-1/1" 1 "the denominator must be greater than 1"
        "-1" -1)
(reject "number: 1/2/3" read-number! "1/2/3" 4 "unexpected character /" "1/2" 1/2)

;;; Strings

(check-equal! "string: empty" '(ok "") (run read-string! "\"\""))
(check-equal! "string: plain" '(ok "a b~") (run read-string! "\"a b~\""))
(check-equal! "string: \\\"" '(ok "\"") (run read-string! "\"\\\"\""))
(check-equal! "string: \\\\" '(ok "\\") (run read-string! "\"\\\\\""))
(check-equal! "string: \\n" '(ok "\n") (run read-string! "\"\\n\""))
(check-equal! "string: \\t" '(ok "\t") (run read-string! "\"\\t\""))
(check-equal! "string: \\x0;" (list 'ok (string (integer->char 0)))
              (run read-string! "\"\\x0;\""))
(check-equal! "string: \\x7f;" (list 'ok (string (integer->char #x7f)))
              (run read-string! "\"\\x7f;\""))
(check-equal! "string: \\xe9;" (list 'ok (string (integer->char #xe9)))
              (run read-string! "\"\\xe9;\""))
(check-equal! "string: \\x1f600;" (list 'ok (string (integer->char #x1f600)))
              (run read-string! "\"\\x1f600;\""))
(check-equal! "string: \\x10ffff;" (list 'ok (string (integer->char #x10ffff)))
              (run read-string! "\"\\x10ffff;\""))
(check-equal! "string: mixed" (list 'ok (string #\a (integer->char #xe9) #\" #\b))
              (run read-string! "\"a\\xe9;\\\"b\""))

(reject "string: none" read-string! "a" 1 "expected a string" "\"a\"" "a")
(reject "string: unterminated" read-string! "\"ab" 1 "unterminated string" "\"ab\"" "ab")

(define (form-string c)
  (let ([h (open-head! c)])
    (next-field! c h)
    (let ([str (read-string! c)])
      (close-form! c h)
      str)))

(reject "string: unterminated, column of the quote" form-string "(a \"bc)" 4
        "unterminated string" "(a \"bc\")" "bc")
(reject "string: unterminated after \\" read-string! "\"ab\\" 1 "unterminated string"
        "\"ab\\\\\"" "ab\\")
(reject "string: raw é" read-string! "\"aé\"" 3 "this character must be escaped"
        "\"a\\xe9;\"" (string #\a (integer->char #xe9)))
(reject "string: raw tab" read-string! "\"a\tb\"" 3 "this character must be escaped"
        "\"a\\tb\"" "a\tb")
(reject "string: raw DEL" read-string! (string #\" (integer->char #x7f) #\") 2
        "this character must be escaped" "\"\\x7f;\"" (string (integer->char #x7f)))
(reject "string: \\a" read-string! "\"x\\a\"" 3 "unknown escape \\a" "\"x\\n\"" "x\n")
(reject "string: \\r" read-string! "\"\\r\"" 2 "unknown escape \\r" "\"\\xd;\""
        (string #\return))
(reject "string: uppercase hex" read-string! "\"\\xE9;\"" 2
        "uppercase hex digit in \\x escape" "\"\\xe9;\"" (string (integer->char #xe9)))
(reject "string: leading zero" read-string! "\"\\x0a;\"" 2 "leading zero in \\x escape"
        "\"\\n\"" "\n")
(reject "string: leading zero, \\x00;" read-string! "\"\\x00;\"" 2
        "leading zero in \\x escape" "\"\\x0;\"" (string (integer->char 0)))
(reject "string: \\x41;" read-string! "\"\\x41;\"" 2 "\\x escape of a printable character"
        "\"A\"" "A")
(reject "string: \\x20;" read-string! "\"\\x20;\"" 2 "\\x escape of a printable character"
        "\" \"" " ")
(reject "string: \\xa;" read-string! "\"\\xa;\"" 2 "write \\n, not \\xa;" "\"\\n\"" "\n")
(reject "string: \\x9;" read-string! "\"\\x9;\"" 2 "write \\t, not \\x9;" "\"\\t\"" "\t")
(reject "string: surrogate" read-string! "\"\\xd800;\"" 2 "\\x escape out of range"
        "\"\\xd7ff;\"" (string (integer->char #xd7ff)))
(reject "string: too big" read-string! "\"\\x110000;\"" 2 "\\x escape out of range"
        "\"\\x10ffff;\"" (string (integer->char #x10ffff)))
(reject "string: \\x;" read-string! "\"\\x;\"" 2 "bad \\x escape" "\"\\x0;\""
        (string (integer->char 0)))
(reject "string: \\xg;" read-string! "\"\\xg;\"" 2 "bad \\x escape" "\"\\xe;\""
        (string (integer->char #xe)))
(reject "string: \\xe9 with no ;" read-string! "\"\\xe9\"" 2 "bad \\x escape"
        "\"\\xe9;\"" (string (integer->char #xe9)))
(reject "string: long \\x, no leading zero" read-string! "\"\\xfffffffffffffffffffff;\"" 2
        "\\x escape out of range" "\"\\x10ffff;\"" (string (integer->char #x10ffff)))
(reject "string: \\x0000041;" read-string! "\"\\x0000041;\"" 2
        "leading zero in \\x escape" "\"A\"" "A")
(reject "string: \\x22;" read-string! "\"\\x22;\"" 2 "\\x escape of a printable character"
        "\"\\\"\"" "\"")
(reject "string: \\x5c;" read-string! "\"\\x5c;\"" 2 "\\x escape of a printable character"
        "\"\\\\\"" "\\")
(reject "string: raw NUL" read-string! (string #\" #\a (integer->char 0) #\") 3
        "this character must be escaped" "\"a\\x0;\"" (string #\a (integer->char 0)))
(reject "string: escape of a tab" read-string! "\"\\\t\"" 2 "unknown escape \\U+0009"
        "\"\\t\"" "\t")
(reject "string: bad delimiter" read-string! "\"a\"b" 4 "unexpected character b"
        "\"a\"" "a")

;;; Booleans

(check-equal! "bool: #t" '(ok #t) (run read-bool! "#t"))
(check-equal! "bool: #f" '(ok #f) (run read-bool! "#f"))
(reject "bool: #true" read-bool! "#true" 1 "expected #t or #f" "#t" #t)
(reject "bool: #t1" read-bool! "#t1" 1 "expected #t or #f" "#t" #t)
(reject "bool: t" read-bool! "t" 1 "expected #t or #f" "#f" #f)

(define (take-false-col c)
  (let* ([taken? (take-false! c)]
         [col (cursor-col c)])
    (list taken? col)))

(check-equal! "take-false!: #f" '(ok (#t 3)) (run take-false-col "#f"))
(check-equal! "take-false!: #f )" '(#t 3) (probe take-false-col "#f)"))
(check-equal! "take-false!: other" '(#f 1) (probe take-false-col "x"))
(check-equal! "take-false!: #fx" '(#f 1) (probe take-false-col "#fx"))
(check-equal! "take-false!: #t" '(#f 1) (probe take-false-col "#t"))

;;; Bytevectors

(check-equal! "bytes: empty" (list 'ok (bytevector)) (run read-bytes! "#vu8()"))
(check-equal! "bytes: three" (list 'ok (bytevector 0 255 104))
              (run read-bytes! "#vu8(0 255 104)"))
(reject "bytes: 256" read-bytes! "#vu8(1 256)" 8 "byte out of range 0..255"
        "#vu8(1 255)" (bytevector 1 255))
(reject "bytes: -1" read-bytes! "#vu8(-1)" 6 "byte out of range 0..255" "#vu8(1)"
        (bytevector 1))
(reject "bytes: 01" read-bytes! "#vu8(01)" 6 "leading zero in a number" "#vu8(1)"
        (bytevector 1))
(reject "bytes: no #vu8" read-bytes! "(1)" 1 "expected #vu8(" "#vu8(1)" (bytevector 1))
(reject "bytes: #u8" read-bytes! "#u8(1)" 1 "expected #vu8(" "#vu8(1)" (bytevector 1))
(reject "bytes: space after (" read-bytes! "#vu8( 1)" 6 "space after (" "#vu8(1)"
        (bytevector 1))
(reject "bytes: space before )" read-bytes! "#vu8(1 )" 7 "space before )" "#vu8(1)"
        (bytevector 1))
(reject "bytes: two spaces" read-bytes! "#vu8(1  2)" 8 "two spaces" "#vu8(1 2)"
        (bytevector 1 2))
(reject "bytes: no )" read-bytes! "#vu8(1" 7 "expected )" "#vu8(1)" (bytevector 1))
(reject "bytes: no ) after two" read-bytes! "#vu8(1 2" 9 "expected )" "#vu8(1 2)"
        (bytevector 1 2))

;;; Punctuation

(define (form-a c)
  (let ([h (open-head! c)])
    (next-field! c h)
    (let ([x (read-int! c)])
      (close-form! c h)
      (list h x))))

(check-equal! "form: (a 1)" '(ok (a 1)) (run form-a "(a 1)"))
(reject "form: no (" form-a "a 1)" 1 "expected (" "(a 1)" '(a 1))
(reject "form: space after (" form-a "( a 1)" 2 "space after (" "(a 1)" '(a 1))
(reject "form: no space" form-a "(a\"1\")" 3 "unexpected character \"" "(a 1)" '(a 1))
(reject "form: tab" form-a "(a\t1)" 3 "unexpected character U+0009" "(a 1)" '(a 1))
(reject "form: NUL" form-a (string #\( #\a (integer->char 0) #\1 #\)) 3
        "unexpected character U+0000" "(a 1)" '(a 1))
(reject "form: two spaces" form-a "(a  1)" 4 "two spaces" "(a 1)" '(a 1))
(reject "form: space before )" form-a "(a 1 )" 5 "space before )" "(a 1)" '(a 1))
(reject "form: too few fields" form-a "(a)" 3 "too few fields in a" "(a 1)" '(a 1))
(reject "form: too many fields" form-a "(a 1 2)" 6 "too many fields in a" "(a 1)" '(a 1))
(reject "form: no )" form-a "(a 1" 5 "expected )" "(a 1)" '(a 1))
(reject "form: trailing space" form-a "(a 1) " 6 "trailing space" "(a 1)" '(a 1))
(reject "form: trailing spaces" form-a "(a 1)   " 6 "trailing space" "(a 1)" '(a 1))
(reject "form: text after" form-a "(a 1) (b)" 7 "text after the entry" "(a 1)" '(a 1))
(reject "form: text right after" form-a "(a 1)x" 6 "text after the entry" "(a 1)" '(a 1))
(reject "form: trailing space in the form" form-a "(a " 3 "trailing space" "(a 1)" '(a 1))
(reject "form: head not a symbol" form-a "(A 1)" 2 "expected a symbol" "(a 1)" '(a 1))

(define (two-symbols c)
  (read-symbol! c)
  (expect-space! c)
  (read-symbol! c))

(reject "expect-space!: none" two-symbols "a" 2 "expected a space" "a b" 'b)

(check-equal! "peek-head!: keeps the position" '(decl 1 decl)
              (probe (lambda (c)
                       (let* ([h (peek-head! c)]
                              [col (cursor-col c)]
                              [h2 (open-head! c)])
                         (list h col h2)))
                     "(decl)"))

(define (peeks c)
  (let* ([open? (at-open? c)]
         [close? (at-close? c)]
         [space? (at-space? c)]
         [end? (at-end? c)]
         [col (cursor-col c)])
    (list open? close? space? end? col)))

(check-equal! "peeks: (" '(#t #f #f #f 1) (probe peeks "(x"))
(check-equal! "peeks: )" '(#f #t #f #f 1) (probe peeks ")"))
(check-equal! "peeks: space" '(#f #f #t #f 1) (probe peeks " "))
(check-equal! "peeks: end" '(#f #f #f #t 1) (probe peeks ""))

;;; Format line

(check-equal! "format line: constants" '(vhc-core 2) (list format-head format-version))
(check-equal! "format line: (vhc-core 2)" '(ok 2)
              (run (lambda (c) (core:vhc-core-version (read-format! c))) "(vhc-core 2)"))
(reject "format line: other head" (lambda (c) (core:vhc-core-version (read-format! c)))
        "(header 1)" 1 "expected the format line (vhc-core 2)" "(vhc-core 2)" 2)
(reject "format line: vhc_core" (lambda (c) (core:vhc-core-version (read-format! c)))
        "(vhc_core 1)" 5 "unexpected character _" "(vhc-core 2)" 2)
(reject "format line: version 3" (lambda (c) (core:vhc-core-version (read-format! c)))
        "(vhc-core 3)" 11 "unsupported format version 3 (expected 2)" "(vhc-core 2)" 2)
(reject "format line: version 1" (lambda (c) (core:vhc-core-version (read-format! c)))
        "(vhc-core 1)" 11 "unsupported format version 1 (expected 2)" "(vhc-core 2)" 2)

;;; try-line

(check-equal! "try-line: other conditions are raised again" 'reraised
              (guard (e [(and (message-condition? e)
                              (string=? (condition-message e) "boom"))
                         'reraised])
                (run (lambda (cur) (error 'x "boom")) "a")))

;; A cursor reused after a failed try-line: the old diag must not
;; swallow a later foreign raise. See Note [Failing out of an entry].
(let ([cur (string-cursor "<fragment>" "x")])
  (check-equal! "try-line: reuse, first a diag" (at 1 "expected an integer")
                (diag->line (try-line cur read-int!)))
  (check-equal! "try-line: reuse, then a foreign raise goes through" 'reraised
                (guard (e [(and (message-condition? e)
                                (string=? (condition-message e) "foreign"))
                           'reraised])
                  (try-line cur (lambda (c) (error 'z "foreign")))
                  'swallowed)))

(check-equal! "try-line: none on success" #f
              (try-line (string-cursor "f" "a") read-symbol!))

(check-equal! "try-line: text after a good token" (at 3 "text after the entry")
              (run read-symbol! "a (b)"))

(check-equal! "fail!: a column and a message" (at 4 "bad thing")
              (run (lambda (c) (fail! c 4 "bad thing")) "abcdef"))

(check-equal! "fail-here!: the cursor's column" (at 2 "bad thing")
              (run (lambda (c) (read-symbol! c) (fail-here! c "bad thing")) "a b"))

;; The check-error! trap: a check that only asks "did it raise" passes
;; on any error. Here every rejection is compared with its exact diag
;; line, and has a twin that must read.
(check-equal! "a rejection is a diag line, not a raise" (at 1 "a + sign is not allowed")
              (guard (c [else 'raised]) (run read-int! "+1")))

;;; path-column

;; The column of the first needle in line.
(define (col-of line needle)
  (let ([n (string-length line)] [m (string-length needle)])
    (let loop ([i 0])
      (cond
        [(> (+ i m) n) (error 'col-of "no needle" needle line)]
        [(string=? (substring line i (+ i m)) needle) (+ i 1)]
        [else (loop (+ i 1))]))))

;; Checks that path is at the first needle of line.
(define (path-at name line path needle)
  (check-equal! (string-append "path-column: " name) (col-of line needle)
                (path-column line path)))

(define var-line "(var (e \"u\" \"M\" \"f\"))")

(check-equal! "path-column: the entry" 1 (path-column var-line '()))
(check-equal! "path-column: a head" 2 (path-column var-line '(0)))
(path-at "a field" var-line '(1) "(e ")
(path-at "a string field" var-line '(1 3) "\"f\"")

;; Spliced tails: the items follow the fields.
(define app-line "(app (var (e \"u\" \"M\" \"f\")) (tyarg (tnum 7)) (lit (num int 1)))")
(path-at "app: the first tail item" app-line '(2) "(tyarg")
(path-at "app: in a later tail item" app-line '(3 1 2) "1))")
(path-at "app: a nullary symbol" app-line '(3 1 1) "int")

(define (u-def occ other)
  (format "(def (id (e \"u\" \"M\" ~s) (tnum 0) lifted #f) (var (e \"u\" \"M\" ~s)))"
          occ other))

(define rec-line (string-append "(rec " (u-def "a" "b") " " (u-def "b" "a") ")"))
(path-at "rec: the second def" rec-line '(2) "(def (id (e \"u\" \"M\" \"b\")")
(path-at "rec: a NAME in it" rec-line '(2 1 1) "(e \"u\" \"M\" \"b\") (tnum")

;; List fields: the items are the list's children, from 0.
(define (l-id occ n) (format "(id (l ~s ~a) (tnum 0) lifted #f)" occ n))

(define lam-line
  (string-append "(lam (" (l-id "x" 0) " " (l-id "y" 1) ") (var (l \"x\" 0)))"))
(path-at "lam: the list" lam-line '(1) "((id")
(path-at "lam: the second binder" lam-line '(1 1) "(id (l \"y\"")
(path-at "lam: in the first binder" lam-line '(1 0 1) "(l \"x\"")
(path-at "lam: the body" lam-line '(2) "(var")

(define dfun-line "(dfun () (e \"u\" \"M\" \"C\") ())")
(path-at "an empty list is skipped" dfun-line '(2) "(e ")
(check-equal! "path-column: an empty list" (- (string-length dfun-line) 2)
              (path-column dfun-line '(3)))

;; Nullary symbols and #f.
(define alt-line "(alt default () (var (l \"x\" 0)))")
(path-at "alt: a nullary symbol" alt-line '(1) "default")
(path-at "alt: after ()" alt-line '(3) "(var")
(define id-line "(id (l \"x\" 0) (tnum 0) lifted #f)")
(path-at "id: a REP" id-line '(3) "lifted")
(path-at "id: an absent opt" id-line '(4) "#f")

;; Strings hold (, ) and \", and end in \\.
(define label-line "(label \"a(b)\\\"c\" isfunction)")
(path-at "a string with ( ) and \\\"" label-line '(2) "isfunction")
(define backslash-line "(label \"a\\\\\" isdata)")
(path-at "a string ending in \\\\" backslash-line '(2) "isdata")
(define escape-line "(tstr \"caf\\xe9;)\" x)")
(path-at "a string with \\x and )" escape-line '(2) "x)")

;; #vu8(…) is one datum.
(define bytes-line "(f #vu8(40 41) x)")
(path-at "after #vu8" bytes-line '(2) "x)")
(define string-line "(lit (string #vu8(1 2)))")
(path-at "a #vu8 field" string-line '(1 1) "#vu8")

;; A path that is not in the line is the caller's bug: an error. Each
;; has a twin that works. check-error! passes on a thunk that gives
;; several values (they raise in its one-value context), so the
;; wrapper keeps it to one value.
(define (column-of line path)
  (let ([c (path-column line path)]) c))

(check-error! "path-column: past the last child" (lambda () (column-of var-line '(2))))
(check-equal! "path-column: past the last child, twin" 6 (column-of var-line '(1)))
(check-error! "path-column: into an atom" (lambda () (column-of alt-line '(1 0))))
(check-equal! "path-column: into an atom, twin" 6 (column-of alt-line '(1)))
(check-error! "path-column: into #vu8" (lambda () (column-of bytes-line '(1 0))))

;;; Files: bad UTF-8 raises, a BOM is dropped

(define dir "build/test-core-text")

(system (string-append "rm -rf " dir " && mkdir -p " dir))

(define (write-bytes! name bytes)
  (let ([path (string-append dir "/" name)])
    (let ([p (open-file-output-port path)])
      (for-each (lambda (b) (put-u8 p b)) bytes)
      (close-port p))
    path))

(define (ascii s) (map char->integer (string->list s)))

(define bad-utf8
  (write-bytes! "bad-utf8.vcore" (append (ascii "(vhc-core 2)\n") '(#xFF #x0A))))

(define good-utf8
  (write-bytes! "good-utf8.vcore" (append (ascii "(vhc-core 2)\n") '(#xC3 #xA9 #x0A))))

(define (read-outcome path)
  (guard (c [(i/o-decoding-error? c) 'decoding] [else 'other])
    (read-file->string path)
    'returned))

(check-equal! "bad UTF-8: raises a decoding error" 'decoding (read-outcome bad-utf8))
(check-equal! "good UTF-8: twin" 'returned (read-outcome good-utf8))

(define bom
  (write-bytes! "bom.vcore" (append '(#xEF #xBB #xBF) (ascii "(vhc-core 2)\n"))))

(check-equal! "BOM: dropped by read-file->string" "(vhc-core 2)\n"
              (read-file->string bom))

;;; No clash with Chez

(check-equal! "exports that (chezscheme) also exports" '()
              (let ([chez (library-exports '(chezscheme))])
                (filter (lambda (n) (memq n chez)) (library-exports '(vhc core text)))))
