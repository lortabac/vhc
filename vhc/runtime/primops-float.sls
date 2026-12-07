;;; The floating point primops: Double#, Float# and the conversions
;;; between them and Int#/Word# (spec §8.3, docs/runtime.md). One
;;; procedure per primop, named by Note [Primop names] in (vhc backend
;;; names): +## is prim:+^^. Also four RTS entries that base reaches
;;; by ccall: rintDouble, rintFloat, __int_encodeDouble and
;;; __word_encodeDouble (Note [RTS names] in (vhc backend names)).
;;;
;;; Representations (arguments are never checked):
;;;   Double#   a flonum
;;;   Float#    a flonum that holds a binary32 value (Note [Float#])
;;; Comparisons give the fixnum 0 or 1. NaN compares as in IEEE: all
;;; false, but /=## is 1.
;;;
;;; Most bodies are small and use only Chez primitives and constants,
;;; so Chez inlines them into the caller (rt-primops.ss checks a hot
;;; set). Keep them so. Float# ops that are the same as a Double# op
;;; are aliases: those inline too. The libm calls through
;;; foreign-call, decode, fma and the RTS entries are cold and stay
;;; calls.
;;;
;;; Breaks of STYLE.md:
;;; - the procedures have no comment each, and the one-liners have no
;;;   blank line between them: the names are GHC's, and primops.txt
;;;   says what they do;
;;; - the names are not kebab-case and have `:` and `^` (Note [Primop
;;;   names] and Note [RTS names] in (vhc backend names));
;;; - fl/fx in the hot ops, not generic arithmetic: the values are
;;;   flonums (and the int2Float# fast path tests fixnums). The cold
;;;   ones (decode, fma, encode) use generic, exact arithmetic.
;;;
;;; foreign-call (from ffi) gives the libm functions Chez has no fl
;;; version of (sinh, expm1, ...). Each is looked up at its first
;;; call, as a ccall is: that call needs eval (the compiler), and a
;;; missing symbol is a Chez error. The source is the same in both
;;; variants: it uses nothing from prims.
(library (vhc runtime primops-float)
  (export
    ;; Double#
    prim:==^^ prim:/=^^ prim:<^^ prim:<=^^ prim:>^^ prim:>=^^
    prim:+^^ prim:-^^ prim:*^^ prim:/^^
    prim:negateDouble^ prim:fabsDouble^ prim:sqrtDouble^
    prim:double2Int^ prim:double2Float^
    ;; Float#
    prim:eqFloat^ prim:neFloat^ prim:ltFloat^ prim:leFloat^ prim:gtFloat^
    prim:geFloat^
    prim:plusFloat^ prim:minusFloat^ prim:timesFloat^ prim:divideFloat^
    prim:negateFloat^ prim:fabsFloat^ prim:sqrtFloat^
    prim:float2Int^ prim:float2Double^
    ;; Conversions
    prim:int2Double^ prim:int2Float^ prim:word2Double^ prim:word2Float^
    ;; Double# math
    prim:expDouble^ prim:logDouble^ prim:sinDouble^ prim:cosDouble^ prim:tanDouble^
    prim:asinDouble^ prim:acosDouble^ prim:atanDouble^ prim:sinhDouble^
    prim:coshDouble^ prim:tanhDouble^ prim:asinhDouble^ prim:acoshDouble^
    prim:atanhDouble^ prim:expm1Double^ prim:log1pDouble^ prim:**^^
    ;; Float# math
    prim:expFloat^ prim:logFloat^ prim:sinFloat^ prim:cosFloat^ prim:tanFloat^
    prim:asinFloat^ prim:acosFloat^ prim:atanFloat^ prim:sinhFloat^
    prim:coshFloat^ prim:tanhFloat^ prim:asinhFloat^ prim:acoshFloat^
    prim:atanhFloat^ prim:expm1Float^ prim:log1pFloat^ prim:powerFloat^
    ;; Min and max
    prim:minDouble^ prim:maxDouble^ prim:minFloat^ prim:maxFloat^
    ;; Decode
    prim:decodeDouble_2Int^ prim:decodeDouble_Int64^ prim:decodeFloat_Int^
    ;; Casts
    prim:castDoubleToWord64^ prim:castWord64ToDouble^ prim:castFloatToWord32^
    prim:castWord32ToFloat^
    ;; FMA
    prim:fmaddDouble^ prim:fmsubDouble^ prim:fnmaddDouble^ prim:fnmsubDouble^
    prim:fmaddFloat^ prim:fmsubFloat^ prim:fnmaddFloat^ prim:fnmsubFloat^
    ;; RTS entries
    rts:rintDouble rts:rintFloat rts:__int_encodeDouble rts:__word_encodeDouble)
  (import (chezscheme) (only (vhc runtime ffi) foreign-call))

  #| Note [Float#]

  A Float# is a flonum (a double) that holds a binary32 value: x is
  a Float# when (fl= x (flsingle x)), or x is NaN. Every Float#
  result is made so with flsingle.

  For + - * / and sqrt, "do it in double, then flsingle" gives the
  right binary32 answer: 53 >= 2*24 + 2, so the double rounding is
  harmless. negate and fabs only touch the sign, so they need no
  flsingle. float2Double# is the identity and double2Float# is
  flsingle.

  int2Float# and word2Float# are the exception. (flsingle (inexact
  x)) rounds twice, and that can be wrong: 2^60+2^36+1 gives 2^60,
  but the right answer (GHC's cvtsi2ss) is 2^60+2^37. So above 2^53
  we first cut x to 53 bits by hand, with a sticky bit: shift right,
  OR in 1 if a bit was lost, shift back. That value is exact in a
  double, and the sticky bit is 29 bits below the binary32 rounding
  point, so flsingle then rounds once, right.

  The transcendentals and powerFloat# are the libm double function,
  then flsingle. That is one rounding of a result within 1 ulp, so
  it is not always the same as GHC, which calls libm's float
  functions (sinf, expf, ...). glibc's sinf, cosf, logf, expf and
  powf are not always correctly rounded: about 0.7% of sin and cos
  inputs differ by 1 ulp. Ours is the more accurate one. The oracle
  allows 1 ulp for these 17 ops.

  fma can't go through double: x*y+z rounded to double, then to
  binary32, rounds twice. So it is done in exact rationals, then
  exact->single rounds once.
  |#

  #| Note [Undefined float primops]

  double2Int# and float2Int# of NaN, +-inf or a value out of
  [-2^63, 2^63) are undefined in GHC. We give minBound, as x86_64
  cvttsd2si does (aarch64 would saturate). The oracle test never runs
  these; rt-primops.ss checks them.

  NaN sign and payload bits are not promised, as in GHC: (fl/ 0.0
  0.0) gives FFF8..., +nan.0 is 7FF8.... The oracle treats all NaNs
  as equal.

  decodeDouble_2Int# of +-0.0: GHC never sets the sign word (its C
  doesn't write it), so it is garbage. We give (1 0 0 0). The oracle
  leaves zeros out for this op.

  __int_encodeDouble of minBound: GHC's C takes the abs of minBound,
  a signed overflow. The compiled RTS gives a positive result
  ((minBound, 0) is +2^63). We copy that, so the oracle can check it.

  A binary32 signalling NaN turns quiet (bit 22 set) when it becomes
  a flonum: Chez's bytevector-ieee-single-ref does that. So
  castWord32ToFloat# of 7f800001 holds 7fc00001, and casting it back
  gives 7fc00001. GHC gives the bits back. writeFloatArray# has the
  same problem. Double sNaNs and quiet NaN payloads keep their bits.
  The oracle has no float sNaN.
  |#

  #| Note [Min and max]

  primops.txt leaves the result of min and max unspecified when an
  arg is NaN or both are equal. We do what GHC's x86 code does at
  -O0 (minsd and maxsd with the first arg as dst): (if (fl< a b) a b)
  and (if (fl> a b) a b). So with a NaN, or with 0.0 and -0.0, the
  second arg comes back. With -O GHC may swap the args.
  |#

  (define int-min -9223372036854775808)          ; -2^63
  (define two53 9007199254740992)                ; 2^53
  (define minus-two53 -9007199254740992)         ; -2^53
  (define two60-fl 1152921504606846976.0)        ; 2^60
  (define two63-fl 9223372036854775808.0)        ; 2^63
  (define two128 340282366920938463463374607431768211456)  ; 2^128

  ;; m > 2^53 (exact) as a binary32 flonum, rounded once
  ;; (Note [Float#]).
  (define (big->single m)
    (let* ([k (- (bitwise-length m) 53)]
           [top (ash m (- k))]
           [t (if (= (ash top k) m) top (logior top 1))])
      (flsingle (inexact (ash t k)))))

  ;;; Double#

  (define (prim:==^^ a b) (if (fl= a b) 1 0))
  (define (prim:/=^^ a b) (if (fl= a b) 0 1))
  (define (prim:<^^ a b) (if (fl< a b) 1 0))
  (define (prim:<=^^ a b) (if (fl<= a b) 1 0))
  (define (prim:>^^ a b) (if (fl> a b) 1 0))
  (define (prim:>=^^ a b) (if (fl>= a b) 1 0))
  (define (prim:+^^ a b) (fl+ a b))
  (define (prim:-^^ a b) (fl- a b))
  (define (prim:*^^ a b) (fl* a b))
  (define (prim:/^^ a b) (fl/ a b))

  ;; (fl- a), not (fl- 0.0 a): it keeps -0.0.
  (define (prim:negateDouble^ a) (fl- a))
  (define (prim:fabsDouble^ a) (flabs a))
  (define (prim:sqrtDouble^ a) (flsqrt a))

  ;; Truncates. flonum->fixnum truncates and is fine below 2^60. Above,
  ;; a is already an integer. See Note [Undefined float primops] for
  ;; the rest.
  (define (prim:double2Int^ a)
    (cond
      [(fl< (fl- two60-fl) a two60-fl) (flonum->fixnum a)]
      [(and (fl>= a (fl- two63-fl)) (fl< a two63-fl)) (exact a)]
      [else int-min]))

  (define (prim:double2Float^ a) (flsingle a))

  ;;; Float#
  ;;; See Note [Float#].

  (define prim:eqFloat^ prim:==^^)
  (define prim:neFloat^ prim:/=^^)
  (define prim:ltFloat^ prim:<^^)
  (define prim:leFloat^ prim:<=^^)
  (define prim:gtFloat^ prim:>^^)
  (define prim:geFloat^ prim:>=^^)
  (define (prim:plusFloat^ a b) (flsingle (fl+ a b)))
  (define (prim:minusFloat^ a b) (flsingle (fl- a b)))
  (define (prim:timesFloat^ a b) (flsingle (fl* a b)))
  (define (prim:divideFloat^ a b) (flsingle (fl/ a b)))
  (define prim:negateFloat^ prim:negateDouble^)
  (define prim:fabsFloat^ prim:fabsDouble^)
  (define (prim:sqrtFloat^ a) (flsingle (flsqrt a)))
  (define prim:float2Int^ prim:double2Int^)
  (define (prim:float2Double^ a) a)

  ;;; Conversions
  ;;; fixnum->flonum and inexact round right (once) to a double.

  (define (prim:int2Double^ a)
    (if (fixnum? a) (fixnum->flonum a) (inexact a)))

  (define prim:word2Double^ prim:int2Double^)

  ;; Up to 2^53 the double is exact, so one flsingle is right.
  (define (prim:int2Float^ a)
    (cond
      [(and (fixnum? a) (fx<= minus-two53 a two53)) (flsingle (fixnum->flonum a))]
      [(< a 0) (fl- (big->single (- a)))]
      [else (big->single a)]))

  (define (prim:word2Float^ a)
    (if (and (fixnum? a) (fx<= a two53))
        (flsingle (fixnum->flonum a))
        (big->single a)))

  ;;; Double# math
  ;;; The fl ones are inline calls into libm. The others are libm
  ;;; through foreign-call: Chez's generic acosh and atanh give complex
  ;;; numbers out of their domain, and its log1p is not libm's.

  (define c-sinh (foreign-call "sinh" '(double) 'double))
  (define c-cosh (foreign-call "cosh" '(double) 'double))
  (define c-tanh (foreign-call "tanh" '(double) 'double))
  (define c-asinh (foreign-call "asinh" '(double) 'double))
  (define c-acosh (foreign-call "acosh" '(double) 'double))
  (define c-atanh (foreign-call "atanh" '(double) 'double))
  (define c-expm1 (foreign-call "expm1" '(double) 'double))
  (define c-log1p (foreign-call "log1p" '(double) 'double))

  (define (prim:expDouble^ a) (flexp a))
  (define (prim:logDouble^ a) (fllog a))
  (define (prim:sinDouble^ a) (flsin a))
  (define (prim:cosDouble^ a) (flcos a))
  (define (prim:tanDouble^ a) (fltan a))
  (define (prim:asinDouble^ a) (flasin a))
  (define (prim:acosDouble^ a) (flacos a))
  (define (prim:atanDouble^ a) (flatan a))
  (define (prim:sinhDouble^ a) (c-sinh a))
  (define (prim:coshDouble^ a) (c-cosh a))
  (define (prim:tanhDouble^ a) (c-tanh a))
  (define (prim:asinhDouble^ a) (c-asinh a))
  (define (prim:acoshDouble^ a) (c-acosh a))
  (define (prim:atanhDouble^ a) (c-atanh a))
  (define (prim:expm1Double^ a) (c-expm1 a))
  (define (prim:log1pDouble^ a) (c-log1p a))
  ;; libm's pow: (flexpt +nan.0 0.0) is 1.0, as in GHC.
  (define (prim:**^^ a b) (flexpt a b))

  ;;; Float# math
  ;;; The double op, then flsingle (Note [Float#]).

  (define (prim:expFloat^ a) (flsingle (flexp a)))
  (define (prim:logFloat^ a) (flsingle (fllog a)))
  (define (prim:sinFloat^ a) (flsingle (flsin a)))
  (define (prim:cosFloat^ a) (flsingle (flcos a)))
  (define (prim:tanFloat^ a) (flsingle (fltan a)))
  (define (prim:asinFloat^ a) (flsingle (flasin a)))
  (define (prim:acosFloat^ a) (flsingle (flacos a)))
  (define (prim:atanFloat^ a) (flsingle (flatan a)))
  (define (prim:sinhFloat^ a) (flsingle (c-sinh a)))
  (define (prim:coshFloat^ a) (flsingle (c-cosh a)))
  (define (prim:tanhFloat^ a) (flsingle (c-tanh a)))
  (define (prim:asinhFloat^ a) (flsingle (c-asinh a)))
  (define (prim:acoshFloat^ a) (flsingle (c-acosh a)))
  (define (prim:atanhFloat^ a) (flsingle (c-atanh a)))
  (define (prim:expm1Float^ a) (flsingle (c-expm1 a)))
  (define (prim:log1pFloat^ a) (flsingle (c-log1p a)))
  (define (prim:powerFloat^ a b) (flsingle (flexpt a b)))

  ;;; Min and max
  ;;; See Note [Min and max].

  (define (prim:minDouble^ a b) (if (fl< a b) a b))
  (define (prim:maxDouble^ a b) (if (fl> a b) a b))
  (define prim:minFloat^ prim:minDouble^)
  (define prim:maxFloat^ prim:maxDouble^)

  ;;; Bits

  (define (double->bits x)
    (let ([b (make-bytevector 8)])
      (bytevector-ieee-double-native-set! b 0 x)
      (bytevector-u64-native-ref b 0)))

  (define (bits->double n)
    (let ([b (make-bytevector 8)])
      (bytevector-u64-native-set! b 0 n)
      (bytevector-ieee-double-native-ref b 0)))

  ;; x holds a binary32 value (or NaN), so the store is exact.
  (define (single->bits x)
    (let ([b (make-bytevector 4)])
      (bytevector-ieee-single-native-set! b 0 x)
      (bytevector-u32-native-ref b 0)))

  ;; A signalling NaN turns quiet here (Note [Undefined float primops]).
  (define (bits->single n)
    (let ([b (make-bytevector 4)])
      (bytevector-u32-native-set! b 0 n)
      (bytevector-ieee-single-native-ref b 0)))

  ;;; Decode
  ;;; As rts/StgPrimFloat.c: x = sign * mantissa * 2^exp. A normal
  ;;; mantissa has its hidden bit, a denormal one is shifted up to the
  ;;; same width. NaN and inf go through the same rule. Zero gives
  ;;; mantissa 0 and exp 0.

  ;; The sign (1 or -1), mantissa and exp of the raw bits n of a float
  ;; type with frac-bits fraction bits and exp-bits exponent bits.
  ;; offset is the exponent bias plus frac-bits: 1075 for double, 150
  ;; for float.
  (define (decode-bits n frac-bits exp-bits offset)
    (let ([sign (if (bitwise-bit-set? n (+ frac-bits exp-bits)) -1 1)]
          [f (bitwise-bit-field n frac-bits (+ frac-bits exp-bits))]
          [m (bitwise-bit-field n 0 frac-bits)])
      (cond
        [(and (= f 0) (= m 0)) (values sign 0 0)]
        [(= f 0)
         (let ([k (- (+ frac-bits 1) (bitwise-length m))])
           (values sign (bitwise-arithmetic-shift-left m k) (- 1 offset k)))]
        [else (values sign (bitwise-ior m (expt 2 frac-bits)) (- f offset))])))

  ;; Zero gives (1 0 0 0) (Note [Undefined float primops]).
  (define (prim:decodeDouble_2Int^ a)
    (let-values ([(sign m e) (decode-bits (double->bits a) 52 11 1075)])
      (if (= m 0)
          (values 1 0 0 0)
          (values sign (bitwise-arithmetic-shift-right m 32)
                  (bitwise-and m #xffffffff) e))))

  (define (prim:decodeDouble_Int64^ a)
    (let-values ([(sign m e) (decode-bits (double->bits a) 52 11 1075)])
      (values (* sign m) e)))

  (define (prim:decodeFloat_Int^ a)
    (let-values ([(sign m e) (decode-bits (single->bits a) 23 8 150)])
      (values (* sign m) e)))

  ;;; Casts
  ;;; Native byte order. A Word64# result above the fixnums is a
  ;;; bignum, its canonical form.

  (define (prim:castDoubleToWord64^ a) (double->bits a))
  (define (prim:castWord64ToDouble^ w) (bits->double w))
  (define (prim:castFloatToWord32^ a) (single->bits a))
  (define (prim:castWord32ToFloat^ w) (bits->single w))

  ;;; FMA
  ;;; x*y+z with one rounding (Note [Float#]). The three others are
  ;;; fma with negated args, as GHC's C fallback does, so the signs
  ;;; of zero results match.

  ;; The exact rational q (not 0) as a binary32 flonum, rounded once
  ;; to nearest, ties to even. Too big gives inf, too small 0.
  (define (exact->single q)
    (let* ([a (abs q)]
           [e0 (- (bitwise-length (numerator a)) (bitwise-length (denominator a)))]
           [e (if (< a (expt 2 e0)) (- e0 1) e0)]      ; 2^e <= a < 2^(e+1)
           [k (max (- e 23) -149)]                     ; the ulp is 2^k
           [m (* (round (/ a (expt 2 k))) (expt 2 k))] ; round: ties to even
           [r (if (>= m two128) +inf.0 (inexact m))])
      (if (< q 0) (fl- r) r)))

  ;; x*y+z, rounded once by round-once (inexact, or exact->single).
  ;; Non-finite cases and zero sums follow IEEE.
  (define (fma-with round-once x y z)
    (if (and (flfinite? x) (flfinite? y))
        (if (flfinite? z)
            (let* ([p (* (exact x) (exact y))]
                   [s (+ p (exact z))])
              (cond
                [(not (= s 0)) (round-once s)]
                [(= p 0) (fl+ (fl* x y) z)]   ; zero + zero: IEEE's sign rule
                [else 0.0]))                  ; exact cancellation: +0
            z)                                ; finite + inf or NaN
        (fl+ (fl* x y) z)))                   ; the product is inf or NaN

  (define (prim:fmaddDouble^ x y z) (fma-with inexact x y z))
  (define (prim:fmsubDouble^ x y z) (fma-with inexact x y (fl- z)))
  (define (prim:fnmaddDouble^ x y z) (fma-with inexact (fl- x) y z))
  (define (prim:fnmsubDouble^ x y z) (fma-with inexact (fl- x) y (fl- z)))
  (define (prim:fmaddFloat^ x y z) (fma-with exact->single x y z))
  (define (prim:fmsubFloat^ x y z) (fma-with exact->single x y (fl- z)))
  (define (prim:fnmaddFloat^ x y z) (fma-with exact->single (fl- x) y z))
  (define (prim:fnmsubFloat^ x y z) (fma-with exact->single (fl- x) y (fl- z)))

  ;;; RTS entries
  ;;; C functions that base calls by ccall unsafe: rintDouble and
  ;;; rintFloat (ghc-internal's cbits/primFloat.c), __int_encodeDouble
  ;;; and __word_encodeDouble (rts/StgPrimFloat.c).

  ;; Rounds to an integer, ties to even. |x| <= 0.5 gives +0.0, even
  ;; for -0.0 and -0.5: GHC's C doesn't care about -0.0 there.
  (define (rts:rintDouble x) (if (fl<= (flabs x) 0.5) 0.0 (flround x)))

  ;; A binary32 arg gives a binary32 result.
  (define rts:rintFloat rts:rintDouble)

  ;; ldexp of the flonum r (a positive integer, at most 2^64) by e. GHC
  ;; clamps e to a C int; any clamp past +-1200 gives the same result.
  (define (ldexp r e)
    (inexact (* (exact r) (expt 2 (max -1200 (min 1200 e))))))

  ;; (double)|j|, then ldexp: two roundings, as GHC. See Note
  ;; [Undefined float primops] for minBound.
  (define (rts:__int_encodeDouble j e)
    (if (= j 0)
        0.0
        (let ([v (ldexp (inexact (abs j)) e)])
          (if (and (< j 0) (not (= j int-min))) (fl- v) v))))

  (define (rts:__word_encodeDouble j e)
    (if (= j 0) 0.0 (ldexp (inexact j) e))))
