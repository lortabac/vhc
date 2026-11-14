;;; Every form of the checked subset, once. It is type-correct (spec
;;; §2.3), so the typechecker keeps it as a pass fixture. Some forms go
;;; against STYLE.md defaults on purpose (a top-level expression and
;;; set!, (sealed #f), an else in a match): they are here to be covered.
(library (tests checker pass forms)
  (export
    ;; Records
    make-counter counter? counter-name counter-count counter-count-set! bump!
    new-counter new-cell cell? cell-a cell-value cell-c cell-c-set! cell-d cell-d-set!
    fresh-cell
    ;; Literals and quote
    a-string a-char a-bool? a-number a-symbol nothing symbols alist numbers
    quoted-string quoted-char quoted-bool? quoted-number
    ;; Forms
    gen-add lets loops report-range! conds lookup sets hit! values-forms guarded
    message-length current-depth parameterized area sum-from count-all
    ;; match
    unit-circle shape-size color-name list-sum pair-sum)
  (import (chezscheme)
          (vhc std)
          (vhc match)
          (prefix (ychr ground-types shapes) sh:))

  ;;; Records: the short form, and (NAME CTOR PRED) with every field spec.

  (define-record-type counter
    (fields name (mutable count))
    (sealed #t))

  (define-record-type (cell new-cell cell?)
    (fields (immutable a) (immutable b cell-value)
            (mutable c) (mutable d cell-d cell-d-set!))
    (sealed #f))

  ;; Adds 1 to the count of c.
  (define (bump! c)
    (counter-count-set! c (+ (counter-count c) 1)))

  ;; A new counter, so the name field has a type.
  (define (new-counter)
    (make-counter "c" 0))

  ;; A new cell, after a few sets.
  (define (fresh-cell)
    (let ([c (new-cell 1 2 3 4)])
      (cell-c-set! c 5)
      (cell-d-set! c (+ (cell-a c) (cell-value c)))
      c))

  ;;; Literals and quote

  ;; Literals.
  (define a-string "text")
  (define a-char #\a)
  (define a-bool? #t)
  (define a-number 42)

  ;; Quotes, by shape.
  (define a-symbol 'sym)
  (define nothing '())
  (define symbols '(a b c))
  (define alist '((a . 1) (b . 2)))
  (define numbers '#(1 2 3))
  (define quoted-string '"s")
  (define quoted-char '#\b)
  (define quoted-bool? '#f)
  (define quoted-number '7)

  ;;; Forms

  ;; Quasiquote: data, an unquote, a splice and an unquote after a dot.
  (define (gen-add x ys tail)
    `(add (const 1) ,x (args ,@ys) . ,tail))

  ;; let, let* and letrec.
  (define (lets n)
    (let ([a n] [b 2])
      (let* ([c (+ a b)] [d (* c 2)])
        (letrec ([is-even? (lambda (k) (if (= k 0) #t (is-odd? (- k 1))))]
                 [is-odd? (lambda (k) (if (= k 0) #f (is-even? (- k 1))))])
          (if (is-even? d) c d)))))

  ;; A named let.
  (define (loops n)
    (let loop ([i 0] [acc '()])
      (if (= i n)
          (reverse acc)
          (loop (+ i 1) (cons i acc)))))

  ;; An internal define, when, unless, begin and and. Prints when n is
  ;; out of range, and says if it is in.
  (define (report-range! n)
    (define limit 10)
    (when (> n limit) (display "big\n"))
    (unless (> n 0) (display "small\n"))
    (begin
      (newline)
      (and (> n 0) (< n limit))))

  ;; cond with => and else, or in a test, and case.
  (define (conds key al c)
    (cond
      [(assq key al) => snd]
      [(or (null? al) (char=? c #\x)) 0]
      [else
       (case c
         [(#\a #\b) 1]
         [else 2])]))

  ;; or as a value.
  (define (lookup key al)
    (or (assq key al) (pair key 0)))

  ;; set! of a local, a lambda as a value, and assert.
  (define (sets al)
    (let ([total 0])
      (for-each (lambda (p) (set! total (+ total (snd p)))) al)
      (let ([hit (assq 'a al)])
        (assert hit)
        (+ total (snd hit)))))

  ;; set! of a top-level name, and a top-level expression.
  (define hits 0)

  (define (hit!)
    (set! hits (+ hits 1))
    hits)

  (hit!)

  ;; let-values and let*-values.
  (define (values-forms n)
    (let-values ([(q r) (div-and-mod n 3)])
      (let*-values ([(a b) (values q r)] [(c) (values (+ a b))])
        c)))

  ;; guard, with else.
  (define (guarded n)
    (guard (e [(error? e) (condition-message e)]
              [else "other"])
      (if (> n 0) "ok" (error 'guarded "not positive" n))))

  ;; guard with =>, and no else.
  (define (message-length thunk)
    (guard (e [(and (message-condition? e) (some (condition-message e)))
               => string-length])
      (thunk)))

  ;; parameterize.
  (define current-depth (make-parameter 0))

  (define (parameterized)
    (parameterize ([current-depth 1])
      (+ (current-depth) 1)))

  ;; case-lambda, and lambdas with a rest parameter.
  (define area
    (case-lambda
      [(w) (* w w)]
      [(w h) (* w h)]))

  (define (sum-from start . xs)
    (fold-left + start xs))

  (define (count-all)
    (let ([count-args (lambda xs (length xs))])
      (count-args 1 2 3)))

  ;;; match: constructors, (), cons, pair, _, variables and else (on
  ;;; purpose, see the header).

  ;; A circle, built with the generated makers.
  (define (unit-circle)
    (sh:make-circle (sh:make-point 0 0) 1))

  ;; Matches on constructors.
  (define (shape-size s)
    (match s
      [(sh:dot) 0]
      [(sh:circle (sh:point x _) r) (+ x r)]
      [(sh:square _ side) side]
      [(sh:rect _ w h) (* w h)]
      [(sh:group _ items) (length items)]))

  (define (color-name c)
    (match c
      [(sh:red) "red"]
      [else "other"]))

  ;; Matches on lists and pairs.
  (define (list-sum xs)
    (match xs
      [() 0]
      [(cons x more) (+ x (list-sum more))]))

  (define (pair-sum p)
    (match p
      [(pair a b) (+ a b)])))
