;;; Forms of the checked subset that need opt narrowing or typed
;;; quotes: cond's =>, or as a value, assert, => in a guard, and quoted
;;; lists and vectors. Typed, they give the errors in narrowing.expected
;;; for now; the file moves to pass/ once the typechecker has these rules.
(library (tests checker pending narrowing)
  (export conds lookup sets message-length symbols alist numbers)
  (import (chezscheme)
          (vhc std))

  ;; Quotes, by shape.
  (define symbols '(a b c))
  (define alist '((a . 1) (b . 2)))
  (define numbers '#(1 2 3))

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

  ;; guard with =>, and no else.
  (define (message-length thunk)
    (guard (e [(and (message-condition? e) (some (condition-message e)))
               => string-length])
      (thunk))))
