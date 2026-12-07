;;; Tests for (vhc runtime mutvar): the MutVar# primops, and the
;;; laziness of atomicModifyMutVar2# and atomicModifyMutVar_#. An rt-
;;; test: make test runs it against both variants.
;;;
;;; The raising tests end with no frame, the head as they found it
;;; and mask 0 (check-clean!).
(import (chezscheme) (tests harness) (tests rt-util)
        (vhc runtime mutvar)
        (vhc runtime control)
        (vhc runtime exception)
        (vhc runtime thunk)
        (vhc runtime apply)
        (vhc runtime data))

;;; Exports

(define exports (environment-symbols (environment '(vhc runtime mutvar))))

(check-equal! "exports"
              (sort-symbols '(prim:newMutVar^ prim:readMutVar^ prim:writeMutVar^
                              prim:atomicSwapMutVar^ prim:atomicModifyMutVar2^
                              prim:atomicModifyMutVar_^ prim:casMutVar^))
              (sort-symbols exports))

(check-equal! "no export is a (chezscheme) name" '()
              (filter (lambda (x) (memq x (library-exports '(chezscheme))))
                      exports))

;;; Helpers

;; A 2-field constructor, like a tuple.
(define t2-rtd (make-con-rtd "main:MutVar.T2#0a1b" 'T2 2))
(define make-t2 (record-constructor (make-record-constructor-descriptor t2-rtd #f #f)))
(define (t2-ref r i) ((record-accessor t2-rtd i) r))

;; A thunk of v that counts its runs in box n.
(define (counted n v)
  (make-thunk1 (lambda (t fv1) (set-box! n (+ 1 (unbox n))) v) 0))

;; g, but first adds 1 to box n.
(define (counting n g)
  (lambda (x)
    (set-box! n (+ 1 (unbox n)))
    (g x)))

;; The values of thunk, as a list. An engine bounds the run: an op
;; whose CAS loop never succeeds (say, it forces x and then CASes the
;; value against the thunk in the box) fails a check and stops the
;; file, instead of hanging.
(define (bounded label thunk)
  (let ([r ((make-engine thunk) 1000000
            (lambda (ticks . vs) vs)
            (lambda (k) #f))])
    (check! (string-append label ": returns within the budget") (list? r))
    (or r (error 'bounded "ran out of ticks" label))))

;; The two results of atomicModifyMutVar2# and of
;; atomicModifyMutVar_#, as a list.
(define (modify2 mv f)
  (bounded "modify2" (lambda () (prim:atomicModifyMutVar2^ mv f))))
(define (modify_ mv f)
  (bounded "modify_" (lambda () (prim:atomicModifyMutVar_^ mv f))))

;; Forces v under catch#: its value, or the payload it raises.
(define (catch-whnf v) (catch (lambda (s) (whnf v)) (lambda (e s) e)))

;;; newMutVar#, readMutVar#, writeMutVar#

(let* ([n (box 0)]
       [t (counted n 1)]
       [mv (prim:newMutVar^ t)])
  (check! "new: two are not eq?" (not (eq? mv (prim:newMutVar^ t))))
  (check! "read: the thunk back (eq?)" (eq? t (prim:readMutVar^ mv)))
  (check-equal! "read: not forced" 0 (unbox n))
  (check-equal! "write: one value" 1
                (length (vals (lambda () (prim:writeMutVar^ mv 7)))))
  (check-equal! "write: stored" 7 (prim:readMutVar^ mv))
  (prim:writeMutVar^ mv t)
  (check! "write: a thunk back (eq?)" (eq? t (prim:readMutVar^ mv)))
  (check-equal! "write: not forced" 0 (unbox n)))

;; An unlifted payload.
(let* ([bv (make-bytevector 4 0)]
       [mv (prim:newMutVar^ bv)])
  (check! "unlifted payload" (eq? bv (prim:readMutVar^ mv))))

;;; atomicModifyMutVar2#: f runs only when forced

(let* ([n (box 0)]
       [old (counted (box 0) 1)]
       [mv (prim:newMutVar^ old)]
       [r (modify2 mv (counting n (lambda (x) (make-t2 x 'res))))]
       [z (cadr r)]
       [y (prim:readMutVar^ mv)])
  (check-equal! "modify2: two values" 2 (length r))
  (check! "modify2: the old value (eq?)" (eq? old (car r)))
  (check-equal! "modify2: f not run" 0 (unbox n))
  (check-equal! "modify2: old not forced" 'unevaluated (thunk-state old))
  (check! "modify2: z is a thunk" (thunk? z))
  (check! "modify2: the contents is another thunk" (and (thunk? y) (not (eq? y z))))
  (check-equal! "modify2: z unevaluated" 'unevaluated (thunk-state z))
  (check-equal! "modify2: y unevaluated" 'unevaluated (thunk-state y))
  (check-equal! "modify2: f still not run" 0 (unbox n))
  ;; y gives field 0, the old value, forced.
  (check-equal! "modify2: y is field 0, in WHNF" 1 (whnf y))
  (check-equal! "modify2: f run once" 1 (unbox n))
  (check-equal! "modify2: z's value" 'res (t2-ref (whnf z) 1))
  (check-equal! "modify2: still once" 1 (unbox n))
  (check-equal! "modify2: z's field 0 written back" 1 (t2-ref (whnf z) 0)))

;; z first, then y.
(let* ([n (box 0)]
       [mv (prim:newMutVar^ 5)]
       [r (modify2 mv (counting n (lambda (x) (make-t2 (+ x 1) x))))]
       [z (cadr r)]
       [y (prim:readMutVar^ mv)])
  (check-equal! "z first: the old value" 5 (car r))
  (check-equal! "z first: z" 5 (t2-ref (whnf z) 1))
  (check-equal! "z first: f run once" 1 (unbox n))
  (check-equal! "z first: y" 6 (whnf y))
  (check-equal! "z first: still once" 1 (unbox n)))

;; Field 0 a thunk: y forces it, and the record holds the value after.
(let* ([n (box 0)]
       [m (box 0)]
       [mv (prim:newMutVar^ 0)]
       [r (modify2 mv (counting n (lambda (x) (make-t2 (counted m 'new) 'res))))]
       [z (cadr r)]
       [y (prim:readMutVar^ mv)])
  (check-equal! "thunk field: y" 'new (whnf y))
  (check-equal! "thunk field: forced once" 1 (unbox m))
  (check-equal! "thunk field: written back" 'new (t2-ref (whnf z) 0))
  (check-equal! "thunk field: y again" 'new (whnf y))
  (check-equal! "thunk field: f once, field once" '(1 1) (list (unbox n) (unbox m))))

;; A pair result: y is its car.
(let* ([n (box 0)]
       [m (box 0)]
       [mv (prim:newMutVar^ 0)]
       [r (modify2 mv (counting n (lambda (x) (cons (counted m 'hd) '()))))]
       [z (cadr r)]
       [y (prim:readMutVar^ mv)])
  (check-equal! "pair: y is the car" 'hd (whnf y))
  (check-equal! "pair: car written back" 'hd (car (whnf z)))
  (check-equal! "pair: f once, car once" '(1 1) (list (unbox n) (unbox m))))

;; Two calls in a row: the second's x is the first's y, unforced.
(let* ([n (box 0)]
       [mv (prim:newMutVar^ 0)]
       [f (counting n (lambda (x) (make-t2 x x)))]
       [y1 (begin (modify2 mv f) (prim:readMutVar^ mv))]
       [r2 (modify2 mv f)])
  (check! "chain: x is the earlier y (eq?)" (eq? y1 (car r2)))
  (check-equal! "chain: y1 not forced" 'unevaluated (thunk-state y1))
  (check-equal! "chain: f not run" 0 (unbox n))
  (check-equal! "chain: the new y" 0 (whnf (prim:readMutVar^ mv)))
  (check-equal! "chain: f run twice" 2 (unbox n)))

;;; The code-procedure contract

;; z clears its s2 (x) before it calls f.
(let* ([zb (box #f)]
       [seen (box 'unset)]
       [mv (prim:newMutVar^ 'x)]
       [r (modify2 mv (lambda (x)
                        (set-box! seen (thunk2-s2 (unbox zb)))
                        (make-t2 x x)))]
       [z (cadr r)])
  (set-box! zb z)
  (check-equal! "contract: s2 holds x before the force" 'x (thunk2-s2 z))
  (whnf z)
  (check-equal! "contract: s2 cleared before f runs" 0 (unbox seen)))

;; f itself a thunk: z forces it.
(let* ([n (box 0)]
       [f (counted n (lambda (x) (make-t2 x 'r)))]
       [mv (prim:newMutVar^ 3)]
       [r (modify2 mv f)])
  (check-equal! "thunk f: not forced by the op" 0 (unbox n))
  (check-equal! "thunk f: y" 3 (whnf (prim:readMutVar^ mv)))
  (check-equal! "thunk f: forced once" 1 (unbox n)))

;; f of arity 2: z is a PAP.
(let* ([mv (prim:newMutVar^ 10)]
       [r (modify2 mv (lambda (x w) (make-t2 (+ x w) 0)))]
       [z (whnf (cadr r))])
  (check! "arity 2: z is a function" (procedure? z))
  (check-equal! "arity 2: applied" 15 (t2-ref (apply1 z 5) 0)))

;;; Re-raise

;; f raises p. z raises p again, without running f again. y too.
(let* ([n (box 0)]
       [p (list 'payload)]
       [mv (prim:newMutVar^ 0)]
       [r (modify2 mv (counting n (lambda (x) (prim:raise^ p))))]
       [z (cadr r)]
       [y (prim:readMutVar^ mv)])
  (check! "raise: z gives p" (eq? p (catch-whnf z)))
  (check-equal! "raise: z re-raise update" 'unevaluated (thunk-state z))
  (check-equal! "raise: z's s2 cleared" 0 (thunk2-s2 z))
  (check! "raise: z gives p again" (eq? p (catch-whnf z)))
  (check-equal! "raise: f run once" 1 (unbox n))
  (check! "raise: y gives p" (eq? p (catch-whnf y)))
  (check! "raise: y gives p again" (eq? p (catch-whnf y)))
  (check-equal! "raise: still once" 1 (unbox n))
  (check-clean! "raise"))

;; y first: y and z both raise again after.
(let* ([n (box 0)]
       [p (list 'payload)]
       [mv (prim:newMutVar^ 0)]
       [r (modify2 mv (counting n (lambda (x) (prim:raise^ p))))]
       [z (cadr r)]
       [y (prim:readMutVar^ mv)])
  (check! "raise y first: y gives p" (eq? p (catch-whnf y)))
  (check-equal! "raise y first: both healed" '(unevaluated unevaluated)
                (map thunk-state (list y z)))
  (check! "raise y first: z gives p" (eq? p (catch-whnf z)))
  (check-equal! "raise y first: f run once" 1 (unbox n))
  (check-clean! "raise y first"))

;;; sel_0 on a value with no field 0

;; f gives a fixnum: z is fine, y is a Chez error, then <<loop>>.
(let* ([mv (prim:newMutVar^ 0)]
       [r (modify2 mv (lambda (x) 42))]
       [z (cadr r)]
       [y (prim:readMutVar^ mv)])
  (check-equal! "sel_0 fixnum: z" 42 (whnf z))
  (check! "sel_0 fixnum: y is a Chez error" (through-catch? (lambda () (whnf y))))
  (check-equal! "sel_0 fixnum: y left blackholed" 'evaluating (thunk-state y))
  (check-equal! "sel_0 fixnum: then <<loop>>" 'NonTermination
                (catch-whnf y))
  (reset!)
  (check-clean! "sel_0 fixnum"))

;;; atomicModifyMutVar_#

(let* ([n (box 0)]
       [old (counted (box 0) 1)]
       [mv (prim:newMutVar^ old)]
       [r (modify_ mv (counting n (lambda (x) (cons x '()))))]
       [new (cadr r)])
  (check-equal! "modify_: two values" 2 (length r))
  (check! "modify_: the old value (eq?)" (eq? old (car r)))
  (check! "modify_: the contents is the new value (eq?)" (eq? new (prim:readMutVar^ mv)))
  (check-equal! "modify_: f not run" 0 (unbox n))
  (check-equal! "modify_: new unevaluated" 'unevaluated (thunk-state new))
  (check! "modify_: new's value" (eq? old (car (whnf new))))
  (check-equal! "modify_: forced twice, f once" 1
                (begin (whnf (prim:readMutVar^ mv)) (unbox n)))
  (check-equal! "modify_: old not forced" 'unevaluated (thunk-state old)))

;;; base's patterns

;; atomicModifyIORef': f's pair is strict in new. base forces z, then
;; field 1. The contents (y) stays unevaluated until read and forced.
(let* ([n (box 0)]
       [mv (prim:newMutVar^ 1)]
       [r (modify2 mv (counting n (lambda (x) (make-t2 (+ x 1) (counted (box 0) 'res)))))]
       [z (cadr r)])
  (check-equal! "IORef': res" 'res (force-field! (whnf z) 1))
  (check-equal! "IORef': f once" 1 (unbox n))
  (check-equal! "IORef': contents unevaluated" 'unevaluated
                (thunk-state (prim:readMutVar^ mv)))
  (check-equal! "IORef': read and forced" 2 (whnf (prim:readMutVar^ mv)))
  (check-equal! "IORef': still once" 1 (unbox n)))

;; atomicModifyIORef'_: base forces the new value, the contents.
(let* ([mv (prim:newMutVar^ 1)]
       [r (modify_ mv (lambda (x) (+ x 1)))]
       [new (cadr r)])
  (check-equal! "IORef'_: new" 2 (whnf new))
  (check! "IORef'_: the contents is new" (eq? new (prim:readMutVar^ mv)))
  (check-equal! "IORef'_: contents evaluated" 'evaluated
                (thunk-state (prim:readMutVar^ mv))))

;;; casMutVar#

(let* ([old (list 'old)]
       [new (list 'new)]
       [mv (prim:newMutVar^ old)])
  (let ([r (vals (lambda () (prim:casMutVar^ mv old new)))])
    (check-equal! "cas success: 0" 0 (car r))
    (check! "cas success: new back" (eq? new (cadr r)))
    (check! "cas success: stored" (eq? new (prim:readMutVar^ mv))))
  (let ([r (vals (lambda () (prim:casMutVar^ mv old (list 'other))))])
    (check-equal! "cas failure: 1" 1 (car r))
    (check! "cas failure: the current value" (eq? new (cadr r)))
    (check! "cas failure: unchanged" (eq? new (prim:readMutVar^ mv)))
    ;; The returned value is a good ticket.
    (let ([r2 (vals (lambda () (prim:casMutVar^ mv (cadr r) old)))])
      (check-equal! "cas: the failure's value as ticket" 0 (car r2))
      (check! "cas: stored after" (eq? old (prim:readMutVar^ mv))))))

;; Pointer equality: equal bignums that are distinct objects fail,
;; equal fixnums succeed.
(let* ([a (string->number "1267650600228229401496703205376")]
       [b (string->number "1267650600228229401496703205376")]
       [mv (prim:newMutVar^ a)])
  (check! "cas bignum: distinct objects" (not (eq? a b)))
  (check-equal! "cas bignum: equal but not eq? fails" 1
                (car (vals (lambda () (prim:casMutVar^ mv b 0)))))
  (check! "cas bignum: unchanged" (eq? a (prim:readMutVar^ mv))))

(let ([mv (prim:newMutVar^ 5)])
  (check-equal! "cas fixnum: equal fixnums succeed" '(0 6)
                (vals (lambda () (prim:casMutVar^ mv (+ 2 3) 6))))
  (check-equal! "cas fixnum: stored" 6 (prim:readMutVar^ mv)))

;;; atomicSwapMutVar#

(let* ([n (box 0)]
       [old (counted n 1)]
       [new (counted n 2)]
       [mv (prim:newMutVar^ old)])
  (check-equal! "swap: one value" 1
                (length (vals (lambda () (prim:atomicSwapMutVar^ mv new)))))
  (check! "swap: stored (eq?)" (eq? new (prim:readMutVar^ mv)))
  (check! "swap: the old value (eq?)" (eq? new (prim:atomicSwapMutVar^ mv old)))
  (check! "swap: stored again" (eq? old (prim:readMutVar^ mv)))
  (check-equal! "swap: nothing forced" 0 (unbox n)))
