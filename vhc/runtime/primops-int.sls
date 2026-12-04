;;; The integer primops: Int#, Word#, Char#, Int64#, Word64#, the
;;; narrowings, the carry and double-word ops and the bit ops (spec
;;; §8.3, docs/runtime.md). One procedure per primop,
;;; named by Note [Primop names] in (vhc backend names): +# is prim:+^.
;;;
;;; Representations (arguments are never checked):
;;;   Int#, Int64#     an exact integer in [-2^63, 2^63)
;;;   Word#, Word64#   an exact integer in [0, 2^64)
;;;   Char#            a fixnum, the code point (but see chr#)
;;; Comparisons give the fixnum 0 or 1. An unboxed tuple result is
;;; (values ...): quotRem gives two values, timesInt2# three.
;;; The procedures have no comment each: the names are GHC's, and
;;; primops.txt says what they do.
;;;
;;; Most bodies are small and use only Chez primitives and constants,
;;; so Chez inlines them into the caller (rt-primops.ss checks a hot
;;; set). Keep them so: a call to a helper here stops the inlining.
;;; That is why the wrap is written out in each procedure. Int64#,
;;; Word64# and Char# ops that are the same as an Int# or Word# op
;;; are aliases: those inline too.
;;;
;;; The carry and double-word ops, pdep, pext, byteSwap32# and the
;;; 64-bit byteSwap stay calls: they are too big. The carry ops have a
;;; fixnum fast path, which is cheaper than an inlined body with
;;; bignum masks. pdep, pext and byteSwap# call a helper, which would
;;; stop the inlining, but they are calls anyway.
;;;
;;; Breaks of STYLE.md: the names are not kebab-case and have `:` and
;;; `^` (Note [Primop names] in (vhc backend names)). The shift guards
;;; use fx ops: the count is tested to be a fixnum first, and these
;;; are hot. The bit ops use fx ops on a value masked to 8, 16 or 32
;;; bits, so it is a fixnum; some (fxpopcount32, fxreverse-bit-field)
;;; have no generic twin. The pdep/pext loops count with fx ops: the
;;; counter is below 64. The word ops test fixnum? before fx>=.
;;;
;;; The source is the same in both variants: it uses nothing from
;;; prims.
(library (vhc runtime primops-int)
  (export
    ;; Int#
    prim:+^ prim:-^ prim:*^ prim:quotInt^ prim:remInt^ prim:quotRemInt^
    prim:andI^ prim:orI^ prim:xorI^ prim:notI^ prim:negateInt^
    prim:>^ prim:>=^ prim:==^ prim:/=^ prim:<^ prim:<=^
    prim:chr^ prim:int2Word^
    prim:uncheckedIShiftL^ prim:uncheckedIShiftRA^ prim:uncheckedIShiftRL^
    ;; Word#
    prim:plusWord^ prim:minusWord^ prim:timesWord^
    prim:quotWord^ prim:remWord^ prim:quotRemWord^
    prim:and^ prim:or^ prim:xor^ prim:not^
    prim:uncheckedShiftL^ prim:uncheckedShiftRL^ prim:word2Int^
    prim:gtWord^ prim:geWord^ prim:eqWord^ prim:neWord^ prim:ltWord^ prim:leWord^
    ;; Char#
    prim:ord^
    prim:gtChar^ prim:geChar^ prim:eqChar^ prim:neChar^ prim:ltChar^ prim:leChar^
    ;; Narrowings
    prim:narrow8Int^ prim:narrow16Int^ prim:narrow32Int^
    prim:narrow8Word^ prim:narrow16Word^ prim:narrow32Word^
    ;; Int64#
    prim:int64ToInt^ prim:intToInt64^ prim:negateInt64^
    prim:plusInt64^ prim:subInt64^ prim:timesInt64^ prim:quotInt64^ prim:remInt64^
    prim:uncheckedIShiftL64^ prim:uncheckedIShiftRA64^ prim:uncheckedIShiftRL64^
    prim:int64ToWord64^
    prim:eqInt64^ prim:geInt64^ prim:gtInt64^ prim:leInt64^ prim:ltInt64^ prim:neInt64^
    ;; Word64#
    prim:word64ToWord^ prim:wordToWord64^
    prim:plusWord64^ prim:subWord64^ prim:timesWord64^ prim:quotWord64^ prim:remWord64^
    prim:and64^ prim:or64^ prim:xor64^ prim:not64^
    prim:uncheckedShiftL64^ prim:uncheckedShiftRL64^ prim:word64ToInt64^
    prim:eqWord64^ prim:geWord64^ prim:gtWord64^ prim:leWord64^ prim:ltWord64^
    prim:neWord64^
    ;; Int# carry
    prim:addIntC^ prim:subIntC^ prim:timesInt2^ prim:mulIntMayOflo^
    ;; Word# carry and double-word
    prim:addWordC^ prim:subWordC^ prim:plusWord2^ prim:timesWord2^ prim:quotRemWord2^
    ;; Bit ops
    prim:popCnt8^ prim:popCnt16^ prim:popCnt32^ prim:popCnt64^ prim:popCnt^
    prim:clz8^ prim:clz16^ prim:clz32^ prim:clz64^ prim:clz^
    prim:ctz8^ prim:ctz16^ prim:ctz32^ prim:ctz64^ prim:ctz^
    prim:byteSwap16^ prim:byteSwap32^ prim:byteSwap64^ prim:byteSwap^
    prim:bitReverse8^ prim:bitReverse16^ prim:bitReverse32^ prim:bitReverse64^
    prim:bitReverse^
    prim:pdep8^ prim:pdep16^ prim:pdep32^ prim:pdep64^ prim:pdep^
    prim:pext8^ prim:pext16^ prim:pext32^ prim:pext64^ prim:pext^)
  (import (chezscheme)
          (vhc runtime exception))

  #| Note [Undefined primops]

  GHC leaves some cases undefined. Native GHC traps or masks there.
  We pick one answer and keep it (docs/runtime.md has the table):

  - quot or rem by 0: raise divZero (raise-div-zero). GHC's idiv
    traps with SIGFPE.
  - minBound quot -1 wraps to minBound, rem gives 0. idiv traps.
  - a shift by a count < 0 or >= 64 gives 0, for L, RL and RA alike.
    That is GHC's constant folding (Note [Guarding against silly
    shifts]); the x86 code masks the count. The guard is needed
    anyway: ash with a huge count would allocate without limit.
  - chr# of a bad code point gives that number back. After that the
    Char# comparisons are signed (GHC compares unsigned), and the
    value may not be a fixnum (an Int# above 2^60). Later uses of
    such a Char# are undefined.
  - quotRemWord2# hi lo d: GHC wants hi < d, and x86 div traps
    otherwise. By 0 raises divZero, as above. hi >= d wraps the
    quotient to its low 64 bits; the remainder is exact.
  - byteSwap16/32# and bitReverse8/16/32#: GHC leaves the bits
    above N undefined, and the NCG does leave garbage there for
    bitReverse16#. We give 0 there.

  The oracle test (rt-primops-oracle.ss) never runs these cases,
  except the narrow swap and reverse: it runs inputs with garbage
  above N and narrows GHC's result. rt-primops.ss checks our answers.
  |#

  #| Note [Wrapping]

  An Int# result r is wrapped to 64 bits with

    (if (fixnum? r) r (- (logand (+ r 2^63) 2^64-1) 2^63))

  A fixnum (61 bits) is always in range, so the fast path is one
  test. fx+/wraparound is no use here: it wraps at 61 bits. A Word#
  result is in range when it is a fixnum >= 0, else (logand r
  2^64-1). and, or, xor and not of values in range stay in range.
  |#

  (define two63 9223372036854775808)       ; 2^63
  (define two64 18446744073709551616)      ; 2^64
  (define int-min -9223372036854775808)    ; -2^63
  (define int-max 9223372036854775807)     ; 2^63 - 1
  (define word-mask 18446744073709551615)  ; 2^64 - 1

  ;;; Int#

  (define (prim:+^ a b)
    (let ([r (+ a b)])
      (if (fixnum? r) r (- (logand (+ r two63) word-mask) two63))))

  (define (prim:-^ a b)
    (let ([r (- a b)])
      (if (fixnum? r) r (- (logand (+ r two63) word-mask) two63))))

  (define (prim:*^ a b)
    (let ([r (* a b)])
      (if (fixnum? r) r (- (logand (+ r two63) word-mask) two63))))

  ;; See Note [Undefined primops]: by 0 raises, minBound by -1 wraps.
  (define (prim:quotInt^ a b)
    (if (= b 0)
        (raise-div-zero)
        (let ([r (quotient a b)])
          (if (fixnum? r) r (- (logand (+ r two63) word-mask) two63)))))

  (define (prim:remInt^ a b)
    (if (= b 0) (raise-div-zero) (remainder a b)))

  ;; Two values: the quotient and the remainder.
  (define (prim:quotRemInt^ a b)
    (if (= b 0)
        (raise-div-zero)
        (let ([q (quotient a b)])
          (values (if (fixnum? q) q (- (logand (+ q two63) word-mask) two63))
                  (remainder a b)))))

  (define (prim:andI^ a b) (logand a b))
  (define (prim:orI^ a b) (logior a b))
  (define (prim:xorI^ a b) (logxor a b))
  (define (prim:notI^ a) (lognot a))

  (define (prim:negateInt^ a)
    (let ([r (- a)])
      (if (fixnum? r) r (- (logand (+ r two63) word-mask) two63))))

  (define (prim:>^ a b) (if (> a b) 1 0))
  (define (prim:>=^ a b) (if (>= a b) 1 0))
  (define (prim:==^ a b) (if (= a b) 1 0))
  (define (prim:/=^ a b) (if (= a b) 0 1))
  (define (prim:<^ a b) (if (< a b) 1 0))
  (define (prim:<=^ a b) (if (<= a b) 1 0))

  ;; Char# is the code point, so chr# and ord# are the identity. A
  ;; bad code point is undefined (Note [Undefined primops]).
  (define (prim:chr^ a) a)

  (define (prim:int2Word^ a) (if (< a 0) (+ a two64) a))

  ;; Shifts: see Note [Undefined primops] for counts out of [0, 64).
  (define (prim:uncheckedIShiftL^ a n)
    (if (and (fixnum? n) (fx<= 0 n 63))
        (let ([r (ash a n)])
          (if (fixnum? r) r (- (logand (+ r two63) word-mask) two63)))
        0))

  (define (prim:uncheckedIShiftRA^ a n)
    (if (and (fixnum? n) (fx<= 0 n 63)) (ash a (fx- n)) 0))

  ;; Shifts the 64 bits as a word, then reads them back as an Int#
  ;; (only a shift by 0 can give a value above int-max).
  (define (prim:uncheckedIShiftRL^ a n)
    (if (and (fixnum? n) (fx<= 0 n 63))
        (let ([r (ash (logand a word-mask) (fx- n))])
          (if (> r int-max) (- r two64) r))
        0))

  ;;; Word#

  (define (prim:plusWord^ a b)
    (let ([r (+ a b)])
      (if (and (fixnum? r) (fx>= r 0)) r (logand r word-mask))))

  (define (prim:minusWord^ a b)
    (let ([r (- a b)])
      (if (and (fixnum? r) (fx>= r 0)) r (logand r word-mask))))

  (define (prim:timesWord^ a b)
    (let ([r (* a b)])
      (if (and (fixnum? r) (fx>= r 0)) r (logand r word-mask))))

  (define (prim:quotWord^ a b)
    (if (= b 0) (raise-div-zero) (quotient a b)))

  (define (prim:remWord^ a b)
    (if (= b 0) (raise-div-zero) (remainder a b)))

  ;; Two values: the quotient and the remainder.
  (define (prim:quotRemWord^ a b)
    (if (= b 0) (raise-div-zero) (values (quotient a b) (remainder a b))))

  (define (prim:and^ a b) (logand a b))
  (define (prim:or^ a b) (logior a b))
  (define (prim:xor^ a b) (logxor a b))
  (define (prim:not^ a) (- word-mask a))

  (define (prim:uncheckedShiftL^ a n)
    (if (and (fixnum? n) (fx<= 0 n 63)) (logand (ash a n) word-mask) 0))

  (define (prim:uncheckedShiftRL^ a n)
    (if (and (fixnum? n) (fx<= 0 n 63)) (ash a (fx- n)) 0))

  (define (prim:word2Int^ a) (if (> a int-max) (- a two64) a))

  (define (prim:gtWord^ a b) (if (> a b) 1 0))
  (define (prim:geWord^ a b) (if (>= a b) 1 0))
  (define (prim:eqWord^ a b) (if (= a b) 1 0))
  (define (prim:neWord^ a b) (if (= a b) 0 1))
  (define (prim:ltWord^ a b) (if (< a b) 1 0))
  (define (prim:leWord^ a b) (if (<= a b) 1 0))

  ;;; Char#

  ;; The identity, like chr#.
  (define (prim:ord^ a) a)

  ;; Code points compare like Int#.
  (define prim:gtChar^ prim:>^)
  (define prim:geChar^ prim:>=^)
  (define prim:eqChar^ prim:==^)
  (define prim:neChar^ prim:/=^)
  (define prim:ltChar^ prim:<^)
  (define prim:leChar^ prim:<=^)

  ;;; Narrowings
  ;;; The low N bits, sign-extended for Int#. The argument can be a
  ;;; bignum, so these use generic logand.

  (define (prim:narrow8Int^ a)
    (let ([r (logand a 255)]) (if (>= r 128) (- r 256) r)))

  (define (prim:narrow16Int^ a)
    (let ([r (logand a 65535)]) (if (>= r 32768) (- r 65536) r)))

  (define (prim:narrow32Int^ a)
    (let ([r (logand a 4294967295)]) (if (>= r 2147483648) (- r 4294967296) r)))

  (define (prim:narrow8Word^ a) (logand a 255))
  (define (prim:narrow16Word^ a) (logand a 65535))
  (define (prim:narrow32Word^ a) (logand a 4294967295))

  ;;; Int64#
  ;;; The same values as Int#, so the same procedures.

  (define (prim:int64ToInt^ a) a)
  (define (prim:intToInt64^ a) a)
  (define prim:negateInt64^ prim:negateInt^)
  (define prim:plusInt64^ prim:+^)
  (define prim:subInt64^ prim:-^)
  (define prim:timesInt64^ prim:*^)
  (define prim:quotInt64^ prim:quotInt^)
  (define prim:remInt64^ prim:remInt^)
  (define prim:uncheckedIShiftL64^ prim:uncheckedIShiftL^)
  (define prim:uncheckedIShiftRA64^ prim:uncheckedIShiftRA^)
  (define prim:uncheckedIShiftRL64^ prim:uncheckedIShiftRL^)
  (define prim:int64ToWord64^ prim:int2Word^)
  (define prim:eqInt64^ prim:==^)
  (define prim:geInt64^ prim:>=^)
  (define prim:gtInt64^ prim:>^)
  (define prim:leInt64^ prim:<=^)
  (define prim:ltInt64^ prim:<^)
  (define prim:neInt64^ prim:/=^)

  ;;; Word64#
  ;;; The same values as Word#, so the same procedures.

  (define (prim:word64ToWord^ a) a)
  (define (prim:wordToWord64^ a) a)
  (define prim:plusWord64^ prim:plusWord^)
  (define prim:subWord64^ prim:minusWord^)
  (define prim:timesWord64^ prim:timesWord^)
  (define prim:quotWord64^ prim:quotWord^)
  (define prim:remWord64^ prim:remWord^)
  (define prim:and64^ prim:and^)
  (define prim:or64^ prim:or^)
  (define prim:xor64^ prim:xor^)
  (define prim:not64^ prim:not^)
  (define prim:uncheckedShiftL64^ prim:uncheckedShiftL^)
  (define prim:uncheckedShiftRL64^ prim:uncheckedShiftRL^)
  (define prim:word64ToInt64^ prim:word2Int^)
  (define prim:eqWord64^ prim:eqWord^)
  (define prim:geWord64^ prim:geWord^)
  (define prim:gtWord64^ prim:gtWord^)
  (define prim:leWord64^ prim:leWord^)
  (define prim:ltWord64^ prim:ltWord^)
  (define prim:neWord64^ prim:neWord^)

  ;;; Int# carry
  ;;; Result orders are GHC's. Carries are exactly 0 or 1.

  ;; (values sum carry): carry is 1 when the sum overflows.
  (define (prim:addIntC^ a b)
    (let ([r (+ a b)])
      (if (fixnum? r)
          (values r 0)
          (let ([s (+ r two63)])
            (values (- (logand s word-mask) two63) (fxlogand (ash s -64) 1))))))

  (define (prim:subIntC^ a b)
    (let ([r (- a b)])
      (if (fixnum? r)
          (values r 0)
          (let ([s (+ r two63)])
            (values (- (logand s word-mask) two63) (fxlogand (ash s -64) 1))))))

  ;; (values needed hi lo) of the 128-bit product. needed is 1 when
  ;; the product does not fit in an Int#. hi is the high 64 bits
  ;; (signed), lo the low 64 bits read as signed too.
  (define (prim:timesInt2^ a b)
    (let ([r (* a b)])
      (if (fixnum? r)
          (values 0 (if (fx< r 0) -1 0) r)
          (values (if (and (<= int-min r) (<= r int-max)) 0 1)
                  (ash r -64)
                  (- (logand (+ r two63) word-mask) two63)))))

  ;; 0 when the product fits. Else the value x86-64 GHC gives
  ;; (imulMayOflo): (lo >> 63) - hi, lo and hi as in timesInt2#.
  (define (prim:mulIntMayOflo^ a b)
    (let ([r (* a b)])
      (if (or (fixnum? r) (and (<= int-min r) (<= r int-max)))
          0
          (- (if (logbit? 63 r) -1 0) (ash r -64)))))

  ;;; Word# carry and double-word

  ;; (values low carry)
  (define (prim:addWordC^ a b)
    (let ([r (+ a b)])
      (if (fixnum? r) (values r 0) (values (logand r word-mask) (ash r -64)))))

  ;; (values low borrow)
  (define (prim:subWordC^ a b)
    (let ([r (- a b)])
      (if (and (fixnum? r) (fx>= r 0))
          (values r 0)
          (values (logand r word-mask) (fx- (ash r -64))))))

  ;; (values hi lo)
  (define (prim:plusWord2^ a b)
    (let ([r (+ a b)])
      (if (fixnum? r) (values 0 r) (values (ash r -64) (logand r word-mask)))))

  ;; (values hi lo)
  (define (prim:timesWord2^ a b)
    (let ([r (* a b)])
      (if (fixnum? r) (values 0 r) (values (ash r -64) (logand r word-mask)))))

  ;; (values q r) of the 128-bit hi:lo by d. See Note [Undefined
  ;; primops] for d = 0 and hi >= d.
  (define (prim:quotRemWord2^ hi lo d)
    (cond
      [(= d 0) (raise-div-zero)]
      [(= hi 0) (values (quotient lo d) (remainder lo d))]
      [else
       (let-values ([(q r) (div-and-mod (+ (ash hi 64) lo) d)])
         (values (logand q word-mask) r))]))

  ;;; Bit ops
  ;;; The N-bit ops read only the low N bits of their Word#. The 64
  ;;; forms are the same as the plain ones.

  (define (prim:popCnt8^ w) (fxpopcount32 (logand w 255)))
  (define (prim:popCnt16^ w) (fxpopcount32 (logand w 65535)))
  (define (prim:popCnt32^ w) (fxpopcount32 (logand w 4294967295)))
  (define (prim:popCnt^ w) (if (fixnum? w) (fxpopcount w) (bitwise-bit-count w)))

  (define (prim:clz8^ w) (fx- 8 (fxlength (logand w 255))))
  (define (prim:clz16^ w) (fx- 16 (fxlength (logand w 65535))))
  (define (prim:clz32^ w) (fx- 32 (fxlength (logand w 4294967295))))
  (define (prim:clz^ w) (fx- 64 (bitwise-length w)))

  (define (prim:ctz8^ w)
    (let ([x (logand w 255)]) (if (fx= x 0) 8 (fxfirst-bit-set x))))
  (define (prim:ctz16^ w)
    (let ([x (logand w 65535)]) (if (fx= x 0) 16 (fxfirst-bit-set x))))
  (define (prim:ctz32^ w)
    (let ([x (logand w 4294967295)]) (if (fx= x 0) 32 (fxfirst-bit-set x))))
  (define (prim:ctz^ w) (if (= w 0) 64 (bitwise-first-bit-set w)))

  (define (prim:byteSwap16^ w)
    (let ([x (logand w 65535)])
      (fxior (fxsrl x 8) (fxsll (fxand x 255) 8))))

  (define (prim:byteSwap32^ w)
    (let ([x (logand w 4294967295)])
      (fxior (fxsll (fxand x 255) 24)
             (fxsll (fxand (fxsrl x 8) 255) 16)
             (fxsll (fxand (fxsrl x 16) 255) 8)
             (fxsrl x 24))))

  ;; Swaps the two halves, and the bytes in each.
  (define (prim:byteSwap^ w)
    (+ (ash (prim:byteSwap32^ w) 32) (prim:byteSwap32^ (ash w -32))))

  (define (prim:bitReverse8^ w) (fxreverse-bit-field (logand w 255) 0 8))
  (define (prim:bitReverse16^ w) (fxreverse-bit-field (logand w 65535) 0 16))
  (define (prim:bitReverse32^ w) (fxreverse-bit-field (logand w 4294967295) 0 32))
  (define (prim:bitReverse^ w) (bitwise-reverse-bit-field w 0 64))

  ;; The low bits of src go, in order, to the set bits of mask below
  ;; bit n.
  (define (pdep src mask n)
    (let loop ([i 0] [k 0] [r 0])
      (cond
        [(fx= i n) r]
        [(bitwise-bit-set? mask i)
         (loop (fx+ i 1) (fx+ k 1) (if (bitwise-bit-set? src k) (logior r (ash 1 i)) r))]
        [else (loop (fx+ i 1) k r)])))

  ;; The bits of src at the set bits of mask below bit n, packed into
  ;; the low bits.
  (define (pext src mask n)
    (let loop ([i 0] [k 0] [r 0])
      (cond
        [(fx= i n) r]
        [(bitwise-bit-set? mask i)
         (loop (fx+ i 1) (fx+ k 1) (if (bitwise-bit-set? src i) (logior r (ash 1 k)) r))]
        [else (loop (fx+ i 1) k r)])))

  (define (prim:pdep8^ src mask) (pdep src mask 8))
  (define (prim:pdep16^ src mask) (pdep src mask 16))
  (define (prim:pdep32^ src mask) (pdep src mask 32))
  (define (prim:pdep^ src mask) (pdep src mask 64))

  (define (prim:pext8^ src mask) (pext src mask 8))
  (define (prim:pext16^ src mask) (pext src mask 16))
  (define (prim:pext32^ src mask) (pext src mask 32))
  (define (prim:pext^ src mask) (pext src mask 64))

  (define prim:popCnt64^ prim:popCnt^)
  (define prim:clz64^ prim:clz^)
  (define prim:ctz64^ prim:ctz^)
  (define prim:byteSwap64^ prim:byteSwap^)
  (define prim:bitReverse64^ prim:bitReverse^)
  (define prim:pdep64^ prim:pdep^)
  (define prim:pext64^ prim:pext^))
