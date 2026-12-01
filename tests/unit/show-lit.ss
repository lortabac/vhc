;;; (vhc backend show-lit): tables of GHC's show text. The expected
;;; strings are GHC 9.14.1's. show-oracle.ss checks many more against
;;; GHC itself, when it is there.
(import (chezscheme) (tests harness)
        (vhc backend show-lit))

;; Checks each (input expected) of rows with f.
(define (table! name f rows)
  (for-each
   (lambda (row)
     (check-equal! (format "~a ~s" name (car row)) (cadr row) (f (car row))))
   rows))

;;; Numbers

(table! "double" (lambda (x) (show-double x 0))
        `((0.1 "0.1") (0.01 "1.0e-2") (1e7 "1.0e7") (1234567.0 "1234567.0")
          (9999999.0 "9999999.0") (12345678.9 "1.23456789e7") (5e-324 "5.0e-324")
          (1.7976931348623157e308 "1.7976931348623157e308") (0.0 "0.0") (-0.0 "-0.0")
          (+nan.0 "NaN") (+inf.0 "Infinity") (-inf.0 "-Infinity") (100.0 "100.0")
          (0.30000000000000004 "0.30000000000000004") (2.5e-5 "2.5e-5")))

(table! "double at 11" (lambda (x) (show-double x 11))
        `((-1.5 "(-1.5)") (1.5 "1.5") (-0.0 "(-0.0)") (-inf.0 "(-Infinity)")
          (+nan.0 "NaN")))

(check-equal! "double -1.5 at 6" "-1.5" (show-double -1.5 6))

(table! "float" (lambda (x) (show-float (flsingle x) 0))
        `((0.1 "0.1") (16777216.0 "1.6777216e7") (3.4028234663852886e38 "3.4028235e38")
          (1e-45 "1.0e-45") (3e-45 "3.0e-45") (1.1754942e-38 "1.1754942e-38")
          (-2.5 "-2.5") (+inf.0 "Infinity")))

(table! "int at 0" (lambda (n) (show-int n 0))
        `((-3 "-3") (0 "0") (18446744073709551615 "18446744073709551615")))
(table! "int at 7" (lambda (n) (show-int n 7)) `((-3 "(-3)") (3 "3")))
(table! "int at 11" (lambda (n) (show-int n 11)) `((-3 "(-3)")))

;;; Chars and strings

(table! "char" show-char-lit
        `((97 "'a'") (39 "'\\''") (34 "'\"'") (10 "'\\n'") (127 "'\\DEL'")
          (128 "'\\128'") (1 "'\\SOH'") (14 "'\\SO'") (0 "'\\NUL'") (92 "'\\\\'")
          (55296 "'\\55296'") (1114111 "'\\1114111'") (32 "' '")))

(table! "string" (lambda (s) (show-string-lit (map char->integer (string->list s))))
        `(("" "\"\"") ("a\"b" "\"a\\\"b\"") ("'" "\"'\"")
          ("\x0e;H" "\"\\SO\\&H\"") ("\x0e;h" "\"\\SOh\"") ("\x01;" "\"\\SOH\"")
          ("\x4d2;5" "\"\\1234\\&5\"") ("\x4d2;a" "\"\\1234a\"")
          ("\x7f;1" "\"\\DEL1\"") ("\x0;1" "\"\\NUL1\"") ("\t\n" "\"\\t\\n\"")))

(check-equal! "string with a surrogate" "\"\\55296\\&0\""
              (show-string-lit '(55296 48)))

;; A negative code (chr# of a bad Int#). GHC 9.14.1 prints these.
(check-equal! "char -1" "'\\-1'" (show-char-lit -1))
(check-equal! "string -1 then 5" "\"\\-1\\&5\"" (show-string-lit '(-1 53)))
(check-equal! "string -1234 then a" "\"\\-1234a\"" (show-string-lit '(-1234 97)))

;;; Prim values

(table! "unlifted" (lambda (p) (unlifted-lit (car p) (cdr p)))
        `((("Int#" . -1) "-1#") (("Int8#" . -3) "-3#Int8") (("Int16#" . 4) "4#Int16")
          (("Int32#" . 5) "5#Int32") (("Int64#" . -6) "-6#Int64") (("Word#" . 2) "2##")
          (("Word8#" . 7) "7#Word8") (("Word16#" . 8) "8#Word16")
          (("Word32#" . 9) "9#Word32") (("Word64#" . 10) "10#Word64")
          (("Char#" . 120) "'x'#") (("Float#" . -1.5) "-1.5#")
          (("Double#" . -2.5) "-2.5##") (("Addr#" . 0) #f)))

(table! "prim-lit at 11" (lambda (p) (prim-lit (car p) (cdr p) 11))
        `((("Int#" . -3) "(-3)") (("Word#" . 3) "3") (("Char#" . 99) "'c'")
          (("Double#" . -1.5) "(-1.5)") (("ByteArray#" . 0) #f)))

(table! "numeric-prim?" numeric-prim?
        '(("Int#" #t) ("Word64#" #t) ("Char#" #t) ("Double#" #t) ("Addr#" #f)
          ("ByteArray#" #f)))

;;; A string one char at a time: the same text as show-string-lit

;; codes as string-char-lit writes them, between quotes.
(define (by-char codes)
  (string-append "\""
                 (apply string-append
                        (let loop ([cs codes])
                          (cond
                            [(null? cs) '()]
                            [else (cons (string-char-lit (car cs)
                                                         (if (null? (cdr cs)) #f (cadr cs)))
                                        (loop (cdr cs)))])))
                 "\""))

(for-each (lambda (codes)
            (check-equal! (format "by char ~s" codes) (show-string-lit codes) (by-char codes)))
          '((97 34 98) (14 72) (14 104) (1234 53) (200 57) (-1 53) (55296 48) (92 10 127)
            ()))

(table! "string-protect" (lambda (p) (string-protect (car p) (cdr p)))
        '(((97 . 48) "") ((14 . 72) "\\&") ((14 . 104) "") ((128 . 57) "\\&")
          ((128 . 97) "") ((-1 . 53) "\\&") ((127 . 48) "") ((1234 . 34) "")))

;; string-char-lit with a next is the text alone, then string-protect.
(for-each (lambda (p)
            (check-equal! (format "protect ~s" p)
                          (string-char-lit (car p) (cdr p))
                          (string-append (string-char-lit (car p) #f)
                                         (string-protect (car p) (cdr p)))))
          '((97 . 48) (14 . 72) (14 . 104) (128 . 57) (200 . 97) (-1 . 53) (34 . 49)))
