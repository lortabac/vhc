;;; Rules on Core reps that the interface and the backend share.
;;; See Note [One rule for both sides].
(library (vhc backend rep)
  (export rep-width box-rep?)
  (import (chezscheme)
          (vhc match)
          (prefix (ychr ground-types core) core:))

  #| Note [One rule for both sides]

  The iface says a function's arity after flattening (fun N) and
  which constructors are boxes. Call sites and codegen must agree
  with it, or the cross-check of §14 item 25 fails. So the rules live
  here, once:

  - rep-width: how many parameters a rep is after flattening (D89).
    The iface's fun arity uses it. Lowering's flattening must too.
  - box-rep?: the field rep of a box constructor (D194 (4)). The
    iface's repr class uses it. Codegen's box test must too.

  Don't copy them.
  |#

  ;; How many parameters a value of rep is after flattening (D89): a
  ;; zero is one dummy, a tuple its parts, a sum its slots.
  (define (rep-width rep)
    (match rep
      [(core:tuple reps) (fold-left (lambda (n r) (+ n (rep-width r))) 0 reps)]
      [(core:sum reps) (length reps)]
      [else 1]))

  ;; A scalar non-lifted rep: not lifted, zero, tuple or sum.
  (define (box-rep? rep)
    (match rep
      [(core:lifted) #f]
      [(core:unlifted) #t]
      [(core:int) #t]
      [(core:int8) #t]
      [(core:int16) #t]
      [(core:int32) #t]
      [(core:int64) #t]
      [(core:word) #t]
      [(core:word8) #t]
      [(core:word16) #t]
      [(core:word32) #t]
      [(core:word64) #t]
      [(core:addr) #t]
      [(core:float) #t]
      [(core:double) #t]
      [(core:zero) #f]
      [(core:tuple _) #f]
      [(core:sum _) #f])))
