;;; killThread# (spec §8.2, §8.6, docs/runtime.md): GHC's throwTo.
;;; The delivery itself is sched's (Note [Delivery] in (vhc runtime
;;; sched)). Here are GHC's rules for the thrower's side
;;; (rts/Exception.cmm stg_killThreadzh, rts/RaiseAsync.c throwTo).
;;; For now the target can only be the current thread. Another
;;; target is a Chez error until S02.T03.
;;;
;;; Breaks of STYLE.md:
;;; - names with `:` and `^` (Note [Primop names] in (vhc backend
;;;   names)).
;;; The source is the same in both variants.
(library (vhc runtime async)
  (export prim:killThread^)
  (import (chezscheme)
          (only (vhc runtime thread) current-thread thread-id)
          (only (vhc runtime sched) throw-to-self!))

  ;; The text a Scheme-level catcher prints, as control's raise#.
  (define kill-message "Haskell exception")

  ;; killThread# t e s: raises e in t. e is not forced (GHC doesn't
  ;; enter it). On the current thread: GHC's stg_killMyself, raised at
  ;; once, mask or not; gives 0 only if the thread is resumed.
  (define (prim:killThread^ target e)
    (if (eq? target (current-thread))
        (throw-to-self! e kill-message)
        (error 'prim:killThread^ "throwTo another thread: S02.T03" (thread-id target)))))
