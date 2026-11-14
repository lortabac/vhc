;;; Small generic helpers for the phases of the sample compiler. They
;;; are polymorphic, so they live at the top level: only top-level
;;; definitions are (spec §2.3).
(library (tests sample util)
  (export
    ;; Slots
    slot-or
    ;; Lists
    count-if intersperse numbered)
  (import (chezscheme)
          (vhc match)
          (vhc std)
          (prefix (ychr ground-types sample_core) core:))

  ;; The value in slot s, or default if it's empty.
  (define (slot-or s default)
    (match s
      [(core:empty) default]
      [(core:full x) x]))

  ;; How many elements of xs pass pred. pred returns a boolean.
  (define (count-if pred xs)
    (fold-left (lambda (n x) (if (pred x) (+ n 1) n)) 0 xs))

  ;; xs with sep between each two elements: (a sep b sep c).
  (define (intersperse sep xs)
    (cond
      [(or (null? xs) (null? (cdr xs))) xs]
      [else (cons (car xs) (cons sep (intersperse sep (cdr xs))))]))

  ;; Each element of xs paired with its number, counting from start:
  ;; (numbered 1 '(a b)) is ((1 . a) (2 . b)).
  (define (numbered start xs)
    (map (lambda (i x) (pair (+ start i) x)) (iota (length xs)) xs)))
