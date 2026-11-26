;;; Stub of the runtime primitives (spec §8.8). Documented Chez only.
;;; To be replaced by the internal and portable variants.
;;; The checker reads this header (it is a trusted library: spec §2.3,
;;; Scope) and types the exports from checker/prims/vhc-runtime-prims.scm.
;;; Record indices are flat: parent fields first.
(library (vhc runtime prims)
  (export prims-variant arity-mask
          record-ref/unchecked record-set!/unchecked record-cas!/unchecked
          make-pinned-bytevector pinned-bytevector-address)
  (import (chezscheme))

  ;; Which variant this is: internal or portable.
  (define prims-variant 'portable)

  ;; The arity mask of the procedure f.
  (define (arity-mask f)
    (procedure-arity-mask f))

  ;; The number of fields of rtd, with those of its parents.
  (define (field-count rtd)
    (let ([parent (record-type-parent rtd)])
      (+ (vector-length (record-type-field-names rtd))
         (if parent (field-count parent) 0))))

  ;; Calls k with the rtd that owns the flat field i of rtd, and the
  ;; index of the field in that rtd.
  (define (owner rtd i k)
    (let* ([parent (record-type-parent rtd)]
           [n (if parent (field-count parent) 0)])
      (if (< i n)
          (owner parent i k)
          (k rtd (- i n)))))

  ;; The flat field i of the record r. r must not be opaque.
  (define (record-ref/unchecked r i)
    (owner (record-rtd r) i
           (lambda (rtd k) ((record-accessor rtd k) r))))

  ;; Sets the flat field i of r to v. The field must be mutable.
  (define (record-set!/unchecked r i v)
    (owner (record-rtd r) i
           (lambda (rtd k) ((record-mutator rtd k) r v))))

  ;; If the flat field i of r is eq? to old, sets it to new and returns
  ;; #t. Else #f. Atomic with one thread only.
  (define (record-cas!/unchecked r i old new)
    (with-interrupts-disabled
     (if (eq? (record-ref/unchecked r i) old)
         (begin (record-set!/unchecked r i new) #t)
         #f)))

  ;; A bytevector the collector never moves.
  (define make-pinned-bytevector
    (case-lambda
      [(n) (make-immobile-bytevector n)]
      [(n fill) (make-immobile-bytevector n fill)]))

  ;; The address of the data of bv. Valid while bv is alive.
  (define (pinned-bytevector-address bv)
    (object->reference-address bv)))
