;;; Tests for (vhc runtime primops-array): the Array# and SmallArray#
;;; primops. An rt- test: make test runs it against both variants.
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime primops-array))

;;; Exports

(define array-env (environment '(vhc runtime primops-array)))
(define exports (environment-symbols array-env))

(check-equal! "31 exports" 31 (length exports))
(check! "every export is a procedure"
        (andmap (lambda (s) (procedure? (eval s array-env))) exports))
(check! "shrinkSmallMutableArray# is not exported"
        (not (memq 'prim:shrinkSmallMutableArray^ exports)))
(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme)))) exports))

;;; Helpers

(define (values-of thunk) (call-with-values thunk list))

;; Runs the same checks for the Array# and the SmallArray# ops: label
;; is a string, the rest are the primop procedures of that type, in
;; this order.
(define (run-kind label new read-elem write-elem sizeof sizeof-mutable index unsafe-freeze
                  unsafe-thaw copy copy-mutable clone clone-mutable freeze-copy
                  thaw-copy cas)
  (define (name s) (string-append label " " s))

  ;;; new, read, write, index, size

  (let ([v (new 3 'x)])
    (check! (name "new is a vector") (vector? v))
    (check-equal! (name "new: size") 3 (sizeof v))
    (check-equal! (name "mutable size") 3 (sizeof-mutable v))
    (check-equal! (name "new: every slot holds the value") '#(x x x) v)
    (write-elem v 1 'y)
    (check-equal! (name "read") 'y (read-elem v 1))
    (check-equal! (name "index gives one value") '(y) (values-of (lambda () (index v 1))))
    (check-equal! (name "read gives one value") 1
                  (length (values-of (lambda () (read-elem v 1)))))
    (check-equal! (name "write gives one value") 1
                  (length (values-of (lambda () (write-elem v 0 'z))))))

  (check-equal! (name "new of size 0") 0 (sizeof (new 0 'x)))

  ;; Elements are never forced: a procedure and a bignum are stored as they are.
  (let* ([f (lambda () (error 'test "forced"))] [big (expt 2 100)] [v (new 2 f)])
    (check! (name "a thunk-like value is stored as it is") (eq? f (read-elem v 0)))
    (write-elem v 1 big)
    (check! (name "a bignum is stored as it is") (eq? big (index v 1))))

  ;;; bounds (level 2)

  (let ([v (new 3 0)])
    (check-error! (name "read past the end raises") (lambda () (read-elem v 3)))
    (check-error! (name "read at -1 raises") (lambda () (read-elem v -1)))
    (check-error! (name "write past the end raises") (lambda () (write-elem v 3 0)))
    (check-error! (name "index past the end raises") (lambda () (index v 3)))
    (check-error! (name "cas past the end raises") (lambda () (cas v 3 0 1)))
    (check-error! (name "copy past the end raises") (lambda () (copy v 2 (new 3 0) 0 2)))
    (check-error! (name "copy into past the end raises")
                  (lambda () (copy v 0 (new 3 0) 2 2)))
    (check-error! (name "new of a negative size raises") (lambda () (new -1 0))))

  ;;; unsafe freeze and thaw share, freeze and thaw copy

  (let ([v (new 3 0)])
    (check! (name "unsafeFreeze is the identity") (eq? v (unsafe-freeze v)))
    (check! (name "unsafeThaw is the identity") (eq? v (unsafe-thaw v))))

  ;; vector-copy takes a count: off 1, n 2 of a length-5 vector.
  (let ([v (vector 1 2 3 4 5)])
    (check-equal! (name "freeze takes a slice") '#(2 3) (freeze-copy v 1 2))
    (check-equal! (name "thaw takes a slice") '#(2 3) (thaw-copy v 1 2))
    (check-equal! (name "clone takes a slice") '#(4 5) (clone v 3 2))
    (check-equal! (name "clone-mutable takes a slice") '#(1 2 3) (clone-mutable v 0 3))
    (check-equal! (name "a whole copy") '#(1 2 3 4 5) (freeze-copy v 0 5))
    (check! (name "clone of the whole array is a new vector")
            (not (eq? v (clone v 0 5))))
    (check! (name "clone-mutable of the whole array is a new vector")
            (not (eq? v (clone-mutable v 0 5))))
    (check-equal! (name "a slice at the end") '#(5) (freeze-copy v 4 1)))

  (let* ([v (vector 1 2 3)] [c (freeze-copy v 0 3)] [t (thaw-copy v 0 3)])
    (check! (name "freeze gives a new vector") (not (eq? v c)))
    (write-elem v 0 'changed)
    (check-equal! (name "writing the source leaves the freeze alone") '#(1 2 3) c)
    (write-elem t 1 'other)
    (check-equal! (name "writing the thaw leaves the source alone") '#(changed 2 3) v))

  ;; n = 0 checks nothing, and gives an empty array.
  (let ([v (vector 1 2 3)])
    (check-equal! (name "an empty slice") '#() (freeze-copy v 1 0))
    (check-equal! (name "an empty slice, offset out of range") '#() (clone v 99 0))
    (check-equal! (name "an empty thaw") 0 (sizeof-mutable (thaw-copy v 3 0)))
    (check-error! (name "a slice past the end raises") (lambda () (freeze-copy v 2 2))))

  ;;; copy

  (let ([src (vector 1 2 3 4 5)] [dst (vector 'a 'b 'c 'd 'e)])
    (copy src 1 dst 2 3)
    (check-equal! (name "copy") '#(a b 2 3 4) dst)
    (check-equal! (name "copy leaves the source") '#(1 2 3 4 5) src)
    (copy src 0 dst 0 0)
    (check-equal! (name "copy of 0 changes nothing") '#(a b 2 3 4) dst)
    (copy src 99 dst 99 0)
    (check-equal! (name "copy of 0, offsets out of range, does nothing")
                  '#(a b 2 3 4) dst)
    (copy-mutable dst 0 dst 0 5)
    (check-equal! (name "copy onto itself") '#(a b 2 3 4) dst))

  (let ([v (vector 1 2 3 4 5)])
    (copy-mutable v 0 v 1 4)
    (check-equal! (name "overlap, forward") '#(1 1 2 3 4) v))
  (let ([v (vector 1 2 3 4 5)])
    (copy-mutable v 1 v 0 4)
    (check-equal! (name "overlap, backward") '#(2 3 4 5 5) v))

  ;;; cas

  (let* ([a (list 1)] [b (list 2)] [v (new 2 a)])
    (check-equal! (name "cas success") (list 0 b) (values-of (lambda () (cas v 0 a b))))
    (check! (name "cas stores on success") (eq? b (read-elem v 0)))
    (let ([r (values-of (lambda () (cas v 0 a a)))])
      (check-equal! (name "cas failure: flag") 1 (car r))
      (check! (name "cas failure: the element found") (eq? b (cadr r)))
      (check! (name "cas failure leaves the slot") (eq? b (read-elem v 0)))))

  ;; eq?, not eqv?: two equal bignums that are distinct objects fail.
  (let* ([x (expt 2 100)] [y (+ (expt 2 100) 0)] [v (new 1 x)])
    (if (eq? x y)
        (check! (name "cas on distinct bignums (the compiler shared them)") #t)
        (check-equal! (name "cas on equal, distinct bignums fails") 1
                      (car (values-of (lambda () (cas v 0 y 0)))))))
  (check-equal! (name "cas on equal fixnums succeeds") '(0 8)
                (values-of (lambda () (cas (new 1 7) 0 7 8))))

  ;; An element is never forced by cas.
  (let* ([f (lambda () (error 'test "forced"))] [v (new 1 f)])
    (check-equal! (name "cas on a thunk-like value") 0
                  (car (values-of (lambda () (cas v 0 f 1)))))))

(run-kind "Array#" prim:newArray^ prim:readArray^ prim:writeArray^ prim:sizeofArray^
          prim:sizeofMutableArray^ prim:indexArray^ prim:unsafeFreezeArray^
          prim:unsafeThawArray^ prim:copyArray^ prim:copyMutableArray^
          prim:cloneArray^ prim:cloneMutableArray^ prim:freezeArray^
          prim:thawArray^ prim:casArray^)

(run-kind "SmallArray#" prim:newSmallArray^ prim:readSmallArray^ prim:writeSmallArray^
          prim:sizeofSmallArray^ prim:sizeofSmallMutableArray^ prim:indexSmallArray^
          prim:unsafeFreezeSmallArray^ prim:unsafeThawSmallArray^ prim:copySmallArray^
          prim:copySmallMutableArray^ prim:cloneSmallArray^
          prim:cloneSmallMutableArray^ prim:freezeSmallArray^ prim:thawSmallArray^
          prim:casSmallArray^)

(check-equal! "getSizeofSmallMutableArray#" 4
              (prim:getSizeofSmallMutableArray^ (prim:newSmallArray^ 4 0)))
(check-equal! "getSizeofSmallMutableArray# gives one value" 1
              (length (values-of
               (lambda () (prim:getSizeofSmallMutableArray^ (vector))))))

;;; The empty array

;; Chez shares #(): a difference from GHC (docs/runtime.md).
(check! "fresh empty arrays are shared" (eq? (prim:newArray^ 0 0) (prim:newArray^ 0 1)))

;;; Survives a collection

(let ([v (prim:newArray^ 100 #f)])
  (let loop ([i 0])
    (when (< i 100)
      (prim:writeArray^ v i (list i))
      (loop (+ i 1))))
  (gc!)
  (check-equal! "elements survive a collection" (list 57) (prim:readArray^ v 57))
  (check-equal! "cas after a collection" 0
                (car (call-with-values
                      (lambda () (prim:casArray^ v 5 (prim:readArray^ v 5) 'new))
                      list))))
