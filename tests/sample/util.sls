;;; Small generic helpers for the phases of the sample compiler. They
;;; are polymorphic, so they live at the top level: only top-level
;;; definitions are (spec §2.3).
(library (tests sample util)
  (export
    ;; Lists
    count-if map-in-order)
  (import (chezscheme))

  ;; How many elements of xs pass pred. pred returns a boolean.
  (define (count-if pred xs)
    (fold-left (lambda (n x) (if (pred x) (+ n 1) n)) 0 xs))

  ;; map, but f is called on the elements in order, so f can report.
  ;; Chez's map calls f in any order.
  (define (map-in-order f xs)
    (reverse (fold-left (lambda (acc x) (cons (f x) acc)) '() xs))))
