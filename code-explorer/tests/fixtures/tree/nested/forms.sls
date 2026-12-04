;;; The T06 forms on one page (spec §5.3, D35, §12): a record with a mutable
;;; field, a condition with a parent, a syntax, two values, a match over the
;;; record with a pattern variable, a do, a case with else, a cond with =>,
;;; and a quasiquote with one unquote. It imports (nested lib), so a use of
;;; another page's name has somewhere to lead — a library is found by the path
;;; its name spells, so (nested lib) is nested/lib.sls — and (chezscheme) for
;;; the names the forms take from it, which the fixture tree has no list for
;;; and so stay plain text (D30). The match's pattern head box is the record's
;;; own definition, so the page links it as it links any name (§6.4, D44).
(library (nested forms)
  (export everything)
  (import (chezscheme) (nested lib))

  ;; A record: its name, the constructor, the predicate, the field's accessor
  ;; and the mutable field's accessor and mutator are definitions, and the
  ;; constructor and the predicate are written at the record's own name
  ;; (D35). The token is drawn once, with an anchor per name after it.
  (define-record-type box
    (fields value (mutable count)))

  ;; A condition in the shape Chez and (vhc runtime exception) have: its
  ;; name, the constructor, the predicate and each field's accessor are four
  ;; definitions written where they stand, and the parent is a use of the
  ;; condition this one derives from.
  (define-condition-type &base-error &serious
    make-base-error base-error? (what base-error-what))
  (define-condition-type &box-error &base-error
    make-box-error box-error? (reason box-error-reason))

  ;; A syntax: its name is a definition and its body no site at all, however
  ;; many groups it spans. `t`, `a` and `b` below are text, not names.
  (define-syntax swap!
    (syntax-rules ()
      [(swap! a b)
       (let ([t a]) (set! a b) (set! b t))]))

  ;; Two values at one form: two definitions, and `values` is the library's.
  (define-values (low high)
    (values 1 2))

  ;; A match over the record: the pattern variable binds the clause's body,
  ;; the second field is skipped, and the pattern's head is the record's own
  ;; definition (§6.4, D44).
  (define (box-value-of b)
    (match b
      [(box x _) x]
      [else 0]))

  ;; A do: its variable binds the test, the results and the body; the init is
  ;; outside it and the step inside, as `(label)` is the library's.
  (define (count-down n)
    (do ([i n (- i 1)])
        ((= i 0) i)
      (label)))

  ;; A case with else: the keys are data and hold no name, and else is the
  ;; clause word.
  (define (kind n)
    (case n
      [(1 2) 'low]
      [else 'high]))

  ;; A cond with =>: => is the clause word, and the receiver after it a use.
  (define (classify x)
    (cond
      [(box? x) => box-value]
      [else low]))

  ;; A quasiquote with one unquote and one unquote-splicing: only what the
  ;; unquotes hand back is a name.
  (define (pair-up x)
    `(1 ,x ,(twice high)))

  ;; Everything the page pins, in one body.
  (define (everything b)
    (list (box-value-of b) (count-down 3) (kind 2) (classify b) (pair-up 4)
          (label)))
  )

#| Note [Forms the page pins]

The forms above are what the golden page reads: a body record, a condition
type, and one body holding every shape the resolver places. This Note is a
definition of its own (§7), and its title is the run the page draws.
|#

#| Note [A second title
   over two lines]

A title that runs on is one name: the run is the part of `Note [` on the
comment's first line, and the title joins the rest of it.
|#

;; The four lookups of §7, one each, with this one on a comment's third line:
;; the run's line is the offset the page draws it at (spec §7).
#| The first line of the comment, holding no word.
   The second line, holding none either.
   Note [Forms the page pins] is this file's own Note, and its run is here.
|#

;; This file's own Note, and no guess (§7).
;; (Note [Forms the page pins])

;; Another file's Note, named by its library (§7).
;; (Note [The file's own Note] in (nested lib))

;; The same title with no `in`: the one Note of it in the tree, a guess (D32).
;; (Note [The file's own Note])

;; A title over two `;;` lines, which are two tokens (§7).
;; (Note [Forms the page
;; pins])

;; A title no Note of the tree defines: plain, and one row of the third list.
;; Note [No such note here]

;; Another language's Note, named by its file: a `.chr` file's, which §6.3's
;; three steps look up as they look up a `.sls` name (§7).
;; (Note [A `.chr` Note is a `%` line holding only the words] in decl.chr)
