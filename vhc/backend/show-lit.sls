;;; Literal text for vhc-run's printer: numbers, chars and strings as
;;; GHC's show prints them. See Note [Literal text]. Pure: no runtime.
(library (vhc backend show-lit)
  (export
    ;; Numbers
    show-int show-double show-float
    ;; Chars and strings, over code points
    show-char-lit show-string-lit
    ;; A string one char at a time
    string-char-lit string-protect
    ;; Prim values, by the occ of their prim tycon
    numeric-prim? prim-lit unlifted-lit)
  (import (chezscheme)
          (only (vhc std) some none some? snd))

  #| Note [Literal text]

  The text is GHC 9.14's show. tests/unit/show-oracle.ss checks it
  against GHC.

  Numbers (d is the precedence, as in showsPrec):
  - Int and Word: decimal, any size. A negative one gets parens when
    d > 6: "(-3)" in "I (-3)", but "[-3]".
  - Double and Float: GHC's showFloat (formatRealFloat FFGeneric).
    Digits and exponent come from float-digits, a copy of GHC's
    floatToDigits: x = 0.d1d2... * 10^e. Fixed form when 0 <= e <= 7
    ("0.1", "1234567.0", "0.0"), else exponent form ("1.0e-2",
    "1.2345678e7", "5.0e-324"). "NaN", "Infinity". A negative value,
    -0.0 and -Infinity too, gets a "-", and parens when d > 6. NaN
    never does. Chez's number->string is no good here: it prints a
    denormal as "5e-324|1", and a Float with double digits.
  - A Float is a flonum holding a binary32 value (§8.3). Its digits
    come from the same routine, with 24 bits and min exponent -149.

  Chars and strings work on code points, not Scheme chars: a
  surrogate is a valid Haskell Char. The output is ASCII.
  - Escapes as GHC.Show's showLitChar: \\, \a \b \f \n \r \t \v,
    other controls by name (\NUL ... \US), \DEL, and above 127 a
    decimal escape (\233). A negative code (chr# of a bad Int#) gets
    one too, as in GHC (its gtChar# compares unsigned): '\-1'.
  - In a string: \" too, and \& after a decimal escape that is
    followed by a digit ("\1234\&5"), and after \SO followed by H
    ("\SO\&H").
  - A char: '\'' is escaped, '"' is not.

  Unlifted fields (derived Show, unlifted-lit): GHC shows the boxed
  value at precedence 0, then a suffix by the prim type:
  - Int# "#", Word# "##", Char# "#", Float# "#", Double# "##";
  - Int8# "#Int8", ..., Int64# "#Int64", Word8# "#Word8", ...,
    Word64# "#Word64".
  So no parens on negatives: "P -1# -3#Int8 'x'# -1.5# 2.5##".
  |#

  ;;; Numbers

  ;; Int or Word n (exact) at precedence d.
  (define (show-int n d)
    (signed (< n 0) d (number->string n)))

  ;; text, in parens when it is negative and d > 6.
  (define (signed negative? d text)
    (if (and negative? (> d 6)) (string-append "(" text ")") text))

  ;; Double x (a flonum) at precedence d.
  (define (show-double x d)
    (show-floating x d 53 -1074))

  ;; Float x (a flonum with a binary32 value) at precedence d. x
  ;; must be binary32 (flsingle), else it raises or gives wrong digits.
  (define (show-float x d)
    (show-floating x d 24 -149))

  ;; A flonum, with p mantissa bits and min exponent min-exp (GHC's
  ;; floatDigits and fst floatRange - floatDigits).
  (define (show-floating x d p min-exp)
    (cond
      [(not (= x x)) "NaN"]
      [(= x +inf.0) "Infinity"]
      [(= x -inf.0) (signed #t d "-Infinity")]
      [(or (< x 0) (eqv? x -0.0))
       (signed #t d (string-append "-" (format-digits (- (exact x)) p min-exp)))]
      [else (format-digits (exact x) p min-exp)]))

  ;; FFGeneric of r (exact, >= 0).
  (define (format-digits r p min-exp)
    (let-values ([(ds e) (float-digits r p min-exp)])
      (let ([digits (list->string (map digit-char ds))])
        (if (or (< e 0) (> e 7))
            (string-append (substring digits 0 1) "."
                           (if (= (string-length digits) 1)
                               "0"
                               (substring digits 1 (string-length digits)))
                           "e" (number->string (- e 1)))
            (fixed-digits digits e)))))

  ;; FFFixed with no decimals, for 0 <= e: the first e digits (padded
  ;; with 0s), a dot, the rest ("0" if none).
  (define (fixed-digits digits e)
    (let* ([n (string-length digits)]
           [int-part (if (>= n e)
                         (substring digits 0 e)
                         (string-append digits (make-string (- e n) #\0)))]
           [frac-part (if (> n e) (substring digits e n) "")])
      (string-append (if (string=? int-part "") "0" int-part)
                     "."
                     (if (string=? frac-part "") "0" frac-part))))

  ;; The char of digit n (0-9).
  (define (digit-char n)
    (integer->char (+ n 48)))

  ;; GHC's floatToDigits, base 10, for r (exact, >= 0) of a float type
  ;; with p mantissa bits and min exponent min-exp. Gives the digits
  ;; and e, with r = 0.d1d2... * 10^e. A copy on purpose, so it agrees
  ;; with GHC also where shortest digits have a choice.
  (define (float-digits r p min-exp)
    (if (= r 0)
        (values '(0) 0)
        (let* ([lx (floor-log2 r)]
               [e (max (- lx (- p 1)) min-exp)]
               [f (/ r (expt 2 e))]
               [low? (= f (expt 2 (- p 1)))]
               [k1 (quotient (* lx 8651) 28738)]
               [k0 (if (>= lx 0) (+ k1 1) k1)])
          (cond
            [(>= e 0)
             (let ([be (expt 2 e)])
               (if low?
                   (gen-digits k0 (* f be 4) 4 (* be 2) be)
                   (gen-digits k0 (* f be 2) 2 be be)))]
            [(and (> e min-exp) low?)
             (gen-digits k0 (* f 4) (* (expt 2 (+ (- e) 1)) 2) 2 1)]
            [else
             (gen-digits k0 (* f 2) (* (expt 2 (- e)) 2) 1 1)]))))

  ;; The rest of floatToDigits: fix up the estimate k0, then make the
  ;; digits. r/s is the value, mup and mdn the gaps to its neighbours
  ;; (all scaled the same).
  (define (gen-digits k0 r s mup mdn)
    (let* ([k (let fixup ([n k0])
                (cond
                  [(>= n 0)
                   (if (<= (+ r mup) (* (expt 10 n) s)) n (fixup (+ n 1)))]
                  [(<= (* (expt 10 (- n)) (+ r mup)) s) n]
                  [else (fixup (+ n 1))]))]
           [ds (if (>= k 0)
                   (gen-loop '() r (* s (expt 10 k)) mup mdn)
                   (let ([bk (expt 10 (- k))])
                     (gen-loop '() (* r bk) s (* mup bk) (* mdn bk))))])
      (values (reverse ds) k)))

  ;; floatToDigits' gen: the digits, last first.
  (define (gen-loop ds rn sn mup mdn)
    (let* ([dn (quotient (* rn 10) sn)]
           [rn2 (remainder (* rn 10) sn)]
           [mup2 (* mup 10)]
           [mdn2 (* mdn 10)]
           [low? (< rn2 mdn2)]
           [high? (> (+ rn2 mup2) sn)])
      (cond
        [(and low? (not high?)) (cons dn ds)]
        [(and high? (not low?)) (cons (+ dn 1) ds)]
        [(and low? high?) (if (< (* rn2 2) sn) (cons dn ds) (cons (+ dn 1) ds))]
        [else (gen-loop (cons dn ds) rn2 sn mup2 mdn2)])))

  ;; The k with 2^k <= a < 2^(k+1), for an exact a > 0.
  (define (floor-log2 a)
    (let ([k (- (integer-length (numerator a)) (integer-length (denominator a)))])
      (if (>= a (expt 2 k)) k (- k 1))))

  ;;; Chars and strings

  ;; The names of the controls 0-31 (GHC's asciiTab).
  (define control-names
    '#("NUL" "SOH" "STX" "ETX" "EOT" "ENQ" "ACK" "BEL"
       "BS" "HT" "LF" "VT" "FF" "CR" "SO" "SI"
       "DLE" "DC1" "DC2" "DC3" "DC4" "NAK" "SYN" "ETB"
       "CAN" "EM" "SUB" "ESC" "FS" "GS" "RS" "US"))

  ;; Char code as a literal: 'c'.
  (define (show-char-lit code)
    (if (= code 39)
        "'\\''"
        (call-with-string-output-port
         (lambda (port)
           (put-string port "'")
           (put-lit-char port code '())
           (put-string port "'")))))

  ;; The string of the code points codes as a literal: "...".
  (define (show-string-lit codes)
    (call-with-string-output-port
     (lambda (port)
       (put-string port "\"")
       (let loop ([cs codes])
         (unless (null? cs)
           (if (= (car cs) 34)
               (put-string port "\\\"")
               (put-lit-char port (car cs) (cdr cs)))
           (loop (cdr cs))))
       (put-string port "\""))))

  ;; code as it is written inside a string literal, given the code
  ;; that comes next (none at the end of the text). For a printer that
  ;; writes a string as it forces it.
  (define (string-char-lit code next)
    (call-with-string-output-port
     (lambda (port)
       (if (= code 34)
           (put-string port "\\\"")
           (put-lit-char port code (if next (list next) '()))))))

  ;; What goes between code and next in a string: \& when next
  ;; would change code's escape (GHC's protectEsc), else "". So
  ;; (string-char-lit code (some next)) is (string-char-lit code none)
  ;; then this. A printer writes a char's escape at once and this
  ;; after it forces the next char, as GHC does.
  (define (string-protect code next)
    (if (or (and (or (> code 127) (< code 0)) (<= 48 next 57))
            (and (= code 14) (= next 72)))
        "\\&"
        ""))

  ;; GHC's showLitChar of code, then \& if the next code (the head of
  ;; rest) would change the escape's meaning.
  (define (put-lit-char port code rest)
    (cond
      [(or (> code 127) (< code 0))
       (put-string port (string-append "\\" (number->string code)))
       (when (and (pair? rest) (<= 48 (car rest) 57))
         (put-string port "\\&"))]
      [(= code 127) (put-string port "\\DEL")]
      [(= code 92) (put-string port "\\\\")]
      [(>= code 32) (put-char port (integer->char code))]
      [(= code 14)
       (put-string port "\\SO")
       (when (and (pair? rest) (= (car rest) 72))
         (put-string port "\\&"))]
      [else (put-string port (string-append "\\" (control-escape code)))]))

  ;; The escape of a control code 0-31, without the backslash.
  (define (control-escape code)
    (case code
      [(7) "a"]
      [(8) "b"]
      [(9) "t"]
      [(10) "n"]
      [(11) "v"]
      [(12) "f"]
      [(13) "r"]
      [else (vector-ref control-names code)]))

  ;;; Prim values

  ;; The derived-Show suffix of each numeric prim tycon, by occ.
  (define prim-suffixes
    '(("Int#" . "#") ("Word#" . "##") ("Char#" . "#") ("Float#" . "#")
      ("Double#" . "##")
      ("Int8#" . "#Int8") ("Int16#" . "#Int16") ("Int32#" . "#Int32")
      ("Int64#" . "#Int64")
      ("Word8#" . "#Word8") ("Word16#" . "#Word16") ("Word32#" . "#Word32")
      ("Word64#" . "#Word64")))

  ;; Is occ a numeric prim tycon (of ghc-internal:GHC.Internal.Prim:
  ;; the caller checks the module)? prim-lit and unlifted-lit know it.
  (define (numeric-prim? occ)
    (some? (assp (lambda (o) (string=? o occ)) prim-suffixes)))

  ;; The literal of x, a value of the prim tycon occ (of
  ;; ghc-internal:GHC.Internal.Prim: the caller checks the module), at
  ;; precedence d, as its box shows it: 3, 'c', 1.5. none when occ is
  ;; not a numeric prim.
  (define (prim-lit occ x d)
    (cond
      [(string=? occ "Char#") (some (show-char-lit x))]
      [(string=? occ "Double#") (some (show-double x d))]
      [(string=? occ "Float#") (some (show-float x d))]
      ;; The other numeric prims are ints and words.
      [(assp (lambda (o) (string=? o occ)) prim-suffixes) (some (show-int x d))]
      [else none]))

  ;; x as derived Show prints an unlifted field of the prim tycon occ:
  ;; 3#, -3#Int8, 3##, 'c'#, 1.5#. none when occ is not a numeric prim.
  (define (unlifted-lit occ x)
    (let ([suffix (assp (lambda (o) (string=? o occ)) prim-suffixes)]
          [text (prim-lit occ x 0)])
      (if (and suffix text)
          (some (string-append text (snd suffix)))
          none))))
