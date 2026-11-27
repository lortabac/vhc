;;; The narrow integer primops: Int8#, Int16#, Int32#, Word8#, Word16#
;;; and Word32# (spec §8.3, docs/runtime.md). One procedure per
;;; primop, named by Note [Primop names] in (vhc backend names):
;;; plusInt8# is prim:plusInt8^.
;;;
;;; Representations (arguments are never checked):
;;;   IntN#    a fixnum in [-2^(N-1), 2^(N-1))
;;;   WordN#   a fixnum in [0, 2^N)
;;; See Note [Narrow values]. Comparisons give the fixnum 0 or 1.
;;; quotRem gives two values.
;;;
;;; Most bodies are small and use only Chez primitives and constants,
;;; so Chez inlines them into the caller (rt-primops.ss checks a hot
;;; set). Keep them so: a call to a helper here stops the inlining.
;;; That is why the sign extension is written out in each procedure.
;;;
;;; Breaks of STYLE.md:
;;; - the procedures have no comment each, and the one-liners have no
;;;   blank line between them: the names are GHC's, and primops.txt
;;;   says what they do;
;;; - the names are not kebab-case and have `:` and `^` (Note [Primop
;;;   names] in (vhc backend names));
;;; - the arithmetic is fx, not generic: the values are fixnums, these
;;;   are hot, and fx*/wraparound and fxsll/wraparound are needed for
;;;   32 bits anyway. Only intToIntN# and wordToWordN# use generic
;;;   logand: their argument can be a bignum.
;;;
;;; The source is the same in both variants: it uses nothing from
;;; prims.
(library (vhc runtime primops-narrow)
  (export
    ;; Int8#
    prim:int8ToInt^ prim:intToInt8^ prim:negateInt8^ prim:plusInt8^ prim:subInt8^
    prim:timesInt8^ prim:quotInt8^ prim:remInt8^ prim:quotRemInt8^
    prim:uncheckedShiftLInt8^ prim:uncheckedShiftRAInt8^ prim:uncheckedShiftRLInt8^
    prim:int8ToWord8^ prim:eqInt8^ prim:geInt8^ prim:gtInt8^ prim:leInt8^
    prim:ltInt8^ prim:neInt8^
    ;; Word8#
    prim:word8ToWord^ prim:wordToWord8^ prim:plusWord8^ prim:subWord8^
    prim:timesWord8^ prim:quotWord8^ prim:remWord8^ prim:quotRemWord8^
    prim:andWord8^ prim:orWord8^ prim:xorWord8^ prim:notWord8^
    prim:uncheckedShiftLWord8^ prim:uncheckedShiftRLWord8^ prim:word8ToInt8^
    prim:eqWord8^ prim:geWord8^ prim:gtWord8^ prim:leWord8^ prim:ltWord8^
    prim:neWord8^
    ;; Int16#
    prim:int16ToInt^ prim:intToInt16^ prim:negateInt16^ prim:plusInt16^
    prim:subInt16^ prim:timesInt16^ prim:quotInt16^ prim:remInt16^
    prim:quotRemInt16^ prim:uncheckedShiftLInt16^ prim:uncheckedShiftRAInt16^
    prim:uncheckedShiftRLInt16^ prim:int16ToWord16^ prim:eqInt16^ prim:geInt16^
    prim:gtInt16^ prim:leInt16^ prim:ltInt16^ prim:neInt16^
    ;; Word16#
    prim:word16ToWord^ prim:wordToWord16^ prim:plusWord16^ prim:subWord16^
    prim:timesWord16^ prim:quotWord16^ prim:remWord16^ prim:quotRemWord16^
    prim:andWord16^ prim:orWord16^ prim:xorWord16^ prim:notWord16^
    prim:uncheckedShiftLWord16^ prim:uncheckedShiftRLWord16^ prim:word16ToInt16^
    prim:eqWord16^ prim:geWord16^ prim:gtWord16^ prim:leWord16^ prim:ltWord16^
    prim:neWord16^
    ;; Int32#
    prim:int32ToInt^ prim:intToInt32^ prim:negateInt32^ prim:plusInt32^
    prim:subInt32^ prim:timesInt32^ prim:quotInt32^ prim:remInt32^
    prim:quotRemInt32^ prim:uncheckedShiftLInt32^ prim:uncheckedShiftRAInt32^
    prim:uncheckedShiftRLInt32^ prim:int32ToWord32^ prim:eqInt32^ prim:geInt32^
    prim:gtInt32^ prim:leInt32^ prim:ltInt32^ prim:neInt32^
    ;; Word32#
    prim:word32ToWord^ prim:wordToWord32^ prim:plusWord32^ prim:subWord32^
    prim:timesWord32^ prim:quotWord32^ prim:remWord32^ prim:quotRemWord32^
    prim:andWord32^ prim:orWord32^ prim:xorWord32^ prim:notWord32^
    prim:uncheckedShiftLWord32^ prim:uncheckedShiftRLWord32^ prim:word32ToInt32^
    prim:eqWord32^ prim:geWord32^ prim:gtWord32^ prim:leWord32^ prim:ltWord32^
    prim:neWord32^)
  (import (chezscheme)
          (vhc runtime exception))

  #| Note [Narrow values]

  An IntN# is always sign-extended and a WordN# zero-extended, so
  each value has one form and eqv? works on it. Every result is made
  so. For IntN# the low N bits are taken, then 2^N is subtracted when
  they are >= 2^(N-1):

    (let ([r (fxlogand x 2^N-1)]) (if (fx>= r 2^(N-1)) (fx- r 2^N) r))

  Don't use the shorter (x + 2^(N-1)) & mask - 2^(N-1): x can be any
  fixnum after fx*/wraparound, and the fx+ can then overflow.

  fx+ and fx- never overflow on these values. fx* can for 32 bits
  (the product can be 2^62), so timesInt32# and timesWord32# use
  fx*/wraparound: only the low 32 bits are needed and those are
  right. Same for fxsll/wraparound in the 32-bit left shifts.
  |#

  #| Note [Undefined narrow primops]

  The same answers as the Int# ops (Note [Undefined primops] in
  primops-int.sls), at width N:

  - quot or rem by 0 raises divZero (raise-div-zero).
  - minBound quot -1 wraps to minBound, rem gives 0.
  - a shift by a count < 0 or >= N gives 0, for L, RL and RA alike.
    That is GHC's constant folding (Note [Guarding against silly
    shifts]), which uses the width of the type.

  The oracle test never runs these cases; rt-primops.ss checks our
  answers.
  |#

  ;;; Int8#

  (define (prim:int8ToInt^ a) a)

  ;; The Int# can be a bignum: generic logand.
  (define (prim:intToInt8^ a)
    (let ([r (logand a 255)]) (if (fx>= r 128) (fx- r 256) r)))

  (define (prim:negateInt8^ a)
    (let ([r (fxlogand (fx- a) 255)]) (if (fx>= r 128) (fx- r 256) r)))

  (define (prim:plusInt8^ a b)
    (let ([r (fxlogand (fx+ a b) 255)]) (if (fx>= r 128) (fx- r 256) r)))

  (define (prim:subInt8^ a b)
    (let ([r (fxlogand (fx- a b) 255)]) (if (fx>= r 128) (fx- r 256) r)))

  (define (prim:timesInt8^ a b)
    (let ([r (fxlogand (fx* a b) 255)]) (if (fx>= r 128) (fx- r 256) r)))

  ;; minBound quot -1 is 128, which wraps to minBound.
  (define (prim:quotInt8^ a b)
    (if (fx= b 0)
        (raise-div-zero)
        (let ([r (fxlogand (fxquotient a b) 255)])
          (if (fx>= r 128) (fx- r 256) r))))

  (define (prim:remInt8^ a b)
    (if (fx= b 0) (raise-div-zero) (fxremainder a b)))

  (define (prim:quotRemInt8^ a b)
    (if (fx= b 0)
        (raise-div-zero)
        (let ([q (fxquotient a b)])
          (values (let ([r (fxlogand q 255)]) (if (fx>= r 128) (fx- r 256) r))
                  (fxremainder a b)))))

  (define (prim:uncheckedShiftLInt8^ a k)
    (if (and (fixnum? k) (fx<= 0 k 7))
        (let ([r (fxlogand (fxsll a k) 255)]) (if (fx>= r 128) (fx- r 256) r))
        0))

  (define (prim:uncheckedShiftRAInt8^ a k)
    (if (and (fixnum? k) (fx<= 0 k 7)) (fxsra a k) 0))

  ;; Shifts the 8 bits as a word, then reads them back.
  (define (prim:uncheckedShiftRLInt8^ a k)
    (if (and (fixnum? k) (fx<= 0 k 7))
        (let ([r (fxsrl (fxlogand a 255) k)])
          (if (fx>= r 128) (fx- r 256) r))
        0))

  (define (prim:int8ToWord8^ a) (fxlogand a 255))

  (define (prim:eqInt8^ a b) (if (fx= a b) 1 0))
  (define (prim:geInt8^ a b) (if (fx>= a b) 1 0))
  (define (prim:gtInt8^ a b) (if (fx> a b) 1 0))
  (define (prim:leInt8^ a b) (if (fx<= a b) 1 0))
  (define (prim:ltInt8^ a b) (if (fx< a b) 1 0))
  (define (prim:neInt8^ a b) (if (fx= a b) 0 1))

  ;;; Word8#

  (define (prim:word8ToWord^ a) a)

  ;; The Word# can be a bignum: generic logand.
  (define (prim:wordToWord8^ a) (logand a 255))

  (define (prim:plusWord8^ a b) (fxlogand (fx+ a b) 255))
  (define (prim:subWord8^ a b) (fxlogand (fx- a b) 255))
  (define (prim:timesWord8^ a b) (fxlogand (fx* a b) 255))

  (define (prim:quotWord8^ a b)
    (if (fx= b 0) (raise-div-zero) (fxquotient a b)))

  (define (prim:remWord8^ a b)
    (if (fx= b 0) (raise-div-zero) (fxremainder a b)))

  (define (prim:quotRemWord8^ a b)
    (if (fx= b 0)
        (raise-div-zero)
        (values (fxquotient a b) (fxremainder a b))))

  (define (prim:andWord8^ a b) (fxlogand a b))
  (define (prim:orWord8^ a b) (fxlogior a b))
  (define (prim:xorWord8^ a b) (fxlogxor a b))
  (define (prim:notWord8^ a) (fx- 255 a))

  (define (prim:uncheckedShiftLWord8^ a k)
    (if (and (fixnum? k) (fx<= 0 k 7)) (fxlogand (fxsll a k) 255) 0))

  (define (prim:uncheckedShiftRLWord8^ a k)
    (if (and (fixnum? k) (fx<= 0 k 7)) (fxsrl a k) 0))

  (define (prim:word8ToInt8^ a) (if (fx>= a 128) (fx- a 256) a))

  (define (prim:eqWord8^ a b) (if (fx= a b) 1 0))
  (define (prim:geWord8^ a b) (if (fx>= a b) 1 0))
  (define (prim:gtWord8^ a b) (if (fx> a b) 1 0))
  (define (prim:leWord8^ a b) (if (fx<= a b) 1 0))
  (define (prim:ltWord8^ a b) (if (fx< a b) 1 0))
  (define (prim:neWord8^ a b) (if (fx= a b) 0 1))

  ;;; Int16#

  (define (prim:int16ToInt^ a) a)

  ;; The Int# can be a bignum: generic logand.
  (define (prim:intToInt16^ a)
    (let ([r (logand a 65535)]) (if (fx>= r 32768) (fx- r 65536) r)))

  (define (prim:negateInt16^ a)
    (let ([r (fxlogand (fx- a) 65535)]) (if (fx>= r 32768) (fx- r 65536) r)))

  (define (prim:plusInt16^ a b)
    (let ([r (fxlogand (fx+ a b) 65535)]) (if (fx>= r 32768) (fx- r 65536) r)))

  (define (prim:subInt16^ a b)
    (let ([r (fxlogand (fx- a b) 65535)]) (if (fx>= r 32768) (fx- r 65536) r)))

  (define (prim:timesInt16^ a b)
    (let ([r (fxlogand (fx* a b) 65535)]) (if (fx>= r 32768) (fx- r 65536) r)))

  ;; minBound quot -1 is 32768, which wraps to minBound.
  (define (prim:quotInt16^ a b)
    (if (fx= b 0)
        (raise-div-zero)
        (let ([r (fxlogand (fxquotient a b) 65535)])
          (if (fx>= r 32768) (fx- r 65536) r))))

  (define (prim:remInt16^ a b)
    (if (fx= b 0) (raise-div-zero) (fxremainder a b)))

  (define (prim:quotRemInt16^ a b)
    (if (fx= b 0)
        (raise-div-zero)
        (let ([q (fxquotient a b)])
          (values (let ([r (fxlogand q 65535)])
                    (if (fx>= r 32768) (fx- r 65536) r))
                  (fxremainder a b)))))

  (define (prim:uncheckedShiftLInt16^ a k)
    (if (and (fixnum? k) (fx<= 0 k 15))
        (let ([r (fxlogand (fxsll a k) 65535)])
          (if (fx>= r 32768) (fx- r 65536) r))
        0))

  (define (prim:uncheckedShiftRAInt16^ a k)
    (if (and (fixnum? k) (fx<= 0 k 15)) (fxsra a k) 0))

  ;; Shifts the 16 bits as a word, then reads them back.
  (define (prim:uncheckedShiftRLInt16^ a k)
    (if (and (fixnum? k) (fx<= 0 k 15))
        (let ([r (fxsrl (fxlogand a 65535) k)])
          (if (fx>= r 32768) (fx- r 65536) r))
        0))

  (define (prim:int16ToWord16^ a) (fxlogand a 65535))

  (define (prim:eqInt16^ a b) (if (fx= a b) 1 0))
  (define (prim:geInt16^ a b) (if (fx>= a b) 1 0))
  (define (prim:gtInt16^ a b) (if (fx> a b) 1 0))
  (define (prim:leInt16^ a b) (if (fx<= a b) 1 0))
  (define (prim:ltInt16^ a b) (if (fx< a b) 1 0))
  (define (prim:neInt16^ a b) (if (fx= a b) 0 1))

  ;;; Word16#

  (define (prim:word16ToWord^ a) a)

  ;; The Word# can be a bignum: generic logand.
  (define (prim:wordToWord16^ a) (logand a 65535))

  (define (prim:plusWord16^ a b) (fxlogand (fx+ a b) 65535))
  (define (prim:subWord16^ a b) (fxlogand (fx- a b) 65535))
  (define (prim:timesWord16^ a b) (fxlogand (fx* a b) 65535))

  (define (prim:quotWord16^ a b)
    (if (fx= b 0) (raise-div-zero) (fxquotient a b)))

  (define (prim:remWord16^ a b)
    (if (fx= b 0) (raise-div-zero) (fxremainder a b)))

  (define (prim:quotRemWord16^ a b)
    (if (fx= b 0)
        (raise-div-zero)
        (values (fxquotient a b) (fxremainder a b))))

  (define (prim:andWord16^ a b) (fxlogand a b))
  (define (prim:orWord16^ a b) (fxlogior a b))
  (define (prim:xorWord16^ a b) (fxlogxor a b))
  (define (prim:notWord16^ a) (fx- 65535 a))

  (define (prim:uncheckedShiftLWord16^ a k)
    (if (and (fixnum? k) (fx<= 0 k 15)) (fxlogand (fxsll a k) 65535) 0))

  (define (prim:uncheckedShiftRLWord16^ a k)
    (if (and (fixnum? k) (fx<= 0 k 15)) (fxsrl a k) 0))

  (define (prim:word16ToInt16^ a) (if (fx>= a 32768) (fx- a 65536) a))

  (define (prim:eqWord16^ a b) (if (fx= a b) 1 0))
  (define (prim:geWord16^ a b) (if (fx>= a b) 1 0))
  (define (prim:gtWord16^ a b) (if (fx> a b) 1 0))
  (define (prim:leWord16^ a b) (if (fx<= a b) 1 0))
  (define (prim:ltWord16^ a b) (if (fx< a b) 1 0))
  (define (prim:neWord16^ a b) (if (fx= a b) 0 1))

  ;;; Int32#

  (define (prim:int32ToInt^ a) a)

  ;; The Int# can be a bignum: generic logand.
  (define (prim:intToInt32^ a)
    (let ([r (logand a 4294967295)]) (if (fx>= r 2147483648) (fx- r 4294967296) r)))

  (define (prim:negateInt32^ a)
    (let ([r (fxlogand (fx- a) 4294967295)])
      (if (fx>= r 2147483648) (fx- r 4294967296) r)))

  (define (prim:plusInt32^ a b)
    (let ([r (fxlogand (fx+ a b) 4294967295)])
      (if (fx>= r 2147483648) (fx- r 4294967296) r)))

  (define (prim:subInt32^ a b)
    (let ([r (fxlogand (fx- a b) 4294967295)])
      (if (fx>= r 2147483648) (fx- r 4294967296) r)))

  ;; The product can be 2^62, beyond a fixnum: the low bits are
  ;; enough.
  (define (prim:timesInt32^ a b)
    (let ([r (fxlogand (fx*/wraparound a b) 4294967295)])
      (if (fx>= r 2147483648) (fx- r 4294967296) r)))

  ;; minBound quot -1 is 2147483648, which wraps to minBound.
  (define (prim:quotInt32^ a b)
    (if (fx= b 0)
        (raise-div-zero)
        (let ([r (fxlogand (fxquotient a b) 4294967295)])
          (if (fx>= r 2147483648) (fx- r 4294967296) r))))

  (define (prim:remInt32^ a b)
    (if (fx= b 0) (raise-div-zero) (fxremainder a b)))

  (define (prim:quotRemInt32^ a b)
    (if (fx= b 0)
        (raise-div-zero)
        (let ([q (fxquotient a b)])
          (values (let ([r (fxlogand q 4294967295)])
                    (if (fx>= r 2147483648) (fx- r 4294967296) r))
                  (fxremainder a b)))))

  ;; A shift by up to 31 can go beyond a fixnum.
  (define (prim:uncheckedShiftLInt32^ a k)
    (if (and (fixnum? k) (fx<= 0 k 31))
        (let ([r (fxlogand (fxsll/wraparound a k) 4294967295)])
          (if (fx>= r 2147483648) (fx- r 4294967296) r))
        0))

  (define (prim:uncheckedShiftRAInt32^ a k)
    (if (and (fixnum? k) (fx<= 0 k 31)) (fxsra a k) 0))

  ;; Shifts the 32 bits as a word, then reads them back.
  (define (prim:uncheckedShiftRLInt32^ a k)
    (if (and (fixnum? k) (fx<= 0 k 31))
        (let ([r (fxsrl (fxlogand a 4294967295) k)])
          (if (fx>= r 2147483648) (fx- r 4294967296) r))
        0))

  (define (prim:int32ToWord32^ a) (fxlogand a 4294967295))

  (define (prim:eqInt32^ a b) (if (fx= a b) 1 0))
  (define (prim:geInt32^ a b) (if (fx>= a b) 1 0))
  (define (prim:gtInt32^ a b) (if (fx> a b) 1 0))
  (define (prim:leInt32^ a b) (if (fx<= a b) 1 0))
  (define (prim:ltInt32^ a b) (if (fx< a b) 1 0))
  (define (prim:neInt32^ a b) (if (fx= a b) 0 1))

  ;;; Word32#

  (define (prim:word32ToWord^ a) a)

  ;; The Word# can be a bignum: generic logand.
  (define (prim:wordToWord32^ a) (logand a 4294967295))

  (define (prim:plusWord32^ a b) (fxlogand (fx+ a b) 4294967295))
  (define (prim:subWord32^ a b) (fxlogand (fx- a b) 4294967295))

  ;; The product can be near 2^64: the low bits are enough.
  (define (prim:timesWord32^ a b) (fxlogand (fx*/wraparound a b) 4294967295))

  (define (prim:quotWord32^ a b)
    (if (fx= b 0) (raise-div-zero) (fxquotient a b)))

  (define (prim:remWord32^ a b)
    (if (fx= b 0) (raise-div-zero) (fxremainder a b)))

  (define (prim:quotRemWord32^ a b)
    (if (fx= b 0)
        (raise-div-zero)
        (values (fxquotient a b) (fxremainder a b))))

  (define (prim:andWord32^ a b) (fxlogand a b))
  (define (prim:orWord32^ a b) (fxlogior a b))
  (define (prim:xorWord32^ a b) (fxlogxor a b))
  (define (prim:notWord32^ a) (fx- 4294967295 a))

  (define (prim:uncheckedShiftLWord32^ a k)
    (if (and (fixnum? k) (fx<= 0 k 31)) (fxlogand (fxsll/wraparound a k) 4294967295) 0))

  (define (prim:uncheckedShiftRLWord32^ a k)
    (if (and (fixnum? k) (fx<= 0 k 31)) (fxsrl a k) 0))

  (define (prim:word32ToInt32^ a) (if (fx>= a 2147483648) (fx- a 4294967296) a))

  (define (prim:eqWord32^ a b) (if (fx= a b) 1 0))
  (define (prim:geWord32^ a b) (if (fx>= a b) 1 0))
  (define (prim:gtWord32^ a b) (if (fx> a b) 1 0))
  (define (prim:leWord32^ a b) (if (fx<= a b) 1 0))
  (define (prim:ltWord32^ a b) (if (fx< a b) 1 0))
  (define (prim:neWord32^ a b) (if (fx= a b) 0 1)))
