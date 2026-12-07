;;; The MutVar# primops (spec §8.3, docs/runtime.md). One procedure per
;;; primop, named by Note [Primop names] in (vhc backend names):
;;; readMutVar# is prim:readMutVar^.
;;;
;;; A MutVar# is a Chez box. The contents are stored as they are:
;;; never forced, unlifted ones too.
;;;
;;; Every read-modify-write is a box-cas! loop, like GHC's threaded RTS.
;;; So no interrupt window is needed, also with M4's threads. With one
;;; thread a CAS fails only spuriously (weak-memory machines), and the
;;; loop retries.
;;;
;;; Breaks of STYLE.md:
;;; - only casMutVar# and the two modify ops have a comment: the names
;;;   are GHC's, and primops.txt says what the others do;
;;; - the names are not kebab-case and have `:` and `^` (Note [Primop
;;;   names] in (vhc backend names));
;;; - pair? and record? on a value of any type: lifted values are
;;;   untyped here.
;;;
;;; The source is the same in both variants.
(library (vhc runtime mutvar)
  (export prim:newMutVar^ prim:readMutVar^ prim:writeMutVar^
          prim:atomicSwapMutVar^ prim:atomicModifyMutVar2^
          prim:atomicModifyMutVar_^ prim:casMutVar^)
  (import (chezscheme)
          (only (vhc runtime thunk)
                make-thunk1 make-thunk2 thunk2-s2 thunk2-s2-set! whnf)
          (only (vhc runtime apply) apply1)
          (only (vhc runtime data) force-field! force-car!))

  (define (prim:newMutVar^ v) (box v))

  (define (prim:readMutVar^ mv) (unbox mv))

  (define (prim:writeMutVar^ mv v) (set-box! mv v))

  (define (prim:atomicSwapMutVar^ mv new)
    (let loop ()
      (let ([old (unbox mv)])
        (if (box-cas! mv old new) old (loop)))))

  ;; GHC: (# 0#, new #) on success, (# 1#, current #) on failure. The
  ;; test is eq?, so equal fixnums succeed. A failure while the box
  ;; still holds old is spurious: retry.
  (define (prim:casMutVar^ mv old new)
    (let loop ()
      (if (box-cas! mv old new)
          (values 0 new)
          (let ([cur (unbox mv)])
            (if (eq? cur old) (loop) (values 1 cur))))))

  #| Note [atomicModifyMutVar2#]

  As GHC's stg_atomicModifyMutVar2zh:

    z = f x          a thunk2: s1 = f, s2 = x (the old contents)
    y = sel_0 z      a thunk1: s1 = z
    contents := y
    result: (values x z)

  Nothing is forced here: not f, not x. x may be a thunk (say, the
  y of an earlier call) and comes back as it is.

  The two code procedures follow (vhc runtime thunk)'s contract:
  apply-code! clears s2 before any call, neither reads s1 or code, and
  both return a value in WHNF. So a raise out of f leaves z (and y,
  if y forced z) healable by catch#'s re-raise update.

  sel_0 forces z and gives field 0 of a record, or the car of a pair,
  in WHNF and written back (force-field!, force-car!). GHC takes the
  first payload word: the first pointer field, as GHC puts pointers
  first. The two differ only when the first field is unlifted or
  unpacked, and the primop forbids that (its first field must be
  lifted). In base, z is always a tuple or another constructor record.

  Bad cases:
  - neither a record nor a pair: a Chez error. y stays blackholed and
    a later force says <<loop>>;
  - a record with no stored field (all fields zero-width): not caught.
    force-field! reads an unchecked slot and gives garbage.

  GHC's y is a selector thunk: its GC replaces it by the field once z
  is evaluated, so z's other fields can die. Ours is a plain thunk1
  (selector thunks are M5, spec §8.2): until y is forced it keeps z,
  and so the whole result, alive. That is at most one result per
  MutVar#.

  atomicModifyMutVar_# is the same without y: the contents is z.
  |#

  ;; z's code: f applied to x. f may be a thunk: lowering never forces
  ;; a primop's lifted args. apply1 gives WHNF.
  (define (apply-code! t f)
    (let ([x (thunk2-s2 t)])
      (thunk2-s2-set! t 0)
      (apply1 (whnf f) x)))

  ;; y's code: field 0 of z's value, in WHNF.
  (define (sel0-code! t z)
    (let ([v (whnf z)])
      (cond
        [(pair? v) (force-car! v)]
        [(record? v) (force-field! v 0)]
        [else (error 'prim:atomicModifyMutVar2^ "sel_0: value has no field 0" v)])))

  ;; See Note [atomicModifyMutVar2#]. A failed CAS rewrites z's x: z
  ;; and y are not published before the CAS succeeds.
  (define (prim:atomicModifyMutVar2^ mv f)
    (let* ([z (make-thunk2 apply-code! f 0)]
           [y (make-thunk1 sel0-code! z)])
      (let loop ()
        (let ([x (unbox mv)])
          (thunk2-s2-set! z x)
          (if (box-cas! mv x y) (values x z) (loop))))))

  ;; See Note [atomicModifyMutVar2#]. The contents is z.
  (define (prim:atomicModifyMutVar_^ mv f)
    (let ([z (make-thunk2 apply-code! f 0)])
      (let loop ()
        (let ([x (unbox mv)])
          (thunk2-s2-set! z x)
          (if (box-cas! mv x z) (values x z) (loop)))))))
