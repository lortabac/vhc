;;; The floating point primops: Double#, Float# and the conversions
;;; between them and Int#/Word# (spec §8.3, docs/runtime.md). One
;;; procedure per primop, named by Note [Primop names] in (vhc backend
;;; names): +## is prim:+^^.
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
;;; are aliases: those inline too.
;;;
;;; Breaks of STYLE.md:
;;; - the procedures have no comment each, and the one-liners have no
;;;   blank line between them: the names are GHC's, and primops.txt
;;;   says what they do;
;;; - the names are not kebab-case and have `:` and `^` (Note [Primop
;;;   names] in (vhc backend names));
;;; - the arithmetic is fl/fx, not generic: the values are flonums
;;;   (and the int2Float# fast path tests fixnums), and these are hot.
;;;
;;; The source is the same in both variants: it uses nothing from
;;; prims.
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
    prim:int2Double^ prim:int2Float^ prim:word2Double^ prim:word2Float^)
  (import (chezscheme))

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
  |#

  #| Note [Undefined float primops]

  double2Int# and float2Int# of NaN, +-inf or a value out of
  [-2^63, 2^63) are undefined in GHC. We give minBound, as x86_64
  cvttsd2si does (aarch64 would saturate). The oracle test never runs
  these; rt-primops.ss checks them.

  NaN sign and payload bits are not promised, as in GHC: (fl/ 0.0
  0.0) gives FFF8..., +nan.0 is 7FF8.... The oracle treats all NaNs
  as equal.
  |#

  (define int-min -9223372036854775808)          ; -2^63
  (define two53 9007199254740992)                ; 2^53
  (define minus-two53 -9007199254740992)         ; -2^53
  (define two60-fl 1152921504606846976.0)        ; 2^60
  (define two63-fl 9223372036854775808.0)        ; 2^63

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
        (big->single a))))
