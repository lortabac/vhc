;;; Tests for the primop libraries (docs/runtime.md): the cases the
;;; oracle leaves out (Note [Undefined primops] in primops-int.sls,
;;; Note [Undefined narrow primops] in primops-narrow.sls, Note
;;; [Undefined float primops] in primops-float.sls), canonical
;;; results, the values of quotRem, NaN and -0.0, the int2Float#
;;; rounding, and which procedures Chez inlines. An rt- test: it runs
;;; against both variants.
(import (chezscheme) (tests harness)
        (vhc runtime exception)
        (vhc runtime primops-int)
        (vhc runtime primops-narrow)
        (vhc runtime primops-float)
        (vhc runtime primops-addr)
        (vhc runtime primops-bytearray)
        (vhc runtime primops-misc))

(define int-min (- (expt 2 63)))
(define int-max (- (expt 2 63) 1))
(define word-max (- (expt 2 64) 1))

;;; Exports

(define (sort-symbols xs)
  (list-sort (lambda (a b) (string<? (symbol->string a) (symbol->string b)))
             xs))

(define int-exports (environment-symbols (environment '(vhc runtime primops-int))))

(define narrow-exports
  (environment-symbols (environment '(vhc runtime primops-narrow))))

(define float-exports
  (environment-symbols (environment '(vhc runtime primops-float))))

(define addr-exports (environment-symbols (environment '(vhc runtime primops-addr))))

(define bytearray-exports
  (environment-symbols (environment '(vhc runtime primops-bytearray))))

(define misc-exports (environment-symbols (environment '(vhc runtime primops-misc))))

(check-equal! "primops-int: 92 exports" 92 (length int-exports))
(check-equal! "primops-narrow: 120 exports" 120 (length narrow-exports))
(check-equal! "primops-float: 34 exports" 34 (length float-exports))
(check-equal! "primops-addr: 59 exports" 59 (length addr-exports))
(check-equal! "primops-bytearray: 57 exports" 57 (length bytearray-exports))
(check-equal! "primops-misc: 6 exports" 6 (length misc-exports))

(define env
  (environment '(vhc runtime primops-int) '(vhc runtime primops-narrow)
               '(vhc runtime primops-float) '(vhc runtime primops-addr)
               '(vhc runtime primops-bytearray) '(vhc runtime primops-misc)))

(define exports
  (append int-exports narrow-exports float-exports addr-exports bytearray-exports
          misc-exports))

(check-equal! "every export starts with prim:" '()
              (filter (lambda (x)
                        (let ([s (symbol->string x)])
                          (not (and (> (string-length s) 5)
                                    (string=? (substring s 0 5) "prim:")))))
                      exports))

(check-equal! "every export is a procedure" '()
              (filter (lambda (x)
                        (not (procedure? (eval x env))))
                      exports))

;;; Division by zero raises divZero

;; The payload of what (thunk) raises, or 'none when it returns.
(define (raised-payload thunk)
  (guard (c [(haskell-exception? c) (haskell-exception-payload c)]
            [else 'other])
    (thunk)
    'none))

(for-each
 (lambda (name+proc)
   (check-equal! (format "~a by 0 raises divZero" (car name+proc)) 'divZero
                 (raised-payload (lambda () ((cdr name+proc) 7 0)))))
 (list (cons "quotInt#" prim:quotInt^) (cons "remInt#" prim:remInt^)
       (cons "quotRemInt#" prim:quotRemInt^)
       (cons "quotWord#" prim:quotWord^) (cons "remWord#" prim:remWord^)
       (cons "quotRemWord#" prim:quotRemWord^)
       (cons "quotInt64#" prim:quotInt64^) (cons "remInt64#" prim:remInt64^)
       (cons "quotWord64#" prim:quotWord64^) (cons "remWord64#" prim:remWord64^)))

(check-equal! "0 quot 0 raises" 'divZero (raised-payload (lambda () (prim:quotInt^ 0 0))))

;;; minBound quot -1 wraps

(check-equal! "minBound quot -1" int-min (prim:quotInt^ int-min -1))
(check-equal! "minBound rem -1" 0 (prim:remInt^ int-min -1))
(check-equal! "minBound quotRem -1" (list int-min 0)
              (call-with-values (lambda () (prim:quotRemInt^ int-min -1)) list))
(check-equal! "minBound quotInt64 -1" int-min (prim:quotInt64^ int-min -1))
(check-equal! "minBound remInt64 -1" 0 (prim:remInt64^ int-min -1))

;;; Silly shifts give 0

(define silly-counts (list -1 -64 64 65 100 (expt 2 62) (- (expt 2 62))))

(for-each
 (lambda (name+proc)
   (for-each
    (lambda (a)
      (for-each
       (lambda (n)
         (check-equal! (format "~a ~a by ~a" (car name+proc) a n) 0
                       ((cdr name+proc) a n)))
       silly-counts))
    '(1 -1 7)))
 (list (cons "uncheckedIShiftL#" prim:uncheckedIShiftL^)
       (cons "uncheckedIShiftRA#" prim:uncheckedIShiftRA^)
       (cons "uncheckedIShiftRL#" prim:uncheckedIShiftRL^)
       (cons "uncheckedIShiftL64#" prim:uncheckedIShiftL64^)
       (cons "uncheckedIShiftRA64#" prim:uncheckedIShiftRA64^)
       (cons "uncheckedIShiftRL64#" prim:uncheckedIShiftRL64^)))

(for-each
 (lambda (name+proc)
   (for-each
    (lambda (n)
      (check-equal! (format "~a by ~a" (car name+proc) n) 0 ((cdr name+proc) 7 n)))
    silly-counts))
 (list (cons "uncheckedShiftL#" prim:uncheckedShiftL^)
       (cons "uncheckedShiftRL#" prim:uncheckedShiftRL^)
       (cons "uncheckedShiftL64#" prim:uncheckedShiftL64^)
       (cons "uncheckedShiftRL64#" prim:uncheckedShiftRL64^)))

;;; chr# of a bad code point

(check-equal! "chr# keeps a bad code point" #x110000 (prim:chr^ #x110000))
(check-equal! "chr# keeps -1" -1 (prim:chr^ -1))

;;; Canonical results

;; Is x an Int# value: in range, and a fixnum when it fits one?
(define (int-value? x)
  (and (exact? x) (integer? x) (<= int-min x int-max)
       (or (fixnum? x) (not (<= (most-negative-fixnum) x (most-positive-fixnum))))))

(define (word-value? x)
  (and (exact? x) (integer? x) (<= 0 x word-max)
       (or (fixnum? x) (> x (most-positive-fixnum)))))

(check-equal! "maxBound +# 1" int-min (prim:+^ int-max 1))
(check-equal! "minBound -# 1" int-max (prim:-^ int-min 1))
(check-equal! "maxBound *# maxBound" 1 (prim:*^ int-max int-max))
(check-equal! "negateInt# minBound" int-min (prim:negateInt^ int-min))
(check-equal! "maxBound plusWord# 1" 0 (prim:plusWord^ word-max 1))
(check-equal! "0 minusWord# 1" word-max (prim:minusWord^ 0 1))
(check-equal! "not# 0" word-max (prim:not^ 0))
(check-equal! "int2Word# -1" word-max (prim:int2Word^ -1))
(check-equal! "word2Int# maxBound" -1 (prim:word2Int^ word-max))
(check-equal! "uncheckedIShiftRL# -1 by 0" -1 (prim:uncheckedIShiftRL^ -1 0))
(check-equal! "uncheckedIShiftRL# -1 by 1" int-max (prim:uncheckedIShiftRL^ -1 1))
(check-equal! "narrow8Int# 2^64+255" -1 (prim:narrow8Int^ (+ (expt 2 64) 255)))

(define ints (list int-min (+ int-min 1) (- (expt 2 60)) -1 0 1 (expt 2 60) int-max))
(define words (list 0 1 (expt 2 60) (expt 2 63) word-max))

(for-each
 (lambda (name+proc)
   (for-each
    (lambda (a)
      (for-each
       (lambda (b)
         (check! (format "~a ~a ~a: canonical" (car name+proc) a b)
                 (int-value? ((cdr name+proc) a b))))
       ints))
    ints))
 (list (cons "+#" prim:+^) (cons "-#" prim:-^) (cons "*#" prim:*^)
       (cons "andI#" prim:andI^) (cons "xorI#" prim:xorI^)))

(for-each
 (lambda (name+proc)
   (for-each
    (lambda (a)
      (for-each
       (lambda (b)
         (check! (format "~a ~a ~a: canonical" (car name+proc) a b)
                 (word-value? ((cdr name+proc) a b))))
       words))
    words))
 (list (cons "plusWord#" prim:plusWord^) (cons "minusWord#" prim:minusWord^)
       (cons "timesWord#" prim:timesWord^) (cons "xor#" prim:xor^)))

(check! "1 +# 2 is a fixnum" (fixnum? (prim:+^ 1 2)))
(check! "small wrap gives a fixnum" (fixnum? (prim:+^ int-max int-min)))
(check-equal! "comparisons give 1" 1 (prim:<^ 1 2))
(check-equal! "comparisons give 0" 0 (prim:<^ 2 1))
(check-equal! "/=# is 0 on equal" 0 (prim:/=^ 5 5))

;;; quotRem gives two values

(check-equal! "quotRemInt#: two values" '(-3 -1)
              (call-with-values (lambda () (prim:quotRemInt^ -7 2)) list))
(check-equal! "quotRemWord#: two values" '(3 1)
              (call-with-values (lambda () (prim:quotRemWord^ 7 2)) list))

;;; IntN# and WordN#

;; The export of the occ made from format string f and width n.
(define (sized f n)
  (eval (string->symbol (format f n)) env))

(define widths '(8 16 32))

;; The edges of n bits, as IntN# and as WordN# values.
(define (int-edges n)
  (let ([h (expt 2 (- n 1))])
    (list (- h) (+ (- h) 1) -2 -1 0 1 2 (- h 2) (- h 1))))

(define (word-edges n)
  (let ([h (expt 2 (- n 1))] [m (expt 2 n)])
    (list 0 1 2 (- h 1) h (+ h 1) (- m 2) (- m 1))))

;; Is x a canonical IntN# (WordN#) value?
(define (int-n? n x)
  (and (fixnum? x) (<= (- (expt 2 (- n 1))) x (- (expt 2 (- n 1)) 1))))

(define (word-n? n x)
  (and (fixnum? x) (<= 0 x (- (expt 2 n) 1))))

;; The values of (thunk), as a list.
(define (values-of thunk)
  (call-with-values thunk list))

;; Division by 0 raises divZero, minBound quot -1 wraps.
(define (check-div n)
  (for-each
   (lambda (f)
     (check-equal! (format "~a by 0 raises divZero" (format f n)) 'divZero
                   (raised-payload (lambda () ((sized f n) 7 0)))))
   '("prim:quotInt~a^" "prim:remInt~a^" "prim:quotRemInt~a^"
     "prim:quotWord~a^" "prim:remWord~a^" "prim:quotRemWord~a^"))
  (let ([lo (- (expt 2 (- n 1)))]
        [quot-rem (sized "prim:quotRemInt~a^" n)])
    (check-equal! (format "Int~a minBound quot -1" n) lo
                  ((sized "prim:quotInt~a^" n) lo -1))
    (check-equal! (format "Int~a minBound rem -1" n) 0
                  ((sized "prim:remInt~a^" n) lo -1))
    (check-equal! (format "Int~a minBound quotRem -1" n) (list lo 0)
                  (values-of (lambda () (quot-rem lo -1))))))

;; Shifts by < 0 or >= N give 0. A shift by N - 1 still shifts.
(define (check-silly-shifts n)
  (for-each
   (lambda (f+a)
     (let ([name (format (car f+a) n)] [shift (sized (car f+a) n)] [a (cdr f+a)])
       (for-each
        (lambda (k)
          (check-equal! (format "~a ~a by ~a" name a k) 0 (shift a k)))
        (list -1 n (+ n 1) 63 64 100 (expt 2 62) (- (expt 2 62))))
       (check! (format "~a ~a by ~a is not 0" name a (- n 1))
               (not (= 0 (shift a (- n 1)))))))
   (list (cons "prim:uncheckedShiftLInt~a^" 1)
         (cons "prim:uncheckedShiftRAInt~a^" -1)
         (cons "prim:uncheckedShiftRLInt~a^" -1)
         (cons "prim:uncheckedShiftLWord~a^" 1)
         (cons "prim:uncheckedShiftRLWord~a^" (- (expt 2 n) 1)))))

;; Checks that op gives a value good? at width n on each pair of xs ys.
(define (check-canonical-2 n f good? xs ys)
  (let ([op (sized f n)])
    (for-each
     (lambda (a)
       (for-each
        (lambda (b)
          (check! (format "~a ~a ~a: canonical" (format f n) a b) (good? n (op a b))))
        ys))
     xs)))

(define (check-canonical-1 n f good? xs)
  (let ([op (sized f n)])
    (for-each
     (lambda (a)
       (check! (format "~a ~a: canonical" (format f n) a) (good? n (op a))))
     xs)))

;; Results are canonical: in range, and fixnums.
(define (check-canonical n)
  (let ([counts (list 0 1 (quotient n 2) (- n 1))])
    (for-each
     (lambda (f) (check-canonical-2 n f int-n? (int-edges n) (int-edges n)))
     '("prim:plusInt~a^" "prim:subInt~a^" "prim:timesInt~a^"))
    (for-each
     (lambda (f) (check-canonical-2 n f word-n? (word-edges n) (word-edges n)))
     '("prim:plusWord~a^" "prim:subWord~a^" "prim:timesWord~a^"))
    (for-each
     (lambda (f) (check-canonical-2 n f int-n? (int-edges n) counts))
     '("prim:uncheckedShiftLInt~a^" "prim:uncheckedShiftRAInt~a^"
       "prim:uncheckedShiftRLInt~a^"))
    (for-each
     (lambda (f) (check-canonical-2 n f word-n? (word-edges n) counts))
     '("prim:uncheckedShiftLWord~a^" "prim:uncheckedShiftRLWord~a^"))
    (check-canonical-1 n "prim:negateInt~a^" int-n? (int-edges n))
    (check-canonical-1 n "prim:notWord~a^" word-n? (word-edges n))))

;; The conversions from Int# and Word# take a bignum, and quotRem
;; gives two values.
(define (check-misc n)
  (let ([quot-rem-int (sized "prim:quotRemInt~a^" n)]
        [quot-rem-word (sized "prim:quotRemWord~a^" n)])
    (check-equal! (format "intToInt~a# of -2^64-1" n) -1
                  ((sized "prim:intToInt~a^" n) (- -1 (expt 2 64))))
    (check-equal! (format "wordToWord~a# of 2^64-1" n) (- (expt 2 n) 1)
                  ((sized "prim:wordToWord~a^" n) word-max))
    (check-equal! (format "quotRemInt~a#: two values" n) '(-3 -1)
                  (values-of (lambda () (quot-rem-int -7 2))))
    (check-equal! (format "quotRemWord~a#: two values" n) '(3 1)
                  (values-of (lambda () (quot-rem-word 7 2))))))

(for-each
 (lambda (n)
   (check-div n)
   (check-silly-shifts n)
   (check-canonical n)
   (check-misc n))
 widths)

;;; Double# and Float#

;; The raw bits of a double, so -0.0 and 0.0 differ.
(define (bits x)
  (let ([b (make-bytevector 8)])
    (bytevector-ieee-double-set! b 0 x (endianness little))
    (bytevector-u64-ref b 0 (endianness little))))

(define (same-double? x y) (= (bits x) (bits y)))

;; NaN from two origins: their bits differ (FFF8... and 7FF8...).
(define nans (list +nan.0 (fl/ 0.0 0.0)))

;; NaN compares false, but /= is 1, with NaN on either side.
(for-each
 (lambda (name+want)
   (let ([op (eval (car name+want) env)] [want (cdr name+want)])
     (for-each
      (lambda (nan)
        (for-each
         (lambda (x)
           (check-equal! (format "~a NaN ~a" (car name+want) x) want (op nan x))
           (check-equal! (format "~a ~a NaN" (car name+want) x) want (op x nan)))
         (list nan 0.0 1.0 +inf.0 -inf.0)))
      nans)))
 '((prim:==^^ . 0) (prim:/=^^ . 1) (prim:<^^ . 0) (prim:<=^^ . 0) (prim:>^^ . 0)
   (prim:>=^^ . 0) (prim:eqFloat^ . 0) (prim:neFloat^ . 1) (prim:ltFloat^ . 0)
   (prim:leFloat^ . 0) (prim:gtFloat^ . 0) (prim:geFloat^ . 0)))

;; -0.0
(check! "negateDouble# 0.0 is -0.0" (same-double? -0.0 (prim:negateDouble^ 0.0)))
(check! "negateDouble# -0.0 is 0.0" (same-double? 0.0 (prim:negateDouble^ -0.0)))
(check! "negateFloat# 0.0 is -0.0" (same-double? -0.0 (prim:negateFloat^ 0.0)))
(check! "fabsDouble# -0.0 is 0.0" (same-double? 0.0 (prim:fabsDouble^ -0.0)))
(check! "fabsFloat# -0.0 is 0.0" (same-double? 0.0 (prim:fabsFloat^ -0.0)))
(check! "-0.0 +## -0.0 is -0.0" (same-double? -0.0 (prim:+^^ -0.0 -0.0)))
(check! "-0.0 plusFloat# -0.0 is -0.0" (same-double? -0.0 (prim:plusFloat^ -0.0 -0.0)))
(check! "0.0 -## 0.0 is 0.0" (same-double? 0.0 (prim:-^^ 0.0 0.0)))
(check! "sqrtDouble# -0.0 is -0.0" (same-double? -0.0 (prim:sqrtDouble^ -0.0)))
(check-equal! "0.0 ==## -0.0" 1 (prim:==^^ 0.0 -0.0))
(check-equal! "0.0 <## -0.0" 0 (prim:<^^ 0.0 -0.0))
(check-equal! "double2Int# -0.0" 0 (prim:double2Int^ -0.0))
(check! "int2Double# 0 is 0.0" (same-double? 0.0 (prim:int2Double^ 0)))
(check! "1 /## -0.0 is -inf" (same-double? -inf.0 (prim:/^^ 1.0 -0.0)))
(check! "sqrtDouble# -1.0 is NaN" (nan? (prim:sqrtDouble^ -1.0)))

;; int2Float# and word2Float# round once (Note [Float#]). Naively
;; (flsingle (inexact x)) gives 2^k for x = 2^k + 2^(k-24) + 1.
(for-each
 (lambda (k)
   (let ([x (+ (expt 2 k) (expt 2 (- k 24)) 1)]
         [want (+ (expt 2 k) (expt 2 (- k 23)))])
     (when (< x (expt 2 63))
       (check-equal! (format "int2Float# 2^~a+2^~a+1" k (- k 24)) want
                     (exact (prim:int2Float^ x)))
       (check-equal! (format "int2Float# -(2^~a+2^~a+1)" k (- k 24)) (- want)
                     (exact (prim:int2Float^ (- x)))))
     (check-equal! (format "word2Float# 2^~a+2^~a+1" k (- k 24)) want
                   (exact (prim:word2Float^ x)))
     (check! (format "naive rounding is wrong at 2^~a" k)
             (not (= want (exact (flsingle (inexact x))))))))
 '(54 55 60 62 63))

(check-equal! "int2Float# minBound" (- (expt 2 63)) (exact (prim:int2Float^ int-min)))
(check-equal! "int2Float# maxBound" (expt 2 63) (exact (prim:int2Float^ int-max)))
(check-equal! "word2Float# maxBound" (expt 2 64) (exact (prim:word2Float^ word-max)))
(check-equal! "int2Float# 2^24+1 (a tie)" (expt 2 24)
              (exact (prim:int2Float^ (+ (expt 2 24) 1))))
(check-equal! "int2Float# 2^60+2^36 (a tie)" (expt 2 60)
              (exact (prim:int2Float^ (+ (expt 2 60) (expt 2 36)))))
(check-equal! "int2Double# 2^53+1" (expt 2 53)
              (exact (prim:int2Double^ (+ (expt 2 53) 1))))
(check-equal! "word2Double# maxBound" (expt 2 64) (exact (prim:word2Double^ word-max)))

;; double2Int# truncates; NaN, +-inf and out of range give minBound.
(for-each
 (lambda (name+proc)
   (let ([f (cdr name+proc)] [name (car name+proc)])
     (for-each
      (lambda (x)
        (check-equal! (format "~a ~a is minBound" name x) int-min (f x)))
      (list +nan.0 (fl/ 0.0 0.0) +inf.0 -inf.0 9223372036854775808.0
            -9223372036854777856.0 1e300 -1e300))
     (check-equal! (format "~a -2^63" name) int-min (f -9223372036854775808.0))
     (check-equal! (format "~a 2.7" name) 2 (f 2.7))
     (check-equal! (format "~a -2.7" name) -2 (f -2.7))
     (check-equal! (format "~a -0.5" name) 0 (f -0.5))
     (check! (format "~a 1e18 is a fixnum" name) (fixnum? (f 1e18)))))
 (list (cons "double2Int#" prim:double2Int^) (cons "float2Int#" prim:float2Int^)))

(check-equal! "double2Int# 2^63-1024" (- (expt 2 63) 1024)
              (prim:double2Int^ 9223372036854774784.0))
(check-equal! "double2Int# 2^60" (expt 2 60) (prim:double2Int^ 1152921504606846976.0))
(check-equal! "double2Int# -2^60" (- (expt 2 60))
              (prim:double2Int^ -1152921504606846976.0))

;; Float# results hold a binary32 value (or NaN).
(define (binary32? x) (and (flonum? x) (or (nan? x) (fl= x (flsingle x)))))

(define float-args
  (map flsingle (list 0.0 -0.0 1.0 -1.0 0.1 (/ 1.0 3.0) 16777216.0 3.4028234663852886e38
                      1.401298464324817e-45 +inf.0 -inf.0 +nan.0 3.0 7.0)))

(for-each
 (lambda (name+proc)
   (for-each
    (lambda (a)
      (for-each
       (lambda (b)
         (check! (format "~a ~a ~a: binary32" (car name+proc) a b)
                 (binary32? ((cdr name+proc) a b))))
       float-args))
    float-args))
 (list (cons "plusFloat#" prim:plusFloat^) (cons "minusFloat#" prim:minusFloat^)
       (cons "timesFloat#" prim:timesFloat^) (cons "divideFloat#" prim:divideFloat^)))

(for-each
 (lambda (x)
   (check! (format "sqrtFloat# ~a: binary32" x) (binary32? (prim:sqrtFloat^ x)))
   (check! (format "negateFloat# ~a: binary32" x) (binary32? (prim:negateFloat^ x))))
 float-args)

(for-each
 (lambda (x)
   (check! (format "double2Float# ~a: binary32" x) (binary32? (prim:double2Float^ x))))
 (list 0.1 1e308 5e-324 (/ 1.0 3.0) 16777217.0 3.4028235677973366e38 +nan.0))

(for-each
 (lambda (x)
   (check! (format "int2Float# ~a: binary32" x) (binary32? (prim:int2Float^ x))))
 (list 0 1 -1 (+ (expt 2 24) 1) (+ (expt 2 53) 1) (+ (expt 2 60) 1) int-min int-max))

(for-each
 (lambda (x)
   (check! (format "word2Float# ~a: binary32" x) (binary32? (prim:word2Float^ x))))
 (list 0 1 (+ (expt 2 24) 1) (+ (expt 2 53) 1) (+ (expt 2 63) 1) word-max))

(check! "0.1 plusFloat# 0.2 is not the double sum"
        (not (fl= (prim:plusFloat^ (flsingle 0.1) (flsingle 0.2))
                  (fl+ (flsingle 0.1) (flsingle 0.2)))))
(check-equal! "2^24 plusFloat# 1 rounds" 16777216.0 (prim:plusFloat^ 16777216.0 1.0))

;;; Inlining (both variants): a hard check on a hot set

;; Does the s-expression x hold a symbol whose name starts with
;; prim:? By name, since a call that is not inlined shows up as a
;; gensym, like ($top-level-value '#{prim:+^ ...}). Any prim: name
;; counts: an alias may show up as the procedure it names.
(define (holds-prim? x)
  (cond
    [(symbol? x)
     (let ([s (symbol->string x)])
       (and (>= (string-length s) 5) (string=? (substring s 0 5) "prim:")))]
    [(pair? x) (or (holds-prim? (car x)) (holds-prim? (cdr x)))]
    [else #f]))

;; The number of arguments f takes (a one-bit mask).
(define (arity f)
  (- (bitwise-length (procedure-arity-mask f)) 1))

;; Is a call to the export sym inlined at optimize level n?
(define (inlined? sym n)
  (let* ([f (eval sym env)]
         [args (map (lambda (i) (string->symbol (format "x~a" i))) (iota (arity f)))]
         [code (parameterize ([optimize-level n])
                 (expand/optimize
                  `(lambda ,args
                     (import (vhc runtime primops-int) (vhc runtime primops-narrow)
                             (vhc runtime primops-float) (vhc runtime primops-addr)
                             (vhc runtime primops-bytearray) (vhc runtime primops-misc))
                     (,sym ,@args))))])
    (not (holds-prim? code))))

(check! "inline: a call that stays is seen" (not (inlined? 'prim:quotInt^ 2)))

;; Codegen relies on these being inlined (docs/runtime.md).
(define hot-set
  '(prim:+^ prim:-^ prim:*^ prim:andI^ prim:orI^ prim:xorI^ prim:notI^
    prim:>^ prim:>=^ prim:==^ prim:/=^ prim:<^ prim:<=^
    prim:gtWord^ prim:geWord^ prim:eqWord^ prim:neWord^ prim:ltWord^ prim:leWord^
    prim:gtChar^ prim:geChar^ prim:eqChar^ prim:neChar^ prim:ltChar^ prim:leChar^
    prim:plusInt8^ prim:subInt8^ prim:plusWord8^ prim:subWord8^
    prim:plusInt16^ prim:subInt16^ prim:plusWord16^ prim:subWord16^
    prim:plusInt32^ prim:subInt32^ prim:plusWord32^ prim:subWord32^
    prim:==^^ prim:/=^^ prim:<^^ prim:<=^^ prim:>^^ prim:>=^^
    prim:+^^ prim:-^^ prim:*^^ prim:/^^
    prim:eqFloat^ prim:neFloat^ prim:ltFloat^ prim:leFloat^ prim:gtFloat^ prim:geFloat^
    prim:plusFloat^ prim:minusFloat^ prim:timesFloat^ prim:divideFloat^
    prim:indexCharOffAddr^ prim:plusAddr^ prim:minusAddr^ prim:eqAddr^ prim:neAddr^
    prim:indexCharArray^ prim:readCharArray^ prim:writeCharArray^ prim:sizeofByteArray^
    prim:reallyUnsafePtrEquality^))

(for-each
 (lambda (n)
   (for-each
    (lambda (sym)
      (check! (format "inline ~a: ~a" n sym) (inlined? sym n)))
    hot-set)
   (printf "inline ~a: calls: ~a\n" n
           (sort-symbols (filter (lambda (s) (not (inlined? s n))) exports))))
 '(2 3))
