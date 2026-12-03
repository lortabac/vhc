;;; The names `nested/deep/mod.chr` makes, on the page of a Scheme file that
;;; imports them (spec §6.4, §5.5, D44): a constructor's maker and predicate,
;;; two labelled fields' accessor and updater, a type's predicate, a `match`
;;; head over the constructor the module's export list does not hold, and the
;;; predicate of the type it leaves out of that list too — the library holds
;;; every type the file declares, in the list or not (§6.4).
;;;
;;; The run's paths are the list's paths, so in this tree `nested/deep/mod.chr`
;;; has no `tests` component: it is not test data, §6.3's third step never runs
;;; and every link below is sure. In the repo's own run the same file is
;;; `code-explorer/tests/fixtures/tree/nested/deep/mod.chr`, which is test
;;; data, so each of these links is a guess and says why (§6.3).
(library (nested schema-use)
  (export peek)
  (import (prefix (ychr ground-types mod) md:))

  ;; The maker, one field's accessor and another's: each a use of a name §6.4
  ;; makes from `mod.chr`'s declarations.
  (define (peek p)
    (md:pt-x (md:make-pt 1 (md:pt-y p))))

  ;; The updater, which only a labelled field gets, and the type's own
  ;; predicate: `pt` has a constructor, so `pt-type?` exists.
  (define (bump p)
    (if (md:pt-type? p)
        (md:pt-with-y p 2)
        p))

  ;; A pattern head is a constructor's own name: `hidden` has a field, so the
  ;; library holds `hidden` beside `make-hidden` and `hidden?` (D44). Its type
  ;; is in no `:- module` list, and `hidden-type?` is here all the same.
  (define (secret x)
    (match x
      [(md:hidden s) (if (md:hidden-type? x) s 0)]
      [else 0])))
