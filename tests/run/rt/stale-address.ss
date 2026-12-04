;;; The stale-address stress of tests/unit/rt-primops-mem.ss. It runs
;;; in its own process, so the first call of each op also fetches its
;;; libc procedure (that one evals and can collect) inside the loop.
;;;
;;; During the loop the timer fires at every event check and its
;;; handler collects generation 0 into itself, so a young bytevector
;;; moves at every procedure call. An op that took an array's address
;;; before a call would then copy to or from the old place.
;;;
;;; Prints "ok N" (N collections) if every round trip was right, else
;;; "bad I" with the first bad iteration.
(import (chezscheme) (vhc runtime primops-bytearray))

;; Calls thunk with a collection at every event check. Restores the
;; timer and its handler after.
(define (with-collect-everywhere thunk)
  (let ([old-handler (timer-interrupt-handler)])
    (timer-interrupt-handler (lambda () (collect 0 0) (set-timer 1)))
    (set-timer 1)
    (let ([v (thunk)])
      (set-timer 0)
      (timer-interrupt-handler old-handler)
      v)))

;; #f if every round trip was right, else the first bad iteration.
;; Each one goes through the four ops that take an array's address:
;; to the pinned buffer, back into dst, set, compare.
(define (stress buf a n)
  (let loop ([i 0])
    (if (= i n)
        #f
        (let ([src (make-bytevector 64 (+ 1 (mod i 200)))]
              [dst (make-bytevector 64 0)]
              [filled (make-bytevector 64 0)])
          (prim:copyMutableByteArrayToAddr^ src 0 a 64)
          (prim:copyAddrToByteArray^ a dst 0 64)
          (prim:setByteArray^ filled 0 64 (+ 1 (mod i 200)))
          (if (and (equal? buf src) (equal? dst src) (equal? filled src)
                   (= 0 (prim:compareByteArrays^ src 0 dst 0 64)))
              (loop (+ i 1))
              i)))))

(let* ([buf (prim:newPinnedByteArray^ 64)]
       [a (prim:byteArrayContents^ buf)]
       [c0 (collections)]
       [bad (with-collect-everywhere (lambda () (stress buf a 1000)))])
  (keep-live buf)
  (if bad
      (printf "bad ~a\n" bad)
      (printf "ok ~a\n" (- (collections) c0))))
