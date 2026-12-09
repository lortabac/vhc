;;; Literals in generated code (spec §8.3, §9.1): a Core literal of a
;;; lit atom as a Scheme constant. See Note [Float literals].
(library (vhc backend literal)
  (export literal->datum)
  (import (chezscheme)
          (vhc match)
          (prefix (ychr ground-types core) core:))

  #| Note [Float literals]

  A float or double literal is an exact rational in Core. It is
  rounded once, to nearest, ties to even:

  - double: (inexact v). Chez rounds an exact rational right
    (probed: random 90/70-bit rationals, midpoints, subnormals).
  - float: by hand, to a 24-bit significand, with the binary32 range
    (subnormals from 2^-149, +inf.0 from 2^128). The result fits in a
    double, so inexact is exact on it. (flsingle (inexact v)) would
    round twice and is wrong on some inputs: 1+2^-24+2^-54 gives 1.0
    instead of 1+2^-23.

  A Float# is a flonum holding a binary32 value (§8.3). A negative
  literal that rounds to 0 gives -0.0, as IEEE says.
  |#

  ;; The constant for the literal lit. lit is never a string (IR lint
  ;; IR-G3) or a label (codegen calls its resolver: Note [Label
  ;; defines] in (vhc backend codegen)). Integers are as they are, a
  ;; char is its code point, nulladdr is 0, a bignat is a bytevector
  ;; of 64-bit limbs (lowest first, native endian, no zero top limb).
  (define (literal->datum lit)
    (match lit
      [(core:num rep v) (number-datum rep v)]
      [(core:bignat n) `(quote ,(bignat-bytes n))]
      [(core:char code) `,code]
      [(core:nulladdr) `0]
      [(core:string _) (error 'literal->datum "string lit" lit)]
      [(core:label _ _) (error 'literal->datum "label lit" lit)]))

  ;; The constant of a num literal of rep rep.
  (define (number-datum rep v)
    (match rep
      [(core:float) `,(round-to-single v)]
      [(core:double) `,(inexact v)]
      [(core:int) `,v]
      [(core:int8) `,v]
      [(core:int16) `,v]
      [(core:int32) `,v]
      [(core:int64) `,v]
      [(core:word) `,v]
      [(core:word8) `,v]
      [(core:word16) `,v]
      [(core:word32) `,v]
      [(core:word64) `,v]
      [(core:addr) `,v]
      [(core:lifted) (error 'number-datum "num of a lifted rep" v)]
      [(core:unlifted) (error 'number-datum "num of an unlifted rep" v)]
      [(core:zero) (error 'number-datum "num of a zero rep" v)]
      [(core:tuple _) (error 'number-datum "num of a tuple rep" v)]
      [(core:sum _) (error 'number-datum "num of a sum rep" v)]))

  ;; v (exact) rounded to binary32, as a flonum. Note [Float literals].
  (define (round-to-single v)
    (let ([x (round-to-single-abs (abs v))])
      (if (< v 0) (- x) x)))

  ;; The same for a v >= 0.
  (define (round-to-single-abs a)
    (cond
      [(= a 0) 0.0]
      [else
       (let* ([e (max (- (floor-log2 a) 23) -149)]
              [m (round (/ a (expt 2 e)))]
              [r (* m (expt 2 e))])
         (if (>= r (expt 2 128)) +inf.0 (inexact r)))]))

  ;; The k with 2^k <= a < 2^(k+1), for an exact a > 0.
  (define (floor-log2 a)
    (let ([k (- (integer-length (numerator a)) (integer-length (denominator a)))])
      (if (>= a (expt 2 k)) k (- k 1))))

  ;; The limbs of n >= 0 as a bytevector.
  (define (bignat-bytes n)
    (let* ([count (quotient (+ (integer-length n) 63) 64)]
           [bv (make-bytevector (* 8 count) 0)])
      (let loop ([i 0] [n n])
        (when (< i count)
          (bytevector-u64-native-set! bv (* 8 i) (bitwise-and n (- (expt 2 64) 1)))
          (loop (+ i 1) (quotient n (expt 2 64)))))
      bv)))
