;;; What flsingle costs in plain Chez code, with no VHC in the way:
;;; the range around the VHC Mandelbrot rows (spike S3, S06.T02). From
;;; a review probe. Run at level 3 with no runtime:
;;;   scheme -q --optimize-level 3 --script probe-flsingle.ss
;;; Rows (median, min, max of 7 timed calls after one warm-up):
;;;   s3.float.probe-mandel.{flsingle,double}  ns per z step: the same
;;;     Mandelbrot as S3Float, in one procedure with a local loop, so
;;;     Chez keeps the flonums unboxed: a pure latency chain. The step
;;;     counts are checked against model.ss.
;;;   s3.float.probe-map.{flsingle,double}  ns per element: out[i] =
;;;     a[i] * b[i] + c[i] over 4096-element flvectors, 2000 times:
;;;     independent elements, throughput bound.
;;; Each with -bytes (per step or element).
;;; Env: S3_SPIKE (for model.ss), M2_BENCH, M2_QUICK (1: fewer reps).
;;; Exit 0 ok, 1 wrong step count, 2 setup error.
(load (string-append (or (getenv "M2_BENCH") ".") "/harness.ss"))
(import (m2-bench harness))
(load (string-append (or (getenv "S3_SPIKE") ".") "/model.ss"))

(define quick? (equal? (getenv "M2_QUICK") "1"))

;;; Throughput: a map over flvectors

(define n 4096)
(define reps (if quick? 100 2000))

(define (make-input k)
  (let ([v (make-flvector n)])
    (let loop ([i 0])
      (when (fx< i n)
        (flvector-set! v i (flsingle (fl/ (fixnum->flonum (fx+ i k)) 7.0)))
        (loop (fx+ i 1))))
    v))

(define in-a (make-input 1))
(define in-b (make-input 2))
(define in-c (make-input 3))
(define out (make-flvector n))

(define (map-single)
  (let rep ([r 0])
    (when (fx< r reps)
      (let loop ([i 0])
        (when (fx< i n)
          (flvector-set! out i
                         (flsingle (fl+ (flsingle (fl* (flvector-ref in-a i)
                                                       (flvector-ref in-b i)))
                                        (flvector-ref in-c i))))
          (loop (fx+ i 1))))
      (rep (fx+ r 1)))))

(define (map-double)
  (let rep ([r 0])
    (when (fx< r reps)
      (let loop ([i 0])
        (when (fx< i n)
          (flvector-set! out i (fl+ (fl* (flvector-ref in-a i) (flvector-ref in-b i))
                                    (flvector-ref in-c i)))
          (loop (fx+ i 1))))
      (rep (fx+ r 1)))))

;;; Latency: the Mandelbrot step chain, unboxed

(define (iter-single cr ci)
  (let loop ([zr 0.0] [zi 0.0] [k 0])
    (if (fx= k 32)
        k
        (let ([zr2 (flsingle (fl* zr zr))] [zi2 (flsingle (fl* zi zi))])
          (if (fl> (flsingle (fl+ zr2 zi2)) 4.0)
              k
              (loop (flsingle (fl+ (flsingle (fl- zr2 zi2)) cr))
                    (flsingle (fl+ (flsingle (fl* (flsingle (fl* 2.0 zr)) zi)) ci))
                    (fx+ k 1)))))))

(define (iter-double cr ci)
  (let loop ([zr 0.0] [zi 0.0] [k 0])
    (if (fx= k 32)
        k
        (let ([zr2 (fl* zr zr)] [zi2 (fl* zi zi)])
          (if (fl> (fl+ zr2 zi2) 4.0)
              k
              (loop (fl+ (fl- zr2 zi2) cr) (fl+ (fl* (fl* 2.0 zr) zi) ci) (fx+ k 1)))))))

(define rows (if quick? 32 512))
(define cols 1024)

;; The sum of the step counts over the grid; c as in S3Float (Float#
;; rounding when single?).
(define (mandel single? iter)
  (let ([r (lambda (x) (if single? (flsingle x) x))])
    (let row-loop ([py 0] [acc 0])
      (if (fx= py rows)
          acc
          (row-loop
           (fx+ py 1)
           (let col-loop ([px 0] [acc acc])
             (if (fx= px cols)
                 acc
                 (col-loop
                  (fx+ px 1)
                  (fx+ acc
                       (iter (r (fl+ (r (fl* (fixnum->flonum px) (/ 3. 1024))) -2.))
                             (r (fl+ (r (fl* (fixnum->flonum py) (/ 1. 512))) -1.))))))))))))

;;; Timing

;; Times thunk 7 times after one warm-up; prints the rows of tag, per
;; `per` steps.
(define (time-rows! tag note thunk per chez)
  (thunk)
  (let* ([samples (map (lambda (i) (collect) (sample-thunk thunk)) (iota 7))]
         [ns (map (lambda (s) (/ (sample-wall-ns s) per)) samples)]
         [bytes (map (lambda (s) (/ (sample-bytes s) per)) samples)])
    (print-row tag chez (fixed3 (median ns)) (fixed3 (smallest ns)) (fixed3 (largest ns))
               "ns" 7 note)
    (print-row (string-append tag "-bytes") chez (fixed3 (median bytes))
               (fixed3 (smallest bytes)) (fixed3 (largest bytes)) "bytes" 7
               "bytes allocated per step")))

(define (main args)
  (let ([chez (chez-version)]
        [steps-single (mandel #t iter-single)]
        [steps-double (mandel #f iter-double)])
    (check! "probe-mandel.flsingle" steps-single (mandel-model #t cols rows))
    (check! "probe-mandel.double" steps-double (mandel-model #f cols rows))
    (time-rows! "s3.float.probe-mandel.flsingle"
                "S3Float's step chain, unboxed, flsingle"
                (lambda () (mandel #t iter-single)) steps-single chez)
    (time-rows! "s3.float.probe-mandel.double" "the same in Double#"
                (lambda () (mandel #f iter-double)) steps-double chez)
    (time-rows! "s3.float.probe-map.flsingle" "out = a * b + c on flvectors, flsingle"
                map-single (* reps n) chez)
    (time-rows! "s3.float.probe-map.double" "the same in Double#"
                map-double (* reps n) chez)))

(run-main "probe-flsingle.ss" main)
