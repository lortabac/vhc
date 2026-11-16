;;; Missing cases: the error is at the match and shows an example of
;;; the missing value.
(library (tests checker fail match-missing)
  (export color-code inner no-nil no-cons pairs both tree-size)
  (import (chezscheme) (vhc std) (vhc match) (prefix (ychr ground-types shapes) sh:))

  ;; An enumeration without blue.
  (define (color-code c)
    (match c
      [(sh:red) 0]
      [(sh:green) 1]))

  ;; A nested gap: a group with a blue color.
  (define (inner s)
    (match s
      [(sh:dot) 0]
      [(sh:circle _ r) r]
      [(sh:square _ side) side]
      [(sh:rect _ w h) (* w h)]
      [(sh:group (sh:red) _) 1]
      [(sh:group (sh:green) _) 2]))

  ;; A list without ().
  (define (no-nil xs)
    (match xs
      [(cons x _) x]))

  ;; A list without (cons _ _).
  (define (no-cons xs)
    (match xs
      [() 0]))

  ;; A list of pairs without the one-element list.
  (define (pairs ps)
    (match ps
      [() 0]
      [(cons (pair k _) (cons _ _)) k]))

  ;; A pair of enums.
  (define (both p)
    (match p
      [(pair (sh:red) _) 0]
      [(pair _ (sh:red)) 1]))

  ;; A parametric tree: a node whose left is a node.
  (define (tree-size t)
    (match t
      [(sh:leaf) 0]
      [(sh:node (sh:leaf) _ _) 1])))
