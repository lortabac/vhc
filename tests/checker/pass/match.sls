;;; match with no missing case and no dead clause: with and without
;;; else, on constructors, lists and pairs.
(library (tests checker pass match)
  (export area color-code first-key sum depth swap)
  (import (chezscheme) (vhc std) (vhc match) (prefix (ychr ground-types shapes) sh:))

  ;; Every constructor, nested and with _.
  (define (area s)
    (match s
      [(sh:dot) 0]
      [(sh:circle (sh:point x _) r) (* x r)]
      [(sh:square _ side) (* side side)]
      [(sh:rect _ w h) (* w h)]
      [(sh:group (sh:red) _) 1]
      [(sh:group _ items) (length items)]))

  ;; An else that stands for green and blue.
  (define (color-code c)
    (match c
      [(sh:red) 0]
      [else 1]))

  ;; A list of pairs.
  (define (first-key ps)
    (match ps
      [() 0]
      [(cons (pair k _) _) k]))

  ;; Nested lists.
  (define (sum xs)
    (match xs
      [() 0]
      [(cons x ()) x]
      [(cons x (cons y rest)) (+ x y (sum rest))]))

  ;; A parametric tree.
  (define (depth t)
    (match t
      [(sh:leaf) 0]
      [(sh:node l _ r) (+ 1 (max (depth l) (depth r)))]))

  ;; A pair.
  (define (swap p)
    (match p
      [(pair a b) (pair b a)])))
