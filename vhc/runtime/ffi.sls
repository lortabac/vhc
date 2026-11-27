;;; String literals (spec §8.3, docs/runtime.md).
;;;
;;; A Core string literal ("foo"#, an Addr#) is an immobile bytevector
;;; with its bytes and a trailing NUL. Its Addr# is the address of the
;;; data. Literals never die: make-string-literal keeps each one in a
;;; runtime-wide list (Note [Literal registry]).
;;;
;;; The runtime is checked --no-types, so this library can break a
;;; checker-only STYLE rule, and does: the registry is a top-level
;;; mutable variable. M12 needs a lock on it.
(library (vhc runtime ffi)
  (export make-string-literal string-literal-address)
  (import (chezscheme) (vhc runtime prims))

  #| Note [Literal registry]

  GHC puts string literals in .rodata: they live forever, and an
  Addr# into one (plusAddr# on it, say) is always valid. We want the
  same. The Addr# is a plain integer: it doesn't keep the bytevector
  alive. So something else must.

  A module's top-level variable is not enough. cp0 drops a variable
  that only feeds an address, e.g.

    (define lits (vector (make-string-literal bv)))
    (define a (string-literal-address (vector-ref lits 0)))

  ends up with nothing holding the bytevector, and a dangles. So we
  keep every literal in one strong list, and liveness doesn't depend
  on what codegen emits. The cost: literals are never freed, and a
  reloaded module adds its literals again (live reload leaks them).
  |#

  ;; Every literal made so far. Only make-string-literal adds to it.
  (define literals '())

  ;; A new literal: an immobile bytevector with the bytes of bv and a
  ;; trailing 0. bv has no NUL at the end (Core's string literal).
  ;; Kept alive forever (Note [Literal registry]).
  (define (make-string-literal bv)
    (let* ([n (bytevector-length bv)]
           [lit (make-pinned-bytevector (+ n 1) 0)])
      (bytevector-copy! bv 0 lit 0 n)
      (set! literals (cons lit literals))
      lit))

  ;; The Addr# of the literal lit.
  (define (string-literal-address lit)
    (pinned-bytevector-address lit)))
