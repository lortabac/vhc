;;; (vhc runtime prims) is a trusted library: its names come from its
;;; header, their types from checker/prims/vhc-runtime-prims.scm.
(library (tests checker pass runtime-prims)
  (export variant-name car-mask field-0 set-field-0! swap-field-0 pinned-address)
  (import (chezscheme) (vhc runtime prims))

  (define (variant-name)
    (symbol->string prims-variant))

  (define (car-mask)
    (+ 1 (arity-mask car)))

  ;; Any value goes in; a field comes back as any.
  (define (field-0 r)
    (record-ref/unchecked r 0))

  (define (set-field-0! r v)
    (record-set!/unchecked r 0 v))

  (define (swap-field-0 r old new)
    (if (record-cas!/unchecked r 0 old new) 1 0))

  (define (pinned-address)
    (let ([a (make-pinned-bytevector 8)]
          [b (make-pinned-bytevector 8 0)])
      (+ (bytevector-length b) (pinned-bytevector-address a)))))
