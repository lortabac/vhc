;;; Small primops with no other home: the arithmetic raises, pointer
;;; equality and dataToTag (spec §8.3, docs/runtime.md). One procedure
;;; per primop, named by Note [Primop names] in (vhc backend names):
;;; raiseDivZero# is prim:raiseDivZero^.
;;;
;;; State# is erased (docs/runtime.md, The contract): the raises take
;;; no argument and never return.
;;;
;;; reallyUnsafePtrEquality# is eq?. It differs from GHC both ways:
;;; - write-back can swap one of two references to a thunk for its
;;;   value, so it can say 0 where GHC says 1. GHC allows that;
;;; - two equal fixnum values (I# 5, C# 'a', a nullary constructor)
;;;   give 1, where GHC usually says 0. Harmless: they are equal
;;;   immutable values.
;;;
;;; dataToTagSmall# and dataToTagLarge# are data->tag (aliases), so
;;; codegen can use the name rule with no special case.
;;;
;;; Breaks of STYLE.md:
;;; - the procedures have no comment each: the names are GHC's, and
;;;   primops.txt says what they do;
;;; - the names are not kebab-case and have `:` and `^` (Note [Primop
;;;   names] in (vhc backend names)).
;;;
;;; The source is the same in both variants.
(library (vhc runtime primops-misc)
  (export
    ;; Raises
    prim:raiseDivZero^ prim:raiseOverflow^ prim:raiseUnderflow^
    ;; Pointer equality
    prim:reallyUnsafePtrEquality^
    ;; Tags
    prim:dataToTagSmall^ prim:dataToTagLarge^)
  (import (chezscheme) (vhc runtime exception) (vhc runtime data))

  ;;; Raises

  (define (prim:raiseDivZero^) (raise-div-zero))
  (define (prim:raiseOverflow^) (raise-overflow))
  (define (prim:raiseUnderflow^) (raise-underflow))

  ;;; Pointer equality

  (define (prim:reallyUnsafePtrEquality^ a b) (if (eq? a b) 1 0))

  ;;; Tags

  (define prim:dataToTagSmall^ data->tag)
  (define prim:dataToTagLarge^ data->tag))
