;;; Tests for the primop libraries (docs/runtime.md): the cases the
;;; oracle leaves out (Note [Undefined primops] in primops-int.sls,
;;; Note [Undefined narrow primops] in primops-narrow.sls, Note
;;; [Undefined float primops] in primops-float.sls), canonical
;;; results, the values of quotRem, NaN and -0.0, the int2Float#
;;; rounding, the float RTS entries, and which procedures Chez
;;; inlines. An rt- test: it runs against both variants.
(import (chezscheme) (tests harness) (only (tests rt-util) raised vals catch check-clean!)
        (only (vhc runtime control) prim:raiseIO^)
        (only (vhc runtime thunk) make-thunk1 thunk-code)
        (only (vhc runtime prims) make-pinned-bytevector pinned-bytevector-address)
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

(check-equal! "primops-int: 135 exports" 135 (length int-exports))
(check-equal! "primops-narrow: 120 exports" 120 (length narrow-exports))
(check-equal! "primops-float: 91 exports" 91 (length float-exports))
(check-equal! "primops-addr: 120 exports" 120 (length addr-exports))
(check-equal! "primops-bytearray: 127 exports" 127 (length bytearray-exports))
(check-equal! "primops-misc: 31 exports" 31 (length misc-exports))

(define env
  (environment '(vhc runtime primops-int) '(vhc runtime primops-narrow)
               '(vhc runtime primops-float) '(vhc runtime primops-addr)
               '(vhc runtime primops-bytearray) '(vhc runtime primops-misc)))

(define all-exports
  (append int-exports narrow-exports float-exports addr-exports bytearray-exports
          misc-exports))

;; Does the name of symbol x start with prefix?
(define (named? prefix x)
  (let ([s (symbol->string x)])
    (and (> (string-length s) (string-length prefix))
         (string=? (substring s 0 (string-length prefix)) prefix))))

(check-equal! "every export starts with prim: or rts:" '()
              (filter (lambda (x) (not (or (named? "prim:" x) (named? "rts:" x))))
                      all-exports))

;; RTS entries live in the library of their domain. Here primops-float
;; has four and primops-misc one.
(check-equal! "the rts: entries"
              '(rts:__int_encodeDouble rts:__word_encodeDouble
                rts:reallyUnsafePtrEqualityUpToTag rts:rintDouble rts:rintFloat)
              (sort-symbols (filter (lambda (x) (named? "rts:" x)) all-exports)))

(check-equal! "primops-float: 87 prim:, 4 rts:" '(87 4)
              (list (length (filter (lambda (x) (named? "prim:" x)) float-exports))
                    (length (filter (lambda (x) (named? "rts:" x)) float-exports))))

(check-equal! "every export is a procedure" '()
              (filter (lambda (x)
                        (not (procedure? (eval x env))))
                      all-exports))

;; The primops: the rest of the file checks only these.
(define exports (filter (lambda (x) (named? "prim:" x)) all-exports))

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

;;; Carry and double-word

;; quotRemWord2#: by 0 raises, hi >= d wraps the quotient.
(check-equal! "quotRemWord2# by 0 raises divZero" 'divZero
              (raised-payload (lambda () (prim:quotRemWord2^ 0 7 0))))
(check-equal! "quotRemWord2# 5:0 by 5 wraps" '(0 0)
              (call-with-values (lambda () (prim:quotRemWord2^ 5 0 5)) list))
(check-equal! "quotRemWord2# 1:1 by 1 wraps" '(1 0)
              (call-with-values (lambda () (prim:quotRemWord2^ 1 1 1)) list))
(check-equal! "quotRemWord2# biggest quotient" (list word-max (- word-max 1))
              (call-with-values (lambda () (prim:quotRemWord2^ (- word-max 1) word-max
                                                              word-max))
                list))

;; GHC's values (the oracle has them too): pinned here for when GHC
;; is missing.
(check-equal! "timesWord2# maxBound maxBound" (list (- word-max 1) 1)
              (call-with-values (lambda () (prim:timesWord2^ word-max word-max)) list))
(check-equal! "timesInt2# 2^62 4" '(1 1 0)
              (call-with-values (lambda () (prim:timesInt2^ (expt 2 62) 4)) list))
(check-equal! "timesInt2# 2^62 2" (list 1 0 int-min)
              (call-with-values (lambda () (prim:timesInt2^ (expt 2 62) 2)) list))
(check-equal! "timesInt2# -2^32 2^31" (list 0 -1 int-min)
              (call-with-values (lambda () (prim:timesInt2^ (- (expt 2 32)) (expt 2 31)))
                list))
(check-equal! "timesInt2# 2^62 6: needed" 1
              (call-with-values (lambda () (prim:timesInt2^ (expt 2 62) 6))
                (lambda (c h l) c)))
(check-equal! "subWordC# 0 maxBound" '(1 1)
              (call-with-values (lambda () (prim:subWordC^ 0 word-max)) list))
(check-equal! "mulIntMayOflo# 2^62 4" -1 (prim:mulIntMayOflo^ (expt 2 62) 4))
(check-equal! "mulIntMayOflo# minBound minBound" (- (expt 2 62))
              (prim:mulIntMayOflo^ int-min int-min))
(check-equal! "mulIntMayOflo# maxBound maxBound" (+ (- (expt 2 62)) 1)
              (prim:mulIntMayOflo^ int-max int-max))
(check-equal! "mulIntMayOflo# minBound 2" 1 (prim:mulIntMayOflo^ int-min 2))
(check-equal! "mulIntMayOflo# 2^31 2^31" 0 (prim:mulIntMayOflo^ (expt 2 31) (expt 2 31)))

;; Edge ints for the products.
(define mul-ints
  (list int-min (+ int-min 1) (- (expt 2 62)) (- (expt 2 32)) -3037000500 -3037000499
        (- (expt 2 31)) -2 -1 0 1 2 (expt 2 31) 3037000499 3037000500 (expt 2 32)
        (expt 2 62) int-max))

;; mulIntMayOflo# is exact: 0 iff the product fits.
(for-each
 (lambda (a)
   (for-each
    (lambda (b)
      (check-equal! (format "mulIntMayOflo# ~a ~a: 0 iff it fits" a b)
                    (<= int-min (* a b) int-max)
                    (= 0 (prim:mulIntMayOflo^ a b))))
    mul-ints))
 mul-ints)

;; Carries are 0 or 1, and every result is canonical.
(define (bit? x) (or (eqv? x 0) (eqv? x 1)))

(for-each
 (lambda (a)
   (for-each
    (lambda (b)
      (let-values ([(r c) (prim:addIntC^ a b)])
        (check! (format "addIntC# ~a ~a: canonical" a b)
                (and (int-value? r) (bit? c) (= r (prim:+^ a b))
                     (eqv? c (if (<= int-min (+ a b) int-max) 0 1)))))
      (let-values ([(r c) (prim:subIntC^ a b)])
        (check! (format "subIntC# ~a ~a: canonical" a b)
                (and (int-value? r) (bit? c) (= r (prim:-^ a b))
                     (eqv? c (if (<= int-min (- a b) int-max) 0 1)))))
      (let-values ([(c h l) (prim:timesInt2^ a b)])
        (check! (format "timesInt2# ~a ~a: canonical" a b)
                (and (bit? c) (int-value? h) (int-value? l)
                     (= (* a b) (+ (* h (expt 2 64)) (logand l word-max)))
                     (eqv? c (if (<= int-min (* a b) int-max) 0 1))))))
    mul-ints))
 mul-ints)

(define mul-words
  (list 0 1 2 (- (expt 2 32) 1) (expt 2 32) (- (expt 2 60) 1) (expt 2 60) (expt 2 63)
        (- word-max 1) word-max))

(for-each
 (lambda (a)
   (for-each
    (lambda (b)
      (let-values ([(r c) (prim:addWordC^ a b)])
        (check! (format "addWordC# ~a ~a: canonical" a b)
                (and (word-value? r) (bit? c) (= (+ a b) (+ r (* c (expt 2 64)))))))
      (let-values ([(r c) (prim:subWordC^ a b)])
        (check! (format "subWordC# ~a ~a: canonical" a b)
                (and (word-value? r) (bit? c) (= (- a b) (- r (* c (expt 2 64)))))))
      (let-values ([(h l) (prim:plusWord2^ a b)])
        (check! (format "plusWord2# ~a ~a: canonical" a b)
                (and (word-value? h) (word-value? l)
                     (= (+ a b) (+ (* h (expt 2 64)) l)))))
      (let-values ([(h l) (prim:timesWord2^ a b)])
        (check! (format "timesWord2# ~a ~a: canonical" a b)
                (and (word-value? h) (word-value? l)
                     (= (* a b) (+ (* h (expt 2 64)) l))))))
    mul-words))
 mul-words)

;;; Bit ops

;; Narrow swap and reverse give 0 above N (GHC: undefined).
(check-equal! "bitReverse16# #xff00" 255 (prim:bitReverse16^ #xff00))
(check-equal! "bitReverse16# #xffff0000" 0 (prim:bitReverse16^ #xffff0000))
(check-equal! "bitReverse8# #x1ff" 255 (prim:bitReverse8^ #x1ff))
(check-equal! "bitReverse32# 2^32+1" (expt 2 31) (prim:bitReverse32^ (+ (expt 2 32) 1)))
(check-equal! "byteSwap16# #x1ff" 65281 (prim:byteSwap16^ #x1ff))
(check-equal! "byteSwap32# #x1ffffffff" #xffffffff (prim:byteSwap32^ #x1ffffffff))
(check-equal! "byteSwap# #x12345678abcdef01" #x01efcdab78563412
              (prim:byteSwap^ #x12345678abcdef01))
(check-equal! "clz8# #x100" 8 (prim:clz8^ #x100))
(check-equal! "ctz32# 2^32" 32 (prim:ctz32^ (expt 2 32)))
(check-equal! "clz# 0" 64 (prim:clz^ 0))
(check-equal! "ctz# 0" 64 (prim:ctz^ 0))
(check-equal! "pdep# full mask" word-max (prim:pdep^ word-max word-max))
(check-equal! "pext8# #x1ff #x101" 1 (prim:pext8^ #x1ff #x101))

(define bit-words
  (list 0 1 255 #x1ff #xff00 #xffff0000 (expt 2 32) (expt 2 60) (expt 2 63)
        #x12345678abcdef01 word-max))

;; Each pair is an export and n: its result must be below 2^n.
(for-each
 (lambda (name+n)
   (let ([f (eval (string->symbol (car name+n)) env)] [n (cdr name+n)])
     (for-each
      (lambda (w)
        (check! (format "~a ~a: canonical" (car name+n) w)
                (let ([r (f w)]) (and (word-value? r) (< r (expt 2 n))))))
      bit-words)))
 '(("prim:popCnt8^" . 4) ("prim:popCnt16^" . 5) ("prim:popCnt32^" . 6)
   ("prim:popCnt^" . 7) ("prim:clz8^" . 4) ("prim:clz32^" . 6) ("prim:clz^" . 7)
   ("prim:ctz16^" . 5) ("prim:ctz^" . 7)
   ("prim:byteSwap16^" . 16) ("prim:byteSwap32^" . 32) ("prim:byteSwap^" . 64)
   ("prim:bitReverse8^" . 8) ("prim:bitReverse16^" . 16) ("prim:bitReverse32^" . 32)
   ("prim:bitReverse^" . 64)))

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

;;; Stubs by policy

(check-equal! "getCCSOf#" '(0) (vals (lambda () (prim:getCCSOf^ 'x))))
(check-equal! "getCurrentCCS#" '(0) (vals (lambda () (prim:getCurrentCCS^ 'x))))

;; An action that sets a box and returns 42.
(define (stub-action b) (lambda (s) (set-box! b (+ (unbox b) 1)) 42))

(define (check-runs-action name run)
  (let ([b (box 0)])
    (check-equal! (format "~a: the action's value" name) '(42)
                  (vals (lambda () (run (stub-action b)))))
    (check-equal! (format "~a: the action ran once" name) 1 (unbox b)))
  ;; A thunk action is forced first.
  (let* ([b (box 0)]
         [th (make-thunk1 (lambda (self fv1) (stub-action fv1)) b)])
    (check-equal! (format "~a: a thunk action" name) '(42)
                  (vals (lambda () (run th))))
    (check-equal! (format "~a: the thunk was forced, action ran once" name) 1
                  (unbox b)))
  ;; A raise goes up: nothing catches it here.
  (check-equal! (format "~a: a raise goes up" name) 'boom
                (raised (lambda () (run (lambda (s) (raise 'boom))))))
  ;; A Haskell raise in io reaches an enclosing catch#. io ran once,
  ;; no frame is left.
  (let* ([b (box 0)]
         [r (catch (lambda (s)
                     (run (lambda (s2) (set-box! b (+ (unbox b) 1)) (prim:raiseIO^ 'ex))))
                   (lambda (e s) e))])
    (check-equal! (format "~a: catch# gets the payload" name) 'ex r)
    (check-equal! (format "~a: io ran once before the raise" name) 1 (unbox b))
    (check-clean! (format "~a: after the raise" name))))

(check-runs-action "clearCCS#" prim:clearCCS^)
(check-runs-action "annotateStack#" (lambda (io) (prim:annotateStack^ 0 io)))

(let ([b (make-thunk1 (lambda (self fv1) 1) 0)])
  (check-equal! "annotateStack#: b is not forced" '(42)
                (vals (lambda () (prim:annotateStack^ b (lambda (s) 42)))))
  (check! "annotateStack#: b still a thunk" (and (thunk-code b) #t)))

;; whereFrom# writes nothing.
(let* ([buf (make-pinned-bytevector 64 #xAA)]
       [addr (pinned-bytevector-address buf)])
  (check-equal! "whereFrom#" '(0) (vals (lambda () (prim:whereFrom^ 'x addr))))
  (check-equal! "whereFrom#: the buffer is unchanged" (make-bytevector 64 #xAA) buf)
  (check-equal! "traceEvent#" 1 (length (vals (lambda () (prim:traceEvent^ addr)))))
  (check-equal! "traceMarker#" 1 (length (vals (lambda () (prim:traceMarker^ addr)))))
  (check-equal! "traceBinaryEvent#" 1
                (length (vals (lambda () (prim:traceBinaryEvent^ addr 8)))))
  (keep-live buf))

;; The 16 prefetch ops return one value, each.
(let ([prefetches (filter (lambda (x) (named? "prim:prefetch" x)) misc-exports)]
      [buf (make-pinned-bytevector 64 0)])
  (check-equal! "16 prefetch ops" 16 (length prefetches))
  (for-each
   (lambda (sym)
     (let ([f (eval sym env)])
       (check-equal! (format "~a: one value" sym) 1
                     (length (vals (lambda ()
                                     (if (= (procedure-arity-mask f) 2)
                                         (f 0)
                                         (f buf 1))))))))
   prefetches)
  (keep-live buf))

(let ([a (cons 1 2)])
  (check-equal! "reallyUnsafePtrEqualityUpToTag: same" 1
                (rts:reallyUnsafePtrEqualityUpToTag a a))
  (check-equal! "reallyUnsafePtrEqualityUpToTag: different" 0
                (rts:reallyUnsafePtrEqualityUpToTag a (cons 1 2))))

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

;; The Float# math ops.
(for-each
 (lambda (name)
   (let ([f (eval (string->symbol (format "prim:~aFloat^" name)) env)])
     (for-each
      (lambda (x)
        (check! (format "~aFloat# ~a: binary32" name x) (binary32? (f x))))
      float-args)))
 '("exp" "log" "sin" "cos" "tan" "asin" "acos" "atan" "sinh" "cosh" "tanh" "asinh"
   "acosh" "atanh" "expm1" "log1p"))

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
 (list (cons "powerFloat#" prim:powerFloat^) (cons "minFloat#" prim:minFloat^)
       (cons "maxFloat#" prim:maxFloat^)))

(for-each
 (lambda (name+proc)
   (for-each
    (lambda (x)
      (for-each
       (lambda (y)
         (check! (format "~a ~a ~a ~a: binary32" (car name+proc) x y x)
                 (binary32? ((cdr name+proc) x y x))))
       float-args))
    float-args))
 (list (cons "fmaddFloat#" prim:fmaddFloat^) (cons "fmsubFloat#" prim:fmsubFloat^)
       (cons "fnmaddFloat#" prim:fnmaddFloat^) (cons "fnmsubFloat#" prim:fnmsubFloat^)))

(for-each
 (lambda (w)
   (check! (format "castWord32ToFloat# ~a: binary32" w)
           (binary32? (prim:castWord32ToFloat^ w))))
 (list 0 1 #x7f7fffff #x7f800000 #x80000000 #xffffffff #x7fc00001 #x00800000))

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

;;; Float and Double math

;; The bits of a binary32 flonum.
(define (single-bits x) (prim:castFloatToWord32^ x))

;; Libm, not Chez's generic versions: no complex results, and expm1
;; and log1p keep tiny args. sinh 1 is glibc's value.
(check-equal! "sinhDouble# 1.0" #x3ff2cd9fc44eb982 (bits (prim:sinhDouble^ 1.0)))
(check! "acoshDouble# 0.5 is NaN" (nan? (prim:acoshDouble^ 0.5)))
(check! "atanhDouble# 2.0 is NaN" (nan? (prim:atanhDouble^ 2.0)))
(check! "logDouble# -1.0 is NaN" (nan? (prim:logDouble^ -1.0)))
(check! "log1pDouble# -1.0 is -inf" (same-double? -inf.0 (prim:log1pDouble^ -1.0)))
(check! "expm1Double# 1e-300" (same-double? 1e-300 (prim:expm1Double^ 1e-300)))
(check! "log1pDouble# 1e-300" (same-double? 1e-300 (prim:log1pDouble^ 1e-300)))
(check! "**## NaN 0.0 is 1.0" (same-double? 1.0 (prim:**^^ +nan.0 0.0)))
(check! "**## 1.0 NaN is 1.0" (same-double? 1.0 (prim:**^^ 1.0 +nan.0)))
(check! "**## -2.0 1/3 is NaN" (nan? (prim:**^^ -2.0 (/ 1.0 3.0))))
(check-equal! "expFloat# 1.0" #x402df854 (single-bits (prim:expFloat^ 1.0)))

;; Min and max: the second arg on NaN or equal args (Note [Min and
;; max]). GHC's values.
(check! "minDouble# NaN 1.0 is 1.0" (same-double? 1.0 (prim:minDouble^ +nan.0 1.0)))
(check! "minDouble# 1.0 NaN is NaN" (nan? (prim:minDouble^ 1.0 +nan.0)))
(check! "maxDouble# NaN 1.0 is 1.0" (same-double? 1.0 (prim:maxDouble^ +nan.0 1.0)))
(check! "minDouble# 0.0 -0.0 is -0.0" (same-double? -0.0 (prim:minDouble^ 0.0 -0.0)))
(check! "maxDouble# -0.0 0.0 is 0.0" (same-double? 0.0 (prim:maxDouble^ -0.0 0.0)))
(check! "maxDouble# 0.0 -0.0 is -0.0" (same-double? -0.0 (prim:maxDouble^ 0.0 -0.0)))
(check! "minFloat# 1.0 2.0 is 1.0" (same-double? 1.0 (prim:minFloat^ 1.0 2.0)))

;; Decode. GHC leaves the sign of a zero in decodeDouble_2Int# unset;
;; we give 1 (Note [Undefined float primops]).
(check-equal! "decodeDouble_2Int# 0.0" '(1 0 0 0)
              (values-of (lambda () (prim:decodeDouble_2Int^ 0.0))))
(check-equal! "decodeDouble_2Int# -0.0" '(1 0 0 0)
              (values-of (lambda () (prim:decodeDouble_2Int^ -0.0))))
(check-equal! "decodeDouble_Int64# -0.0" '(0 0)
              (values-of (lambda () (prim:decodeDouble_Int64^ -0.0))))
(check-equal! "decodeFloat_Int# -0.0" '(0 0)
              (values-of (lambda () (prim:decodeFloat_Int^ -0.0))))
;; GHC's values (the oracle has them too).
(check-equal! "decodeDouble_2Int# 5e-324" (list 1 (expt 2 20) 0 -1126)
              (values-of (lambda () (prim:decodeDouble_2Int^ 5e-324))))
(check-equal! "decodeDouble_2Int# -1.5" (list -1 (* 3 (expt 2 19)) 0 -52)
              (values-of (lambda () (prim:decodeDouble_2Int^ -1.5))))
(check-equal! "decodeDouble_Int64# 5e-324" (list (expt 2 52) -1126)
              (values-of (lambda () (prim:decodeDouble_Int64^ 5e-324))))
(check-equal! "decodeDouble_Int64# +inf" (list (expt 2 52) 972)
              (values-of (lambda () (prim:decodeDouble_Int64^ +inf.0))))
(check-equal! "decodeFloat_Int# 1.4e-45" (list (expt 2 23) -172)
              (values-of (lambda () (prim:decodeFloat_Int^ 1.401298464324817e-45))))
(check-equal! "decodeFloat_Int# NaN 7fc00000" '(12582912 105)
              (values-of (lambda ()
                           (prim:decodeFloat_Int^ (prim:castWord32ToFloat^ #x7fc00000)))))

;; Casts. A float sNaN turns quiet (Note [Undefined float primops]);
;; GHC gives 7f800001 back.
(check-equal! "float sNaN 7f800001 comes back quiet" #x7fc00001
              (prim:castFloatToWord32^ (prim:castWord32ToFloat^ #x7f800001)))
(check-equal! "a double sNaN keeps its bits" #x7ff0000000000001
              (prim:castDoubleToWord64^ (prim:castWord64ToDouble^ #x7ff0000000000001)))
(check-equal! "a quiet float NaN keeps its payload" #xffc00001
              (prim:castFloatToWord32^ (prim:castWord32ToFloat^ #xffc00001)))
(check-equal! "castDoubleToWord64# -0.0" (expt 2 63) (prim:castDoubleToWord64^ -0.0))
(check! "castWord64ToDouble# 2^63 is -0.0"
        (same-double? -0.0 (prim:castWord64ToDouble^ (expt 2 63))))
(check-equal! "castFloatToWord32# 1.0" #x3f800000 (prim:castFloatToWord32^ 1.0))

;; FMA: GHC's values.
(let ([a (+ 1.0 (expt 2.0 -12))])
  (check-equal! "fmaddFloat# rounds once" #x3f801001
                (single-bits (prim:fmaddFloat^ a a (expt 2.0 -50)))))
(check! "fmaddDouble# (1+2^-52)(1-2^-52)-1 is -2^-104"
        (let ([a (+ 1.0 (expt 2.0 -52))] [b (- 1.0 (expt 2.0 -52))])
          (same-double? (- (expt 2.0 -104)) (prim:fmaddDouble^ a b -1.0))))
(check! "fnmaddDouble# 0.0 1.0 -0.0 is -0.0"
        (same-double? -0.0 (prim:fnmaddDouble^ 0.0 1.0 -0.0)))
(check! "fmaddDouble# 1.0 1.0 -1.0 is +0.0"
        (same-double? 0.0 (prim:fmaddDouble^ 1.0 1.0 -1.0)))
(check! "fmsubDouble# -1.0 1.0 -1.0 is +0.0"
        (same-double? 0.0 (prim:fmsubDouble^ -1.0 1.0 -1.0)))
(check! "fmaddDouble# inf 0.0 1.0 is NaN" (nan? (prim:fmaddDouble^ +inf.0 0.0 1.0)))
(check! "fmaddDouble# 1e300 1e300 -inf is -inf"
        (same-double? -inf.0 (prim:fmaddDouble^ 1e300 1e300 -inf.0)))
(check! "fmaddDouble# 1.0 1.0 NaN is NaN" (nan? (prim:fmaddDouble^ 1.0 1.0 +nan.0)))
(check! "fmaddDouble# -2^-600 2^-600 0.0 is -0.0"
        (same-double? -0.0 (prim:fmaddDouble^ (- (expt 2.0 -600)) (expt 2.0 -600) 0.0)))
(check! "fmaddDouble# 2^-537 2^-537 2^-1074 is 2^-1073"
        (same-double? (expt 2.0 -1073)
                      (prim:fmaddDouble^ (expt 2.0 -537) (expt 2.0 -537) 5e-324)))

;; The binary32 rounding of fma. Where the exact sum is a double, one
;; flsingle of it is right.
(for-each
 (lambda (x)
   (for-each
    (lambda (y)
      (let ([z (flsingle 0.1)])
        (when (and (flfinite? x) (flfinite? y))
          (let* ([q (+ (* (exact x) (exact y)) (exact z))]
                 [d (inexact q)])
            (when (and (not (= q 0)) (= (exact d) q))
              (check! (format "fmaddFloat# ~a ~a ~a: one rounding" x y z)
                      (same-double? (flsingle d) (prim:fmaddFloat^ x y z))))))))
    (map flsingle (list 0.0 -1.0 0.1 (/ 1.0 3.0) 3.0 16777216.0 1e-20 -7.0))))
 (map flsingle (list 0.0 1.0 -0.1 (/ 1.0 3.0) 1e20 1e-10 5.0)))

(check! "fmaddFloat# overflow is inf"
        (same-double? +inf.0 (prim:fmaddFloat^ (flsingle 3e38) 10.0 0.0)))
(check! "fmaddFloat# -overflow is -inf"
        (same-double? -inf.0 (prim:fmaddFloat^ (flsingle -3e38) 10.0 0.0)))
(check! "fmaddFloat# 2^-150 is a tie: 0.0"
        (same-double? 0.0 (prim:fmaddFloat^ (expt 2.0 -75) (expt 2.0 -75) 0.0)))
(check! "fmaddFloat# -2^-150 is -0.0"
        (same-double? -0.0 (prim:fmaddFloat^ (- (expt 2.0 -75)) (expt 2.0 -75) 0.0)))
(check! "fmaddFloat# just above 2^-150 is 2^-149"
        (let ([a (expt 2.0 -75)] [b (* (expt 2.0 -75) (+ 1.0 (expt 2.0 -23)))])
          (same-double? (expt 2.0 -149) (prim:fmaddFloat^ a b 0.0))))
(check! "fmaddFloat# 3*2^-150 is a tie: 2^-148"
        (same-double? (expt 2.0 -148)
                      (prim:fmaddFloat^ (* 3.0 (expt 2.0 -75)) (expt 2.0 -75) 0.0)))

;; The RTS entries. rint: |x| <= 0.5 gives +0.0, ties go to even.
(for-each
 (lambda (x)
   (check! (format "rintDouble ~a is 0.0" x) (same-double? 0.0 (rts:rintDouble x))))
 (list 0.0 -0.0 -0.3 0.5 -0.5 0.49999999999999994))
(for-each
 (lambda (x+want)
   (check! (format "rintDouble ~a" (car x+want))
           (same-double? (cdr x+want) (rts:rintDouble (car x+want)))))
 '((2.5 . 2.0) (-2.5 . -2.0) (3.5 . 4.0) (-0.7 . -1.0) (0.7 . 1.0)
   (4503599627370495.5 . 4503599627370496.0) (1e300 . 1e300) (-inf.0 . -inf.0)))
(check! "rintDouble NaN" (nan? (rts:rintDouble +nan.0)))
(check! "rintFloat 2.5 is 2.0" (same-double? 2.0 (rts:rintFloat 2.5)))
(check! "rintFloat -0.5 is 0.0" (same-double? 0.0 (rts:rintFloat -0.5)))

;; encode: GHC's values. minBound gives a positive result, as GHC's
;; compiled C does (Note [Undefined float primops]).
(check! "__int_encodeDouble minBound 0 is +2^63"
        (same-double? 9223372036854775808.0 (rts:__int_encodeDouble int-min 0)))
(check! "__int_encodeDouble minBound -1 is +2^62"
        (same-double? 4611686018427387904.0 (rts:__int_encodeDouble int-min -1)))
(check! "__int_encodeDouble 0 5 is 0.0" (same-double? 0.0 (rts:__int_encodeDouble 0 5)))
(check! "__int_encodeDouble 1 maxBound is inf"
        (same-double? +inf.0 (rts:__int_encodeDouble 1 int-max)))
(check! "__int_encodeDouble 1 minBound is 0.0"
        (same-double? 0.0 (rts:__int_encodeDouble 1 int-min)))
(check! "__int_encodeDouble -1 minBound is -0.0"
        (same-double? -0.0 (rts:__int_encodeDouble -1 int-min)))
(check! "__int_encodeDouble 3 -1076 is 5e-324"
        (same-double? 5e-324 (rts:__int_encodeDouble 3 -1076)))
(check! "__int_encodeDouble -3 -1076 is -5e-324"
        (same-double? -5e-324 (rts:__int_encodeDouble -3 -1076)))
(check! "__int_encodeDouble 2^53+1 0 is 2^53"
        (same-double? 9007199254740992.0 (rts:__int_encodeDouble (+ (expt 2 53) 1) 0)))
(check! "__word_encodeDouble maxBound 0 is 2^64"
        (same-double? 18446744073709551616.0 (rts:__word_encodeDouble word-max 0)))
(check! "__word_encodeDouble maxBound -1100 is 2^-1036"
        (same-double? (expt 2.0 -1036) (rts:__word_encodeDouble word-max -1100)))
(check! "__word_encodeDouble 1 1024 is inf"
        (same-double? +inf.0 (rts:__word_encodeDouble 1 1024)))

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
    prim:reallyUnsafePtrEquality^
    prim:indexWord8ArrayAsWord^ prim:writeWord8ArrayAsWord^
    prim:popCnt^ prim:clz^ prim:ctz^))

(for-each
 (lambda (n)
   (for-each
    (lambda (sym)
      (check! (format "inline ~a: ~a" n sym) (inlined? sym n)))
    hot-set)
   (printf "inline ~a: calls: ~a\n" n
           (sort-symbols (filter (lambda (s) (not (inlined? s n))) exports))))
 '(2 3))
