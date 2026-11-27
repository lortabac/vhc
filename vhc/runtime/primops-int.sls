;;; The integer primops: Int#, Word#, Char#, Int64#, Word64# and the
;;; narrowings (spec §8.3, docs/runtime.md). One procedure per primop,
;;; named by Note [Primop names] in (vhc backend names): +# is prim:+^.
;;;
;;; Representations (arguments are never checked):
;;;   Int#, Int64#     an exact integer in [-2^63, 2^63)
;;;   Word#, Word64#   an exact integer in [0, 2^64)
;;;   Char#            a fixnum, the code point (but see chr#)
;;; Comparisons give the fixnum 0 or 1. quotRem gives two values.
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
;;; Breaks of STYLE.md: the names are not kebab-case and have `:` and
;;; `^` (Note [Primop names] in (vhc backend names)). The shift guards
;;; use fx ops: the count is tested to be a fixnum first, and these
;;; are hot.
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
    prim:neWord64^)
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

  The oracle test (rt-primops-oracle.ss) never runs these cases;
  rt-primops.ss checks our answers.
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
  (define prim:neWord64^ prim:neWord^))
