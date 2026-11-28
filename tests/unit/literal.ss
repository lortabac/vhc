;;; (vhc backend literal): Core literals as Scheme constants. See Note
;;; [Float literals] there.
(import (chezscheme) (tests harness)
        (vhc backend literal)
        (prefix (ychr ground-types core) core:))

(define (num rep v) (literal->datum (core:make-num rep v)))
(define (float v) (num core:float v))
(define (double v) (num core:double v))

;; eqv? tells 0.0 from -0.0, = does not.
(define (check-fl! name expected got)
  (check! (format "~a: ~s, got ~s" name expected got)
          (and (flonum? got) (eqv? expected got))))

;;; Integers, chars, nulladdr

(check-equal! "int" -7 (num core:int -7))
(check-equal! "word64 max" (- (expt 2 64) 1) (num core:word64 (- (expt 2 64) 1)))
(check-equal! "int64 min" (- (expt 2 63)) (num core:int64 (- (expt 2 63))))
(check-equal! "addr" 4096 (num core:addr 4096))
(check-equal! "char" 955 (literal->datum (core:make-char 955)))
(check-equal! "nulladdr" 0 (literal->datum core:nulladdr))
(check-error! "num of a lifted rep" (lambda () (num core:lifted 1)))
(check-error! "string lit" (lambda () (literal->datum (core:make-string #vu8(1)))))
(check-error! "label lit"
              (lambda () (literal->datum (core:make-label "f" core:isfunction))))

;;; Doubles

(check-fl! "double 0.1" 0.1 (double 1/10))
(check-fl! "double 1e40" 1e40 (double (expt 10 40)))
(check-fl! "double 2.5" 2.5 (double 5/2))
(check-fl! "double -0.75" -0.75 (double -3/4))
(check-fl! "double 0" 0.0 (double 0))
(check-fl! "double huge" +inf.0 (double (expt 10 400)))
(check-fl! "double tiny negative" -0.0 (double (- (expt 10 -400))))

;;; Floats

(define (f32 bits)
  (let ([bv (make-bytevector 4)])
    (bytevector-u32-native-set! bv 0 bits)
    (bytevector-ieee-single-native-ref bv 0)))

(check-fl! "float 0.1" (f32 #x3DCCCCCD) (float 1/10))
(check-fl! "float 0.1 value" 0.10000000149011612 (float 1/10))
(check-fl! "float 0" 0.0 (float 0))
(check-fl! "float 1" 1.0 (float 1))
(check-fl! "float -2.5" -2.5 (float -5/2))
;; The double rounding trap: rounding to double first gives 1+2^-24,
;; a tie, which goes to 1.0.
(check-fl! "float 1+2^-24+2^-54" (inexact (+ 1 (expt 2 -23)))
           (float (+ 1 (expt 2 -24) (expt 2 -54))))
(check-fl! "float 1+2^-24 is a tie, to even" 1.0 (float (+ 1 (expt 2 -24))))
(check-fl! "float 1+3*2^-24 is a tie, to even" (inexact (+ 1 (expt 2 -22)))
           (float (+ 1 (* 3 (expt 2 -24)))))
;; Subnormals: the step is 2^-149.
(check-fl! "float min subnormal" (inexact (expt 2 -149)) (float (expt 2 -149)))
(check-fl! "float half min subnormal is a tie, to 0" 0.0 (float (expt 2 -150)))
(check-fl! "float a bit over half min subnormal" (inexact (expt 2 -149))
           (float (+ (expt 2 -150) (expt 2 -200))))
(check-fl! "float subnormal tie 1.5 steps, to even" (inexact (expt 2 -148))
           (float (* 3 (expt 2 -150))))
(check-fl! "float subnormal tie 2.5 steps, to even" (inexact (expt 2 -148))
           (float (* 5 (expt 2 -150))))
(check-fl! "float tiny negative" -0.0 (float (- (expt 2 -151))))
;; The top of the range.
(define max-float (* (- (expt 2 24) 1) (expt 2 104)))
(check-fl! "float max" (inexact max-float) (float max-float))
(check-fl! "float max + half ulp is a tie, to inf" +inf.0
           (float (+ max-float (expt 2 103))))
(check-fl! "float just under that" (inexact max-float)
           (float (- (+ max-float (expt 2 103)) 1)))
(check-fl! "float 1e40" +inf.0 (float (expt 10 40)))
(check-fl! "float -1e40" -inf.0 (float (- (expt 10 40))))

;; Random checks. A binary32 value gives itself. A random rational
;; gives what (flsingle (inexact r)) gives: the two differ only near a
;; tie, which random inputs almost never hit.
(define rng (make-pseudo-random-generator))

(define (rand n) (pseudo-random-generator-next! rng n))

(define (random-int bits) (rand (expt 2 bits)))

(define (random-sign) (if (= (rand 2) 0) 1 -1))

(define (random-single)
  (* (random-sign)
     (+ (expt 2 23) (random-int 23))
     (expt 2 (- (rand 254) 149))))

(check-equal! "float of a binary32 value is itself" '()
              (let loop ([i 0] [bad '()])
                (if (= i 2000)
                    bad
                    (let ([v (random-single)])
                      (loop (+ i 1)
                            (if (eqv? (float v) (inexact v)) bad (cons v bad)))))))

(check-equal! "float of a random rational: as flsingle" '()
              (let loop ([i 0] [bad '()])
                (if (= i 2000)
                    bad
                    (let ([r (* (random-sign)
                                (/ (+ 1 (random-int 90)) (+ 1 (random-int 70)))
                                (expt 2 (- (rand 200) 100)))])
                      (loop (+ i 1)
                            (if (eqv? (float r) (flsingle (inexact r)))
                                bad
                                (cons r bad)))))))

;;; Bignats

(define (bignat n) (literal->datum (core:make-bignat n)))

;; The bytevector in a (quote BV) datum.
(define (quoted-bytes d)
  (and (pair? d) (eq? (car d) 'quote) (bytevector? (cadr d)) (cadr d)))

(define (limbs bv)
  (map (lambda (i) (bytevector-u64-native-ref bv (* 8 i)))
       (iota (quotient (bytevector-length bv) 8))))

(check-equal! "bignat 0: empty" #vu8() (quoted-bytes (bignat 0)))
(check-equal! "bignat 1" '(1) (limbs (quoted-bytes (bignat 1))))
(check-equal! "bignat 2^64-1: one limb" (list (- (expt 2 64) 1))
              (limbs (quoted-bytes (bignat (- (expt 2 64) 1)))))
(check-equal! "bignat 2^64: two limbs, lowest first" '(0 1)
              (limbs (quoted-bytes (bignat (expt 2 64)))))
(check-equal! "bignat 2^128-1" (make-bytevector 16 255)
              (quoted-bytes (bignat (- (expt 2 128) 1))))
(check-equal! "bignat 2^128" '(0 0 1) (limbs (quoted-bytes (bignat (expt 2 128)))))
