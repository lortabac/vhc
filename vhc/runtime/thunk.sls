;;; Thunks: records, force-thunk, the update list (spec §8.2,
;;; docs/runtime.md).
;;;
;;; A thunk is a record. Field code is its state:
;;;   a procedure      unevaluated (s1 is fv1)
;;;   the-blackhole    evaluating (s1 is the update-list link)
;;;   #f               evaluated (s1 is the value)
;;;   anything else    frozen or resumed: M4. Raises an error here.
;;; So code holds three kinds of value, and s1 three meanings, on
;;; purpose: it is the spec layout (§8.2).
;;; Slots s2... hold the other free variables. thunkK has K free
;;; variables, K = 1...8. thunkv has more: fv2... are in a vector.
;;;
;;; The code-procedure contract (what codegen emits):
;;;
;;;   (define |U:M.f%t3|
;;;     (lambda (t fv1)
;;;       (let ([fv2 (thunk3-s2 t)] [fv3 (thunk3-s3 t)])
;;;         (thunk3-s2-set! t 0)
;;;         (thunk3-s3-set! t 0)
;;;         body)))
;;;
;;; - Two parameters: the thunk and the value of slot 1.
;;; - Copy slots 2...K into locals and clear them before any call. A
;;;   literal immediate skips the write barrier; we use 0.
;;; - Never read or write s1 (it is the link while the code runs) or
;;;   code.
;;; - thunkv: read fvs, clear it with one write, then read the vector.
;;;   thunk1: nothing to clear. No free variable: a thunk1 with fv1 0.
;;; - body gives a value in WHNF, never a thunk. force-thunk does not
;;;   check it.
;;;
;;; A raise out of a thunk's code leaves it blackholed. If catch#
;;; catches it, control.sls gives the thunk a code that raises again
;;; (the re-raise update). A Chez error leaves it blackholed: a later
;;; force says <<loop>>.
;;;
;;; letrec back-patching writes slots (thunk-s1-set!, thunkK-sJ-set!)
;;; before the first force. A CAF is a thunk in a top-level variable.
;;;
;;; It uses nothing from prims: the portable record ops are calls, and
;;; a call can't go in a window (Note [No interrupt check in the
;;; windows]). So it is the same in both variants.
;;;
;;; The runtime is checked --no-types. So this library can break some
;;; checker-only STYLE rules, and does:
;;; - records with a parent (the spec's layout);
;;; - top-level variables that are set! (the update-list head, D38, and
;;;   in-window?, in the window test's copy);
;;; - fields that hold several kinds of value (code, s1, above);
;;; - procedure?, which has no checker type.
(library (vhc runtime thunk)
  (export ;; The parent
          thunk? thunk-code thunk-code-set! thunk-s1 thunk-s1-set!
          ;; The children
          make-thunk1 thunk1?
          make-thunk2 thunk2?
          thunk2-s2 thunk2-s2-set!
          make-thunk3 thunk3?
          thunk3-s2 thunk3-s2-set! thunk3-s3 thunk3-s3-set!
          make-thunk4 thunk4?
          thunk4-s2 thunk4-s2-set! thunk4-s3 thunk4-s3-set!
          thunk4-s4 thunk4-s4-set!
          make-thunk5 thunk5?
          thunk5-s2 thunk5-s2-set! thunk5-s3 thunk5-s3-set!
          thunk5-s4 thunk5-s4-set! thunk5-s5 thunk5-s5-set!
          make-thunk6 thunk6?
          thunk6-s2 thunk6-s2-set! thunk6-s3 thunk6-s3-set!
          thunk6-s4 thunk6-s4-set! thunk6-s5 thunk6-s5-set!
          thunk6-s6 thunk6-s6-set!
          make-thunk7 thunk7?
          thunk7-s2 thunk7-s2-set! thunk7-s3 thunk7-s3-set!
          thunk7-s4 thunk7-s4-set! thunk7-s5 thunk7-s5-set!
          thunk7-s6 thunk7-s6-set! thunk7-s7 thunk7-s7-set!
          make-thunk8 thunk8?
          thunk8-s2 thunk8-s2-set! thunk8-s3 thunk8-s3-set!
          thunk8-s4 thunk8-s4-set! thunk8-s5 thunk8-s5-set!
          thunk8-s6 thunk8-s6-set! thunk8-s7 thunk8-s7-set!
          thunk8-s8 thunk8-s8-set!
          make-thunkv thunkv? thunkv-fvs thunkv-fvs-set!
          ;; Blackhole
          blackhole? the-blackhole
          ;; Forcing
          force-thunk whnf
          ;; Inspection and the update list
          thunk-state update-list-head set-update-list-head!
          ;; The window test
          window-open?)
  (import (chezscheme) (vhc runtime exception))

  ;;; Records

  ;; The parent. Not sealed, never built directly: every thunk is an
  ;; instance of one of the sealed children below. thunk? is its
  ;; predicate (cp0 inlines it).
  (define-record-type thunk
    (fields (mutable code) (mutable s1))
    (nongenerative vhc:thunk))

  ;; thunkK: K free variables. s1 holds fv1, s2...sK hold fv2...fvK.
  (define-record-type thunk1
    (parent thunk)
    (nongenerative vhc:thunk1)
    (sealed #t))

  (define-record-type thunk2
    (parent thunk)
    (fields (mutable s2))
    (nongenerative vhc:thunk2)
    (sealed #t))

  (define-record-type thunk3
    (parent thunk)
    (fields (mutable s2) (mutable s3))
    (nongenerative vhc:thunk3)
    (sealed #t))

  (define-record-type thunk4
    (parent thunk)
    (fields (mutable s2) (mutable s3) (mutable s4))
    (nongenerative vhc:thunk4)
    (sealed #t))

  (define-record-type thunk5
    (parent thunk)
    (fields (mutable s2) (mutable s3) (mutable s4) (mutable s5))
    (nongenerative vhc:thunk5)
    (sealed #t))

  (define-record-type thunk6
    (parent thunk)
    (fields (mutable s2) (mutable s3) (mutable s4) (mutable s5)
            (mutable s6))
    (nongenerative vhc:thunk6)
    (sealed #t))

  (define-record-type thunk7
    (parent thunk)
    (fields (mutable s2) (mutable s3) (mutable s4) (mutable s5)
            (mutable s6) (mutable s7))
    (nongenerative vhc:thunk7)
    (sealed #t))

  (define-record-type thunk8
    (parent thunk)
    (fields (mutable s2) (mutable s3) (mutable s4) (mutable s5)
            (mutable s6) (mutable s7) (mutable s8))
    (nongenerative vhc:thunk8)
    (sealed #t))

  ;; More than 8 free variables: fvs is a vector of fv2...fvK.
  (define-record-type thunkv
    (parent thunk)
    (fields (mutable fvs))
    (nongenerative vhc:thunkv)
    (sealed #t))

  ;; What code holds while the thunk runs. owner is the thread that
  ;; runs it. M2 has one thread, so one blackhole. M4: one per Haskell
  ;; thread.
  (define-record-type blackhole
    (fields owner)
    (nongenerative vhc:blackhole)
    (sealed #t))

  ;; The blackhole of the one thread of M2.
  (define the-blackhole (make-blackhole 'main))

  ;;; The update list

  ;; The head of the running thread's update list: the innermost thunk
  ;; being evaluated, or #f. Linked through s1. A top-level variable,
  ;; as D38 says for one capability. Chez can't export a variable that
  ;; is set!, so the two procedures below read and write it.
  (define head #f)

  ;; The head: a thunk or #f.
  (define (update-list-head) head)

  ;; For catch# (M3) and the tests.
  (define (set-update-list-head! t) (set! head t))

  ;;; Forcing

  #| Note [No interrupt check in the windows]

  force-thunk has two windows: from the claim to the link (code :=
  blackhole, s1 := head, head := t) and from the pop to the last write
  (head := link, s1 := v, code := #f). An interrupt (timer, GC,
  keyboard) in a window would see a half-done thunk. Chez checks for
  interrupts only where np-insert-trap-check puts a check:

  - a call asks for a check; seq and let move the request up, above
    the stores before the call;
  - an if whose two arms ask gets the check above the if; if one arm
    asks, the check goes at the start of that arm;
  - error calls ask for none.

  So the call (code t fv1) gets its check at the start of the
  (procedure? code) arm, before the claim. Nothing else in the two
  windows asks for one. Traced with $np-tracer on 10.4.1 at optimize
  level 2. GC runs only at a check, so it can't run in a window
  either.

  One thing can still run in a window: the write barrier (%remember).
  When its segment is full it calls a C helper (scan-remembered-set).
  That is not an interrupt check and not a collection, so it is fine.

  Keep the windows free of anything that asks for a check: no call (a
  non-inlined accessor, the portable prims record ops, a log helper,
  assert), no if or when whose arm calls, no loop. The thunk types'
  own accessors are inline. force-slow and update-slow make the calls,
  out of line, outside the windows.

  With one capability the claim is a plain write, so there is no if
  in the window. M12's CAS claim adds one: then every arm after the
  claim must make a call.

  Two finer points:

  - A call to a leaf procedure (one with no check of its own) doesn't
    put a check in a window: its request moves up above the claim.
    What polls is the callee's own entry check.
  - A conditional after the claim needs its own check only if some
    path through it reaches no later call.

  The rule stays "no call in a window": a leaf call is harmless today,
  but a callee can stop being a leaf.

  The window test (tests/unit/rt-window.ss) compiles a copy of this
  file in memory with window-debug? set to #t. Then marker writes set
  in-window? around each window, and a timer handler that fires at
  every check counts the fires that see it set. The markers are bare
  set!s under the constant, never calls. They sit outside the windows,
  so the test can only report too much, never miss a check on a path
  it runs. A path it never runs goes unseen: M12's CAS failure arm
  will need the test to drive it, or a trace.
  |#

  ;; #t only in the window test's copy. Keep it #f: cp0 folds the
  ;; markers away, so they cost nothing.
  (define window-debug? #f)

  ;; #t while force-thunk is in a window. Written only when
  ;; window-debug?.
  (define in-window? #f)

  ;; For the window test. Always #f in production.
  (define (window-open?) in-window?)

  ;; Forces thunk t: its value, in WHNF.
  (define (force-thunk t)
    (let ([code (thunk-code t)])
      (cond
        [(procedure? code)
         (when window-debug? (set! in-window? #t))
         ;; Claim.
         (thunk-code-set! t the-blackhole)
         (let ([fv1 (thunk-s1 t)])
           ;; Link.
           (thunk-s1-set! t head)
           (set! head t)
           (when window-debug? (set! in-window? #f))
           (let ([v (code t fv1)])
             (when window-debug? (set! in-window? #t))
             ;; Update: pop, store the value, clear code. Test the old
             ;; state after the writes. The pop is by link (head := s1),
             ;; not head := head's link: a raise caught inside an
             ;; outer thunk is healed at the outer thunk's update.
             (let ([state (thunk-code t)])
               (set! head (thunk-s1 t))
               (thunk-s1-set! t v)
               (thunk-code-set! t #f)
               (when window-debug? (set! in-window? #f))
               (if (eq? state the-blackhole) v (update-slow t state v)))))]
        [(not code) (thunk-s1 t)]
        [else (force-slow t code)])))

  ;; code is neither a procedure nor #f.
  (define (force-slow t code)
    (if (blackhole? code)
        (raise-non-termination)
        (error 'force-thunk "unsupported thunk state (frozen/resumed: M4)"
               code)))

  ;; Someone changed code while t ran: waiters or resumed, M4.
  (define (update-slow t state v)
    (error 'force-thunk
           "unsupported thunk state at update (waiters/resumed: M4)"
           state))

  ;; v in WHNF. Named whnf, not force: Chez's force would clash in
  ;; every library that imports (chezscheme).
  (define (whnf v) (if (thunk? v) (force-thunk v) v))

  ;; 'unevaluated, 'evaluating or 'evaluated. Raises on frozen or
  ;; resumed (M4). Symbols, not a type: it is a helper for debugging
  ;; and tests.
  (define (thunk-state t)
    (let ([code (thunk-code t)])
      (cond
        [(procedure? code) 'unevaluated]
        [(blackhole? code) 'evaluating]
        [(not code) 'evaluated]
        [else
         (error 'thunk-state "unsupported thunk state (frozen/resumed: M4)"
                code)]))))
